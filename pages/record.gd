extends SceneTree
## Plays the scenes of the catalog with the real library, films them and writes down what happened in every tick.
##
##     godot --fixed-fps 60 --path . --script <copy of this file> -- <scenes.json> <folder for films> <folder for traces> <ffmpeg or -> <dark or light> [name ...]
##
## pages/make.mjs calls it. Without a graphics card it still writes the traces.

const SIZE := Vector2i(1120, 560)
const CROWD := ["many"]

var _shapes: GogomotionShapes
var _motion: Gogomotion
var _world: Node3D
var _eye: Camera3D
var _target: MeshInstance3D
var _acts: Array = []
var _rows: Array = []
var _events: Array = []
var _tick := -1
var _spec := {}
var _crowd: GogomotionCrowd
var _style: GogomotionStyle
var _light := false


func _initialize() -> void:
	_go()


static func v(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


static func l(a: Vector3) -> Array:
	return [snappedf(a.x, 1e-5), snappedf(a.y, 1e-5), snappedf(a.z, 1e-5)]


func _go() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	var all: Array = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var drawn := DisplayServer.get_name() != "headless" and args[3] != "-"
	_light = args.size() > 4 and args[4] == "light"
	if _light: # the grounds are those of site.css, so that a film has no edge in the page
		GogomotionShapes.GROUND = Color("DFE3E6")
		GogomotionShapes.SHAPE = Color("4A5158")
		GogomotionShapes.LINE = Color("6F7880")
		GogomotionShapes.TENSION = Color("DD6200")
	physics_frame.connect(_before)
	for spec: Dictionary in all:
		if args.size() > 5 and not spec.name in args.slice(5): continue
		if drawn or not spec.get("shader", false):
			await _play(spec, args[1], args[2], args[3] if drawn else "")
	quit()


func _play(spec: Dictionary, films: String, traces: String, ffmpeg: String) -> void:
	_spec = spec
	var film := GogomotionFilm.new(self, ffmpeg, "", SIZE)
	film.view.own_world_3d = true
	film.view.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF # a picture shows its own tick
	_world = Node3D.new()
	film.view.add_child(_world)
	_build(spec)
	_tick = -1
	_rows = []
	_events = []
	if spec.has("crowd"): _build_crowd(spec)
	else:
		_motion.player.raised.connect(func(e: String, d: String) -> void: _events.append([snappedf(_motion.player.clock, 1e-5), e, d]))
		while _motion._wait > 0: await process_frame
	if spec.has("crowd"): await process_frame
	_acts = spec.get("acts", []).duplicate(true)
	_acts.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	_note()
	if ffmpeg:
		for i in 3: RenderingServer.force_draw(false) # the first pictures of a new view are not whole yet
		film.start("%s/%s.mp4" % [films, spec.name])
	_tick = 0
	var ticks := roundi(spec.seconds * 60.0)
	while _tick < ticks: await process_frame
	await process_frame # the last picture
	film.close()
	_tick = -1
	FileAccess.open("%s/%s.json" % [traces, spec.name], FileAccess.WRITE).store_string(JSON.stringify({rows = _rows, events = _events}))
	print("recorded ", spec.name, " ", _rows.size())
	film.view.free()
	_crowd = null
	_style = null


## Runs before anything else in a tick: first what the last one led to is written down, then the hands move.
func _before() -> void:
	if _tick < 0: return
	if _tick > 0: _note()
	var t := _tick / 60.0
	_tick += 1
	while _acts and _acts[0][0] <= t + 1e-6: _act(_acts.pop_front())
	if _crowd:
		_crowd.clock = _tick / 60.0
		_crowd.show_now()
		if _spec.has("eye_from"):
			var k := smoothstep(0.0, 1.0, t / float(_spec.seconds))
			_eye.position = v(_spec.eye_from).lerp(v(_spec.eye_to), k)
			_eye.look_at(v(_spec.look))
	if _style: _style.update.call_deferred(t, [_motion.body.global_position + Vector3.UP * 0.5], Vector3.ZERO)


func _act(a: Array) -> void:
	match a[1]:
		"send":
			if _crowd: _crowd.send_all(a[2])
			else: _motion.send(a[2], a[3] if a.size() > 3 else "", a[4] if a.size() > 4 else 0.0)
		"wave": _crowd.send_from(a[2], v(a[3]), a[4], a[5])
		"one": _crowd.send(a[2], int(a[3]))
		"play": _motion.player.play(a[2])
		"signal": _motion.player.signals[a[2]] = a[3]
		"state": _motion.player.states[a[2]] = a[3]
		"aim": _motion.aim = v(a[2])
		"push": _motion.player.push("actor", v(a[2]))
		"put": _motion.player.base[a[2]] = v(a[3]) if a[3] is Array else a[3]


func _note() -> void:
	if _crowd:
		_rows.append([])
		return
	var p := _motion.player
	var held := _motion.looks.transform
	var row := {t = snappedf(p.clock, 1e-6), pos = l(p.value("actor.pos")), vel = l(p.velocity_of("actor")), pose = [l(held.basis.x), l(held.basis.y), l(held.basis.z), l(held.origin + _motion.body.global_position)],
		eye = l(_eye.global_position), look = l(_eye.global_basis.z), open = 2.0 * atan(_motion._opens.y), up = p.has_state("air"), thrown = p.emitted.size()}
	for key: String in _spec.get("keys", []):
		var got: Variant = p.signals.get(key.trim_prefix("signal."), 0.0) if key.begins_with("signal.") else p.value(key)
		row[key] = l(got) if got is Vector3 else got
	_rows.append(row)


# --- the place --------------------------------------------------------------

func _build(spec: Dictionary) -> void:
	var sky := WorldEnvironment.new()
	sky.environment = Environment.new()
	sky.environment.background_mode = Environment.BG_COLOR
	sky.environment.background_color = GogomotionShapes.GROUND
	sky.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.environment.ambient_light_color = Color.WHITE
	sky.environment.ambient_light_energy = 0.26
	_world.add_child(sky)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52.0, 28.0, 0.0)
	sun.light_energy = 1.05
	_world.add_child(sun)
	if spec.has("crowd"): # low sun, long shadows, and the far rows sink into the ground
		sky.environment.ambient_light_energy = 0.12
		sun.rotation_degrees = Vector3(-34.0, 58.0, 0.0)
		sun.light_energy = 0.95
		if _light: # pale blocks, or so many of them would make the picture dark again
			sky.environment.ambient_light_energy = 0.3
			sun.light_energy = 0.52
		sun.shadow_enabled = true
		sun.directional_shadow_max_distance = 90.0
		sky.environment.fog_enabled = true
		sky.environment.fog_mode = Environment.FOG_MODE_DEPTH
		sky.environment.fog_light_color = GogomotionShapes.GROUND
		sky.environment.fog_light_energy = 1.0
		sky.environment.fog_depth_begin = v(spec.eye).length()
		sky.environment.fog_depth_end = v(spec.eye).length() * 1.75
	_shapes = GogomotionShapes.new()
	_world.add_child(_shapes)
	_shapes.begin_drawing()
	for b: Dictionary in spec.get("boxes", []):
		var turned := Basis.IDENTITY
		if b.has("turn"): turned = Basis({x = Vector3.RIGHT, y = Vector3.UP, z = Vector3.BACK}[b.turn[0]], deg_to_rad(b.turn[1]))
		var solid := StaticBody3D.new()
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		(shape.shape as BoxShape3D).size = v(b.size)
		solid.add_child(shape)
		solid.transform = Transform3D(turned, v(b.at))
		if b.has("name"): solid.set_meta("gogomotion", b.name)
		_world.add_child(solid)
		if not b.get("floor", false): _shapes.frame(v(b.at), v(b.size), GogomotionShapes.LINE, 1.0, 0.04, turned)
	if not spec.has("crowd"): _ruler(spec)
	_eye = Camera3D.new()
	var o: Dictionary = spec.get("motion", {})
	_eye.fov = o.get("fov", 30.0)
	_eye.far = 400.0
	_world.add_child(_eye)
	if spec.has("crowd"): return
	_motion = Gogomotion.new()
	var body := CharacterBody3D.new()
	var hull := CollisionShape3D.new()
	hull.shape = BoxShape3D.new()
	(hull.shape as BoxShape3D).size = Vector3(0.96, 0.66, 0.96)
	hull.position.y = 0.65
	body.add_child(hull)
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	mesh.position.y = 0.5
	mesh.material_override = _paint(GogomotionShapes.SHAPE)
	body.add_child(mesh)
	body.position = v(spec.get("start", [0, 0, 0]))
	_world.add_child(body)
	_motion.body = body
	_motion.looks = mesh
	_motion.camera = _eye
	_motion.aim = v(spec.get("aim", [1, 0, 0]))
	for key: String in ["gravity", "top_speed", "pitch", "yaw", "away", "above", "follows"]:
		if o.has(key): _motion.set(key, o[key])
	if o.has("look"): _motion.look = v(o.look)
	if spec.has("target"):
		_target = MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.outer_radius = 0.855
		torus.inner_radius = 0.75
		_target.mesh = torus
		var holder := Node3D.new()
		holder.position = v(spec.target)
		_target.mesh = null
		var ring := MeshInstance3D.new()
		ring.mesh = torus
		ring.rotation.x = PI * 0.5
		ring.position.y = 0.6
		ring.material_override = _paint(GogomotionShapes.TENSION, true)
		holder.add_child(ring)
		_world.add_child(holder)
		_motion.target = holder
	for name: String in spec.get("places", {}):
		var p: Variant = spec.places[name]
		_motion.places[name] = AABB(v(p.at), v(p.size)) if p is Dictionary else v(p)
	for name: String in spec.get("marks", []):
		_shapes.ball(v(spec.places[name]), 0.22, GogomotionShapes.LINE)
	var path := OS.get_temp_dir().path_join("catalog_%d.gogomotion" % OS.get_process_id())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(spec.say + "\n")
	file.close()
	_motion.setup = [path]
	_motion.reloaded.connect(func(errors: PackedStringArray) -> void: if errors: printerr(spec.name, ": ", "\n".join(errors)))
	if spec.has("style"):
		_style = GogomotionStyle.new(_eye)
		_style.at_once = true
		_style.colors([Color("C9CDD2"), Color("FF8A1F")])
		_eye.add_child(_style)
		_world.add_child(GogomotionStyle.lamp())
		var ground := MeshInstance3D.new()
		var plate := BoxMesh.new()
		plate.size = Vector3(60, 1, 9)
		ground.mesh = plate
		ground.position.y = -0.5
		ground.layers = 0
		_world.add_child(ground)
		GogomotionStyle.add(ground, 1)
		GogomotionStyle.add(mesh, 2)
		mesh.layers = 0
		_shapes.visible = false
		_style.follow(_motion.player)
	_world.add_child(_motion)
	_shapes.end_drawing()


