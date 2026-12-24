#!/usr/bin/env python3
"""Generate Monaco's Kinemium language provider from engine API definitions."""

import json
import re
import subprocess
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
ENGINE_ROOT = HERE.parents[1]
OUTPUT = ENGINE_ROOT / "src" / "engine" / "assets" / "monaco-kinemium.js"
WORDS_OUTPUT = ENGINE_ROOT / "src" / "engine" / "classes" / "CodeEditorWords.odin"

GLOBALS = [
    "_G", "_VERSION", "game", "workspace", "script", "plugin", "shared",
    "task", "Instance", "Enum", "print", "warn", "error", "pairs", "ipairs",
    "next", "pcall", "xpcall", "typeof", "select", "unpack", "require",
    "tostring", "tonumber", "rawget", "rawset", "setmetatable", "getmetatable",
    "wait", "spawn", "delay", "tick", "time", "os", "math", "string", "table",
    "coroutine", "utf8", "buffer", "bit32", "debug", "assert", "collectgarbage",
]
DATATYPES = [
    "UDim", "UDim2", "Vector2", "Vector3", "Color3", "BrickColor", "CFrame",
    "Rect", "Region3", "Ray", "TweenInfo", "NumberRange", "NumberSequence",
    "ColorSequence", "PhysicalProperties", "DateTime", "Random", "Font",
    "RBXScriptConnection", "RBXScriptSignal", "EnumItem", "Faces", "Axes",
    "OverlapParams", "RaycastParams", "PathWaypoint", "NumberSequenceKeypoint",
    "ColorSequenceKeypoint", "FloatCurveKeypoint", "NameValuePair",
]


def parse_member_metadata(source: str) -> tuple[dict, dict]:
    members: dict[str, dict] = {}
    enums: dict[str, list[str]] = {}
    pattern = re.compile(
        r"(?ms)^declare extern type (\w+)(?: extends (\w+))? with\s*\n"
        r"(.*?)(?=^end\s*$)"
    )
    for match in pattern.finditer(source):
        name, parent, body = match.groups()
        properties, methods, docs = [], [], []
        for raw_line in body.splitlines():
            line = raw_line.strip()
            if not line:
                continue
            if line.startswith("---"):
                docs.append(line[3:].strip())
                continue
            method = re.match(r"function\s+(\w+)\((.*)\)\s*:\s*(.+)$", line)
            if method:
                method_name, parameters, returns = method.groups()
                parameters = [
                    part.strip() for part in parameters.split(",")
                    if part.strip() and part.strip() != "self"
                ]
                methods.append({
                    "name": method_name, "parameters": parameters,
                    "returns": returns.strip(), "documentation": " ".join(docs),
                })
                docs.clear()
                continue
            prop = re.match(r"(\w+)\s*:\s*(.+)$", line)
            if prop:
                prop_name, prop_type = prop.groups()
                properties.append({
                    "name": prop_name, "type": prop_type.strip(),
                    "documentation": " ".join(docs),
                })
                docs.clear()
        members[name] = {"parent": parent, "properties": properties, "methods": methods}
        if name.endswith("_INTERNAL"):
            enums[name] = [entry["name"] for entry in properties]
    return members, enums


def extract_braced_body(source: str, opening: int) -> str:
    """Return a balanced brace body while ignoring quoted strings."""
    depth = 0
    quote = None
    escaped = False
    for position in range(opening, len(source)):
        char = source[position]
        if quote:
            if escaped:
                escaped = False
            elif char == chr(92):
                escaped = True
            elif char == quote:
                quote = None
            continue
        if char in ('"', "'"):
            quote = char
        elif char == "{":
            depth += 1
        elif char == "}":
            depth -= 1
            if depth == 0:
                return source[opening + 1:position]
    raise ValueError(f"unbalanced table declaration at {opening}")


def split_signature_parameters(value: str) -> list[str]:
    parameters = []
    start = 0
    stack = []
    quote = None
    escaped = False
    pairs = {"(": ")", "[": "]", "{": "}", "<": ">"}
    for position, char in enumerate(value):
        if quote:
            if escaped:
                escaped = False
            elif char == chr(92):
                escaped = True
            elif char == quote:
                quote = None
            continue
        if char in ('"', "'"):
            quote = char
        elif char in pairs:
            stack.append(pairs[char])
        elif stack and char == stack[-1]:
            stack.pop()
        elif char == "," and not stack:
            parameter = value[start:position].strip()
            if parameter:
                parameters.append(parameter)
            start = position + 1
    tail = value[start:].strip()
    if tail:
        parameters.append(tail)
    return parameters


def split_intersection(value: str) -> list[str]:
    parts = []
    start = 0
    depth = 0
    for position, char in enumerate(value):
        if char in "([{<":
            depth += 1
        elif char in ")]}>" and not (char == ">" and value[position - 1] == "-"):
            depth -= 1
        elif char == "&" and depth == 0:
            parts.append(value[start:position].strip())
            start = position + 1
    parts.append(value[start:].strip())
    return [part for part in parts if part]


def unwrap_parenthesized(value: str) -> str:
    value = value.strip()
    while value.startswith("(") and value.endswith(")"):
        depth = 0
        for position, char in enumerate(value):
            if char == "(":
                depth += 1
            elif char == ")":
                depth -= 1
                if depth == 0 and position != len(value) - 1:
                    return value
        value = value[1:-1].strip()
    return value


def parse_function_field(name: str, signature: str) -> dict:
    variants = split_intersection(signature)
    if len(variants) > 1:
        overloads = [parse_single_function_field(name, unwrap_parenthesized(variant)) for variant in variants]
        entry = dict(overloads[0])
        entry["overloads"] = [
            {"parameters": overload["parameters"], "returns": overload["returns"]}
            for overload in overloads
        ]
        return entry
    return parse_single_function_field(name, signature)


