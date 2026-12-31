package main

import assetstore "../src/engine/assetstore"
import k "../src/engine/bindings"
import classes "../src/engine/classes"
import services "../src/engine/services"
import "core:fmt"
import "core:os"
import "core:strings"
import "core:time"

multi_object_obj :: proc() -> string {
	builder: strings.Builder
	strings.builder_init(&builder)
	defer strings.builder_destroy(&builder)
	names := []string{"CubeA", "CubeB", "CubeC"}
	offsets := []f32{0, 10, 20}
	vertex_base := 1
	for name, i in names {
		offset := offsets[i]
		fmt.sbprintf(&builder, "o %s\n", name)
		fmt.sbprintf(
			&builder,
			"v %f 0 0\nv %f 1 0\nv %f 1 1\nv %f 0 1\n",
			offset,
			offset + 1,
			offset + 1,
			offset,
		)
		fmt.sbprintf(
			&builder,
			"f %d %d %d %d\n",
			vertex_base,
			vertex_base + 1,
			vertex_base + 2,
			vertex_base + 3,
		)
		vertex_base += 4
	}
	return strings.clone(strings.to_string(builder))
}

new_bundle_meshpart :: proc(path: string, index: u32) -> ^classes.MeshPart {
	mesh := new(classes.MeshPart)
	mesh^ = classes.MeshPart_Init()
	mesh.mesh_id = strings.clone(path)
	mesh.mesh_index = index
	return mesh
}

free_bundle_meshpart :: proc(mesh: ^classes.MeshPart) {
	if mesh == nil {return}
	classes.MeshPart_Release_Native_Mesh(mesh)
	delete(mesh.mesh_id)
	delete(mesh.native_mesh_id)
	delete(mesh.texture_id)
	delete(mesh.collision_group)
	free(mesh)
}

mesh_bounds_center :: proc(mesh: ^k.KineFilamentMesh) -> (f32, f32, f32) {
	center: [3]f32
	half: [3]f32
	assert(k.Kine_Filament_GetMeshBounds(mesh, &center[0], &half[0]))
	return center[0], center[1], center[2]
}

