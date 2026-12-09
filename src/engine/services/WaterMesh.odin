package services

import "../assetstore"
import k "../bindings"
import classes "../classes"
import dt "../datatypes"
import "core:fmt"
import "core:math"

water_mesh_revision: u64

water_load_compartment_mesh :: proc(compartment: ^classes.WaterCompartment) -> bool {
	if compartment.mesh_id == "" {return true}
	if compartment.mesh_attempted {return len(compartment.mesh_voxels) > 0}
	if id, embedded := assetstore.Parse_Uri(compartment.mesh_id); embedded {
		if _, available := assetstore.Find(id); !available {return false}
	}
	compartment.mesh_attempted = true
	vertices, indices, loaded := physics_load_mesh_asset(
		compartment.mesh_id,
		compartment.mesh_index,
		"Water compartment mesh",
	)
	defer delete(vertices)
	defer delete(indices)
	if loaded {
		compartment.mesh_voxels, compartment.mesh_fill = water_voxelize_mesh(vertices, indices[:])
	}
	if len(compartment.mesh_voxels) == 0 {
		fmt.eprintfln(
			"WaterCompartment %s needs a closed mesh with a nonzero interior: %s",
			compartment.name,
			compartment.mesh_id,
		)
		return false
	}
	water_mesh_revision += 1
	compartment.mesh_revision = water_mesh_revision
	return true
}

// Walk the local voxel grid along a vertical world ray to find its next solid span.
water_mesh_interval :: proc(
	compartment: Water_Compartment,
	x, z, bottom, top: f64,
) -> (
	low, high: f64,
	found: bool,
) {
	R :: k.KINE_WATER_MESH_RESOLUTION
	half, inverse := compartment.half, compartment.inverse
	origin := dt.CFrame_Mul_Vector3(inverse, {x, bottom, z})
	grid_scale := [3]f64{R / (2 * half.x), R / (2 * half.y), R / (2 * half.z)}
	position := [3]f64{origin.x + half.x, origin.y + half.y, origin.z + half.z} * grid_scale
	direction := [3]f64{inverse.r01, inverse.r11, inverse.r21} * grid_scale
	cell, step: [3]int
	boundary, stride: [3]f64
	for axis in 0 ..< 3 {
		p, d := position[axis], direction[axis]
		if abs(d) < 1e-12 {
			cell[axis] = clamp(int(math.floor(p)), 0, R - 1)
			boundary[axis] = math.inf_f64(1)
			continue
		}
		step[axis] = d > 0 ? 1 : -1
		cell[axis] = clamp(int(math.floor(p + f64(step[axis]) * 1e-8)), 0, R - 1)
		edge := f64(cell[axis] + (d > 0 ? 1 : 0))
		boundary[axis] = max((edge - p) / d, 0)
		stride[axis] = abs(1 / d)
	}
	length := top - bottom
	start: f64
	solid := false
	t: f64
	for t < length {
		next := min(boundary[0], boundary[1], boundary[2], length)
		if next > t {
			occupied := compartment.voxels[cell[0] + R * (cell[1] + R * cell[2])] != 0
			if occupied && !solid {start = t; solid = true}
			if !occupied && solid {return bottom + start, bottom + t, true}
		}
		t = next
		for axis in 0 ..< 3 {
			if boundary[axis] <= t {
				cell[axis] += step[axis]
				boundary[axis] += stride[axis]
				if cell[axis] < 0 || cell[axis] >= R {
					return bottom + start, bottom + t, solid
				}
			}
		}
	}
	return bottom + start, top, solid
}

