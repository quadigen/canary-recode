package main

import k "../src/engine/bindings"
import classes "../src/engine/classes"
import datatypes "../src/engine/datatypes"
import enums "../src/engine/enum"
import renderer "../src/engine/renderer"
import runtime "../src/engine/runtime"
import vm "../src/engine/vm"
import "core:fmt"

expect_close :: proc(value, expected: f32, label: string) {
	assert(abs(value - expected) < 0.0001, label)
}

test_outline_draw_path :: proc() {
	highlight := classes.Highlight_Init()
	part := classes.Part {
		cframe = datatypes.CFrame_Identity,
		size   = datatypes.Vector3{4, 2, 6},
	}
	mesh: k.KineFilamentMesh
	ctx := classes.Class_Step_Context {
		viewport_height = 720,
	}
	camera := datatypes.Vector3{0, 0, 10}
	items: [dynamic]k.KineFilamentDrawItem
	defer delete(items)

	highlight.fill_transparency = 1
	highlight.outline_transparency = 0.25
	highlight.outline_color = datatypes.Color3{0.2, 0.7, 0.9}
	highlight.depth_mode = enums.HighlightDepthMode.Occluded

	classes.highlight_append_part_items(&highlight, &part, &mesh, &ctx, camera, true, &items)
	assert(len(items) == 1, "outline-only highlight should queue one draw")
	assert(
		items[0].materialKind == k.KINE_MAT_HIGHLIGHT_OUTLINE,
		"occluded outline must use the native outline path",
	)
	expect_close(items[0].r, 0.2, "outline red")
	expect_close(items[0].g, 0.7, "outline green")
	expect_close(items[0].b, 0.9, "outline blue")
	expect_close(items[0].transmission, 0.75, "outline alpha")
	assert(items[0].param1 > 0, "outline must have positive width")

	clear(&items)
	highlight.depth_mode = .AlwaysOnTop
	classes.highlight_append_part_items(&highlight, &part, &mesh, &ctx, camera, true, &items)
	assert(
		len(items) == 1 && items[0].materialKind == k.KINE_MAT_HIGHLIGHT_OUTLINE_TOP,
		"always-on-top outline must use the top-depth outline material",
	)

	clear(&items)
	highlight.outline_transparency = 1
	highlight.fill_transparency = 0.5
	classes.highlight_append_part_items(&highlight, &part, &mesh, &ctx, camera, true, &items)
	assert(
		len(items) == 1 && items[0].materialKind == k.KINE_MAT_HIGHLIGHT_FILL_TOP,
		"invisible outline should leave fill-only rendering unchanged",
	)

	clear(&items)
	highlight.outline_transparency = 0
	classes.highlight_append_part_items(&highlight, &part, &mesh, &ctx, camera, true, &items)
	assert(
		len(items) == 2 &&
		items[0].materialKind == k.KINE_MAT_HIGHLIGHT_OUTLINE_TOP &&
		items[1].materialKind == k.KINE_MAT_HIGHLIGHT_FILL_TOP,
		"visible fill and outline must use separate render paths",
	)
}

