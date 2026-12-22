const assert = require("node:assert/strict");
const fs = require("node:fs");
const vm = require("node:vm");

let completionProvider;
let signatureHelpProvider;
let colorProvider;

const monaco = {
    languages: {
        CompletionItemKind: {
            Method: 1,
            Property: 2,
            EnumMember: 3,
            Class: 4,
            Enum: 5,
            Text: 6,
            Function: 7,
            Variable: 8,
        },
        register() {},
        setMonarchTokensProvider() {},
        setLanguageConfiguration() {},
        registerCompletionItemProvider(_id, provider) {
            completionProvider = provider;
        },
        registerHoverProvider() {},
        registerColorProvider(_id, provider) {
            colorProvider = provider;
        },
        registerSignatureHelpProvider(_id, provider) {
            signatureHelpProvider = provider;
        },
    },
};

const context = { window: {}, monaco };
const source = fs.readFileSync(
    require("node:path").join(__dirname, "../../src/engine/assets/monaco-kinemium.js"),
    "utf8",
);
vm.runInNewContext(source, context);
context.window.__kineRegisterKinemiumLanguage(monaco);

function editorContext(text) {
    const lines = text.split("\n");
    const line = lines[lines.length - 1];
    const column = line.length + 1;
    const startColumn = line.search(/[A-Za-z0-9_]*$/) + 1;
    const model = {
        getValue: () => text,
        getValueInRange: () => line.slice(0, column - 1),
        getWordUntilPosition: () => ({ startColumn, endColumn: column }),
        getLineContent: (lineNumber) => lines[lineNumber - 1],
    };
    return { model, position: { lineNumber: lines.length, column } };
}

function suggestions(text) {
    const { model, position } = editorContext(text);
    return completionProvider.provideCompletionItems(model, position).suggestions;
}

function expectSuggestion(text, expected) {
    const result = suggestions(text);
    assert.ok(
        result.some((entry) => entry.label === expected),
        `Expected ${JSON.stringify(text)} to suggest ${expected}; got ${result.map((entry) => entry.label).join(", ")}`,
    );
}

function expectNoSuggestion(text, unexpected) {
    const result = suggestions(text);
    assert.ok(
        !result.some((entry) => entry.label === unexpected),
        `Expected ${JSON.stringify(text)} not to suggest ${unexpected}`,
    );
}

function expectSignature(text, expectedPrefix) {
    const { model, position } = editorContext(text);
    const result = signatureHelpProvider.provideSignatureHelp(model, position);
    assert.ok(result, `Expected signature help for ${text}`);
    assert.ok(
        result.value.signatures[0].label.startsWith(expectedPrefix),
        `Expected signature ${expectedPrefix}; got ${result.value.signatures[0].label}`,
    );
}

for (const type of ["CFrame", "Vector2", "Vector3", "Color3", "UDim", "UDim2", "BrickColor", "NumberRange", "Random"]) {
    expectSuggestion(`${type}.n`, "new");
}

expectSuggestion('Instance.n', "new");
expectSuggestion('GetService("W', "Workspace");
expectSuggestion('Instance.new("P', "Part");
expectSuggestion("Enum.", "Material");
expectSuggestion("Enum.Material.G", "Ground");

for (const [prefix, member] of [
    ["math.cl", "clamp"],
    ["table.in", "insert"],
    ["os.t", "time"],
    ["coroutine.re", "resume"],
    ["buffer.cr", "create"],
    ["utf8.ch", "char"],
    ["bit32.ba", "band"],
    ["debug.in", "info"],
    ["string.fo", "format"],
    ["task.wa", "wait"],
    ["Classes.de", "define"],
    ["_RUNTIME.ve", "version"],
]) {
    expectSuggestion(prefix, member);
}

for (const name of [
    "gcinfo", "getfenv", "setfenv", "rawequal", "rawlen", "newproxy",
    "version", "warn", "collectgarbage", "UserSettings", "wait", "spawn", "delay",
    "Classes", "Game", "Workspace", "IsServer", "IsClient", "IsEditor", "IsWeb",
    "BuildTarget", "ishared", "renderer", "task", "Signal", "KinemiumSignal",
    "KinemiumScriptSignal", "_LUAU",
]) {
    expectSuggestion(name.slice(0, 2), name);
}

