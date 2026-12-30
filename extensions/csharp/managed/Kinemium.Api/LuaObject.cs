using System.Collections;
using System.Collections.Concurrent;
using System.Dynamic;
using System.Runtime.CompilerServices;
using System.Runtime.InteropServices;

namespace Kinemium;

/// <summary>Identifies an instance inside the engine.</summary>
public readonly struct Handle
{
    internal Handle(ulong value) => Value = value;
    internal ulong Value { get; }
}

/// <summary>Keeps an engine value alive for as long as C# uses it.</summary>
public sealed unsafe class LuaReference
{
    private static readonly ConcurrentQueue<(VariantKind Kind, ulong Id)> released = new();

    internal LuaReference(VariantKind kind, ulong id) => (Kind, Id) = (kind, id);
    internal VariantKind Kind { get; }
    internal ulong Id { get; }

    ~LuaReference() => released.Enqueue((Kind, Id));

    internal static void Drain()
    {
        while (released.TryDequeue(out var item))
        {
            Variant value = new() { Kind = item.Kind, Owned = 1, Reference = item.Id };
            Native.Kinemium_VariantRelease(Native.Context, &value);
        }
    }

    internal static void Clear() => released.Clear();
}

/// <summary>An engine value that C# reaches by reference. Supports <c>dynamic</c>.</summary>
public unsafe partial class LuaObject : DynamicObject
{
    private readonly LuaReference? reference;

    internal LuaObject(LuaReference? reference) => this.reference = reference;

    internal static LuaObject Datatype(string name, LuaReference reference) => name switch
    {
        "KinemiumConnection" => new Connection(reference),
        _ => GeneratedTypes.Datatypes.TryGetValue(name, out var create) ? create(reference) : new LuaObject(reference),
    };

    internal virtual void WriteTo(Variant* output)
    {
        output->Kind = reference!.Kind;
        output->Reference = reference.Id;
    }

    private protected static void Check(byte ok)
    {
        if (ok == 0) throw new KinemiumException(Native.LastError());
    }

    /// <summary>Reads a property or field by name.</summary>
    public T? Get<T>(object key)
    {
        nint context = Native.Checked();
        CallFrame frame = CallFrame.Rent();
        try
        {
            Variant* target = frame.Reserve();
            WriteTo(target);
            Variant result = default;
            Check(Native.Kinemium_VariantGet(context, target, frame.Add(key), &result));
            try { return Values.To<T>(&result, false); }
            finally { Native.Kinemium_VariantRelease(context, &result); }
        }
        finally { frame.Return(); GC.KeepAlive(this); }
    }

    /// <summary>Changes a property or field by name.</summary>
    public void Set(object key, object? value)
    {
        nint context = Native.Checked();
        CallFrame frame = CallFrame.Rent();
        try
        {
            Variant* target = frame.Reserve();
            WriteTo(target);
            Check(Native.Kinemium_VariantSet(context, target, frame.Add(key), frame.Add(value)));
        }
        finally { frame.Return(); GC.KeepAlive(this); GC.KeepAlive(value); }
    }

    /// <summary>Calls a method that doesn't wait.</summary>
    public void Call(string method, params object?[] arguments) => Results(method, arguments);

    /// <summary>Calls a method that doesn't wait, and returns its result.</summary>
    public T? Call<T>(string method, params object?[] arguments) => Pack<T>(Results(method, arguments));

    /// <summary>Calls a method that may wait.</summary>
    public Task CallAsync(string method, params object?[] arguments) =>
        AsyncCall.Start(Get<LuaFunction>(method) ?? throw Missing(method), Join([this], arguments));

    private static KinemiumException Missing(string method) => new($"There is no method named {method}.");

    private object?[] Results(string method, object?[] arguments)
    {
        nint context = Native.Checked();
        CallFrame frame = CallFrame.Rent();
        try
        {
            Variant* target = frame.Reserve();
            WriteTo(target);
            byte* name = frame.Text(method);
            int first = frame.Count;
            int count = Trim(arguments);
            for (int index = 0; index < count; index++) frame.Add(arguments[index]);
            Variant* results = stackalloc Variant[8];
            uint returned;
            Check(Native.Kinemium_VariantCallMethod(context, target, name, frame[first], (uint)count, results, 8, &returned));
            return Read(context, results, returned);
        }
        finally { frame.Return(); GC.KeepAlive(this); GC.KeepAlive(arguments); }
    }

