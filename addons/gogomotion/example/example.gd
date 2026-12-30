extends Node3D
## A small course to try the library with. Arrows or A and D run, space jumps (hold it to go higher),
## shift dashes. On a pad: left stick, A, X. The course is in course.json, the feel in hero.gogomotion.

const SHAPE := Color("C9CDD2")
const LINE := Color("2A2F35")

var motion := Gogomotion.new()
var hero := CharacterBody3D.new()
var hands := {left = 0.0, right = 0.0} # what is held down; a test can press as well


func _ready() -> void:
	var course: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Gogomotion.find("res://addons/gogomotion/example/course.json")))
	_light()
	for solid: Dictionary in course.solids:
		add_child(_solid(solid))
	hero.position = _vec(course.start)
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = Vector3(0.96, 0.66, 0.96)
	shape.position.y = 0.65 # floors and steps are felt with rays
	hero.add_child(shape)
	var mesh := _mesh(Vector3.ONE, SHAPE)
	mesh.position.y = 0.5
	hero.add_child(mesh)
	add_child(hero)
	var camera := Camera3D.new()
	camera.fov = 30.0
	add_child(camera)
	motion.body = hero
	motion.looks = mesh
	motion.camera = camera
	motion.setup = ["res://addons/gogomotion/example/hero.gogomotion"]
	add_child(motion)


func _physics_process(_dt: float) -> void:
	var way: float = hands.right - hands.left
	var pad := Input.get_joy_axis(0, JOY_AXIS_LEFT_X)
	if absf(pad) > 0.2:
		way = pad
	if way != 0.0:
		motion.aim = Vector3.RIGHT * signf(way)
	motion.player.signals.stick = absf(way)
	motion.player.signals.travel = way
	if hero.global_position.y < -12.0:
		motion.put(Vector3.ZERO)


func _unhandled_input(event: InputEvent) -> void:
	var down := event.is_pressed()
	if event.is_echo():
		return
	if event is InputEventKey:
		match (event as InputEventKey).physical_keycode:
			KEY_LEFT, KEY_A: hands.left = float(down)
			KEY_RIGHT, KEY_D: hands.right = float(down)
			KEY_SPACE, KEY_UP, KEY_W: press("jump", down)
			KEY_SHIFT: press("dash", down)
	elif event is InputEventJoypadButton:
		match (event as InputEventJoypadButton).button_index:
			JOY_BUTTON_A: press("jump", down)
			JOY_BUTTON_X: press("dash", down)


func press(what: String, down: bool) -> void:
	if down: motion.send(what, "", 0.12) # a little too early still counts
	else: motion.send("release", what)


# --- the place ------------------------------------------------------------

static func _vec(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


func _solid(about: Dictionary) -> StaticBody3D:
	var solid := StaticBody3D.new()
	solid.position = _vec(about.at)
	solid.rotation_degrees.z = about.get("roll", 0.0)
	solid.set_meta("gogomotion", about.get("name", "floor"))
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = _vec(about.size)
	solid.add_child(shape)
	solid.add_child(_mesh(_vec(about.size), LINE))
	return solid


func _mesh(size: Vector3, color: Color) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	(mesh.mesh as BoxMesh).size = size
	var paint := StandardMaterial3D.new()
	paint.albedo_color = color
	mesh.material_override = paint
	return mesh


func _light() -> void:
	var sky := WorldEnvironment.new()
	sky.environment = Environment.new()
	sky.environment.background_mode = Environment.BG_COLOR
	sky.environment.background_color = Color("0A0B0D")
	sky.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	sky.environment.ambient_light_color = Color.WHITE
	sky.environment.ambient_light_energy = 0.42
	add_child(sky)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-52.0, 28.0, 0.0)
	sun.light_energy = 0.32
	sun.shadow_enabled = true
	add_child(sun)
