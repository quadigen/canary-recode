package main

import "core:fmt"
import "core:os"
import "core:strconv"
import "core:time"

import kineffi "../src/engine/bindings"
import classes "../src/engine/classes"
import guilib "../src/engine/gui"
import sdl3 "../src/engine/platform"
import renderer "../src/engine/renderer"
import engine_runtime "../src/engine/runtime"
import vm "../src/engine/vm"

BENCH_WIDTH :: 1280
BENCH_HEIGHT :: 720

bench_run_script :: proc(script_vm: ^vm.VM, source, name: string) {
	ok, err := vm.Run(script_vm, source, name)
	if !ok {
		fmt.eprintln(err)
		delete(err)
		panic("GuiObject benchmark setup failed")
	}
}

bench_find :: proc(environment: ^engine_runtime.Environment, name: string) -> ^classes.GuiObject {
	for descriptor in environment.classes.classes {
		if descriptor == nil || !classes.Is_Class_A(descriptor.info, &classes.GuiObject_Class) {
			continue
		}
		for object in descriptor.instances {
			if object != nil && !object.destroyed && object.name == name {
				return cast(^classes.GuiObject)object
			}
		}
	}
	panic("benchmark gui not found")
}

bench_rng: u32 = 0x9E3779B9

bench_next :: proc() -> f32 {
	bench_rng ~= bench_rng << 13
	bench_rng ~= bench_rng >> 17
	bench_rng ~= bench_rng << 5
	return f32(bench_rng % 1_000_000) / 1_000_000
}

bench_report :: proc(label: string, start: time.Time, iterations: int, unit: string) {
	elapsed := time.duration_seconds(time.since(start)) * 1000.0
	fmt.printf("  %-34s %10.4f ms/%s  (%d iters)\n", label, elapsed / f64(iterations), unit, iterations)
}

