@icon("res://addons/gogomotion/icon.svg")
class_name Gogomotion
extends Node
## Gives a body its feel from setup files. Works in the physics tick; Godot itself draws the pictures between
## two ticks (physics interpolation), so a game looks smooth and plays the same on every screen.
##
##   var motion := Gogomotion.new()
##   motion.body = $Hero              # a CharacterBody3D, or any Node3D that needs no walls
##   motion.looks = $Hero/Mesh        # is squashed, leaned and turned; the body itself never is
##   motion.camera = $Camera3D
##   motion.setup = ["setup/hero.gogomotion"]
##   add_child(motion)
##   motion.send("jump"); motion.player.signals.stick = 0.7; motion.aim = Vector3.RIGHT
##
## Every sentence in the setup files plays, with all it uses from the library. A saved file shows at once.
## The collision shape should begin 0.3 u above the feet: floors, steps and ramps are felt with rays.

signal raised(event: String, detail: String)
signal threw(thing: Dictionary) ## Something was thrown out; also "sound" and "haptic", which are not drawn.
signal reloaded(errors: PackedStringArray) ## Empty when the new files are in use.

const SETS := "res://addons/gogomotion/sets/"
const STEEP := 0.7 # below this the normal of a surface belongs to a wall

@export var setup: PackedStringArray
@export_file("*.txt") var words := "" ## Words of the game's own, written like the library's words.txt.
@export var body: Node3D
@export var looks: Node3D
@export var target: Node3D
@export var camera: Camera3D
@export var unit := 1.0 ## How long one cube edge is in the world.
@export var gravity := 74.0 ## u/s2 for a body that walks off an edge.
@export var top_speed := 24.0 ## u/s at which the signal `speed` is 1.
@export var draws := true ## Draws thrown things as plain shapes. Off: only `threw` is sent.
@export_group("Camera")
@export var pitch := 14.0
@export var yaw := 0.0
@export var away := 22.0 ## u between the camera and what it looks at.
@export var above := 1.6 ## u above the feet that it looks at.
@export var look := Vector3.ZERO ## u; what it looks at when the camera does not follow the body by itself.
@export var follows := true

var player := GogomotionPlayer.new()
var book := GogomotionBook.new()
var things := GogomotionThings.new()
var aim := Vector3.RIGHT ## Which way the body faces or is steered, seen by itself: y is always up.
var places := {} ## name -> Node3D, or Vector3 in the body's own terms: `anchor`, `poi`, `next` ... An AABB is a room for `inside world`.
var frame := Basis.IDENTITY ## How the body's own up stands in the world. Change it with `turn`.
var orbit := Basis.IDENTITY ## Turns the camera and where it stands about what it looks at.
var met: Object ## The last collider that was touched.

var _files: PackedStringArray = []
var _stamps := {}
var _since := 0.0
var _rest := Transform3D.IDENTITY # of the mesh
var _left_at := Vector3.INF # where the body was put last
var _wall := Vector3.ZERO # normal of the wall that is touched now
var _wall_name := ""
var _touched_at := Vector3.ZERO
var _met_last: Object
var _met_when := -1.0
var _under := {} # the last floor that was found
var _step := {} # the edge of the step the body is getting onto: where, which way, and how far off its shape ran into it
var _lens := 0.0
var _opens := Vector2.ZERO # tangent of half the camera's angle, one tick ago and now
var _wait := 2 # ticks until the world's own bodies can be felt
var _overlays := {}


func _ready() -> void:
	if not get_tree().physics_interpolation:
		get_tree().physics_interpolation = true # better: physics/common/physics_interpolation in the project settings
		for node: Node3D in get_tree().root.find_children("*", "Node3D", true, false):
			node.global_transform = node.global_transform # what was there before is drawn at the origin otherwise
	if words:
		book.add_words(FileAccess.get_file_as_string(find(words)))
	process_physics_priority = 10 # after the game has read the hands
	player.where = _where
	player.gravity = gravity
	player.top_speed = top_speed
	player.raised.connect(func(e: String, d: String) -> void: raised.emit(e, d))
	player.threw.connect(_on_threw)
	if body:
		player.put("actor", to_own(body.global_position))
		_left_at = body.global_position
		if body is PhysicsBody3D:
			player.floor_at = _floor_at
	if target:
		player.put("target", to_own(target.global_position))
	if looks:
		_rest = looks.transform
	if camera:
		_lens = camera.fov
	if draws:
		things.player = player
		things.top_level = true
		things.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF # is drawn for the very moment
		add_child(things)
	reload()
	_show()


