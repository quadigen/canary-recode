package services

import assetstore "../assetstore"
import audio "../audio"
import kineffi "../bindings"
import classes "../classes"
import profiling "../profiling"
import vm "../vm"

Profiler_Instance_Class_Stats :: struct {
	name:                                           string,
	tracked, live, destroyed, parented, unparented: u64,
}

Profiler_Unparented_Entry :: struct {
	name, class_name: string,
}

Profiler_Audio_Sound_Stats :: struct {
	name, source:             string,
	loaded, playing:          bool,
	pcm_sample_payload_bytes: u64,
}

Profiler_Audio_Asset_Stats :: struct {
	name, path: string,
	bytes:      u64,
}

Profiler_Asset_Stats :: struct {
	name, path, kind_name: string,
	bytes:                 u64,
}

Profiler_Animation_Object_Stats :: struct {
	name, source: string,
	clip_index:   i32,
}

Profiler_Animation_Track_Stats :: struct {
	name, animation:                      string,
	is_playing:                           bool,
	length, time_position, weight, speed: f32,
}

Profiler_Mesh_Stats :: struct {
	mesh:                                      ^kineffi.KineFilamentMesh,
	name, class_name:                          string,
	references:                                u64,
	vertex_count, index_count, triangle_count: u64,
	cpu_geometry_bytes:                        u64,
}

profiler_result_limit :: proc(L: ^vm.State, arg, fallback, ceiling: int) -> int {
	if vm.StackTop(L) < arg || vm.IsNil(L, arg) {
		return fallback
	}
	value := vm.ArgNumber(L, arg)
	if value != value {
		return fallback
	}
	return int(max(1.0, min(value, f64(ceiling))))
}

profiler_push_instance_stats :: proc(L: ^vm.State, registry: ^classes.Registry) {
	total_tracked, total_live, total_destroyed: u64
	total_parented, total_unparented: u64
	class_stats: [dynamic]Profiler_Instance_Class_Stats

	if registry != nil {
		for descriptor in registry.classes {
			if descriptor == nil || descriptor.info == nil || len(descriptor.instances) == 0 {
				continue
			}
			stats := Profiler_Instance_Class_Stats {
				name = descriptor.info.name,
			}
			for instance in descriptor.instances {
				if instance == nil {
					continue
				}
				stats.tracked += 1
				if instance.destroyed {
					stats.destroyed += 1
					continue
				}
				stats.live += 1
				if instance.parent != nil {
					stats.parented += 1
				} else if !classes.Is_A_Class(instance, &DataModel_Class) &&
				   !classes.Is_A_Class(instance, &Service_Class) {
					stats.unparented += 1
				}
			}
			if stats.tracked == 0 {
				continue
			}
			total_tracked += stats.tracked
			total_live += stats.live
			total_destroyed += stats.destroyed
			total_parented += stats.parented
			total_unparented += stats.unparented
			append(&class_stats, stats)
		}
	}
	defer delete(class_stats)

	vm.NewTable(L, 0, 8)
	profiler_push_number(L, "tracked", f64(total_tracked))
	profiler_push_number(L, "live", f64(total_live))
	profiler_push_number(L, "destroyed", f64(total_destroyed))
	profiler_push_number(L, "parented", f64(total_parented))
	profiler_push_number(L, "unparented", f64(total_unparented))
	vm.NewTable(L, 0, len(class_stats))
	for stats, i in class_stats {
		vm.NewTable(L, 0, 6)
		profiler_push_string(L, "name", stats.name)
		profiler_push_number(L, "tracked", f64(stats.tracked))
		profiler_push_number(L, "live", f64(stats.live))
		profiler_push_number(L, "destroyed", f64(stats.destroyed))
		profiler_push_number(L, "parented", f64(stats.parented))
		profiler_push_number(L, "unparented", f64(stats.unparented))
		vm.RawSetIndex(L, -2, i + 1)
	}
	vm.SetField(L, -2, "classes")
}

