package classes

import kineffi "../bindings"
import datatypes "../datatypes"
import enums "../enum"
import guilib "../gui"
import signals "../signals"
import vm "../vm"
import "core:fmt"
import "core:math"

// Path2D: a cubic Bezier spline drawn inside its parent GuiObject, matching
// Roblox's Path2D. Control point positions and tangents are UDim2s resolved
// against the parent's absolute size; tangents are offsets from their point.
// Segment i runs from point i to point i+1 (and last to first when Closed).
//
// Kinemium extension: Transparency (Roblox's Path2D has no transparency).

Path2D_Class := Class_Info {
	name   = "Path2D",
	parent = &GuiBase_Class,
}

PATH2D_MAX_CONTROL_POINTS :: 100

Path2D_Sample :: struct {
	position: [2]f32,
	length:   f32,
	t:        f32,
}

Path2D :: struct {
	using object:           Object,
	points:                 [dynamic]datatypes.Path2DControlPoint,
	closed:                 bool,
	color:                  datatypes.Color3,
	thickness:              f64,
	transparency:           f64,
	visible:                bool,
	zindex:                 i32,
	selected_control_point: i32,
	control_point_changed:  ^signals.Signal,
	// Flattened geometry in parent-local pixels, rebuilt when the points or
	// the parent's size change.
	samples:                [dynamic]Path2D_Sample,
	length:                 f32,
	bounds_min:             [2]f32,
	bounds_max:             [2]f32,
	has_bounds:             bool,
	geometry_size:          [2]f32,
	geometry_valid:         bool,
	draw_points:            [dynamic]f32,
}

Path2D_construct :: proc(renderer: ^Renderer_Object, data_model: rawptr) -> ^Object {
	path := new(Path2D)
	path.object = Object_Init(&Path2D_Class, "Path2D")
	path.color = datatypes.Color3{R = 1, G = 1, B = 1}
	path.thickness = 1
	path.visible = true
	path.zindex = 1
	return &path.object
}

Path2D_destroy :: proc(object: ^Object, renderer: ^Renderer_Object) {
	path := cast(^Path2D)object
	if path.control_point_changed != nil {
		signals.Destroy(path.control_point_changed)
		path.control_point_changed = nil
	}
	delete(path.points)
	delete(path.samples)
	delete(path.draw_points)
	Object_Destroy(object)
	free(path)
}

Path2D_clone :: proc(source: ^Object, destination: ^Object) {
	src := cast(^Path2D)source
	dst := cast(^Path2D)destination
	clear(&dst.points)
	append(&dst.points, ..src.points[:])
	dst.closed = src.closed
	dst.color = src.color
	dst.thickness = src.thickness
	dst.transparency = src.transparency
	dst.visible = src.visible
	dst.zindex = src.zindex
	dst.selected_control_point = src.selected_control_point
	dst.geometry_valid = false
}

// ---------------------------------------------------------------------------
// Geometry
// ---------------------------------------------------------------------------

path2d_parent_size :: proc(path: ^Path2D) -> [2]f32 {
	parent := path.parent
	if parent == nil || parent.destroyed {return {}}
	if Is_A_Class(parent, &GuiObject_Class) {
		size := (cast(^GuiObject)parent).absolute_size
		return {size.X, size.Y}
	}
	if Is_A_Class(parent, &ScreenGui_Class) {
		size := (cast(^ScreenGui)parent).size
		return {size.X, size.Y}
	}
	return {}
}

path2d_resolve :: #force_inline proc(value: datatypes.UDim2, size: [2]f32) -> [2]f32 {
	return {
		value.X_Scale * size.x + value.X_Offset,
		value.Y_Scale * size.y + value.Y_Offset,
	}
}

path2d_segment_count :: proc(path: ^Path2D) -> int {
	count := len(path.points)
	if count < 2 {return 0}
	return path.closed ? count : count - 1
}

path2d_segment :: proc(path: ^Path2D, index: int, size: [2]f32) -> (a, b, c, d: [2]f32) {
	first := path.points[index]
	last := path.points[(index + 1) % len(path.points)]
	a = path2d_resolve(first.Position, size)
	d = path2d_resolve(last.Position, size)
	b = a + path2d_resolve(first.RightTangent, size)
	c = d + path2d_resolve(last.LeftTangent, size)
	return
}

