using System.Linq.Expressions;
using System.Reflection;
using System.Runtime.CompilerServices;
using System.Runtime.ExceptionServices;
using System.Runtime.InteropServices;
using System.Runtime.Loader;
using System.Text;

namespace KinemiumHost;

public static unsafe class Language
{
    private static Builder builder = null!;
    private static TextWriter? output;
    private static bool prepared;

    [UnmanagedCallersOnly(CallConvs = [typeof(CallConvCdecl)])]
    public static byte Start(nint context, byte* filesPath)
    {
        try
        {
            Native.Context = context;
            Native.EngineThread = Environment.CurrentManagedThreadId;
            Values.Reset();
            LuaObject.Reset();
            Instance.Reset();
            Runner.Reset();
            LuaReference.Clear();
            if (!prepared)
            {
                ExceptionHandling.SetUnhandledExceptionHandler(static error => { ScriptRun.Stray(error); return true; });
                TaskScheduler.UnobservedTaskException += static (_, info) => { ScriptRun.Stray(info.Exception); info.SetObserved(); };
                prepared = true;
            }
            output ??= Console.Out;
            Console.SetOut(new OutputWriter());
            string cache = Environment.GetEnvironmentVariable("KINEMIUM_CSHARP_CACHE") is { Length: > 0 } chosen
                ? chosen
                : Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData, Environment.SpecialFolderOption.DoNotVerify), "Kinemium", "csharp");
            builder = new(Marshal.PtrToStringUTF8((nint)filesPath)!, cache);
            Builder pruned = builder;
            Task.Run(pruned.Prune);
            fixed (byte* name = "C#\0"u8)
            {
                LanguageDescription description = new()
                {
                    Size = (uint)sizeof(LanguageDescription),
                    Major = 1,
                    Name = name,
                    Start = &OnStart,
                    Stop = &OnStop,
                    LoadModule = &OnLoadModule,
                    Reload = &OnReload,
                    Step = &OnStep,
                    Export = &OnExport,
                };
                if (Native.Kinemium_RegisterScriptLanguage(context, &description) == 0) return 0;
                if (builder.HasCompiler) Assistant.Register(builder, name);
                return 1;
            }
        }
        catch (Exception error)
        {
            Console.Error.WriteLine(error);
            return 0;
        }
    }

    [UnmanagedCallersOnly(CallConvs = [typeof(CallConvCdecl)])]
    public static void Stop()
    {
        ScriptRun.Reset();
        Runner.Reset();
        LuaReference.Drain();
        LuaReference.Clear();
        LuaObject.Reset();
        Instance.Reset();
        if (output != null) Console.SetOut(output);
        Native.Context = 0;
    }

    private static ScriptRun Create(ScriptInfo* info) => new(info->Script, info->Instance, Marshal.PtrToStringUTF8((nint)info->Name)!);

    [UnmanagedCallersOnly(CallConvs = [typeof(CallConvCdecl)])]
    private static byte OnStart(nint context, nint userData, ScriptInfo* info)
    {
        try { return Runner.Start(builder, Create(info)) ? (byte)1 : (byte)0; }
        catch (Exception error) { Fail(info->Instance, error); return 0; }
    }

    [UnmanagedCallersOnly(CallConvs = [typeof(CallConvCdecl)])]
    private static void OnStop(nint context, nint userData, ulong script)
    {
        try { Runner.Stop(script); }
        catch (Exception error) { Console.Error.WriteLine(error); }
    }

    [UnmanagedCallersOnly(CallConvs = [typeof(CallConvCdecl)])]
    private static void OnLoadModule(nint context, nint userData, ScriptInfo* info, ulong call)
    {
        try { Runner.LoadModule(builder, Create(info), call); }
        catch (Exception error) { CallbackTarget.Fail(call, error); }
    }

    [UnmanagedCallersOnly(CallConvs = [typeof(CallConvCdecl)])]
    private static byte OnReload(nint context, nint userData, ScriptInfo* info)
    {
        try
        {
            ScriptUnit unit = ScriptUnit.Read(info->Instance, false);
            if (!builder.NeedsDownload(unit)) Runner.Wait(builder.Make(unit, false));
            return 0;
        }
        catch (Exception error)
        {
            Fail(info->Instance, error);
            return 1;
        }
    }

    [UnmanagedCallersOnly(CallConvs = [typeof(CallConvCdecl)])]
    private static byte OnExport(nint context, nint userData, ScriptInfo* info)
    {
        try
        {
            byte[] source = Bridge.Source(info->Instance);
            if (Build.IsBuild(source)) return Bridge.Export(source) ? (byte)1 : (byte)0;
            return Bridge.Export(Runner.Wait(builder.Make(ScriptUnit.Read(info->Instance, true), true)).Pack()) ? (byte)1 : (byte)0;
        }
        catch (Exception error)
        {
            Fail(info->Instance, error);
            return 0;
        }
    }

    [UnmanagedCallersOnly(CallConvs = [typeof(CallConvCdecl)])]
    private static void OnStep(nint context, nint userData, uint stage, double delta)
    {
        try
        {
            LuaReference.Drain();
            ScriptRun.Step(stage == 3, delta);
        }
        catch (Exception error) { Console.Error.WriteLine(error); }
    }

    private static void Fail(ulong instance, Exception error) => Bridge.Report(
        error as BuildFailed ?? new BuildFailed(instance, [new(ScriptRun.Describe(error, null).Plain, 0, 0)]));
}

