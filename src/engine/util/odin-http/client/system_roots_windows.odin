#+build windows
package client

import "core:c"
import "core:sync"
import win "core:sys/windows"

import "../openssl"

system_roots: [dynamic]^openssl.X509
system_roots_once: sync.Once

PEER_VERIFY_MODE :: openssl.SSL_VERIFY_NONE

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

// Copies the roots already present in the Windows store into OpenSSL. Windows
// fills its root store lazily, so a fresh install can be missing common roots;
// verify_peer_with_platform covers that case.
load_system_roots :: proc(ctx: ^openssl.SSL_CTX) -> bool {
	sync.once_do(&system_roots_once, system_roots_collect)
	store := openssl.SSL_CTX_get_cert_store(ctx)
	if store == nil {return false}
	for cert in system_roots {
		openssl.X509_STORE_add_cert(store, cert)
	}
	openssl.ERR_clear_error()
	return true
}

@(private = "file")
x509_to_der :: proc(cert: ^openssl.X509, allocator := context.temp_allocator) -> []byte {
	size := openssl.i2d_X509(cert, nil)
	if size <= 0 {return nil}
	buffer := make([]byte, int(size), allocator)
	cursor := raw_data(buffer)
	if openssl.i2d_X509(cert, &cursor) != size {return nil}
	return buffer
}

// Verifies the server's certificate chain and hostname with the Windows chain
// engine (CryptoAPI), the same check Edge and Schannel use. Unlike reading the
// store directly, this downloads trusted roots Windows has not cached yet.
verify_peer_with_platform :: proc(ssl: ^openssl.SSL, hostname: string) -> bool {
	chain := openssl.SSL_get_peer_cert_chain(ssl)
	if chain == nil || openssl.OPENSSL_sk_num(chain) < 1 {return false}

	encoding: win.DWORD = win.X509_ASN_ENCODING | win.PKCS_7_ASN_ENCODING

	leaf_der := x509_to_der(cast(^openssl.X509)openssl.OPENSSL_sk_value(chain, 0))
	if leaf_der == nil {return false}
	leaf := win.CertCreateCertificateContext(encoding, cast([^]win.BYTE)raw_data(leaf_der), win.DWORD(len(leaf_der)))
	if leaf == nil {return false}
	defer win.CertFreeCertificateContext(leaf)

	// Intermediates sent by the server, offered to the chain engine.
	intermediates := win.CertOpenStore(win.CERT_STORE_PROV_MEMORY, 0, nil, win.CERT_STORE_CREATE_NEW_FLAG, nil)
	if intermediates == nil {return false}
	defer win.CertCloseStore(intermediates, 0)
	for index in 1 ..< openssl.OPENSSL_sk_num(chain) {
		der := x509_to_der(cast(^openssl.X509)openssl.OPENSSL_sk_value(chain, index))
		if der == nil {continue}
		win.CertAddEncodedCertificateToStore(
			intermediates,
			encoding,
			cast([^]win.BYTE)raw_data(der),
			win.DWORD(len(der)),
			win.CERT_STORE_ADD_USE_EXISTING,
			nil,
		)
	}

	server_auth := cstring(win.szOID_PKIX_KP_SERVER_AUTH)
	chain_para := win.CERT_CHAIN_PARA {
		cbSize = size_of(win.CERT_CHAIN_PARA),
		RequestedUsage = {
			dwType = win.USAGE_MATCH_TYPE_AND,
			Usage = {cUsageIdentifier = 1, rgpszUsageIdentifier = cast([^]win.LPSTR)&server_auth},
		},
	}
	chain_context: ^win.CERT_CHAIN_CONTEXT
	if !win.CertGetCertificateChain(nil, leaf, nil, intermediates, &chain_para, 0, nil, &chain_context) ||
	   chain_context == nil {
		return false
	}
	defer win.CertFreeCertificateChain(chain_context)

	server_name := win.utf8_to_wstring(hostname, context.temp_allocator)
	if server_name == nil {return false}
	ssl_para := win.SSL_EXTRA_CERT_CHAIN_POLICY_PARA {
		cbSize         = size_of(win.SSL_EXTRA_CERT_CHAIN_POLICY_PARA),
		dwAuthType     = win.AUTHTYPE_SERVER,
		pwszServerName = cast(^win.WCHAR)server_name,
	}
	policy_para := win.CERT_CHAIN_POLICY_PARA {
		cbSize            = size_of(win.CERT_CHAIN_POLICY_PARA),
		pvExtraPolicyPara = &ssl_para,
	}
	status := win.CERT_CHAIN_POLICY_STATUS {
		cbSize = size_of(win.CERT_CHAIN_POLICY_STATUS),
	}
	if !win.CertVerifyCertificateChainPolicy(win.CERT_CHAIN_POLICY_SSL, chain_context, &policy_para, &status) {
		return false
	}
	return status.dwError == 0
}
