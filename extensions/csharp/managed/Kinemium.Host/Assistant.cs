using System.Text;

namespace KinemiumHost;

internal static class Assistant
{
    internal static unsafe void Register(Builder builder, byte* language)
    {
        _ = new ScriptRun(0, 0, Bridge.LanguageName);
        Func<string, Instance, string, double, Task<object?>> answer = (request, script, source, position) => Answer(builder, request, script, source, (int)position);
        CallFrame frame = CallFrame.Rent();
        try { Native.Kinemium_SetScriptAssistant(Native.Context, language, frame.Add(answer)); }
        finally { frame.Return(); }
    }

    private static async Task<object?> Answer(Builder builder, string request, Instance script, string source, int position)
    {
        switch (request)
        {
            case "Check":
                IReadOnlyList<Problem> problems;
                try
                {
                    ScriptUnit unit = ScriptUnit.Read(script.HandleValue, false, source);
                    problems = await Task.Run(() => builder.Check(unit));
                }
                catch (BuildFailed failure) { problems = failure.Problems; }
                return problems.Take(200).Select(problem => new Dictionary<string, object?>
                {
                    ["Message"] = problem.Message,
                    ["Kind"] = problem.Warning ? "Warning" : "Error",
                    ["Line"] = Math.Max(problem.Line, 1),
                    ["Column"] = Math.Max(problem.Column, 1),
                    ["EndLine"] = Math.Max(problem.EndLine, Math.Max(problem.Line, 1)),
                    ["EndColumn"] = Math.Max(problem.EndColumn, Math.Max(problem.Column, 1) + 1),
                }).ToList();
            case "Complete":
                try
                {
                    ScriptUnit unit = ScriptUnit.Read(script.HandleValue, false, source);
                    int characters = Encoding.UTF8.GetCharCount(Encoding.UTF8.GetBytes(source), 0, Math.Min(position, Encoding.UTF8.GetByteCount(source)));
                    IReadOnlyList<Suggestion> found = await Task.Run(() => builder.Complete(unit, characters));
                    return found.Select(item => new Dictionary<string, object?>
                    {
                        ["Name"] = item.Name,
                        ["Kind"] = item.Kind,
                        ["Detail"] = item.Detail,
                        ["Documentation"] = item.Documentation,
                    }).ToList();
                }
                catch (BuildFailed) { return new List<object>(); }
            default:
                return null;
        }
    }
}