## The floor with a mark for every u and a longer one for every five; seen from above a grid.
func _ruler(spec: Dictionary) -> void:
	if spec.get("motion", {}).get("pitch", 0.0) > 30.0:
		for x in range(-14, 15): _shapes.box(Vector3(x, -0.02, 0), Vector3(0.02, 0.02, 14), GogomotionShapes.LINE, 0.42 if x % 5 == 0 else 0.16)
		for z in range(-7, 8): _shapes.box(Vector3(0, -0.02, z), Vector3(28, 0.02, 0.02), GogomotionShapes.LINE, 0.42 if z % 5 == 0 else 0.16)
		return
	for b: Dictionary in spec.get("boxes", []):
		if not b.get("floor", false): continue
		var from: float = b.at[0] - b.size[0] * 0.5
		var to: float = b.at[0] + b.size[0] * 0.5
		var top: float = b.at[1] + b.size[1] * 0.5
		var deep: float = b.get("deep", 1.6) * 0.5
		var mid: float = b.at[2]
		for z: float in [-deep, deep]:
			_shapes.box(Vector3((from + to) * 0.5, top - 0.02, mid + z), Vector3(to - from, 0.035, 0.035), GogomotionShapes.LINE, 0.8)
		for x: float in [from, to]:
			if absf(x) < 60.0: _shapes.box(Vector3(x, top - 0.02, mid), Vector3(0.035, 0.035, deep * 2.0), GogomotionShapes.LINE, 0.8)
		for x in range(ceili(maxf(from, -40.0)), floori(minf(to, 60.0)) + 1):
			var long := 0.5 if x % 5 == 0 else 0.22
			_shapes.box(Vector3(x, top - 0.02, mid + deep + long * 0.5), Vector3(0.03, 0.03, long), GogomotionShapes.LINE, 0.8)


