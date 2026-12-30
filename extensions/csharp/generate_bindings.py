#!/usr/bin/env python3
"""Generate the typed C# API from Kinemium's Luau definitions and API list."""

from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

HANDWRITTEN = {"Vector3", "Vector2", "Color3", "UDim", "UDim2", "NumberRange", "Rect", "CFrame"}
SKIPPED_TYPES = {
    "KinemiumConnection", "KinemiumSignal", "Enum", "EnumItem", "KinemiumEnums", "SharedTable",
}
KEYWORDS = set(
    "abstract as base bool break byte case catch char checked class const continue decimal default "
    "delegate do double else enum event explicit extern false finally fixed float for foreach goto if "
    "implicit in int interface internal is lock long namespace new null object operator out override "
    "params private protected public readonly ref return sbyte sealed short sizeof stackalloc static "
    "string struct switch this throw true try typeof uint ulong unchecked unsafe ushort using virtual "
    "void volatile while".split()
)
OBJECT_MEMBERS = {
    "GetType", "ToString", "Equals", "GetHashCode", "Finalize", "MemberwiseClone", "ReferenceEquals",
    "Reference", "Dispose", "Invoke", "Call", "CallAsync", "Get", "Set",
    "TryGetMember", "TrySetMember", "TryInvokeMember", "TryConvert", "TryInvoke", "TryGetIndex",
    "TrySetIndex", "TryBinaryOperation", "TryUnaryOperation", "TryCreateInstance", "TryDeleteIndex",
    "TryDeleteMember", "GetDynamicMemberNames", "GetMetaObject",
}
IMAGE_PROPERTIES = {("ImageLabel", "Image"), ("ImageButton", "Image")}
UNDOCUMENTED_PROPERTIES = {
    "SurfaceAppearance": {
        "ColorMap", "NormalMap", "RoughnessMap", "MetalnessMap", "EmissiveMap", "EmissiveMask",
    },
}
PRIVATE_SERVICES = {
    "AccountService", "ChangeHistoryService", "CollaborationService", "ContentProvider",
    "DialogService", "DiscordRPC", "EditorService", "ExportService", "ExporterService",
    "Filesystem", "KinemiumService", "NativePluginLoader", "Packages", "PlaytestService",
    "Plugin", "PluginMarketplace", "ProfilerService", "Project", "ReflectionService",
    "ScriptContext", "ScriptEditorService", "Selection", "Studio", "StudioService",
    "StudioThemeService", "TaskScheduler", "TemplateService", "TerminalService", "UpdateService",
    "WebviewService", "Window", "ZipService",
}
POST_PROCESS_PROPERTIES = {
    "Compiled": "boolean", "Enabled": "boolean", "LastError": "string", "Priority": "number", "Source": "string",
}
POST_PROCESS_METHODS = [
    ("GetUniform", "name: string", "any"),
    ("GetUniforms", "", "any"),
    ("RemoveUniform", "name: string", "boolean"),
    ("SetTexture", "name: string, image: Image, srgb: boolean?", "()"),
    ("SetUniform", "name: string, value: any", "()"),
]
YIELDING = {"WaitForChild", "Wait", "InvokeServer", "InvokeClient", "InvokeClients"}
SYSTEM_NAMES = {
    "DateTime", "Enum", "Path", "Random", "TaskScheduler",
}


def identifier(name: str) -> str:
    name = re.sub(r"\W", "_", name)
    if name[0].isdigit():
        name = "_" + name
    return "@" + name if name in KEYWORDS else name


def split_top(text: str, separator: str) -> list[str]:
    parts, depth, start, index = [], 0, 0, 0
    while index < len(text):
        character = text[index]
        if text.startswith("->", index):
            index += 2
            continue
        if character in "({[<":
            depth += 1
        elif character in ")}]>":
            depth -= 1
        elif depth == 0 and text.startswith(separator, index):
            parts.append(text[start:index].strip())
            index += len(separator)
            start = index
            continue
        index += 1
    tail = text[start:].strip()
    if tail or parts:
        parts.append(tail)
    return parts


