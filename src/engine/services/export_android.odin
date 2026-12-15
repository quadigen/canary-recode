#+build !js
package services


import fsutil "../fsutil"
import serializer "../serializer"
import target "../target"
import "core:compress/deflate"
import "core:crypto"
import "core:crypto/ecdsa"
import "core:crypto/hash"
import "core:crypto/sha2"
import "core:fmt"
import crc32_hash "core:hash"
import "core:os"
import "core:path/filepath"
import "core:strings"
import "core:time"

ANDROID_PAYLOAD_ASSET :: "assets/kinemium/game.kinepayload"
ANDROID_PLATFORM_OS :: "android"
ANDROID_PLATFORM_ARCH :: "universal"
ANDROID_TEMPLATE_LOCAL_BUILD :: "android/app/build/outputs/apk/debug/app-debug.apk"
ANDROID_SIGNING_KEY_FILE :: "android-signing.key"
ANDROID_SIGNING_KEY_MAGIC :: "KINEAPK1"
ANDROID_DEFAULT_PACKAGE_PREFIX :: "dev.kinemium.game."


template_apk_validate :: proc(path: string) -> bool {
	file, err := os.open(path)
	if err != nil {return false}
	defer os.close(file)
	magic: [4]u8
	if read, read_err := os.read_at(file, magic[:], 0);
	   read_err != nil || read != 4 || magic != {'P', 'K', 3, 4} {
		return false
	}
	entries, ok := zip_file_central(file, context.temp_allocator)
	if !ok {return false}
	manifest, engine := false, false
	for entry in entries {
		if entry.name == "AndroidManifest.xml" {manifest = true}
		if strings.has_prefix(entry.name, "lib/") &&
		   strings.has_suffix(entry.name, "/libmain.so") {engine = true}
	}
	return manifest && engine
}


AXML_FILE :: 0x0003
AXML_STRING_POOL :: 0x0001
AXML_START_ELEMENT :: 0x0102
AXML_UTF8_FLAG :: 0x100
AXML_TYPE_STRING :: 0x03
AXML_TYPE_BOOLEAN :: 0x12

Axml_Pool :: struct {
	utf8:     bool,
	strings:  [dynamic]string,
	appended: [dynamic]string,
}

axml_pool_destroy :: proc(pool: ^Axml_Pool) {
	for text in pool.strings {delete(text)}
	delete(pool.strings)
	delete(pool.appended)
}

axml_read_length8 :: proc(data: []u8, at: ^int) -> (int, bool) {
	if at^ >= len(data) {return 0, false}
	value := int(data[at^])
	at^ += 1
	if value & 0x80 != 0 {
		if at^ >= len(data) {return 0, false}
		value = (value & 0x7f) << 8 | int(data[at^])
		at^ += 1
	}
	return value, true
}

axml_read_length16 :: proc(data: []u8, at: ^int) -> (int, bool) {
	if at^ + 2 > len(data) {return 0, false}
	value := int(payload_read_le_u16(data, at^))
	at^ += 2
	if value & 0x8000 != 0 {
		if at^ + 2 > len(data) {return 0, false}
		value = (value & 0x7fff) << 16 | int(payload_read_le_u16(data, at^))
		at^ += 2
	}
	return value, true
}

axml_decode_string :: proc(data: []u8, utf8: bool) -> (text: string, ok: bool) {
	at := 0
	if utf8 {
		_ = axml_read_length8(data, &at) or_return
		size := axml_read_length8(data, &at) or_return
		if at + size > len(data) {return "", false}
		return strings.clone(string(data[at:][:size])), true
	}
	units := axml_read_length16(data, &at) or_return
	if at + 2 * units > len(data) {return "", false}
	builder := strings.builder_make()
	for index := 0; index < units; index += 1 {
		unit := rune(payload_read_le_u16(data, at + 2 * index))
		if unit >= 0xd800 && unit < 0xdc00 && index + 1 < units {
			low := rune(payload_read_le_u16(data, at + 2 * (index + 1)))
			unit = 0x10000 + (unit - 0xd800) << 10 + (low - 0xdc00)
			index += 1
		}
		strings.write_rune(&builder, unit)
	}
	return strings.to_string(builder), true
}

axml_utf16_units :: proc(text: string) -> [dynamic]u16 {
	units: [dynamic]u16
	for character in text {
		if character >= 0x10000 {
			value := character - 0x10000
			append(&units, u16(0xd800 + (value >> 10)), u16(0xdc00 + (value & 0x3ff)))
		} else {
			append(&units, u16(character))
		}
	}
	return units
}