    internal static object?[] CallFunction(LuaObject function, object?[] arguments)
    {
        nint context = Native.Checked();
        CallFrame frame = CallFrame.Rent();
        try
        {
            Variant* target = frame.Reserve();
            function.WriteTo(target);
            int first = frame.Count;
            int count = Trim(arguments);
            for (int index = 0; index < count; index++) frame.Add(arguments[index]);
            Variant* results = stackalloc Variant[8];
            uint returned;
            Check(Native.Kinemium_VariantCall(context, target, frame[first], (uint)count, results, 8, &returned));
            return Read(context, results, returned);
        }
        finally { frame.Return(); GC.KeepAlive(function); GC.KeepAlive(arguments); }
    }

    private static object?[] Read(nint context, Variant* results, uint returned)
    {
        int count = (int)Math.Min(returned, 8);
        object?[] read = new object?[count];
        try { for (int index = 0; index < count; index++) read[index] = Values.ToObject(results + index, false); }
        finally { for (int index = 0; index < count; index++) Native.Kinemium_VariantRelease(context, results + index); }
        return read;
    }

    private static int Trim(object?[] arguments)
    {
        int count = arguments.Length;
        while (count > 0 && arguments[count - 1] == null) count--;
        return count;
    }

    internal static T? Pack<T>(object?[] results)
    {
        if (typeof(T).IsAssignableTo(typeof(ITuple)) && typeof(T).IsValueType)
        {
            Type[] parts = typeof(T).GetGenericArguments();
            object?[] converted = new object?[parts.Length];
            for (int index = 0; index < parts.Length; index++)
            {
                converted[index] = Values.Change(index < results.Length ? results[index] : null, parts[index]);
            }
            return (T)Activator.CreateInstance(typeof(T), converted)!;
        }
        if (typeof(T) == typeof(object[])) return (T)(object)results;
        object? first = results.Length > 0 ? results[0] : null;
        return first is T typed ? typed : (T?)Values.Change(first, typeof(T));
    }

    internal static object?[] Join(object?[] first, object?[] rest) => [.. first, .. rest];

    internal static object? Global(string name)
    {
        nint context = Native.Checked();
        CallFrame frame = CallFrame.Rent();
        try
        {
            Variant result = default;
            Check(Native.Kinemium_VariantGetGlobal(context, frame.Text(name), &result));
            try { return Values.ToObject(&result, false); }
            finally { Native.Kinemium_VariantRelease(context, &result); }
        }
        finally { frame.Return(); }
    }

    private static readonly Dictionary<(string, string), LuaFunction> statics = [];

    internal static void Reset() => statics.Clear();

    private static LuaFunction StaticFunction(string type, string name)
    {
        if (!statics.TryGetValue((type, name), out LuaFunction? function))
        {
            LuaObject library = Global(type) as LuaObject ?? throw new KinemiumException($"{type} is not available here.");
            function = library.Get<LuaFunction>(name) ?? throw Missing($"{type}.{name}");
            statics[(type, name)] = function;
        }
        return function;
    }

    internal static T? CallStatic<T>(string type, string name, object?[] arguments) =>
        Pack<T>(CallFunction(StaticFunction(type, name), arguments));

    internal static T? GetStatic<T>(string type, string name) =>
        (Global(type) as LuaObject ?? throw new KinemiumException($"{type} is not available here.")).Get<T>(name);

    internal static LuaReference Construct(string type, string name, object?[] arguments) =>
        CallStatic<LuaObject>(type, name, arguments)?.reference
        ?? throw new KinemiumException($"{type} could not be created.");

    public override bool TryGetMember(GetMemberBinder binder, out object? result)
    {
        result = Get<object>(binder.Name);
        return true;
    }

    public override bool TrySetMember(SetMemberBinder binder, object? value)
    {
        Set(binder.Name, value);
        return true;
    }

    public override bool TryInvokeMember(InvokeMemberBinder binder, object?[]? args, out object? result)
    {
        object?[] arguments = args ?? [];
        if (this is LuaTable)
        {
            LuaFunction function = Get<object>(binder.Name) as LuaFunction
                ?? throw new KinemiumException($"The table has no function named {binder.Name}.");
            result = Pack<object>(CallFunction(function, arguments));
        }
        else result = Call<object>(binder.Name, arguments);
        return true;
    }

