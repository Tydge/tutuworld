extends SceneTree
## Repackage exported resources without changing any geometry, image pixels, scripts or sound samples.
var pack := PCKPacker.new()
var archive := ZIPReader.new()
var output_path: String
const BLOCK_BYTES := 1048576
const MIN_RESOURCE := 64 * 1024

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or archive.open(args[0]) != OK:
		quit(1)
		return
	output_path = args[1]
	if pack.pck_start(output_path) != OK:
		quit(1)
		return
	for path in archive.get_files():
		if path.ends_with("/"):continue
		if not add_entry(path):
			push_error("Failed to pack " + path)
			quit(1)
			return
	var status := pack.flush()
	archive.close()
	quit(0 if status == OK else 1)

func add_entry(path: String) -> bool:
	var raw := archive.read_file(path)
	var source := output_path.get_base_dir().path_join(path)
	if DirAccess.make_dir_recursive_absolute(source.get_base_dir()) != OK:return false
	# Include hashed import paths, but retain uncompressed RSRC files verbatim. Their
	# internal offsets include an extra four-byte magic compared with native RSCC files.
	if raw.size() >= MIN_RESOURCE and path.get_extension() in ["scn", "res", "fontdata"]:
		var signature := raw.slice(0,4).get_string_from_ascii()
		if signature == "RSCC" and raw.decode_u32(4) == FileAccess.COMPRESSION_ZSTD:
			var serialized := expand_resource(raw)
			if serialized.is_empty():return false
			var compressed := seekable_resource(serialized)
			if compressed.size() < raw.size():
				# Verify the exact serialized input including the footer before signing the repacked bytes.
				if expand_resource(compressed) != serialized:return false
				raw = compressed
	var file := FileAccess.open(source, FileAccess.WRITE)
	if file == null or not file.store_buffer(raw):return false
	file.close()
	return pack.add_file("res://" + path, source) == OK

func expand_resource(original: PackedByteArray) -> PackedByteArray:
	var block_size := original.decode_u32(8)
	var total := original.decode_u32(12)
	if block_size < 1 or total < 1:return PackedByteArray()
	var count := 1 + floori(float(total) / block_size)
	var offset := 16 + 4 * count
	var data := PackedByteArray()
	var pos := 0
	for index in count:
		var size := original.decode_u32(16 + index*4)
		var expected := mini(block_size,total-pos)
		if expected:
			var block := original.slice(offset,offset+size).decompress(expected,FileAccess.COMPRESSION_ZSTD)
			if block.size() != expected:return PackedByteArray()
			# Appending in chunks avoids a GDScript byte-wise copy of large baked scenery.
			data.append_array(block)
			pos += expected
		offset += size
	if pos != total or offset != original.size()-4:return PackedByteArray()
	return data

func seekable_resource(data: PackedByteArray) -> PackedByteArray:
	var packets: Array[PackedByteArray] = []
	for start in range(0,data.size()+1,BLOCK_BYTES):
		packets.append(data.slice(start,mini(data.size(),start+BLOCK_BYTES)).compress(FileAccess.COMPRESSION_ZSTD))
	var header := StreamPeerBuffer.new()
	header.put_data("RSCC".to_ascii_buffer())
	header.put_u32(FileAccess.COMPRESSION_ZSTD)
	header.put_u32(BLOCK_BYTES)
	header.put_u32(data.size())
	for packet in packets:header.put_u32(packet.size())
	var packed := header.data_array
	for packet in packets:packed.append_array(packet)
	packed.append_array("RSCC".to_ascii_buffer())
	return packed
