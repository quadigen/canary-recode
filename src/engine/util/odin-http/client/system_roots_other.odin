#+build !windows
package client

import "../openssl"

load_system_roots :: proc(ctx: ^openssl.SSL_CTX) -> bool {
	return true
}