axml_encode_string :: proc(out: ^[dynamic]u8, text: string, utf8: bool) {
	units := axml_utf16_units(text)
	defer delete(units)
	if utf8 {
		for length in ([2]int{len(units), len(text)}) {
			if length >= 0x80 {append(out, u8(0x80 | length >> 8))}
			append(out, u8(length))
		}
		append(out, ..transmute([]u8)text)
		append(out, 0)
		return
	}
	count := len(units)
	if count >= 0x8000 {
		append(out, u8(count >> 16), u8(0x80 | (count >> 24) & 0x7f))
	}
	append(out, u8(count), u8(count >> 8))
	for unit in units {append(out, u8(unit), u8(unit >> 8))}
	append(out, 0, 0)
}

axml_pool_index :: proc(pool: ^Axml_Pool, text: string) -> u32 {
	for existing, index in pool.strings {
		if existing == text {return u32(index)}
	}
	append(&pool.strings, strings.clone(text))
	append(&pool.appended, pool.strings[len(pool.strings) - 1])
	return u32(len(pool.strings) - 1)
}


axml_component_element :: proc(name: string) -> bool {
	switch name {
	case "application",
	     "activity",
	     "activity-alias",
	     "service",
	     "receiver",
	     "provider",
	     "instrumentation":
		return true
	}
	return false
}


axml_patch_manifest :: proc(
	document: []u8,
	new_package, label: string,
) -> (
	patched: []u8,
	ok: bool,
) {
	if len(document) < 16 || payload_read_le_u16(document, 0) != AXML_FILE {return}
	header_size := int(payload_read_le_u16(document, 2))
	pool_at := header_size
	if pool_at + 28 > len(document) ||
	   payload_read_le_u16(document, pool_at) != AXML_STRING_POOL {return}
	pool_header := int(payload_read_le_u16(document, pool_at + 2))
	pool_size := int(payload_read_le_u32(document, pool_at + 4))
	string_count := int(payload_read_le_u32(document, pool_at + 8))
	style_count := int(payload_read_le_u32(document, pool_at + 12))
	flags := payload_read_le_u32(document, pool_at + 16)
	strings_start := int(payload_read_le_u32(document, pool_at + 20))
	if style_count != 0 ||
	   pool_at + pool_size > len(document) ||
	   pool_header + 4 * string_count > strings_start {return}

	pool := Axml_Pool {
		utf8 = flags & AXML_UTF8_FLAG != 0,
	}
	defer axml_pool_destroy(&pool)
	string_data := document[pool_at + strings_start:pool_at + pool_size]
	for index in 0 ..< string_count {
		offset := int(payload_read_le_u32(document, pool_at + pool_header + 4 * index))
		if offset >= len(string_data) {return}
		text := axml_decode_string(string_data[offset:], pool.utf8) or_return
		append(&pool.strings, text)
	}


	rest := make([]u8, len(document) - (pool_at + pool_size))
	defer delete(rest)
	copy(rest, document[pool_at + pool_size:])
	old_package := ""
	saw_package := false
	for at := 0; at + 8 <= len(rest); {
		chunk_type := payload_read_le_u16(rest, at)
		chunk_header := int(payload_read_le_u16(rest, at + 2))
		chunk_size := int(payload_read_le_u32(rest, at + 4))
		if chunk_size < 8 || at + chunk_size > len(rest) {return}
		if chunk_type == AXML_START_ELEMENT {
			ext := at + chunk_header
			if ext + 20 > at + chunk_size {return}
			element :=
				pool.strings[payload_read_le_u32(rest, ext + 4)] if int(payload_read_le_u32(rest, ext + 4)) < len(pool.strings) else ""
			attribute_start := int(payload_read_le_u16(rest, ext + 8))
			attribute_size := int(payload_read_le_u16(rest, ext + 10))
			attribute_count := int(payload_read_le_u16(rest, ext + 12))
			if attribute_size < 20 ||
			   ext + attribute_start + attribute_size * attribute_count > at + chunk_size {return}
			for index in 0 ..< attribute_count {
				attribute := ext + attribute_start + attribute_size * index
				name_index := int(payload_read_le_u32(rest, attribute + 4))
				if name_index >= len(pool.strings) {continue}
				name := pool.strings[name_index]
				data_type := rest[attribute + 15]
				value_index := int(payload_read_le_u32(rest, attribute + 16))
				value :=
					pool.strings[value_index] if data_type == AXML_TYPE_STRING && value_index < len(pool.strings) else ""


				if element == "application" && (name == "debuggable" || name == "testOnly") {
					payload_write_le_u32(rest, attribute + 8, 0xffffffff)
					payload_write_le_u16(rest, attribute + 12, 8)
					rest[attribute + 14] = 0
					rest[attribute + 15] = AXML_TYPE_BOOLEAN
					payload_write_le_u32(rest, attribute + 16, 0)
					continue
				}
				replacement := ""
				switch {
				case element == "manifest" && name == "package":
					old_package = strings.clone(value, context.temp_allocator)
					saw_package = true
					replacement = new_package
				case name == "label" && (element == "application" || element == "activity"):
					replacement = label
				case old_package != "" &&
				     value != "" &&
				     !(name == "name" && axml_component_element(element)) &&
				     name != "targetActivity":
					if value == old_package {
						replacement = new_package
					} else if strings.has_prefix(value, old_package) &&
					   value[len(old_package)] == '.' {
						replacement = strings.concatenate(
							{new_package, value[len(old_package):]},
							context.temp_allocator,
						)
					}
				}
				if replacement == "" {continue}
				index := axml_pool_index(&pool, replacement)
				payload_write_le_u32(rest, attribute + 8, index)
				payload_write_le_u16(rest, attribute + 12, 8)
				rest[attribute + 14] = 0
				rest[attribute + 15] = AXML_TYPE_STRING
				payload_write_le_u32(rest, attribute + 16, index)
			}
		}
		at += chunk_size
	}
	if !saw_package {return}


	new_strings: [dynamic]u8
	defer delete(new_strings)
	offsets: [dynamic]u32
	defer delete(offsets)
	for text in pool.appended {
		append(&offsets, u32(len(string_data) + len(new_strings)))
		axml_encode_string(&new_strings, text, pool.utf8)
	}
	for len(new_strings) % 4 != 0 {append(&new_strings, 0)}
	total_count := string_count + len(pool.appended)
	new_strings_start := pool_header + 4 * total_count
	new_pool_size := new_strings_start + len(string_data) + len(new_strings)

	out: [dynamic]u8
	append(&out, ..document[:pool_at])
	pool_start := len(out)
	append(&out, ..document[pool_at:][:pool_header])
	payload_write_le_u32(out[:], pool_start + 4, u32(new_pool_size))
	payload_write_le_u32(out[:], pool_start + 8, u32(total_count))
	payload_write_le_u32(out[:], pool_start + 20, u32(new_strings_start))
	payload_write_le_u32(out[:], pool_start + 24, 0)
	append(&out, ..document[pool_at + pool_header:][:4 * string_count])
	for offset in offsets {
		append(&out, u8(offset), u8(offset >> 8), u8(offset >> 16), u8(offset >> 24))
	}
	append(&out, ..string_data)
	append(&out, ..new_strings[:])
	append(&out, ..rest)
	payload_write_le_u32(out[:], 4, u32(len(out)))
	return out[:], true
}