def closing(text: str, start: int = 0) -> int:
    depth, index = 0, start
    while index < len(text):
        if text.startswith("->", index):
            index += 2
            continue
        if text[index] in "({[<":
            depth += 1
        elif text[index] in ")}]>":
            depth -= 1
            if depth == 0:
                return index
        index += 1
    raise ValueError(text)


class Types:
    def __init__(self, classes: set[str], datatypes: set[str], enums: set[str]) -> None:
        self.classes, self.datatypes, self.enums = classes, datatypes, enums

    def map(self, text: str) -> str:
        text = text.strip()
        if text.endswith("?") and split_top(text, "|")[0] == text and "->" not in text:
            inner = self.map(text[:-1])
            return inner if inner.endswith("?") else inner + "?"
        if text.startswith("(") and closing(text) == len(text) - 1:
            inner = split_top(text[1:-1], ",")
            if len(inner) == 1:
                return self.map(inner[0])
            if 2 <= len(inner) <= 7:
                return "(" + ", ".join(self.map(part) for part in inner) + ")"
            return "void" if not inner else "object?[]"
        if "->" in text and text.startswith(("(", "<")):
            return "Delegate"
        if len(split_top(text, "|")) > 1 or len(split_top(text, "&")) > 1:
            return "object?"
        if text.startswith("{"):
            inner = text[1:-1].strip()
            if inner.startswith("[") or re.match(r"\w+\s*:", inner):
                return "LuaTable"
            element = self.map(inner)
            return "object?[]" if element in ("void", "LuaTable") else element + "[]"
        simple = {
            "number": "double", "string": "string", "boolean": "bool", "any": "object?",
            "buffer": "byte[]", "()": "void", "nil": "void", "...any": "object?[]",
            "KinemiumSignal": "Signal", "RBXScriptSignal": "Signal", "KinemiumRuntimeSignal": "Signal",
            "KinemiumConnection": "Connection", "RBXScriptConnection": "Connection",
        }
        if text in simple:
            return simple[text]
        if text.startswith("Enum") and text[4:] in self.enums:
            return "Enum." + identifier(text[4:])
        if text in self.classes or text in self.datatypes or text in HANDWRITTEN:
            return text
        return "object?"


def parameters(types: Types, text: str) -> tuple[list[tuple[str, str, bool]], str | None]:
    parsed, variadic = [], None
    for position, part in enumerate(split_top(text, ",")):
        if not part or part == "self":
            continue
        if part.startswith("..."):
            element = types.map(part[3:].lstrip(":").strip() or "any")
            variadic = "object?" if element in ("void", "object?[]") else element
            continue
        name, _, kind = part.partition(":")
        if not kind or not re.fullmatch(r"\s*\w+\s*", name):
            name, kind = f"value{position}", part
        mapped = types.map(kind)
        if mapped == "void":
            mapped = "object?"
        parsed.append((identifier(name.strip()), mapped, mapped.endswith("?")))
    return parsed, variadic


def signature(parsed: list[tuple[str, str, bool]], variadic: str | None) -> tuple[str, str]:
    last_required = max(
        [index for index, (_, _, optional) in enumerate(parsed) if not optional], default=-1
    )
    declared, passed = [], []
    for index, (name, kind, optional) in enumerate(parsed):
        declared.append(f"{kind} {name}" + (" = null" if optional and index > last_required else ""))
        passed.append(name)
    if variadic:
        declared.append(f"params {variadic}[] arguments")
        spread = "arguments" if variadic == "object?" else "arguments.Cast<object?>().ToArray()"
        return ", ".join(declared), (
            f"LuaObject.Join([{', '.join(passed)}], {spread})" if passed else spread
        )
    return ", ".join(declared), f"[{', '.join(passed)}]"