func _paint(color: Color, plain := false) -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = color
	paint.roughness = 1.0
	paint.metallic_specular = 0.0
	if plain: paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return paint


## Rows and columns of bodies: {crowd = {across, deep, gap, size, tall}}.
func _build_crowd(spec: Dictionary) -> void:
	_shapes.end_drawing()
	var about: Dictionary = spec.crowd
	var book := GogomotionBook.new()
	book.add_words("signal strength") # what is left of a wave where a body stands
	var path := OS.get_temp_dir().path_join("catalog_%d.gogomotion" % OS.get_process_id())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(spec.say + "\n")
	file.close()
	if not book.load_files([path]): printerr(spec.name, ": ", "\n".join(book.errors))
	_crowd = GogomotionCrowd.new()
	_crowd.runs = false
	_crowd.upright = about.get("upright", false)
	_world.add_child(_crowd)
	_crowd.use_book(book)
	var places := []
	var colors := []
	for i in int(about.across):
		for j in int(about.deep):
			places.append(Transform3D(Basis.IDENTITY, Vector3((i - (about.across - 1) * 0.5) * about.gap, 0, (j - (about.deep - 1) * 0.5) * about.gap)))
			colors.append((Color("F1F3F5") if _light and about.across * about.deep > 100 else GogomotionShapes.SHAPE).darkened(0.3 * float((i * 7 + j * 13) % 5) / 5.0))
	_crowd.fill(places, [v(about.size)], colors)
	_eye.position = v(spec.eye)
	_eye.look_at(v(spec.look))
