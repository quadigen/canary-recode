using System.Reflection;
using System.Runtime.CompilerServices;
using System.Runtime.InteropServices;
using System.Text;

namespace Kinemium;

internal enum VariantKind
{
    Nil = 0, Boolean = 1, Number = 2, String = 3, Vector3 = 4, Instance = 5, Other = 6, Color3 = 7,
    Integer = 8, Vector2 = 9, UDim = 10, UDim2 = 11, NumberRange = 12, CFrame = 15, Rect = 16,
    EnumItem = 17, Buffer = 18, Datatype = 19, Table = 20, Function = 21, Signal = 22,
}

[StructLayout(LayoutKind.Sequential)]
internal unsafe struct Variant
{
    public VariantKind Kind;
    public uint Owned;
    public byte Boolean;
    public double Number;
    public long Integer;
    public fixed double Components[12];
    public ulong Instance;
    public ulong Reference;
    public byte* Text;
    public ulong TextLength;
    public byte* TypeName;
}

internal static unsafe partial class Native
{
    private const string Library = "kinemium-engine";

    internal static nint Context;
    internal static int EngineThread;

    static Native()
    {
        NativeLibrary.SetDllImportResolver(
            typeof(Native).Assembly,
            static (name, _, _) => name == Library ? NativeLibrary.GetMainProgramHandle() : 0);
    }

    internal static nint Checked()
    {
        if (Context == 0) throw new InvalidOperationException("The C# extension is not running.");
        if (Environment.CurrentManagedThreadId != EngineThread)
        {
            throw new InvalidOperationException(
                "Engine objects can only be used on the game's main thread. Return to it with 'await MainThread()'.");
        }
        return Context;
    }

    internal static string LastError()
    {
        ulong size = Kinemium_CopyLastError(Context, null, 0);
        if (size == 0) return "the engine refused the call";
        byte[] buffer = new byte[size + 1];
        fixed (byte* pointer = buffer) Kinemium_CopyLastError(Context, pointer, (ulong)buffer.Length);
        return Encoding.UTF8.GetString(buffer, 0, (int)size);
    }

    internal static string? CopyString(Func<nint, ulong, long> copy)
    {
        long size = copy(0, 0);
        if (size < 0) return null;
        byte[] buffer = new byte[size + 1];
        fixed (byte* pointer = buffer) copy((nint)pointer, (ulong)buffer.Length);
        return Encoding.UTF8.GetString(buffer, 0, (int)size);
    }

    [LibraryImport(Library)]
    internal static partial ulong Kinemium_CopyLastError(nint context, byte* buffer, ulong capacity);
    [LibraryImport(Library)]
    internal static partial ulong Kinemium_SetCurrentScript(nint context, ulong script);
    [LibraryImport(Library, StringMarshalling = StringMarshalling.Utf8)]
    internal static partial byte Kinemium_ReportScriptError(nint context, ulong instance, string message, uint line, uint column);
    [LibraryImport(Library, StringMarshalling = StringMarshalling.Utf8)]
    internal static partial ulong Kinemium_ResolveModule(nint context, ulong instance, string path);
    [LibraryImport(Library)]
    internal static partial long Kinemium_CopyScriptLanguage(nint context, ulong instance, byte* buffer, ulong capacity);
    [LibraryImport(Library)]
    internal static partial long Kinemium_CopyScriptSource(nint context, ulong instance, byte* buffer, ulong capacity);
    [LibraryImport(Library)]
    internal static partial ulong Kinemium_CopyAPIJSON(nint context, byte* buffer, ulong capacity);
    [LibraryImport(Library)]
    internal static partial byte Kinemium_SetExportedScript(nint context, byte* data, ulong length);
    [LibraryImport(Library)]
    internal static partial byte Kinemium_RegisterScriptLanguage(nint context, void* description);
    [LibraryImport(Library)]
    internal static partial byte Kinemium_SetScriptAssistant(nint context, byte* name, Variant* function);
    [LibraryImport(Library)]
    internal static partial void Kinemium_VariantRelease(nint context, Variant* value);
    [LibraryImport(Library)]
    internal static partial byte Kinemium_VariantCopy(nint context, Variant* value, Variant* output);
    [LibraryImport(Library)]
    internal static partial byte Kinemium_VariantGetGlobal(nint context, byte* name, Variant* output);
    [LibraryImport(Library)]
    internal static partial byte Kinemium_VariantGet(nint context, Variant* target, Variant* key, Variant* output);
    [LibraryImport(Library)]
    internal static partial byte Kinemium_VariantSet(nint context, Variant* target, Variant* key, Variant* value);
    [LibraryImport(Library)]
    internal static partial byte Kinemium_VariantNewTable(nint context, Variant* output);
    [LibraryImport(Library)]
    internal static partial byte Kinemium_VariantLength(nint context, Variant* table, ulong* output);
    [LibraryImport(Library)]
    internal static partial byte Kinemium_VariantNext(nint context, Variant* table, Variant* key, Variant* nextKey, Variant* value);
    [LibraryImport(Library)]
    internal static partial byte Kinemium_VariantCall(nint context, Variant* function, Variant* arguments, uint count, Variant* results, uint capacity, uint* returned);
    [LibraryImport(Library)]
    internal static partial byte Kinemium_VariantCallMethod(nint context, Variant* target, byte* method, Variant* arguments, uint count, Variant* results, uint capacity, uint* returned);
    [LibraryImport(Library)]
    internal static partial byte Kinemium_VariantCallAsync(nint context, Variant* function, Variant* arguments, uint count, delegate* unmanaged[Cdecl]<nint, nint, int, Variant*, uint, void> completion, nint userData);
    [LibraryImport(Library)]
    internal static partial byte Kinemium_VariantNewFunction(nint context, delegate* unmanaged[Cdecl]<nint, nint, ulong, Variant*, uint, void> callback, nint userData, delegate* unmanaged[Cdecl]<nint, void> release, Variant* output);
    [LibraryImport(Library)]
    internal static partial byte Kinemium_VariantCallReturn(nint context, ulong call, Variant* values, uint count);
    [LibraryImport(Library, StringMarshalling = StringMarshalling.Utf8)]
    internal static partial byte Kinemium_VariantCallFail(nint context, ulong call, string message);
}

/// <summary>An error raised by the engine or by a script in another language.</summary>
public sealed class KinemiumException(string message) : Exception(message);
