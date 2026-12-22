package services
// wire:service


import classes "../classes"
import datatypes "../datatypes"
import enums "../enum"
import sdl3 "../platform"
import signals "../signals"
import vm "../vm"
import "core:fmt"
import "core:strings"

ConsoleService_Class := classes.Class_Info {
	name   = "ConsoleService",
	parent = &Service_Class,
}

Console_Command :: struct {
	name:         string,
	description:  string,
	callback_ref: i32,
	session:      u32,
	capabilities: vm.Thread_Security_Capabilities,
}

ConsoleService :: struct {
	using service:           Service,
	enabled:                 bool,
	commands_enabled:        bool,
	commands:                [dynamic]Console_Command,
	remote_command_count:    int,
	remote_command_revision: u64,
	command_revision:        u64,
}

console_service_construct :: proc(
	renderer: ^classes.Renderer_Object,
	data_model: rawptr,
) -> ^classes.Object {
	service := new(ConsoleService)
	service.service = Service_Init(&ConsoleService_Class, "ConsoleService", data_model)
	return &service.object
}

console_service_destroy :: proc(object: ^classes.Object, renderer: ^classes.Renderer_Object) {
	service := cast(^ConsoleService)object
	L: ^vm.State
	if service.data_model != nil &&
	   service.data_model.registry != nil &&
	   service.data_model.registry.vm_state != nil {L = service.data_model.registry.vm_state.L}
	for &command in service.commands {
		if command.callback_ref > 0 && L != nil {vm.ReleaseValue(L, command.callback_ref)}
		delete(command.name)
		delete(command.description)
	}
	delete(service.commands)
	classes.Object_Destroy(object)
	free(service)
}

console_command_release :: proc(L: ^vm.State, command: ^Console_Command) {
	if command.callback_ref > 0 && L != nil {vm.ReleaseValue(L, command.callback_ref)}
	command.callback_ref = 0
	delete(command.name)
	delete(command.description)
}

console_service_step :: proc(object: ^classes.Object, ctx: ^classes.Class_Step_Context) {
	service := cast(^ConsoleService)object
	if service == nil || ctx == nil || ctx.L == nil {return}
	changed := false
	for index := len(service.commands) - 1; index >= 0; index -= 1 {
		if signals.Session_Expired(
			service.data_model.registry.signal_registry,
			service.commands[index].session,
		) {
			console_command_release(ctx.L, &service.commands[index])
			ordered_remove(&service.commands, index)
			changed = true
		}
	}
	if changed {
		service.command_revision += 1
		if len(service.commands) == 0 &&
		   service.remote_command_count == 0 {service.commands_enabled = false}
	}
}

console_command_valid_name :: proc(name: string) -> bool {
	if len(name) == 0 || len(name) > 32 {return false}
	for c in transmute([]u8)name {
		if !((c >= 'a' && c <= 'z') ||
			   (c >= 'A' && c <= 'Z') ||
			   (c >= '0' && c <= '9') ||
			   c == '_' ||
			   c == '-') {return false}
	}
	return true
}

console_command_find :: proc(service: ^ConsoleService, name: string) -> int {
	if service == nil {return -1}
	for command, index in service.commands {
		if command.name == name {return index}
	}
	return -1
}

console_tokenize_command :: proc(input: string) -> (tokens: [dynamic]string, problem: string) {
	current: [dynamic]u8
	quoted := false
	escaped := false
	started := false
	for c in transmute([]u8)input {
		if escaped {
			append(&current, c)
			escaped = false
			started = true
			continue
		}
		if quoted && c == '\\' {
			escaped = true
			continue
		}
		if c == '"' {
			quoted = !quoted
			started = true
			continue
		}
		if !quoted && (c == ' ' || c == '\t' || c == '\n' || c == '\r') {
			if started {
				append(&tokens, strings.clone(string(current[:])))
				clear(&current)
				started = false
			}
			continue
		}
		append(&current, c)
		started = true
	}
	if quoted {
		delete(current)
		console_tokens_destroy(&tokens)
		return nil, "unclosed quoted argument"
	}
	if started {append(&tokens, strings.clone(string(current[:])))}
	delete(current)
	return tokens, ""
}

console_tokens_destroy :: proc(tokens: ^[dynamic]string) {
	for token in tokens^ {delete(token)}
	delete(tokens^)
	tokens^ = nil
}

