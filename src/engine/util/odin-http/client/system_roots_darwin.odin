#+build darwin
package client

import "core:strings"
import CF "core:sys/darwin/CoreFoundation"
import SEC "core:sys/darwin/Security"

import "../openssl"

PEER_VERIFY_MODE :: openssl.SSL_VERIFY_NONE

load_system_roots :: proc(ctx: ^openssl.SSL_CTX) -> bool {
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

verify_peer_with_platform :: proc(ssl: ^openssl.SSL, hostname: string) -> bool {
	defer openssl.ERR_clear_error()
	chain := openssl.SSL_get_peer_cert_chain(ssl)
	if chain == nil || openssl.OPENSSL_sk_num(chain) < 1 {return false}

	certificates := CF.ArrayCreateMutable(CF.kAllocatorDefault, 0, &CF.kTypeArrayCallBacks)
	if certificates == nil {return false}
	defer CF.Release(certificates)

	for index in 0 ..< openssl.OPENSSL_sk_num(chain) {
		der := x509_to_der(cast(^openssl.X509)openssl.OPENSSL_sk_value(chain, index))
		if der == nil {continue}
		data := CF.DataCreate(CF.kAllocatorDefault, cast(^CF.UInt8)raw_data(der), CF.Index(len(der)))
		if data == nil {continue}
		certificate := SEC.SecCertificateCreateWithData(CF.kAllocatorDefault, data)
		CF.Release(data)
		if certificate == nil {continue}
		CF.ArrayAppendValue(certificates, rawptr(certificate))
		CF.Release(rawptr(certificate))
	}
	if CF.ArrayGetCount(certificates) < 1 {return false}

	hostname_cstring := strings.clone_to_cstring(hostname, context.temp_allocator)
	hostname_string := CF.StringCreateWithCString(
		CF.kAllocatorDefault,
		hostname_cstring,
		CF.StringEncoding(CF.StringBuiltInEncodings.UTF8),
	)
	if hostname_string == nil {return false}
	policy := SEC.SecPolicyCreateSSL(true, hostname_string)
	CF.Release(hostname_string)
	if policy == nil {return false}
	defer CF.Release(rawptr(policy))

	trust: SEC.SecTrustRef
	if SEC.SecTrustCreateWithCertificates(certificates, policy, &trust) != 0 || trust == nil {
		return false
	}
	defer CF.Release(rawptr(trust))

	SEC.SecTrustSetNetworkFetchAllowed(trust, true)
	error: CF.ErrorRef
	defer if error != nil {CF.Release(rawptr(error))}
	return SEC.SecTrustEvaluateWithError(trust, &error)
}
