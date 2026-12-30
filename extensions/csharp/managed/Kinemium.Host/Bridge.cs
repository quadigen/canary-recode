using System.Runtime.InteropServices;
using System.Text;

namespace KinemiumHost;

internal static unsafe class Bridge
{
    internal const string LanguageName = "C#";

    internal static byte[] Source(ulong instance)
    {
        long size = Native.Kinemium_CopyScriptSource(Native.Checked(), instance, null, 0);
        if (size < 0) throw new KinemiumException(Native.LastError());
        byte[] buffer = new byte[size + 1];
        fixed (byte* pointer = buffer) Native.Kinemium_CopyScriptSource(Native.Context, instance, pointer, (ulong)buffer.Length);
        return buffer[..(int)size];
    }

    internal static ulong Resolve(ulong instance, string path) => Native.Kinemium_ResolveModule(Native.Checked(), instance, path);

    internal static string? Language(ulong instance) => Native.CopyString(
        (buffer, capacity) => Native.Kinemium_CopyScriptLanguage(Native.Checked(), instance, (byte*)buffer, capacity));

    internal static IEnumerable<string> RuntimeFiles() =>
        ((string)AppContext.GetData("TRUSTED_PLATFORM_ASSEMBLIES")!).Split(Path.PathSeparator, StringSplitOptions.RemoveEmptyEntries);

    internal static void Report(BuildFailed failure)
    {
        foreach (Problem problem in failure.Problems.Take(20))
        {
            Native.Kinemium_ReportScriptError(Native.Checked(), failure.Instance, problem.Message, (uint)problem.Line, (uint)problem.Column);
        }
    }

    internal static bool Export(byte[] data)
    {
        fixed (byte* pointer = data) return Native.Kinemium_SetExportedScript(Native.Checked(), pointer, (ulong)data.Length) != 0;
    }
}

[StructLayout(LayoutKind.Sequential)]
internal unsafe struct ScriptInfo
{
    public uint Size;
    public int Kind;
    public uint Side;
    public ulong Script;
    public ulong Instance;
    public ulong Revision;
    public byte* Name;
    public byte* Source;
    public ulong SourceLength;
}

[StructLayout(LayoutKind.Sequential)]
internal unsafe struct LanguageDescription
{
    public uint Size;
    public uint Major;
    public uint Minor;
    public byte* Name;
    public nint UserData;
    public delegate* unmanaged[Cdecl]<nint, nint, ScriptInfo*, byte> Start;
    public delegate* unmanaged[Cdecl]<nint, nint, ulong, void> Stop;
    public delegate* unmanaged[Cdecl]<nint, nint, ScriptInfo*, ulong, void> LoadModule;
    public delegate* unmanaged[Cdecl]<nint, nint, ScriptInfo*, byte> Compile;
    public delegate* unmanaged[Cdecl]<nint, nint, ScriptInfo*, byte> Reload;
    public delegate* unmanaged[Cdecl]<nint, nint, uint, double, void> Step;
    public delegate* unmanaged[Cdecl]<nint, nint, ScriptInfo*, byte> Export;
}
