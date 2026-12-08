#+build !js
package services


import "core:os"
import "core:strings"

ZIP_LOCAL_SIGNATURE :: 0x04034b50
ZIP_CENTRAL_SIGNATURE :: 0x02014b50
ZIP_EOCD_SIGNATURE :: 0x06054b50
ZIP_LOCAL_HEADER_SIZE :: 30
ZIP_CENTRAL_HEADER_SIZE :: 46
ZIP_EOCD_SIZE :: 22
ZIP_METHOD_STORED :: 0
ZIP_METHOD_DEFLATED :: 8

Zip_Entry :: struct {
	name:              string,
	method:            u16,
	flags:             u16,
	time, date:        u16,
	crc32:             u32,
	compressed_size:   u32,
	uncompressed_size: u32,
	local_offset:      u32,
	internal_attrs:    u16,
	external_attrs:    u32,
	version_made_by:   u16,
	version_needed:    u16,
}

Zip_Directory :: struct {
	entries:   [dynamic]Zip_Entry,
	cd_offset: u32,
	cd_size:   u32,
}

zip_directory_destroy :: proc(directory: ^Zip_Directory) {
	delete(directory.entries)
	directory^ = {}
}


zip_find_eocd :: proc(
	tail: []u8,
	tail_offset: i64,
) -> (
	cd_offset, cd_size: u32,
	count: u16,
	ok: bool,
) {
	if len(tail) < ZIP_EOCD_SIZE {return}
	for at := len(tail) - ZIP_EOCD_SIZE; at >= 0; at -= 1 {
		if payload_read_le_u32(tail, at) != ZIP_EOCD_SIGNATURE {continue}
		comment := int(payload_read_le_u16(tail, at + 20))
		if at + ZIP_EOCD_SIZE + comment != len(tail) {continue}
		if payload_read_le_u16(tail, at + 4) != 0 ||
		   payload_read_le_u16(tail, at + 6) != 0 {return}
		count = payload_read_le_u16(tail, at + 10)
		cd_size = payload_read_le_u32(tail, at + 12)
		cd_offset = payload_read_le_u32(tail, at + 16)
		if cd_offset == 0xffffffff || count == 0xffff {return}
		if i64(cd_offset) + i64(cd_size) > tail_offset + i64(at) {return}
		return cd_offset, cd_size, count, true
	}
	return
}


zip_parse_central :: proc(
	cd: []u8,
	count: u16,
	allocator := context.allocator,
) -> (
	entries: [dynamic]Zip_Entry,
	ok: bool,
) {
	entries = make([dynamic]Zip_Entry, 0, int(count), allocator)
	at := 0
	for _ in 0 ..< int(count) {
		if at + ZIP_CENTRAL_HEADER_SIZE > len(cd) ||
		   payload_read_le_u32(cd, at) != ZIP_CENTRAL_SIGNATURE {
			delete(entries)
			return nil, false
		}
		name_length := int(payload_read_le_u16(cd, at + 28))
		extra_length := int(payload_read_le_u16(cd, at + 30))
		comment_length := int(payload_read_le_u16(cd, at + 32))
		end := at + ZIP_CENTRAL_HEADER_SIZE + name_length + extra_length + comment_length
		if end > len(cd) {
			delete(entries)
			return nil, false
		}
		entry := Zip_Entry {
			version_made_by   = payload_read_le_u16(cd, at + 4),
			version_needed    = payload_read_le_u16(cd, at + 6),
			flags             = payload_read_le_u16(cd, at + 8),
			method            = payload_read_le_u16(cd, at + 10),
			time              = payload_read_le_u16(cd, at + 12),
			date              = payload_read_le_u16(cd, at + 14),
			crc32             = payload_read_le_u32(cd, at + 16),
			compressed_size   = payload_read_le_u32(cd, at + 20),
			uncompressed_size = payload_read_le_u32(cd, at + 24),
			internal_attrs    = payload_read_le_u16(cd, at + 36),
			external_attrs    = payload_read_le_u32(cd, at + 38),
			local_offset      = payload_read_le_u32(cd, at + 42),
			name              = string(cd[at + ZIP_CENTRAL_HEADER_SIZE:][:name_length]),
		}
		if entry.compressed_size == 0xffffffff ||
		   entry.local_offset == 0xffffffff ||
		   entry.flags & 1 != 0 {
			delete(entries)
			return nil, false
		}
		append(&entries, entry)
		at = end
	}
	return entries, true
}