apk_write_u16 :: proc(out: ^[dynamic]u8, value: u16) {append(out, u8(value), u8(value >> 8))}
apk_write_u32 :: proc(out: ^[dynamic]u8, value: u32) {
	append(out, u8(value), u8(value >> 8), u8(value >> 16), u8(value >> 24))
}
apk_write_u64 :: proc(out: ^[dynamic]u8, value: u64) {
	for index in 0 ..< 8 {append(out, u8(value >> (8 * u64(index))))}
}

Apk_Output_Entry :: struct {
	using entry: Zip_Entry,
	data:        []u8,
}


apk_entry_alignment :: proc(entry: Zip_Entry) -> int {
	if entry.method != ZIP_METHOD_STORED {return 1}
	if strings.has_suffix(entry.name, ".so") {return 16384}
	return 4
}

apk_write_zip :: proc(entries: []Apk_Output_Entry) -> (archive: [dynamic]u8, cd_offset: int) {
	offsets := make([]u32, len(entries))
	defer delete(offsets)
	for entry, index in entries {
		offsets[index] = u32(len(archive))
		alignment := apk_entry_alignment(entry)
		extra := 0
		if alignment > 1 {

			data_start := len(archive) + ZIP_LOCAL_HEADER_SIZE + len(entry.name) + 6
			extra = 6 + (alignment - data_start % alignment) % alignment
		}
		apk_write_u32(&archive, ZIP_LOCAL_SIGNATURE)
		apk_write_u16(&archive, entry.version_needed)
		apk_write_u16(&archive, entry.flags & ~u16(0x0008))
		apk_write_u16(&archive, entry.method)
		apk_write_u16(&archive, entry.time)
		apk_write_u16(&archive, entry.date)
		apk_write_u32(&archive, entry.crc32)
		apk_write_u32(&archive, entry.compressed_size)
		apk_write_u32(&archive, entry.uncompressed_size)
		apk_write_u16(&archive, u16(len(entry.name)))
		apk_write_u16(&archive, u16(extra))
		append(&archive, ..transmute([]u8)entry.name)
		if extra > 0 {
			apk_write_u16(&archive, 0xd935)
			apk_write_u16(&archive, u16(extra - 4))
			apk_write_u16(&archive, u16(alignment))
			for _ in 6 ..< extra {append(&archive, 0)}
		}
		append(&archive, ..entry.data)
	}
	cd_offset = len(archive)
	for entry, index in entries {
		apk_write_u32(&archive, ZIP_CENTRAL_SIGNATURE)
		apk_write_u16(&archive, entry.version_made_by)
		apk_write_u16(&archive, entry.version_needed)
		apk_write_u16(&archive, entry.flags & ~u16(0x0008))
		apk_write_u16(&archive, entry.method)
		apk_write_u16(&archive, entry.time)
		apk_write_u16(&archive, entry.date)
		apk_write_u32(&archive, entry.crc32)
		apk_write_u32(&archive, entry.compressed_size)
		apk_write_u32(&archive, entry.uncompressed_size)
		apk_write_u16(&archive, u16(len(entry.name)))
		apk_write_u16(&archive, 0)
		apk_write_u16(&archive, 0)
		apk_write_u16(&archive, 0)
		apk_write_u16(&archive, entry.internal_attrs)
		apk_write_u32(&archive, entry.external_attrs)
		apk_write_u32(&archive, offsets[index])
		append(&archive, ..transmute([]u8)entry.name)
	}
	cd_size := len(archive) - cd_offset
	apk_write_u32(&archive, ZIP_EOCD_SIGNATURE)
	apk_write_u16(&archive, 0)
	apk_write_u16(&archive, 0)
	apk_write_u16(&archive, u16(len(entries)))
	apk_write_u16(&archive, u16(len(entries)))
	apk_write_u32(&archive, u32(cd_size))
	apk_write_u32(&archive, u32(cd_offset))
	apk_write_u16(&archive, 0)
	return archive, cd_offset
}