def parse_single_function_field(name: str, signature: str) -> dict:
    arrow = signature.find("->")
    parameters = []
    if arrow >= 0:
        closing = signature.rfind(")", 0, arrow)
        if closing >= 0:
            depth = 0
            opening = -1
            for position in range(closing, -1, -1):
                if signature[position] == ")":
                    depth += 1
                elif signature[position] == "(":
                    depth -= 1
                    if depth == 0:
                        opening = position
                        break
            if opening >= 0:
                parameters = split_signature_parameters(signature[opening + 1:closing])
    returns = "any"
    if arrow >= 0:
        tail = signature[arrow + 2:].strip()
        result = re.match(r"(?:\([^)]*\)|\.\.\.\w+|[A-Za-z_][A-Za-z_0-9?.]*(?:\s*\|\s*[A-Za-z_][A-Za-z_0-9?.]*)*)", tail)
        if result:
            returns = result.group(0).strip()
    if not parameters and arrow < 0:
        parameters = ["...: any"]
    return {
        "name": name,
        "parameters": parameters,
        "returns": returns,
        "documentation": "",
    }


def add_declared_table_members(source: str, members: dict[str, dict]) -> None:
    """Merge static/global table declarations into the completion member index."""
    function_aliases = set(re.findall(
        r"(?m)^(?:export\s+)?type\s+([A-Za-z_]\w*)\s*=\s*\([^\n]*\)\s*->",
        source,
    ))
    declaration = re.compile(
        r"(?m)^(?:declare\s+([A-Za-z_]\w*)\s*:\s*|"
        r"(?:export\s+)?type\s+([A-Za-z_]\w*)\s*=\s*)\{"
    )
    for match in declaration.finditer(source):
        owner = match.group(1) or match.group(2)
        body = extract_braced_body(source, match.end() - 1)
        record = members.setdefault(owner, {"parent": None, "properties": [], "methods": []})
        known = {
            entry["name"]
            for entry in record["properties"] + record["methods"]
        }
        for field_source in split_signature_parameters(body):
            lines = field_source.splitlines()
            documentation = []
            declarations = []
            for line in lines:
                stripped = line.strip()
                if stripped.startswith("---"):
                    documentation.append(stripped[3:].strip())
                elif stripped and not stripped.startswith("--"):
                    declarations.append(stripped)
            field_source = " ".join(declarations)
            field = re.match(r"^([A-Za-z_]\w*)\s*:\s*(.+)$", field_source)
            if not field:
                continue
            name, value = field.groups()
            if name in known:
                continue
            value = value.strip().rstrip(",").strip()
            function_value = re.sub(r"^@checked\s+", "", value)
            if function_value.startswith("(") or re.match(r"^<[A-Za-z_][^>]*>\s*\(", function_value):
                entry = parse_function_field(name, function_value)
                entry["documentation"] = " ".join(documentation)
                record["methods"].append(entry)
            elif value in function_aliases:
                entry = parse_function_field(name, "(...: any) -> ...any")
                entry["documentation"] = " ".join(documentation)
                record["methods"].append(entry)
            else:
                record["properties"].append({
                    "name": name,
                    "type": value or "any",
                    "documentation": " ".join(documentation),
                })
            known.add(name)


def add_native_global_members(engine_root: Path, members: dict[str, dict]) -> None:
    """Include Luau standard libraries and Kinemium globals in Monaco completions."""
    repo_root = engine_root.parent.parent
    builtin_definitions = repo_root / "vendor" / "luau" / "Analysis" / "src" / "EmbeddedBuiltinDefinitions.cpp"
    if builtin_definitions.is_file():
        add_declared_table_members(builtin_definitions.read_text(encoding="utf-8"), members)

    string_library = repo_root / "vendor" / "luau" / "VM" / "src" / "lstrlib.cpp"
    if string_library.is_file():
        source = string_library.read_text(encoding="utf-8")
        registration = re.search(r"static const luaL_Reg strlib\[\]\s*=\s*\{(.*?)\n\};", source, re.S)
        if registration:
            names = re.findall(r'\{\s*"([A-Za-z_]\w*)"\s*,', registration.group(1))
            record = members.setdefault("string", {"parent": None, "properties": [], "methods": []})
            known = {entry["name"] for entry in record["properties"] + record["methods"]}
            for name in names:
                if name not in known:
                    record["methods"].append(parse_function_field(name, "(...: any) -> any"))
                    known.add(name)

    task_library = engine_root / "services" / "TaskScheduler.odin"
    if task_library.is_file():
        source = task_library.read_text(encoding="utf-8")
        names = re.findall(r'Task_Library_Entry\s*\{\s*name\s*=\s*"([A-Za-z_]\w*)"', source)
        record = members.setdefault("task", {"parent": None, "properties": [], "methods": []})
        known = {entry["name"] for entry in record["properties"] + record["methods"]}
        for name in names:
            if name not in known:
                record["methods"].append(parse_function_field(name, "(...: any) -> any"))
                known.add(name)


def extract_parenthesized_body(source: str, opening: int) -> tuple[str, int]:
    depth = 0
    quote = None
    escaped = False
    for position in range(opening, len(source)):
        char = source[position]
        if quote:
            if escaped:
                escaped = False
            elif char == chr(92):
                escaped = True
            elif char == quote:
                quote = None
            continue
        if char in ('"', "'"):
            quote = char
        elif char == "(":
            depth += 1
        elif char == ")":
            depth -= 1
            if depth == 0:
                return source[opening + 1:position], position
    raise ValueError(f"unbalanced function declaration at {opening}")


def collect_global_functions(sources: list[str]) -> dict[str, dict]:
    functions: dict[str, dict] = {}
    declaration = re.compile(
        r"(?m)^\s*(?:@checked\s+)?declare\s+function\s+([A-Za-z_]\w*)"
        r"(?:<[^>\n]*>)?\s*\("
    )
    for source in sources:
        for match in declaration.finditer(source):
            name = match.group(1)
            opening = source.find("(", match.start(), match.end())
            parameters, closing = extract_parenthesized_body(source, opening)
            line_end = source.find("\n", closing)
            tail = source[closing + 1:line_end if line_end >= 0 else len(source)].strip()
            return_match = re.match(r"(?::|->)\s*(.+?)\s*,?$", tail)
            functions[name] = {
                "name": name,
                "parameters": split_signature_parameters(parameters),
                "returns": return_match.group(1).strip() if return_match else "any",
                "documentation": "",
            }
    return functions


