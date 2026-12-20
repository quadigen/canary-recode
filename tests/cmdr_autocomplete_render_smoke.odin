package main

import kineffi "../src/engine/bindings"
import renderer "../src/engine/renderer"
import services "../src/engine/services"
import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"

run_script :: proc(script_vm: ^vm.VM, source, name: string) {
	ok, err := vm.RunInternal(script_vm, source, name)
	if !ok {
		fmt.eprintln(err)
		delete(err)
		panic("Cmdr autocomplete render smoke failed")
	}
}

tick_frames :: proc(
	environment: ^engine_runtime.Environment,
	script_vm: ^vm.VM,
	surface: ^kineffi.KineSkiaSurface,
	width, height: i32,
	frames: int,
) {
	for _ in 0 ..< frames {
		engine_runtime.Environment_Update_Step(environment, script_vm, 1.0 / 60.0)
		engine_runtime.Environment_Render_Step(environment, script_vm, 1.0 / 60.0)
		engine_runtime.Environment_Render_2D(environment, script_vm, surface, width, height, 1.0 / 60.0)
		engine_runtime.Environment_Render_Overlay(environment, script_vm, surface, width, height, 1.0 / 60.0)
	}
}

write_screenshot :: proc(surface: ^kineffi.KineSkiaSurface, path: string) {
	kineffi.Kine_Skia_Surface_Flush(surface)
	pixels := kineffi.Kine_Skia_Surface_GetPixels(surface)
	row_bytes := kineffi.Kine_Skia_Surface_GetRowBytes(surface)
	width := kineffi.Kine_Skia_Surface_GetWidth(surface)
	height := kineffi.Kine_Skia_Surface_GetHeight(surface)
	if pixels == nil || row_bytes == 0 || width <= 0 || height <= 0 {
		panic("Cmdr screenshot has no pixel data")
	}

	data := cast([^]u8)pixels
	header := fmt.tprintf("P6\n%d %d\n255\n", width, height)
	ppm: [dynamic]u8
	defer delete(ppm)
	append(&ppm, ..transmute([]u8)header)
	for y in 0 ..< int(height) {
		row := y * int(row_bytes)
		for x in 0 ..< int(width) {
			index := row + x * 4
			alpha := int(data[index + 3])
			r, g, b := int(data[index]), int(data[index + 1]), int(data[index + 2])
			if alpha > 0 && alpha < 255 {
				r = min(255, r * 255 / alpha)
				g = min(255, g * 255 / alpha)
				b = min(255, b * 255 / alpha)
			}
			append(&ppm, u8(r), u8(g), u8(b))
		}
	}
	if os.write_entire_file(path, ppm[:]) != nil {
		panic("could not write Cmdr autocomplete screenshot")
	}
	fmt.printf("CMDR_SCREENSHOT=%s (%dx%d)\n", path, width, height)
}

read_global_number :: proc(script_vm: ^vm.VM, key: string) -> f32 {
	vm.GetGlobal(script_vm.L, "_G")
	vm.GetField(script_vm.L, -1, key)
	value, ok := vm.ToNumber(script_vm.L, -1)
	vm.Pop(script_vm.L, 2)
	assert(ok)
	return f32(value)
}