apk_signature_file :: proc(name: string) -> bool {
	if !strings.has_prefix(name, "META-INF/") || strings.count(name, "/") != 1 {return false}
	upper := strings.to_upper(name, context.temp_allocator)
	return(
		upper == "META-INF/MANIFEST.MF" ||
		strings.has_suffix(upper, ".SF") ||
		strings.has_suffix(upper, ".RSA") ||
		strings.has_suffix(upper, ".DSA") ||
		strings.has_suffix(upper, ".EC") \
	)
}


der :: proc(out: ^[dynamic]u8, tag: u8, content: []u8) {
	append(out, tag)
	length := len(content)
	switch {
	case length < 0x80:
		append(out, u8(length))
	case length < 0x100:
		append(out, 0x81, u8(length))
	case length < 0x10000:
		append(out, 0x82, u8(length >> 8), u8(length))
	case:
		append(out, 0x83, u8(length >> 16), u8(length >> 8), u8(length))
	}
	append(out, ..content)
}

der_wrap :: proc(tag: u8, parts: ..[]u8) -> []u8 {
	content: [dynamic]u8
	defer delete(content)
	for part in parts {append(&content, ..part)}
	out: [dynamic]u8
	der(&out, tag, content[:])
	return out[:]
}

DER_OID_EC_PUBLIC_KEY := []u8{0x2a, 0x86, 0x48, 0xce, 0x3d, 0x02, 0x01}
DER_OID_PRIME256V1 := []u8{0x2a, 0x86, 0x48, 0xce, 0x3d, 0x03, 0x01, 0x07}
DER_OID_ECDSA_SHA256 := []u8{0x2a, 0x86, 0x48, 0xce, 0x3d, 0x04, 0x03, 0x02}
DER_OID_COMMON_NAME := []u8{0x55, 0x04, 0x03}

apk_public_key_info :: proc(key: ^ecdsa.Private_Key, allocator := context.temp_allocator) -> []u8 {
	context.allocator = allocator
	point: [65]u8
	ecdsa.private_key_public_bytes(key, point[:])
	bits := make([]u8, 66)
	copy(bits[1:], point[:])
	return der_wrap(
		0x30,
		der_wrap(0x30, der_wrap(0x06, DER_OID_EC_PUBLIC_KEY), der_wrap(0x06, DER_OID_PRIME256V1)),
		der_wrap(0x03, bits),
	)
}

