#+build !windows
#+build !darwin
package client

import "core:os"

import "../openssl"

PEER_VERIFY_MODE :: openssl.SSL_VERIFY_PEER

// Where the distributions keep their CA bundle.
@(private = "file", rodata)
CA_BUNDLES := [?]cstring {
	"/etc/ssl/certs/ca-certificates.crt", // Debian, Ubuntu, Arch, Gentoo, NixOS
	"/etc/pki/ca-trust/extracted/pem/tls-ca-bundle.pem", // Fedora, RHEL
	"/etc/pki/tls/certs/ca-bundle.crt", // older Fedora, RHEL
	"/etc/ssl/ca-bundle.pem", // openSUSE
	"/var/lib/ca-certificates/ca-bundle.pem", // openSUSE
	"/etc/ssl/cert.pem", // Alpine, FreeBSD
	"/usr/local/share/certs/ca-root-nss.crt", // FreeBSD
}

load_system_roots :: proc(ctx: ^openssl.SSL_CTX) -> bool {
	for name in ([?]string{"SSL_CERT_FILE", "SSL_CERT_DIR"}) {
		if value, _ := os.lookup_env(name, context.temp_allocator); value != "" {return true}
	}
	for bundle in CA_BUNDLES {
		if !os.exists(string(bundle)) {continue}
		if openssl.SSL_CTX_load_verify_locations(ctx, bundle, nil) == 1 {break}
	}
	openssl.ERR_clear_error()
	return true
}

verify_peer_with_platform :: proc(ssl: ^openssl.SSL, hostname: string) -> bool {
	return false
}