path2d_weights :: #force_inline proc(t: f32) -> (w0, w1, w2, w3: f32) {
	s := 1 - t
	return s * s * s, 3 * s * s * t, 3 * s * t * t, t * t * t
}

path2d_cubic :: proc(a, b, c, d: [2]f32, t: f32) -> [2]f32 {
	w0, w1, w2, w3 := path2d_weights(t)
	return a * w0 + b * w1 + c * w2 + d * w3
}

path2d_cubic_axis :: proc(a, b, c, d: f32, t: f32) -> f32 {
	w0, w1, w2, w3 := path2d_weights(t)
	return a * w0 + b * w1 + c * w2 + d * w3
}

path2d_magnitude :: #force_inline proc(v: [2]f32) -> f32 {
	return math.sqrt(v.x * v.x + v.y * v.y)
}

path2d_bounds_on_axis :: proc(a, b, c, d: f32) -> (lower, upper: f32) {
	lower, upper = min(a, d), max(a, d)
	include :: proc(lower, upper: ^f32, a, b, c, d, t: f32) {
		if t > 0 && t < 1 {
			value := path2d_cubic_axis(a, b, c, d, t)
			lower^ = min(lower^, value)
			upper^ = max(upper^, value)
		}
	}
	quadratic := -a + 3 * b - 3 * c + d
	linear := 2 * (a - 2 * b + c)
	constant := b - a
	if math.abs(quadratic) < 1e-8 {
		if math.abs(linear) >= 1e-8 {include(&lower, &upper, a, b, c, d, -constant / linear)}
	} else {
		determinant := linear * linear - 4 * quadratic * constant
		if determinant >= 0 {
			root := math.sqrt(determinant)
			include(&lower, &upper, a, b, c, d, (-linear - root) / (2 * quadratic))
			include(&lower, &upper, a, b, c, d, (-linear + root) / (2 * quadratic))
		}
	}
	return
}

path2d_append_sample :: proc(path: ^Path2D, position: [2]f32, t: f32) {
	if n := len(path.samples); n > 0 {
		path.length += path2d_magnitude(position - path.samples[n - 1].position)
	}
	append(&path.samples, Path2D_Sample{position = position, length = path.length, t = t})
}

// Adaptive subdivision on both bend and speed error, so a straight cubic with
// uneven handles still gets enough samples for arc-length queries.
path2d_subdivide :: proc(path: ^Path2D, a, b, c, d: [2]f32, t0, t1: f32, depth: int) {
	ab, bc, cd := (a + b) * 0.5, (b + c) * 0.5, (c + d) * 0.5
	abc, bcd := (ab + bc) * 0.5, (bc + cd) * 0.5
	middle := (abc + bcd) * 0.5
	chord := path2d_magnitude(d - a)
	polygon := path2d_magnitude(b - a) + path2d_magnitude(c - b) + path2d_magnitude(d - c)
	if depth < 9 &&
	   (polygon - chord > 0.1 ||
			   path2d_magnitude(middle - (a + d) * 0.5) > 0.2 ||
			   path2d_magnitude(b - (a + (d - a) / 3)) > 0.3 ||
			   path2d_magnitude(c - (d - (d - a) / 3)) > 0.3) {
		tm := (t0 + t1) * 0.5
		path2d_subdivide(path, a, ab, abc, middle, t0, tm, depth + 1)
		path2d_subdivide(path, middle, bcd, cd, d, tm, t1, depth + 1)
	} else {
		path2d_append_sample(path, d, t1)
	}
}

