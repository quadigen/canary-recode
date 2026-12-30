using System.Security.Cryptography;
using System.Text;
using System.Text.RegularExpressions;

namespace KinemiumHost;

public sealed record PackageReference(string Name, string Version, int Line);

public sealed partial class ScriptUnit
{
    public ulong Instance { get; private init; }
    public string Name { get; private init; } = "";
    public string AssemblyName { get; private init; } = "";
    public string ScriptClass { get; private init; } = "Script";
    public string Source { get; private set; } = "";
    public string Key { get; private set; } = "";
    public Build? Ready { get; private init; }
    public List<(string Path, ScriptUnit Unit)> Modules { get; } = [];
    public List<PackageReference> Packages { get; } = [];

    [GeneratedRegex(@"^\s*#:\s*(\w+)\s+(.*?)\s*$")]
    private static partial Regex Directive();

    public static ScriptUnit Read(ulong instance, bool optimize, string? text = null) => Read(instance, optimize, [], text);

    private static ScriptUnit Read(ulong instance, bool optimize, List<ulong> parents, string? text)
    {
        Instance script = Kinemium.Instance.Wrap(instance)!;
        string name = script.Name;
        if (parents.Contains(instance)) throw new BuildFailed(instance, [new($"{name} uses itself through its #:module lines.", 1, 1)]);
        byte[] source = text != null ? Encoding.UTF8.GetBytes(text) : Bridge.Source(instance);
        string fullName = script.GetFullName()?.ToString() ?? name;
        ScriptUnit unit = new()
        {
            Instance = instance,
            Name = name,
            AssemblyName = Regex.Replace(fullName, @"[^\w.]", "_") + "." + Convert.ToHexStringLower(SHA256.HashData(Encoding.UTF8.GetBytes(fullName)))[..8],
            ScriptClass = script switch { LocalScript => "LocalScript", ModuleScript => "ModuleScript", _ => "Script" },
            Ready = Build.IsBuild(source) ? Build.Unpack(source) : null,
        };
        if (unit.Ready != null) return unit;
        unit.Parse(Encoding.UTF8.GetString(source), optimize, [.. parents, instance]);
        return unit;
    }

    private void Parse(string text, bool optimize, List<ulong> parents)
    {
        string[] lines = text.Split('\n');
        for (int index = 0; index < lines.Length; index++)
        {
            string line = lines[index].Trim();
            if (line.Length == 0 || line.StartsWith("//")) continue;
            if (!line.StartsWith('#')) break;
            if (!line.StartsWith("#:")) continue;
            Match match = Directive().Match(line);
            string value = match.Groups[2].Value;
            switch (match.Groups[1].Value)
            {
                case "module":
                    ulong found = Bridge.Resolve(Instance, value);
                    if (found == 0) throw Problem($"There is no module at '{value}'.", index);
                    if (Bridge.Language(found) != Bridge.LanguageName)
                    {
                        throw Problem($"'{value}' isn't a C# module. Use 'await Require(\"{value}\")' for modules in other languages.", index);
                    }
                    Modules.Add((value, Read(found, optimize, parents, null)));
                    break;
                case "package":
                    string[] parts = value.Split('@', 2, StringSplitOptions.TrimEntries);
                    if (parts.Length != 2 || !PackageStore.ValidName(parts[0]) || !PackageStore.ValidVersion(parts[1]))
                    {
                        throw Problem("Write the package with an exact version, such as '#:package Newtonsoft.Json@13.0.3'.", index);
                    }
                    Packages.Add(new(parts[0], parts[1], index + 1));
                    break;
                default:
                    throw Problem($"'{line}' isn't supported. Use '#:module Path' or '#:package Name@Version'.", index);
            }
            lines[index] = "";
        }
        Source = string.Join('\n', lines);
        using IncrementalHash hash = IncrementalHash.CreateHash(HashAlgorithmName.SHA256);
        foreach (string part in (string[])[
            typeof(Instance).Assembly.ManifestModule.ModuleVersionId.ToString(), Environment.Version.ToString(), AssemblyName, Name,
            ScriptClass, optimize ? "optimized with natives" : "debug with source and natives", text, .. Modules.Select(module => module.Unit.Key)])
        {
            hash.AppendData(BitConverter.GetBytes(part.Length));
            hash.AppendData(Encoding.UTF8.GetBytes(part));
        }
        Key = Convert.ToHexStringLower(hash.GetHashAndReset());
    }

    private BuildFailed Problem(string message, int index) => new(Instance, [new(message, index + 1, 1)]);
}