expectSuggestion("local p: BaseP", "BasePart");
expectSuggestion("local function f(p: BaseP", "BasePart");
expectSuggestion("local x = y :: BaseP", "BasePart");
expectSuggestion("Vec", "Vector3");
expectSuggestion("local spawnPoint = workspace.Spawn\nspawnP", "spawnPoint");
expectNoSuggestion("Pa", "Part");
expectNoSuggestion("Ba", "BasePart");
expectNoSuggestion("Light", "Lighting");
assert.equal(suggestions("Part.").length, 0);
expectSuggestion("task.sy", "synchronize");
expectSuggestion("Signal.n", "new");
expectSuggestion("KinemiumSignal.n", "new");
expectSuggestion("KinemiumScriptSignal.n", "new");
expectSuggestion("renderer.W", "Width");
expectSuggestion("renderer.Pool.n", "new");
expectSuggestion("renderer.Hook.n", "new");
expectSuggestion("renderer.Font.n", "new");
expectSuggestion("local signal = Signal.new()\nsignal.C", "Connect");
expectSuggestion("local part: Part\npart.T", "Touched");
expectSuggestion("local part: Part\npart.Touched.", "Connect");
expectSuggestion("local part: Part\npart.Touched:Con", "Connect");
expectSuggestion("local part: Part\nlocal signal = part.Touched\nsignal.C", "Connect");
expectSuggestion("local pool = renderer.Pool\npool.r", "remove");
expectSuggestion("local settings = UserSettings()\nsettings.GameSettings.C", "ControlMode");
expectSuggestion("local settings = UserSettings()\nsettings.Is", "IsUserFeatureEnabled");
expectSuggestion("renderer.RuntimeLibrary.d", "dt");
expectSuggestion("renderer.Mesh.G", "GetMesh");
expectSuggestion("renderer.Shader.L", "LoadShader");
expectSuggestion("renderer.Freecam.G", "GetCFrame");
expectSuggestion("renderer.Texture.L", "LoadTextureFromFile");
expectSuggestion("renderer.Blur.e", "enabled");
expectSuggestion("renderer.MeshPool.D", "DrawMesh");
expectSuggestion("local cf = CFrame.new(0, 0, 0)\ncf.P", "Position");
expectSuggestion("local cf = CFrame.new(0, 0, 0)\ncf.I", "Inverse");
expectSuggestion("local v = Vector3.new(1, 2, 3)\nv.M", "Magnitude");
expectSuggestion('local part = workspace:WaitForChild("Part")\npart.D', "Destroy");
expectSuggestion('local text = "hello"\ntext.s', "sub");
expectSuggestion("local cf: CFrame\ncf.P", "Position");

context.window.__kineSetSymbols([
    { owner: "Workspace", name: "GeneratedPart", className: "Part" },
]);
expectSuggestion("workspace.G", "GeneratedPart");

expectSignature("print(", "print(");
expectSignature("UserSettings(", "UserSettings(");
expectSignature("collectgarbage(", "collectgarbage(");
expectSignature("math.clamp(", "clamp(");
expectSignature("CFrame.new(", "new(");
expectSignature("CFrame.lookAt(", "lookAt(at: Vector3, lookAt: Vector3, up: Vector3?)");
expectSignature("UDim2.fromOffset(", "fromOffset(x: number, y: number)");
expectSignature("local c = Color3.fromRGB(", "fromRGB(red: number");

function signatureAt(text) {
    const { model, position } = editorContext(text);
    return signatureHelpProvider.provideSignatureHelp(model, position).value;
}

