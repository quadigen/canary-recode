using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Text;

namespace KinemiumHost;

public sealed record NativeFile(string Platform, string Name, string Path, byte[] Data);

public static class NativeFiles
{
    public static readonly IReadOnlyDictionary<string, string[]> Platforms = new Dictionary<string, string[]>
    {
        ["win-x64"] = ["win-x64", "win", "any"],
        ["osx-arm64"] = ["osx-arm64", "osx", "unix-arm64", "unix", "any"],
        ["linux-x64"] = ["linux-x64", "linux", "unix-x64", "unix", "any"],
    };

    public static string Host { get; } = OperatingSystem.IsWindows() ? "win-x64" : OperatingSystem.IsMacOS() ? "osx-arm64" : "linux-x64";

    internal static string Folder { get; set; } = "";

    internal static nint Load(IReadOnlyList<NativeFile> files, string name)
    {
        if (files.Count == 0 || name.AsSpan().IndexOfAny('/', '\\') >= 0) return 0;
        string extension = OperatingSystem.IsWindows() ? ".dll" : OperatingSystem.IsMacOS() ? ".dylib" : ".so";
        foreach (string candidate in new[] { name, name + extension, "lib" + name, "lib" + name + extension })
        {
            NativeFile? file = files.FirstOrDefault(file => file.Platform == Host && file.Name.Equals(candidate, StringComparison.OrdinalIgnoreCase));
            if (file != null) return NativeLibrary.Load(file.Path != "" ? file.Path : Unpacked(files, file));
        }
        return 0;
    }

    private static string Unpacked(IReadOnlyList<NativeFile> files, NativeFile wanted)
    {
        List<NativeFile> own = [.. files.Where(file => file.Platform == Host && file.Path == "")];
        using IncrementalHash hash = IncrementalHash.CreateHash(HashAlgorithmName.SHA256);
        foreach (NativeFile file in own)
        {
            hash.AppendData(Encoding.UTF8.GetBytes($"{file.Name}:{file.Data.Length}\n"));
            hash.AppendData(file.Data);
        }
        string target = Path.Combine(Folder, Convert.ToHexStringLower(hash.GetHashAndReset()));
        if (own.All(file => new FileInfo(Path.Combine(target, file.Name)) is { Exists: true } known && known.Length == file.Data.Length))
        {
            return Path.Combine(target, wanted.Name);
        }
        if (Directory.Exists(target)) target += $".{Guid.NewGuid():N}";
        string temporary = $"{target}.{Guid.NewGuid():N}";
        Directory.CreateDirectory(temporary);
        try
        {
            foreach (NativeFile file in own) File.WriteAllBytes(Path.Combine(temporary, file.Name), file.Data);
            try { Directory.Move(temporary, target); }
            catch (IOException) when (Directory.Exists(target)) { }
        }
        finally
        {
            if (Directory.Exists(temporary)) Directory.Delete(temporary, true);
        }
        return Path.Combine(target, wanted.Name);
    }
}