path2d_geometry :: proc(path: ^Path2D, size: [2]f32) {
	if path.geometry_valid && path.geometry_size == size {return}
	path.geometry_valid = true
	path.geometry_size = size
	clear(&path.samples)
	path.length = 0
	path.has_bounds = false

	count := path2d_segment_count(path)
	if count == 0 && len(path.points) > 0 {
		point := path2d_resolve(path.points[0].Position, size)
		path.bounds_min, path.bounds_max, path.has_bounds = point, point, true
	}
	for index in 0 ..< count {
		a, b, c, d := path2d_segment(path, index, size)
		min_x, max_x := path2d_bounds_on_axis(a.x, b.x, c.x, d.x)
		min_y, max_y := path2d_bounds_on_axis(a.y, b.y, c.y, d.y)
		if path.has_bounds {
			path.bounds_min = {min(path.bounds_min.x, min_x), min(path.bounds_min.y, min_y)}
			path.bounds_max = {max(path.bounds_max.x, max_x), max(path.bounds_max.y, max_y)}
		} else {
			path.bounds_min, path.bounds_max, path.has_bounds = {min_x, min_y}, {max_x, max_y}, true
		}
		if index == 0 {path2d_append_sample(path, a, 0)}
		path2d_subdivide(path, a, b, c, d, f32(index) / f32(count), f32(index + 1) / f32(count), 0)
	}
}

path2d_changed :: proc(path: ^Path2D, L: ^vm.State) {
	path.geometry_valid = false
	surfacegui_mark_dirty_for(&path.object)
	gui_invalidate_draw(&path.object)
	Gui_Render_Mark_Dirty()
	if L != nil && path.control_point_changed != nil {
		signals.Fire(L, path.control_point_changed, 0)
	}
}

// Maps a whole-path parameter to (segment index, local t).
path2d_segment_at :: proc(path: ^Path2D, t: f32) -> (int, f32) {
	count := path2d_segment_count(path)
	index := min(int(math.floor(t * f32(count))), count - 1)
	return index, t * f32(count) - f32(index)
}

path2d_arc_parameter :: proc(path: ^Path2D, t: f32) -> f32 {
	path2d_geometry(path, path2d_parent_size(path))
	if t == 0 || t == 1 || path.length == 0 || len(path.samples) < 2 {return t}
	distance := path.length * t
	lo, hi := 1, len(path.samples) - 1
	for lo < hi {
		mid := (lo + hi) / 2
		if path.samples[mid].length < distance {lo = mid + 1} else {hi = mid}
	}
	a, b := path.samples[lo - 1], path.samples[lo]
	span := b.length - a.length
	if span == 0 {return b.t}
	return a.t + (b.t - a.t) * (distance - a.length) / span
}

path2d_position_on_curve :: proc(path: ^Path2D, t: f32) -> datatypes.UDim2 {
	index, alpha := path2d_segment_at(path, t)
	first := path.points[index]
	last := path.points[(index + 1) % len(path.points)]
	w0, w1, w2, w3 := path2d_weights(alpha)
	axis :: proc(a, b, c, d: f32, w0, w1, w2, w3: f32) -> f32 {
		// b and c are tangents (relative), so endpoints carry their weight too.
		return a * (w0 + w1) + b * w1 + c * w2 + d * (w2 + w3)
	}
	return datatypes.UDim2 {
		X_Scale = axis(
			first.Position.X_Scale,
			first.RightTangent.X_Scale,
			last.LeftTangent.X_Scale,
			last.Position.X_Scale,
			w0,
			w1,
			w2,
			w3,
		),
		X_Offset = math.round(
			axis(
				first.Position.X_Offset,
				first.RightTangent.X_Offset,
				last.LeftTangent.X_Offset,
				last.Position.X_Offset,
				w0,
				w1,
				w2,
				w3,
			),
		),
		Y_Scale = axis(
			first.Position.Y_Scale,
			first.RightTangent.Y_Scale,
			last.LeftTangent.Y_Scale,
			last.Position.Y_Scale,
			w0,
			w1,
			w2,
			w3,
		),
		Y_Offset = math.round(
			axis(
				first.Position.Y_Offset,
				first.RightTangent.Y_Offset,
				last.LeftTangent.Y_Offset,
				last.Position.Y_Offset,
				w0,
				w1,
				w2,
				w3,
			),
		),
	}
}

