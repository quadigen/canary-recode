using System.Collections.Concurrent;
using System.ComponentModel;
using System.Diagnostics;
using System.Reflection;
using System.Runtime.CompilerServices;
using System.Runtime.Loader;
using System.Text;

namespace Kinemium;

internal abstract class ScriptLoadContext(ScriptRun owner, string name) : AssemblyLoadContext(name, isCollectible: true)
{
    internal ScriptRun Owner { get; } = owner;
}

/// <summary>One running script. It runs the script's awaited work on the game's main thread.</summary>
[EditorBrowsable(EditorBrowsableState.Never)]
public sealed class ScriptRun : SynchronizationContext
{
    private static readonly Dictionary<ulong, ScriptRun> running = [];
    private static readonly PriorityQueue<TaskCompletionSource<double>, (double, long)> timers = new();
    private static readonly ConcurrentQueue<Exception> stray = new();
    private static double now;
    private static long order;

    [ThreadStatic] private static ScriptRun? current;

    private readonly ConcurrentQueue<(SendOrPostCallback Callback, object? State)> queue = new();
    private readonly CancellationTokenSource stopping = new();

    internal ScriptRun(ulong id, ulong instance, string name)
    {
        (Id, InstanceHandle, Name) = (id, instance, name);
        running[id] = this;
    }

    internal ulong Id { get; }
    internal ulong InstanceHandle { get; }
    internal string Name { get; }
    internal bool Stopped { get; private set; }
    internal ScriptLoadContext? Loaded { get; set; }

    internal static new ScriptRun? Current => current;
    internal static ScriptRun? ById(ulong id) => running.GetValueOrDefault(id);
    internal static IEnumerable<ScriptRun> All => running.Values;

    internal static ulong CurrentNativeId()
    {
        ulong id = Native.Kinemium_SetCurrentScript(Native.Context, 0);
        Native.Kinemium_SetCurrentScript(Native.Context, id);
        return id;
    }

    public static ScriptRun Of(Assembly assembly) => ((ScriptLoadContext)AssemblyLoadContext.GetLoadContext(assembly)!).Owner;

    public Instance Script => Instance.Wrap(InstanceHandle)!;
    public CancellationToken Stopping => stopping.Token;
    public object? Exports { get; set; }
    public MainThreadAwaitable MainThread() => new(this);

    public async Task<object?> Require(object module)
    {
        object? target = module;
        if (module is string path)
        {
            target = Instance.Wrap(Native.Kinemium_ResolveModule(Native.Checked(), InstanceHandle, path))
                ?? throw new KinemiumException($"There is no module at '{path}'.");
        }
        LuaFunction require = (LuaFunction)LuaObject.Global("require")!;
        return LuaObject.Pack<object>(await AsyncCall.Start(require, [target]));
    }

    internal readonly struct Scope(ScriptRun? previous, SynchronizationContext? synchronization, ulong native) : IDisposable
    {
        public void Dispose()
        {
            current = previous;
            SetSynchronizationContext(synchronization);
            Native.Kinemium_SetCurrentScript(Native.Context, native);
        }
    }

    internal static Scope Enter(ScriptRun? context)
    {
        Scope scope = new(current, SynchronizationContext.Current, CurrentNativeId());
        current = context;
        SetSynchronizationContext(context);
        if (context != null) Native.Kinemium_SetCurrentScript(Native.Context, context.Id);
        return scope;
    }

    public override void Post(SendOrPostCallback callback, object? state)
    {
        if (!Stopped) queue.Enqueue((callback, state));
    }

    public override void Send(SendOrPostCallback callback, object? state)
    {
        if (Environment.CurrentManagedThreadId == Native.EngineThread)
        {
            using Scope scope = Enter(this);
            callback(state);
            return;
        }
        using ManualResetEventSlim done = new();
        Exception? failure = null;
        Post(_ =>
        {
            try { callback(state); }
            catch (Exception error) { failure = error; }
            finally { done.Set(); }
        }, null);
        done.Wait(Stopping);
        if (failure != null) throw new TargetInvocationException(failure);
    }

    public override SynchronizationContext CreateCopy() => this;

    internal void Run(Action action)
    {
        using Scope scope = Enter(this);
        try { action(); }
        catch (Exception error) { Report(error); }
    }