def collect_global_names(sources: list[str]) -> list[str]:
    names = set(GLOBALS)
    for source in sources:
        extern_types = set(re.findall(r"(?m)^\s*declare\s+extern\s+type\s+([A-Za-z_]\w*)", source))
        names.update(re.findall(r"(?m)^\s*(?:@checked\s+)?declare\s+function\s+([A-Za-z_]\w*)", source))
        for name in re.findall(r"(?m)^\s*declare\s+([A-Za-z_]\w*)\s*:", source):
            if name not in extern_types:
                names.add(name)
    return sorted(names)


def collect_value_types(sources: list[str]) -> list[str]:
    names = set()
    for source in sources:
        extern_types = set(re.findall(r"(?m)^\s*declare\s+extern\s+type\s+([A-Za-z_]\w*)", source))
        for name in re.findall(r"(?m)^\s*declare\s+([A-Za-z_]\w*)\s*:", source):
            if name in extern_types:
                names.add(name)
    return sorted(names)


def collect_global_types(source: str) -> dict[str, str]:
    """Map declared global variables to their declared Luau types."""
    return {
        name: type_name
        for name, type_name in re.findall(
            r"(?m)^declare\s+([A-Za-z_]\w*)\s*:\s*([A-Za-z_]\w*)\s*$",
            source,
        )
    }