console_command_run :: proc(L: ^vm.State, service: ^ConsoleService, input: string) -> string {
	tokens, problem := console_tokenize_command(input)
	if problem != "" {return strings.clone(problem)}
	defer console_tokens_destroy(&tokens)
	if len(tokens) == 0 {return ""}
	name := strings.to_lower(tokens[0])
	defer delete(name)
	index := console_command_find(service, name)
	if index <
	   0 {return strings.clone(fmt.tprintf("unknown command %q; press F3 to view registered commands", name))}
	command := service.commands[index]
	if vm.CapabilitiesRevoked(
		command.capabilities,
	) {return strings.clone(fmt.tprintf("command %q is no longer available", name))}
	if signals.Session_Expired(service.data_model.registry.signal_registry, command.session) {
		return strings.clone(fmt.tprintf("command %q has expired", name))
	}

	stack_top := vm.StackTop(L)
	defer vm.SetStackTop(L, stack_top)
	vm.PushRegistryReference(L, command.callback_ref)
	vm.NewTable(L, len(tokens) - 1)
	for index := 1; index < len(tokens); index += 1 {
		vm.PushString(L, tokens[index])
		vm.SetArrayValue(L, -2, index)
	}
	previous := vm.GetThreadSecurityCapabilities(L)
	vm.SetThreadSecurityCapabilities(L, command.capabilities)
	ok, err := vm.ProtectedCall(L, 1, 0)
	vm.SetThreadSecurityCapabilities(L, previous)
	if !ok {
		message := strings.clone(fmt.tprintf("command %q failed: %s", name, err))
		delete(err)
		return message
	}
	return ""
}

console_service_get :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	service := cast(^ConsoleService)object
	switch key {
	case "Enabled":
		vm.PushBoolean(L, service.enabled)
	case "CommandsEnabled":
		vm.PushBoolean(L, service.commands_enabled)
	case "HasCommands":
		vm.PushBoolean(L, len(service.commands) > 0 || service.remote_command_count > 0)
	case "CommandRevision":
		vm.PushNumber(L, f64(service.command_revision))
	case "SetEnabled",
	     "SetRemoteCommandCount",
	     "RegisterCommand",
	     "UnregisterCommand",
	     "GetCommands",
	     "RunCommand":
		vm.PushUserdataMethod(L, key)
	case:
		return false
	}
	return true
}