profiler_push_unparented_instances :: proc(L: ^vm.State, registry: ^classes.Registry, limit: int) {
	total: u64
	rows: [dynamic]Profiler_Unparented_Entry
	class_stats: [dynamic]Profiler_Instance_Class_Stats
	if registry != nil {
		for descriptor in registry.classes {
			if descriptor == nil || descriptor.info == nil || len(descriptor.instances) == 0 {
				continue
			}
			stats := Profiler_Instance_Class_Stats {
				name = descriptor.info.name,
			}
			for instance in descriptor.instances {
				if instance == nil ||
				   instance.destroyed ||
				   instance.parent != nil ||
				   classes.Is_A_Class(instance, &DataModel_Class) ||
				   classes.Is_A_Class(instance, &Service_Class) {
					continue
				}
				total += 1
				stats.unparented += 1
				if len(rows) < limit {
					append(
						&rows,
						Profiler_Unparented_Entry {
							name = instance.name,
							class_name = descriptor.info.name,
						},
					)
				}
			}
			if stats.unparented > 0 {
				append(&class_stats, stats)
			}
		}
	}
	defer delete(rows)
	defer delete(class_stats)

	vm.NewTable(L, 0, 4)
	profiler_push_number(L, "total", f64(total))
	profiler_push_number(L, "returned", f64(len(rows)))
	profiler_push_bool(L, "truncated", total > u64(len(rows)))
	vm.NewTable(L, 0, len(class_stats))
	for stats, i in class_stats {
		vm.NewTable(L, 0, 2)
		profiler_push_string(L, "name", stats.name)
		profiler_push_number(L, "count", f64(stats.unparented))
		vm.RawSetIndex(L, -2, i + 1)
	}
	vm.SetField(L, -2, "byClass")
	vm.NewTable(L, 0, len(rows))
	for entry, i in rows {
		vm.NewTable(L, 0, 2)
		profiler_push_string(L, "name", entry.name)
		profiler_push_string(L, "className", entry.class_name)
		vm.RawSetIndex(L, -2, i + 1)
	}
	vm.SetField(L, -2, "instances")
}

profiler_asset_kind_index :: proc(kind: assetstore.Asset_Kind) -> int {
	switch kind {
	case .Unknown:
		return 0
	case .Mesh:
		return 1
	case .Texture:
		return 2
	case .Audio:
		return 3
	case .Data:
		return 4
	case .Path_File:
		return 5
	case .Animation:
		return 6
	}
	return 0
}

profiler_push_asset_stats :: proc(L: ^vm.State) {
	ASSET_DETAIL_LIMIT :: 2048
	kind_names := [7]string {
		"Unknown",
		"Mesh",
		"Texture",
		"Audio",
		"Data",
		"Path_File",
		"Animation",
	}
	kind_counts: [7]u64
	kind_bytes: [7]u64
	total_bytes: u64
	rows: [dynamic]Profiler_Asset_Stats
	defer delete(rows)

	for index in 0 ..< assetstore.Count() {
		entry, found := assetstore.At(index)
		if !found || entry == nil {
			continue
		}
		kind := profiler_asset_kind_index(entry.kind)
		bytes := u64(len(entry.bytes))
		kind_counts[kind] += 1
		kind_bytes[kind] += bytes
		total_bytes += bytes
		if len(rows) < ASSET_DETAIL_LIMIT {
			name := entry.path
			if name == "" {
				name = entry.id
			}
			append(
				&rows,
				Profiler_Asset_Stats {
					name = name,
					path = entry.path,
					kind_name = kind_names[kind],
					bytes = bytes,
				},
			)
		}
	}

	vm.NewTable(L, 0, 7)
	profiler_push_number(L, "totalCount", f64(assetstore.Count()))
	profiler_push_number(L, "totalBytes", f64(total_bytes))
	profiler_push_number(L, "returned", f64(len(rows)))
	profiler_push_bool(L, "truncated", assetstore.Count() > len(rows))
	vm.NewTable(L, 0, 7)
	for index in 0 ..< 7 {
		vm.NewTable(L, 0, 3)
		profiler_push_string(L, "kind", kind_names[index])
		profiler_push_number(L, "count", f64(kind_counts[index]))
		profiler_push_number(L, "bytes", f64(kind_bytes[index]))
		vm.RawSetIndex(L, -2, index + 1)
	}
	vm.SetField(L, -2, "byKind")
	vm.NewTable(L, 0, len(rows))
	for row, i in rows {
		vm.NewTable(L, 0, 4)
		profiler_push_string(L, "name", row.name)
		profiler_push_string(L, "path", row.path)
		profiler_push_string(L, "kind", row.kind_name)
		profiler_push_number(L, "bytes", f64(row.bytes))
		vm.RawSetIndex(L, -2, i + 1)
	}
	vm.SetField(L, -2, "assets")
}