TEMPLATE = r"""window.__kineRegisterKinemiumLanguage = function (monaco) {
    window.__kineMonaco = monaco;
    var CREATABLE = __CREATABLE__;
    var SERVICES = __SERVICES__;
    var TYPES = __TYPES__;
    var ENUMS = __ENUMS__;
    var GLOBALS = __GLOBALS__;
    var VALUE_TYPES = __VALUE_TYPES__;
    var GLOBAL_VALUES = Object.create(null);
    GLOBALS.concat(VALUE_TYPES).forEach(function (name) { GLOBAL_VALUES[name] = true; });
    var GLOBAL_FUNCTIONS = __GLOBAL_FUNCTIONS__;
    var GLOBAL_TYPES = __GLOBAL_TYPES__;
    var MEMBERS = __MEMBERS__;
    var ENUM_MEMBERS = __ENUM_MEMBERS__;
    var DYNAMIC_CHILDREN = Object.create(null);

    window.__kineSetSymbols = function (symbols) {
        var next = Object.create(null);
        (Array.isArray(symbols) ? symbols : []).forEach(function (entry) {
            if (!entry || typeof entry.owner !== "string" ||
                typeof entry.name !== "string" || typeof entry.className !== "string" ||
                !entry.owner || !entry.name || !entry.className) return;
            if (!next[entry.owner]) next[entry.owner] = Object.create(null);
            if (!next[entry.owner][entry.name]) next[entry.owner][entry.name] = entry.className;
        });
        DYNAMIC_CHILDREN = next;
    };

    monaco.languages.register({ id: "kinemium" });
    monaco.languages.setMonarchTokensProvider("kinemium", {
        keywords: ["and", "break", "continue", "do", "else", "elseif", "end", "export", "false", "for", "function", "if", "in", "local", "nil", "not", "or", "repeat", "return", "then", "true", "type", "until", "while"],
        kinemiumGlobals: GLOBALS,
        kinemiumTypes: TYPES,
        operators: ["+=", "-=", "*=", "/=", "//=", "%=", "^=", "..=", "==", "~=", "<=", ">=", "//", "..", "::", "->", ".", "#", "=", "<", ">", "+", "-", "*", "/", "%", "^"],
        symbols: /\+|-|\*|\/|%|\^|#|==|~=|<=|>=|<|>|=|\.\.\.?|::|->|\+=|-=|\*=|\/=|\/\/=|%=|\^=|\.\.=|\/\//,
        tokenizer: {
            root: [
                [/^#!.*$/, "comment"],
                [/--\[\[((?:[=]+)?)\[/, "comment", "@longcomment.$1"],
                [/--.*$/, "comment"],
                [/\[\[((?:[=]+)?)\[/, "string", "@longstring.$1"],
                [/\x60(?:\\.|[^\x60{\\]|\$(?!\{))*\{(?:[^{}]|\{[^{}]*\})*\}(?:\\.|[^\x60{\\])*\x60/, "string"],
                [/\x60[^\x60]*\x60/, "string"],
                [/"([^"\\]|\\.)*$/, "string.invalid"],
                [/'([^'\\]|\\.)*$/, "string.invalid"],
                [/"/, "string", "@string_double"],
                [/'/, "string", "@string_single"],
                [/\b(?:0[xX][0-9a-fA-F_]+|0[bB][01_]+)\b/, "number.hex"],
                [/\b\d[\d_]*(\.\d[\d_]*)?([eE][+-]?\d[\d_]*)?\b/, "number"],
                [/[a-zA-Z_]\w*/, { cases: { "@keywords": "keyword", "@kinemiumGlobals": "variable.predefined", "@kinemiumTypes": "type", "@default": "identifier" } }],
                [/[;{}()\[\],]/, "@brackets"],
                [/@symbols/, { cases: { "@operators": "operator", "@default": "" } }],
            ],
            longstring: [
                [/[^\[]+/, "string"], [/\[(=+)\[/, "string", "@push"],
                [/\](=+)\]/, "string", "@pop"], [/\[/, "string"], [/\]/, "string"],
            ],
            longcomment: [
                [/[^\[]+/, "comment"], [/\[(=+)\[/, "comment", "@push"],
                [/\](=+)\]/, "comment", "@pop"], [/\[/, "comment"], [/\]/, "comment"],
            ],
            string_double: [
                [/[^\\"]+/, "string"], [/\\./, "string.escape"], [/"/, "string", "@pop"],
            ],
            string_single: [
                [/[^\\']+/, "string"], [/\\./, "string.escape"], [/'/, "string", "@pop"],
            ],
        },
    });

    monaco.languages.setLanguageConfiguration("kinemium", {
        comments: { lineComment: "--", blockComment: ["--[[", "]]"] },
        brackets: [["{", "}"], ["[", "]"], ["(", ")"]],
        autoClosingPairs: [
            { open: "{", close: "}" }, { open: "[", close: "]" },
            { open: "(", close: ")" }, { open: "\"", close: "\"", notIn: ["string"] },
            { open: "'", close: "'", notIn: ["string", "comment"] },
            { open: "\x60", close: "\x60", notIn: ["string"] },
        ],
        surroundingPairs: [
            { open: "{", close: "}" }, { open: "[", close: "]" },
            { open: "(", close: ")" }, { open: "\"", close: "\"" },
            { open: "'", close: "'" }, { open: "\x60", close: "\x60" },
        ],
        indentationRules: {
            increaseIndentPattern: /^.*\b(function|then|do|repeat)\b.*$/,
            decreaseIndentPattern: /^\s*(end|until|else|elseif)\b/,
        },
        onEnterRules: [
            { beforeText: /^\s*(if|elseif|for|while)\b.*\bthen\s*$/, action: { indent: "indent" } },
            { beforeText: /^\s*function\b.*\(\s*\)\s*(?::[^{]+?)?\s*$/, action: { indent: "indent" } },
            { beforeText: /.*\bdo\s*$/, action: { indent: "indent" } },
            { beforeText: /^\s*else\s*$/, action: { indent: "indent" } },
            { beforeText: /^\s*(end|until)\b/, action: { indent: "outdent" } },
        ],
    });

    function memberFor(typeName, memberName) {
        var current = typeName, guard = 0;
        while (current && guard++ < 16) {
            var record = MEMBERS[current];
            var found = null;
            if (record) {
                record.properties.some(function (entry) {
                    if (entry.name === memberName) { found = { kind: "property", data: entry }; return true; }
                    return false;
                });
                if (found) return found;
                record.methods.some(function (entry) {
                    if (entry.name === memberName) { found = { kind: "method", data: entry }; return true; }
                    return false;
                });
                if (found) return found;
            }
            var children = DYNAMIC_CHILDREN[current];
            if (children && children[memberName]) {
                return {
                    kind: "property",
                    data: {
                        name: memberName,
                        type: children[memberName],
                        documentation: "Runtime child instance",
                    },
                };
            }
            current = record ? record.parent : null;
        }
        return null;
    }

    function normalizeType(typeName) {
        if (!typeName) return "Instance";
        var value = String(typeName).trim().replace(/\?+$/, "");
        if (value.charAt(0) === "{") return "Instance";
        if (value.indexOf("|") >= 0) value = value.split("|")[0].trim();
        if (value.indexOf(" ") >= 0) value = value.split(" ")[0];
        return value || "Instance";
    }

    function resolveType(expression, variables, depth) {
        if (!expression || depth > 12) return "any";
        var expr = String(expression).trim();
        while (expr.length >= 2 && expr.charAt(0) === "(" && expr.charAt(expr.length - 1) === ")") {
            expr = expr.slice(1, -1).trim();
        }
        if (variables && variables[expr]) return normalizeType(variables[expr]);
        if (GLOBAL_TYPES[expr]) return normalizeType(GLOBAL_TYPES[expr]);
        if (expr === "game") return "DataModel";
        if (expr === "workspace") return "Workspace";
        if (expr === "script" || expr === "plugin") return "Instance";
        if (/^(?:\"(?:[^\"\\]|\\.)*\"|'(?:[^'\\]|\\.)*'|\x60[^\x60]*\x60)$/.test(expr)) return "string";
        if (/^(?:true|false)$/.test(expr)) return "boolean";
        if (/^-?(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?$/.test(expr)) return "number";
        if (ENUM_MEMBERS[expr]) return expr;
        var service = expr.match(/^(?:game|[A-Za-z_]\w*)\s*:\s*GetService\s*\(\s*["']([^"']+)["']\s*\)$/);
        if (service && SERVICES.indexOf(service[1]) >= 0) return service[1];
        var created = expr.match(/^Instance\.new\s*\(\s*["']([^"']+)["']\s*\)$/);
        if (created && MEMBERS[created[1]]) return created[1];
        var enumType = expr.match(/^Enum\.([A-Za-z_]\w*)$/);
        if (enumType && ENUM_MEMBERS["Enum" + enumType[1] + "_INTERNAL"]) return "Enum" + enumType[1] + "_INTERNAL";
        var call = expr.match(/^(.+?)[.:]([A-Za-z_]\w*)\s*\([\s\S]*\)$/);
        if (call) {
            var callOwner = resolveType(call[1], variables, depth + 1);
            var callMember = memberFor(callOwner, call[2]);
            if (callMember && callMember.kind === "method") {
                var resultType = normalizeType(callMember.data.returns);
                if (resultType !== "any" && resultType !== "()" && resultType.charAt(0) !== "(")
                    return resultType;
            }
        }
        var globalCall = expr.match(/^([A-Za-z_]\w*)\s*\([\s\S]*\)$/);
        if (globalCall && GLOBAL_FUNCTIONS[globalCall[1]]) {
            var globalResult = normalizeType(GLOBAL_FUNCTIONS[globalCall[1]].returns);
            if (globalResult !== "any" && globalResult !== "()" && globalResult.charAt(0) !== "(")
                return globalResult;
        }
        var access = expr.match(/^(.+?)[.:]([A-Za-z_]\w*)$/);
        if (access) {
            var owner = resolveType(access[1], variables, depth + 1);
            var info = memberFor(owner, access[2]);
            if (info && info.kind === "property") return normalizeType(info.data.type);
            if (info && info.kind === "method") return normalizeType(info.data.returns);
        }
        return GLOBAL_VALUES[expr] && MEMBERS[expr] ? expr : "any";
    }

    function splitTopLevel(text) {
        var parts = [], depth = 0, quote = null, start = 0;
        for (var i = 0; i < text.length; i++) {
            var ch = text.charAt(i);
            if (quote) { if (ch === quote && text.charAt(i - 1) !== "\\") quote = null; continue; }
            if (ch === '"' || ch === "'" || ch === "\x60") quote = ch;
            else if (ch === "(" || ch === "[" || ch === "{" || ch === "<") depth++;
            else if (ch === ")" || ch === "]" || ch === "}" || (ch === ">" && text.charAt(i - 1) !== "-")) depth--;
            else if (ch === "," && depth === 0) { parts.push(text.slice(start, i)); start = i + 1; }
        }
        parts.push(text.slice(start));
        return parts.map(function (part) { return part.trim(); }).filter(function (part) { return part.length > 0; });
    }

    function declaredName(part) {
        var match = part.match(/^([A-Za-z_]\w*)\s*(?::\s*([\s\S]+))?$/);
        return match ? { name: match[1], type: match[2] ? normalizeType(match[2]) : null } : null;
    }

    function addParameters(text, symbols) {
        splitTopLevel(text).forEach(function (part) {
            var declared = declaredName(part);
            if (declared) symbols.variables[declared.name] = declared.type || "any";
        });
    }

    function collectSymbols(model, beforeLine) {
        var symbols = { variables: {}, functions: {} };
        var lines = model.getValue().split("\n");
        for (var i = 0; i < Math.min(beforeLine, lines.length); i++) {
            var line = lines[i].replace(/--.*$/, "");
            var match;
            var named = /\b(local\s+)?function\s+([A-Za-z_][\w.:]*)\s*(?:<[^>]*>)?\s*\(([^)]*)\)/g;
            while ((match = named.exec(line))) {
                if (/^[A-Za-z_]\w*$/.test(match[2])) {
                    symbols.variables[match[2]] = "any";
                    symbols.functions[match[2]] = match[3].trim();
                }
                addParameters(match[3], symbols);
                if (match[2].indexOf(":") >= 0) symbols.variables.self = "any";
            }
            var anonymous = /\bfunction\s*(?:<[^>]*>)?\s*\(([^)]*)\)/g;
            while ((match = anonymous.exec(line))) addParameters(match[1], symbols);
            var forIn = line.match(/\bfor\s+([A-Za-z_][\w\s,:]*?)\s+in\b/);
            if (forIn) addParameters(forIn[1], symbols);
            var forNumeric = line.match(/\bfor\s+([A-Za-z_]\w*)\s*=/);
            if (forNumeric) symbols.variables[forNumeric[1]] = "number";
            var local = line.match(/^\s*local\s+(?!function\b)([\s\S]+?)(?:\s*=\s*([\s\S]*))?$/);
            if (local) {
                var values = local[2] !== undefined ? splitTopLevel(local[2]) : [];
                splitTopLevel(local[1]).forEach(function (part, index) {
                    var declared = declaredName(part);
                    if (!declared) return;
                    var type = declared.type;
                    if (!type && values.length === 1 && index === 0) type = resolveType(values[0], symbols.variables, 0);
                    else if (!type && index < values.length && values.length > 1) type = resolveType(values[index], symbols.variables, 0);
                    symbols.variables[declared.name] = type || "any";
                });
                continue;
            }
            var assign = line.match(/^\s*([A-Za-z_]\w*)\s*=\s*(.+)$/);
            if (assign) symbols.variables[assign[1]] = resolveType(assign[2], symbols.variables, 0);
        }
        return symbols;
    }

    function inferVariables(model, beforeLine) {
        return collectSymbols(model, beforeLine).variables;
    }

    function membersFor(typeName) {
        var out = [], current = typeName, guard = 0;
        while (current && guard++ < 16) {
            var record = MEMBERS[current];
            var children = DYNAMIC_CHILDREN[current];
            if (!record && !children) break;
            if (record) {
                record.properties.forEach(function (entry) {
                    if (!out.some(function (item) { return item.name === entry.name; }))
                        out.push({ name: entry.name, kind: "property", data: entry });
                });
                record.methods.forEach(function (entry) {
                    if (!out.some(function (item) { return item.name === entry.name; }))
                        out.push({ name: entry.name, kind: "method", data: entry });
                });
            }
            if (children) {
                Object.keys(children).forEach(function (name) {
                    if (!out.some(function (item) { return item.name === name; })) {
                        out.push({
                            name: name,
                            kind: "property",
                            data: {
                                name: name,
                                type: children[name],
                                documentation: "Runtime child instance",
                            },
                        });
                    }
                });
            }
            current = record ? record.parent : null;
        }
        return out;
    }

    function parseAccess(line) {
        return line.match(/([A-Za-z_]\w*(?:(?:\s*[.:]\s*[A-Za-z_]\w*)(?:\s*\([^)]*\))*)*)\s*([.:])\s*([A-Za-z_]\w*)?$/);
    }
    function getRange(model, position) {
        var word = model.getWordUntilPosition(position);
        return {
            startLineNumber: position.lineNumber, endLineNumber: position.lineNumber,
            startColumn: word.startColumn, endColumn: word.endColumn,
        };
    }
    function completionKind(kind) {
        return kind === "method" ? monaco.languages.CompletionItemKind.Method
            : kind === "property" ? monaco.languages.CompletionItemKind.Property
            : monaco.languages.CompletionItemKind.EnumMember;
    }

    monaco.languages.registerCompletionItemProvider("kinemium", {
        triggerCharacters: [".", ":", "\"", ";"],
        provideCompletionItems: function (model, position) {
            var line = model.getValueInRange({
                startLineNumber: position.lineNumber, startColumn: 1,
                endLineNumber: position.lineNumber, endColumn: position.column,
            });
            var range = getRange(model, position);
            function names(list, kind) {
                return list.map(function (name) {
                    var fn = GLOBAL_FUNCTIONS[name];
                    var detail = fn
                        ? name + "(" + fn.parameters.join(", ") + "): " + fn.returns
                        : undefined;
                    return {
                        label: name,
                        kind: fn ? monaco.languages.CompletionItemKind.Function : kind,
                        insertText: name,
                        range: range,
                        detail: detail,
                        documentation: fn && fn.documentation ? fn.documentation : undefined,
                    };
                });
            }
            if (/GetService\s*\(\s*["'][^"']*$/.test(line))
                return { suggestions: names(SERVICES, monaco.languages.CompletionItemKind.Class) };
            if (/Instance\.new\s*\(\s*["'][^"']*$/.test(line))
                return { suggestions: names(CREATABLE, monaco.languages.CompletionItemKind.Class) };
            if (/\bEnum\.\s*[A-Za-z_]*$/.test(line))
                return { suggestions: names(ENUMS, monaco.languages.CompletionItemKind.Enum) };

            if (/(?:\blocal\s+[A-Za-z_]\w*\s*:|\bfunction\b[^)]*[(,]\s*(?:[A-Za-z_]\w*|\.\.\.)\s*:|->|::)\s*[A-Za-z_]\w*$/.test(line)) {
                var typeSeen = {}, typeNames = [];
                TYPES.concat(["any", "boolean", "buffer", "never", "nil", "number", "string", "thread", "unknown"]).forEach(function (name) {
                    if (!typeSeen[name]) { typeSeen[name] = true; typeNames.push(name); }
                });
                return { suggestions: names(typeNames, monaco.languages.CompletionItemKind.Class) };
            }

            var access = parseAccess(line);
            if (access) {
                var variables = inferVariables(model, position.lineNumber);
                var receiverType = resolveType(access[1].trim(), variables, 0);
                var prefix = access[3] || "";
                if (ENUM_MEMBERS[receiverType])
                    return { suggestions: names(ENUM_MEMBERS[receiverType], monaco.languages.CompletionItemKind.EnumMember) };
                var suggestions = membersFor(receiverType).filter(function (entry) {
                    return entry.name.toLowerCase().indexOf(prefix.toLowerCase()) === 0;
                }).map(function (entry) {
                    var data = entry.data;
                    var detail = entry.kind === "method"
                        ? data.name + "(" + data.parameters.join(", ") + "): " + data.returns
                        : data.name + ": " + data.type;
                    return {
                        label: entry.name, kind: completionKind(entry.kind),
                        insertText: entry.name, range: range, detail: detail,
                        documentation: data.documentation || undefined,
                    };
                });
                return { suggestions: suggestions };
            }

            var seen = {}, all = [];
            var symbols = collectSymbols(model, position.lineNumber - 1);
            Object.keys(symbols.variables).forEach(function (name) {
                if (seen[name]) return;
                seen[name] = true;
                var params = symbols.functions[name];
                var type = symbols.variables[name];
                all.push({
                    label: name,
                    kind: params !== undefined ? monaco.languages.CompletionItemKind.Function
                        : monaco.languages.CompletionItemKind.Variable,
                    insertText: name,
                    range: range,
                    sortText: "0" + name,
                    detail: params !== undefined ? name + "(" + params + ")" : (type && type !== "any" ? name + ": " + type : undefined),
                });
            });
            GLOBALS.forEach(function (name) {
                if (!seen[name]) { seen[name] = true; all.push(names([name], monaco.languages.CompletionItemKind.Variable)[0]); }
            });
            VALUE_TYPES.forEach(function (name) {
                if (!seen[name]) { seen[name] = true; all.push(names([name], monaco.languages.CompletionItemKind.Class)[0]); }
            });
            return { suggestions: all };
        },
    });

    monaco.languages.registerHoverProvider("kinemium", {
        provideHover: function (model, position) {
            var word = model.getWordAtPosition(position);
            if (!word) return null;
            var globalData = GLOBAL_FUNCTIONS[word.word];
            if (globalData) {
                var globalSignature = word.word + "(" + globalData.parameters.join(", ") + "): " + globalData.returns;
                var globalValue = "**" + word.word + "**\n\n" + globalSignature;
                if (globalData.documentation) globalValue += "\n\n" + globalData.documentation;
                return { contents: [{ value: globalValue }] };
            }
            var line = model.getLineContent(position.lineNumber).slice(0, word.startColumn - 1);
            var prefix = line.match(/^(.*?)[.:]\s*$/);
            if (!prefix) return null;
            var variables = inferVariables(model, position.lineNumber);
            var typeName = resolveType(prefix[1], variables, 0);
            var member = memberFor(typeName, word.word);
            if (!member) return null;
            var data = member.data;
            var signature = member.kind === "method"
                ? data.name + "(" + data.parameters.join(", ") + "): " + data.returns
                : data.name + ": " + data.type;
            var value = "**" + typeName + "." + data.name + "**\n\n" + signature;
            if (data.documentation) value += "\n\n" + data.documentation;
            return { contents: [{ value: value }] };
        },
    });

    function openCall(line) {
        var depth = 0, quote = null;
        for (var i = line.length - 1; i >= 0; i--) {
            var ch = line.charAt(i);
            if (quote) { if (ch === quote && line.charAt(i - 1) !== "\\") quote = null; continue; }
            if (ch === '"' || ch === "'" || ch === "\x60") { quote = ch; continue; }
            if (ch === ")" || ch === "]" || ch === "}") depth++;
            else if (ch === "(" || ch === "[" || ch === "{") {
                if (depth === 0) {
                    if (ch !== "(") return null;
                    return { callee: line.slice(0, i).replace(/\s+$/, ""), args: line.slice(i + 1) };
                }
                depth--;
            }
        }
        return null;
    }

    function argumentIndex(args) {
        var depth = 0, quote = null, index = 0;
        for (var i = 0; i < args.length; i++) {
            var ch = args.charAt(i);
            if (quote) { if (ch === quote && args.charAt(i - 1) !== "\\") quote = null; continue; }
            if (ch === '"' || ch === "'" || ch === "\x60") quote = ch;
            else if (ch === "(" || ch === "[" || ch === "{") depth++;
            else if (ch === ")" || ch === "]" || ch === "}") depth--;
            else if (ch === "," && depth === 0) index++;
        }
        return index;
    }

    function signatureHelp(name, data, index) {
        var variants = data.overloads && data.overloads.length ? data.overloads : [data];
        var signatures = variants.map(function (variant) {
            return {
                label: name + "(" + variant.parameters.join(", ") + "): " + variant.returns,
                parameters: variant.parameters.map(function (parameter) {
                    return { label: parameter };
                }),
                documentation: data.documentation || undefined,
            };
        });
        var active = 0;
        for (var i = 0; i < variants.length; i++) {
            var params = variants[i].parameters;
            var variadic = params.length > 0 && params[params.length - 1].indexOf("...") === 0;
            if (params.length > index || variadic) { active = i; break; }
        }
        var activeParams = variants[active].parameters;
        var activeParameter = index;
        if (activeParams.length > 0 && index >= activeParams.length &&
            activeParams[activeParams.length - 1].indexOf("...") === 0)
            activeParameter = activeParams.length - 1;
        return {
            value: { signatures: signatures, activeSignature: active, activeParameter: activeParameter },
            dispose: function () {},
        };
    }

    monaco.languages.registerSignatureHelpProvider("kinemium", {
        signatureHelpTriggerCharacters: ["(", ","],
        signatureHelpRetriggerCharacters: [","],
        provideSignatureHelp: function (model, position) {
            var line = model.getLineContent(position.lineNumber).slice(0, position.column - 1);
            var call = openCall(line);
            if (!call) return null;
            var index = argumentIndex(call.args);
            var access = parseAccess(call.callee);
            if (!access || !access[3]) {
                var globalCall = call.callee.match(/(?:^|[^\w.:])([A-Za-z_]\w*)$/);
                var globalData = globalCall && GLOBAL_FUNCTIONS[globalCall[1]];
                if (!globalData) return null;
                return signatureHelp(globalCall[1], globalData, index);
            }
            var variables = inferVariables(model, position.lineNumber);
            var typeName = resolveType(access[1].trim(), variables, 0);
            var member = memberFor(typeName, access[3]);
            if (!member || member.kind !== "method") return null;
            return signatureHelp(member.data.name, member.data, index);
        },
    });

    var NUMBER_LITERAL = /^-?(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?$/;

    function clampUnit(value) {
        return Math.max(0, Math.min(1, value));
    }

    function hsvToRgb(h, s, v) {
        h = ((h % 1) + 1) % 1;
        var i = Math.floor(h * 6), f = h * 6 - i;
        var p = v * (1 - s), q = v * (1 - f * s), t = v * (1 - (1 - f) * s);
        return [[v, t, p], [q, v, p], [p, v, t], [p, q, v], [t, p, v], [v, p, q]][i % 6];
    }

    function rgbToHsv(r, g, b) {
        var max = Math.max(r, g, b), min = Math.min(r, g, b), d = max - min, h = 0;
        if (d > 0) {
            if (max === r) h = ((g - b) / d) % 6;
            else if (max === g) h = (b - r) / d + 2;
            else h = (r - g) / d + 4;
            h /= 6;
            if (h < 0) h += 1;
        }
        return [h, max === 0 ? 0 : d / max, max];
    }

    function parseColor3(kind, args) {
        var parts = splitTopLevel(args);
        if (kind === "fromHex") {
            if (parts.length !== 1) return null;
            var hex = parts[0].match(/^["']#?([0-9a-fA-F]{3}|[0-9a-fA-F]{6})["']$/);
            if (!hex) return null;
            var digits = hex[1].length === 3 ? hex[1].replace(/(.)/g, "$1$1") : hex[1];
            return {
                red: parseInt(digits.slice(0, 2), 16) / 255,
                green: parseInt(digits.slice(2, 4), 16) / 255,
                blue: parseInt(digits.slice(4, 6), 16) / 255,
                alpha: 1,
            };
        }
        if (parts.length > 3) return null;
        var values = [0, 0, 0];
        for (var i = 0; i < parts.length; i++) {
            if (!NUMBER_LITERAL.test(parts[i])) return null;
            values[i] = parseFloat(parts[i]);
        }
        if (kind === "fromRGB") values = values.map(function (value) { return value / 255; });
        else if (kind === "fromHSV") values = hsvToRgb(values[0], clampUnit(values[1]), clampUnit(values[2]));
        return { red: clampUnit(values[0]), green: clampUnit(values[1]), blue: clampUnit(values[2]), alpha: 1 };
    }

    function formatUnit(value) {
        return String(Math.round(clampUnit(value) * 1000) / 1000);
    }

    function colorPresentations(color, preferred) {
        var r = color.red, g = color.green, b = color.blue;
        var hsv = rgbToHsv(r, g, b);
        function byte(value) { return Math.round(clampUnit(value) * 255); }
        function hex(value) { var text = byte(value).toString(16).toUpperCase(); return text.length < 2 ? "0" + text : text; }
        var forms = {
            fromRGB: "Color3.fromRGB(" + byte(r) + ", " + byte(g) + ", " + byte(b) + ")",
            "new": "Color3.new(" + formatUnit(r) + ", " + formatUnit(g) + ", " + formatUnit(b) + ")",
            fromHex: 'Color3.fromHex("#' + hex(r) + hex(g) + hex(b) + '")',
            fromHSV: "Color3.fromHSV(" + formatUnit(hsv[0]) + ", " + formatUnit(hsv[1]) + ", " + formatUnit(hsv[2]) + ")",
        };
        var order = [preferred, "fromRGB", "new", "fromHex", "fromHSV"];
        var seen = {}, out = [];
        order.forEach(function (kind) {
            if (!forms[kind] || seen[kind]) return;
            seen[kind] = true;
            out.push(forms[kind]);
        });
        return out;
    }

    monaco.languages.registerColorProvider("kinemium", {
        provideDocumentColors: function (model) {
            var out = [];
            var count = model.getLineCount();
            for (var lineNumber = 1; lineNumber <= count && out.length < 1000; lineNumber++) {
                var text = model.getLineContent(lineNumber);
                if (text.indexOf("Color3") < 0) continue;
                var pattern = /\bColor3\s*\.\s*(new|fromRGB|fromHSV|fromHex)\s*\(([^()]*)\)/g;
                var match;
                while ((match = pattern.exec(text))) {
                    var color = parseColor3(match[1], match[2]);
                    if (!color) continue;
                    out.push({
                        color: color,
                        range: {
                            startLineNumber: lineNumber, startColumn: match.index + 1,
                            endLineNumber: lineNumber, endColumn: match.index + match[0].length + 1,
                        },
                    });
                }
            }
            return out;
        },
        provideColorPresentations: function (model, info) {
            var original = model.getValueInRange(info.range);
            var kind = (original.match(/Color3\s*\.\s*(new|fromRGB|fromHSV|fromHex)/) || [])[1] || "fromRGB";
            return colorPresentations(info.color, kind).map(function (text) {
                return { label: text, textEdit: { range: info.range, text: text } };
            });
        },
    });

    window.__kineSetDiagnostics = function (markers) {
        var ed = window.__kineEditor;
        if (!ed || !window.__kineMonaco) return;
        var model = ed.getModel();
        if (!model) return;
        window.__kineMonaco.editor.setModelMarkers(model, "kinemium", markers.map(function (mk) {
            return {
                startLineNumber: mk.line, startColumn: mk.column,
                endLineNumber: mk.line,
                endColumn: Math.max(mk.endColumn, mk.column + 1),
                message: mk.message,
                severity: mk.warning ? window.__kineMonaco.MarkerSeverity.Warning
                    : window.__kineMonaco.MarkerSeverity.Error,
            };
        }));
    };
};
"""