apk_der_time :: proc(t: time.Time) -> []u8 {
	year, month, day := time.date(t)
	hour, minute, second := time.clock(t)
	if year < 2050 {
		return der_wrap(
			0x17,
			transmute([]u8)fmt.aprintf(
				"%02d%02d%02d%02d%02d%02dZ",
				year % 100,
				int(month),
				day,
				hour,
				minute,
				second,
			),
		)
	}
	return der_wrap(
		0x18,
		transmute([]u8)fmt.aprintf(
			"%04d%02d%02d%02d%02d%02dZ",
			year,
			int(month),
			day,
			hour,
			minute,
			second,
		),
	)
}


apk_self_signed_certificate :: proc(
	key: ^ecdsa.Private_Key,
	common_name: string,
) -> (
	certificate: []u8,
	ok: bool,
) {
	context.allocator = context.temp_allocator
	serial: [9]u8
	crypto.rand_bytes(serial[1:])
	serial[1] &= 0x7f
	serial[1] |= 0x01
	name := der_wrap(
		0x30,
		der_wrap(
			0x31,
			der_wrap(
				0x30,
				der_wrap(0x06, DER_OID_COMMON_NAME),
				der_wrap(0x0c, transmute([]u8)common_name),
			),
		),
	)
	now := time.now()
	tbs := der_wrap(
		0x30,
		der_wrap(0xa0, der_wrap(0x02, []u8{2})),
		der_wrap(0x02, serial[1:]),
		der_wrap(0x30, der_wrap(0x06, DER_OID_ECDSA_SHA256)),
		name,
		der_wrap(
			0x30,
			apk_der_time(time.time_add(now, -24 * time.Hour)),
			apk_der_time(time.time_add(now, 50 * 365 * 24 * time.Hour)),
		),
		name,
		apk_public_key_info(key),
	)
	signature := ecdsa.sign_asn1(key, .SHA256, tbs, context.temp_allocator) or_return
	bits := make([]u8, len(signature) + 1)
	copy(bits[1:], signature)
	return der_wrap(
			0x30,
			tbs,
			der_wrap(0x30, der_wrap(0x06, DER_OID_ECDSA_SHA256)),
			der_wrap(0x03, bits),
		),
		true
}


Apk_Signing_Key :: struct {
	key:         ecdsa.Private_Key,
	certificate: []u8,
}


apk_signing_key_path :: proc() -> string {
	if custom := os.get_env("KINEMIUM_ANDROID_SIGNING_KEY", context.temp_allocator); custom != "" {
		return custom
	}
	user_dir, err := os.user_data_dir(context.temp_allocator)
	if err != nil || user_dir == "" {return ""}
	folder := filepath.join([]string{user_dir, "Kinemium"}, context.temp_allocator) or_else ""
	if folder == "" ||
	   (fsutil.Make_Directory_All(folder) != nil && !os.is_directory(folder)) {return ""}
	return(
		filepath.join(
			[]string{folder, ANDROID_SIGNING_KEY_FILE},
			context.temp_allocator,
		) or_else "" \
	)
}


apk_signing_key_load :: proc(path: string) -> (signing: Apk_Signing_Key, message: string) {
	if data, err := os.read_entire_file_from_path(path, context.temp_allocator); err == nil {
		if len(data) < 44 || string(data[:8]) != ANDROID_SIGNING_KEY_MAGIC {
			return {}, fmt.tprintf("%s is not a Kinemium Android signing key", path)
		}
		certificate_length := int(payload_read_le_u32(data, 40))
		if 44 + certificate_length != len(data) ||
		   !ecdsa.private_key_set_bytes(&signing.key, .SECP256R1, data[8:40]) {
			return {}, fmt.tprintf("%s is damaged", path)
		}
		signing.certificate = data[44:]
		return signing, ""
	}
	if !crypto.HAS_RAND_BYTES || !ecdsa.private_key_generate(&signing.key, .SECP256R1) {
		return {}, "Could not generate an Android signing key"
	}
	certificate, ok := apk_self_signed_certificate(&signing.key, "Kinemium game developer")
	if !ok {return {}, "Could not create the Android signing certificate"}
	signing.certificate = certificate
	file: [dynamic]u8
	defer delete(file)
	append(&file, ..transmute([]u8)string(ANDROID_SIGNING_KEY_MAGIC))
	secret: [32]u8
	ecdsa.private_key_bytes(&signing.key, secret[:])
	append(&file, ..secret[:])
	apk_write_u32(&file, u32(len(certificate)))
	append(&file, ..certificate)
	handle, open_err := os.open(path, {.Write, .Create, .Excl}, {.Read_User, .Write_User})
	if open_err != nil {return {}, fmt.tprintf("Could not create %s", path)}
	_, write_err := os.write(handle, file[:])
	os.close(handle)
	if write_err != nil {
		_ = os.remove(path)
		return {}, fmt.tprintf("Could not write %s", path)
	}
	return signing, ""
}


