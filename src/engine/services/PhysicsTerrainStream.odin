package services

import kineffi "../bindings"
import datatypes "../datatypes"
import tracy "../util/odin-tracy"
import "core:math"
import "core:slice"
import "core:thread"

PHYSICS_TERRAIN_JOB_CHUNKS :: 16
PHYSICS_TERRAIN_FRAME_CHUNKS :: PHYSICS_TERRAIN_JOB_CHUNKS when TERRAIN_STREAM_THREADS else 2
PHYSICS_TERRAIN_SCAN_TICKS :: 8

Physics_Terrain_Job :: struct {
	worker:    ^thread.Thread,
	snapshot:  Terrain,
	keys:      [PHYSICS_TERRAIN_JOB_CHUNKS]Terrain_Chunk_Key,
	shapes:    [PHYSICS_TERRAIN_JOB_CHUNKS]kineffi.JPH_ShapeRef,
	triangles: [PHYSICS_TERRAIN_JOB_CHUNKS]int,
	count:     int,
}

Physics_Terrain_Candidate :: struct {
	key:      Terrain_Chunk_Key,
	distance: f64,
}

physics_terrain_job_run :: proc(t: ^thread.Thread) {
	when tracy.TRACY_ENABLE {
		context.allocator = tracy.DefaultContext().allocator
	}
	tracy.ZoneNC("Terrain Collision Worker", 0xC678DD)
	physics_terrain_job_build(cast(^Physics_Terrain_Job)t.data)
}

physics_terrain_job_build :: proc(job: ^Physics_Terrain_Job) {
	for key, index in job.keys[:job.count] {
		job.shapes[index], job.triangles[index] = physics_build_chunk_shape(&job.snapshot, key)
	}
}

physics_poll_terrain_job :: proc(service: ^Physics, terrain: ^Terrain) {
	job := service.terrain_job
	if job.worker != nil && !thread.is_done(job.worker) {return}
	for key, index in job.keys[:job.count] {
		if key not_in terrain.chunks {continue}
		physics_replace_chunk_body(service, terrain, key, job.shapes[index], job.triangles[index])
		job.shapes[index] = nil
	}
	physics_release_terrain_job(service)
}

physics_release_terrain_job :: proc(service: ^Physics) {
	job := service.terrain_job
	if job == nil {return}
	if job.worker != nil {
		thread.join(job.worker)
		thread.destroy(job.worker)
	}
	for shape in job.shapes[:job.count] {
		if shape != nil {kineffi.JPH_Shape_Destroy(shape)}
	}
	terrain_release_snapshot(&job.snapshot)
	free(job)
	service.terrain_job = nil
}

physics_sync_streamed_terrain :: proc(service: ^Physics, terrain: ^Terrain) {
	stream := terrain.stream
	service.terrain_ticks += 1
	if service.terrain_version == terrain.geometry_version &&
	   service.terrain_ticks % PHYSICS_TERRAIN_SCAN_TICKS != 0 {return}

	radius := stream.config.collision_radius
	span := f64(TERRAIN_CHUNK_SIZE) * f64(terrain.voxel_size)
	stale: [dynamic]Terrain_Chunk_Key
	defer delete(stale)
	for key in service.terrain_bodies {
		chunk := terrain.chunks[key]
		if chunk == nil {
			append(&stale, key)
		} else if terrain_stream_chunk_distance(terrain, key) > radius + span {
			chunk.collision_dirty = true
			append(&stale, key)
		}
	}
	for key in stale {physics_destroy_terrain_chunk_body(service, key)}

	candidates: [dynamic]Physics_Terrain_Candidate
	defer delete(candidates)
	for focus in stream.focuses {
		low := [3]int {
			int(math.floor((focus.x - radius) / span)),
			int(math.floor((focus.y - radius) / span)),
			int(math.floor((focus.z - radius) / span)),
		}
		high := [3]int {
			int(math.floor((focus.x + radius) / span)),
			int(math.floor((focus.y + radius) / span)),
			int(math.floor((focus.z + radius) / span)),
		}
		for cx in low.x ..= high.x {
			for cz in low.z ..= high.z {
				region := stream.regions[terrain_stream_region_of(cx, cz)]
				if region == nil || !region.populated {continue}
				for cy in low.y ..= high.y {
					key := Terrain_Chunk_Key{cx, cy, cz}
					chunk := terrain.chunks[key]
					if chunk == nil || !chunk.collision_dirty {continue}
					distance := terrain_stream_chunk_distance(terrain, key)
					if distance > radius {continue}
					if distance <= 0 {
						chunk.collision_dirty = false
						physics_rebuild_chunk_body(service, terrain, key)
						continue
					}
					append(&candidates, Physics_Terrain_Candidate{key, distance})
				}
			}
		}
	}
	service.terrain_valid = len(service.terrain_bodies) > 0
	if len(candidates) == 0 {
		service.terrain_version = terrain.geometry_version
		return
	}
	if service.terrain_job != nil {return}
	slice.sort_by(candidates[:], proc(a, b: Physics_Terrain_Candidate) -> bool {
		return a.distance < b.distance
	})

	job := new(Physics_Terrain_Job)
	job.snapshot.voxel_size = terrain.voxel_size
	job.snapshot.iso_level = terrain.iso_level
	job.snapshot.flat_shading = terrain.flat_shading
	job.snapshot.chunks = make(map[Terrain_Chunk_Key]^Terrain_Chunk)
	for candidate in candidates {
		if job.count == PHYSICS_TERRAIN_FRAME_CHUNKS {break}
		chunk := terrain.chunks[candidate.key]
		if !chunk.collision_dirty {continue}
		chunk.collision_dirty = false
		terrain_snapshot_neighborhood(terrain, &job.snapshot, candidate.key)
		job.keys[job.count] = candidate.key
		job.count += 1
	}
	service.terrain_job = job
	job.worker = thread.create(physics_terrain_job_run) if TERRAIN_STREAM_THREADS else nil
	if job.worker == nil {
		physics_terrain_job_build(job)
		return
	}
	job.worker.data = job
	thread.start(job.worker)
}