def write_word_tables(global_names, types) -> None:
    chunks = ["package classes\n"]
    for name, words in (("CODE_KINEMIUM_GLOBALS", global_names), ("CODE_KINEMIUM_TYPES", types)):
        lines = []
        line = "\t"
        for word in sorted(words):
            piece = f'"{word}",'
            if len(line) + len(piece) + 4 > 100:
                lines.append(line.rstrip())
                line = "\t"
            line += piece + " "
        lines.append(line.rstrip())
        chunks.append(name + " := [?]string {\n" + "\n".join(lines) + "\n}\n")
    WORDS_OUTPUT.write_text("\n".join(chunks), encoding="utf-8")


def main() -> int:
    with tempfile.TemporaryDirectory() as tmp:
        definitions = Path(tmp) / "kinemiumTypes.d.luau"
        subprocess.run(
            [sys.executable, str(HERE / "generate_definitions.py"), "--output", str(definitions)],
            check=True,
            cwd=ENGINE_ROOT,
        )
        source = definitions.read_text(encoding="utf-8")

    match = re.search(r"#METADATA#(\{.*\})", source)
    if not match:
        raise SystemExit("definitions output has no METADATA header")
    meta = json.loads(match.group(1))
    creatable = sorted(set(meta["CREATABLE_INSTANCES"]))
    services = sorted(set(meta["SERVICES"]))
    declared = set(re.findall(r"declare extern type (\w+)", source))
    enums = sorted({
        name[: -len("_INTERNAL")].removeprefix("Enum")
        for name in declared if name.endswith("_INTERNAL")
    })
    declared_aliases = set(re.findall(r"(?m)^(?:export\s+)?type\s+(\w+)\s*=", source))
    types = sorted({name for name in declared if not name.endswith("_INTERNAL")} | declared_aliases)
    members, enum_members = parse_member_metadata(source)
    add_declared_table_members(source, members)
    engine_root = ENGINE_ROOT / "src" / "engine"
    add_native_global_members(engine_root, members)
    builtin_path = ENGINE_ROOT / "vendor" / "luau" / "Analysis" / "src" / "EmbeddedBuiltinDefinitions.cpp"
    builtin_source = builtin_path.read_text(encoding="utf-8") if builtin_path.is_file() else ""
    global_sources = [source, builtin_source]
    global_functions = collect_global_functions(global_sources)
    global_names = collect_global_names(global_sources)
    global_types = collect_global_types(source)
    value_types = collect_value_types(global_sources)

    output = TEMPLATE
    output = output.replace("__CREATABLE__", json.dumps(creatable))
    output = output.replace("__SERVICES__", json.dumps(services))
    output = output.replace("__TYPES__", json.dumps(types))
    output = output.replace("__ENUMS__", json.dumps(enums))
    output = output.replace("__GLOBALS__", json.dumps(global_names))
    output = output.replace("__VALUE_TYPES__", json.dumps(value_types))
    output = output.replace("__GLOBAL_FUNCTIONS__", json.dumps(global_functions, separators=(",", ":")))
    output = output.replace("__GLOBAL_TYPES__", json.dumps(global_types, separators=(",", ":")))
    output = output.replace("__MEMBERS__", json.dumps(members, separators=(",", ":")))
    output = output.replace("__ENUM_MEMBERS__", json.dumps(enum_members, separators=(",", ":")))

    OUTPUT.write_text(output, encoding="utf-8")
    write_word_tables(global_names, types)
    print(
        f"{OUTPUT}: creatable={len(creatable)} services={len(services)} "
        f"types={len(types)} enums={len(enums)} member_types={len(members)}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
