using System.Collections.Concurrent;
using System.Reflection;
using System.Runtime.Loader;

namespace KinemiumHost;

public sealed class Builder
{
    private sealed class CompilerContext(string folder) : AssemblyLoadContext("Kinemium C# compiler")
    {
        protected override Assembly? Load(AssemblyName name)
        {
            if (name.Name == "Kinemium.Host") return typeof(Builder).Assembly;
            if (name.Name == "Kinemium") return typeof(Instance).Assembly;
            string file = Path.Combine(folder, name.Name + ".dll");
            return File.Exists(file) ? LoadFromAssemblyPath(file) : null;
        }
    }

    private readonly ConcurrentDictionary<string, Build> builds = new();
    private readonly ConcurrentQueue<string> order = new();
    private readonly PackageStore packages;
    private readonly string buildFolder;
    private readonly string compilerFile;
    private readonly Lazy<ICompiler?> compiler;

    public Builder(string filesFolder, string cacheFolder)
    {
        packages = new(Path.Combine(cacheFolder, "packages"));
        buildFolder = Path.Combine(cacheFolder, "builds");
        NativeFiles.Folder = Path.Combine(cacheFolder, "natives");
        compilerFile = Path.Combine(filesFolder, "compiler", "Kinemium.Compiler.dll");
        compiler = new(() =>
        {
            if (!File.Exists(compilerFile)) return null;
            Assembly assembly = new CompilerContext(Path.GetDirectoryName(compilerFile)!).LoadFromAssemblyPath(compilerFile);
            return (ICompiler)Activator.CreateInstance(assembly.GetType("KinemiumCompiler.ScriptCompiler")!)!;
        });
    }

    public void Prune()
    {
        if (!Directory.Exists(buildFolder)) return;
        DateTime oldest = System.DateTime.UtcNow.AddDays(-14);
        foreach (string file in Directory.EnumerateFiles(buildFolder))
        {
            try { if (File.GetLastWriteTimeUtc(file) < oldest) File.Delete(file); }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
        }
    }

    public bool NeedsDownload(ScriptUnit unit) =>
        unit.Packages.Any(reference => !packages.IsReady(reference)) || unit.Modules.Any(module => NeedsDownload(module.Unit));

    public Build? Find(ScriptUnit unit)
    {
        if (unit.Ready != null) return unit.Ready;
        if (builds.TryGetValue(unit.Key, out Build? known)) return known;
        string file = Path.Combine(buildFolder, unit.Key);
        if (!File.Exists(file)) return null;
        try
        {
            Build build = Build.Unpack(File.ReadAllBytes(file));
            if (build.Natives.Any(native => native.Path != "" && !File.Exists(native.Path))) return null;
            File.SetLastWriteTimeUtc(file, System.DateTime.UtcNow);
            Remember(unit.Key, build);
            return build;
        }
        catch (Exception error) when (error is IOException or InvalidDataException or InvalidOperationException or UnauthorizedAccessException)
        {
            return null;
        }
    }

    private void Remember(string key, Build build)
    {
        if (!builds.TryAdd(key, build)) return;
        order.Enqueue(key);
        while (builds.Count > 256 && order.TryDequeue(out string? old)) builds.TryRemove(old, out _);
    }

    private async Task<(CompileRequest Request, List<PackageFile> Packages, List<NativeFile> Natives)> Prepare(ScriptUnit unit, bool optimize)
    {
        List<Build> modules = [];
        foreach (var (_, module) in unit.Modules) await Collect(module, modules, optimize);
        HashSet<string> shared = [.. modules.SelectMany(module => module.Packages).Select(package => package.Name)];
        IReadOnlyList<PackageFile> resolved;
        IReadOnlyList<NativeFile> natives;
        try { (resolved, natives) = await packages.Resolve(unit.Packages); }
        catch (KinemiumException error)
        {
            throw new BuildFailed(unit.Instance, [new(error.Message, unit.Packages[0].Line, 1)]);
        }
        List<PackageFile> files = [.. resolved.Where(package => !shared.Contains(package.Name))];
        return (new(
            unit.AssemblyName, unit.Name + ".cs", unit.Source, unit.ScriptClass, optimize,
            [.. Bridge.RuntimeFiles(), typeof(Instance).Assembly.Location],
            [.. modules.Select(module => module.Assembly), .. modules.SelectMany(module => module.Packages).DistinctBy(package => package.Name).Select(package => package.Data),
                .. files.Select(package => package.Data)]), files, [.. natives.Where(file =>
                (optimize || file.Platform == NativeFiles.Host) &&
                !modules.Any(module => module.Natives.Any(known => known.Platform == file.Platform && known.Name == file.Name)))]);
    }

    public bool HasCompiler => File.Exists(compilerFile);

    public async Task<IReadOnlyList<Problem>> Check(ScriptUnit unit) =>
        compiler.Value!.Check((await Prepare(unit, false)).Request);

    public async Task<IReadOnlyList<Suggestion>> Complete(ScriptUnit unit, int position) =>
        compiler.Value!.Complete((await Prepare(unit, false)).Request, position);

    public async Task<Build> Make(ScriptUnit unit, bool optimize)
    {
        foreach (var (_, module) in unit.Modules) await Make(module, optimize);
        if (Find(unit) is { } known) return known;
        ICompiler tool = compiler.Value ?? throw new BuildFailed(
            unit.Instance, [new("This game was exported without the C# compiler, so it can only run scripts that were in it when it was exported.", 0, 0)]);
        (CompileRequest request, List<PackageFile> files, List<NativeFile> natives) = await Prepare(unit, optimize);
        (byte[] assembly, byte[] symbols) = tool.Compile(unit.Instance, request);
        Build build = new()
        {
            AssemblyName = unit.AssemblyName,
            Assembly = assembly,
            Symbols = symbols,
            Modules = [.. unit.Modules.Select(module => new ModuleLink(module.Path, module.Unit.Ready?.AssemblyName ?? module.Unit.AssemblyName))],
            Packages = files,
            Natives = optimize ? [.. natives.Select(file => file with { Path = "", Data = File.ReadAllBytes(file.Path) })] : natives,
        };
        Remember(unit.Key, build);
        Save(unit.Key, build);
        return build;
    }

    private async Task Collect(ScriptUnit unit, List<Build> modules, bool optimize)
    {
        foreach (var (_, module) in unit.Modules) await Collect(module, modules, optimize);
        Build build = await Make(unit, optimize);
        if (!modules.Any(other => other.AssemblyName == build.AssemblyName)) modules.Add(build);
    }

    private void Save(string key, Build build)
    {
        string temporary = Path.Combine(buildFolder, $"{key}.{Guid.NewGuid():N}");
        try
        {
            Directory.CreateDirectory(buildFolder);
            File.WriteAllBytes(temporary, build.Pack());
            File.Move(temporary, Path.Combine(buildFolder, key), true);
        }
        catch (Exception error) when (error is IOException or UnauthorizedAccessException) { }
    }
}
