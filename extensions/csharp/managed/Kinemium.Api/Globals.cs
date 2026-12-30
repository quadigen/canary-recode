using System.Text;

namespace Kinemium;

/// <summary>Names every script can use directly.</summary>
public static class Globals
{
    /// <summary>The root of the game.</summary>
    public static DataModel game => (DataModel)LuaObject.Global("game")!;

    /// <summary>The 3D world.</summary>
    public static Workspace workspace => (Workspace)LuaObject.Global("workspace")!;

    /// <summary>Luau values that every script shares.</summary>
    public static dynamic shared => LuaObject.Global("_G")!;

    /// <summary>Waits for some seconds of game time. With no value it waits for the next frame.</summary>
    public static Task<double> Wait(double seconds = 0) => ScriptRun.Delay(seconds);

    /// <summary>Writes to the output.</summary>
    public static void Print(params object?[] values) => ((LuaFunction)LuaObject.Global("print")!).Invoke(values);

    /// <summary>Writes a warning to the output.</summary>
    public static void Warn(params object?[] values) => ((LuaFunction)LuaObject.Global("warn")!).Invoke(values);

    /// <summary>Seconds of game time since the game started.</summary>
    public static double Time() => ((LuaFunction)LuaObject.Global("time")!).Invoke<double>();
}

internal sealed class OutputWriter : TextWriter
{
    [ThreadStatic] private static StringBuilder? line;

    public override Encoding Encoding => Encoding.UTF8;

    public override void Write(char value)
    {
        StringBuilder text = line ??= new();
        if (value != '\n')
        {
            if (value != '\r') text.Append(value);
            return;
        }
        string written = text.ToString();
        text.Clear();
        if (Native.Context == 0) return;
        if (Environment.CurrentManagedThreadId == Native.EngineThread) Globals.Print(written);
        else ScriptRun.All.FirstOrDefault()?.Post(_ => Globals.Print(written), null);
    }
}
