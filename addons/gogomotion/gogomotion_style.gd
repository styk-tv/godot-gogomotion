class_name GogomotionStyle
extends CanvasLayer
## Draws a scene of simple shapes in a style: `style.noir: on style(noir) look.surface = black_white, …`.
## Give it the camera and the player and tell it once per picture where things stand. A style is three passes.
## Each event `surface`, `light` and `finish` shows one more of them, `return` takes them away again.
##
## In a game a style is more often there at once and gives way to another. Set `at_once`: each event `style(noir)`
## then wipes all three passes over what was there before, as fast as a sentence moves `look.wipe`. With `keeps`
## the camera's own picture lies over it, for lines, sparks and coloured light. `look.dark` 1 leaves only a circle
## of `look.reach` around the first body.

const SURFACES := ["", "warm", "flat_color", "black_white", "detail", "clay", "cyanotype", "limited", "four_tone", "spot_color", "silver", "gel", "shadow_mass"]
const LIGHTS := ["", "cel", "curved_limbs", "hard_shadow", "lighting", "soft_light", "contour", "pixelated", "ordered_dither", "flat_shadow", "mirror", "refraction", "carved_light"]
const FINISHES := ["", "ink", "stretchy", "gobo_rim", "fog_grade", "stop_motion", "drafting_grid", "sprite_walk", "chunky", "graphic_outline", "iridescent", "elastic", "rough_ink"]
const STEPS := ["return", "surface", "light", "finish"]
const LIT := 1 << 18 # the layers of the two helper pictures
const BENT := 1 << 19
const MOST_PANES := 24 # as many as the shader has room for

var camera: Camera3D
var player: GogomotionPlayer: set = follow
var at_once := false
var keeps := false
var night := false ## Light lines on black where a style would print dark on paper.
var fine := 2.0 ## Points of the helper pictures for each point of the screen.
var stands_out := 0.0 ## How much of its own colour the first body keeps in every style, so that it is never lost.
var panes: Array[Pane] = [] ## Rectangles with a style of their own, at most MOST_PANES. The later lies over the earlier.
var far := 60.0 ## How far they see. A flat camera spreads its shadows over all it could see.

var _left: Variant = null # the passes of the style before, while `at_once` wipes them away
var _fresh := 0 # how many passes show left of the wipe
var _stale := 0 # and right of it
var _eyes: Array[Camera3D] = []
var _views: Array[SubViewport] = []
var _paint := ShaderMaterial.new()
var _paper := Node2D.new()


## A rectangle in the world that is seen in another style than all around it: a wing that is still a plan beside walls of stone.
## It listens to a player of its own, so `style(noir)` sent there wipes only this one over, as fast as `look.wipe` says.
class Pane:
	var player: GogomotionPlayer
	var at := Transform3D.IDENTITY ## Its middle, and which way its sides run.
	var half := Vector2.ONE ## Half as wide and half as high.
	var light := 1.0 ## Below 1 it lies in the shade.
	var _left := Vector3i.ZERO
	var _shows := false

	func _init(whom: GogomotionPlayer) -> void:
		player = whom
		player.raised.connect(func(event: String, _detail: String) -> void:
			if event == "style": # heard before the sentence gives the new names
				_left = GogomotionStyle.numbers(player, 3 if _shows else 0)
				_shows = true)

	## Shows all of the style that was named last, without a wipe.
	func settle() -> void:
		_left = GogomotionStyle.numbers(player, 3)


func _init(through: Camera3D) -> void:
	camera = through
	layer = -1
	_paint.shader = preload("style.gdshader")
	_paper.material = _paint
	add_child(_paper)
	camera.cull_mask &= ~(LIT | BENT)
	var dark := Environment.new()
	dark.background_mode = Environment.BG_COLOR
	dark.background_color = Color.BLACK
	for only: int in [LIT, BENT]:
		var view := SubViewport.new()
		view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		var eye := Camera3D.new()
		eye.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF # it is put where the camera is seen, once per picture
		eye.cull_mask = only
		eye.environment = dark
		eye.current = true
		view.add_child(eye)
		add_child(view)
		_views.append(view)
		_eyes.append(eye)
	_paint.set_shader_parameter("lit", _views[0].get_texture())
	_paint.set_shader_parameter("bent", _views[1].get_texture())