console_service_namecall :: proc(
	L: ^vm.State,
	object: ^classes.Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	service := cast(^ConsoleService)object
	switch method {
	case "SetEnabled":
		if !vm.ThreadHasSecurityCapability(L, PROJECT_INTERNALS_CAPABILITY) {
			return vm.RaiseError(L, "ConsoleService:SetEnabled requires internal privileges"), true
		}
		service.enabled = vm.ArgBoolean(L, 2)
		return 0, true

	case "SetRemoteCommandCount":
		if !vm.ThreadHasSecurityCapability(L, PROJECT_INTERNALS_CAPABILITY) {
			return vm.RaiseError(
					L,
					"ConsoleService:SetRemoteCommandCount requires internal privileges",
				),
				true
		}
		if !vm.IsNumber(L, 2) || !vm.IsNumber(L, 3) {
			return vm.RaiseError(
					L,
					"ConsoleService:SetRemoteCommandCount expects a count and revision",
				),
				true
		}
		count_value := vm.ArgNumber(L, 2)
		revision_value := vm.ArgNumber(L, 3)
		if count_value < 0 ||
		   count_value > 512 ||
		   f64(i64(count_value)) != count_value ||
		   revision_value < 0 ||
		   revision_value > 9007199254740991.0 ||
		   f64(i64(revision_value)) != revision_value {
			return vm.RaiseError(
					L,
					"ConsoleService:SetRemoteCommandCount received an invalid count or revision",
				),
				true
		}
		count := int(count_value)
		revision := u64(revision_value)
		if service.remote_command_count != count || service.remote_command_revision != revision {
			service.remote_command_count = count
			service.remote_command_revision = revision
			service.command_revision += 1
			if len(service.commands) == 0 &&
			   service.remote_command_count == 0 {service.commands_enabled = false}
		}
		return 0, true

	case "RegisterCommand":
		name := strings.to_lower(vm.ArgString(L, 2))
		if !console_command_valid_name(name) {
			delete(name)
			return vm.RaiseError(
					L,
					"ConsoleService:RegisterCommand expects a 1-32 character command name using letters, digits, '_' or '-'",
				),
				true
		}
		if vm.TypeOf(L, 3) != .Function {
			delete(name)
			return vm.RaiseError(L, "ConsoleService:RegisterCommand expects a callback function"),
				true
		}
		if console_command_find(service, name) >= 0 {
			delete(name)
			return vm.RaiseError(L, "that console command is already registered"), true
		}
		description := vm.ArgOptionalString(L, 4, "")
		append(
			&service.commands,
			Console_Command {
				name = name,
				description = strings.clone(description),
				callback_ref = vm.RetainValue(L, 3),
				session = signals.Thread_Session(service.data_model.registry.signal_registry, L),
				capabilities = vm.GetThreadSecurityCapabilities(L),
			},
		)
		service.command_revision += 1
		return 0, true

	case "UnregisterCommand":
		name := strings.to_lower(vm.ArgString(L, 2))
		defer delete(name)
		index := console_command_find(service, name)
		if index < 0 {
			vm.PushBoolean(L, false)
		} else {
			command := &service.commands[index]
			console_command_release(L, command)
			ordered_remove(&service.commands, index)
			service.command_revision += 1
			if len(service.commands) == 0 &&
			   service.remote_command_count == 0 {service.commands_enabled = false}
			vm.PushBoolean(L, true)
		}
		return 1, true

	case "GetCommands":
		vm.NewTable(L, len(service.commands))
		for command, index in service.commands {
			vm.NewTable(L, 2)
			vm.PushString(L, command.name)
			vm.SetField(L, -2, "Name")
			vm.PushString(L, command.description)
			vm.SetField(L, -2, "Description")
			vm.SetArrayValue(L, -2, index + 1)
		}
		return 1, true

	case "RunCommand":
		message := console_command_run(L, service, vm.ArgString(L, 2))
		if message != "" {
			defer delete(message)
			return vm.RaiseError(L, message), true
		}
		return 0, true
	}
	return 0, false
}

Register_ConsoleService_Class :: proc(registry: ^classes.Registry) {
	classes.Register_Class(
		registry,
		&ConsoleService_Class,
		console_service_construct,
		console_service_destroy,
		creatable = false,
		_step = console_service_step,
		get = console_service_get,
		namecall = console_service_namecall,
		properties = []string{"Enabled", "CommandsEnabled", "HasCommands", "CommandRevision"},
		methods = []string {
			"SetEnabled",
			"SetRemoteCommandCount",
			"RegisterCommand",
			"UnregisterCommand",
			"GetCommands",
			"RunCommand",
		},
	)
}

Console_Handle_Event :: proc(registry: ^Registry, event: sdl3.Event) {
	if registry == nil ||
	   registry.mode == .Server ||
	   registry.classes.renderer == nil ||
	   event.type != .KEY_DOWN ||
	   event.key.repeat {return}
	descriptor := Find_Service(registry, "ConsoleService")
	if descriptor == nil || descriptor.object == nil {return}
	service := cast(^ConsoleService)descriptor.object
	#partial switch event.key.scancode {
	case .F9:
		service.enabled = !service.enabled
	case .F3:
		if len(service.commands) > 0 ||
		   service.remote_command_count > 0 {service.commands_enabled = !service.commands_enabled}
	}
}