path2d_tangent_on_curve :: proc(path: ^Path2D, t: f32) -> datatypes.Vector2 {
	index, alpha := path2d_segment_at(path, t)
	a, b, c, d := path2d_segment(path, index, path2d_parent_size(path))
	s := 1 - alpha
	tangent := (b - a) * (s * s) + (c - b) * (2 * s * alpha) + (d - c) * (alpha * alpha)
	if path2d_magnitude(tangent) < 1e-6 {
		// Repeated endpoint handles can make the first derivative vanish.
		tangent =
			path2d_cubic(a, b, c, d, min(1, alpha + 0.001)) -
			path2d_cubic(a, b, c, d, max(0, alpha - 0.001))
	}
	magnitude := path2d_magnitude(tangent)
	if magnitude <= 0 {return {}}
	return {tangent.x / magnitude, tangent.y / magnitude}
}

// ---------------------------------------------------------------------------
// Rendering
// ---------------------------------------------------------------------------

Path2D_render :: proc(object: ^Object, ctx: ^Class_Step_Context) {
	path := cast(^Path2D)object
	if path.destroyed || !path.visible || path.thickness <= 0 || path.transparency >= 1 {return}
	if ctx == nil || ctx.renderer == nil || ctx.renderer.SkiaSurface == nil {return}
	if path2d_segment_count(path) == 0 {return}

	x, y, width, height := GuiObject_get_absolute_transform(path.parent, ctx)
	path2d_geometry(path, {width, height})
	if len(path.samples) < 2 {return}
	clear(&path.draw_points)
	reserve(&path.draw_points, len(path.samples) * 2)
	for sample in path.samples {
		append(&path.draw_points, sample.position.x + x, sample.position.y + y)
	}

	r, g, b := guilib.colorToU8(path.color)
	a := guilib.alphaToU8(f32(path.transparency))
	kineffi.Kine_Skia_Surface_DrawPolygon(
		ctx.renderer.SkiaSurface,
		raw_data(path.draw_points),
		i32(len(path.samples)),
		i32(path.closed),
		r,
		g,
		b,
		a,
		f32(path.thickness),
	)
}

// ---------------------------------------------------------------------------
// Luau
// ---------------------------------------------------------------------------

path2d_ensure_signal :: proc(path: ^Path2D) -> ^signals.Signal {
	if path.control_point_changed == nil &&
	   path.object.signal_registry != nil &&
	   path.object.signal_registry.signal_registry != nil {
		path.control_point_changed = signals.Create(path.object.signal_registry.signal_registry)
	}
	return path.control_point_changed
}

path2d_selected_point :: proc(path: ^Path2D) -> datatypes.Path2DControlPoint {
	index := int(path.selected_control_point)
	if index >= 1 && index <= len(path.points) {return path.points[index - 1]}
	return {}
}

Path2D_get :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
) -> bool {
	path := cast(^Path2D)object
	switch key {
	case "Closed":
		vm.PushBoolean(L, path.closed)
	case "Color3":
		if datatype_registry == nil {return false}
		datatypes.Push_Color3(L, datatype_registry, path.color)
	case "Thickness":
		vm.PushNumber(L, path.thickness)
	case "Transparency":
		vm.PushNumber(L, path.transparency)
	case "Visible":
		vm.PushBoolean(L, path.visible)
	case "ZIndex":
		vm.PushNumber(L, f64(path.zindex))
	case "SelectedControlPoint":
		vm.PushNumber(L, f64(path.selected_control_point))
	case "SelectedControlPointData":
		if datatype_registry == nil {return false}
		datatypes.Push_Path2DControlPoint(L, datatype_registry, path2d_selected_point(path))
	case "ControlPointChanged":
		signal := path2d_ensure_signal(path)
		if signal == nil {return false}
		signals.Push(L, signal)
	case:
		return false
	}
	return true
}