test_box_meshpart_outline :: proc() {
	native_mesh: k.KineFilamentMesh
	filament: k.KineFilamentContext
	other_filament: k.KineFilamentContext
	mesh_part := classes.MeshPart_Init()
	mesh_part.part.size = {4, 2, 6}
	mesh_part.part.cframe = datatypes.CFrame_Identity
	mesh_part.part.cframe.x = 12
	mesh_part.part.cframe.y = -3
	mesh_part.part.cframe.z = 8
	mesh_part.native_mesh = &native_mesh
	mesh_part.native_context = &filament

	color := datatypes.Color3{0.15, 0.4, 0.9}
	item, ready := classes.BoxHandleAdornment_Mesh_Outline_Item(&mesh_part, &filament, color)
	assert(ready, "loaded MeshPart must produce an outline draw item")
	assert(item.mesh == &native_mesh, "outline must use the visible MeshPart geometry, not a box")
	assert(
		item.materialKind == k.KINE_MAT_OUTLINE_MASK,
		"MeshPart outline must use the isolated silhouette mask, never the full-surface hull",
	)
	assert(item.param1 == 1, "silhouette mask must be fully present")
	assert(item.param2 >= 1 && item.param2 <= 6, "silhouette must be a thin screen-space outline")
	assert(item.flags & k.KINE_FILAMENT_DRAW_WORLD_POSITION != 0)
	expect_close(item.transform[0], 2, "mesh X scale")
	expect_close(item.transform[5], 1, "mesh Y scale")
	expect_close(item.transform[10], 3, "mesh Z scale")
	expect_close(item.transform[3], 12, "mesh translation X")
	expect_close(item.transform[7], -3, "mesh translation Y")
	expect_close(item.transform[11], 8, "mesh translation Z")
	expect_close(item.r, color.R, "mesh outline red")
	expect_close(item.g, color.G, "mesh outline green")
	expect_close(item.b, color.B, "mesh outline blue")
	expect_close(item.transmission, 1, "mesh outline opacity")
	assert(item.param1 > 0)

	_, stale := classes.BoxHandleAdornment_Mesh_Outline_Item(&mesh_part, &other_filament, color)
	assert(!stale, "cannot render a mesh from another renderer context")
	mesh_part.native_mesh = nil
	_, missing := classes.BoxHandleAdornment_Mesh_Outline_Item(&mesh_part, &filament, color)
	assert(!missing, "unloaded meshes must not fall back to an unrelated box outline")


	union_part := classes.MeshPart_Init()
	union_part.part.object.class = &classes.UnionOperation_Class
	union_part.native_mesh = &native_mesh
	union_part.native_context = &filament
	assert(
		classes.Is_A(&union_part.part.object, "MeshPart"),
		"CSG UnionOperation must be recognized as MeshPart",
	)
	union_item, union_ready := classes.BoxHandleAdornment_Mesh_Outline_Item(
		&union_part,
		&filament,
		color,
	)
	assert(
		union_ready && union_item.materialKind == k.KINE_MAT_OUTLINE_MASK,
		"union adornments must use mesh silhouette masks instead of box or solid overlays",
	)
}

test_box_cloth_outline :: proc() {
	filament: k.KineFilamentContext
	other_filament: k.KineFilamentContext
	mesh: k.KineFilamentMesh
	cloth := classes.Cloth {
		object            = classes.Object_Init(&classes.Cloth_Class),
		enabled           = true,
		initialized       = true,
		segments_x        = 10,
		segments_y        = 10,
		simulation_origin = {100, 200, 300},
		mesh              = &mesh,
		mesh_context      = &filament,
	}
	classes.Cloth_Ensure_Grid(&cloth)
	defer classes.cloth_free_grid(&cloth)
	cloth.initialized = true
	cloth.particles[5].position = {1, 2, 3}
	color := datatypes.Color3{0.2, 0.7, 0.9}
	item, ready := classes.BoxHandleAdornment_Cloth_Outline_Item(&cloth, &filament, color)
	assert(ready && item.mesh == &mesh, "Cloth outline must use the simulated surface mesh")
	assert(item.materialKind == k.KINE_MAT_OUTLINE_MASK)
	assert(item.flags & k.KINE_FILAMENT_DRAW_WORLD_POSITION != 0)
	expect_close(item.transform[3], 1, "cloth relative transform X")
	expect_close(item.transform[7], 2, "cloth relative transform Y")
	expect_close(item.transform[11], 3, "cloth relative transform Z")
	expect_close(f32(item.worldPosition[0]), 101, "cloth world origin X")
	expect_close(f32(item.worldPosition[1]), 202, "cloth world origin Y")
	expect_close(f32(item.worldPosition[2]), 303, "cloth world origin Z")
	assert(item.r == color.R && item.g == color.G && item.b == color.B)
	_, wrong_context := classes.BoxHandleAdornment_Cloth_Outline_Item(
		&cloth,
		&other_filament,
		color,
	)
	assert(!wrong_context)
	cloth.enabled = false
	_, disabled := classes.BoxHandleAdornment_Cloth_Outline_Item(&cloth, &filament, color)
	assert(!disabled)
}