zip_read_directory :: proc(archive: []u8) -> (directory: Zip_Directory, ok: bool) {
	tail_start := max(0, len(archive) - (ZIP_EOCD_SIZE + 0xffff))
	cd_offset, cd_size, count, found := zip_find_eocd(archive[tail_start:], i64(tail_start))
	if !found {return}
	entries, parsed := zip_parse_central(archive[cd_offset:][:cd_size], count)
	if !parsed {return}
	return Zip_Directory{entries = entries, cd_offset = cd_offset, cd_size = cd_size}, true
}


zip_entry_data :: proc(archive: []u8, entry: Zip_Entry) -> (data: []u8, ok: bool) {
	at := int(entry.local_offset)
	if at + ZIP_LOCAL_HEADER_SIZE > len(archive) ||
	   payload_read_le_u32(archive, at) != ZIP_LOCAL_SIGNATURE {return}
	start :=
		at +
		ZIP_LOCAL_HEADER_SIZE +
		int(payload_read_le_u16(archive, at + 26)) +
		int(payload_read_le_u16(archive, at + 28))
	end := start + int(entry.compressed_size)
	if end > len(archive) {return}
	return archive[start:end], true
}

zip_find :: proc(directory: ^Zip_Directory, name: string) -> (Zip_Entry, bool) {
	for entry in directory.entries {
		if entry.name == name {return entry, true}
	}
	return {}, false
}


zip_file_central :: proc(
	file: ^os.File,
	allocator := context.temp_allocator,
) -> (
	entries: [dynamic]Zip_Entry,
	ok: bool,
) {
	size, size_err := os.file_size(file)
	if size_err != nil || size < ZIP_EOCD_SIZE {return}
	tail_length := min(size, ZIP_EOCD_SIZE + 0xffff)
	tail := make([]u8, int(tail_length), context.temp_allocator)
	if read, err := os.read_at(file, tail, size - tail_length);
	   err != nil || i64(read) != tail_length {return}
	cd_offset, cd_size, count, found := zip_find_eocd(tail, size - tail_length)
	if !found {return}
	cd := make([]u8, int(cd_size), context.temp_allocator)
	if read, err := os.read_at(file, cd, i64(cd_offset));
	   err != nil || read != int(cd_size) {return}
	return zip_parse_central(cd, count, allocator)
}

zip_file_read_stored :: proc(
	path, name: string,
	max_size: u32,
	allocator := context.allocator,
) -> (
	data: []u8,
	ok: bool,
) {
	file, open_err := os.open(path)
	if open_err != nil {return}
	defer os.close(file)
	entries, parsed := zip_file_central(file)
	if !parsed {return}
	for entry in entries {
		if entry.name != name {continue}
		if entry.method != ZIP_METHOD_STORED || entry.compressed_size > max_size {return}
		header: [ZIP_LOCAL_HEADER_SIZE]u8
		if read, err := os.read_at(file, header[:], i64(entry.local_offset));
		   err != nil || read != ZIP_LOCAL_HEADER_SIZE {return}
		if payload_read_le_u32(header[:], 0) != ZIP_LOCAL_SIGNATURE {return}
		start :=
			i64(entry.local_offset) +
			ZIP_LOCAL_HEADER_SIZE +
			i64(payload_read_le_u16(header[:], 26)) +
			i64(payload_read_le_u16(header[:], 28))
		data = make([]u8, int(entry.compressed_size), allocator)
		if read, err := os.read_at(file, data, start); err != nil || read != len(data) {
			delete(data, allocator)
			return nil, false
		}
		return data, true
	}
	return
}


android_own_apk_path :: proc(allocator := context.allocator) -> (string, bool) {
	maps, err := os.read_entire_file_from_path("/proc/self/maps", context.temp_allocator)
	if err != nil {return "", false}
	text := string(maps)
	for line in strings.split_lines_iterator(&text) {
		slash := strings.index_byte(line, '/')
		if slash < 0 {continue}
		path := line[slash:]
		if strings.has_prefix(path, "/data/app/") && strings.has_suffix(path, "/base.apk") {
			return strings.clone(path, allocator), true
		}
	}
	return "", false
}