## The lamp of the styles. Only the helper pictures see it.
static func lamp() -> DirectionalLight3D:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, -48.0, 0.0)
	sun.layers = LIT
	sun.light_cull_mask = LIT
	sun.light_energy = 1.0
	sun.directional_shadow_max_distance = 45.0
	sun.shadow_blur = 0.6
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	return sun


## Every mesh gets two silent twins that only the helper pictures see. `number` 1 is the floor, 2 to 8 are bodies.
static func add(mesh: MeshInstance3D, number: int) -> void:
	for i in 2:
		var twin := MeshInstance3D.new()
		twin.mesh = mesh.mesh
		twin.layers = [LIT, BENT][i]
		twin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if i == 0 and number > 1 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var paint := ShaderMaterial.new()
		paint.shader = [preload("style_lit.gdshader"), preload("style_bent.gdshader")][i]
		@warning_ignore("incompatible_ternary")
		paint.set_shader_parameter(["even", "number"][i], number == 1 if i == 0 else float(number))
		twin.material_override = paint
		mesh.add_child(twin)


## The colours of the bodies from number 2 on, as they are without a style. `haze` above 0 lets one sink into the ground.
func colors(of: Array, haze: Array = []) -> void:
	var sunk := PackedFloat32Array()
	sunk.resize(8)
	for i in haze.size(): sunk[i] = haze[i]
	_paint.set_shader_parameter("haze", sunk)
	var plain := PackedVector3Array()
	plain.resize(8)
	for i in of.size():
		var c: Color = of[i].srgb_to_linear()
		plain[i] = Vector3(c.r, c.g, c.b)
	_paint.set_shader_parameter("bodies", plain)


func follow(whom: GogomotionPlayer) -> void:
	player = whom
	_fresh = 0
	_stale = 0
	player.raised.connect(func(event: String, _detail: String) -> void:
		if at_once:
			if event == "style": # heard before the sentence gives the new names
				_left = _numbers(_fresh)
				_fresh = 3
		elif event in STEPS:
			_stale = _fresh
			_fresh = STEPS.find(event))


## Shows all of the style that was named last, without a wipe.
func settle() -> void:
	_left = null
	_stale = _fresh


## The name of the finish while it shows, and how much of it does: ["elastic", 1.0].
func finishing() -> Array:
	var much: float = player.value("look.wipe")
	if _fresh != 3: much = 1.0 - much if _stale == 3 else 0.0
	return [player.value("look.finish") if much > 0.0 else "", much]


## With look.fps = 12hz pictures are held for a twelfth of a second once the finish shows.
func held(time: float) -> float:
	var fps: float = player.value("look.fps")
	return floorf(time * fps + 0.001) / fps if fps > 0.0 and _fresh == 3 else time


func _numbers(passes: int) -> Vector3i:
	return numbers(player, passes)


static func numbers(whose: GogomotionPlayer, passes: int) -> Vector3i:
	var found := Vector3i.ZERO
	for i in passes:
		found[i] = maxi(0, [SURFACES, LIGHTS, FINISHES][i].find(whose.value(["look.surface", "look.light", "look.finish"][i])))
	return found


