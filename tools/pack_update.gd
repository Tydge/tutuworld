extends SceneTree
## Assemble the downloadable pack from Godot's exported resource ZIP.
## Compress binary scenes losslessly, keeping the native loader's paths and format.

var pack := PCKPacker.new()
var archive := ZIPReader.new()
var output_path: String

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
		if path.ends_with("/"):
			continue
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
	if DirAccess.make_dir_recursive_absolute(source.get_base_dir()) != OK:
		return false
	if path in ["scenes/jade_map.scn", "scenes/icefield_map.scn", "scenes/valley_map.scn", "scenes/seabreeze_home.scn", "assets/kart/jade.res"]:
		# Keep the serialized scene, including its embedded resource offsets, bit-for-bit.
		# Larger independently seekable blocks compress the baked meshes more efficiently.
		if not compact_scene(raw, source):
			return false
	else:
		var file := FileAccess.open(source, FileAccess.WRITE)
		if file == null or not file.store_buffer(raw):
			return false
		file.close()
	return pack.add_file("res://" + path, source) == OK

func compact_scene(original: PackedByteArray, destination: String) -> bool:
	const BLOCK_BYTES := 1048576
	if original.slice(0, 4).get_string_from_ascii() != "RSCC" or original.decode_u32(4) != FileAccess.COMPRESSION_ZSTD:
		return false
	var old_block := original.decode_u32(8)
	var total := original.decode_u32(12)
	var count := 1 + floori(float(total) / old_block)
	var offset := 16 + 4 * count
	var data := PackedByteArray()
	for index in count:
		var size := original.decode_u32(16 + index * 4)
		var expected := mini(old_block, total - data.size())
		if expected:
			var expanded := original.slice(offset, offset + size).decompress(expected, FileAccess.COMPRESSION_ZSTD)
			if expanded.size() != expected:
				return false
			data.append_array(expanded)
		offset += size
	if data.size() != total or offset != original.size() - 4:
		return false
	var file := FileAccess.open(destination, FileAccess.WRITE)
	if file == null:
		return false
	file.store_buffer(original.slice(0, 8))
	file.store_32(BLOCK_BYTES)
	file.store_32(total)
	var blocks: Array[PackedByteArray] = []
	for start in range(0, total + 1, BLOCK_BYTES):
		var packed := data.slice(start, mini(total, start + BLOCK_BYTES)).compress(FileAccess.COMPRESSION_ZSTD)
		file.store_32(packed.size())
		blocks.append(packed)
	for block in blocks:
		if not file.store_buffer(block):
			return false
	return file.store_buffer("RSCC".to_ascii_buffer())
