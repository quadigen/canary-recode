using System.IO.Compression;
using System.Text;

namespace KinemiumHost;

public sealed record PackageFile(string Name, byte[] Data);
public sealed record ModuleLink(string Path, string Assembly);

public sealed class Build
{
    private static readonly byte[] magic = "\0KinemiumCSharp1"u8.ToArray();

    public required string AssemblyName { get; init; }
    public required byte[] Assembly { get; init; }
    public required byte[] Symbols { get; init; }
    public required IReadOnlyList<ModuleLink> Modules { get; init; }
    public required IReadOnlyList<PackageFile> Packages { get; init; }
    public required IReadOnlyList<NativeFile> Natives { get; init; }

    public static bool IsBuild(ReadOnlySpan<byte> data) => data.StartsWith(magic);

    public byte[] Pack()
    {
        using MemoryStream output = new();
        output.Write(magic);
        using (BrotliStream compressed = new(output, CompressionLevel.Optimal, true))
        using (BinaryWriter writer = new(compressed, Encoding.UTF8))
        {
            writer.Write(AssemblyName);
            Bytes(writer, Assembly);
            Bytes(writer, Symbols);
            writer.Write(Modules.Count);
            foreach (ModuleLink module in Modules) { writer.Write(module.Path); writer.Write(module.Assembly); }
            writer.Write(Packages.Count);
            foreach (PackageFile package in Packages) { writer.Write(package.Name); Bytes(writer, package.Data); }
            writer.Write(Natives.Count);
            foreach (NativeFile file in Natives)
            {
                writer.Write(file.Platform);
                writer.Write(file.Name);
                writer.Write(file.Path);
                Bytes(writer, file.Data);
            }
        }
        return output.ToArray();
    }

    public static Build Unpack(ReadOnlySpan<byte> data)
    {
        using MemoryStream input = new(data[magic.Length..].ToArray());
        using BrotliStream compressed = new(input, CompressionMode.Decompress);
        using BinaryReader reader = new(compressed, Encoding.UTF8);
        return new Build
        {
            AssemblyName = reader.ReadString(),
            Assembly = Bytes(reader),
            Symbols = Bytes(reader),
            Modules = [.. Enumerable.Range(0, reader.ReadInt32()).Select(_ => new ModuleLink(reader.ReadString(), reader.ReadString()))],
            Packages = [.. Enumerable.Range(0, reader.ReadInt32()).Select(_ => new PackageFile(reader.ReadString(), Bytes(reader)))],
            Natives = [.. Enumerable.Range(0, reader.ReadInt32()).Select(_ => new NativeFile(reader.ReadString(), reader.ReadString(), reader.ReadString(), Bytes(reader)))],
        };
    }

    private static void Bytes(BinaryWriter writer, byte[] data)
    {
        writer.Write(data.Length);
        writer.Write(data);
    }

    private static byte[] Bytes(BinaryReader reader)
    {
        int length = reader.ReadInt32();
        byte[] data = reader.ReadBytes(length);
        return data.Length == length ? data : throw new EndOfStreamException("The compiled script is damaged.");
    }
}

public sealed record Problem(string Message, int Line, int Column, int EndLine = 0, int EndColumn = 0, bool Warning = false);

public sealed class BuildFailed(ulong instance, IReadOnlyList<Problem> problems) : Exception(problems[0].Message)
{
    public ulong Instance { get; } = instance;
    public IReadOnlyList<Problem> Problems { get; } = problems;
}

public sealed record CompileRequest(
    string AssemblyName, string FileName, string Source, string ScriptClass, bool Optimize,
    IReadOnlyList<string> Files, IReadOnlyList<byte[]> Images);

public sealed record Suggestion(string Name, string Kind, string Detail, string Documentation);

public interface ICompiler
{
    (byte[] Assembly, byte[] Symbols) Compile(ulong instance, CompileRequest request);
    IReadOnlyList<Problem> Check(CompileRequest request);
    IReadOnlyList<Suggestion> Complete(CompileRequest request, int position);
}

public static class ApiInfo
{
    public static string Aliases => GeneratedTypes.Aliases;
}