## Once for each picture, when the camera stands where it will. `stand` is a place on the floor among the bodies,
## `places` are their middles; the first one's circle stays light in the dark.
func update(time: float, places: Array, stand := Vector3.ZERO) -> void:
	var size := camera.get_viewport().get_visible_rect().size
	for i in 2:
		_views[i].size = Vector2i(size * fine)
		var eye := _eyes[i]
		eye.far = far
		eye.global_transform = camera.get_global_transform_interpolated() if camera.is_physics_interpolated_and_enabled() else camera.global_transform
		eye.projection = camera.projection
		eye.fov = camera.fov
		eye.size = camera.size
		eye.h_offset = camera.h_offset
		eye.v_offset = camera.v_offset
		if eye.projection == Camera3D.PROJECTION_ORTHOGONAL: # nearer looks the same and gives sharper shadows
			eye.global_position += eye.global_basis.z * (20.0 - (camera.global_position - stand).dot(camera.global_basis.z))
		eye.force_update_transform()
	RenderingServer.canvas_item_clear(_paper.get_canvas_item()) # at once: a node would draw itself only with the next main loop
	RenderingServer.canvas_item_add_rect(_paper.get_canvas_item(), Rect2(Vector2.ZERO, size), Color.WHITE)
	_paint.set_shader_parameter("size", size)
	_paint.set_shader_parameter("moment", time)
	var seen := PackedVector2Array()
	seen.resize(8)
	for i in places.size():
		seen[i] = camera.unproject_position(places[i])
	_paint.set_shader_parameter("places", seen)
	_paint.set_shader_parameter("ground_line", camera.unproject_position(stand).y / size.y)
	_paint.set_shader_parameter("fresh", _numbers(_fresh))
	_paint.set_shader_parameter("stale", _numbers(_stale) if _left == null else _left)
	_paint.set_shader_parameter("wipe", player.value("look.wipe") if _fresh != _stale or _left != null else 1.0)
	_paint.set_shader_parameter("keeps", keeps)
	_paint.set_shader_parameter("night", night)
	_paint.set_shader_parameter("stands_out", stands_out)
	_paint.set_shader_parameter("dark", player.value("look.dark"))
	_paint.set_shader_parameter("reach", player.value("look.reach") * _points_at(stand) if player.value("look.dark") > 0.0 else 1.0)
	_show_panes()


func _show_panes() -> void:
	var across := PackedVector3Array()
	var up := PackedVector3Array()
	var fresh := PackedInt32Array()
	var stale := PackedInt32Array()
	var wipes := PackedFloat32Array()
	var lights := PackedFloat32Array()
	for one in panes.slice(0, MOST_PANES):
		var middle := camera.unproject_position(one.at.origin)
		var x := camera.unproject_position(one.at * Vector3(one.half.x, 0, 0)) - middle
		var y := camera.unproject_position(one.at * Vector3(0, one.half.y, 0)) - middle
		var area := x.cross(y)
		if absf(area) < 1.0: # seen from its edge
			continue
		across.append(Vector3(y.y, -y.x, middle.cross(y) * -1.0) / area)
		up.append(Vector3(-x.y, x.x, middle.cross(x)) / area)
		var named := numbers(one.player, 3)
		fresh.append_array([named.x, named.y, named.z])
		stale.append_array([one._left.x, one._left.y, one._left.z])
		wipes.append(one.player.value("look.wipe"))
		lights.append(one.light)
	_paint.set_shader_parameter("panes", across.size())
	if across.is_empty():
		return
	across.resize(MOST_PANES)
	up.resize(MOST_PANES)
	fresh.resize(MOST_PANES * 3)
	stale.resize(MOST_PANES * 3)
	wipes.resize(MOST_PANES)
	lights.resize(MOST_PANES)
	_paint.set_shader_parameter("pane_x", across)
	_paint.set_shader_parameter("pane_y", up)
	_paint.set_shader_parameter("pane_fresh", fresh)
	_paint.set_shader_parameter("pane_stale", stale)
	_paint.set_shader_parameter("pane_wipe", wipes)
	_paint.set_shader_parameter("pane_light", lights)


## How many points of the screen one u takes up there.
func _points_at(place: Vector3) -> float:
	return camera.unproject_position(place).distance_to(camera.unproject_position(place + camera.global_basis.x))