    public override bool TryConvert(ConvertBinder binder, out object? result)
    {
        result = Values.Change(this, binder.Type);
        return true;
    }
}

public partial class LuaObject
{
    /// <summary>Calls a method that may wait, and returns its result.</summary>
    public async Task<T> CallAsync<T>(string method, params object?[] arguments) => Pack<T>(
        await AsyncCall.Start(Get<LuaFunction>(method) ?? throw Missing(method), Join([this], arguments)))!;
}

/// <summary>A Luau function.</summary>
public sealed class LuaFunction : LuaObject
{
    internal LuaFunction(LuaReference reference) : base(reference) { }

    /// <summary>Calls a function that doesn't wait.</summary>
    public object? Invoke(params object?[] arguments) => Pack<object>(CallFunction(this, arguments));

    /// <summary>Calls a function that doesn't wait.</summary>
    public T? Invoke<T>(params object?[] arguments) => Pack<T>(CallFunction(this, arguments));

    /// <summary>Calls a function that may wait.</summary>
    public async Task<T> InvokeAsync<T>(params object?[] arguments) => Pack<T>(await AsyncCall.Start(this, arguments))!;

    /// <summary>Calls a function that may wait, and returns everything it returns.</summary>
    public Task<object?[]> InvokeAsync(params object?[] arguments) => AsyncCall.Start(this, arguments);

    public override bool TryInvoke(InvokeBinder binder, object?[]? args, out object? result)
    {
        result = Invoke(args ?? []);
        return true;
    }
}

/// <summary>A Luau table. Lists start at 1.</summary>
public sealed unsafe class LuaTable : LuaObject, IEnumerable<KeyValuePair<object, object?>>
{
    internal LuaTable(LuaReference reference) : base(reference) { }

    /// <summary>Creates an empty table.</summary>
    public LuaTable() : base(CreateReference()) { }

    private static LuaReference CreateReference()
    {
        Variant value = default;
        Check(Native.Kinemium_VariantNewTable(Native.Checked(), &value));
        return new LuaReference(value.Kind, value.Reference);
    }

    public object? this[object key]
    {
        get => Get<object>(key);
        set => Set(key, value);
    }

    /// <summary>The number of items in the list part.</summary>
    public int Length
    {
        get
        {
            Variant target = default;
            WriteTo(&target);
            ulong length;
            Check(Native.Kinemium_VariantLength(Native.Checked(), &target, &length));
            GC.KeepAlive(this);
            return (int)length;
        }
    }

    public T[] ToArray<T>() => (T[])Values.Change(this, typeof(T[]))!;
    public Dictionary<TKey, TValue> ToDictionary<TKey, TValue>() where TKey : notnull =>
        (Dictionary<TKey, TValue>)Values.Change(this, typeof(Dictionary<TKey, TValue>))!;

    private bool Next(object? key, out object? nextKey, out object? value)
    {
        nint context = Native.Checked();
        CallFrame frame = CallFrame.Rent();
        Variant foundKey = default;
        Variant foundValue = default;
        try
        {
            Variant* target = frame.Reserve();
            WriteTo(target);
            Check(Native.Kinemium_VariantNext(context, target, frame.Add(key), &foundKey, &foundValue));
            nextKey = Values.ToObject(&foundKey, false);
            value = Values.ToObject(&foundValue, false);
            return nextKey != null;
        }
        finally
        {
            Native.Kinemium_VariantRelease(context, &foundKey);
            Native.Kinemium_VariantRelease(context, &foundValue);
            frame.Return();
            GC.KeepAlive(this);
        }
    }

    public IEnumerator<KeyValuePair<object, object?>> GetEnumerator()
    {
        object? key = null;
        while (Next(key, out key, out object? value)) yield return new(key!, value);
    }

    IEnumerator IEnumerable.GetEnumerator() => GetEnumerator();

    public override bool TryGetIndex(GetIndexBinder binder, object[] indexes, out object? result)
    {
        result = Get<object>(indexes[0]);
        return true;
    }

    public override bool TrySetIndex(SetIndexBinder binder, object[] indexes, object? value)
    {
        Set(indexes[0], value);
        return true;
    }
}

/// <summary>A connection made with <see cref="Signal.Connect(Action)"/>.</summary>
public sealed class Connection : LuaObject
{
    internal Connection(LuaReference reference) : base(reference) { }
    public bool Connected => Get<bool>("Connected");
    public void Disconnect() => Call("Disconnect");
}