test_script_properties :: proc() {
	script_vm := vm.New()
	env: runtime.Environment
	view: renderer.RendererObject
	runtime.Environment_Init(&env, &script_vm, &view)
	defer {
		vm.Close(&script_vm)
		runtime.Environment_Destroy(&env)
	}

	source := `
local reflection = game:GetService("ReflectionService")
local reflected = {}
for _, property in reflection:GetPropertiesOfClass("BoxHandleAdornment") do
    reflected[property.Name] = true
end
assert(reflected.Color3 and reflected.Color, "Color3 and Color must be reflected")

local box = Instance.new("BoxHandleAdornment")
assert(box.Color3 == Color3.new(0, 1, 0), "default wire color must stay green")
box.Color3 = Color3.new(0.2, 0.3, 0.8)
assert(box.Color == box.Color3, "Color must alias Color3")
box.Color = Color3.new(0.8, 0.1, 0.4)
assert(box.Color3 == Color3.new(0.8, 0.1, 0.4), "Color alias must write")
local clone = box:Clone()
assert(clone.Color3 == box.Color3, "box clone must preserve color")

local boxShape = Instance.new("Part")
boxShape.Anchored = true
boxShape.Size = Vector3.new(3, 4, 5)
boxShape.CFrame = CFrame.new(4, 2, 5) * CFrame.Angles(0.1, 0.6, 0.2)
boxShape.Parent = workspace
box.Adornee = boxShape
box.Parent = workspace
assert(box.Adornee == boxShape, "box Adornee must round-trip")

local selectionBox = Instance.new("SelectionBox")
assert(selectionBox.SurfaceTransparency == 1, "SelectionBox fill defaults invisible")
selectionBox.Color3 = Color3.new(0.1, 0.4, 0.8)
selectionBox.Transparency = 0.35
assert(selectionBox.OutlineColor == selectionBox.Color3, "selection color must alias outline color")
assert(selectionBox.OutlineTransparency == 0.35, "selection transparency must alias outline alpha")
selectionBox.SurfaceTransparency = 0.5
assert(selectionBox.FillTransparency == 0.5, "surface alpha must alias fill alpha")
selectionBox.DepthMode = Enum.HighlightDepthMode.Occluded
assert(selectionBox.DepthMode == Enum.HighlightDepthMode.Occluded)
selectionBox.Parent = workspace
selectionBox.Adornee = boxShape
print("OUTLINE_ADORNMENT_SCRIPT_PROPERTIES_PASSED")
`
	ok, err := vm.RunInternal(&script_vm, source, "outline_adornment_smoke")
	assert(ok, err)
}

test_handle_adornment_adornee_cleanup :: proc() {
	script_vm := vm.New()
	env: runtime.Environment
	view: renderer.RendererObject
	runtime.Environment_Init(&env, &script_vm, &view)
	defer {
		vm.Close(&script_vm)
		runtime.Environment_Destroy(&env)
	}

	target, target_ok := classes.Push_New(&env.classes, &script_vm, "Part")
	assert(target_ok && target != nil)
	vm.Pop(script_vm.L)

	box_object, box_ok := classes.Push_New(&env.classes, &script_vm, "BoxHandleAdornment")
	assert(box_ok && box_object != nil)
	vm.Pop(script_vm.L)
	box := cast(^classes.BoxHandleAdornment)box_object
	box.adornee = target

	sphere_object, sphere_ok := classes.Push_New(&env.classes, &script_vm, "SphereHandleAdornment")
	assert(sphere_ok && sphere_object != nil)
	vm.Pop(script_vm.L)
	sphere := cast(^classes.SphereHandleAdornment)sphere_object
	sphere.adornee = target

	line_object, line_ok := classes.Push_New(&env.classes, &script_vm, "LineHandleAdornment")
	assert(line_ok && line_object != nil)
	vm.Pop(script_vm.L)
	line := cast(^classes.LineHandleAdornment)line_object
	line.adornee = target

	cone_object, cone_ok := classes.Push_New(&env.classes, &script_vm, "ConeHandleAdornment")
	assert(cone_ok && cone_object != nil)
	vm.Pop(script_vm.L)
	cone := cast(^classes.ConeHandleAdornment)cone_object
	cone.adornee = target

	cylinder_object, cylinder_ok := classes.Push_New(
		&env.classes,
		&script_vm,
		"CylinderHandleAdornment",
	)
	assert(cylinder_ok && cylinder_object != nil)
	vm.Pop(script_vm.L)
	cylinder := cast(^classes.CylinderHandleAdornment)cylinder_object
	cylinder.adornee = target

	classes.Destroy_Hierarchy(target)
	classes.Flush_Pending_Destroy(&env.classes)

	assert(box.adornee == nil, "BoxHandleAdornment must forget a destroyed Adornee")
	assert(sphere.adornee == nil, "SphereHandleAdornment must forget a destroyed Adornee")
	assert(line.adornee == nil, "LineHandleAdornment must forget a destroyed Adornee")
	assert(cone.adornee == nil, "ConeHandleAdornment must forget a destroyed Adornee")
	assert(cylinder.adornee == nil, "CylinderHandleAdornment must forget a destroyed Adornee")
}

preview_mesh: k.KineFilamentMesh

