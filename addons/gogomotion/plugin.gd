@tool
extends EditorPlugin
## Packs the sentences into exported games. Godot leaves out files of a kind it does not know, and then nothing moves.

var _packer := Packer.new()


func _enter_tree() -> void:
	add_export_plugin(_packer)


func _exit_tree() -> void:
	remove_export_plugin(_packer)


## Every .gogomotion file of the project goes along, the library's words.txt, and a words.txt that lies beside sentences.
class Packer extends EditorExportPlugin:
	const WORDS := "words.txt"

	func _get_name() -> String:
		return "gogomotion"

	func _export_begin(_features: PackedStringArray, _is_debug: bool, _path: String, _flags: int) -> void:
		_pack("res://addons/gogomotion".path_join(WORDS))
		_look_in("res://")

	func _look_in(folder: String) -> void:
		var files := DirAccess.get_files_at(folder)
		if ".gdignore" in files or FileAccess.file_exists(folder.path_join(".gdignore")):
			return
		var found := false
		for file in files:
			if file.get_extension() == "gogomotion":
				_pack(folder.path_join(file))
				found = true
		if found and WORDS in files:
			_pack(folder.path_join(WORDS))
		for inner in DirAccess.get_directories_at(folder):
			if not inner.begins_with("."):
				_look_in(folder.path_join(inner))

	func _pack(path: String) -> void:
		add_file(path, FileAccess.get_file_as_bytes(path), false)
