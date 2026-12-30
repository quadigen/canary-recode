using System.Collections.Concurrent;
using System.IO.Compression;
using System.Reflection;
using System.Reflection.PortableExecutable;
using System.Text.RegularExpressions;
using System.Xml.Linq;

namespace KinemiumHost;

public sealed partial class PackageStore(string folder)
{
    private const long MaxPackageSize = 256L << 20;

    private static readonly string[] frameworks =
    [
        "net10.0", "net9.0", "net8.0", "net7.0", "net6.0", "net5.0", "netcoreapp3.1", "netcoreapp3.0", "netcoreapp2.2",
        "netcoreapp2.1", "netcoreapp2.0", "netcoreapp1.1", "netcoreapp1.0", "netstandard2.1", "netstandard2.0",
        "netstandard1.6", "netstandard1.5", "netstandard1.4", "netstandard1.3", "netstandard1.2", "netstandard1.1", "netstandard1.0",
    ];

    private static readonly HttpClient client = new() { Timeout = TimeSpan.FromMinutes(2) };
    private static readonly HashSet<string> provided = [.. Bridge.RuntimeFiles().Select(Path.GetFileNameWithoutExtension).OfType<string>()];
    private readonly ConcurrentDictionary<string, Lazy<Task<Package>>> loading = new();

    private sealed record Package(string Name, string Version, IReadOnlyList<(string Name, string Version)> Needs, IReadOnlyList<string> Files, string Folder);

    [GeneratedRegex(@"^\w[\w.-]{0,99}$")]
    private static partial Regex NamePattern();
    [GeneratedRegex(@"^\d+(\.\d+){1,3}(-[0-9A-Za-z.-]+)?$")]
    private static partial Regex VersionPattern();

    public static bool ValidName(string name) => NamePattern().IsMatch(name) && !name.Contains("..");
    public static bool ValidVersion(string version) => VersionPattern().IsMatch(version) && !version.Contains("..");

    public bool IsReady(PackageReference reference) => Directory.Exists(FolderOf(reference.Name, Normalize(reference.Version)));

    public async Task<(IReadOnlyList<PackageFile> Files, IReadOnlyList<NativeFile> Natives)> Resolve(IEnumerable<PackageReference> references)
    {
        Dictionary<string, Package> chosen = new(StringComparer.OrdinalIgnoreCase);
        Queue<(string Name, string Version)> wanted = new(references.Select(reference => (reference.Name, reference.Version)));
        while (wanted.TryDequeue(out var next))
        {
            string version = Normalize(next.Version);
            if (chosen.TryGetValue(next.Name, out Package? known) && Compare(known.Version, version) >= 0) continue;
            Package package = await loading.GetOrAdd(
                $"{next.Name.ToLowerInvariant()}/{version}", _ => new(() => Load(next.Name, version))).Value;
            chosen[next.Name] = package;
            foreach (var need in package.Needs) wanted.Enqueue(need);
        }
        Dictionary<string, PackageFile> files = new(StringComparer.OrdinalIgnoreCase);
        foreach (string file in chosen.Values.OrderBy(package => package.Name, StringComparer.OrdinalIgnoreCase).SelectMany(package => package.Files))
        {
            string name = Path.GetFileNameWithoutExtension(file);
            if (!provided.Contains(name)) files.TryAdd(name, new(name, await File.ReadAllBytesAsync(file)));
        }
        List<NativeFile> natives = [];
        foreach (string platform in NativeFiles.Platforms.Keys)
        {
            foreach (Package package in chosen.Values.OrderBy(package => package.Name, StringComparer.OrdinalIgnoreCase))
            {
                string natively = Path.Combine(package.Folder, "natives", platform);
                if (!Directory.Exists(natively)) continue;
                natives.AddRange(Directory.GetFiles(natively).Order(StringComparer.Ordinal)
                    .Where(file => !natives.Any(known => known.Platform == platform && known.Name == Path.GetFileName(file)))
                    .Select(file => new NativeFile(platform, Path.GetFileName(file), file, [])));
            }
        }
        return ([.. files.Values.OrderBy(file => file.Name, StringComparer.Ordinal)], natives);
    }

    private string FolderOf(string name, string version) => Path.Combine(folder, name.ToLowerInvariant(), version);

    private async Task<Package> Load(string name, string version)
    {
        string target = FolderOf(name, version);
        try
        {
            if (!Directory.Exists(target)) await Download(name, version, target);
        }
        catch
        {
            loading.TryRemove($"{name.ToLowerInvariant()}/{version}", out _);
            throw;
        }
        var needs = File.ReadAllLines(Path.Combine(target, "needs.txt")).Select(line => line.Split(' ')).Select(part => (part[0], part[1]));
        return new(name, version, [.. needs], [.. Directory.GetFiles(target, "*.dll").Order(StringComparer.Ordinal)], target);
    }

    private static async Task Download(string name, string version, string target)
    {
        string id = name.ToLowerInvariant();
        byte[]? data = null;
        for (int attempt = 1; data == null; attempt++)
        {
            try { data = await Fetch(name, version, id); }
            catch (Exception error) when (error is HttpRequestException or IOException or TaskCanceledException)
            {
                if (attempt == 3) throw new KinemiumException($"The package {name} {version} could not be downloaded: {error.Message}");
                await Task.Delay(attempt * 500);
            }
        }
        string temporary = $"{target}.{Guid.NewGuid():N}";
        Directory.CreateDirectory(temporary);
        try
        {
            using ZipArchive archive = new(new MemoryStream(data));
            Extract(archive, name, version, temporary);
            try { Directory.Move(temporary, target); }
            catch (IOException) when (Directory.Exists(target)) { }
        }
        finally
        {
            if (Directory.Exists(temporary)) Directory.Delete(temporary, true);
        }
    }

