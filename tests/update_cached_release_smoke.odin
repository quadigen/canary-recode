package main

import "core:fmt"
import "core:strings"

import services "../src/engine/services"

main :: proc() {
	service := services.UpdateService{}
	service.cached_valid = true
	service.cached.available = true
	service.cached.latest_tag = strings.clone("v1.19.5-dev.0000000121")
	service.cached.asset_url = strings.clone(
		"https://github.com/quadigen/canary-recode/releases/download/v1.19.5-dev.0000000121/kinemium-linux-x86_64.zip",
	)
	service.cached.asset_digest = strings.clone(
		"sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",
	)
	service.cached.asset_size = 165045254

	snapshot := services.update_service_snapshot_release(&service)
	assert(snapshot.available)
	assert(snapshot.latest_tag == service.cached.latest_tag)
	assert(snapshot.asset_url == service.cached.asset_url)
	assert(snapshot.asset_digest == service.cached.asset_digest)
	assert(snapshot.asset_size == service.cached.asset_size)

	services.update_report_destroy(&service.cached)
	assert(snapshot.available)
	assert(strings.has_prefix(snapshot.asset_url, "https://github.com/quadigen/"))
	services.update_report_destroy(&snapshot)

	fmt.println("UPDATE_CACHED_RELEASE_SMOKE_PASSED")
}