APK_SIG_V2_BLOCK_ID :: 0x7109871a
APK_SIG_ECDSA_SHA256 :: 0x0201
APK_SIG_CHUNK :: 1024 * 1024

apk_length_prefixed :: proc(out: ^[dynamic]u8, content: []u8) {
	apk_write_u32(out, u32(len(content)))
	append(out, ..content)
}


apk_content_digest :: proc(sections: [][]u8) -> [32]u8 {
	chunk_count := 0
	for section in sections {chunk_count += (len(section) + APK_SIG_CHUNK - 1) / APK_SIG_CHUNK}
	top: [dynamic]u8
	defer delete(top)
	append(&top, 0x5a)
	apk_write_u32(&top, u32(chunk_count))
	for section in sections {
		for start := 0; start < len(section); start += APK_SIG_CHUNK {
			chunk := section[start:min(start + APK_SIG_CHUNK, len(section))]
			prefix: [dynamic]u8
			defer delete(prefix)
			append(&prefix, 0xa5)
			apk_write_u32(&prefix, u32(len(chunk)))
			ctx: sha2.Context_256
			sha2.init_256(&ctx)
			sha2.update(&ctx, prefix[:])
			sha2.update(&ctx, chunk)
			digest: [32]u8
			sha2.final(&ctx, digest[:])
			append(&top, ..digest[:])
		}
	}
	result: [32]u8
	hash.hash_bytes_to_buffer(.SHA256, top[:], result[:])
	return result
}


apk_sign_v2 :: proc(
	unsigned: []u8,
	cd_offset: int,
	signing: ^Apk_Signing_Key,
) -> (
	signed: []u8,
	ok: bool,
) {
	eocd_offset := len(unsigned) - ZIP_EOCD_SIZE
	digest := apk_content_digest(
		{unsigned[:cd_offset], unsigned[cd_offset:eocd_offset], unsigned[eocd_offset:]},
	)

	signed_data: [dynamic]u8
	defer delete(signed_data)
	{
		digest_entry: [dynamic]u8
		defer delete(digest_entry)
		apk_write_u32(&digest_entry, APK_SIG_ECDSA_SHA256)
		apk_length_prefixed(&digest_entry, digest[:])
		digests: [dynamic]u8
		defer delete(digests)
		apk_length_prefixed(&digests, digest_entry[:])
		certificates: [dynamic]u8
		defer delete(certificates)
		apk_length_prefixed(&certificates, signing.certificate)
		apk_length_prefixed(&signed_data, digests[:])
		apk_length_prefixed(&signed_data, certificates[:])
		apk_length_prefixed(&signed_data, nil)
	}
	signature := ecdsa.sign_asn1(
		&signing.key,
		.SHA256,
		signed_data[:],
		context.temp_allocator,
	) or_return

	signer: [dynamic]u8
	defer delete(signer)
	{
		signature_entry: [dynamic]u8
		defer delete(signature_entry)
		apk_write_u32(&signature_entry, APK_SIG_ECDSA_SHA256)
		apk_length_prefixed(&signature_entry, signature)
		signatures: [dynamic]u8
		defer delete(signatures)
		apk_length_prefixed(&signatures, signature_entry[:])
		apk_length_prefixed(&signer, signed_data[:])
		apk_length_prefixed(&signer, signatures[:])
		apk_length_prefixed(&signer, apk_public_key_info(&signing.key))
	}
	signers: [dynamic]u8
	defer delete(signers)
	apk_length_prefixed(&signers, signer[:])
	value: [dynamic]u8
	defer delete(value)
	apk_length_prefixed(&value, signers[:])

	block: [dynamic]u8
	defer delete(block)
	pair_length := 4 + len(value)
	block_size := 8 + pair_length + 8 + 16
	apk_write_u64(&block, u64(block_size))
	apk_write_u64(&block, u64(pair_length))
	apk_write_u32(&block, APK_SIG_V2_BLOCK_ID)
	append(&block, ..value[:])
	apk_write_u64(&block, u64(block_size))
	append(&block, ..transmute([]u8)string("APK Sig Block 42"))

	out := make([]u8, len(unsigned) + len(block))
	copy(out, unsigned[:cd_offset])
	copy(out[cd_offset:], block[:])
	copy(out[cd_offset + len(block):], unsigned[cd_offset:])
	payload_write_le_u32(out, len(out) - ZIP_EOCD_SIZE + 16, u32(cd_offset + len(block)))
	return out, true
}


