local file = ...
local ok, problem = pcall(function()
	game:GetService("ExportService"):ExportToFileSync(file)
end)
if not ok then
	warn("Could not prepare the game: " .. tostring(problem))
	return 1
end
return 0
