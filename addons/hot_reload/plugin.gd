@tool
extends EditorPlugin
## Editor half. Godot only looks for external changes when its window regains
## focus; this polls instead, and sends what changed to the running game.

const POLL_SEC := 0.15
const TEXT_TYPES: Array[String] = ["gd", "tscn", "tres", "gdshader", "gdshaderinc"]
const SELF_PATH := "res://addons/hot_reload/plugin.gd"
const SKIP_DIR := "res://addons/godot_ai" # not ours, and it updates itself

var _debugger := EditorDebuggerPlugin.new()
var _seen := {} # path -> {mtime, md5} of the version last handled
var _settling := {} # path -> md5 seen once; handled when it is seen twice
var _broken := {} # scripts that did not compile, retried with the next change
var _first_poll := true


func _enter_tree() -> void:
	add_debugger_plugin(_debugger)
	scene_saved.connect(_on_scene_saved)
	var fs := EditorInterface.get_resource_filesystem()
	fs.resources_reimported.connect(_on_reimported)
	var timer := Timer.new()
	timer.wait_time = POLL_SEC
	timer.autostart = true
	timer.timeout.connect(_poll)
	add_child(timer)


func _exit_tree() -> void:
	remove_debugger_plugin(_debugger)
	EditorInterface.get_resource_filesystem().resources_reimported.disconnect(_on_reimported)


func _poll() -> void:
	var fs := EditorInterface.get_resource_filesystem()
	if fs.is_scanning():
		return
	var files: Array[String] = []
	_collect("res://", files)
	var changed: Array[String] = []
	var added := false
	for path in files:
		if not _seen.has(path):
			_remember(path)
			added = true
		elif _has_settled_change(path):
			changed.append(path)
	if _first_poll:
		_first_poll = false
		print("[hot] watching %d files" % files.size())
		return
	if added:
		fs.scan() # imports new assets and registers new class_names
	if not changed.is_empty():
		_handle(changed)


func _collect(dir: String, into: Array[String]) -> void:
	for file in DirAccess.get_files_at(dir):
		var path := dir.path_join(file)
		if path != SELF_PATH and (file.get_extension() in TEXT_TYPES or FileAccess.file_exists(path + ".import")):
			into.append(path)
	for sub in DirAccess.get_directories_at(dir):
		var path := dir.path_join(sub)
		if not sub.begins_with(".") and path != SKIP_DIR and not FileAccess.file_exists(path.path_join(".gdignore")):
			_collect(path, into)


## File times only have one-second precision, so recent files are compared by
## content. A change counts once two polls agree, to skip half-written files.
func _has_settled_change(path: String) -> bool:
	var mtime := FileAccess.get_modified_time(path)
	if mtime == _seen[path].mtime and Time.get_unix_time_from_system() - mtime > 2.0:
		return false
	var md5 := FileAccess.get_md5(path)
	if md5.is_empty():
		return false
	if md5 == _seen[path].md5:
		_seen[path].mtime = mtime
		_settling.erase(path)
		return false
	if _settling.get(path) != md5:
		_settling[path] = md5
		return false
	_remember(path)
	return true


func _remember(path: String) -> void:
	_settling.erase(path)
	_seen[path] = {mtime = FileAccess.get_modified_time(path), md5 = FileAccess.get_md5(path)}


func _handle(changed: Array[String]) -> void:
	var scripts: Array[String] = []
	var scenes: Array[String] = []
	var resources: Array[String] = []
	var sources := PackedStringArray()
	for path in changed:
		match path.get_extension():
			"gd": scripts.append(path)
			"tscn": scenes.append(path)
			"tres", "gdshader", "gdshaderinc": resources.append(path)
			_: sources.append(path)
	_send("hot_reload:resources", resources)
	for path in _scripts_using(resources):
		if path not in scripts:
			scripts.append(path)
	if not scripts.is_empty():
		# Same message the editor sends for "Synchronize Script Changes".
		_send("reload_scripts", _compiling(scripts))
	_send("hot_reload:scenes", scenes)
	_refresh_open_scenes(scenes)
	if not sources.is_empty():
		EditorInterface.get_resource_filesystem().reimport_files(sources)


## Returns the scripts that compile. A broken script would stop the running game
## in the debugger, so it is held back until it is fixed.
func _compiling(scripts: Array[String]) -> Array[String]:
	var todo := scripts.duplicate()
	for path: String in _broken:
		if path not in todo and FileAccess.file_exists(path):
			todo.append(path)
	_broken.clear()
	var good: Array[String] = []
	# Second pass: a script can depend on another one changed at the same time.
	for attempt in 2:
		for path: String in todo.duplicate():
			var script := load(path) as GDScript
			if script == null:
				continue
			script.source_code = FileAccess.get_file_as_string(path)
			if script.reload(true) == OK:
				good.append(path)
				todo.erase(path)
	for path: String in todo:
		_broken[path] = true
		push_warning("[hot] held back, does not compile: ", path)
	return good


## `const X = preload("x.tres")` bakes the values of x into the compiled script,
## so scripts that mention a changed .tres have to be compiled again.
func _scripts_using(resources: Array[String]) -> Array[String]:
	var names: Array[String] = []
	for path in resources:
		if path.get_extension() == "tres":
			names.append(path)
			var uid := ResourceLoader.get_resource_uid(path)
			if uid != ResourceUID.INVALID_ID:
				names.append(ResourceUID.id_to_text(uid))
	var found: Array[String] = []
	if names.is_empty():
		return found
	for path: String in _seen:
		if path.get_extension() != "gd" or not FileAccess.file_exists(path):
			continue
		var source := FileAccess.get_file_as_string(path)
		if names.any(func(n: String) -> bool: return source.contains(n)):
			found.append(path)
	return found


func _refresh_open_scenes(scenes: Array[String]) -> void:
	var unsaved := EditorInterface.get_unsaved_scenes()
	for path in EditorInterface.get_open_scenes():
		if path in scenes:
			if path in unsaved:
				print("[hot] open scene has unsaved edits, left alone: ", path)
			else:
				EditorInterface.reload_scene_from_path(path)


func _on_reimported(paths: PackedStringArray) -> void:
	_send("hot_reload:resources", Array(paths))


## Scenes saved in the editor already reach the game through live editing.
func _on_scene_saved(path: String) -> void:
	_remember(path)


func _send(message: String, paths: Array) -> void:
	if paths.is_empty():
		return
	for session: EditorDebuggerSession in _debugger.get_sessions():
		if session.is_active():
			session.send_message(message, paths)
			print("[hot] ", message, " ", paths)
