local report = { file = options.file, services = {}, scenes = {}, classes = {}, scripts = 0, instances = 0 }
report.name = options.name
report.dimension = workspace.Dimension.Name

for _, service in game:GetChildren() do
	local descendants = service:GetDescendants()
	if #descendants > 0 and service.Name ~= "CoreGui" then
		report.services[service.Name] = #descendants
		report.instances += #descendants
		for _, object in descendants do
			report.classes[object.ClassName] = (report.classes[object.ClassName] or 0) + 1
			if object:IsA("Script") or object:IsA("LocalScript") or object:IsA("ModuleScript") then
				report.scripts += 1
			end
		end
	end
end

for _, scene in game:GetService("SceneService"):GetScenes() do
	table.insert(report.scenes, scene.Name)
end

if options.json then
	print(game:GetService("HttpService"):JSONEncode(report))
	return 0
end

local function section(title, counts)
	local names = {}
	for name in counts do
		table.insert(names, name)
	end
	table.sort(names, function(a, b)
		if counts[a] ~= counts[b] then
			return counts[a] > counts[b]
		end
		return a < b
	end)
	if #names > 0 then
		print("\n" .. title)
	end
	for _, name in names do
		print(string.format("  %6d  %s", counts[name], name))
	end
end

print("Game:       " .. report.name)
print("File:       " .. report.file)
print("Dimension:  " .. report.dimension)
print("Scenes:     " .. table.concat(report.scenes, ", "))
print("Instances:  " .. report.instances)
print("Scripts:    " .. report.scripts)
section("Services", report.services)
section("Classes", report.classes)
return 0