internal sealed class Loader(ScriptRun owner, Build build, IReadOnlyList<ScriptLoadContext> modules) : ScriptLoadContext(owner, build.AssemblyName)
{
    internal Assembly Start()
    {
        using MemoryStream assembly = new(build.Assembly), symbols = new(build.Symbols);
        return Script = LoadFromStream(assembly, symbols);
    }

    private Assembly? Script { get; set; }

    internal Assembly? Find(string name)
    {
        if (name == build.AssemblyName) return Script;
        foreach (ScriptLoadContext module in modules)
        {
            if (((Loader)module).Find(name) is { } shared) return shared;
        }
        if (Assemblies.FirstOrDefault(assembly => assembly.GetName().Name == name) is { } loaded) return loaded;
        if (build.Packages.FirstOrDefault(package => package.Name == name) is not { } package) return null;
        using MemoryStream data = new(package.Data);
        return LoadFromStream(data);
    }

    protected override nint LoadUnmanagedDll(string name) => NativeFiles.Load(build.Natives, name);

    protected override Assembly? Load(AssemblyName name) => name.Name == "Kinemium" ? typeof(Instance).Assembly : Find(name.Name!);
}

internal static class Runner
{
    private static readonly Dictionary<ulong, ScriptRun> modules = [];

    internal static void Reset() => modules.Clear();

    internal static Build Wait(Task<Build> task) => task.GetAwaiter().GetResult();

    internal static bool Start(Builder builder, ScriptRun run)
    {
        ScriptUnit unit;
        try { unit = ScriptUnit.Read(run.InstanceHandle, false); }
        catch
        {
            run.Stop();
            throw;
        }
        run.Run(() => Main(builder, run, unit));
        return true;
    }

    private static async void Main(Builder builder, ScriptRun run, ScriptUnit unit)
    {
        try { await Execute(builder, run, unit); }
        catch (BuildFailed failure) { Bridge.Report(failure); }
        catch (Exception error) { run.Report(error); }
    }

    internal static void LoadModule(Builder builder, ScriptRun run, ulong call)
    {
        ScriptUnit unit;
        try { unit = ScriptUnit.Read(run.InstanceHandle, false); }
        catch (BuildFailed failure)
        {
            Bridge.Report(failure);
            CallbackTarget.Fail(call, new KinemiumException($"{run.Name} could not be loaded."));
            return;
        }
        run.Run(() => Module(builder, run, unit, call));
    }