Path2D_set :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	key: string,
	value_index: int,
) -> bool {
	path := cast(^Path2D)object
	switch key {
	case "Closed":
		path.closed = vm.ArgBoolean(L, value_index)
		path.geometry_valid = false
	case "Color3":
		if datatype_registry == nil {return false}
		path.color = datatypes.Arg_Color3(L, value_index, datatype_registry)
	case "Thickness":
		value := vm.ArgNumber(L, value_index)
		if math.is_nan(value) || math.is_inf(value) {
			_ = vm.RaiseError(L, "Thickness must be finite")
			return true
		}
		path.thickness = max(0, value)
	case "Transparency":
		value := vm.ArgNumber(L, value_index)
		if math.is_nan(value) {
			_ = vm.RaiseError(L, "Transparency must be a number")
			return true
		}
		path.transparency = clamp(value, 0, 1)
	case "Visible":
		path.visible = vm.ArgBoolean(L, value_index)
	case "ZIndex":
		path.zindex = i32(vm.ArgNumber(L, value_index))
	case "SelectedControlPoint":
		path.selected_control_point = i32(vm.ArgNumber(L, value_index))
	case "SelectedControlPointData":
		if datatype_registry == nil {return false}
		point := datatypes.Arg_Path2DControlPoint(L, value_index, datatype_registry)
		index := int(path.selected_control_point)
		if index < 1 || index > len(path.points) {
			_ = vm.RaiseError(L, "SelectedControlPoint does not refer to a control point")
			return true
		}
		path.points[index - 1] = point
		path2d_changed(path, L)
		return true
	case:
		return false
	}
	gui_invalidate_draw(object)
	Gui_Render_Mark_Dirty()
	return true
}

path2d_check_index :: proc(L: ^vm.State, path: ^Path2D, arg: int, extra: int) -> (int, bool) {
	value := vm.ArgNumber(L, arg)
	index := int(value)
	if f64(index) != value || index < 1 || index > len(path.points) + extra {
		_ = vm.RaiseError(L, "Path2D control point index out of bounds")
		return 0, false
	}
	return index, true
}

path2d_check_parameter :: proc(L: ^vm.State, path: ^Path2D, arg: int) -> (f32, bool) {
	value := vm.ArgNumber(L, arg)
	if math.is_nan(value) || value < 0 || value > 1 {
		_ = vm.RaiseError(L, "t must be between 0 and 1")
		return 0, false
	}
	if path2d_segment_count(path) == 0 {
		_ = vm.RaiseError(L, "Path2D requires at least two control points")
		return 0, false
	}
	return f32(value), true
}