android_package_valid :: proc(name: string) -> bool {
	segments := strings.split(name, ".", context.temp_allocator)
	if len(segments) < 2 || len(name) > 150 {return false}
	for segment in segments {
		if segment == "" {return false}
		for character, index in segment {
			letter :=
				(character >= 'a' && character <= 'z') || (character >= 'A' && character <= 'Z')
			if !(letter ||
				   character == '_' ||
				   (index > 0 && character >= '0' && character <= '9')) {return false}
		}
	}
	return true
}


android_default_package :: proc(title: string) -> string {
	builder := strings.builder_make(context.temp_allocator)
	strings.write_string(&builder, ANDROID_DEFAULT_PACKAGE_PREFIX)
	start := strings.builder_len(builder)
	for character in strings.to_lower(title, context.temp_allocator) {
		if strings.builder_len(builder) - start >= 40 {break}
		if (character >= 'a' && character <= 'z') || (character >= '0' && character <= '9') {
			if strings.builder_len(builder) == start &&
			   character <= '9' {strings.write_byte(&builder, 'g')}
			strings.write_rune(&builder, character)
		}
	}
	if strings.builder_len(builder) == start {strings.write_string(&builder, "game")}
	return strings.to_string(builder)
}

apk_inflate :: proc(entry: Zip_Entry, data: []u8) -> (raw: []u8, ok: bool) {
	if entry.method == ZIP_METHOD_STORED {return data, true}
	if entry.method != ZIP_METHOD_DEFLATED {return nil, false}
	output: [dynamic]u8
	if deflate.decompress_raw_from_bytes(&output, data, int(entry.uncompressed_size)) != nil ||
	   len(output) != int(entry.uncompressed_size) {
		delete(output)
		return nil, false
	}
	return output[:], true
}

// android_launcher_icon_entry reports whether an APK entry is a launcher
// icon bitmap that the project icon should replace at every density.
android_launcher_icon_entry :: proc(name: string) -> bool {
	if !strings.has_suffix(name, ".png") {return false}
	base := filepath.base(name)
	return strings.has_prefix(base, "ic_launcher")
}