# --- what a game calls ----------------------------------------------------

## `keep`: seconds for which it waits until some sentence can answer it.
func send(event: String, detail := "", keep := 0.0) -> void:
	player.send(event, detail, 0.0, keep)


## Forgets everything that runs, for a new scene or another try. The body and the target stay where they stand
## and keep their home; `put` moves the body.
func start_over() -> void:
	var stood := {}
	for who: String in ["actor", "target"]:
		if player.base.has(who + ".pos"):
			stood[who] = [player.base[who + ".pos"], player.home_of(who)]
	player.start_over()
	for who: String in stood:
		player.put_back(who, stood[who][0], stood[who][1])
	player.use_book(book, sentences())
	_wall = Vector3.ZERO
	_step = {}
	things.wall = Vector3.ZERO
	_wait = 2


## The sentences of the setup files, for more players than this one.
func sentences() -> Array:
	return book.from_files(Array(setup).map(find))


## True while the body is against a wall or a thing.
func touches() -> bool:
	return _wall != Vector3.ZERO


## What the body is pushing against, going the way it faces.
func against() -> Object:
	return met if _wall.dot(aim) < -0.5 else null


## Seconds that pass in the body's world for each real one: 0 in a freeze. For everything else that should stop too.
func pace() -> float:
	return maxf(0.0, player.value("world.time"))


## Another way is up from now on. What moves keeps its place and its speed in the world.
func turn(to: Basis) -> void:
	var change := to.inverse() * frame
	var middle := to_world(player.base["actor.pos"] + Vector3.UP * 0.5) # it turns about its middle, not about its feet
	frame = to
	aim = change * aim
	_wall = Vector3.ZERO
	_step = {}
	things.wall = Vector3.ZERO
	player.turn(change)
	player.base["actor.pos"] = to_own(middle) - Vector3.UP * 0.5
	if body is PhysicsBody3D:
		body.global_transform = Transform3D(frame, to_world(player.base["actor.pos"]))
		_left_at = body.global_position


## Moves the body a little, in its own terms, without disturbing what it is doing.
func shift(by: Vector3) -> void:
	player.shift("actor", by)
	body.global_position += frame * by * unit
	_left_at = body.global_position


## Puts the body somewhere at once, without a streak across the picture.
func put(at: Vector3, as_home := true) -> void:
	player.base["actor.pos"] = to_own(at)
	if as_home:
		player.put("actor", to_own(at))
	body.global_position = at
	_left_at = at
	_show()
	_jump_there()


func _jump_there() -> void:
	for node: Node in [body, camera]:
		if node:
			node.reset_physics_interpolation()


func to_own(at: Vector3) -> Vector3:
	return frame.inverse() * at / unit


func to_world(at: Vector3) -> Vector3:
	return frame * at * unit


## A file beside the program wins over the one inside it, so a finished game can be changed from outside.
static func find(path: String) -> String:
	if path.is_absolute_path() and not path.begins_with("res://"):
		return path
	var inside := path if path.begins_with("res://") else "res://" + path
	var beside := OS.get_executable_path().get_base_dir().path_join(inside.trim_prefix("res://"))
	return beside if OS.has_feature("template") and FileAccess.file_exists(beside) else inside


## Reads all files again. If a line is wrong the last good sentences stay.
func reload() -> bool:
	_files.clear()
	var sets := DirAccess.open(SETS)
	if sets == null:
		book.errors = ["%s is not in this game. Switch on gogomotion under Project Settings > Plugins and export again." % SETS]
		push_error("gogomotion: " + book.errors[0])
		reloaded.emit(book.errors)
		return false
	for file in sets.get_files():
		if file.get_extension() == "gogomotion":
			_files.append(find(SETS + file))
	for path in setup:
		_files.append(find(path))
	for path in _files:
		_stamps[path] = FileAccess.get_modified_time(path)
	var ok := book.load_files(_files)
	if ok:
		player.use_book(book, sentences())
	else:
		push_warning("gogomotion keeps the last good sentences.\n" + "\n".join(book.errors))
	reloaded.emit(book.errors)
	return ok


# --- every tick -----------------------------------------------------------