CONSOLE_OVERLAY_SOURCE :: `local console = game:GetService("ConsoleService")
local logs = game:GetService("LogService")
local white = Color3.new(1, 1, 1)
local dim = Color3.new(0.72, 0.72, 0.72)
local blue = Color3.new(0.46, 0.75, 1)
local amber = Color3.new(1, 0.72, 0.34)
local red = Color3.new(1, 0.42, 0.42)
local colors = {Log = white, Info = blue, Warn = amber, Error = red}
local names = {Log = "OUTPUT", Info = "INFO", Warn = "WARN", Error = "ERROR"}
local rowHeight = 18
local maxRows = 100000
local SERVER_PREFIX = "[Playtest server] "
local isPlaytest = type(IsPlaytest) == "boolean" and IsPlaytest

local function make(class, name, parent)
	local object = Instance.new(class)
	object.Name = name
	object.Archivable = false
	object.CanReplicate = false
	object.Parent = parent
	return object
end

local function label(name, parent, value, size, color)
	local object = make("TextLabel", name, parent)
	object.BackgroundTransparency = 1
	object.TextXAlignment = Enum.TextXAlignment.Left
	object.TextColor3 = color
	object.TextSize = size
	object.RichText = false
	object.Text = value
	return object
end

local function button(name, parent, value)
	local object = make("TextButton", name, parent)
	object.BackgroundTransparency = 1
	object.TextColor3 = dim
	object.TextSize = 12
	object.Text = value
	return object
end

local screen = make("ScreenGui", "ConsoleOverlay", game:GetService("CoreGui"))
screen.Enabled = false
screen.RenderOnTop = true
screen.IgnoreGuiInset = true
screen.ResetOnSpawn = false
screen.DisplayOrder = 10001

local panel = make("Frame", "Panel", screen)
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.5)
panel.Size = UDim2.fromOffset(780, 480)
panel.BackgroundColor3 = Color3.new(0, 0, 0)
panel.BackgroundTransparency = 0.5
panel.BorderSizePixel = 0
panel.Active = true
make("UIBackdrop", "Blur", panel)
make("UIDragDetector", "Drag", panel)
make("UIScaleDetector", "Drag", panel)

local title = label("Headline", panel, "Console", 21, white)
title.Position = UDim2.fromOffset(10, 4)
title.Size = UDim2.new(1, -60, 0, 30)

local close = button("CloseButton", panel, "Close")
close.Position = UDim2.new(1, -60, 0, 4)
close.Size = UDim2.fromOffset(50, 30)
close.MouseButton1Click:Connect(function()
	console:SetEnabled(false)
end)

local tabs = {"All", "Log", "Info", "Warn", "Error"}
if isPlaytest then tabs[#tabs + 1] = "Server" end
local selected = "All"
local tabButtons = {}
local dirty = true
for i, kind in ipairs(tabs) do
	local tab = button(kind .. "Tab", panel, kind == "Log" and "Output" or kind == "Warn" and "Warnings" or kind == "Error" and "Errors" or kind)
	tab.Position = UDim2.new((i - 1) / #tabs, 0, 0, 36)
	tab.Size = UDim2.new(1 / #tabs, 0, 0, 24)
	tabButtons[kind] = tab
	tab.MouseButton1Click:Connect(function()
		selected = kind
		dirty = true
	end)
end

local search = make("TextBox", "Search", panel)
search.Position = UDim2.fromOffset(10, 64)
search.Size = UDim2.new(1, -78, 0, 28)
search.BackgroundColor3 = Color3.new(0, 0, 0)
search.BackgroundTransparency = 0.35
search.BorderSizePixel = 0
search.TextColor3 = white
search.PlaceholderColor3 = dim
search.TextSize = 13
search.TextXAlignment = Enum.TextXAlignment.Left
search.Text = ""
search.PlaceholderText = "Search logs..."
search.ClearTextOnFocus = false
search.MultiLine = false
search.MaxLength = 256
search.Active = true
search.InputSink = true

local clearSearch = button("ClearSearch", panel, "Clear")
clearSearch.Position = UDim2.new(1, -64, 0, 64)
clearSearch.Size = UDim2.fromOffset(54, 28)
clearSearch.MouseButton1Click:Connect(function()
	search.Text = ""
end)

local body = make("ScrollingFrame", "Logs", panel)
body.Position = UDim2.fromOffset(10, 98)
body.Size = UDim2.new(1, -20, 1, -130)
body.BackgroundTransparency = 1
body.BorderSizePixel = 0
body.ScrollBarThickness = 4
body.ScrollingDirection = Enum.ScrollingDirection.XY
body.CanvasSize = UDim2.fromOffset(0, 0)

local empty = label("Empty", panel, "No logs yet", 13, dim)
empty.Position = UDim2.fromOffset(12, 104)
empty.Size = UDim2.new(1, -24, 0, 24)

local footer = label("Footer", panel, "Read-only   F9 hide", 11, dim)
footer.Position = UDim2.new(0, 10, 1, -26)
footer.Size = UDim2.new(1, -115, 0, 22)

local latest = button("LatestButton", panel, "Follow: On")
latest.Position = UDim2.new(1, -100, 1, -26)
latest.Size = UDim2.fromOffset(90, 22)
local follow = true
local pendingBottom = 0
local followGuard = 0
local wasNearBottom = true
latest.MouseButton1Click:Connect(function()
	follow = not follow
	latest.Text = follow and "Follow: On" or "Follow: Off"
	if follow then pendingBottom = 2 end
end)

local data = {}
local rows = {}
local canvasWidth = 0
local renderedStart = -1
local renderedCount = -1
local renderedWidth = -1

local function renderRows(force)
	local first = math.max(1, math.floor(body.CanvasPosition.Y / rowHeight) + 1)
	local visible = math.max(1, math.ceil(body.AbsoluteSize.Y / rowHeight) + 2)
	if not force and first == renderedStart and visible == renderedCount and canvasWidth == renderedWidth then return end
	renderedStart, renderedCount, renderedWidth = first, visible, canvasWidth
	for i = 1, math.max(visible, #rows) do
		local index = first + i - 1
		local entry = i <= visible and data[index]
		local row = rows[i]
		if entry then
			if not row then
				row = label("Row" .. i, body, "", 13, white)
				row.Font = Enum.Font.Code
				rows[i] = row
			end
			row.Position = UDim2.fromOffset(0, (index - 1) * rowHeight)
			row.Size = UDim2.fromOffset(canvasWidth, rowHeight)
			row.Text = entry.text
			row.TextColor3 = entry.color
			row.Visible = true
		elseif row then
			row.Visible = false
		end
	end
end

local query = ""

local function refresh()
	local history = logs:GetLogHistory()
	local reverse = {}
	local longest = 0
	local count = 0
	local serverCount = 0
	for i = #history, 1, -1 do
		local entry = history[i]
		local kind = entry.type
		local text = tostring(entry.message or "")
		local isServer = string.sub(text, 1, #SERVER_PREFIX) == SERVER_PREFIX
		if isServer then serverCount += 1 end
		local selectedOk = selected == "All"
			or (selected == "Server" and isServer)
			or (selected ~= "Server" and selected == kind)
		if selectedOk and (query == "" or string.find(string.lower(text), query, 1, true)) then
			if selected == "Server" then text = string.sub(text, #SERVER_PREFIX + 1) end
			count += 1
			local seconds = math.floor(entry.timestamp) % 86400
			local time = string.format("%02d:%02d:%02d", math.floor(seconds / 3600), math.floor(seconds / 60) % 60, seconds % 60)
			local prefix = string.format("%s  %-6s  ", time, names[kind] or "LOG")
			local lines = {}
			local cursor = 1
			for j = 1, 64 do
				local stop = string.find(text, "\n", cursor, true)
				local line = string.sub(text, cursor, stop and stop - 1 or #text)
				line = string.gsub(line, "\r$", "")
				line = string.gsub(line, "\t", "    ")
				if #line > 4096 then
					local cut = 4096
					while cut > 1 and string.byte(line, cut + 1) >= 128 and string.byte(line, cut + 1) < 192 do cut -= 1 end
					line = string.sub(line, 1, cut) .. " [truncated]"
				end
				lines[#lines + 1] = (j == 1 and prefix or string.rep(" ", #prefix)) .. line
				if not stop then break end
				cursor = stop + 1
				if j == 64 then lines[#lines + 1] = string.rep(" ", #prefix) .. "[additional lines omitted]" end
			end
			for j = #lines, 1, -1 do
				local line = lines[j]
				local last = reverse[#reverse]
				if last and last.text == line and last.color == (colors[kind] or white) then
					last.repeats += 1
				elseif #reverse < maxRows then
					reverse[#reverse + 1] = {text = line, color = colors[kind] or white, repeats = 1}
				end
			end
		end
	end
	data = table.create(#reverse)
	for i = #reverse, 1, -1 do
		local row = reverse[i]
		local text = row.text
		if row.repeats > 1 then text = text .. " (" .. row.repeats .. " repeats)" end
		data[#data + 1] = {text = text, color = row.color}
		longest = math.max(longest, #text)
	end
	canvasWidth = math.max(1, math.floor(body.AbsoluteSize.X - 8), longest * 8 + 8)
	body.CanvasSize = UDim2.fromOffset(canvasWidth, #data * rowHeight + 4)
	empty.Visible = #data == 0
	empty.Text = selected == "All" and query == "" and "No logs yet" or "No matching logs"
	for kind, tab in pairs(tabButtons) do
		tab.TextColor3 = kind == selected and white or colors[kind] or dim
	end
	tabButtons.All.Text = string.format("All %d", logs.MessageCount)
	tabButtons.Log.Text = string.format("Output %d", math.max(0, logs.MessageCount - logs.InfoCount - logs.WarningCount - logs.ErrorCount))
	tabButtons.Info.Text = string.format("Info %d", logs.InfoCount)
	tabButtons.Warn.Text = string.format("Warnings %d", logs.WarningCount)
	tabButtons.Error.Text = string.format("Errors %d", logs.ErrorCount)
	if tabButtons.Server then tabButtons.Server.Text = string.format("Server %d", serverCount) end
	footer.Text = string.format("%d retained   %d matching   UTC   Read-only   F9 hide", #history, count)
	if follow then pendingBottom = 2 end
	renderRows(true)
end

local commandScreen = make("ScreenGui", "CommandOverlay", game:GetService("CoreGui"))
commandScreen.Enabled = false
commandScreen.RenderOnTop = true
commandScreen.IgnoreGuiInset = true
commandScreen.ResetOnSpawn = false
commandScreen.DisplayOrder = 10002

local commandPanel = make("Frame", "Panel", commandScreen)
commandPanel.AnchorPoint = Vector2.new(0.5, 0.5)
commandPanel.Position = UDim2.fromScale(0.5, 0.5)
commandPanel.Size = UDim2.fromOffset(680, 360)
commandPanel.BackgroundColor3 = Color3.new(0, 0, 0)
commandPanel.BackgroundTransparency = 0.08
commandPanel.BorderSizePixel = 0
commandPanel.Active = true

Instance.new("UIBackdrop").Parent = commandPanel

local commandHeading = label("Headline", commandPanel, "Command Console", 19, white)
commandHeading.Position = UDim2.fromOffset(14, 8)
commandHeading.Size = UDim2.new(1, -28, 0, 28)
local commandHint = label("Hint", commandPanel, "F3 close   Enter run   Arguments support double quotes", 11, dim)
commandHint.Position = UDim2.fromOffset(14, 38)
commandHint.Size = UDim2.new(1, -28, 0, 20)
local commandList = make("ScrollingFrame", "Commands", commandPanel)
commandList.Position = UDim2.fromOffset(14, 66)
commandList.Size = UDim2.new(1, -28, 1, -126)
commandList.BackgroundTransparency = 1
commandList.BorderSizePixel = 0
commandList.ScrollBarThickness = 4
commandList.CanvasSize = UDim2.fromOffset(0, 0)
local commandInput = make("TextBox", "Input", commandPanel)
commandInput.Position = UDim2.new(0, 14, 1, -48)
commandInput.Size = UDim2.new(1, -28, 0, 34)
commandInput.BackgroundColor3 = Color3.new(0, 0, 0)
commandInput.BackgroundTransparency = 0.2
commandInput.BorderSizePixel = 0
commandInput.TextColor3 = white
commandInput.PlaceholderColor3 = dim
commandInput.TextSize = 14
commandInput.TextXAlignment = Enum.TextXAlignment.Left
commandInput.Font = Enum.Font.Code
commandInput.Text = ""
commandInput.PlaceholderText = "Type a command and press Enter..."
commandInput.ClearTextOnFocus = false
commandInput.MultiLine = false
commandInput.MaxLength = 2048
commandInput.Active = true
commandInput.InputSink = true

local commandRevision = -1
local commandRows = {}
local serverCommands = {}
local serverCommandRevision = -1
local serverRequestPending = false
local serverPollElapsed = 0
local serverEndpoint = nil

local function refreshServerCommands()
	if not isPlaytest or serverRequestPending then return end
	local folder = game:GetService("ReplicatedStorage"):FindFirstChild("__KinemiumConsoleCommands")
	local endpoint = folder and folder:FindFirstChild("Commands")
	if not endpoint or endpoint.ClassName ~= "RemoteFunction" then
		serverEndpoint = nil
		return
	end
	serverEndpoint = endpoint
	serverRequestPending = true
	task.spawn(function()
		local ok, commands, revision = pcall(function()
			return endpoint:InvokeServer("list")
		end)
		if ok and type(commands) == "table" and type(revision) == "number" then
			if revision ~= serverCommandRevision then
				serverCommands = commands
				serverCommandRevision = revision
				console:SetRemoteCommandCount(#commands, revision)
			end
		end
		serverRequestPending = false
	end)
end

local function refreshCommands()
	for _, row in ipairs(commandRows) do row:Destroy() end
	table.clear(commandRows)
	local commands = console:GetCommands()
	for _, entry in ipairs(serverCommands) do
		table.insert(commands, {Name = entry.Name, Description = entry.Description, Server = true})
	end
	for i, entry in ipairs(commands) do
		local row = label("Command" .. i, commandList, "", 13, white)
		row.Font = Enum.Font.Code
		row.Position = UDim2.fromOffset(4, (i - 1) * 24)
		row.Size = UDim2.new(1, -8, 0, 22)
		local prefix = entry.Server and "[SERVER] " or ""
		row.Text = prefix .. entry.Name .. (entry.Description ~= "" and "   -   " .. entry.Description or "")
		commandRows[#commandRows + 1] = row
	end
	commandList.CanvasSize = UDim2.fromOffset(0, #commands * 24)
	commandRevision = console.CommandRevision
end

refreshServerCommands()

commandInput.FocusLost:Connect(function(enterPressed)
	if not enterPressed then return end
	local line = commandInput.Text
	commandInput.Text = ""
	if line ~= "" then
		local commandName = string.match(line, "^%s*([^%s]+)")
		local isServerCommand = false
		for _, entry in ipairs(serverCommands) do
			if string.lower(entry.Name) == string.lower(commandName or "") then
				isServerCommand = true
				break
			end
		end
		if isServerCommand then
			local endpoint = serverEndpoint
			if not endpoint then
				local folder = game:GetService("ReplicatedStorage"):FindFirstChild("__KinemiumConsoleCommands")
				endpoint = folder and folder:FindFirstChild("Commands")
			end
			if not endpoint then
				logs:Error("Server command connection is unavailable")
			else
				task.spawn(function()
					local ok, success, message = pcall(function()
						return endpoint:InvokeServer("run", line)
					end)
					if not ok then
						logs:Error(tostring(success))
					elseif not success then
						logs:Error(tostring(message or "Server command failed"))
					end
				end)
			end
		else
			local ok, err = pcall(function()
				console:RunCommand(line)
			end)
			if not ok then logs:Error(tostring(err)) end
		end
	end
	if commandScreen.Enabled then commandInput:CaptureFocus() end
end)

local lastCount, lastGeneration = -1, -1
local lastWidth, lastHeight = 0, 0
local elapsed = 0.2
local searchElapsed = 0
local pendingQuery = ""
while true do
	local commandEnabled = console.CommandsEnabled
	if commandScreen.Enabled ~= commandEnabled then
		commandScreen.Enabled = commandEnabled
		if commandEnabled then
			refreshCommands()
			commandInput:CaptureFocus()
		else
			if commandInput:IsFocused() then commandInput:ReleaseFocus(false) end
		end
	end
	if commandEnabled and commandRevision ~= console.CommandRevision then refreshCommands() end

	local enabled = console.Enabled
	if screen.Enabled ~= enabled then
		if not enabled and search:IsFocused() then search:ReleaseFocus(false) end
		screen.Enabled = enabled
		dirty = true
	end
	if enabled then
		local nextQuery = string.lower(search.Text)
		if nextQuery ~= pendingQuery then
			pendingQuery = nextQuery
			searchElapsed = 0
		end
		if pendingQuery ~= query and searchElapsed >= 0.1 then
			query = pendingQuery
			dirty = true
			pendingBottom = 0
			follow = false
			latest.Text = "Follow: Off"
			body.CanvasPosition = Vector2.new(0, 0)
		end
		local width = math.max(1, math.min(780, screen.AbsoluteSize.X - 20))
		local height = math.max(1, math.min(480, screen.AbsoluteSize.Y - 20))
		if screen.AbsoluteSize.X > 0 and screen.AbsoluteSize.Y > 0 and (width ~= lastWidth or height ~= lastHeight) then
			panel.Size = UDim2.fromOffset(width, height)
			lastWidth, lastHeight = width, height
			dirty = true
		end
		if elapsed >= 0.2 or dirty then
			local count, generation = logs.MessageCount, logs.HistoryGeneration
			if dirty or count ~= lastCount or generation ~= lastGeneration then
				refresh()
				lastCount, lastGeneration = count, generation
				dirty = false
			end
			elapsed = 0
		end
		if pendingBottom > 0 then
			body.CanvasPosition = Vector2.new(body.CanvasPosition.X, math.max(0, #data * rowHeight + 4 - body.AbsoluteWindowSize.Y))
			pendingBottom -= 1
			followGuard = 3
		elseif followGuard > 0 then
			followGuard -= 1
		end
		if followGuard == 0 and body.AbsoluteWindowSize.Y > 0 then
			local bottomY = math.max(0, #data * rowHeight + 4 - body.AbsoluteWindowSize.Y)
			local nearBottom = bottomY <= rowHeight * 2 or body.CanvasPosition.Y >= bottomY - rowHeight * 2
			if follow then
				if not nearBottom then
					follow = false
					latest.Text = "Follow: Off"
				end
			elseif nearBottom and not wasNearBottom then
				follow = true
				latest.Text = "Follow: On"
				pendingBottom = 2
			end
			wasNearBottom = nearBottom
		end
		renderRows(false)
	end
	local dt = task.wait(enabled and 0 or 0.1)
	elapsed += dt
	searchElapsed += dt
	serverPollElapsed += dt
	if serverPollElapsed >= 0.5 then
		serverPollElapsed = 0
		refreshServerCommands()
	end
end
`

