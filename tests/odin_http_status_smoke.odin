package main

import http "../src/engine/util/odin-http"

expect :: proc(condition: bool, message: string) {
	if !condition {panic(message)}
}

main :: proc() {
	status, ok := http.status_from_string("200 OK")
	expect(ok && int(status) == 200, "standard status should parse")

	status, ok = http.status_from_string("530 <none>")
	expect(ok, "unregistered HTTP status should parse")
	expect(int(status) == 530, "unregistered status code should be preserved")
	expect(http.status_valid(status), "unregistered status should be valid")
	expect(http.status_is_server_error(status), "530 should remain a server error")
	expect(
		http.status_string(status) == "530 Unknown Status",
		"unknown status should have a safe display string",
	)

	status, ok = http.status_from_string("599 Extension")
	expect(ok && int(status) == 599, "highest three-digit status should parse")

	_, ok = http.status_from_string("700 Extension")
	expect(!ok, "status codes above 599 should be rejected")

	_, ok = http.status_from_string("5x0 Bad")
	expect(!ok, "non-numeric status codes should be rejected")
}
