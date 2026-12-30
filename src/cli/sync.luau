local root, verbose = ...
local Project = game:GetService("Project")
local Filesystem = game:GetService("Filesystem")
local HttpService = game:GetService("HttpService")
local SceneService = game:GetService("SceneService")

local SCRIPTS = { Script = true, LocalScript = true, ModuleScript = true }
local DUPLICATE = {}
local suffixes = {
	{ ".server.luau", "Script", "Luau" },
	{ ".server.lua", "Script", "Luau" },
	{ ".client.luau", "LocalScript", "Luau" },
	{ ".client.lua", "LocalScript", "Luau" },
	{ ".luau", "ModuleScript", "Luau" },
	{ ".lua", "ModuleScript", "Luau" },
}
local syncedLanguages = { Luau = { Script = true, LocalScript = true, ModuleScript = true } }
local changed = 0

for _, language in game:GetService("NativePluginLoader"):GetScriptLanguages() do
	local files = HttpService:JSONDecode(language.Info).files
	syncedLanguages[language.Name] = {}
	for class, suffix in if type(files) == "table" then files else {} do
		syncedLanguages[language.Name][class] = true
		table.insert(suffixes, { suffix, class, language.Name })
	end
end
table.sort(suffixes, function(a, b)
	return #a[1] > #b[1]
end)

local function check(ok, message)
	if not ok then
		error(message, 0)
	end
	return ok
end

local function validName(name)
	return name ~= ""
		and name ~= "."
		and name ~= ".."
		and not name:find('[%z\1-\31/\\:*?"<>|]')
		and not name:find("[ .]$")
end

local function append(list, value)
	local result = table.clone(list)
	table.insert(result, value)
	return result
end

local function entries(path)
	local byName = {}
	for _, entry in Project:GetProjectEntries(path) do
		local key = entry.Name:lower()
		check(not byName[key], "Two names differ only in upper and lower case in " .. path)
		byName[key] = entry
	end
	return byName
end