water_voxelize_mesh :: proc(vertices: []k.JPH_Vec3, indices: []u32) -> (voxels: []u8, fill: f64) {
	if len(vertices) < 4 || len(indices) < 12 || len(indices) % 3 != 0 {return}
	first := vertices[0]
	low := [3]f64{f64(first.x), f64(first.y), f64(first.z)}
	high := low
	for vertex in vertices {
		coords := [3]f64{f64(vertex.x), f64(vertex.y), f64(vertex.z)}
		for axis in 0 ..< 3 {
			if !physics_finite_f64(coords[axis]) {return}
			low[axis] = min(low[axis], coords[axis])
			high[axis] = max(high[axis], coords[axis])
		}
	}
	size := high - low
	if size[0] <= 0 || size[1] <= 0 || size[2] <= 0 {return}

	// Imported materials, normals, and UV seams may duplicate coincident vertices.
	welded := make(map[[3]i32]u32)
	defer delete(welded)
	normalized := make([][3]f64, len(vertices))
	defer delete(normalized)
	vertex_ids := make([]u32, len(vertices))
	defer delete(vertex_ids)
	for vertex, i in vertices {
		point := ([3]f64{f64(vertex.x), f64(vertex.y), f64(vertex.z)} - low) / size
		normalized[i] = point
		key := [3]i32 {
			i32(math.round(point[0] * 1e6)),
			i32(math.round(point[1] * 1e6)),
			i32(math.round(point[2] * 1e6)),
		}
		id, found := welded[key]
		if !found {
			id = u32(len(welded))
			welded[key] = id
		}
		vertex_ids[i] = id
	}

	edges := make(map[[2]u32]u8)
	defer delete(edges)
	for face := 0; face < len(indices); face += 3 {
		face_ids: [3]u32
		for corner in 0 ..< 3 {
			vertex := indices[face + corner]
			if u64(vertex) >= u64(len(vertices)) {return}
			face_ids[corner] = vertex_ids[vertex]
		}
		if face_ids[0] == face_ids[1] ||
		   face_ids[0] == face_ids[2] ||
		   face_ids[1] == face_ids[2] {continue}
		for corner in 0 ..< 3 {
			a, b := face_ids[corner], face_ids[(corner + 1) % 3]
			edge := [2]u32{min(a, b), max(a, b)}
			count := edges[edge]
			if count == 2 {return}
			edges[edge] = count + 1
		}
	}
	for _, count in edges {if count != 2 {return}}

	R :: k.KINE_WATER_MESH_RESOLUTION
	grid := make([]u8, R * R * R)
	for face := 0; face < len(indices); face += 3 {
		a, b, c :=
			normalized[indices[face]], normalized[indices[face + 1]], normalized[indices[face + 2]]
		ab, ac := b - a, c - a
		det := ab[1] * ac[2] - ab[2] * ac[1]
		if abs(det) < 1e-12 {continue}
		min_y := clamp(int(math.floor(min(a[1], b[1], c[1]) * R)), 0, R - 1)
		max_y := clamp(int(math.floor(max(a[1], b[1], c[1]) * R)), 0, R - 1)
		min_z := clamp(int(math.floor(min(a[2], b[2], c[2]) * R)), 0, R - 1)
		max_z := clamp(int(math.floor(max(a[2], b[2], c[2]) * R)), 0, R - 1)
		for z in min_z ..= max_z {
			for y in min_y ..= max_y {
				// Offset the column slightly to avoid hitting shared triangle edges twice.
				dy, dz := (f64(y) + 0.500013) / R - a[1], (f64(z) + 0.500029) / R - a[2]
				u := (dy * ac[2] - dz * ac[1]) / det
				v := (ab[1] * dz - ab[2] * dy) / det
				if u < 0 || v < 0 || u + v > 1 {continue}
				x := clamp(int(math.ceil((a[0] + u * ab[0] + v * ac[0]) * R - 0.5)), 0, R)
				if x < R {grid[x + R * (y + R * z)] ~= 255}
			}
		}
	}
	occupied := 0
	for row in 0 ..< R * R {
		inside: u8
		for x in 0 ..< R {
			i := row * R + x
			inside ~= grid[i]
			grid[i] = inside
			if inside != 0 {occupied += 1}
		}
	}
	if occupied == 0 {
		delete(grid)
		return
	}
	return grid, f64(occupied) / (R * R * R)
}