/// <summary>An event of an engine object.</summary>
public sealed class Signal : LuaObject
{
    internal Signal(LuaReference reference) : base(reference) { }

    /// <summary>Creates a new signal.</summary>
    public Signal() : base(Construct("Signal", "new", [])) { }

    private Connection Add(string method, Delegate callback) => Call<Connection>(method, callback)!;

    public Connection Connect(Delegate callback) => Add("Connect", callback);
    public Connection Connect(Action callback) => Add("Connect", callback);
    public Connection Connect(Func<Task> callback) => Add("Connect", callback);
    public Connection Connect<T>(Action<T> callback) => Add("Connect", callback);
    public Connection Connect<T>(Func<T, Task> callback) => Add("Connect", callback);
    public Connection Connect<T1, T2>(Action<T1, T2> callback) => Add("Connect", callback);
    public Connection Connect<T1, T2>(Func<T1, T2, Task> callback) => Add("Connect", callback);
    public Connection Connect<T1, T2, T3>(Action<T1, T2, T3> callback) => Add("Connect", callback);
    public Connection Connect<T1, T2, T3>(Func<T1, T2, T3, Task> callback) => Add("Connect", callback);
    public Connection Once(Delegate callback) => Add("Once", callback);
    public Connection Once(Action callback) => Add("Once", callback);
    public Connection Once<T>(Action<T> callback) => Add("Once", callback);

    /// <summary>Waits for the next time the event fires.</summary>
    public Task<object?[]> WaitAsync() => CallAsync<object?[]>("Wait");

    /// <summary>Waits for the next time the event fires, and returns its first value.</summary>
    public Task<T> WaitAsync<T>() => CallAsync<T>("Wait");

    public void Fire(params object?[] arguments) => Call("Fire", arguments);
}

internal static unsafe class AsyncCall
{
    private sealed class Pending(ScriptRun? owner)
    {
        internal readonly TaskCompletionSource<object?[]> Source = new();
        internal readonly ScriptRun? Owner = owner;
    }

    internal static Task<object?[]> Start(LuaObject function, object?[] arguments)
    {
        nint context = Native.Checked();
        Pending pending = new(ScriptRun.Current);
        GCHandle handle = GCHandle.Alloc(pending);
        CallFrame frame = CallFrame.Rent();
        try
        {
            Variant* target = frame.Reserve();
            function.WriteTo(target);
            int first = frame.Count;
            foreach (object? argument in arguments) frame.Add(argument);
            if (Native.Kinemium_VariantCallAsync(
                    context, target, frame[first], (uint)arguments.Length, &Completed, GCHandle.ToIntPtr(handle)) == 0)
            {
                throw new KinemiumException(Native.LastError());
            }
        }
        catch
        {
            handle.Free();
            throw;
        }
        finally { frame.Return(); GC.KeepAlive(function); GC.KeepAlive(arguments); }
        return pending.Source.Task;
    }

    [UnmanagedCallersOnly(CallConvs = [typeof(CallConvCdecl)])]
    private static void Completed(nint context, nint userData, int status, Variant* results, uint count)
    {
        GCHandle handle = GCHandle.FromIntPtr(userData);
        Pending pending = (Pending)handle.Target!;
        handle.Free();
        using ScriptRun.Scope scope = ScriptRun.Enter(pending.Owner is { Stopped: false } ? pending.Owner : null);
        try
        {
            if (status == 2)
            {
                pending.Source.TrySetCanceled();
                return;
            }
            object?[] values = new object?[count];
            for (int index = 0; index < count; index++) values[index] = Values.ToObject(results + index, true);
            if (status == 1) pending.Source.TrySetException(new KinemiumException(values.Length > 0 ? values[0]?.ToString() ?? "the call failed" : "the call failed"));
            else pending.Source.TrySetResult(values);
        }
        catch (Exception error) { pending.Source.TrySetException(error); }
    }
}

internal sealed unsafe partial class CallbackTarget
{
    private readonly Delegate callback;
    private readonly System.Reflection.MethodInvoker invoker;
    private readonly Type[] types;
    private readonly bool variadic;

