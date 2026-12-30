local ExporterService = game:GetService("ExporterService")
local ExportService = game:GetService("ExportService")

local function eachScene(callback)
	local SceneService = game:GetService("SceneService")
	local scenes = SceneService:GetScenes()
	if #scenes < 2 then
		callback()
		return
	end
	local original
	for _, scene in scenes do
		if scene.Active then
			original = scene.Name
		end
	end
	for _, scene in scenes do
		SceneService:OpenScene(scene.Name)
		callback()
	end
	SceneService:OpenScene(original)
end

local function requiredExtensions()
	local classes, languages, sources = {}, {}, {}
	eachScene(function()
		for _, object in game:GetDescendants() do
			classes[object.ClassName] = true
			if object:IsA("Script") or object:IsA("LocalScript") or object:IsA("ModuleScript") then
				languages[object.Language] = true
				table.insert(sources, object.Source)
			end
		end
	end)
	local registered = { Luau = true }
	for _, language in game:GetService("NativePluginLoader"):GetScriptLanguages() do
		registered[language.Name] = true
	end
	for language in languages do
		if not registered[language] then
			warn("The game has " .. language .. " scripts, but no loaded native extension runs them")
		end
	end
	local function used(plugin)
		local provided, spoken = plugin.Classes or {}, plugin.Languages or {}
		if #provided == 0 and #spoken == 0 then
			return true
		end
		for _, language in spoken do
			if languages[language] then
				return true
			end
		end
		for _, class in provided do
			if classes[class] then
				return true
			end
			for _, source in sources do
				if string.find(source, class, 1, true) then
					return true
				end
			end
		end
		return false
	end
	local paths, archives = {}, {}
	for _, plugin in game:GetService("NativePluginLoader"):GetNativePlugins() do
		archives[plugin.Id] = plugin.Path
	end
	for _, plugin in game:GetService("NativePluginLoader"):GetLoadedPlugins() do
		if plugin.Path and plugin.Path ~= "" and used(plugin) then
			local archive = if string.sub(plugin.Path, -4) == ".zip" then plugin.Path else archives[plugin.Id]
			if not archive then
				error("The native extension " .. plugin.Id .. " has no ZIP file to export. Install it from its ZIP file", 0)
			end
			table.insert(paths, archive)
		end
	end
	return paths
end

local function export(platform, folder)
	ExporterService:ExportExecutable(
		options.target,
		folder,
		options.address,
		options.port,
		options.gameFile,
		platform.os,
		platform.arch,
		options.settings
	)
	while ExporterService:IsExporting() do
		task.wait()
	end
	local problem = ExporterService:GetExportError()
	if problem ~= "" then
		error(problem, 0)
	end
end

local prepared, prepareProblem = pcall(function()
	for _, path in requiredExtensions() do
		if not table.find(options.settings.nativeExtensions, path) then
			table.insert(options.settings.nativeExtensions, path)
		end
	end
	for _, path in options.settings.nativeExtensions do
		local supported = game:GetService("NativePluginLoader"):GetPackagePlatforms(path)
		for _, platform in options.platforms do
			if not table.find(supported, platform.os) then
				error(
					string.format(
						"%s doesn't support %s. It supports %s",
						string.match(path, "[^/\\]+$"),
						platform.os,
						table.concat(supported, ", ")
					),
					0
				)
			end
		end
	end
	if options.project then
		if options.settings.title == "" then
			local settings = game:GetService("Project"):GetGameSettings()
			options.settings.title = if settings and settings.Name ~= "" then settings.Name else "Kinemium Game"
		end
		ExportService:ExportToFileSync(options.gameFile, options.output)
	end
end)
if not prepared then
	warn("Could not prepare the game: " .. tostring(prepareProblem))
	return 1
end

local failed = false
for _, platform in options.platforms do
	local name = platform.os .. "-" .. platform.arch
	local folder = if #options.platforms > 1 then options.output .. "/" .. name else options.output
	local ok, problem = pcall(export, platform, folder)
	if ok then
		print("Exported " .. name .. " to " .. folder)
	else
		failed = true
		warn("Could not export " .. name .. ": " .. tostring(problem))
	end
end
return if failed then 1 else 0
