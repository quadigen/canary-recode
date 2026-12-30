package main

import engine_runtime "../src/engine/runtime"
import services "../src/engine/services"
import vm "../src/engine/vm"
import "core:fmt"
import "core:os"

main :: proc() {
	state := vm.New()
	env: engine_runtime.Environment
	engine_runtime.Environment_Init(&env, &state, nil, .Client)
	assert(services.Ensure_Service(&env.services, "Terrain") != nil)
	service := cast(^services.ReplicatorService)services.Ensure_Service(
		&env.services,
		"ReplicatorService",
	)
	server: services.Replication_Transport_Peer
	service.mode = .Client
	service.remote = &server
	service.handshake_complete = true
	service.terrain_header_seen = true

	// A batch whose material doesn't exist: the client freed the cells twice and crashed.
	packet: [dynamic]u8
	append(&packet, 'K', 'R', 'P', u8(services.Replication_Minimum_Framing_Version))
	append(&packet, services.Replication_Kind_Terrain, services.Replication_Terrain_Subtype_Batch)
	services.replication_put_u32(&packet, 4)
	for _ in 0 ..< 4 {
		for _ in 0 ..< 3 {services.replication_put_u32(&packet, 1)}
		append(&packet, 255, 0, 0, 0, 0, 0)
	}
	for i in 1 ..= 200 {
		services.replication_receive(service, state.L, &server, packet[:])
		assert(service.terrain_rejections == type_of(service.terrain_rejections)(i))
	}
	service.remote = nil
	fmt.println("REPLICATION_BAD_TERRAIN_SMOKE_PASSED")
	os.exit(0)
}
