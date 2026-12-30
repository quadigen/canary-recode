using System.Xml.Linq;
using KinemiumHost;
using Microsoft.CodeAnalysis;
using Microsoft.CodeAnalysis.CSharp;
using Microsoft.CodeAnalysis.CSharp.Syntax;

namespace KinemiumCompiler;

internal static class Completion
{
    private const int Limit = 1500;

    private static readonly SymbolDisplayFormat detail = SymbolDisplayFormat.MinimallyQualifiedFormat
        .WithMemberOptions(SymbolDisplayMemberOptions.IncludeType | SymbolDisplayMemberOptions.IncludeParameters);

    private static readonly string[] keywords =
    [
        "async", "await", "bool", "break", "case", "catch", "class", "const", "continue", "default", "double", "else", "false",
        "finally", "float", "for", "foreach", "if", "in", "int", "interface", "is", "long", "new", "null", "object", "out",
        "private", "public", "readonly", "record", "ref", "return", "static", "string", "struct", "switch", "this", "throw",
        "true", "try", "typeof", "using", "var", "void", "while",
    ];

    internal static IReadOnlyList<Suggestion> At(CSharpCompilation compilation, SyntaxTree script, int position)
    {
        SyntaxNode root = script.GetRoot();
        SyntaxToken token = root.FindToken(Math.Max(position - 1, 0), findInsideTrivia: true);
        if (token.Parent is { } trivia && trivia.IsPartOfStructuredTrivia()) return [];
        if (root.FindTrivia(Math.Max(position - 1, 0)).Kind() is SyntaxKind.SingleLineCommentTrivia or SyntaxKind.MultiLineCommentTrivia) return [];
        if (token.Kind() is SyntaxKind.StringLiteralToken or SyntaxKind.CharacterLiteralToken or SyntaxKind.NumericLiteralToken
            or SyntaxKind.InterpolatedStringTextToken or SyntaxKind.SingleLineRawStringLiteralToken or SyntaxKind.MultiLineRawStringLiteralToken
            && token.Span.Contains(position - 1)) return [];
        if (token.IsKind(SyntaxKind.IdentifierToken) || SyntaxFacts.IsKeywordKind(token.Kind()))
        {
            if (token.Span.End >= position) token = token.GetPreviousToken();
        }
        SemanticModel model = compilation.GetSemanticModel(script);
        IEnumerable<ISymbol> found;
        bool words = false;
        if (token.IsKind(SyntaxKind.DotToken) && token.Span.End <= position) found = Members(model, token, position);
        else if (Initialized(model, token) is { } made)
        {
            found = model.LookupSymbols(position, made).Where(symbol => symbol is IPropertySymbol { IsStatic: false, SetMethod: not null } or IFieldSymbol { IsStatic: false });
        }
        else
        {
            found = model.LookupSymbols(position);
            words = true;
        }
        List<Suggestion> suggestions = [.. found
            .Where(Visible)
            .GroupBy(symbol => symbol.Name)
            .Select(group => Describe(group.First(), group.Count(), model, position))];
        if (words) suggestions.AddRange(keywords.Select(word => new Suggestion(word, "Keyword", "", "")));
        return suggestions.Count > Limit ? suggestions[..Limit] : suggestions;
    }

    private static IEnumerable<ISymbol> Members(SemanticModel model, SyntaxToken dot, int position)
    {
        SyntaxNode? left = dot.Parent switch
        {
            MemberAccessExpressionSyntax access => access.Expression,
            QualifiedNameSyntax name => name.Left,
            MemberBindingExpressionSyntax binding => binding.FirstAncestorOrSelf<ConditionalAccessExpressionSyntax>()?.Expression,
            _ => null,
        };
        if (left == null) return [];
        SymbolInfo info = model.GetSymbolInfo(left);
        ISymbol? symbol = info.Symbol ?? info.CandidateSymbols.FirstOrDefault();
        if (symbol is IAliasSymbol alias) symbol = alias.Target;
        if (symbol is INamespaceSymbol space) return model.LookupNamespacesAndTypes(position, space);
        if (symbol is INamedTypeSymbol type)
        {
            return model.LookupStaticMembers(position, type);
        }
        ITypeSymbol? value = model.GetTypeInfo(left).Type;
        if (value == null || value.TypeKind == TypeKind.Error) return [];
        return model.LookupSymbols(position, value, includeReducedExtensionMethods: true).Where(member => !member.IsStatic && member is not ITypeSymbol);
    }

    private static ITypeSymbol? Initialized(SemanticModel model, SyntaxToken token)
    {
        if (token.Kind() is not (SyntaxKind.OpenBraceToken or SyntaxKind.CommaToken)) return null;
        InitializerExpressionSyntax? initializer = token.Parent as InitializerExpressionSyntax;
        return initializer?.Parent is BaseObjectCreationExpressionSyntax creation && initializer.IsKind(SyntaxKind.ObjectInitializerExpression) || initializer?.Expressions.Count <= 1
            ? model.GetTypeInfo(initializer!.Parent!).Type
            : null;
    }

    private static bool Visible(ISymbol symbol)
    {
        if (!symbol.CanBeReferencedByName || symbol.IsImplicitlyDeclared && symbol is not IPropertySymbol) return false;
        if (symbol.Name is "KinemiumScript" or "Program") return false;
        if (symbol is IMethodSymbol { IsOverride: true } method && method.Name.StartsWith("Try", StringComparison.Ordinal)) return false;
        if (symbol.ContainingType?.Name == "DynamicObject") return false;
        return !symbol.GetAttributes().Any(attribute =>
            attribute.AttributeClass?.Name == "EditorBrowsableAttribute" && attribute.ConstructorArguments is [{ Value: 1 }]);
    }

    private static Suggestion Describe(ISymbol symbol, int count, SemanticModel model, int position)
    {
        string kind = symbol switch
        {
            IMethodSymbol => "Method",
            IPropertySymbol { Type.Name: "Signal" } => "Event",
            IPropertySymbol => "Property",
            IFieldSymbol { ContainingType.TypeKind: TypeKind.Enum } => "Value",
            IFieldSymbol => "Property",
            INamedTypeSymbol { TypeKind: TypeKind.Enum } => "Type",
            ITypeSymbol => "Type",
            INamespaceSymbol => "Table",
            IParameterSymbol or ILocalSymbol => "Local",
            _ => "Value",
        };
        string shown = symbol is INamespaceSymbol or ITypeSymbol ? "" : symbol.ToMinimalDisplayString(model, position, detail);
        if (count > 1) shown += $"  +{count - 1}";
        return new(symbol.Name, kind, shown, Documentation(symbol));
    }

    private static string Documentation(ISymbol symbol)
    {
        if (symbol.ContainingAssembly?.Name != "Kinemium") return "";
        string? xml = symbol.GetDocumentationCommentXml();
        if (string.IsNullOrEmpty(xml)) return "";
        try { return XElement.Parse(xml).Element("summary")?.Value.Trim() ?? ""; }
        catch (System.Xml.XmlException) { return ""; }
    }
}