profiler_push_audio_stats :: proc(L: ^vm.State, registry: ^classes.Registry) {
	AUDIO_DETAIL_LIMIT :: 1024
	sounds, loaded_sounds, playing_sounds: u64
	loaded_pcm_sounds, loaded_file_sounds: u64
	editable_sounds: u64
	editable_sample_bytes, pcm_sample_payload_bytes: u64
	audio_asset_count, audio_asset_bytes: u64
	sound_rows: [dynamic]Profiler_Audio_Sound_Stats
	asset_rows: [dynamic]Profiler_Audio_Asset_Stats
	defer delete(sound_rows)
	defer delete(asset_rows)

	if registry != nil {
		for descriptor in registry.classes {
			if descriptor == nil || descriptor.info == nil {
				continue
			}
			switch descriptor.info.name {
			case "Sound":
				for object in descriptor.instances {
					if object == nil || object.destroyed {
						continue
					}
					sound := cast(^classes.Sound)object
					loaded := audio.is_loaded(&sound.sound)
					playing := loaded && audio.is_playing(&sound.sound)
					pcm_bytes: u64
					if loaded {
						loaded_sounds += 1
						if playing {
							playing_sounds += 1
						}
						if sound.sound.pcm_sample_bytes > 0 {
							loaded_pcm_sounds += 1
							pcm_bytes = sound.sound.pcm_sample_bytes
							pcm_sample_payload_bytes += pcm_bytes
						} else {
							loaded_file_sounds += 1
						}
					}
					sounds += 1
					if len(sound_rows) < AUDIO_DETAIL_LIMIT {
						source := sound.sound_path
						if source == "" {
							source = sound.content.uri
						}
						append(
							&sound_rows,
							Profiler_Audio_Sound_Stats {
								name = object.name,
								source = source,
								loaded = loaded,
								playing = playing,
								pcm_sample_payload_bytes = pcm_bytes,
							},
						)
					}
				}
			case "EditableSound":
				for object in descriptor.instances {
					if object == nil || object.destroyed {
						continue
					}
					editable := cast(^classes.EditableSound)object
					editable_sounds += 1
					editable_sample_bytes += u64(len(editable.samples)) * u64(size_of(f32))
				}
			}
		}
	}
	for index in 0 ..< assetstore.Count() {
		entry, found := assetstore.At(index)
		if !found || entry == nil || entry.kind != .Audio {
			continue
		}
		audio_asset_count += 1
		audio_asset_bytes += u64(len(entry.bytes))
		if len(asset_rows) < AUDIO_DETAIL_LIMIT {
			name := entry.path
			if name == "" {
				name = entry.id
			}
			append(
				&asset_rows,
				Profiler_Audio_Asset_Stats {
					name = name,
					path = entry.path,
					bytes = u64(len(entry.bytes)),
				},
			)
		}
	}

	vm.NewTable(L, 0, 15)
	profiler_push_number(L, "sounds", f64(sounds))
	profiler_push_number(L, "loadedSounds", f64(loaded_sounds))
	profiler_push_number(L, "playingSounds", f64(playing_sounds))
	profiler_push_number(L, "loadedPcmSounds", f64(loaded_pcm_sounds))
	profiler_push_number(L, "loadedFileSounds", f64(loaded_file_sounds))
	profiler_push_number(L, "editableSounds", f64(editable_sounds))
	profiler_push_number(L, "editableSampleBytes", f64(editable_sample_bytes))
	profiler_push_number(L, "pcmSamplePayloadBytes", f64(pcm_sample_payload_bytes))
	profiler_push_number(L, "audioAssetCount", f64(audio_asset_count))
	profiler_push_number(L, "audioAssetBytes", f64(audio_asset_bytes))
	profiler_push_number(L, "returnedSoundDetails", f64(len(sound_rows)))
	profiler_push_bool(L, "soundDetailsTruncated", sounds > u64(len(sound_rows)))
	profiler_push_number(L, "returnedAudioAssets", f64(len(asset_rows)))
	profiler_push_bool(L, "audioAssetsTruncated", audio_asset_count > u64(len(asset_rows)))
	profiler_push_bool(L, "fileDecoderMemoryMeasured", false)
	profiler_push_string(
		L,
		"fileDecoderMemoryNote",
		"miniaudio owns file-decoder allocations; this API does not expose their resident byte count",
	)

	vm.NewTable(L, 0, len(sound_rows))
	for row, i in sound_rows {
		vm.NewTable(L, 0, 5)
		profiler_push_string(L, "name", row.name)
		profiler_push_string(L, "source", row.source)
		profiler_push_bool(L, "isLoaded", row.loaded)
		profiler_push_bool(L, "isPlaying", row.playing)
		profiler_push_number(L, "pcmSamplePayloadBytes", f64(row.pcm_sample_payload_bytes))
		vm.RawSetIndex(L, -2, i + 1)
	}
	vm.SetField(L, -2, "soundDetails")

	vm.NewTable(L, 0, len(asset_rows))
	for row, i in asset_rows {
		vm.NewTable(L, 0, 3)
		profiler_push_string(L, "name", row.name)
		profiler_push_string(L, "path", row.path)
		profiler_push_number(L, "bytes", f64(row.bytes))
		vm.RawSetIndex(L, -2, i + 1)
	}
	vm.SetField(L, -2, "assets")
}

