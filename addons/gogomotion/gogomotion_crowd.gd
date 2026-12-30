@icon("res://addons/gogomotion/icon.svg")
class_name GogomotionCrowd
extends MultiMeshInstance3D
## Thousands of bodies that answer events with sentences. The graphics card works out the formulas, so a body
## costs nothing while it moves; only an event costs a little. For small things: rubble, crowds, tiles, towers.
##
##     crowd.use_book(book, ["city.nudge"])          # or a line `city.many: many 5000 of city.nudge vary 0.6..1.4 seed 7`
##     crowd.fill(places)                            # one Transform3D each, without scale, on the floor
##     crowd.send("hit", 17)                         # one body
##     crowd.send_from("hit", at, 20.0, 12.0)        # a wave that runs outwards
##
## It understands `on` clauses for the subject: pos, stretch, lean, spin, roll, yaw, flash and alpha, and `go … along`.
## In its own space x is `aim`, y is `up` and z is `side`; `hit` points away from where a wave began. What it cannot
## do, such as following the camera or throwing dust, is listed in `left_out`: that is work for a GogomotionPlayer.
## A body remembers its last two events, so what should last longer than that belongs in `fill`.

const CHANNELS := ["pos", "stretch", "lean", "spin", "roll", "yaw", "flash", "alpha"]
const WAYS := {"up": Vector3.UP, "down": Vector3.DOWN, "aim": Vector3.RIGHT, "side": Vector3.BACK, "hit": Vector3.RIGHT}
const WIDE := 1536 # points in a row of the data pictures; a multiple of three

@export var subject := "actor"
@export var upright := false: ## Stretches upwards instead of forwards.
	set(yes):
		upright = yes
		_paint.set_shader_parameter("upright", yes)

var clock := 0.0
var runs := true ## Off: the game sets `clock` itself and calls show_now().
var left_out: PackedStringArray = []

var _events := {} # name -> number
var _bodies := PackedFloat32Array()
var _changed := true
var _picture: ImageTexture
var _paint := ShaderMaterial.new()
var _seed := 0


func _init() -> void:
	_paint.shader = preload("crowd.gdshader")
	material_override = _paint
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = BoxMesh.new()


## Uses the `on` clauses of these sentences and of all they `use`. A `many … of … vary … seed …` line
## also says how many bodies there are at least and how much they differ.
func use_book(book: GogomotionBook, only: Array = []) -> void:
	var rows := PackedFloat32Array()
	var of_event := {}
	left_out = []
	_paint.set_shader_parameter("vary", Vector2.ONE)
	var wanted := []
	for id: String in (book.with_used(only) if only else book.sentences.keys()):
		for part: Dictionary in book.sentences[id]:
			if part.lead == "many":
				_paint.set_shader_parameter("vary", Vector2(part.low, part.high))
				_seed = int(part.dice)
				wanted.append_array(book.with_used([part.id]))
			elif id not in wanted:
				wanted.append(id)
	for id: String in wanted:
		for part: Dictionary in book.sentences[id]:
			for c: Dictionary in part.get("clauses", []):
				var row := _row(c) if part.lead == "on" else PackedFloat32Array()
				if row.is_empty():
					left_out.append("%s: %s %s" % [id, part.lead, c.key if c.key else c.kind + " " + c.thing])
					continue
				var event := "/".join(part.event)
				if not of_event.has(event): of_event[event] = PackedFloat32Array()
				of_event[event].append_array(row)
	var table := PackedFloat32Array()
	_events.clear()
	for event: String in of_event:
		_events[event] = _events.size()
		table.append_array([rows.size() / 12.0, of_event[event].size() / 12.0, 0.0, 0.0])
		rows.append_array(of_event[event])
	_paint.set_shader_parameter("clauses", _as_picture(rows, WIDE))
	_paint.set_shader_parameter("events", _as_picture(table, maxi(1, _events.size())))