CONSOLE_SERVER_BRIDGE_SOURCE :: `if type(IsPlaytest) ~= "boolean" or not IsPlaytest then return end

local console = game:GetService("ConsoleService")
local storage = game:GetService("ReplicatedStorage")
local previous = storage:FindFirstChild("__KinemiumConsoleCommands")
if previous then previous:Destroy() end

local folder = Instance.new("Folder")
folder.Name = "__KinemiumConsoleCommands"
folder.Archivable = false
folder.Parent = storage

local endpoint = Instance.new("RemoteFunction")
endpoint.Name = "Commands"
endpoint.RateLimit = 5
endpoint.Parent = folder
endpoint.OnServerInvoke = function(player, action, payload)
	if action == "list" then
		return console:GetCommands(), console.CommandRevision
	end
	if action == "run" then
		if type(payload) ~= "string" or #payload > 2048 then
			return false, "Invalid command input"
		end
		local ok, err = pcall(function()
			console:RunCommand(payload)
		end)
		if not ok then return false, tostring(err) end
		return true, ""
	end
	return false, "Unknown console request"
end
`

Register_ConsoleServerBridge :: proc(registry: ^Registry, vm_state: ^vm.VM) {
	if registry == nil || registry.mode != .Server {return}
	script_object, script_ok := classes.Push_New(registry.classes, vm_state, "Script", false)
	assert(script_ok && script_object != nil)
	defer vm.Pop(vm_state.L)

	classes.Set_Name(script_object, "ConsoleServerBridge")
	script_object.archivable = false
	classes.Set_Can_Replicate(script_object, false)
	script := cast(^classes.Script)script_object
	script.run_as_plugin = true
	script.common.security_capabilities = vm.ThreadSecurityAddCapability(
		vm.THREAD_SECURITY_NONE,
		datatypes.SECURITY_CAPABILITY_INTERNAL_STUDIO_ACCESS,
	)
	script.run_context = .Server
	classes.Script_Set_Source(script, CONSOLE_SERVER_BRIDGE_SOURCE)
	classes.Set_Parent(script_object, &registry.data_model.object)
}

Register_ConsoleOverlay :: proc(registry: ^Registry, vm_state: ^vm.VM) {
	if registry.classes.renderer == nil || registry.mode == .Server {
		return
	}
	script_object, script_ok := classes.Push_New(registry.classes, vm_state, "Script", false)
	assert(script_ok && script_object != nil)
	defer vm.Pop(vm_state.L)

	classes.Set_Name(script_object, "ConsoleOverlay")
	script_object.archivable = false
	classes.Set_Can_Replicate(script_object, false)
	script := cast(^classes.Script)script_object
	script.run_as_plugin = true
	script.common.security_capabilities = vm.ThreadSecurityAddCapability(
		vm.THREAD_SECURITY_NONE,
		datatypes.SECURITY_CAPABILITY_INTERNAL_STUDIO_ACCESS,
	)
	script.run_context = .Client
	classes.Script_Set_Source(script, CONSOLE_OVERLAY_SOURCE)
	classes.Set_Parent(script_object, &registry.data_model.object)
}
