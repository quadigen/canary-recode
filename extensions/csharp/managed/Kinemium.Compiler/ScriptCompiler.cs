using System.Collections.Concurrent;
using System.Text;
using KinemiumHost;
using Microsoft.CodeAnalysis;
using Microsoft.CodeAnalysis.CSharp;
using Microsoft.CodeAnalysis.CSharp.Syntax;
using Microsoft.CodeAnalysis.Emit;
using Microsoft.CodeAnalysis.Text;

namespace KinemiumCompiler;

public sealed class ScriptCompiler : ICompiler
{
    private static readonly CSharpParseOptions parsing = new(LanguageVersion.Latest);
    private readonly ConcurrentDictionary<string, MetadataReference> files = new();

    public static string Prelude(string scriptClass) => ApiInfo.Aliases + $$"""
        global using System;
        global using System.Collections.Generic;
        global using System.IO;
        global using System.Linq;
        global using System.Net.Http;
        global using System.Threading;
        global using System.Threading.Tasks;
        global using Kinemium;
        global using static Kinemium.Globals;
        global using static KinemiumScript;

        [System.ComponentModel.EditorBrowsable(System.ComponentModel.EditorBrowsableState.Never)]
        internal static class KinemiumScript
        {
            private static readonly Kinemium.ScriptRun run = Kinemium.ScriptRun.Of(typeof(KinemiumScript).Assembly);
            public static Kinemium.{{scriptClass}} script => (Kinemium.{{scriptClass}})run.Script;
            public static System.Threading.CancellationToken stopping => run.Stopping;
            public static object? exports { set => run.Exports = value; }
            public static Kinemium.MainThreadAwaitable MainThread() => run.MainThread();
            public static async System.Threading.Tasks.Task<dynamic?> Require(object module) => await run.Require(module);
        }
        """;

    public (byte[] Assembly, byte[] Symbols) Compile(ulong instance, CompileRequest request)
    {
        (CSharpCompilation compilation, SyntaxTree script) = Create(request);
        using MemoryStream assembly = new(), symbols = new();
        EmitResult result = compilation.Emit(assembly, symbols,
            options: new EmitOptions(debugInformationFormat: DebugInformationFormat.PortablePdb),
            embeddedTexts: request.Optimize ? null : [EmbeddedText.FromSource(request.FileName, script.GetText())]);
        if (!result.Success) throw new BuildFailed(instance, Problems(result.Diagnostics, script, DiagnosticSeverity.Error));
        return (assembly.ToArray(), symbols.ToArray());
    }

    private static List<Problem> Problems(IEnumerable<Diagnostic> diagnostics, SyntaxTree script, DiagnosticSeverity lowest) => [.. diagnostics
        .Where(diagnostic => diagnostic.Severity >= lowest)
        .OrderBy(diagnostic => diagnostic.Location.SourceSpan.Start)
        .Select(diagnostic =>
        {
            FileLinePositionSpan span = diagnostic.Location.GetLineSpan();
            bool own = diagnostic.Location.SourceTree == script;
            return new Problem(
                $"{diagnostic.GetMessage()} ({diagnostic.Id})",
                own ? span.StartLinePosition.Line + 1 : 0, own ? span.StartLinePosition.Character + 1 : 0,
                own ? span.EndLinePosition.Line + 1 : 0, own ? span.EndLinePosition.Character + 1 : 0,
                diagnostic.Severity != DiagnosticSeverity.Error);
        })];

    public IReadOnlyList<Problem> Check(CompileRequest request)
    {
        (CSharpCompilation compilation, SyntaxTree script) = Create(request);
        return Problems(compilation.GetDiagnostics(), script, DiagnosticSeverity.Warning);
    }

    public IReadOnlyList<Suggestion> Complete(CompileRequest request, int position)
    {
        (CSharpCompilation compilation, SyntaxTree script) = Create(request);
        return Completion.At(compilation, script, Math.Clamp(position, 0, request.Source.Length));
    }

    private (CSharpCompilation, SyntaxTree) Create(CompileRequest request)
    {
        SyntaxTree script = CSharpSyntaxTree.ParseText(SourceText.From(request.Source, Encoding.UTF8), parsing, request.FileName);
        SyntaxTree prelude = CSharpSyntaxTree.ParseText(
            SourceText.From("#nullable enable\n" + Prelude(request.ScriptClass), Encoding.UTF8), parsing, "Kinemium.Prelude.cs");
        SyntaxNode root = script.GetRoot();
        bool runs = root.ChildNodes().OfType<GlobalStatementSyntax>().Any() || root.DescendantNodes(node => node is not BlockSyntax)
            .OfType<MethodDeclarationSyntax>().Any(method => method.Identifier.ValueText == "Main" && method.Modifiers.Any(SyntaxKind.StaticKeyword));
        CSharpCompilation compilation = CSharpCompilation.Create(
            request.AssemblyName,
            [script, prelude],
            [.. request.Files.Select(file => files.GetOrAdd(file, static file => MetadataReference.CreateFromFile(
                    file, documentation: ApiDocumentation.For(file)))),
                .. request.Images.Select(image => MetadataReference.CreateFromImage(image))],
            new CSharpCompilationOptions(
                runs ? OutputKind.ConsoleApplication : OutputKind.DynamicallyLinkedLibrary,
                optimizationLevel: request.Optimize ? OptimizationLevel.Release : OptimizationLevel.Debug,
                nullableContextOptions: NullableContextOptions.Enable,
                deterministic: true));
        return (compilation, script);
    }
}

internal sealed class ApiDocumentation : DocumentationProvider
{
    private readonly Lazy<Dictionary<string, string>> members;

    private ApiDocumentation(string file) => members = new(() => System.Xml.Linq.XDocument.Load(file).Descendants("member")
        .ToDictionary(member => (string)member.Attribute("name")!, member => member.ToString()));

    internal static DocumentationProvider? For(string file)
    {
        string documentation = Path.ChangeExtension(file, ".xml");
        return File.Exists(documentation) ? new ApiDocumentation(documentation) : null;
    }

    protected override string? GetDocumentationForSymbol(string symbol, System.Globalization.CultureInfo culture, CancellationToken cancellation) =>
        members.Value.GetValueOrDefault(symbol);

    public override bool Equals(object? other) => ReferenceEquals(this, other);
    public override int GetHashCode() => System.Runtime.CompilerServices.RuntimeHelpers.GetHashCode(this);
}