profiler_push_animation_stats :: proc(L: ^vm.State, registry: ^classes.Registry) {
	ANIMATION_DETAIL_LIMIT :: 1024
	animations, animators, tracks, playing_tracks: u64
	keyframe_sequences, keyframes, poses: u64
	animation_asset_count, animation_asset_bytes: u64
	native_animation_meshes, native_animation_clips, native_clip_cpu_bytes: u64
	native_meshes := make(map[^kineffi.KineFilamentMesh]bool)
	animation_rows: [dynamic]Profiler_Animation_Object_Stats
	track_rows: [dynamic]Profiler_Animation_Track_Stats
	asset_rows: [dynamic]Profiler_Asset_Stats
	defer delete(native_meshes)
	defer delete(animation_rows)
	defer delete(track_rows)
	defer delete(asset_rows)

	if registry != nil {
		for descriptor in registry.classes {
			if descriptor == nil || descriptor.info == nil {
				continue
			}
			for object in descriptor.instances {
				if object == nil || object.destroyed {
					continue
				}
				when ODIN_OS != .JS {
					mesh: ^kineffi.KineFilamentMesh
					if classes.Is_A_Class(object, &classes.MeshPart_Class) {
						part := cast(^classes.MeshPart)object
						mesh = part.native_mesh
					} else if classes.Is_A_Class(object, &classes.SpecialMesh_Class) {
						special := cast(^classes.SpecialMesh)object
						mesh = special.native_mesh
					}
					if mesh != nil {
						if _, found := native_meshes[mesh]; !found {
							native_meshes[mesh] = true
							clip_count := kineffi.Kine_Filament_GetMeshAnimationCount(mesh)
							if clip_count > 0 {
								native_animation_meshes += 1
								native_animation_clips += u64(clip_count)
							}
							native_clip_cpu_bytes +=
								kineffi.Kine_Filament_GetMeshCpuAnimationBufferBytes(mesh)
						}
					}
				}
				switch descriptor.info.name {
				case "Animation":
					animations += 1
					if len(animation_rows) < ANIMATION_DETAIL_LIMIT {
						anim := cast(^classes.Animation)object
						source := anim.animation_id
						if classes.Animation_Is_Live(registry, "KeyframeSequence", anim.sequence) {
							source = anim.sequence.name
						}
						if source == "" {
							source = anim.clip_name
						}
						append(
							&animation_rows,
							Profiler_Animation_Object_Stats {
								name = object.name,
								source = source,
								clip_index = anim.clip_index,
							},
						)
					}
				case "Animator":
					animators += 1
				case "AnimationTrack":
					tracks += 1
					track := cast(^classes.AnimationTrack)object
					state := classes.Animation_Track_Snapshot(track)
					if state.isPlaying != 0 {
						playing_tracks += 1
					}
					if len(track_rows) < ANIMATION_DETAIL_LIMIT {
						animation_name := ""
						if classes.Animation_Is_Live(registry, "Animation", track.animation) {
							anim := cast(^classes.Animation)track.animation
							animation_name = anim.clip_name
							if animation_name == "" {
								animation_name = anim.animation_id
							}
							if animation_name == "" {
								animation_name = track.animation.name
							}
						}
						append(
							&track_rows,
							Profiler_Animation_Track_Stats {
								name = object.name,
								animation = animation_name,
								is_playing = state.isPlaying != 0,
								length = state.length,
								time_position = state.timePosition,
								weight = state.weightCurrent,
								speed = state.speed,
							},
						)
					}
				case "KeyframeSequence":
					keyframe_sequences += 1
				case "Keyframe":
					keyframes += 1
				case "Pose":
					poses += 1
				}
			}
		}
	}
	for index in 0 ..< assetstore.Count() {
		entry, found := assetstore.At(index)
		if !found || entry == nil || entry.kind != .Animation {
			continue
		}
		animation_asset_count += 1
		bytes := u64(len(entry.bytes))
		animation_asset_bytes += bytes
		if len(asset_rows) < ANIMATION_DETAIL_LIMIT {
			name := entry.path
			if name == "" {
				name = entry.id
			}
			append(
				&asset_rows,
				Profiler_Asset_Stats {
					name = name,
					path = entry.path,
					kind_name = "Animation",
					bytes = bytes,
				},
			)
		}
	}

	vm.NewTable(L, 0, 21)
	profiler_push_number(L, "animations", f64(animations))
	profiler_push_number(L, "animators", f64(animators))
	profiler_push_number(L, "tracks", f64(tracks))
	profiler_push_number(L, "playingTracks", f64(playing_tracks))
	profiler_push_number(L, "keyframeSequences", f64(keyframe_sequences))
	profiler_push_number(L, "keyframes", f64(keyframes))
	profiler_push_number(L, "poses", f64(poses))
	profiler_push_number(L, "animationAssetCount", f64(animation_asset_count))
	profiler_push_number(L, "animationAssetBytes", f64(animation_asset_bytes))
	profiler_push_number(L, "nativeAnimationMeshes", f64(native_animation_meshes))
	profiler_push_number(L, "nativeAnimationClipCount", f64(native_animation_clips))
	profiler_push_number(L, "nativeClipCpuBufferBytes", f64(native_clip_cpu_bytes))
	when ODIN_OS != .JS {
		profiler_push_bool(L, "nativeClipCpuBufferBytesMeasured", true)
	} else {
		profiler_push_bool(L, "nativeClipCpuBufferBytesMeasured", false)
	}
	profiler_push_number(L, "returnedAnimations", f64(len(animation_rows)))
	profiler_push_bool(L, "animationsTruncated", animations > u64(len(animation_rows)))
	profiler_push_number(L, "returnedTracks", f64(len(track_rows)))
	profiler_push_bool(L, "tracksTruncated", tracks > u64(len(track_rows)))
	profiler_push_number(L, "returnedAnimationAssets", f64(len(asset_rows)))
	profiler_push_bool(L, "assetsTruncated", animation_asset_count > u64(len(asset_rows)))
	profiler_push_string(
		L,
		"nativeClipCpuBufferBytesScope",
		"KineMesh vector/string capacities; excludes allocator metadata and GPU-side animation state",
	)

	vm.NewTable(L, 0, len(animation_rows))
	for row, i in animation_rows {
		vm.NewTable(L, 0, 3)
		profiler_push_string(L, "name", row.name)
		profiler_push_string(L, "source", row.source)
		profiler_push_number(L, "clipIndex", f64(row.clip_index))
		vm.RawSetIndex(L, -2, i + 1)
	}
	vm.SetField(L, -2, "animationDetails")

	vm.NewTable(L, 0, len(track_rows))
	for row, i in track_rows {
		vm.NewTable(L, 0, 7)
		profiler_push_string(L, "name", row.name)
		profiler_push_string(L, "animation", row.animation)
		profiler_push_bool(L, "isPlaying", row.is_playing)
		profiler_push_number(L, "length", f64(row.length))
		profiler_push_number(L, "timePosition", f64(row.time_position))
		profiler_push_number(L, "weightCurrent", f64(row.weight))
		profiler_push_number(L, "speed", f64(row.speed))
		vm.RawSetIndex(L, -2, i + 1)
	}
	vm.SetField(L, -2, "trackDetails")

	vm.NewTable(L, 0, len(asset_rows))
	for row, i in asset_rows {
		vm.NewTable(L, 0, 4)
		profiler_push_string(L, "name", row.name)
		profiler_push_string(L, "path", row.path)
		profiler_push_string(L, "kind", row.kind_name)
		profiler_push_number(L, "bytes", f64(row.bytes))
		vm.RawSetIndex(L, -2, i + 1)
	}
	vm.SetField(L, -2, "assets")
}