main :: proc() {
	grid := 2000
	list := 600
	iterations := 60
	hits := 20000
	if len(os.args) > 1 {if value, ok := strconv.parse_int(os.args[1]); ok && value > 0 {grid = value}}
	if len(os.args) > 2 {if value, ok := strconv.parse_int(os.args[2]); ok && value > 0 {list = value}}

	_ = sdl3.Init(sdl3.INIT_VIDEO | sdl3.INIT_EVENTS)

	script_vm := vm.New()
	environment: engine_runtime.Environment
	renderer_object: renderer.RendererObject
	engine_runtime.Environment_Init(&environment, &script_vm, &renderer_object)
	defer {
		vm.Close(&script_vm)
		engine_runtime.Environment_Destroy(&environment)
	}

	bench_run_script(
		&script_vm,
		fmt.tprintf(
			`
local screen = Instance.new("ScreenGui")
screen.Name = "BenchScreen"

local holder = Instance.new("Frame")
holder.Name = "Holder"
holder.Size = UDim2.new(0.6, 0, 1, 0)
holder.BackgroundTransparency = 0.2
local pad = Instance.new("UIPadding")
pad.PaddingLeft = UDim.new(0, 4)
pad.PaddingTop = UDim.new(0, 4)
holder.Parent = screen

local columns = 50
for i = 0, %d - 1 do
	local f = Instance.new("Frame")
	f.Name = "Cell" .. i
	f.Position = UDim2.new((i %% columns) / columns, 0, 0, math.floor(i / columns) * 14)
	f.Size = UDim2.new(1 / columns, -2, 0, 12)
	f.BackgroundColor3 = Color3.new((i %% 7) / 7, 0.5, 0.5)
	f.ZIndex = (i * 7) %% 5
	f.Active = (i %% 2) == 0
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 3)
	c.Parent = f
	if i %% 3 == 0 then
		local s = Instance.new("UIStroke")
		s.Thickness = 1
		s.Parent = f
	end
	f.Parent = holder
end
pad.Parent = holder

local scroll = Instance.new("ScrollingFrame")
scroll.Name = "Scroll"
scroll.Position = UDim2.new(0.6, 10, 0, 0)
scroll.Size = UDim2.new(0.2, 0, 1, 0)
scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
scroll.ClipsDescendants = true
local layout = Instance.new("UIListLayout")
layout.Parent = scroll
local spad = Instance.new("UIPadding")
spad.PaddingLeft = UDim.new(0, 2)
for i = 0, %d - 1 do
	local row = Instance.new("TextButton")
	row.Name = "Row" .. i
	row.Size = UDim2.new(1, 0, 0, 20)
	row.Text = ""
	row.LayoutOrder = i
	row.Parent = scroll
end
spad.Parent = scroll
scroll.Parent = screen

local parent = screen
for i = 1, 40 do
	local d = Instance.new("Frame")
	d.Name = "Deep" .. i
	d.Position = UDim2.fromOffset(1, 1)
	d.Size = UDim2.new(1, -2, 1, -2)
	d.BackgroundTransparency = 1
	if i == 1 then
		d.Position = UDim2.new(0.82, 0, 0, 0)
		d.Size = UDim2.new(0.18, 0, 0.5, 0)
	end
	if i %% 10 == 0 then d.Rotation = 2 end
	d.Active = i == 40
	d.Parent = parent
	parent = d
end
`,
			grid,
			list,
		),
		"gui_object_bench_setup",
	)

	surface := kineffi.Kine_Skia_Surface_Create(BENCH_WIDTH, BENCH_HEIGHT)
	if surface == nil {panic("Skia surface creation failed")}
	defer kineffi.Kine_Skia_Surface_Destroy(surface)
	renderer_object.SkiaSurface = surface

	ctx := classes.Class_Step_Context {
		L               = script_vm.L,
		delta_time      = 1.0 / 60.0,
		renderer        = &renderer_object,
		viewport_width  = BENCH_WIDTH,
		viewport_height = BENCH_HEIGHT,
	}

	screen := bench_find_screen(&environment)
	holder := bench_find(&environment, "Holder")
	cell := bench_find(&environment, "Cell17")
	row := bench_find(&environment, "Row5")

	classes.Update_GUI_Layout(&environment.classes, BENCH_WIDTH, BENCH_HEIGHT)

	checksum: f64
	for g in ([]^classes.GuiObject{cell, row, bench_find(&environment, "Deep40")}) {
		checksum += f64(g.absolute_position.X + g.absolute_position.Y + g.absolute_size.X + g.absolute_size.Y)
	}

	fmt.printf("GuiObject bench: %d grid cells, %d list rows, depth 40\n", grid, list)
	fmt.printf("  layout checksum %.3f\n", checksum)

	{
		start := time.now()
		for i in 0 ..< iterations {
			cell.size.Y_Offset = 12 + f32(i & 1)
			classes.gui_mark_layout_for(&cell.object)
			classes.Update_GUI_Layout(&environment.classes, BENCH_WIDTH, BENCH_HEIGHT)
		}
		bench_report("full relayout (Size change)", start, iterations, "frame")
	}
	{
		start := time.now()
		for i in 0 ..< iterations {
			cell.position.X_Offset = f32(i & 1)
			classes.gui_mark_layout_for(&cell.object, false)
			classes.Update_GUI_Layout(&environment.classes, BENCH_WIDTH, BENCH_HEIGHT)
		}
		bench_report("transform relayout (Position)", start, iterations, "frame")
	}
	{
		start := time.now()
		for i in 0 ..< iterations {
			classes.Gui_Layout_Mark_Dirty()
			classes.Update_GUI_Layout(&environment.classes, BENCH_WIDTH, BENCH_HEIGHT)
		}
		bench_report("all-dirty relayout", start, iterations, "frame")
	}

	cell.size.Y_Offset = 12
	cell.position.X_Offset = 0
	classes.gui_mark_layout_for(&cell.object)
	classes.Update_GUI_Layout(&environment.classes, BENCH_WIDTH, BENCH_HEIGHT)

	render :: proc(screen: ^classes.ScreenGui, surface: ^kineffi.KineSkiaSurface, ctx: ^classes.Class_Step_Context) {
		kineffi.Kine_Skia_Surface_Clear(surface, 0, 0, 0, 0)
		guilib.save(surface)
		classes.ScreenGui_RenderChildren(&screen.object, ctx)
		guilib.restore(surface)
		kineffi.Kine_Skia_Surface_Flush(surface)
	}

	{
		for _ in 0 ..< 5 {render(screen, surface, &ctx)}
		start := time.now()
		for _ in 0 ..< iterations {
			classes.Gui_Render_Invalidate(&holder.object)
			classes.Gui_Render_Invalidate(&row.object)
			render(screen, surface, &ctx)
		}
		bench_report("uncached render", start, iterations, "frame")
	}
	{
		start := time.now()
		for _ in 0 ..< iterations {
			render(screen, surface, &ctx)
		}
		bench_report("cached render", start, iterations, "frame")
	}

	{
		start := time.now()
		for _ in 0 ..< iterations {
			classes.Gui_Render_Invalidate(&holder.object)
			classes.Gui_Render_Invalidate(&row.object)
			guilib.save(surface)
			guilib.clipRect(surface, guilib.Rect{width = 1, height = 1})
			classes.ScreenGui_RenderChildren(&screen.object, &ctx)
			guilib.restore(surface)
		}
		bench_report("render traversal (1px clip)", start, iterations, "frame")
	}

	hit_count := 0
	{
		bench_rng = 0x9E3779B9
		start := time.now()
		for _ in 0 ..< hits {
			x := bench_next() * BENCH_WIDTH
			y := bench_next() * BENCH_HEIGHT
			hit := classes.GuiObject_hit_test(&environment.classes, x, y)
			if hit.target != nil {hit_count += 1}
		}
		bench_report("hit test (random points)", start, hits, "call")
	}
	empty_hits := 0
	{
		start := time.now()
		for i in 0 ..< hits {
			x := f32(BENCH_WIDTH - 2)
			y := f32(BENCH_HEIGHT - 2 - (i % 100))
			hit := classes.GuiObject_hit_test(&environment.classes, x, y)
			if hit.target != nil {empty_hits += 1}
		}
		bench_report("hit test (empty space)", start, hits, "call")
	}
	deep_hits := 0
	{
		start := time.now()
		for i in 0 ..< hits {
			hit := classes.GuiObject_hit_test(&environment.classes, f32(BENCH_WIDTH) * 0.91, 150 + f32(i % 10))
			if hit.target != nil {deep_hits += 1}
		}
		bench_report("hit test (depth 40, rotated)", start, hits, "call")
	}
	{
		motions := hits / 4
		bench_rng = 0x12345678
		start := time.now()
		for _ in 0 ..< motions {
			e: sdl3.Event
			e.type = .MOUSE_MOTION
			e.motion.x = bench_next() * BENCH_WIDTH
			e.motion.y = bench_next() * BENCH_HEIGHT
			engine_runtime.Environment_SetEvent(&environment, &script_vm, e)
		}
		bench_report("mouse motion dispatch", start, motions, "event")
	}
	fmt.printf("  hits: random %d, empty %d, deep %d\n", hit_count, empty_hits, deep_hits)
}

bench_find_screen :: proc(environment: ^engine_runtime.Environment) -> ^classes.ScreenGui {
	descriptor := classes.Find_Class(&environment.classes, "ScreenGui")
	for object in descriptor.instances {
		if object != nil && object.name == "BenchScreen" {return cast(^classes.ScreenGui)object}
	}
	panic("bench screen missing")
}
