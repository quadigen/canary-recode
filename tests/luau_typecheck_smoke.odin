#+build !js
package main

import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"

main :: proc() {
	script_vm := vm.New()
	environment: engine_runtime.Environment
	engine_runtime.Environment_Init(&environment, &script_vm)
	defer {
		vm.Close(&script_vm)
		engine_runtime.Environment_Destroy(&environment)
	}

	ok, err := vm.Run(
		&script_vm,
		`
local service = game:GetService("LuauService")
local sourceOfModule = "return 1"
local function resolve(context, operation, name)
	if operation == "global" and name == "script" then
		return context
	elseif operation == "member" and name == "Parent" then
		return "folder"
	elseif context == "folder" and name == "Numbers" then
		return "Numbers", sourceOfModule
	elseif context == "folder" and name == "Inner (test)" then
		return "Inner", "return { value = 42 }"
	elseif context == "folder" and name == "Consumer" then
		return "@editor"
	end
end

local longestStep = 0
local function step(callback)
	local started = os.clock()
	local a, b = callback()
	longestStep = math.max(longestStep, os.clock() - started)
	return a, b
end

local function finish(id)
	local deadline = os.clock() + 20
	while os.clock() < deadline do
		local status, result = step(function()
			return service:PollTypeCheck(id, resolve)
		end)
		if status ~= "Pending" then
			assert(status == "Done", status)
			return result
		end
	end
	error("The background check did not finish")
end

local function background(source)
	return finish(step(function()
		return service:BeginTypeCheck(source)
	end))
end

local function describe(diagnostics)
	local lines = {}
	for _, d in ipairs(diagnostics) do
		table.insert(lines, table.concat({ d.Kind, d.Line, d.Column, d.EndLine, d.EndColumn, d.Message, d.Rule or "" }, "|"))
	end
	return table.concat(lines, "\n")
end

local function check(source, count)
	local result = service:TypeCheck(source, resolve)
	assert(type(result) == "table")
	assert(describe(background(source)) == describe(result), "The background check differs for " .. source)
	local diagnostics = {}
	for _, diagnostic in ipairs(result) do
		if diagnostic.Kind ~= "Lint warning" then
			table.insert(diagnostics, diagnostic)
		end
	end
	assert(#diagnostics == count, ("Expected %d diagnostics, got %d for %s"):format(count, #diagnostics, source))
	return diagnostics
end

local import = "local m = require(script.Parent.Numbers)\n"
local errors = check(import .. "print(m + true)", 1)
assert(errors[1].Line == 2 and errors[1].Column > 0 and errors[1].Kind == "Type error")
assert(errors[1].Message:find("number", 1, true) and errors[1].Message:find("boolean", 1, true))
check(import .. "print(m + 2)", 0)
check("local a: number = true\nlocal b: string = 1", 2)
check("--!nocheck\nlocal a: number = true", 0)
check("--!nonstrict\n" .. import .. "print(m + true)", 0)
assert(check("local function broken(", 1)[1].Kind == "Syntax error")
check('local folder = script.Parent\nlocal m = require(folder:WaitForChild("Inner (test)"))\nprint(m.value + false)', 1)
check('local folder = script.Parent\nlocal function f(folder: any) return require(folder.Numbers) end', 0)
check('local m = require(script.Parent.Unknown)\nprint(m + true)', 0)
-- Lighting imported properties (FogColor etc.) are writable typed props.
check("local lighting = game:GetService(\"Lighting\")\nlighting.FogColor = Color3.new(1, 1, 1)\nlighting.FogEnd = 1000\nlighting.Brightness = 2", 0)
check("local lighting = game:GetService(\"Lighting\")\nlighting.FogColor = 5", 1)
check("local part = workspace.Spawn\nprint(part.Name)", 0)
check("local vision = game.ReplicatedStorage.Vision\nprint(vision)", 0)
check("workspace.Enable3D = false", 1)
check('local armor = Instance.new("Armor", workspace)\narmor.Health = 100\narmor:TakeDamage(5)', 0)
check('local part = Instance.new("Part")\npart.Anchored = 5', 1)
check("local cf = CFrame.lookAt(Vector3.new(0, 0, 0), Vector3.new(0, 0, 1))\nprint(cf)", 0)

sourceOfModule = 'return require(script.Parent["Inner (test)"]).value'
check(import .. "print(m + true)", 1)
sourceOfModule = "return require(script.Parent.Consumer)"
assert(check("return require(script.Parent.Numbers)", 1)[1].Message:find("Cyclic", 1, true))

sourceOfModule = [=[
export type Box<T> = { value: T }
type Private = number
-- export type Fake = boolean
return {}
]=]
local types = service:GetExportedTypes(sourceOfModule)
assert(#types == 1 and types[1] == "Box")
check(import .. "local a: m.Box<number> = { value = 1 }", 0)
check(import .. "local a: m.Box<number> = { value = true }", 1)
check(import .. "local a: m.Private = 1", 1)

sourceOfModule = [=[
local M = {}
function M.combine(x: string, y: unknown)
    return x .. y
end
function M.wrap<T>(value: T): { value: T }
    return { value = value }
end
return M
]=]
for _ = 1, 20 do
    local results = service:TypeCheck(import .. "local value: number = m", resolve)
    assert(type(results) == "table")
    local mismatch = false
    for _, diagnostic in ipairs(results) do
        if diagnostic.Kind == "Type error" and diagnostic.Line == 2 then
            assert(type(diagnostic.Message) == "string" and #diagnostic.Message > 0)
            mismatch = true
        end
    end
    assert(mismatch, "Imported type mismatch was not reported")
end

local function hasLint(source, rule)
	for _, diagnostic in ipairs(service:TypeCheck(source, resolve)) do
		if diagnostic.Kind == "Lint warning" and diagnostic.Rule == rule then
			return true
		end
	end
	return false
end
assert(table.find(service:GetLintRules(), "LocalUnused"))
assert(hasLint("local unused = 1", "LocalUnused"))
assert(not hasLint("--!nolint LocalUnused\nlocal unused = 1", "LocalUnused"))
assert(not hasLint("--!nolint\nlocal unused = 1", "LocalUnused"))
assert(hasLint("--!optimize 9\nreturn 1", "CommentDirective"))
assert(hasLint("local x = 1\n--!native\nreturn x", "CommentDirective"))
assert(not hasLint("--!strict\n--!optimize 2\n--!native\nreturn 1", "CommentDirective"))
check("--!nolint\nlocal a: number = false", 1)

local large = {}
for i = 1, 3000 do
	table.insert(large, ("local function f%d(a, b) local t = { x = a, y = b } return t.x + t.y * %d end"):format(i, i))
end
large = table.concat(large, "\n")
longestStep = 0
assert(type(background(large)) == "table")
assert(longestStep < 0.05, ("A background check held the caller for %.0f ms"):format(longestStep * 1000))

local replaced = service:BeginTypeCheck(large)
local latest = service:BeginTypeCheck("local a: number = true")
assert(latest ~= replaced)
local replacedStatus, replacedResult = service:PollTypeCheck(replaced, resolve)
assert(replacedStatus == "Replaced" and replacedResult == nil)
assert(#finish(latest) == 2)
assert(service:BeginTypeCheck(string.rep(" ", 512 * 1024 + 1)) == nil)

local unanswered = service:BeginTypeCheck(import .. "print(m)")
assert(unanswered)
`,
		"luau_typecheck_smoke",
	)
	assert(ok, err)
	fmt.println("LUAU_TYPECHECK_SMOKE_PASSED")
}
