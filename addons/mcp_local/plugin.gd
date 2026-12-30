@tool
extends EditorPlugin
## Makes .mcp.json the one place that sets up both ends. godot_ai starts its server with
## the Python named there instead of its own launcher (which needs uv), and without
## telemetry if the file says so. Must stay before godot_ai in the plugin list.
## Everything here lasts only as long as this editor; no setting is written.

const SERVER := "godot-ai"
const PORTS := {"--port": ["godot_ai/http_port", 8642], "--ws-port": ["godot_ai/ws_port", 9500]}
const DROPPED := "godot_ai/excluded_domains"

var _games := Games.new()


func _enter_tree() -> void:
	var entry := _find_entry()
	if entry.is_empty():
		print("[mcp] no .mcp.json with a server \"%s\" in this folder or above it" % SERVER)
	else:
		_apply(entry)
	if _unseen():
		scene_changed.connect(_show)
		add_debugger_plugin(_games)
		_make_room.call_deferred()
		_end_with_look()


func _exit_tree() -> void:
	if _unseen():
		remove_debugger_plugin(_games)


func _find_entry() -> Dictionary:
	var dir := ProjectSettings.globalize_path("res://").trim_suffix("/")
	while true:
		var file := dir.path_join(".mcp.json")
		if FileAccess.file_exists(file):
			var known: Variant = JSON.parse_string(FileAccess.get_file_as_string(file))
			if known is Dictionary and known.get("mcpServers", {}).has(SERVER):
				return known.mcpServers[SERVER]
		if dir == dir.get_base_dir():
			return {}
		dir = dir.get_base_dir()
	return {}


func _apply(entry: Dictionary) -> void:
	var args: Array = entry.get("args", [])
	if "--disable-telemetry" in args:
		OS.set_environment("GODOT_AI_DISABLE_TELEMETRY", "true")
	var python := _expand(entry.get("command", ""))
	if not python.get_file().begins_with("python"):
		pass # another launcher, such as uvx: godot_ai looks after itself
	elif FileAccess.file_exists(python):
		OS.set_environment("GODOT_AI_VENV_PYTHON", python)
	else:
		push_warning("[mcp] .mcp.json names a Python that is not there: " + python)
	var settings := EditorInterface.get_editor_settings()
	for flag: String in PORTS:
		var at := args.find(flag)
		var wanted := int(args[at + 1]) if at >= 0 else int(PORTS[flag][1])
		var key: String = PORTS[flag][0]
		var used := int(settings.get_setting(key)) if settings.has_setting(key) else int(PORTS[flag][1])
		if wanted != used:
			push_warning("[mcp] %s is %d in .mcp.json but %d in the editor settings (%s): they will not find each other" % [flag, wanted, used, key])
	var at_drop := args.find("--exclude-domains")
	var there := _names(args[at_drop + 1] if at_drop >= 0 else "")
	var here := _names(settings.get_setting(DROPPED) if settings.has_setting(DROPPED) else "")
	if there != here:
		push_warning("[mcp] --exclude-domains is %s in .mcp.json but %s in the editor settings (%s): the server will refuse the assistant" % [there, here, DROPPED])


func _names(list: String) -> PackedStringArray:
	var names := list.replace(" ", "").split(",", false)
	names.sort()
	return names


func _expand(text: String) -> String:
	for found in RegEx.create_from_string("\\$\\{(\\w+)\\}").search_all(text):
		text = text.replace(found.get_string(), OS.get_environment(found.get_string(1)))
	return text


## look.py started this editor off screen, and listens on the port named there.
func _unseen() -> bool:
	return OS.has_environment("LOOK_UNSEEN")


## A view that was never open has no size, and pictures of it would be empty.
func _make_room() -> void:
	for screen: String in ["2D", "3D"]:
		EditorInterface.set_main_screen_editor(screen)
		for i in 3:
			await get_tree().process_frame
	_show(EditorInterface.get_edited_scene_root())


## Nobody could close an editor without a window, so it goes when look.py is gone, even if that was killed.
func _end_with_look() -> void:
	var line := StreamPeerTCP.new()
	line.connect_to_host("127.0.0.1", int(OS.get_environment("LOOK_UNSEEN")))
	while line.get_status() in [StreamPeerTCP.STATUS_CONNECTING, StreamPeerTCP.STATUS_CONNECTED]:
		await get_tree().create_timer(1.0).timeout
		line.poll()
		line.get_partial_data(1024) # an end is only noticed once everything before it was read
	EditorInterface.stop_playing_scene()
	get_tree().quit()


## Godot only draws the view that is open. Nobody is here to click on 2D or 3D.
func _show(root: Node) -> void:
	hide_bottom_panel() # it opens with every run and takes half the view
	if root:
		EditorInterface.set_main_screen_editor("2D" if root is CanvasItem else "3D")


## Games started by an off-screen editor stay off screen too.
func _run_scene(_scene: String, args: PackedStringArray) -> PackedStringArray:
	if _unseen():
		args.append_array(["--embedded", "--wid", "1", "--max-fps", "60"])
	return args


## With OpenGL an off-screen game has no picture before it was told its size.
class Games extends EditorDebuggerPlugin:
	func _setup_session(id: int) -> void:
		var session := get_session(id)
		session.started.connect(func() -> void: session.send_message("embed:window_size", [_size()]))

	func _size() -> Vector2i:
		var size := Vector2i.ZERO
		for axis in 2:
			var side: String = ["width", "height"][axis]
			size[axis] = ProjectSettings.get_setting("display/window/size/window_%s_override" % side, 0)
			if size[axis] == 0:
				size[axis] = ProjectSettings.get_setting("display/window/size/viewport_" + side)
		return size