func _physics_process(dt: float) -> void:
	if _wait > 0:
		_wait -= 1
		if _wait == 0:
			player.settle()
			_show()
			_show()
			_jump_there()
		return
	_since += dt
	if _since > 0.25:
		_since = 0.0
		if Array(_files).any(func(p: String) -> bool: return FileAccess.get_modified_time(p) != _stamps[p]):
			reload()
	if body and not body.global_position.is_equal_approx(_left_at): # something else has moved it
		player.shift("actor", to_own(body.global_position) - to_own(_left_at))
		_left_at = body.global_position
	var n := GogomotionPlayer.steps_for(dt)
	for i in n:
		_under = {}
		player.step(dt / n)
		if body is PhysicsBody3D:
			_collide(dt / n)
		player.answer()
	_show()


## Moves the body through the world. It climbs steps. At a wall the sentences decide first; whatever still runs into it slides along.
func _collide(dt: float) -> void:
	var solid: PhysicsBody3D = body
	var motion := to_world(player.base["actor.pos"]) - solid.global_position
	var far := motion.length()
	var was := _wall
	_wall = Vector3.ZERO
	if _step and not _is_on_edge(player.base["actor.pos"]):
		_step = {}
	var late := 0.0
	for i in 4:
		var hit := solid.move_and_collide(motion) if motion.length() > 1.0e-5 else null
		if hit == null:
			break
		var normal := frame.inverse() * hit.get_normal()
		if absf(normal.y) < STEEP and player.walks("actor") and _climb(solid, hit, normal):
			motion = hit.get_remainder()
			continue
		if absf(normal.y) < STEEP and _wall == Vector3.ZERO:
			_wall = Vector3(normal.x, 0.0, normal.z).normalized()
			met = hit.get_collider()
			_wall_name = _name_of(met, "wall")
			_touched_at = to_own(hit.get_position())
			late = dt * hit.get_remainder().length() / far
		elif absf(normal.y) >= STEEP and player.has_state("air") and _pass_corner(solid, hit.get_remainder()):
			motion = hit.get_remainder()
			continue
		elif normal.y <= -STEEP: # a ceiling
			player.blocked("actor", to_own(solid.global_position), Vector3.DOWN)
		motion = hit.get_remainder().slide(hit.get_normal())
	if _wall == Vector3.ZERO and was != Vector3.ZERO and solid.test_move(solid.global_transform, frame * -was * 0.06 * unit):
		_wall = was # still runs along it
	elif _wall != Vector3.ZERO:
		if was == Vector3.ZERO or was.dot(_wall) < 0.5:
			things.wall = _wall
			if met != _met_last or player.clock - _met_when > 0.08: # one knock, not one for every step
				player.send("touch", _wall_name, late)
			_met_last = met
			_met_when = player.clock
			player.answer()
		if player.velocity_of("actor").dot(_wall) < 0.01:
			player.blocked("actor", to_own(solid.global_position), _wall)
		else: # kicked off
			solid.move_and_collide(to_world(player.base["actor.pos"]) - solid.global_position)
			_wall = Vector3.ZERO
	var up: bool = player.has_state("air")
	if was != Vector3.ZERO and _wall == Vector3.ZERO:
		player.send("leave", _wall_name)
	player.states.wall = _wall != Vector3.ZERO and up
	var on: String = "" if up else _under.get("name", "")
	for kind: String in ["ramp", "rail"]:
		player.states[kind] = on == kind
	_left_at = solid.global_position


## Lifts the body onto what its shape ran into, if that is a step: no higher than GogomotionPlayer.STEP_UP, with room above it.
## What can be pushed, and what a sentence waits to touch by its name, is no step.
func _climb(solid: PhysicsBody3D, hit: KinematicCollision3D, normal: Vector3) -> bool:
	var what := hit.get_collider()
	if what == null or what is RigidBody3D or what is CharacterBody3D or what.has_meta("gogomotion") and player.hears("touch", _name_of(what, "")):
		return false
	var way := -Vector3(normal.x, 0.0, normal.z).normalized()
	var pos: Vector3 = player.base["actor.pos"]
	var far := (to_own(hit.get_position()) - pos).dot(way)
	var edge := to_own(hit.get_position()) + way * 0.02
	var top := _ray_down(Vector3(edge.x, pos.y, edge.z))
	if top.is_empty() or top.y < pos.y + 0.001:
		return false
	var rise: float = top.y - pos.y
	var up := frame * Vector3.UP * rise * unit
	if solid.test_move(solid.global_transform, up) or solid.test_move(solid.global_transform.translated(up), frame * way * 0.02 * unit):
		return false
	solid.global_position += up
	player.shift("actor", Vector3.UP * rise)
	_step = {at = edge, way = way, far = far + 0.05}
	return true