Export_Android :: proc(
	destination: string,
	mode: target.Mode,
	address: string,
	port: u16,
	game_name: string,
	map_bytes: []u8,
	icon_path: string,
	native_extensions: []Payload_Native_Extension,
	package_name: string,
	render: Render_Settings = {},
) -> (
	ok: bool,
	message: string,
) {
	if mode == .Server {
		return false,
			"Android can't host the game server; export the server for Windows, Linux or macOS and the client for Android"
	}
	if mode != .Client && mode != .Singleplayer {
		return false, "Android exports support Client and Singleplayer games"
	}
	if len(native_extensions) > 0 {
		return false, "Native extensions aren't supported in Android exports yet"
	}
	icon_bytes: []u8
	if icon_path != "" {
		if strings.equal_fold(filepath.ext(icon_path), ".png") {
			if data, read_err := os.read_entire_file_from_path(icon_path, context.allocator);
			   read_err == nil {
				icon_bytes = data
			} else {
				fmt.eprintf("[Export] could not read project icon %s\n", icon_path)
			}
		} else {
			fmt.eprintln("[Export] project icon is not .png; keeping the template Android icon")
		}
	}
	if icon_bytes != nil {defer delete(icon_bytes)}
	title := game_name
	if strings.has_suffix(
		strings.to_lower(title, context.temp_allocator),
		".kine",
	) {title = title[:len(title) - 5]}
	if title == "" {title = "Kinemium Game"}
	application_id := package_name if package_name != "" else android_default_package(title)
	if !android_package_valid(application_id) {
		return false, fmt.tprintf(
			"%q is not a valid Android application ID (like com.example.mygame)",
			application_id,
		)
	}

	android, _ := Template_Platform_From(ANDROID_PLATFORM_OS, ANDROID_PLATFORM_ARCH)
	template_path, problem := Template_Resolve(.Client, android)
	defer delete(template_path)
	if template_path == "" {return false, problem}
	template, read_err := os.read_entire_file_from_path(template_path, context.allocator)
	if read_err !=
	   nil {return false, fmt.tprintf("Could not read the Android template %s", template_path)}
	defer delete(template)
	if !template_supports_export(
		   template,
		   mode,
		   serializer.Has_Path_Assets(map_bytes),
		   serializer.Is_Export_Format(map_bytes),
	   ) ||
	   !strings.contains(string(template), ANDROID_APK_PAYLOAD_MARKER) {
		return false, "This export requires an updated Android runtime template"
	}
	directory, directory_ok := zip_read_directory(template)
	if !directory_ok {return false, "The Android template is not a valid APK"}
	defer zip_directory_destroy(&directory)

	key_path := apk_signing_key_path()
	if key_path == "" {return false, "Could not find a folder for the Android signing key"}
	signing, key_problem := apk_signing_key_load(key_path)
	if key_problem != "" {return false, key_problem}
	defer ecdsa.private_key_clear(&signing.key)

	region, region_ok := Payload_Region(
		Payload {
			mode = mode,
			address = address,
			port = port,
			name = title,
			map_bytes = map_bytes,
			vsync = render.vsync,
			max_fps = render.max_fps,
			backend = render.backend,
			potato = render.potato,
			present = render.present,
			swapchain_images = render.swapchain_images,
			quality_preset = render.quality_preset,
			render_scale = render.render_scale,
			dynamic_res = render.dynamic_res,
			aa_mode = render.aa_mode,
			shadow_quality = render.shadow_quality,
			bloom = render.bloom,
			ambient_occlusion = render.ambient_occlusion,
			screen_reflections = render.screen_reflections,
			window_fullscreen = render.window_fullscreen,
			window_borderless = render.window_borderless,
			window_lock_size = render.window_lock_size,
			window_width = render.window_width,
			window_height = render.window_height,
			ui_scale = render.ui_scale,
			crash_reporting = render.crash_reporting,
			audio_volume = render.audio_volume,
			audio_muted = render.audio_muted,
			physics_substeps = render.physics_substeps,
			physics_max_dt = render.physics_max_dt,
			render_given = true,
		},
	)
	if !region_ok {return false, "Failed to build export payload"}
	defer delete(region)

	entries: [dynamic]Apk_Output_Entry
	defer delete(entries)
	owned: [dynamic][]u8
	defer {
		for data in owned {delete(data)}
		delete(owned)
	}
	manifest_done := false
	icon_replaced := false
	for entry in directory.entries {
		if apk_signature_file(entry.name) || entry.name == ANDROID_PAYLOAD_ASSET {continue}
		data, data_ok := zip_entry_data(template, entry)
		if !data_ok {return false, fmt.tprintf("The Android template entry %s is damaged", entry.name)}
		output := Apk_Output_Entry {
			entry = entry,
			data  = data,
		}
		if entry.name == "AndroidManifest.xml" {
			raw, inflated := apk_inflate(entry, data)
			if !inflated {return false, "Could not read the Android template's manifest"}
			if raw_data(raw) != raw_data(data) {append(&owned, raw)}
			patched, patched_ok := axml_patch_manifest(raw, application_id, title)
			if !patched_ok {return false, "Could not update the Android template's manifest"}
			append(&owned, patched)
			output.data = patched
			output.method = ZIP_METHOD_STORED
			output.flags &= ~u16(0x0008)
			output.compressed_size = u32(len(patched))
			output.uncompressed_size = u32(len(patched))
			output.crc32 = crc32_hash.crc32(patched)
			manifest_done = true
		}
		if icon_bytes != nil && android_launcher_icon_entry(entry.name) {
			output.data = icon_bytes
			output.method = ZIP_METHOD_STORED
			output.flags &= ~u16(0x0008)
			output.compressed_size = u32(len(icon_bytes))
			output.uncompressed_size = u32(len(icon_bytes))
			output.crc32 = crc32_hash.crc32(icon_bytes)
			icon_replaced = true
		}
		append(&entries, output)
	}
	if !manifest_done {return false, "The Android template has no AndroidManifest.xml"}
	if icon_bytes != nil && !icon_replaced {
		fmt.eprintln(
			"[Export] Android template has no launcher icon entries; keeping template icon",
		)
	}
	asset := Apk_Output_Entry {
		entry = Zip_Entry {
			name = ANDROID_PAYLOAD_ASSET,
			method = ZIP_METHOD_STORED,
			version_needed = 10,
			version_made_by = 10,
			time = 0,
			date = (2008 - 1980) << 9 | 1 << 5 | 1,
			crc32 = crc32_hash.crc32(region),
			compressed_size = u32(len(region)),
			uncompressed_size = u32(len(region)),
		},
		data = region,
	}
	append(&entries, asset)

	unsigned, cd_offset := apk_write_zip(entries[:])
	defer delete(unsigned)
	if len(unsigned) > 0xffff_0000 {return false, "The Android export is over the 4 GB APK limit"}
	signed, signed_ok := apk_sign_v2(unsigned[:], cd_offset, &signing)
	if !signed_ok {return false, "Could not sign the Android export"}
	defer delete(signed)
	if os.write_entire_file(destination, signed) != nil {
		return false, fmt.tprintf("Could not write %s", destination)
	}
	return true, ""
}
