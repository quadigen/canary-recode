#+build windows
package client

import "core:c"
import "core:sync"
import win "core:sys/windows"

import "../openssl"

system_roots: [dynamic]^openssl.X509
system_roots_once: sync.Once

system_roots_collect :: proc() {
	store_names := [?]win.wstring{win.L("ROOT"), win.L("CA")}
	for name in store_names {
		store := win.CertOpenSystemStoreW(nil, name)
		if store == nil {continue}
		cert: ^win.CERT_CONTEXT
		for {
			cert = win.CertEnumCertificatesInStore(store, cert)
			if cert == nil {break}
			if cert.pbCertEncoded == nil || cert.cbCertEncoded == 0 {continue}
			data := cert.pbCertEncoded
			if parsed := openssl.d2i_X509(nil, &data, c.long(cert.cbCertEncoded)); parsed != nil {
				append(&system_roots, parsed)
			}
		}
		win.CertCloseStore(store, 0)
	}
	openssl.ERR_clear_error()
}

load_system_roots :: proc(ctx: ^openssl.SSL_CTX) -> bool {
	sync.once_do(&system_roots_once, system_roots_collect)
	store := openssl.SSL_CTX_get_cert_store(ctx)
	if store == nil {return false}
	for cert in system_roots {
		openssl.X509_STORE_add_cert(store, cert)
	}
	openssl.ERR_clear_error()
	return len(system_roots) > 0
}