local function find(pieces, kind)
	local path = root
	for index, piece in pieces do
		check(validName(piece), "Invalid path " .. table.concat(pieces, "/"))
		local entry = entries(path)[piece:lower()]
		if not entry or entry.Type ~= (if index == #pieces then kind else "Directory") then
			return nil
		end
		path ..= "/" .. entry.Name
	end
	return path
end

local function split(path)
	return string.split((path:gsub("\\", "/")), "/")
end

local function readJson(relative)
	local path = find(split(relative), "File")
	if not path then
		return nil
	end
	local ok, value = pcall(HttpService.JSONDecode, HttpService, Filesystem:ReadFile(path))
	check(ok and type(value) == "table", relative .. " isn't valid JSON")
	return value
end

local function readManifest(relative)
	local manifest = readJson(relative)
	check(not manifest or type(manifest.tree) == "table", relative .. " has no project tree")
	return manifest
end

local function scriptFile(name)
	for _, definition in suffixes do
		local suffix = definition[1]
		if #name > #suffix and name:sub(-#suffix) == suffix then
			return name:sub(1, -#suffix - 1), definition[2], definition[3]
		end
	end
end

local function add(records, names, record, problem)
	local key = table.concat(names, "/"):lower()
	if records[key] then
		error(problem or ("Two files map to the script " .. key), 0)
	end
	record.names = names
	records[key] = record
end

local function readScript(path)
	return check(Filesystem:ReadFile(path), "Could not read " .. path)
end

local function scanDisk(folder, names, records, mapping, sourcemapped)
	for _, entry in entries(folder) do
		local name, path = entry.Name, folder .. "/" .. entry.Name
		local scriptName, class, language
		if entry.Type == "File" then
			scriptName, class, language = scriptFile(name)
		end
		if #names == 0 then
			local taken = if entry.Type == "Directory" then name elseif scriptName then scriptName else nil
			check(not taken or not mapping.excluded[taken:lower()], "Another mapping already covers " .. path)
		end
		if entry.Type == "Directory" and validName(name) and name:sub(1, 1) ~= "." then
			scanDisk(path, append(names, name), records, mapping, sourcemapped)
		elseif scriptName and validName(scriptName) and not sourcemapped[path:lower()] then
			local isInit = scriptName == "init"
			check(not isInit or #names > 0, "An init script can't replace a mapped service: " .. path)
			add(records, if isInit then names else append(names, scriptName), {
				class = class,
				language = language,
				source = readScript(path),
				isInit = isInit,
			})
		end
	end
end

local function scanModel(parent, names, records, mapping)
	for _, child in parent:GetChildren() do
		if #names == 0 and mapping.excluded[child.Name:lower()] then
			continue
		end
		if not validName(child.Name) or child.Name:sub(1, 1) == "." then
			continue
		end
		local childNames = append(names, child.Name)
		local isScript = SCRIPTS[child.ClassName]
		if isScript then
			local language = child.Language
			if syncedLanguages[language] and syncedLanguages[language][child.ClassName] then
				add(records, childNames, {
					object = child,
					class = child.ClassName,
					language = language,
					source = child.Source,
				}, DUPLICATE)
			end
		end
		if isScript or child.ClassName == "Folder" then
			scanModel(child, childNames, records, mapping)
		end
	end
end

local function replace(existing, parent, name, record)
	local replacement = Instance.new(if record then record.class else "Folder")
	replacement.Name = name
	if record then
		replacement.Language = record.language
		replacement.Source = record.source
	end
	replacement.Parent = parent
	if existing then
		for _, child in existing:GetChildren() do
			child.Parent = replacement
		end
		existing:Destroy()
	end
end

local function import(target, file, object)
	local name = file.names[#file.names]
	if object and object.class == file.class then
		if
			object.source == file.source
			and object.language == file.language
			and table.concat(object.names, "/") == table.concat(file.names, "/")
		then
			return
		end
		object.object.Name = name
		object.object.Language = file.language
		object.object.Source = file.source
		changed += 1
		return
	end
	local parent = target
	for index = 1, #file.names - 1 do
		local folder = parent:FindFirstChild(file.names[index])
		if folder then
			check(
				folder.ClassName == "Folder" or SCRIPTS[folder.ClassName],
				"A source folder has the same name as the instance " .. folder:GetFullName()
			)
		else
			folder = Instance.new("Folder")
			folder.Name = file.names[index]
			folder.Parent = parent
		end
		parent = folder
	end
	local existing = if object then object.object else parent:FindFirstChild(name)
	check(
		not existing or object or (file.isInit and existing.ClassName == "Folder"),
		"A source file has the same name as the instance " .. parent:GetFullName() .. "." .. name
	)
	replace(existing, parent, name, file)
	changed += 1
end

local function wasSynced(object, baseline)
	return type(baseline) == "table"
		and baseline.class == object.class
		and (baseline.language or "Luau") == object.language
		and type(baseline.names) == "table"
		and table.concat(baseline.names, "/") == table.concat(object.names, "/")
		and (
			if type(baseline.source) == "string"
				then baseline.source == object.source
				else baseline.hash == Filesystem:HashSource(object.source)
		)
end

local function syncMapping(mapping, sources, sourcemapped)
	local files, objects = {}, {}
	for _, source in sources do
		local under = #source.names > #mapping.names
		for index, name in mapping.names do
			under = under and source.names[index] == name
		end
		if under and not mapping.excluded[source.names[#mapping.names + 1]:lower()] then
			local record = table.clone(source)
			add(files, table.move(source.names, #mapping.names + 1, #source.names, 1, {}), record)
		end
	end
	if mapping.path then
		scanDisk(mapping.path, {}, files, mapping, sourcemapped)
	end
	local ok, problem = pcall(scanModel, mapping.target, {}, objects, mapping)
	if not ok then
		if problem ~= DUPLICATE then
			error(problem, 0)
		end
		warn(
			"Didn't sync "
				.. mapping.target:GetFullName()
				.. ": it holds scripts with the same name in the same place. Using the saved scripts instead."
		)
		return
	end

	local keys = {}
	for key in files do
		table.insert(keys, key)
	end
	for key in objects do
		if not files[key] then
			table.insert(keys, key)
		end
	end
	table.sort(keys, function(a, b)
		return if #a == #b then a < b else #a < #b
	end)
	for _, key in keys do
		if files[key] then
			import(mapping.target, files[key], objects[key])
		end
	end
	for index = #keys, 1, -1 do
		local object = objects[keys[index]]
		if object and not files[keys[index]] and wasSynced(object, mapping.previous[keys[index]]) then
			if #object.object:GetChildren() > 0 then
				replace(object.object, object.object.Parent, object.object.Name)
			else
				object.object:Destroy()
			end
			changed += 1
		end
	end
end

local function listScenes()
	local scenes, used = {}, {}
	for _, item in SceneService:GetScenes() do
		local folder = item.Name:gsub('[%z\1-\31/\\:*?"<>|]', "-"):gsub("[ .]+$", "")
		if not validName(folder) then
			folder = "main"
		end
		local base, serial = folder, 2
		while used[folder:lower()] do
			folder = base .. "-" .. serial
			serial += 1
		end
		used[folder:lower()] = true
		table.insert(scenes, { name = item.Name, main = item.Main, active = item.Active, folder = folder })
	end
	return scenes
end

local function generatedTree(folder)
	local base = "scenes/" .. folder .. "/"
	return {
		ReplicatedStorage = { ["$path"] = base .. "replicated" },
		ReplicatedFirst = { ["$path"] = base .. "replicatedfirst" },
		ServerScriptService = { ["$path"] = base .. "server" },
		ServerStorage = { ["$path"] = base .. "serverstorage" },
		StarterGui = { ["$path"] = base .. "gui" },
		StarterPack = { ["$path"] = base .. "starterpack" },
		StarterPlayer = { StarterPlayerScripts = { ["$path"] = base .. "client" } },
		Lighting = { ["$path"] = base .. "lighting" },
		SoundService = { ["$path"] = base .. "soundservice" },
		Teams = { ["$path"] = base .. "teams" },
	}
end

local function hasPath(node)
	if type(node) ~= "table" then
		return false
	end
	for name, child in node do
		if name == "$path" or hasPath(child) then
			return true
		end
	end
	return false
end

local function sceneOfRootPath(pieces, scenes, scene)
	local first, second = pieces[1]:lower(), (pieces[2] or ""):lower()
	for _, item in scenes do
		if first == "scenes" and item.folder:lower() == second then
			return item == scene
		end
		if
			first == "scripts"
			and #pieces >= 3
			and (item.name:lower() == second or item.folder:lower() == second)
		then
			return item == scene
		end
	end
	return if first == "scripts" then scene.main else scene.active
end

local function collect(tree, scene, belongs)
	local mappings = {}
	local function visit(node, target, names)
		local relative = node["$path"]
		if relative ~= nil then
			check(type(relative) == "string", "$path must be a folder")
			check(target ~= game, "$path can't be on the whole game")
			local pieces = split(relative)
			if not belongs or belongs(pieces) then
				local path = find(pieces, "Directory")
				check(
					path or (pieces[1] == "scenes" and pieces[2] == scene.folder),
					"The mapped folder " .. relative .. " doesn't exist"
				)
				local excluded = {}
				for name in node do
					if name:sub(1, 1) ~= "$" then
						excluded[name:lower()] = true
					end
				end
				local id = "/" .. table.concat(names, "/") .. "|" .. table.concat(pieces, "/")
				table.insert(mappings, { target = target, path = path, names = names, excluded = excluded, id = id })
			end
		end
		for name, child in node do
			if name:sub(1, 1) == "$" or (belongs and not hasPath(child)) then
				continue
			end
			check(type(child) == "table", "Invalid entry " .. name .. " in the project file")
			local nextTarget = target:FindFirstChild(name)
			if target == game then
				local ok, service = pcall(game.GetService, game, name)
				nextTarget = if ok then service else nextTarget
			end
			if not nextTarget and child["$className"] == "Folder" then
				nextTarget = Instance.new("Folder")
				nextTarget.Name = name
				nextTarget.Parent = target
			end
			check(nextTarget, "The game has no " .. table.concat(append(names, name), ".") .. " to sync with")
			visit(child, nextTarget, append(names, name))
		end
	end
	visit(tree, game, {})
	return mappings
end

local function readSourcemap()
	local tree = readJson("sourcemap.json")
	local sources, paths = {}, {}
	if not tree then
		return nil, sources, paths
	end
	check(tree.className == "DataModel", "sourcemap.json isn't for a whole game")
	local function visit(node, names)
		if SCRIPTS[node.className] then
			for _, relative in node.filePaths or {} do
				local _, class, language = scriptFile(relative)
				if class then
					local path = find(split(relative), "File")
					if path then
						paths[path:lower()] = true
						add(sources, names, {
							class = node.className,
							language = language,
							source = readScript(path),
							isInit = scriptFile(path:match("[^/]+$")) == "init",
						})
					end
					break
				end
			end
		end
		for _, child in node.children or {} do
			check(type(child.name) == "string" and validName(child.name), "sourcemap.json has an invalid name")
			visit(child, append(names, child.name))
		end
	end
	visit(tree, {})
	return tree, sources, paths
end

local journal = readJson(".kinemium-sync.json") or {}
if journal.disabled == true or journal.paused == true then
	warn("Source sync is " .. (if journal.disabled then "disabled" else "paused") .. " in this project, so it uses the saved scripts")
	return 0
end
local previous = if type(journal.mappings) == "table" then journal.mappings else {}

local ok, problem = pcall(function()
	local sourcemap, sources, sourcemapped = readSourcemap()
	local scenes = listScenes()
	local rootManifest = readManifest("default.project.json")
	local legacy = rootManifest and hasPath(rootManifest.tree)
	local original
	for _, scene in scenes do
		if scene.active then
			original = scene.name
		end
	end
	for _, scene in scenes do
		local manifest = readManifest("scenes/" .. scene.folder .. "/default.project.json")
		if not scene.active and not manifest and not legacy and not find({ "scenes", scene.folder }, "Directory") then
			continue
		end
		SceneService:OpenScene(scene.name)
		local mappings
		if manifest then
			check(
				not manifest.globIgnorePaths or next(manifest.globIgnorePaths) == nil,
				"Source sync doesn't support globIgnorePaths"
			)
			mappings = collect(manifest.tree, scene)
		elseif legacy then
			mappings = collect(rootManifest.tree, scene, function(pieces)
				return sceneOfRootPath(pieces, scenes, scene)
			end)
		elseif not sourcemap then
			mappings = collect(generatedTree(scene.folder), scene)
		end
		if sourcemap and (not mappings or #mappings == 0) then
			mappings = {}
			for _, node in sourcemap.children or {} do
				local found, service = pcall(game.GetService, game, node.name)
				if found and service then
					table.insert(mappings, {
						target = service,
						names = { node.name },
						excluded = {},
						id = "/" .. node.name .. "|sourcemap",
					})
				end
			end
		end
		for _, mapping in mappings do
			local known = previous[scene.folder .. "|" .. mapping.id] or previous[mapping.id]
			mapping.previous = if type(known) == "table" then known else {}
			syncMapping(mapping, sources, sourcemapped)
		end
	end
	SceneService:OpenScene(original)
end)
if not ok then
	warn("Could not sync the project's files: " .. tostring(problem))
	warn("Fix the problem, or add --no-sync to use the scripts saved in autosave.kine")
	return 1
end
if verbose == "verbose" then
	print(if changed == 1 then "Synced 1 script from the project's files" else "Synced " .. changed .. " scripts from the project's files")
end
return 0