main :: proc() {
	ctx := k.Kine_Filament_Create(320, 240)
	assert(ctx != nil, "headless Filament context creation failed")
	defer k.Kine_Filament_Destroy(ctx)

	temp_dir, temp_err := os.make_directory_temp("", "kinemium-mesh-bundle-*", context.allocator)
	assert(temp_err == nil)
	defer {
		_ = os.remove_all(temp_dir)
		delete(temp_dir)
	}
	path, join_err := os.join_path([]string{temp_dir, "multi.obj"}, context.allocator)
	assert(join_err == nil)
	defer delete(path)

	obj_text := multi_object_obj()
	defer delete(obj_text)
	assert(os.write_entire_file(path, transmute([]u8)obj_text) == nil)

	c_path := strings.clone_to_cstring(path)
	list := k.Kine_Filament_ListMeshes(c_path)
	assert(list != nil, "ListMeshes failed for multi-object OBJ")
	assert(k.Kine_Filament_GetMeshListCount(list) == 3, "expected 3 listed objects")
	assert(string(k.Kine_Filament_GetMeshListName(list, 1)) == "CubeA")
	assert(string(k.Kine_Filament_GetMeshListName(list, 2)) == "CubeB")
	assert(string(k.Kine_Filament_GetMeshListName(list, 3)) == "CubeC")
	k.Kine_Filament_DestroyMeshList(list)

	merged_start := time.tick_now()
	merged := k.Kine_Filament_CreateMeshFromPathIndexed(ctx, c_path, 0)
	merged_elapsed := time.tick_since(merged_start)
	assert(merged != nil, "merged multi-object load failed")
	merged_tris := k.Kine_Filament_GetMeshTriangleCount(merged)
	assert(merged_tris == 6, "merged mesh must contain all 3 quads")
	k.Kine_Filament_DestroyMesh(ctx, merged)

	bundle_start := time.tick_now()
	bundle := k.Kine_Filament_CreateMeshBundleFromPath(ctx, c_path)
	bundle_elapsed := time.tick_since(bundle_start)
	delete(c_path)
	assert(bundle != nil, "bundle load failed for multi-object OBJ")
	assert(k.Kine_Filament_GetMeshBundleCount(bundle) == 3, "bundle must hold 3 meshes")
	assert(!k.Kine_Filament_MeshBundleIsEmpty(bundle))

	second := k.Kine_Filament_TakeMeshBundleMesh(ctx, bundle, 2)
	assert(second != nil, "taking bundle mesh 2 failed")
	assert(k.Kine_Filament_GetMeshTriangleCount(second) == 2, "each object is one quad")
	center_x, _, _ := mesh_bounds_center(second)
	assert(abs(center_x - 10.5) < 0.01, "bundle mesh 2 must be CubeB")

	assert(k.Kine_Filament_TakeMeshBundleMesh(ctx, bundle, 2) == nil, "slots take once")
	assert(!k.Kine_Filament_MeshBundleIsEmpty(bundle))
	k.Kine_Filament_DestroyMeshBundle(ctx, bundle)
	k.Kine_Filament_DestroyMesh(ctx, second)
	fmt.printf(
		"merged load %.3f ms, bundle load %.3f ms\n",
		f64(merged_elapsed) / f64(time.Millisecond),
		f64(bundle_elapsed) / f64(time.Millisecond),
	)

	part_a := new_bundle_meshpart(path, 1)
	part_b := new_bundle_meshpart(path, 2)
	part_c := new_bundle_meshpart(path, 3)
	part_b_again := new_bundle_meshpart(path, 2)

	parts_start := time.tick_now()
	handle_a := services.workspace_meshpart_mesh(part_a, ctx)
	handle_b := services.workspace_meshpart_mesh(part_b, ctx)
	handle_c := services.workspace_meshpart_mesh(part_c, ctx)
	parts_elapsed := time.tick_since(parts_start)
	assert(
		handle_a != nil && handle_b != nil && handle_c != nil,
		"per-object MeshPart load failed",
	)
	assert(handle_a != handle_b && handle_b != handle_c && handle_a != handle_c)
	assert(classes.Shared_Mesh_Bundle_Cache_Count() == 0, "drained bundle must be evicted")

	again_handle := services.workspace_meshpart_mesh(part_b_again, ctx)
	assert(again_handle == handle_b, "second MeshPart for same object must share the mesh")
	assert(classes.Shared_Mesh_Cache_References(handle_b) == 2)

	ax, _, _ := mesh_bounds_center(handle_a)
	bx, _, _ := mesh_bounds_center(handle_b)
	cx, _, _ := mesh_bounds_center(handle_c)
	assert(abs(ax - 0.5) < 0.01 && abs(bx - 10.5) < 0.01 && abs(cx - 20.5) < 0.01)
	fmt.printf(
		"3 per-object MeshParts loaded in %.3f ms\n",
		f64(parts_elapsed) / f64(time.Millisecond),
	)

	invalid := new_bundle_meshpart(path, 9)
	assert(services.workspace_meshpart_mesh(invalid, ctx) == nil, "out-of-range index must fail")
	delete(invalid.mesh_id)
	invalid.mesh_id = strings.clone(path)
	invalid.mesh_index = 1
	assert(services.workspace_meshpart_mesh(invalid, ctx) == handle_a)

	raw := transmute([]u8)obj_text
	asset_id := assetstore.Register(raw, path, .Mesh)
	assert(asset_id != "")
	asset_uri := assetstore.Make_Uri(asset_id)
	embedded := new_bundle_meshpart(asset_uri, 3)
	defer delete(asset_uri)
	defer delete(asset_id)
	embedded_handle := services.workspace_meshpart_mesh(embedded, ctx)
	assert(embedded_handle != nil && embedded_handle != handle_c, "embedded bundle load failed")

	empty_gltf := `{"asset":{"version":"2.0"},"scene":0,"scenes":[{"nodes":[0]}],"nodes":[{"name":"Empty"}]}`
	empty_id := assetstore.Register(transmute([]u8)empty_gltf, "empty.glb", .Mesh)
	defer delete(empty_id)
	empty_uri := assetstore.Make_Uri(empty_id)
	defer delete(empty_uri)
	for index in u32(0) ..= 1 {
		empty := new_bundle_meshpart(empty_uri, index)
		assert(services.workspace_meshpart_mesh(empty, ctx) == nil)
		serial := empty.native_mesh_serial
		for _ in 0 ..< 100 {assert(services.workspace_meshpart_mesh(empty, ctx) == nil)}
		assert(empty.native_mesh_serial == serial, "a failed mesh must not load again every frame")
		delete(empty.mesh_id)
		empty.mesh_id = strings.clone(path)
		empty.mesh_index = 1
		assert(services.workspace_meshpart_mesh(empty, ctx) == handle_a)
		free_bundle_meshpart(empty)
	}

	late_path, late_err := os.join_path([]string{temp_dir, "late.obj"}, context.allocator)
	assert(late_err == nil)
	defer delete(late_path)
	late := new_bundle_meshpart(late_path, 0)
	assert(services.workspace_meshpart_mesh(late, ctx) == nil)
	assert(os.write_entire_file(late_path, transmute([]u8)obj_text) == nil)
	classes.Mesh_Watch_Poll(true)
	classes.Mesh_Watch_Poll(true)
	assert(services.workspace_meshpart_mesh(late, ctx) != nil, "a repaired file must load")
	free_bundle_meshpart(late)

	free_bundle_meshpart(part_a)
	free_bundle_meshpart(part_b)
	free_bundle_meshpart(part_c)
	free_bundle_meshpart(part_b_again)
	free_bundle_meshpart(invalid)
	free_bundle_meshpart(embedded)
	assert(classes.Shared_Mesh_Cache_Entry_Count() == 0, "shared mesh cache must drain")
	fmt.println("MESH_BUNDLE_SMOKE_PASSED")
}