def summary(documentation: list[str], indent: str) -> str:
    if not documentation:
        return ""
    text = " ".join(documentation).replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
    return f"{indent}/// <summary>{text}</summary>\n"


class Declaration:
    def __init__(self, name: str, base: str | None) -> None:
        self.name, self.base = name, base
        self.properties: list[tuple[str, str, list[str]]] = []
        self.methods: list[tuple[str, str, str, list[str]]] = []


def parse(text: str) -> tuple[dict[str, Declaration], dict[str, list[tuple[str, str]]]]:
    declarations: dict[str, Declaration] = {}
    libraries: dict[str, list[tuple[str, str]]] = {}
    lines, index = text.splitlines(), 0
    while index < len(lines):
        line = lines[index]
        index += 1
        match = re.match(r"declare extern type (\w+)(?: extends (\w+))? with( end)?$", line)
        if match:
            declaration = Declaration(match.group(1), match.group(2))
            declarations[declaration.name] = declaration
            documentation: list[str] = []
            while not match.group(3) and lines[index] != "end":
                member = lines[index].strip()
                index += 1
                if member.startswith("---"):
                    documentation.append(member[3:].strip())
                    continue
                function = re.match(r"function (\w+)\(", member)
                if function:
                    end = closing(member, function.end() - 1)
                    declaration.methods.append(
                        (function.group(1), member[function.end():end],
                         member[end + 1:].lstrip(": "), documentation)
                    )
                else:
                    name, _, kind = member.partition(":")
                    if re.fullmatch(r"\w+", name):
                        declaration.properties.append((name, kind.strip(), documentation))
                documentation = []
            continue
        match = re.match(r"declare (\w+): \{$", line)
        if match:
            entries = []
            while lines[index] != "}":
                name, _, kind = lines[index].strip().rstrip(",").partition(":")
                entries.append((name, kind.strip()))
                index += 1
            libraries[match.group(1)] = entries
    return declarations, libraries


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--definitions", type=Path, required=True)
    parser.add_argument("--api", type=Path, required=True)
    parser.add_argument("--output", type=Path, required=True)
    args = parser.parse_args()

    declarations, libraries = parse(args.definitions.read_text(encoding="utf-8"))
    for owner, names in UNDOCUMENTED_PROPERTIES.items():
        if owner not in declarations:
            continue
        known = {name for name, *_ in declarations[owner].properties}
        declarations[owner].properties += [(name, "string", []) for name in sorted(names - known)]
    for name in ("PostProcess", "PostProcess2D"):
        effect = declarations.setdefault(name, Declaration(name, "Instance"))
        known = {member for member, *_ in effect.properties + effect.methods}
        effect.properties += [(key, kind, []) for key, kind in POST_PROCESS_PROPERTIES.items() if key not in known]
        effect.methods += [(*method, []) for method in POST_PROCESS_METHODS if method[0] not in known]
    world = declarations["Workspace"]
    if "Dimension" not in {name for name, *_ in world.properties}:
        world.properties.append(("Dimension", "EnumDimension", []))
    game = declarations["DataModel"]
    present = {name for name, *_ in game.properties}
    services = {name for name, declaration in declarations.items() if declaration.base == "Service"}
    game.properties += [(name, name, []) for name in sorted(services - present - PRIVATE_SERVICES)]
    api = json.loads(args.api.read_text(encoding="utf-8"))
    runtime = {entry["name"]: entry for entry in api["classes"]}
    enums = {entry["name"]: entry["items"] for entry in api["enums"]}

    def is_instance(name: str | None) -> bool:
        while name:
            if name in ("Instance", "Object"):
                return True
            name = declarations[name].base if name in declarations else None
        return False

    classes = {
        name for name in declarations
        if is_instance(name) and name != "Object" and not name.startswith("Enum")
    }
    datatypes = {
        name for name, declaration in declarations.items()
        if name not in classes and name not in SKIPPED_TYPES and name not in HANDWRITTEN
        and name != "Object" and not name.startswith("Enum") and declaration.base is None
    }
    types = Types(classes, datatypes, set(enums))
    out: list[str] = [
        "#nullable enable\n#pragma warning disable CS0108, CS0109, CS1591\n"
        "using System;\nusing System.Collections.Generic;\nusing System.Linq;\n"
        "using System.Threading.Tasks;\n\nnamespace Kinemium;\n"
    ]

    out.append("\npublic static class Enum\n{\n")
    for name, items in sorted(enums.items()):
        out.append(f"    public enum {identifier(name)} : long\n    {{\n")
        used = set()
        for item in items:
            if item["name"] in used:
                continue
            used.add(item["name"])
            out.append(f"        {identifier(item['name'])} = {item['value']},\n")
        out.append("    }\n")
    out.append("}\n")

    member_names: dict[str, dict[str, str]] = {}

    def inherited(name: str | None) -> dict[str, str]:
        found: dict[str, str] = {}
        while name and name in declarations:
            for member, shape in member_names.get(name, {}).items():
                found.setdefault(member, shape)
            name = declarations[name].base
        return found

    def emit_members(declaration: Declaration, base_members: dict[str, str]) -> None:
        own: dict[str, str] = {}
        member_names[declaration.name] = own
        names = {member for member, _, _ in declaration.properties}

        def public_name(name: str) -> str:
            if name == declaration.name or name in OBJECT_MEMBERS:
                return name + "_"
            return identifier(name)

        for name, kind, documentation in declaration.properties:
            if name[0].islower() and name[0].upper() + name[1:] in names:
                continue
            mapped = types.map(kind)
            if name.endswith("Invoke") and name.startswith("On"):
                mapped = "Delegate?"
            if (declaration.name, name) in IMAGE_PROPERTIES:
                mapped = "ImageSource"
            if mapped == "void":
                mapped = "object?"
            shape = f"property {mapped}"
            if base_members.get(name) == shape or name in own:
                continue
            own[name] = shape
            modifier = "new " if name in base_members else ""
            out.append(summary(documentation, "    "))
            out.append(f"    public {modifier}{mapped} {public_name(name)}\n    {{\n")
            if mapped == "Delegate?":
                out.append(f'        set => Set("{name}", value);\n    }}\n')
            elif mapped in ("Signal", "Signal?"):
                out.append(f'        get => Get<Signal>("{name}")!;\n    }}\n')
            else:
                out.append(f'        get => Get<{mapped}>("{name}")!;\n')
                out.append(f'        set => Set("{name}", value);\n    }}\n')
        for name, arguments, result, documentation in declaration.methods:
            if name.startswith("__") or name in names:
                continue
            if name[0].islower() and any(
                other == name[0].upper() + name[1:] for other, *_ in declaration.methods
            ):
                continue
            parsed, variadic = parameters(types, arguments)
            declared, passed = signature(parsed, variadic)
            returned = types.map(result or "()")
            yields = name.endswith("Async") or name in YIELDING
            shape = f"method {returned} {declared}"
            if base_members.get(name) == shape or own.get(name) == shape:
                continue
            own[name] = shape
            modifier = "new " if name in base_members else ""
            csharp = public_name(name)
            if yields and not name.endswith("Async"):
                csharp += "Async"
            out.append(summary(documentation, "    "))
            if yields:
                kind = "Task" if returned == "void" else f"Task<{returned}>"
                generic = "CallAsync" if returned == "void" else f"CallAsync<{returned}>"
                out.append(f'    public {modifier}{kind} {csharp}({declared}) => {generic}("{name}", {passed});\n')
            elif returned == "void":
                out.append(f'    public {modifier}void {csharp}({declared}) => Call("{name}", {passed});\n')
            else:
                out.append(f'    public {modifier}{returned} {csharp}({declared}) => Call<{returned}>("{name}", {passed})!;\n')

    ordered: list[str] = []

    def visit(name: str) -> None:
        if name in ordered or name not in classes:
            return
        base = declarations[name].base
        if base in classes:
            visit(base)
        ordered.append(name)

    for name in sorted(classes):
        visit(name)
    for name in ordered:
        declaration = declarations[name]
        base = declaration.base if declaration.base in classes else (
            "LuaObject" if name == "Instance" else "Instance"
        )
        entry = runtime.get(name)
        out.append(f"\npublic partial class {name} : {base}\n{{\n")
        if name != "Instance":
            out.append(f"    protected internal {name}(Handle handle) : base(handle) {{ }}\n")
            if entry and entry["creatable"]:
                out.append(f'    public {name}() : base(Create("{name}")) {{ }}\n')
                out.append(
                    f'    public {name}(Instance? parent) : base(Create("{name}")) => Parent = parent!;\n'
                )
        emit_members(declaration, inherited(base))
        out.append("}\n")

    def static_function(owner: str, name: str, overload: str) -> None:
        overload = overload.strip()
        while overload.startswith("(") and closing(overload) == len(overload) - 1:
            overload = overload[1:-1].strip()
        if not overload.startswith("("):
            return
        end = closing(overload)
        parsed, variadic = parameters(types, overload[1:end])
        declared, passed = signature(parsed, variadic)
        returned = types.map(overload[end + 1:].replace("->", "", 1))
        if name == "new":
            out.append(f'    public {owner}({declared}) : base(Construct("{owner}", "new", {passed})) {{ }}\n')
            return
        public = name[0].upper() + name[1:]
        if public == owner or public in OBJECT_MEMBERS:
            public += "_"
        if public in member_names.get(owner, {}):
            return
        out.append(
            f'    public static {returned} {identifier(public)}({declared}) => '
            f'CallStatic<{returned}>("{owner}", "{name}", {passed})!;\n'
        )

    for name in sorted(datatypes):
        declaration = declarations[name]
        out.append(f"\npublic partial class {name} : LuaObject\n{{\n")
        out.append(f"    internal {name}(LuaReference reference) : base(reference) {{ }}\n")
        emit_members(declaration, {})
        seen = set()
        for member, kind in libraries.get(name, []):
            if "->" in kind:
                for overload in split_top(kind, "&"):
                    before = len(out)
                    static_function(name, member, overload)
                    if len(out) > before:
                        shape = re.sub(r" @?\w+(?=[,)=]| =)", "", out[-1].split("=>")[0])
                        if shape in seen:
                            out.pop()
                        seen.add(shape)
            else:
                public = member[0].upper() + member[1:]
                if public not in member_names[name]:
                    mapped = types.map(kind)
                    out.append(
                        f'    public static {mapped} {identifier(public)} => '
                        f'GetStatic<{mapped}>("{name}", "{member}")!;\n'
                    )
        out.append("}\n")

    out.append("\ninternal static class GeneratedTypes\n{\n")
    out.append("    internal static readonly Dictionary<string, Func<Handle, Instance>> Instances = new()\n    {\n")
    for name in ordered:
        out.append(f'        ["{name}"] = static handle => new {name}(handle),\n')
    out.append("    };\n")
    out.append("    internal static readonly Dictionary<string, Func<LuaReference, LuaObject>> Datatypes = new()\n    {\n")
    for name in sorted(datatypes):
        out.append(f'        ["{name}"] = static reference => new {name}(reference),\n')
    out.append("    };\n")
    aliases = sorted((SYSTEM_NAMES & (classes | datatypes | HANDWRITTEN)) | {"Enum"})
    lines = "".join(f"global using {name} = Kinemium.{name};\\n" for name in aliases)
    out.append(f'    internal const string Aliases = "{lines}";\n')
    out.append("}\n")

    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text("".join(out), encoding="utf-8", newline="\n")
    print(f"Generated {args.output}: {len(ordered)} classes, {len(datatypes)} datatypes, {len(enums)} enums")
    return 0


if __name__ == "__main__":
    sys.exit(main())