profiler_mesh_add :: proc(
	rows: ^[dynamic]Profiler_Mesh_Stats,
	indices: ^map[^kineffi.KineFilamentMesh]int,
	mesh: ^kineffi.KineFilamentMesh,
	name, class_name: string,
) {
	if mesh == nil {
		return
	}
	if index, found := indices^[mesh]; found {
		rows^[index].references += 1
		return
	}
	stats := Profiler_Mesh_Stats {
			mesh       = mesh,
			name       = name,
			class_name = class_name,
			references = 1,
		}
	when ODIN_OS != .JS {
		stats.vertex_count = kineffi.Kine_Filament_GetMeshVertexCount(mesh)
		stats.index_count = kineffi.Kine_Filament_GetMeshIndexCount(mesh)
		stats.triangle_count = kineffi.Kine_Filament_GetMeshTriangleCount(mesh)
		stats.cpu_geometry_bytes = kineffi.Kine_Filament_GetMeshCpuGeometryBufferBytes(mesh)
	}
	indices^[mesh] = len(rows^)
	append(rows, stats)
}

profiler_push_mesh_stats :: proc(L: ^vm.State, registry: ^classes.Registry, limit: int) {
	rows: [dynamic]Profiler_Mesh_Stats
	indices := make(map[^kineffi.KineFilamentMesh]int)
	mesh_instances: u64
	defer {
		delete(rows)
		delete(indices)
	}

	if registry != nil {
		for descriptor in registry.classes {
			if descriptor == nil || descriptor.info == nil {
				continue
			}
			for object in descriptor.instances {
				if object == nil || object.destroyed {
					continue
				}
				if classes.Is_A_Class(object, &classes.MeshPart_Class) {
					mesh_instances += 1
					part := cast(^classes.MeshPart)object
					profiler_mesh_add(
						&rows,
						&indices,
						part.native_mesh,
						object.name,
						descriptor.info.name,
					)
				} else if classes.Is_A_Class(object, &classes.SpecialMesh_Class) {
					mesh_instances += 1
					special := cast(^classes.SpecialMesh)object
					profiler_mesh_add(
						&rows,
						&indices,
						special.native_mesh,
						object.name,
						descriptor.info.name,
					)
				}
			}
		}
	}

	total_vertices, total_indices, total_triangles, total_cpu_bytes: u64
	unique_vertices, unique_indices, unique_triangles: u64
	for stats in rows {
		unique_vertices += stats.vertex_count
		unique_indices += stats.index_count
		unique_triangles += stats.triangle_count
		total_vertices += stats.vertex_count * stats.references
		total_indices += stats.index_count * stats.references
		total_triangles += stats.triangle_count * stats.references
		total_cpu_bytes += stats.cpu_geometry_bytes
	}
	returned := min(len(rows), limit)

	vm.NewTable(L, 0, 13)
	profiler_push_number(L, "meshInstances", f64(mesh_instances))
	profiler_push_number(L, "loadedMeshReferences", f64(sum_mesh_references(rows[:])))
	profiler_push_number(L, "uniqueLoadedMeshes", f64(len(rows)))
	profiler_push_number(L, "vertexCount", f64(total_vertices))
	profiler_push_number(L, "indexCount", f64(total_indices))
	profiler_push_number(L, "triangleCount", f64(total_triangles))
	profiler_push_number(L, "uniqueVertexCount", f64(unique_vertices))
	profiler_push_number(L, "uniqueIndexCount", f64(unique_indices))
	profiler_push_number(L, "uniqueTriangleCount", f64(unique_triangles))
	profiler_push_number(L, "cpuGeometryBufferBytes", f64(total_cpu_bytes))
	profiler_push_number(L, "returned", f64(returned))
	profiler_push_bool(L, "truncated", len(rows) > returned)
	when ODIN_OS != .JS {
		profiler_push_bool(L, "nativeMeshMetricsAvailable", true)
	} else {
		profiler_push_bool(L, "nativeMeshMetricsAvailable", false)
	}
	vm.NewTable(L, 0, returned)
	for i in 0 ..< returned {
		stats := rows[i]
		vm.NewTable(L, 0, 8)
		profiler_push_string(L, "name", stats.name)
		profiler_push_string(L, "className", stats.class_name)
		profiler_push_number(L, "references", f64(stats.references))
		profiler_push_number(L, "vertexCount", f64(stats.vertex_count))
		profiler_push_number(L, "indexCount", f64(stats.index_count))
		profiler_push_number(L, "triangleCount", f64(stats.triangle_count))
		profiler_push_number(L, "cpuGeometryBufferBytes", f64(stats.cpu_geometry_bytes))
		vm.RawSetIndex(L, -2, i + 1)
	}
	vm.SetField(L, -2, "meshes")
}