## From the moment its shape touches a step until its middle is over it, a body stands on the step's edge.
func _is_on_edge(pos: Vector3) -> bool:
	var ahead: float = (_step.at - pos).dot(_step.way)
	return ahead > 0.0 and ahead < _step.far


## A corner that only just catches a falling or rising body lets it by: it is moved aside, up to 0.3 u.
func _pass_corner(solid: PhysicsBody3D, motion: Vector3) -> bool:
	for far: float in [0.05, 0.1, 0.2, 0.3]:
		for way: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
			var aside := frame * way * far * unit
			if not solid.test_move(solid.global_transform, aside) and not solid.test_move(solid.global_transform.translated(aside), motion):
				solid.global_position += aside
				player.shift("actor", way * far)
				return true
	return false


func _name_of(what: Object, otherwise: String) -> String:
	return what.get_meta("gogomotion", otherwise) if what else otherwise


# --- the world, as the sentences see it -----------------------------------

## The floor under a place: rays from a step above it. A body stands until its last edge has left.
func _floor_at(pos: Vector3) -> Array:
	var found := _ray_down(pos)
	if _step and _is_on_edge(pos):
		var edge := _ray_down(pos + _step.way * (_step.at - pos).dot(_step.way))
		if edge and absf(pos.y - edge.y) < 0.12:
			found = edge
	if found.is_empty() or pos.y - found.y > 0.35:
		for off: Vector3 in [Vector3(0.45, 0, 0), Vector3(-0.45, 0, 0), Vector3(0, 0, 0.45), Vector3(0, 0, -0.45)]:
			var edge := _ray_down(pos + off)
			if edge and edge.y > found.get("y", -INF) and absf(pos.y - edge.y) < 0.12:
				found = edge
	if found.is_empty():
		return [-INF, ""]
	_under = found
	return [found.y, found.name]


func _ray_down(pos: Vector3) -> Dictionary:
	var ask := PhysicsRayQueryParameters3D.create(to_world(pos + Vector3.UP * (GogomotionPlayer.STEP_UP + 0.001)), to_world(pos + Vector3.DOWN * 80.0))
	var solid: PhysicsBody3D = body
	ask.exclude = [solid.get_rid()]
	ask.collision_mask = solid.collision_mask
	var hit := solid.get_world_3d().direct_space_state.intersect_ray(ask)
	if hit.is_empty():
		return {}
	var normal: Vector3 = frame.inverse() * hit.normal
	return {y = to_own(hit.position).y, normal = normal, name = _name_of(hit.collider, "floor"), what = hit.collider} if normal.y >= STEEP else {}


## `asked` is a place and its arguments, `about` is the name of the subject, or for `inside` the place that has to stay in there.
func _where(asked: Array, about: Variant) -> Variant:
	if asked[0] == "inside":
		var room: Variant = places.get(asked[1])
		@warning_ignore("incompatible_ternary")
		return (about as Vector3).clamp(room.position, room.end) if room is AABB else null
	var mine: Variant = places.get(asked[0])
	match typeof(mine):
		TYPE_VECTOR3: return mine
		TYPE_CALLABLE:
			mine = mine.call(asked)
			if mine != null:
				return mine
		TYPE_OBJECT: return to_own((mine as Node3D).global_position)
	var here: Vector3 = player.base.get("actor.pos", Vector3.ZERO)
	match asked[0]:
		"aim", "stick", "hit": return aim
		"side": # across the picture
			var across := frame.inverse() * camera.global_basis.x if camera else Vector3.RIGHT
			return Vector3(across.x, 0.0, across.z).normalized()
		"normal": return _wall if _wall != Vector3.ZERO else things.wall if player.has_state("air") and things.wall != Vector3.ZERO else _under.get("normal", Vector3.UP)
		"contact":
			if _wall != Vector3.ZERO: return _touched_at
			return player.base["target.pos"] - aim * things.ring_size + Vector3.UP * 0.6 if player.base.has("target.pos") else here + aim * 0.5 + Vector3.UP * 0.6
		"touching" when asked[1] == "target": return player.base["target.pos"] - aim * (things.ring_size + 0.5)
		"rail": # the way a rail runs, seen from someone who moves along it
			var what: Node3D = _under.get("what")
			if what:
				var way := frame.inverse() * what.global_basis.x
				return way if way.dot(player.velocity_of("actor")) >= 0.0 else -way
	return null