    private void RunQueue()
    {
        int count = queue.Count;
        if (count == 0) return;
        using Scope scope = Enter(this);
        while (count-- > 0 && !Stopped && queue.TryDequeue(out var item))
        {
            try { item.Callback(item.State); }
            catch (Exception error) { Report(error); }
        }
    }

    internal static Task<double> Delay(double seconds)
    {
        Native.Checked();
        TaskCompletionSource<double> source = new(now);
        timers.Enqueue(source, (now + Math.Max(seconds, 0), order++));
        return source.Task;
    }

    internal static void Step(bool heartbeat, double delta)
    {
        if (heartbeat)
        {
            now += delta;
            while (timers.TryPeek(out _, out var due) && due.Item1 <= now)
            {
                TaskCompletionSource<double> source = timers.Dequeue();
                source.TrySetResult(now - (double)source.Task.AsyncState!);
            }
        }
        while (stray.TryDequeue(out Exception? error)) ReportStray(error);
        if (running.Count == 0) return;
        foreach (ScriptRun context in running.Values.ToArray()) context.RunQueue();
    }

    internal void Stop()
    {
        if (Stopped) return;
        using (Enter(this))
        {
            try { stopping.Cancel(); }
            catch (Exception error) { Report(error); }
        }
        Stopped = true;
        queue.Clear();
        Exports = null;
        running.Remove(Id);
        Loaded?.Unload();
        Loaded = null;
    }

    internal static void Reset()
    {
        foreach (ScriptRun context in running.Values.ToArray()) context.Stop();
        timers.Clear();
        stray.Clear();
    }

    internal static void Stray(Exception error) => stray.Enqueue(error);

    internal void Report(Exception error)
    {
        if (Stopped || error is OperationCanceledException && stopping.IsCancellationRequested) return;
        Report(error, this);
    }

    private static void ReportStray(Exception error)
    {
        ScriptRun? owner = Describe(error, null).Owner;
        if (owner is { Stopped: false }) Report(error, owner);
    }

    private static void Report(Exception error, ScriptRun fallback)
    {
        Description found = Describe(error, fallback);
        Native.Kinemium_ReportScriptError(
            Native.Checked(), (found.Owner ?? fallback).InstanceHandle, found.Plain, (uint)found.Line, 0);
    }

    internal readonly record struct Description(string Message, string Plain, int Line, ScriptRun? Owner);

    internal static Description Describe(Exception error, ScriptRun? fallback)
    {
        while (error is AggregateException { InnerExceptions.Count: 1 } or TargetInvocationException { InnerException: not null }) error = error.InnerException!;
        StringBuilder text = new(error is KinemiumException ? error.Message : $"{error.GetType().Name}: {error.Message}");
        for (Exception? inner = error.InnerException; inner != null; inner = inner.InnerException)
        {
            text.Append($"\n  caused by {inner.GetType().Name}: {inner.Message}");
        }
        ScriptRun? owner = null;
        int line = 0;
        List<string> trail = [];
        foreach (StackFrame frame in new StackTrace(error, true).GetFrames())
        {
            Assembly? assembly = frame.GetMethod()?.Module.Assembly;
            if (assembly == null || AssemblyLoadContext.GetLoadContext(assembly) is not ScriptLoadContext context) continue;
            int at = frame.GetFileLineNumber();
            if (at == 0) continue;
            if (owner == null) (owner, line) = (context.Owner, at);
            trail.Add($"\n  at {context.Owner.Name}:{at}");
        }
        if (trail.Count > 1) foreach (string entry in trail.Distinct().Take(8)) text.Append(entry);
        string plain = text.ToString();
        ScriptRun? named = owner ?? fallback;
        string message = named == null ? plain : line > 0 ? $"{named.Name}:{line}: {plain}" : $"{named.Name}: {plain}";
        return new(message, plain, line, owner ?? fallback);
    }
}

/// <summary>Continues on the game's main thread when awaited.</summary>
public readonly struct MainThreadAwaitable : INotifyCompletion
{
    private readonly ScriptRun context;
    internal MainThreadAwaitable(ScriptRun context) => this.context = context;
    public MainThreadAwaitable GetAwaiter() => this;
    public bool IsCompleted => SynchronizationContext.Current == context;
    public void GetResult() { }
    public void OnCompleted(Action continuation) => context.Post(static state => ((Action)state!)(), continuation);
}

/// <summary>Marks a static class whose public members other languages see as the module's table.</summary>
[AttributeUsage(AttributeTargets.Class)]
public sealed class ExportAttribute : Attribute;