Path2D_namecall :: proc(
	L: ^vm.State,
	object: ^Object,
	datatype_registry: ^datatypes.Registry,
	enum_registry: ^enums.Registry,
	method: string,
) -> (
	i32,
	bool,
) {
	path := cast(^Path2D)object
	switch method {
	case "GetMaxControlPoints":
		vm.PushNumber(L, PATH2D_MAX_CONTROL_POINTS)
		return 1, true

	case "GetControlPoint":
		if datatype_registry == nil {return 0, false}
		index, ok := path2d_check_index(L, path, 2, 0)
		if !ok {return 0, true}
		datatypes.Push_Path2DControlPoint(L, datatype_registry, path.points[index - 1])
		return 1, true

	case "GetControlPoints":
		if datatype_registry == nil {return 0, false}
		vm.NewTable(L, len(path.points), 0)
		for point, i in path.points {
			datatypes.Push_Path2DControlPoint(L, datatype_registry, point)
			vm.RawSetIndex(L, -2, i + 1)
		}
		return 1, true

	case "SetControlPoints":
		if datatype_registry == nil {return 0, false}
		if !vm.IsTable(L, 2) {
			_ = vm.RaiseError(L, "SetControlPoints expects an array of Path2DControlPoint")
			return 0, true
		}
		count := vm.RawLen(L, 2)
		if count > PATH2D_MAX_CONTROL_POINTS {
			_ = vm.RaiseError(
				L,
				fmt.tprintf(
					"Expected at most %d Path2D control points",
					PATH2D_MAX_CONTROL_POINTS,
				),
			)
			return 0, true
		}
		for i in 1 ..= count {
			_ = vm.RawGetIndex(L, 2, i)
			valid := datatypes.Is_Path2DControlPoint(L, -1, datatype_registry)
			vm.Pop(L, 1)
			if !valid {
				_ = vm.RaiseError(L, "SetControlPoints expects an array of Path2DControlPoint")
				return 0, true
			}
		}
		clear(&path.points)
		for i in 1 ..= count {
			_ = vm.RawGetIndex(L, 2, i)
			append(&path.points, datatypes.Arg_Path2DControlPoint(L, -1, datatype_registry))
			vm.Pop(L, 1)
		}
		path2d_changed(path, L)
		return 0, true

	case "InsertControlPoint":
		if datatype_registry == nil {return 0, false}
		index, ok := path2d_check_index(L, path, 2, 1)
		if !ok {return 0, true}
		point := datatypes.Arg_Path2DControlPoint(L, 3, datatype_registry)
		if len(path.points) >= PATH2D_MAX_CONTROL_POINTS {
			_ = vm.RaiseError(
				L,
				fmt.tprintf(
					"Path2D supports at most %d control points",
					PATH2D_MAX_CONTROL_POINTS,
				),
			)
			return 0, true
		}
		inject_at(&path.points, index - 1, point)
		path2d_changed(path, L)
		return 0, true

	case "RemoveControlPoint":
		index, ok := path2d_check_index(L, path, 2, 0)
		if !ok {return 0, true}
		ordered_remove(&path.points, index - 1)
		path2d_changed(path, L)
		return 0, true

	case "UpdateControlPoint":
		if datatype_registry == nil {return 0, false}
		index, ok := path2d_check_index(L, path, 2, 0)
		if !ok {return 0, true}
		path.points[index - 1] = datatypes.Arg_Path2DControlPoint(L, 3, datatype_registry)
		path2d_changed(path, L)
		return 0, true

	case "GetPositionOnCurve", "GetPositionOnCurveArcLength":
		if datatype_registry == nil {return 0, false}
		t, ok := path2d_check_parameter(L, path, 2)
		if !ok {return 0, true}
		if method == "GetPositionOnCurveArcLength" {t = path2d_arc_parameter(path, t)}
		datatypes.Push_UDim2(L, datatype_registry, path2d_position_on_curve(path, t))
		return 1, true

	case "GetTangentOnCurve", "GetTangentOnCurveArcLength":
		if datatype_registry == nil {return 0, false}
		t, ok := path2d_check_parameter(L, path, 2)
		if !ok {return 0, true}
		if method == "GetTangentOnCurveArcLength" {t = path2d_arc_parameter(path, t)}
		datatypes.Push_Vector2(L, datatype_registry, path2d_tangent_on_curve(path, t))
		return 1, true

	case "GetLength":
		path2d_geometry(path, path2d_parent_size(path))
		vm.PushNumber(L, f64(path.length))
		return 1, true

	case "GetBoundingRect":
		if datatype_registry == nil {return 0, false}
		path2d_geometry(path, path2d_parent_size(path))
		rect: datatypes.Rect
		if path.has_bounds {
			half := f32(path.thickness) * 0.5
			rect = datatypes.Rect {
				Min = {path.bounds_min.x - half, path.bounds_min.y - half},
				Max = {path.bounds_max.x + half, path.bounds_max.y + half},
			}
		}
		datatypes.Push_Rect(L, datatype_registry, rect)
		return 1, true
	}
	return 0, false
}

// Serialization access: the control point list is not a script property.
Path2D_Control_Points :: proc(object: ^Object) -> []datatypes.Path2DControlPoint {
	return (cast(^Path2D)object).points[:]
}

Path2D_Set_Control_Points :: proc(object: ^Object, points: []datatypes.Path2DControlPoint) {
	path := cast(^Path2D)object
	clear(&path.points)
	append(&path.points, ..points)
	path.geometry_valid = false
}

Register_Path2D :: proc(registry: ^Registry) {
	Register_Class(
		registry,
		&Path2D_Class,
		Path2D_construct,
		Path2D_destroy,
		get = Path2D_get,
		set = Path2D_set,
		namecall = Path2D_namecall,
		clone = Path2D_clone,
		properties = []string {
			"Closed",
			"Color3",
			"Thickness",
			"Transparency",
			"Visible",
			"ZIndex",
			"SelectedControlPoint",
			"SelectedControlPointData",
		},
		methods = []string {
			"GetBoundingRect",
			"GetControlPoint",
			"GetControlPoints",
			"GetLength",
			"GetMaxControlPoints",
			"GetPositionOnCurve",
			"GetPositionOnCurveArcLength",
			"GetTangentOnCurve",
			"GetTangentOnCurveArcLength",
			"InsertControlPoint",
			"RemoveControlPoint",
			"SetControlPoints",
			"UpdateControlPoint",
		},
		events = []string{"ControlPointChanged"},
	)
}
