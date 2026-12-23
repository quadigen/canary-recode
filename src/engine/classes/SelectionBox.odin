package classes

import kineffi "../bindings"
import datatypes "../datatypes"
import enums "../enum"
import vm "../vm"


SelectionBox_Class := Class_Info {
	name   = "SelectionBox",
	parent = &Highlight_Class,
}

selection_box_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	box := new(Highlight)
	box^ = Highlight_Init()
	box.object.class = &SelectionBox_Class
	box.name = "SelectionBox"
	box.fill_transparency = 1
	return &box.object
}

selection_box_key :: proc(key: string) -> string {
	switch key {
	case "Transparency":
		return "OutlineTransparency"
	case "SurfaceTransparency":
		return "FillTransparency"
	case "Color3":
		return "OutlineColor"
	case "SurfaceColor3":
		return "FillColor"
	case "Visible":
		return "Enabled"
	}
	return key
}

selection_box_get :: proc(
	L: ^vm.State,
	object: ^Object,
	d: ^datatypes.Registry,
	e: ^enums.Registry,
	key: string,
) -> bool {
	box := cast(^Highlight)object
	switch key {
	case "Color":
		if d == nil {return false}
		datatypes.Push_BrickColor(L, d, datatypes.BrickColor_From_Color(box.outline_color))
		return true
	case "LineThickness":
		vm.PushNumber(L, f64(box.line_thickness))
		return true
	}
	return highlight_get(L, object, d, e, selection_box_key(key))
}

selection_box_set :: proc(
	L: ^vm.State,
	object: ^Object,
	d: ^datatypes.Registry,
	e: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool {
	box := cast(^Highlight)object
	switch key {
	case "Color":
		if d == nil {return false}
		box.outline_color = datatypes.Arg_BrickColor(L, value_index, d).color
		return true
	case "LineThickness":
		box.line_thickness = clamp(f32(vm.ArgNumber(L, value_index)), f32(0.0001), f32(10))
		return true
	}
	return highlight_set(L, object, d, e, selection_box_key(key), value_index)
}

selection_box_append_edges :: proc(
	box: ^Highlight,
	part: ^Part,
	cube: ^kineffi.KineFilamentMesh,
	depth_bias: f32,
	items: ^[dynamic]kineffi.KineFilamentDrawItem,
) {
	if cube == nil {return}

	kind := i32(kineffi.KINE_MAT_HIGHLIGHT_FILL)
	if box.depth_mode == .AlwaysOnTop {kind = kineffi.KINE_MAT_HIGHLIGHT_FILL_TOP}

	thickness := f64(box.line_thickness)
	size := [3]f64{part.size.x, part.size.y, part.size.z}
	for axis in 0 ..< 3 {
		edge_size := [3]f64{thickness, thickness, thickness}
		edge_size[axis] = size[axis] + thickness if axis == 0 else max(size[axis] - thickness, 0)
		for corner in 0 ..< 4 {
			center: [3]f64
			center[(axis + 1) % 3] = size[(axis + 1) % 3] * (0.5 if corner & 1 != 0 else -0.5)
			center[(axis + 2) % 3] = size[(axis + 2) % 3] * (0.5 if corner & 2 != 0 else -0.5)

			edge := Part {
				cframe = part.cframe,
				size   = {edge_size[0], edge_size[1], edge_size[2]},
			}
			cf := &edge.cframe
			cf.x += cf.r00 * center[0] + cf.r01 * center[1] + cf.r02 * center[2]
			cf.y += cf.r10 * center[0] + cf.r11 * center[1] + cf.r12 * center[2]
			cf.z += cf.r20 * center[0] + cf.r21 * center[1] + cf.r22 * center[2]

			append(
				items,
				kineffi.KineFilamentDrawItem {
					mesh = cube,
					transform = highlight_transform(&edge),
					flags = kineffi.KINE_FILAMENT_DRAW_WORLD_POSITION,
					worldPosition = {cf.x, cf.y, cf.z},
					r = box.outline_color.R,
					g = box.outline_color.G,
					b = box.outline_color.B,
					param1 = depth_bias,
					transmission = f32(1.0 - box.outline_transparency),
					materialKind = kind,
				},
			)
		}
	}
}

Register_SelectionBox :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&SelectionBox_Class,
		selection_box_construct,
		highlight_destroy,
		get = selection_box_get,
		set = selection_box_set,
		clone = highlight_clone,
		_step = highlight_step,
		_step_phase = .Render_3D,
		properties = []string {
			"Adornee",
			"Transparency",
			"SurfaceTransparency",
			"Color3",
			"Color",
			"LineThickness",
			"SurfaceColor3",
			"Visible",
			"Enabled",
			"DepthMode",
		},
	)
}