    private CallbackTarget(Delegate callback)
    {
        this.callback = callback;
        System.Reflection.MethodInfo invoke = callback.GetType().GetMethod("Invoke")!;
        var parameters = invoke.GetParameters();
        var declared = callback.Method.GetParameters();
        invoker = System.Reflection.MethodInvoker.Create(invoke);
        types = [.. parameters.Select(parameter => parameter.ParameterType)];
        variadic = types.Length > 0 && types[^1] == typeof(object[])
            && (types.Length == 1 || parameters[^1].IsDefined(typeof(ParamArrayAttribute), false)
                || declared.Length > 0 && declared[^1].IsDefined(typeof(ParamArrayAttribute), false));
    }

    internal static void Create(Delegate callback, Variant* output)
    {
        nint context = Native.Checked();
        GCHandle handle = GCHandle.Alloc(new CallbackTarget(callback));
        if (Native.Kinemium_VariantNewFunction(context, &Invoked, GCHandle.ToIntPtr(handle), &Released, output) == 0)
        {
            handle.Free();
            throw new KinemiumException(Native.LastError());
        }
    }

    [UnmanagedCallersOnly(CallConvs = [typeof(CallConvCdecl)])]
    private static void Released(nint userData) => GCHandle.FromIntPtr(userData).Free();

    [UnmanagedCallersOnly(CallConvs = [typeof(CallConvCdecl)])]
    private static void Invoked(nint context, nint userData, ulong call, Variant* arguments, uint count)
    {
        CallbackTarget target = (CallbackTarget)GCHandle.FromIntPtr(userData).Target!;
        ScriptRun? owner = ScriptRun.ById(ScriptRun.CurrentNativeId());
        using ScriptRun.Scope scope = ScriptRun.Enter(owner);
        try { Finish(call, target.Run(arguments, (int)count), owner); }
        catch (Exception error) { Fail(call, error); }
    }

    private object? Run(Variant* arguments, int count)
    {
        object?[] converted = new object?[types.Length];
        int plain = variadic ? types.Length - 1 : types.Length;
        for (int index = 0; index < plain; index++)
        {
            object? value = index < count ? Values.ToObject(arguments + index, true) : null;
            converted[index] = Values.Change(value, types[index]);
        }
        if (variadic)
        {
            object?[] rest = new object?[Math.Max(count - plain, 0)];
            for (int index = 0; index < rest.Length; index++) rest[index] = Values.ToObject(arguments + plain + index, true);
            converted[plain] = rest;
        }
        switch (callback)
        {
            case Action action: action(); return null;
            case Func<Task> function: return function();
        }
        try { return invoker.Invoke(callback, converted.AsSpan()); }
        catch (System.Reflection.TargetInvocationException error) when (error.InnerException != null)
        {
            System.Runtime.ExceptionServices.ExceptionDispatchInfo.Throw(error.InnerException);
            throw;
        }
    }

    internal static void Finish(ulong call, object? result, ScriptRun? owner)
    {
        if (result is Task { IsCompletedSuccessfully: false } task)
        {
            if (owner == null) throw new KinemiumException("This function can't wait because its script has stopped.");
            Await(call, task, owner);
            return;
        }
        if (result is Task finished) result = TaskResult(finished);
        CallFrame frame = CallFrame.Rent();
        try
        {
            if (result is ITuple tuple) { for (int index = 0; index < tuple.Length; index++) frame.Add(tuple[index]); }
            else frame.Add(result);
            if (Native.Kinemium_VariantCallReturn(Native.Checked(), call, frame[0], (uint)frame.Count) == 0)
            {
                throw new KinemiumException(Native.LastError());
            }
        }
        finally { frame.Return(); GC.KeepAlive(result); }
    }

    private static object? TaskResult(Task task)
    {
        Type type = task.GetType();
        while (type != typeof(Task) && !(type.IsGenericType && type.GetGenericTypeDefinition() == typeof(Task<>))) type = type.BaseType!;
        if (type == typeof(Task) || type.GetGenericArguments()[0].Name == "VoidTaskResult") return null;
        return type.GetProperty("Result")!.GetValue(task);
    }

    internal static void Fail(ulong call, Exception error) =>
        Native.Kinemium_VariantCallFail(Native.Checked(), call, ScriptRun.Describe(error, null).Message);
}

internal sealed partial class CallbackTarget
{
    private static async void Await(ulong call, Task task, ScriptRun owner)
    {
        try
        {
            await task;
            Finish(call, TaskResult(task), owner);
        }
        catch (Exception error) { Fail(call, error); }
    }
}
