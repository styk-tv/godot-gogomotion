extends Node3D
## Ten thousand bodies that answer the same sentences. A click or space sends a wave from that place, shift makes them hop.
## Left alone it plays by itself.

const SIDE := 100
const GAP := 1.9
const FILE := "res://addons/gogomotion/example/crowd.gogomotion"
const SHOW := [["hit", Vector2(-6, 22)], ["jump", Vector2(14, 8)], ["hit", Vector2(22, -4)], ["jump", Vector2(-14, 4)]]

var crowd := GogomotionCrowd.new()
var book := GogomotionBook.new()

var _cam := Camera3D.new()
var _next := 0.5
var _shown := 0
var _stamp := 0
var _since := 0.0


func _ready() -> void:
	var sky := WorldEnvironment.new()
	sky.environment = Environment.new()
	sky.environment.background_mode = Environment.BG_COLOR
	sky.environment.background_color = GogomotionShapes.GROUND
	sky.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.environment.ambient_light_color = Color.WHITE
	sky.environment.ambient_light_energy = 0.07
	sky.environment.fog_enabled = true
	sky.environment.fog_light_color = GogomotionShapes.GROUND
	sky.environment.fog_density = 0.016
	add_child(sky)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 62, 0)
	sun.light_energy = 0.85
	add_child(sun)
	_cam.fov = 38.0
	add_child(_cam)
	book.add_words("signal strength")
	add_child(crowd)
	crowd.upright = true
	_load()
	var places := []
	var sizes := []
	var colors := []
	for i in SIDE * SIDE:
		@warning_ignore("integer_division")
		var x := i % SIDE - SIDE / 2
		@warning_ignore("integer_division")
		var z := i / SIDE - SIDE / 2
		var dice := float(absi(hash(i * 31)) % 1000) / 1000.0
		var high := 0.5 + 0.5 * dice + 5.0 * pow(dice, 9.0)
		places.append(Transform3D(Basis.IDENTITY, Vector3(x, 0, z) * GAP))
		sizes.append(Vector3(0.95, high, 0.95))
		colors.append(GogomotionShapes.SHAPE.lerp(GogomotionShapes.LINE, dice) * 0.8 if absi(hash(i * 97)) % 260 else GogomotionShapes.DONE)
	crowd.fill(places, sizes, colors)
	_process(0.0)


func _load() -> void:
	_stamp = FileAccess.get_modified_time(FILE)
	if book.load_files([FILE]):
		crowd.use_book(book, ["city.many"])
		if crowd.left_out: print("left out: ", ", ".join(crowd.left_out))
	else:
		printerr("\n".join(book.errors))


func wave(event: String, at: Vector2) -> void:
	crowd.send_from(event, Vector3(at.x, 0, at.y), 30.0, 52.0)


func _process(dt: float) -> void:
	var turn := crowd.clock * 0.07
	_cam.position = Vector3(sin(turn) * 58.0, 19.0, cos(turn) * 58.0)
	_cam.look_at(Vector3(0, 1, 0))
	_since += dt
	if _since > 0.25:
		_since = 0.0
		if FileAccess.get_modified_time(FILE) != _stamp: _load()
	if crowd.clock > _next:
		var one: Array = SHOW[_shown % SHOW.size()]
		_shown += 1
		_next = crowd.clock + 2.3
		wave(one[0], one[1])


func _unhandled_input(event: InputEvent) -> void:
	var at := get_viewport().get_visible_rect().size * 0.5
	if event is InputEventMouseButton and event.pressed: at = event.position
	elif not (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE): return
	var hit: Variant = Plane.PLANE_XZ.intersects_ray(_cam.project_ray_origin(at), _cam.project_ray_normal(at))
	if hit != null:
		_next = crowd.clock + 6.0
		wave("jump" if event.shift_pressed else "hit", Vector2(hit.x, hit.z))