    private static async void Module(Builder builder, ScriptRun run, ScriptUnit unit, ulong call)
    {
        try
        {
            modules[run.InstanceHandle] = run;
            await Execute(builder, run, unit);
            CallbackTarget.Finish(call, run.Exports ?? Exported(run), run);
        }
        catch (BuildFailed failure)
        {
            Bridge.Report(failure);
            CallbackTarget.Fail(call, new KinemiumException($"{run.Name} could not be loaded."));
        }
        catch (Exception error) { CallbackTarget.Fail(call, error); }
    }

    internal static void Stop(ulong script)
    {
        if (ScriptRun.ById(script) is not { } run) return;
        if (modules.GetValueOrDefault(run.InstanceHandle) == run) modules.Remove(run.InstanceHandle);
        run.Stop();
    }

    private static async Task Execute(Builder builder, ScriptRun run, ScriptUnit unit)
    {
        Build build = Known(builder, unit) ? builder.Find(unit)! : await Task.Run(() => builder.Make(unit, false));
        List<ScriptLoadContext> loaded = [];
        foreach (ModuleLink link in build.Modules)
        {
            ulong instance = Bridge.Resolve(run.InstanceHandle, link.Path);
            if (instance == 0) throw new KinemiumException($"There is no module at '{link.Path}'.");
            await run.Require(Instance.Wrap(instance)!);
            loaded.Add(modules.GetValueOrDefault(instance)?.Loaded ?? throw new KinemiumException($"The module '{link.Path}' isn't running."));
        }
        Loader loader = new(run, build, loaded);
        run.Loaded = loader;
        Assembly assembly = loader.Start();
        if (assembly.EntryPoint is not { } entry)
        {
            if (unit.ScriptClass != "ModuleScript") throw new KinemiumException("This script has no code to run. Add statements at the top level, or a static Main method.");
            return;
        }
        if (entry.Name == "<Main>" || entry.Name.StartsWith('<') && entry.ReturnType != typeof(Task))
        {
            entry = entry.DeclaringType!.GetMethods(BindingFlags.Static | BindingFlags.Public | BindingFlags.NonPublic)
                .FirstOrDefault(method => method != entry && method.Name is "<Main>$" or "Main" && typeof(Task).IsAssignableFrom(method.ReturnType)) ?? entry;
        }
        object?[]? arguments = entry.GetParameters().Length == 0 ? null : [Array.Empty<string>()];
        if (entry.Invoke(null, BindingFlags.DoNotWrapExceptions, null, arguments, null) is Task running) await running;
    }

    private static bool Known(Builder builder, ScriptUnit unit) =>
        builder.Find(unit) != null && unit.Modules.All(module => Known(builder, module.Unit));

    private static Dictionary<string, object?>? Exported(ScriptRun run)
    {
        if (run.Loaded is not Loader loader) return null;
        Dictionary<string, object?> members = [];
        foreach (Type type in loader.Find(loader.Name!)!.GetTypes().Where(type => type.IsDefined(typeof(ExportAttribute))))
        {
            foreach (MethodInfo method in type.GetMethods(BindingFlags.Public | BindingFlags.Static | BindingFlags.DeclaredOnly))
            {
                if (method.IsSpecialName || method.ContainsGenericParameters) continue;
                Type[] signature = [.. method.GetParameters().Select(parameter => parameter.ParameterType), method.ReturnType];
                members[method.Name] = method.CreateDelegate(Expression.GetDelegateType(signature));
            }
            foreach (FieldInfo field in type.GetFields(BindingFlags.Public | BindingFlags.Static)) members[field.Name] = field.GetValue(null);
            foreach (PropertyInfo property in type.GetProperties(BindingFlags.Public | BindingFlags.Static)) members[property.Name] = property.GetValue(null);
        }
        return members.Count > 0 ? members : null;
    }
}
