package csg_bake

import "core:encoding/json"
import "core:fmt"
import "core:os"
import "core:strings"

when ODIN_OS == .Windows {
	foreign import csg_lib {"../../vendor/build/lib/kine_csg.lib", "../../vendor/build/lib/kine_manifold.lib", "../../vendor/build/lib/kine_assimp.lib"}
} else {
	foreign import csg_lib {"../../vendor/build/lib/KinemiumLibs.a", "system:stdc++"}
}

Csg_Input :: struct {
	bytes:      rawptr,
	length:     uintptr,
	hint:       cstring,
	path:       cstring,
	mesh_index: u32,
	size:       [3]f32,
	transform:  [12]f32,
	shape:      i32,
	negative:   i32,
}

Csg_Output :: struct {
	center: [3]f32,
	size:   [3]f32,
	data:   [^]u8,
	length: uintptr,
}

foreign csg_lib {
	Kine_Csg_Apply :: proc "c" (inputs: [^]Csg_Input, count, operation: u32, output: ^Csg_Output) -> i32 ---
	Kine_Csg_Free :: proc "c" (output: ^Csg_Output) ---
}

Node :: struct {
	class:    string,
	shape:    i32,
	size:     [3]f32,
	cframe:   [12]f32,
	children: []Node,
}

Solid :: struct {
	obj:       []u8,
	size:      [3]f32,
	transform: [12]f32,
	shape:     i32,
	negative:  bool,
}

Frame :: struct {
	position: [3]f32,
	rotation: matrix[3, 3]f32,
}

frame_from :: proc(values: [12]f32) -> Frame {
	return Frame {
		position = {values[0], values[1], values[2]},
		rotation = matrix[3, 3]f32{
			values[3], values[4], values[5],
			values[6], values[7], values[8],
			values[9], values[10], values[11],
		},
	}
}

frame_values :: proc(frame: Frame) -> [12]f32 {
	r := frame.rotation
	return {
		frame.position.x,
		frame.position.y,
		frame.position.z,
		r[0, 0],
		r[0, 1],
		r[0, 2],
		r[1, 0],
		r[1, 1],
		r[1, 2],
		r[2, 0],
		r[2, 1],
		r[2, 2],
	}
}

frame_compose :: proc(a, b: Frame) -> Frame {
	return Frame{position = a.position + a.rotation * b.position, rotation = a.rotation * b.rotation}
}

is_operation :: proc(node: Node) -> bool {
	return(
		node.class == "UnionOperation" ||
		node.class == "NegateOperation" ||
		node.class == "IntersectOperation" \
	)
}

evaluate :: proc(node: Node) -> (solid: Solid, problem: string) {
	if !is_operation(node) || len(node.children) == 0 {
		return Solid {
				size = node.size,
				transform = node.cframe,
				shape = node.shape,
				negative = node.class == "NegateOperation",
			},
			""
	}
	if node.class == "NegateOperation" && len(node.children) == 1 && !is_operation(node.children[0]) {
		child := node.children[0]
		composed := frame_compose(frame_from(node.cframe), frame_from(child.cframe))
		return Solid {
				size = child.size,
				transform = frame_values(composed),
				shape = child.shape,
				negative = true,
			},
			""
	}
	parts := make([dynamic]Solid, 0, len(node.children))
	defer delete(parts)
	for child in node.children {
		part, child_problem := evaluate(child)
		if child_problem != "" {return {}, child_problem}
		append(&parts, part)
	}
	operation: u32 = 2 if node.class == "IntersectOperation" else 0
	inputs := make([]Csg_Input, len(parts))
	defer {
		for input in inputs {delete(input.hint)}
		delete(inputs)
	}
	for part, index in parts {
		inputs[index] = Csg_Input {
			size      = part.size,
			transform = part.transform,
			shape     = part.shape,
			negative  = i32(part.negative),
		}
		if part.obj != nil {
			inputs[index].shape = -1
			inputs[index].bytes = raw_data(part.obj)
			inputs[index].length = uintptr(len(part.obj))
			inputs[index].hint = strings.clone_to_cstring("obj")
		}
	}
	output: Csg_Output
	status := Kine_Csg_Apply(raw_data(inputs), u32(len(inputs)), operation, &output)
	defer Kine_Csg_Free(&output)
	switch status {
	case 0:
	case 1:
		return {}, "an operand is not a closed solid or has invalid dimensions"
	case 2:
		return {}, "the solid operation produced an empty result"
	case:
		return {}, "Manifold could not complete the solid operation"
	}
	first := frame_from(parts[0].transform)
	local := Frame {
		position = output.center,
		rotation = first.rotation,
	}
	placed := frame_compose(frame_from(node.cframe), local)
	obj := make([]u8, int(output.length))
	copy(obj, output.data[:int(output.length)])
	return Solid {
			obj = obj,
			size = output.size,
			transform = frame_values(placed),
			negative = node.class == "NegateOperation",
		},
		""
}

main :: proc() {
	if len(os.args) != 3 {
		fmt.eprintln("usage: csg_bake <tree.json> <out.obj>")
		os.exit(2)
	}
	data, read_error := os.read_entire_file_from_path(os.args[1], context.allocator)
	if read_error != nil {
		fmt.eprintln("could not read", os.args[1])
		os.exit(1)
	}
	root: Node
	if json.unmarshal(data, &root) != nil {
		fmt.eprintln("invalid CSG tree JSON")
		os.exit(1)
	}
	root.cframe = {0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1}
	solid, problem := evaluate(root)
	if problem != "" {
		fmt.eprintln(problem)
		os.exit(1)
	}
	if solid.obj == nil {
		fmt.eprintln("the union has no solid operands")
		os.exit(1)
	}
	if os.write_entire_file(os.args[2], solid.obj) != nil {
		fmt.eprintln("could not write", os.args[2])
		os.exit(1)
	}
	r := frame_from(solid.transform).rotation
	fmt.printf(
		"{{\"size\":[%v,%v,%v],\"rotation\":[%v,%v,%v,%v,%v,%v,%v,%v,%v]}}\n",
		solid.size.x,
		solid.size.y,
		solid.size.z,
		r[0, 0],
		r[0, 1],
		r[0, 2],
		r[1, 0],
		r[1, 1],
		r[1, 2],
		r[2, 0],
		r[2, 1],
		r[2, 2],
	)
}