func _row(c: Dictionary) -> PackedFloat32Array:
	var channel := 0 if c.kind == "go" else CHANNELS.find(c.channel)
	var along: Array = c.place if c.kind == "go" else c.along
	if c.kind == "emit" or c.subject != subject or channel < 0 or c.named or c.cond or c.every > 0.0 or c.kind == "set" and c.place:
		return []
	if c.kind == "go" and (c.guide != "along" or c.lo == INF) or along and not WAYS.has(along[0]) or channel == 0 and c.kind == "set" and c.op != "+":
		return []
	var way: Vector3 = WAYS[along[0]] if along else Vector3.ZERO
	var kernel: int = c.kernel
	return [channel, ["=", "+", "*"].find(c.op) if c.kind == "set" else 1, kernel, c.after, c.a, c.b, c.lo, c.hi, way.x, way.y, way.z, (1.0 if along == ["hit"] else 0.0) + (2.0 if c.by else 0.0)]


static func _as_picture(numbers: PackedFloat32Array, wide: int) -> ImageTexture:
	var high := maxi(1, ceili(numbers.size() / 4.0 / wide))
	var full := numbers.duplicate()
	full.resize(wide * high * 4)
	return ImageTexture.create_from_image(Image.create_from_data(wide, high, false, Image.FORMAT_RGBAF, full.to_byte_array()))


## Where the bodies stand, how big they are (one for all or one each) and their colours.
func fill(places: Array, sizes: Array = [Vector3.ONE], colors: Array = [Color("C9CDD2")]) -> void:
	multimesh.instance_count = places.size()
	_bodies.resize(ceili(places.size() * 3.0 / WIDE) * WIDE * 4)
	_picture = null
	var room := AABB(places[0].origin if places else Vector3.ZERO, Vector3.ZERO)
	for i in places.size():
		multimesh.set_instance_transform(i, places[i])
		multimesh.set_instance_color(i, colors[i % colors.size()])
		room = room.expand(places[i].origin)
		var size: Vector3 = sizes[i % sizes.size()]
		for k in 12:
			_bodies[i * 12 + k] = [0.0, -1.0, 0.0, 0.0, 0.0, -1.0, 0.0, 0.0, size.x, size.y, size.z, float((i * 7 + _seed * 131) % 9973) * 0.37][k]
	custom_aabb = room.grow(12.0)
	_changed = true


## One body hears an event. `strength` answers `by`, `late` counts from when it really happened (negative: it is still
## to come) and `way` is where a push points, as an angle around up.
func send(event: String, who: int, strength := 1.0, late := 0.0, way := 0.0) -> void:
	var n: int = _events.get(event, -1)
	if n < 0:
		return
	var at := who * 12
	for k in 4:
		_bodies[at + 4 + k] = _bodies[at + k]
	_bodies[at] = clock - late
	_bodies[at + 1] = n
	_bodies[at + 2] = strength
	_bodies[at + 3] = way
	_changed = true


func send_all(event: String, strength := 1.0, late := 0.0) -> void:
	for i in multimesh.instance_count:
		send(event, i, strength, late)


## A wave from `at`, `speed` units a second, that grows weaker up to `reach`. Everybody is pushed away from it.
func send_from(event: String, at: Vector3, speed: float, reach: float) -> void:
	for i in multimesh.instance_count:
		var place := multimesh.get_instance_transform(i)
		var gap := place.origin - at
		var far := gap.length()
		if far < reach:
			var way := gap * place.basis # seen from the body
			send(event, i, 1.0 - far / reach, -far / speed, atan2(-way.z, way.x))


## Forgets everything that happened.
func start_over() -> void:
	clock = 0.0
	for i in multimesh.instance_count:
		_bodies[i * 12 + 1] = -1.0
		_bodies[i * 12 + 5] = -1.0
	_changed = true


func _process(dt: float) -> void:
	if runs:
		clock += dt
		show_now()


## Hands the clock, and what has happened since the last picture, to the graphics card.
func show_now() -> void:
	_paint.set_shader_parameter("clock", clock)
	if not _changed or _bodies.is_empty():
		return
	_changed = false
	@warning_ignore("integer_division")
	var image := Image.create_from_data(WIDE, _bodies.size() / 4 / WIDE, false, Image.FORMAT_RGBAF, _bodies.to_byte_array())
	if _picture:
		_picture.update(image)
	else:
		_picture = ImageTexture.create_from_image(image)
		_paint.set_shader_parameter("bodies", _picture)