main :: proc() {
	WIDTH :: 900
	HEIGHT :: 600

	script_vm := vm.New()
	view: renderer.RendererObject
	environment: engine_runtime.Environment
	engine_runtime.Environment_Init(&environment, &script_vm, &view, .Client)
	players := cast(^services.Players)services.Ensure_Service(&environment.services, "Players")
	local_player := services.Players_Add(players, script_vm.L, 1, "CmdrTester")
	assert(local_player != nil)
	players.local_player = local_player
	defer {
		vm.Close(&script_vm)
		engine_runtime.Environment_Destroy(&environment)
	}

	surface := kineffi.Kine_Skia_Surface_Create(WIDTH, HEIGHT)
	assert(surface != nil)
	defer kineffi.Kine_Skia_Surface_Destroy(surface)
	kineffi.Kine_Skia_Surface_Clear(surface, 18, 18, 18, 255)

	// Mirrors the relevant CreateGui hierarchy from the supplied Cmdr.kine.
	run_script(
		&script_vm,
		`
local cmdr = Instance.new("ScreenGui")
cmdr.Name = "Cmdr"
cmdr.DisplayOrder = 1000
cmdr.RenderOnTop = true
cmdr.Parent = game:GetService("Players").LocalPlayer.PlayerGui

local frame = Instance.new("ScrollingFrame")
frame.Name = "Frame"
frame.Position = UDim2.fromOffset(20, 24)
frame.Size = UDim2.fromOffset(520, 90)
frame.BackgroundColor3 = Color3.fromRGB(17, 17, 17)
frame.BackgroundTransparency = 0.4
frame.BorderSizePixel = 0
frame.Visible = true
frame.Parent = cmdr

local frameLayout = Instance.new("UIListLayout")
frameLayout.SortOrder = Enum.SortOrder.LayoutOrder
frameLayout.Parent = frame

local framePadding = Instance.new("UIPadding")
framePadding.PaddingLeft = UDim.new(0, 10)
framePadding.PaddingTop = UDim.new(0, 10)
framePadding.Parent = frame

local entry = Instance.new("Frame")
entry.Name = "Entry"
entry.BackgroundTransparency = 1
entry.LayoutOrder = 999999999
entry.Size = UDim2.new(1, 0, 0, 20)
entry.Parent = frame

local entryLayout = Instance.new("UIListLayout")
entryLayout.FillDirection = Enum.FillDirection.Horizontal
entryLayout.SortOrder = Enum.SortOrder.LayoutOrder
entryLayout.Padding = UDim.new(0, 7)
entryLayout.Parent = entry

local textBox = Instance.new("TextBox")
textBox.Name = "TextBox"
textBox.BackgroundTransparency = 1
textBox.ClearTextOnFocus = false
textBox.Font = Enum.Font.Code
textBox.LayoutOrder = 999999999
textBox.Size = UDim2.new(1, 0, 0, 20)
textBox.Text = ":tp Pla"
textBox.TextColor3 = Color3.fromRGB(255, 255, 255)
textBox.TextSize = 14
textBox.TextXAlignment = Enum.TextXAlignment.Left
textBox.Parent = entry

local autocomplete = Instance.new("ScrollingFrame")
autocomplete.Name = "Autocomplete"
autocomplete.BackgroundColor3 = Color3.fromRGB(59, 59, 59)
autocomplete.BackgroundTransparency = 0.5
autocomplete.BorderSizePixel = 0
autocomplete.CanvasSize = UDim2.new(0, 0, 0, 0)
autocomplete.Position = UDim2.fromOffset(167, 75)
autocomplete.ScrollBarThickness = 6
autocomplete.ScrollingDirection = Enum.ScrollingDirection.Y
autocomplete.Size = UDim2.fromOffset(200, 200)
autocomplete.Visible = false
autocomplete.AutomaticCanvasSize = Enum.AutomaticSize.Y
autocomplete.Parent = cmdr

local autoLayout = Instance.new("UIListLayout")
autoLayout.SortOrder = Enum.SortOrder.LayoutOrder
autoLayout.Parent = autocomplete

local title = Instance.new("Frame")
title.Name = "Title"
title.BackgroundColor3 = Color3.fromRGB(59, 59, 59)
title.BackgroundTransparency = 0.2
title.BorderSizePixel = 0
title.LayoutOrder = -2
title.Size = UDim2.new(1, 0, 0, 40)
title.Parent = autocomplete

local titleField = Instance.new("TextLabel")
titleField.Name = "Field"
titleField.BackgroundTransparency = 1
titleField.Font = Enum.Font.SourceSansBold
titleField.Size = UDim2.new(0, 80, 1, 0)
titleField.Text = "Teleport"
titleField.TextColor3 = Color3.fromRGB(255, 255, 255)
titleField.TextSize = 20
titleField.TextXAlignment = Enum.TextXAlignment.Left
titleField.Parent = title

local typeLabel = Instance.new("TextLabel")
typeLabel.Name = "Type"
typeLabel.BackgroundTransparency = 1
typeLabel.Position = UDim2.fromScale(1, 0)
typeLabel.Size = UDim2.fromScale(0, 1)
typeLabel.Text = ": Players"
typeLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
typeLabel.TextSize = 15
typeLabel.Parent = titleField

local description = Instance.new("Frame")
description.Name = "Description"
description.BackgroundColor3 = Color3.fromRGB(59, 59, 59)
description.BackgroundTransparency = 0.2
description.BorderSizePixel = 0
description.LayoutOrder = -1
description.Size = UDim2.new(1, 0, 0, 20)
description.Parent = autocomplete

local descriptionLabel = Instance.new("TextLabel")
descriptionLabel.Name = "Label"
descriptionLabel.BackgroundTransparency = 1
descriptionLabel.Font = Enum.Font.SourceSansLight
descriptionLabel.Size = UDim2.fromScale(1, 1)
descriptionLabel.Text = "Select one or more players to teleport. Suggestions update as you type."
descriptionLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
descriptionLabel.TextSize = 16
descriptionLabel.TextWrapped = true
descriptionLabel.TextXAlignment = Enum.TextXAlignment.Left
descriptionLabel.TextYAlignment = Enum.TextYAlignment.Top
descriptionLabel.Parent = description

local template = Instance.new("TextButton")
template.Name = "TextButton"
template.BackgroundColor3 = Color3.fromRGB(59, 59, 59)
template.BackgroundTransparency = 0.5
template.BorderSizePixel = 0
template.Font = Enum.Font.Code
template.Size = UDim2.new(1, 0, 0, 30)
template.Text = ""
template.TextColor3 = Color3.fromRGB(255, 255, 255)
template.TextSize = 14
template.Parent = autocomplete

local typed = Instance.new("TextLabel")
typed.Name = "Typed"
typed.BackgroundTransparency = 1
typed.Font = Enum.Font.Code
typed.Size = UDim2.fromScale(1, 1)
typed.Text = "Pla"
typed.TextColor3 = Color3.fromRGB(131, 222, 255)
typed.TextSize = 14
typed.TextXAlignment = Enum.TextXAlignment.Left
typed.Parent = template

local suggest = Instance.new("TextLabel")
suggest.Name = "Suggest"
suggest.BackgroundTransparency = 1
suggest.Font = Enum.Font.Code
suggest.Size = UDim2.fromScale(1, 1)
suggest.Text = "   yer1"
suggest.TextColor3 = Color3.fromRGB(255, 255, 255)
suggest.TextSize = 14
suggest.TextXAlignment = Enum.TextXAlignment.Left
suggest.Parent = template
_G.cmdrTemplate = template
template.Parent = nil
`,
		"cmdr_create_gui",
	)

	// Give Cmdr a real first-frame layout before its LocalScript calls Show().
	tick_frames(&environment, &script_vm, surface, WIDTH, HEIGHT, 2)

	run_script(
		&script_vm,
		`
local cmdr = game:GetService("Players").LocalPlayer.PlayerGui.Cmdr
local autocomplete = cmdr.Autocomplete
local entry = cmdr.Frame.Entry
local template = _G.cmdrTemplate
local auto = {
    _autoItem = template,
    _title = autocomplete.Title,
    _description = autocomplete.Description,
    _entry = entry,
    Items = {},
}

local function updateContainerSize()
    local titleWidth = auto._title.Field.TextBounds.X
    local typeWidth = auto._title.Field.Type.TextBounds.X
    local frameWidth = autocomplete.Size.X.Offset
    local availableHeight = autocomplete.Parent.AbsoluteSize.Y - autocomplete.AbsolutePosition.Y - 10
    local contentHeight = autocomplete.UIListLayout.AbsoluteContentSize.Y
    local xOffset = math.max(titleWidth + typeWidth, frameWidth)
    local yOffset = math.min(contentHeight, availableHeight)
    autocomplete.Size = UDim2.fromOffset(xOffset, yOffset)
end

function auto:_updateContainerPosition(offset)
    local entryPosition = self._entry.TextBox.AbsolutePosition
    local xOffset = if offset then entryPosition.X - 10 + offset else entryPosition.X
    local yOffset = entryPosition.Y + 30
    autocomplete.Position = UDim2.fromOffset(xOffset, yOffset)
end

function auto:_updateInfoDisplay(options)
    self._title.Field.Text = options.name or ""
    self._title.Field.Type.Text = options.type and (": " .. options.type) or ""
    self._description.Label.Text = options.description or ""
    self._description.Size = UDim2.new(1, 0, 0, 40)
    task.wait()
    updateContainerSize()
    autocomplete.ScrollBarThickness = 6
end

function auto:Show(items, options)
    options = options or {}
    self.Items = items
    local autocompleteWidth = 200
    autocomplete.ScrollBarThickness = 0
    for index, item in ipairs(items) do
        local typedText, suggestionText = item[1], item[2]
        local button = self._autoItem:Clone()
        button.Name = typedText .. suggestionText
        button.BackgroundTransparency = if index == 1 then 0.5 else 1
        local start, stop = suggestionText:lower():find(typedText:lower(), 1, true)
        if not start then
            start, stop = 1, #suggestionText
        end
        local prefix = suggestionText:sub(1, start - 1)
        local suffix = suggestionText:sub(stop + 1)
        button.Typed.Text = string.rep(" ", start - 1) .. typedText
        button.Suggest.Text = prefix .. string.rep(" ", #typedText) .. suffix
        button.LayoutOrder = index
        button.Parent = autocomplete
        local maxBounds = math.max(button.Typed.TextBounds.X, button.Suggest.TextBounds.X) + 20
        autocompleteWidth = math.max(autocompleteWidth, maxBounds)
        item.gui = button
    end
    local text = self._entry.TextBox.Text
    local words = string.split(text, " ")
    table.remove(words, #words)
    local positionOffset = (options.at or (#table.concat(words, " ") + 1)) * 7
    local sizeOffset = UDim2.fromOffset(autocompleteWidth, autocomplete.UIListLayout.AbsoluteContentSize.Y)
    _G.cmdrImmediateHeight = sizeOffset.Y.Offset
    self:_updateContainerPosition(positionOffset)
    autocomplete.Size = sizeOffset
    autocomplete.Visible = true
    self:_updateInfoDisplay(options)
end

task.spawn(function()
    auto:Show({
        { "Pla", "Player1" },
        { "Pla", "Player2" },
        { "Pla", "Player3" },
    }, {
        at = 0,
        name = "Teleport",
        type = "Players",
        description = "Select one or more players to teleport. Suggestions update as you type.",
    })
end)
`,
		"cmdr_autocomplete_show",
	)

	tick_frames(&environment, &script_vm, surface, WIDTH, HEIGHT, 5)

	run_script(
		&script_vm,
		`
local auto = game:GetService("Players").LocalPlayer.PlayerGui.Cmdr.Autocomplete
local contentHeight = auto.UIListLayout.AbsoluteContentSize.Y
assert(_G.cmdrImmediateHeight == 150, "Cmdr Show() initial layout height was stale: " .. tostring(_G.cmdrImmediateHeight))
assert(contentHeight == 170, "Cmdr deferred layout height was stale: " .. tostring(contentHeight))
assert(auto.Visible, "Cmdr autocomplete frame never became visible")
assert(auto.Size.Y.Offset == 170, "Cmdr deferred container size is wrong: " .. tostring(auto.Size.Y.Offset))
assert(auto.AbsoluteSize.Y >= 170, "Cmdr popup was clipped to a stale height")
assert(auto.AbsolutePosition.X >= 0 and auto.AbsolutePosition.Y >= 0, "Cmdr popup was positioned off-screen")
assert(auto.AbsolutePosition.X + auto.AbsoluteSize.X <= 900, "Cmdr popup extends past the right edge")
assert(auto.AbsolutePosition.Y + auto.AbsoluteSize.Y <= 600, "Cmdr popup extends past the bottom edge")
_G.cmdrPopupX = auto.AbsolutePosition.X
_G.cmdrPopupY = auto.AbsolutePosition.Y
_G.cmdrPopupWidth = auto.AbsoluteSize.X
_G.cmdrPopupHeight = auto.AbsoluteSize.Y
`,
		"cmdr_autocomplete_assert_geometry",
	)

	kineffi.Kine_Skia_Surface_Flush(surface)
	found_text_pixel := false
	background_pixels := 0
	popup_x := int(read_global_number(&script_vm, "cmdrPopupX"))
	popup_y := int(read_global_number(&script_vm, "cmdrPopupY"))
	popup_width := int(read_global_number(&script_vm, "cmdrPopupWidth"))
	popup_height := int(read_global_number(&script_vm, "cmdrPopupHeight"))
	for y in popup_y ..< popup_y + popup_height {
		for x in popup_x ..< popup_x + popup_width {
			r, g, b, a: u8
			kineffi.Kine_Skia_Surface_GetPixel(surface, i32(x), i32(y), &r, &g, &b, &a)
			if a == 0 {continue}
			if r > 160 && g > 160 && b > 160 {found_text_pixel = true}
			if int(r) > 22 || int(g) > 22 || int(b) > 22 {background_pixels += 1}
		}
	}
	assert(found_text_pixel, "the Cmdr popup itself rendered no visible text pixels")
	assert(background_pixels > 1000, "the Cmdr popup background was not rasterized")

	write_screenshot(surface, "build/cmdr-autocomplete-regression.ppm")
	fmt.println("CMDR_AUTOCOMPLETE_RENDER_SMOKE_PASSED")
}
