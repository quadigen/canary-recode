package main

import "core:fmt"
import "core:strings"

import globals "../src/engine/global"
import services "../src/engine/services"

main :: proc() {
	body, status, ok := services.update_curl_get_release(globals.RUNTIME_UPDATE_URL)
	defer delete(body)
	assert(ok && status == 200, "system HTTPS release metadata fetch failed")
	assert(strings.contains(body, "tag_name"))
	assert(strings.contains(body, "assets"))
	fmt.println("UPDATE_CURL_RELEASE_FETCH_PASSED")

	invalid_url := "https://github.com/quadigen/canary-recode/releases/download/v0.0.0/does-not-exist.zip"
	data, downloaded := services.update_curl_download_release(invalid_url, nil)
	defer delete(data)
	assert(!downloaded, "nonexistent release must not be downloaded")
	fmt.println("UPDATE_CURL_FAILED_DOWNLOAD_PASSED")
}
