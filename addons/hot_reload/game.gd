extends Node
## Game half, an autoload. Does nothing unless the editor's debugger is attached.


func _ready() -> void:
	if EngineDebugger.is_active():
		EngineDebugger.register_message_capture("hot_reload", _on_message)


func _exit_tree() -> void:
	if EngineDebugger.has_capture("hot_reload"):
		EngineDebugger.unregister_message_capture("hot_reload")


func _on_message(message: String, paths: Array) -> bool:
	match message:
		"resources": _refresh_resources(paths) # now, before scripts recompile against them
		"scenes": _reload_scenes.call_deferred(paths)
		_: return false
	return true


## Updates the loaded instance in place, so everything using it changes too.
func _refresh_resources(paths: Array) -> void:
	for path: String in paths:
		var res := ResourceLoader.get_cached_ref(path)
		if res == null:
			continue
		if res is Shader or res is ShaderInclude:
			res.set("code", FileAccess.get_file_as_string(path))
		elif res is CompressedTexture2D:
			res.load(res.load_path)
		else:
			ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE)


## Restarts the current scene if it contains a changed scene. Node state is lost.
func _reload_scenes(paths: Array) -> void:
	for path: String in paths:
		if ResourceLoader.has_cached(path):
			ResourceLoader.load(path, "", ResourceLoader.CACHE_MODE_REPLACE)
	var current := get_tree().current_scene
	if current != null and _contains_any(current, paths):
		get_tree().reload_current_scene()


func _contains_any(node: Node, paths: Array) -> bool:
	if node.scene_file_path in paths:
		return true
	for child in node.get_children():
		if _contains_any(child, paths):
			return true
	return false