sum_mesh_references :: proc(rows: []Profiler_Mesh_Stats) -> u64 {
	total: u64
	for stats in rows {
		total += stats.references
	}
	return total
}

profiler_push_memory_stats :: proc(L: ^vm.State, registry: ^classes.Registry) {
	vm.NewTable(L, 0, 7)
	profiler_push_number(L, "luauHeapBytes", f64(profiling.heap_bytes(L)))
	profiler_push_instance_stats(L, registry)
	vm.SetField(L, -2, "instances")
	profiler_push_asset_stats(L)
	vm.SetField(L, -2, "assetStore")
	profiler_push_audio_stats(L, registry)
	vm.SetField(L, -2, "audio")
	profiler_push_animation_stats(L, registry)
	vm.SetField(L, -2, "animation")
	profiler_push_mesh_stats(L, registry, 32)
	vm.SetField(L, -2, "meshes")
	vm.NewTable(L, 0, 3)
	when ODIN_OS != .JS {
		texture_stats: [4]u64
		kineffi.Kine_Filament_ComputeTextureStats(&texture_stats[0])
		profiler_push_number(L, "dispatches", f64(texture_stats[0]))
		profiler_push_number(L, "bytes", f64(texture_stats[1]))
		profiler_push_bool(L, "available", true)
	} else {
		profiler_push_number(L, "dispatches", 0)
		profiler_push_number(L, "bytes", 0)
		profiler_push_bool(L, "available", false)
	}
	vm.SetField(L, -2, "computeTextures")
}
