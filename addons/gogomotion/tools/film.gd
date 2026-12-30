class_name GogomotionFilm
extends RefCounted
## Films a running scene into files without a window. Put the scene into `view` and run with --fixed-fps.
## Films always play at 60 pictures a second: with --fixed-fps 240 they show everything four times slower.

const SHOWN := 60.0

var view := SubViewport.new()
var every := 1 ## Only one of so many pictures is taken, and only that one is drawn: the film runs so many times as fast.
var _count := 0
var _ffmpeg := ""
var _writer: FileAccess
var _tree: SceneTree


func _init(tree: SceneTree, ffmpeg: String, out := "", size := Vector2i(1280, 800)) -> void:
	_tree = tree
	_ffmpeg = ffmpeg
	view.size = size
	view.msaa_3d = Viewport.MSAA_4X
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	tree.root.add_child(view)
	if out:
		start(out)


func start(out: String) -> void:
	_writer = OS.execute_with_pipe(_ffmpeg, ["-loglevel", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", "%dx%d" % [view.size.x, view.size.y], "-r", str(SHOWN), "-i", "-",
		"-c:v", "libx264", "-preset", "veryfast", "-crf", "20", "-g", "10", "-pix_fmt", "yuv420p", "-movflags", "+faststart", out]).stdio
	_tree.process_frame.connect(_shot) # the last picture, complete now: places between ticks are worked out after _process


func _shot() -> void:
	_count += 1
	if every > 1:
		var all: Array = [view] + view.find_children("*", "SubViewport", true, false)
		for one: SubViewport in all: one.render_target_update_mode = SubViewport.UPDATE_DISABLED if _count % every else SubViewport.UPDATE_ONCE
		if _count % every: return
	RenderingServer.force_draw(false, 1.0 / SHOWN)
	var picture := view.get_texture().get_image()
	picture.convert(Image.FORMAT_RGB8)
	_writer.store_buffer(picture.get_data())


func close() -> void:
	if _writer:
		_tree.process_frame.disconnect(_shot)
		_writer.close()
		_writer = null