    private static async Task<byte[]> Fetch(string name, string version, string id)
    {
        using HttpResponseMessage response = await client.GetAsync(
            $"https://api.nuget.org/v3-flatcontainer/{id}/{version}/{id}.{version}.nupkg", HttpCompletionOption.ResponseHeadersRead);
        if (response.StatusCode == System.Net.HttpStatusCode.NotFound) throw new KinemiumException($"NuGet has no package {name} {version}.");
        response.EnsureSuccessStatusCode();
        if (response.Content.Headers.ContentLength > MaxPackageSize) throw new KinemiumException($"The package {name} {version} is too large.");
        return await response.Content.ReadAsByteArrayAsync();
    }

    private static void Extract(ZipArchive archive, string name, string version, string target)
    {
        var libraries = archive.Entries
            .Select(entry => (Entry: entry, Parts: entry.FullName.Replace('\\', '/').Split('/')))
            .Where(item => item.Parts.Length == 3 && item.Parts[0].Equals("lib", StringComparison.OrdinalIgnoreCase))
            .ToLookup(item => item.Parts[1].ToLowerInvariant());
        string? framework = frameworks.FirstOrDefault(libraries.Contains);
        if (framework == null && libraries.Count > 0) throw new KinemiumException($"The package {name} {version} doesn't support .NET 10.");
        long total = 0;
        var natives = archive.Entries
            .Select(entry => (Entry: entry, Parts: entry.FullName.Replace('\\', '/').Split('/')))
            .Where(item => item.Parts.Length == 4 && item.Parts[3] != "" &&
                item.Parts[0].Equals("runtimes", StringComparison.OrdinalIgnoreCase) && item.Parts[2].Equals("native", StringComparison.OrdinalIgnoreCase))
            .ToLookup(item => item.Parts[1].ToLowerInvariant());
        foreach (var (platform, fallbacks) in NativeFiles.Platforms)
        {
            if (fallbacks.FirstOrDefault(natives.Contains) is not { } best) continue;
            string natively = Path.Combine(target, "natives", platform);
            Directory.CreateDirectory(natively);
            foreach (var (entry, parts) in natives[best])
            {
                if (parts[3].EndsWith(".pdb", StringComparison.OrdinalIgnoreCase)) continue;
                total += entry.Length;
                if (total > MaxPackageSize) throw new KinemiumException($"The package {name} {version} is too large.");
                entry.ExtractToFile(Path.Combine(natively, Path.GetFileName(parts[3])));
            }
        }
        foreach (var (entry, parts) in framework == null ? [] : libraries[framework])
        {
            if (!parts[2].EndsWith(".dll", StringComparison.OrdinalIgnoreCase)) continue;
            total += entry.Length;
            if (total > MaxPackageSize) throw new KinemiumException($"The package {name} {version} is too large.");
            entry.ExtractToFile(Path.Combine(target, Path.GetFileName(parts[2])));
        }
        ZipArchiveEntry manifest = archive.Entries.First(entry => entry.FullName.EndsWith(".nuspec", StringComparison.OrdinalIgnoreCase));
        using Stream stream = manifest.Open();
        XElement? dependencies = XDocument.Load(stream).Descendants().FirstOrDefault(node => node.Name.LocalName == "dependencies");
        List<XElement> groups = dependencies?.Elements().Where(node => node.Name.LocalName == "group").ToList() ?? [];
        XElement? selected = groups.Count == 0 ? dependencies : groups
            .Select(group => (Group: group, Rank: Rank((string?)group.Attribute("targetFramework"))))
            .Where(item => item.Rank >= 0).OrderBy(item => item.Rank).Select(item => item.Group).FirstOrDefault();
        List<string> needs = [];
        foreach (XElement need in selected?.Elements().Where(node => node.Name.LocalName == "dependency") ?? [])
        {
            string id = (string?)need.Attribute("id") ?? "";
            string range = ((string?)need.Attribute("version") ?? "").Trim('[', '(', ']', ')').Split(',')[0].Trim();
            if (provided.Contains(id) || id == "NETStandard.Library" || id.StartsWith("Microsoft.NETCore.")) continue;
            if (!ValidName(id) || !Regex.IsMatch(range, @"^\d+(\.\d+){0,3}(-[0-9A-Za-z.-]+)?$")) throw new KinemiumException($"The package {name} {version} has a dependency on {id} without a usable version.");
            needs.Add($"{id} {range}");
        }
        File.WriteAllLines(Path.Combine(target, "needs.txt"), needs);
    }

    private static int Rank(string? framework)
    {
        if (string.IsNullOrEmpty(framework)) return frameworks.Length;
        string name = framework.TrimStart('.').ToLowerInvariant().Replace("netcoreapp5.0", "net5.0");
        return Array.IndexOf(frameworks, name);
    }

    private static string Normalize(string version)
    {
        string[] halves = version.Split('+')[0].Split('-', 2);
        List<int> numbers = [.. halves[0].Split('.').Select(int.Parse)];
        while (numbers.Count < 3) numbers.Add(0);
        if (numbers.Count == 4 && numbers[3] == 0) numbers.RemoveAt(3);
        return string.Join('.', numbers) + (halves.Length > 1 ? "-" + halves[1].ToLowerInvariant() : "");
    }

    private static int Compare(string left, string right)
    {
        string[] a = left.Split('-', 2), b = right.Split('-', 2);
        int order = Version.Parse(a[0]).CompareTo(Version.Parse(b[0]));
        if (order != 0) return order;
        if (a.Length != b.Length) return b.Length.CompareTo(a.Length);
        return a.Length == 1 ? 0 : string.CompareOrdinal(a[1], b[1]);
    }
}
