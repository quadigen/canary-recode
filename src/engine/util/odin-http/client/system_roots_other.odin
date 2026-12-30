#+build !windows
#+build !darwin
package client

import "core:os"
import "core:strings"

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

@(private = "file", rodata)
ANDROID_CA_DIRECTORIES := [?]string {
	"/apex/com.android.conscrypt/cacerts",
	"/system/etc/security/cacerts",
}

@(private = "file")
load_android_roots :: proc(ctx: ^openssl.SSL_CTX) -> bool {
	for directory in ANDROID_CA_DIRECTORIES {
		entries, err := os.read_all_directory_by_path(directory, context.temp_allocator)
		if err != nil {continue}
		loaded := 0
		for entry in entries {
			path := strings.clone_to_cstring(entry.fullpath, context.temp_allocator)
			if openssl.SSL_CTX_load_verify_locations(ctx, path, nil) == 1 {loaded += 1}
		}
		openssl.ERR_clear_error()
		if loaded > 0 {return true}
	}
	return false
}

load_system_roots :: proc(ctx: ^openssl.SSL_CTX) -> bool {
	for name in ([?]string{"SSL_CERT_FILE", "SSL_CERT_DIR"}) {
		if value, _ := os.lookup_env(name, context.temp_allocator); value != "" {return true}
	}
	when #config(KINE_ANDROID, false) {
		return load_android_roots(ctx)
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
