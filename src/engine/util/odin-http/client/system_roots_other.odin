#+build !windows
#+build !darwin
package client

import "../openssl"

PEER_VERIFY_MODE :: openssl.SSL_VERIFY_PEER

load_system_roots :: proc(ctx: ^openssl.SSL_CTX) -> bool {
	return true
}

verify_peer_with_platform :: proc(ssl: ^openssl.SSL, hostname: string) -> bool {
	return false
}