const cframeNew = signatureAt("CFrame.new(");
assert.ok(cframeNew.signatures.length >= 5, "CFrame.new should expose its overloads");
assert.equal(cframeNew.activeParameter, 0);
const cframeXYZ = signatureAt("CFrame.new(1, 2, ");
assert.ok(cframeXYZ.signatures[cframeXYZ.activeSignature].label.startsWith("new(x: number, y: number, z: number)"));
assert.equal(cframeXYZ.activeParameter, 2);
const nested = signatureAt("local cf = CFrame.new(Vector3.new(1, 2, 3), ");
assert.ok(nested.signatures[nested.activeSignature].label.startsWith("new(position: Vector3, lookAt: Vector3)"));
assert.equal(nested.activeParameter, 1);
const inner = signatureAt("CFrame.new(Vector3.new(1, ");
assert.ok(inner.signatures[inner.activeSignature].label.startsWith("new(x: number?, y: number?, z: number?)"));
assert.equal(inner.activeParameter, 1);
expectSignature("renderer.Mesh.GetMesh(", "GetMesh(");
expectSignature("local part: Part\npart.Touched:Connect(", "Connect(callback: (...any) -> ()): KinemiumConnection");
const rendererMeshMethod = suggestions("renderer.Mesh.G").find((entry) => entry.label === "GetMesh");
assert.equal(rendererMeshMethod.kind, monaco.languages.CompletionItemKind.Method);

const plotSource = [
    'local Players = game:GetService("Players")',
    "local plots = workspace.MapContainer",
    "local function createPlot(player: Player)",
    '    local plotModel = Instance.new("Model")',
    "    for index, child in plots:GetChildren() do",
    "        local a, b = 1, Vector3.new()",
    "    end",
    "end",
    "Players.PlayerAdded:Connect(function(newPlayer)",
].join("\n");
expectSuggestion(plotSource + "\n    crea", "createPlot");
expectSuggestion(plotSource + "\n    newP", "newPlayer");
expectSuggestion(plotSource + "\n    plotM", "plotModel");
expectSuggestion(plotSource + "\n    chi", "child");
expectSuggestion(plotSource + "\n    ind", "index");
expectSuggestion(plotSource + "\n    b", "b");
expectSuggestion(plotSource + "\n    player.N", "Name");
expectSuggestion(plotSource + "\n    plotModel:SetA", "SetAttribute");
expectSuggestion(plotSource + "\n    b.M", "Magnitude");
const createPlot = suggestions(plotSource + "\n    crea").find((entry) => entry.label === "createPlot");
assert.equal(createPlot.kind, monaco.languages.CompletionItemKind.Function);
assert.equal(createPlot.detail, "createPlot(player: Player)");

function colorModel(text) {
    const lines = text.split("\n");
    return {
        getLineCount: () => lines.length,
        getLineContent: (lineNumber) => lines[lineNumber - 1],
        getValueInRange: (range) => lines[range.startLineNumber - 1].slice(range.startColumn - 1, range.endColumn - 1),
    };
}

const colorSource = [
    "local a = Color3.fromRGB(255, 0, 128)",
    "local b = Color3.new(0, 0.5, 1)",
    'local c = Color3.fromHex("#00FF00")',
    "local d = Color3.fromHSV(0, 1, 1)",
    "local e = Color3.new(x, 0, 0)",
].join("\n");
const colors = colorProvider.provideDocumentColors(colorModel(colorSource));
assert.equal(colors.length, 4);
assert.equal(
    JSON.stringify(colors.map((entry) => [entry.color.red, entry.color.green, entry.color.blue].map((v) => Math.round(v * 255)))),
    JSON.stringify([[255, 0, 128], [0, 128, 255], [0, 255, 0], [255, 0, 0]]),
);
assert.equal(colorSource.split("\n")[0].slice(colors[0].range.startColumn - 1, colors[0].range.endColumn - 1), "Color3.fromRGB(255, 0, 128)");
const presentations = colorProvider.provideColorPresentations(colorModel(colorSource), {
    range: colors[1].range,
    color: { red: 1, green: 0.5, blue: 0, alpha: 1 },
});
assert.equal(presentations[0].label, "Color3.new(1, 0.5, 0)");
assert.equal(presentations[0].textEdit.text, "Color3.new(1, 0.5, 0)");
assert.ok(presentations.some((entry) => entry.label === "Color3.fromRGB(255, 128, 0)"));
assert.ok(presentations.some((entry) => entry.label === 'Color3.fromHex("#FF8000")'));

console.log("Monaco completion regression checks passed.");