test_highlight_skips_viewport_scenes :: proc() {
	script_vm := vm.New()
	env: runtime.Environment
	view: renderer.RendererObject
	runtime.Environment_Init(&env, &script_vm, &view)
	previous_provider := classes.Highlight_Part_Mesh_Provider
	defer {
		classes.Highlight_Part_Mesh_Provider = previous_provider
		vm.Close(&script_vm)
		runtime.Environment_Destroy(&env)
	}
	classes.Highlight_Part_Mesh_Provider = proc(
		data_model: rawptr,
		ctx: ^k.KineFilamentContext,
		shape: enums.PartType,
	) -> ^k.KineFilamentMesh {return &preview_mesh}

	ok, err := vm.RunInternal(
		&script_vm,
		`
local function part(parent)
	local value = Instance.new("Part")
	value.Anchored = true
	value.Parent = parent
	return value
end

local screen = Instance.new("ScreenGui", game.CoreGui)
local preview = Instance.new("ViewportFrame", screen)
local ghost = part(preview)
local screenHighlight = Instance.new("Highlight", screen)
screenHighlight.Name = "screenHighlight"
local previewHighlight = Instance.new("Highlight", preview)
previewHighlight.Name = "previewHighlight"
local adorneeHighlight = Instance.new("Highlight", workspace)
adorneeHighlight.Name = "adorneeHighlight"
adorneeHighlight.Adornee = ghost

local worldPart = part(workspace)
local surface = Instance.new("SurfaceGui", worldPart)
part(Instance.new("ViewportFrame", surface))
local worldHighlight = Instance.new("Highlight", worldPart)
worldHighlight.Name = "worldHighlight"
`,
		"highlight_viewport_scenes",
	)
	assert(ok, err)

	ctx := classes.Class_Step_Context {
		renderer        = &view,
		viewport_height = 720,
	}
	seen := 0
	for object in classes.Find_Class(&env.classes, "Highlight").instances {
		expected := 0
		if object.name == "worldHighlight" {expected = 2}
		items: [dynamic]k.KineFilamentDrawItem
		defer delete(items)
		classes.highlight_collect(cast(^classes.Highlight)object, &ctx, &items)
		fmt.assertf(
			len(items) == expected,
			"%s queued %d world draws, expected %d",
			object.name,
			len(items),
			expected,
		)
		seen += 1
	}
	assert(seen == 4, "every Highlight in the scene must be checked")
}

test_selection_box_draws_edges :: proc() {
	filament: k.KineFilamentContext
	view := renderer.RendererObject {
		Filament = &filament,
	}
	ctx := classes.Class_Step_Context {
		renderer        = &view,
		viewport_height = 720,
	}
	mesh, cube: k.KineFilamentMesh
	box := classes.Highlight_Init()
	box.object.class = &classes.SelectionBox_Class
	box.fill_transparency = 1
	box.outline_transparency = 0.9
	box.line_thickness = 0.5
	box.mesh_context = &filament
	box.meshes[int(enums.PartType.Block)] = &cube
	part := classes.Part {
		cframe = datatypes.CFrame_Identity,
		size   = {604, 2048, 604},
	}
	part.cframe.x = 40
	items: [dynamic]k.KineFilamentDrawItem
	defer delete(items)
	classes.highlight_append_part_items(&box, &part, &mesh, &ctx, {40, 20, 0}, true, &items)

	assert(len(items) == 12, "a SelectionBox outline must be the twelve edges of its box")
	half := [3]f64{302, 1024, 302}
	for item in items {
		assert(item.mesh == &cube, "edges must be boxes even when the target is a mesh")
		assert(item.materialKind == k.KINE_MAT_HIGHLIGHT_FILL_TOP)
		expect_close(item.transmission, 0.1, "edge alpha")
		center := [3]f64{item.worldPosition[0] - 40, item.worldPosition[1], item.worldPosition[2]}
		extent := [3]f32{item.transform[0], item.transform[5], item.transform[10]}
		on_boundary := 0
		for axis in 0 ..< 3 {
			if abs(abs(center[axis]) - half[axis]) < 0.001 {
				on_boundary += 1
				expect_close(extent[axis], 0.25, "edge half thickness")
			}
		}
		assert(on_boundary == 2, "every edge must run along two faces of the box")
	}
}

main :: proc() {
	test_highlight_skips_viewport_scenes()
	test_selection_box_draws_edges()
	test_outline_draw_path()
	test_box_meshpart_outline()
	test_box_cloth_outline()
	test_script_properties()
	test_handle_adornment_adornee_cleanup()
	fmt.println("OUTLINE_ADORNMENT_SMOKE_PASSED")
}