# --- what is seen ---------------------------------------------------------

func _show() -> void:
	if body:
		if body is not PhysicsBody3D:
			body.global_position = to_world(player.base["actor.pos"])
			_left_at = body.global_position
		if looks:
			var stands := not player.has_state("air")
			var held := things.pose(_ahead(), stands, _under.get("normal", Vector3.UP) if stands else Vector3.UP)
			var off: Vector3 = player.value("actor.pos") - player.base["actor.pos"]
			looks.transform = Transform3D(held.basis, (held.origin + off) * unit) * Transform3D(_rest.basis, _rest.origin - Vector3.UP * 0.5 * unit)
			_tint(looks, "actor")
	if target:
		var s: float = player.value("target.stretch")
		target.global_position = to_world(player.value("target.pos"))
		target.scale = Vector3(s, pow(s, -0.72), s)
		_tint(target, "target")
	if camera:
		_hold_camera()


func _ahead() -> Basis:
	return Basis(Vector3.UP, deg_to_rad(player.value("actor.yaw"))) if player.sets("actor.yaw") else GogomotionThings.heading(aim)


func _tint(node: Node3D, who: String) -> void:
	var flash: float = player.value(who + ".flash")
	if node is not MeshInstance3D or (flash <= 0.0 and not _overlays.has(who)):
		return
	if not _overlays.has(who):
		var paint := StandardMaterial3D.new()
		paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_overlays[who] = paint
	_overlays[who].albedo_color = Color(GogomotionShapes.TENSION, clampf(flash, 0.0, 1.0))
	(node as MeshInstance3D).material_overlay = _overlays[who] if flash > 0.0 else null


## The camera stands `away` from what it looks at. It does not turn with `frame`: `cam.roll` does that, softly.
func _hold_camera() -> void:
	var centre := look + Vector3.UP * above
	if follows and body and not player.sets("cam.pos"):
		centre += player.value("actor.pos")
	var middle := to_world(player.framed(centre))
	var zoom: float = player.value("cam.zoom")
	camera.global_basis = orbit * Basis.from_euler(Vector3(deg_to_rad(-pitch - player.value("cam.pitch")), deg_to_rad(yaw + player.value("cam.yaw")), deg_to_rad(player.value("cam.roll"))))
	camera.global_position = middle + camera.global_basis.z * away * unit * float(player.value("cam.dist"))
	_opens = Vector2(_opens.y, tan(deg_to_rad(_lens * 0.5)) / zoom)


## Thrown things are worked out for the moment of the picture, not for the last tick.
func _process(_dt: float) -> void:
	if camera: # Godot moves the camera between two ticks, but does not open it
		camera.fov = clampf(rad_to_deg(2.0 * atan(lerpf(_opens.x, _opens.y, Engine.get_physics_interpolation_fraction()))), 1.0, 170.0)
	if not draws or _wait > 0:
		return
	var ago := (1.0 - Engine.get_physics_interpolation_fraction()) / Engine.physics_ticks_per_second
	things.global_transform = Transform3D(frame.scaled(Vector3.ONE * unit), Vector3.ZERO)
	if camera:
		things.face = frame.inverse() * camera.get_global_transform_interpolated().basis
	things.begin_drawing()
	things.draw_things(ago * pace())
	if body:
		var held := things.pose(_ahead(), not player.has_state("air"))
		var v := player.velocity_of("actor")
		things.draw_wake(to_own(body.get_global_transform_interpolated().origin) + held.origin, GogomotionThings.heading(v if v.length() > 0.5 else aim), held, true)
	things.end_drawing()


func _on_threw(thing: Dictionary) -> void:
	threw.emit(thing)
	if thing.thing == "haptic":
		Input.start_joy_vibration(0, 0.3 * thing.strength, 0.8 * thing.strength, minf(thing.life, 1.0))
