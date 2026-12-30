using System.Runtime.InteropServices;
using System.Text.Json;

namespace Kinemium;

public unsafe partial class Instance
{
    private static readonly Dictionary<ulong, WeakReference<Instance>> cache = [];
    private static readonly Dictionary<string, string> bases = [];
    private static int pruneAt = 1024;

    private readonly ulong handle;

    protected internal Instance(Handle handle) : base(null)
    {
        this.handle = handle.Value;
        cache[this.handle] = new WeakReference<Instance>(this);
    }

    internal ulong HandleValue => handle;

    internal override void WriteTo(Variant* output)
    {
        output->Kind = VariantKind.Instance;
        output->Instance = handle;
    }

    private protected static Handle Create(string className)
    {
        Instance made = CallStatic<Instance>("Instance", "new", [className])
            ?? throw new KinemiumException($"{className} could not be created.");
        return new Handle(made.handle);
    }

    /// <summary>Creates an instance of any class, including your own custom classes.</summary>
    public static Instance New(string className, Instance? parent = null) =>
        CallStatic<Instance>("Instance", "new", [className, parent])
        ?? throw new KinemiumException($"{className} could not be created.");

    internal static Instance? Wrap(ulong handle)
    {
        if (handle == 0) return null;
        if (cache.TryGetValue(handle, out var weak) && weak.TryGetTarget(out Instance? known)) return known;
        if (cache.Count >= pruneAt)
        {
            foreach (ulong key in cache.Where(entry => !entry.Value.TryGetTarget(out _)).Select(entry => entry.Key).ToArray()) cache.Remove(key);
            pruneAt = Math.Max(1024, cache.Count * 2);
        }
        Variant target = new() { Kind = VariantKind.Instance, Instance = handle };
        Variant result = default;
        CallFrame frame = CallFrame.Rent();
        string className;
        try
        {
            Check(Native.Kinemium_VariantGet(Native.Checked(), &target, frame.AddText("ClassName"), &result));
            className = (string?)Values.ToObject(&result, false) ?? "Instance";
            Native.Kinemium_VariantRelease(Native.Context, &result);
        }
        finally { frame.Return(); }
        return Factory(className)(new Handle(handle));
    }

    private static Func<Handle, Instance> Factory(string className)
    {
        string? name = className;
        for (int depth = 0; name != null && depth < 64; depth++)
        {
            if (GeneratedTypes.Instances.TryGetValue(name, out var create)) return create;
            name = BaseOf(name);
        }
        return static handle => new Instance(handle);
    }

    private static string? BaseOf(string className)
    {
        if (bases.TryGetValue(className, out string? known)) return known;
        string? json = Native.CopyString(static (buffer, capacity) => (long)Native.Kinemium_CopyAPIJSON(Native.Checked(), (byte*)buffer, capacity));
        if (json == null) return null;
        using JsonDocument document = JsonDocument.Parse(json);
        foreach (JsonElement entry in document.RootElement.GetProperty("classes").EnumerateArray())
        {
            if (entry.TryGetProperty("base", out JsonElement parent)) bases[entry.GetProperty("name").GetString()!] = parent.GetString()!;
        }
        return bases.GetValueOrDefault(className);
    }

    internal new static void Reset()
    {
        cache.Clear();
        bases.Clear();
    }

    /// <summary>Reads or changes a property, or finds a child, by name.</summary>
    public object? this[string name]
    {
        get => Get<object>(name);
        set => Set(name, value);
    }

    public T? FindFirstChild<T>(string name, bool recursive = false) where T : Instance =>
        Call<Instance>("FindFirstChild", name, recursive) as T;


    public T? FindFirstChildOfClass<T>() where T : Instance => Call<Instance>("FindFirstChildOfClass", typeof(T).Name) as T;

    public T? FindFirstAncestorOfClass<T>() where T : Instance => Call<Instance>("FindFirstAncestorOfClass", typeof(T).Name) as T;

    public override bool Equals(object? other) => other is Instance instance && instance.handle == handle;
    public override int GetHashCode() => handle.GetHashCode();
    public override string ToString() => Get<string>("Name") ?? "Instance";
    public static bool operator ==(Instance? left, Instance? right) => left is null ? right is null : left.Equals(right);
    public static bool operator !=(Instance? left, Instance? right) => !(left == right);
}

public partial class Instance
{
    public async Task<T> WaitForChildAsync<T>(string name) where T : Instance =>
        await CallAsync<Instance>("WaitForChild", name) as T
        ?? throw new KinemiumException($"{name} is not a {typeof(T).Name}.");
}

public partial class DataModel
{
    /// <summary>Returns a service, such as <c>game.GetService&lt;Players&gt;()</c>.</summary>
    public T GetService<T>() where T : Instance =>
        Call<Instance>("GetService", typeof(T).Name) as T ?? throw new KinemiumException($"{typeof(T).Name} is not a service.");
}
