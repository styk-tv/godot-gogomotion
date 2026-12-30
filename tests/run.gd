extends SceneTree
## Tests of the library. They need nothing but Godot, and no window:
##
##     godot --headless --path . --import                                         # once, after a fresh clone
##     godot --headless --fixed-fps 60 --path . --script tests/run.gd             # all
##     godot --headless --fixed-fps 60 --path . --script tests/run.gd -- bounds   # those with "bounds" in their name
##
## Every function that begins with `test_` is a test. It also fails when Godot reports an error while it runs.

const SETS := "res://addons/gogomotion/sets/"

var _dir := DirAccess.create_temp("gogomotion_tests") # is deleted at the end
var _ear := Ear.new()
var _faults: PackedStringArray = []
var _notes: PackedStringArray = []


class Ear extends Logger:
	var heard: PackedStringArray = []

	func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _notify: bool, type: int, _traces: Array[ScriptBacktrace]) -> void:
		if type != ERROR_TYPE_WARNING:
			heard.append("%s:%d %s" % [file, line, rationale if rationale else code])


func _initialize() -> void:
	OS.add_logger(_ear)
	_run()


func _run() -> void:
	await process_frame
	var only := OS.get_cmdline_user_args()
	var ran := 0
	var failed := 0
	for method: Dictionary in (get_script() as Script).get_script_method_list():
		var name: String = method.name
		if not _is_mine(name) or only and not only[0] in name:
			continue
		_faults.clear()
		_notes.clear()
		_ear.heard.clear()
		await call(name)
		for scene in root.get_children():
			if scene.has_meta("of_a_test"): scene.queue_free()
		await process_frame
		var errors := {}
		for error in _ear.heard: errors[error] = true # the same one comes with every step
		_faults.append_array(PackedStringArray(errors.keys()))
		ran += 1
		failed += int(not _faults.is_empty())
		print("%s  %s" % ["FAIL" if _faults else "ok  ", name.trim_prefix("test_").replace("_", " ")])
		for line in _notes: print("        ", line)
		for fault in _faults: print("      ! ", fault)
	print("%d tests, %d failed" % [ran, failed])
	OS.remove_logger(_ear)
	quit(1 if failed or ran == 0 else 0)


# --- what the tests are made of -------------------------------------------

func _is_mine(name: String) -> bool:
	return name.begins_with("test_")


## A number worth seeing, also when all is well.
func note(what: String) -> void:
	_notes.append(what)


func check(what: String, good: bool) -> void:
	if not good: _faults.append(what)


func same(what: String, got: Variant, want: Variant, within := 0.001) -> void:
	var near: bool = got.distance_to(want) <= within if want is Vector3 else absf(got - want) <= within if want is float else got == want
	if not near: _faults.append("%s: %s, should be %s" % [what, got, want])


func _file(text: String, name := "test.gogomotion") -> String:
	var path := _dir.get_current_dir().path_join(name)
	FileAccess.open(path, FileAccess.WRITE).store_string(text + "\n")
	return path


## A body on a floor, a mesh, a camera and, if wanted, a target.
func _scene(setup: String, target := Vector3.INF, body: Node3D = CharacterBody3D.new()) -> Gogomotion:
	var world := Node3D.new()
	world.set_meta("of_a_test", true)
	root.add_child(world)
	var ground := StaticBody3D.new()
	ground.position.y = -0.5
	ground.add_child(_solid(Vector3(200, 1, 20)))
	world.add_child(ground)
	var motion := Gogomotion.new()
	motion.body = body
	var shape := _solid(Vector3(0.96, 0.66, 0.96))
	shape.position.y = 0.65
	motion.body.add_child(shape)
	motion.looks = MeshInstance3D.new()
	motion.body.add_child(motion.looks)
	world.add_child(motion.body)
	motion.camera = Camera3D.new()
	world.add_child(motion.camera)
	if target.is_finite():
		motion.target = MeshInstance3D.new()
		motion.target.position = target
		world.add_child(motion.target)
	motion.setup = [setup]
	world.add_child(motion)
	return motion


func _solid(size: Vector3) -> CollisionShape3D:
	var solid := CollisionShape3D.new()
	solid.shape = BoxShape3D.new()
	(solid.shape as BoxShape3D).size = size
	return solid


func _ticks(n: int) -> void:
	for i in n: await physics_frame
	await process_frame


## A player without any node, at x = 1 beside a wall, that has just heard `hit`.
func _player(sentence: String) -> GogomotionPlayer:
	var book := GogomotionBook.new()
	check("%s is refused: %s" % [sentence, book.errors], book.load_files([_file("t.t: " + sentence)]))
	var player := GogomotionPlayer.new()
	player.put("actor", Vector3(1, 0, 0))
	player.where = func(words: Array, _about: Variant) -> Variant: return Vector3.RIGHT if words[0] == "aim" else null
	player.states.wall = true
	player.use_book(book)
	player.settle()
	player.send("hit")
	player.answer()
	return player


# --- the library as a whole -----------------------------------------------

func test_every_sentence_of_the_library_is_understood() -> void:
	var book := GogomotionBook.new()
	var files := Array(DirAccess.get_files_at(SETS)).filter(func(f: String) -> bool: return f.ends_with(".gogomotion")).map(func(f: String) -> String: return SETS + f)
	check("\n".join(book.errors), book.load_files(files))
	same("files", files.size(), 12)


func test_a_jump_is_as_high_as_its_sentence_says() -> void:
	var motion := _scene(_file("t.jump: on jump actor go 2.6u along up fall(74u/s2) if ground"))
	await _ticks(5)
	motion.send("jump")
	var top := 0.0
	for i in 60:
		await physics_frame
		top = maxf(top, motion.body.global_position.y)
	same("highest place", top, 2.6, 0.03)
	same("back on the floor", motion.body.global_position.y, 0.0)


# --- inside: where the camera may go --------------------------------------

func test_bounds_stop_the_camera_at_the_edge_of_the_world() -> void:
	var motion := _scene(_file("t.look: use camera.bounds"))
	motion.places.world = AABB(Vector3(-2, -50, -50), Vector3(4, 100, 100)) # x from -2 to 2
	await _ticks(5)
	for row: Array in [[10.0, 2.0], [1.0, 1.0], [-7.0, -2.0]]:
		motion.put(Vector3(row[0], 0, 0))
		await _ticks(2)
		same("camera with the body at %s" % row[0], motion.camera.global_position.x, row[1])


func test_bounds_that_nobody_has_set_stop_nothing() -> void:
	var motion := _scene(_file("t.look: use camera.bounds"))
	await _ticks(5)
	motion.put(Vector3(10, 0, 0))
	await _ticks(2)
	same("camera", motion.camera.global_position.x, 10.0)


# --- which sentences play -------------------------------------------------

func test_a_setup_file_may_have_the_name_of_a_library_file() -> void:
	var motion := _scene(_file("mine.follow: always cam.pos = actor", "camera.gogomotion"))
	await _ticks(5)
	same("sentences that play", motion.sentences(), ["mine.follow"])


func test_a_setup_path_may_leave_out_res() -> void:
	var motion := _scene("addons/gogomotion/example/hero.gogomotion")
	await _ticks(5)
	same("sentences that play", motion.sentences(), ["hero.run", "hero.jump", "hero.wall", "hero.dash", "hero.crash", "hero.camera", "hero.library"])


# --- start_over -----------------------------------------------------------

func test_start_over_leaves_everything_where_it_stands() -> void:
	var motion := _scene(_file("t.look: always cam.pos = actor"), Vector3(5, 0, 0))
	await _ticks(5)
	motion.put(Vector3(3, 0, 0))
	motion.start_over()
	await _ticks(5)
	same("body", motion.body.global_position, Vector3(3, 0, 0))
	same("target", motion.target.global_position, Vector3(5, 0, 0))


func test_start_over_and_put_move_only_the_body() -> void:
	var motion := _scene(_file("t.look: always cam.pos = actor"), Vector3(5, 0, 0))
	await _ticks(5)
	motion.start_over()
	motion.put(Vector3(-4, 0, 0))
	await _ticks(5)
	same("body", motion.body.global_position, Vector3(-4, 0, 0))
	same("target", motion.target.global_position, Vector3(5, 0, 0))


func test_start_over_ends_a_move_on_the_way() -> void:
	var motion := _scene(_file("t.dash: on dash actor go 5u along aim in(1, 1000ms)"))
	await _ticks(5)
	motion.send("dash")
	await _ticks(20)
	var here := motion.body.global_position
	check("it was not on its way: %s" % here, here.x > 1.0 and here.x < 3.0)
	motion.start_over()
	await _ticks(20)
	same("body", motion.body.global_position, here)


func test_start_over_puts_a_target_that_was_just_hit_back() -> void:
	var motion := _scene(_file("t.hit: on hit target.pos + 1.35u kick(4hz, 0.52) along hit"), Vector3(5, 0, 0))
	await _ticks(5)
	motion.send("hit")
	await _ticks(4)
	check("it was not hit: %s" % motion.target.global_position, motion.target.global_position.x > 5.3)
	motion.start_over()
	await _ticks(5)
	same("target", motion.target.global_position, Vector3(5, 0, 0))


func test_start_over_remembers_home() -> void:
	var motion := _scene(_file("t.back: on recover actor go to home in(1, 100ms)"))
	await _ticks(5)
	motion.put(Vector3(4, 0, 0), false)
	motion.start_over()
	await _ticks(5)
	motion.send("recover")
	await _ticks(12)
	same("body", motion.body.global_position, Vector3.ZERO)


# --- in the air with nothing that moves it --------------------------------

func test_a_body_that_begins_in_the_air_falls_and_lands() -> void:
	var motion := _scene(_file("t.look: always cam.pos = actor"))
	var landed := [0]
	motion.raised.connect(func(event: String, _detail: String) -> void: landed[0] += int(event == "land"))
	motion.put(Vector3(0, 3, 0))
	await _ticks(12)
	check("it is not on its way down: %s" % motion.body.global_position.y, motion.body.global_position.y > 0.5 and motion.body.global_position.y < 2.5)
	await _ticks(20) # 3 u at 74 u/s2 take 0.285 s
	same("height", motion.body.global_position.y, 0.0)
	same("times it landed", landed[0], 1)


func test_start_over_in_the_middle_of_a_jump_lets_it_land_and_run_on() -> void:
	var motion := _scene("addons/gogomotion/example/hero.gogomotion")
	await _ticks(5)
	motion.send("jump")
	await _ticks(12)
	check("it did not jump: %s" % motion.body.global_position.y, motion.body.global_position.y > 1.5)
	motion.start_over()
	await _ticks(30)
	same("height", motion.body.global_position.y, 0.0)
	motion.player.signals.stick = 1.0
	await _ticks(30)
	check("it does not run: %s" % motion.body.global_position.x, motion.body.global_position.x > 3.0)


func test_a_move_that_ends_in_the_air_ends_in_a_fall() -> void:
	var motion := _scene(_file("t.leap: on leap actor go 3u along up out(2, 200ms)"))
	await _ticks(5)
	motion.send("leap")
	await _ticks(12)
	check("it is not up there: %s" % motion.body.global_position.y, motion.body.global_position.y > 2.5)
	await _ticks(24)
	same("height", motion.body.global_position.y, 0.0)


func test_a_move_that_waits_for_its_turn_is_waited_for() -> void:
	var motion := _scene(_file("t.leap: on leap actor go 3u along up in(1, 100ms), actor go 3u along aim in(1, 100ms) after 400ms"))
	await _ticks(5)
	motion.send("leap")
	await _ticks(20)
	same("height between the two", motion.body.global_position.y, 3.0, 0.01)


func test_a_timeline_may_hold_a_body_up_until_its_cue() -> void:
	var motion := _scene(_file("t.show: score windup 400ms, enter 100ms; on enter actor go to home fall(60u/s2) then land"))
	await _ticks(5)
	motion.put(Vector3(0, 3, 0), false)
	motion.player.play("t.show")
	await _ticks(20)
	same("height before its cue", motion.body.global_position.y, 3.0)
	await _ticks(30) # 0.4 s, and 3 u at 60 u/s2 take 0.32 s
	same("height after it", motion.body.global_position.y, 0.0)


func test_a_timeline_that_does_not_move_a_body_does_not_hold_it_up() -> void:
	var motion := _scene(_file("t.show: score windup 900ms, hit 100ms; on hit actor.flash = 1 hold(80ms)"))
	await _ticks(5)
	motion.put(Vector3(0, 3, 0))
	motion.player.play("t.show")
	await _ticks(30)
	same("height", motion.body.global_position.y, 0.0)


func test_without_gravity_a_body_stays_in_the_air() -> void:
	var motion := _scene(_file("t.look: always cam.pos = actor"))
	motion.player.gravity = 0.0
	motion.put(Vector3(0, 3, 0))
	await _ticks(30)
	same("height", motion.body.global_position.y, 3.0)


func test_what_does_not_feel_the_floor_stays_in_the_air() -> void:
	var motion := _scene(_file("t.look: always cam.pos = actor"), Vector3(5, 2, 0), Node3D.new())
	motion.put(Vector3(0, 3, 0))
	await _ticks(30)
	same("height of a body without physics", motion.body.global_position.y, 3.0)
	same("height of the target", motion.target.global_position.y, 2.0)


# --- curves ---------------------------------------------------------------

## With a = 1 / TAU a swing has an angular speed of 1, so these follow from the textbook by hand:
## damping 1: 1 - (1 + t) / e^t. Damping 1.25 has the rates 0.5 and 2: 1 - (2 e^(-t/2) - 0.5 e^(-2t)) / 1.5
func test_what_is_thrown_may_have_other_colours() -> void:
	var was := GogomotionShapes.TENSION
	GogomotionShapes.TENSION = Color("123456")
	var things := GogomotionThings.new()
	things.player = _player("on hit emit ring out(2, 300ms) size 0.3u..1.2u")
	things.begin_drawing()
	things.draw_things(0.0)
	var shown := things._pool.slice(0, things._used).map(func(m: MeshInstance3D) -> Color: return (m.material_override as ShaderMaterial).get_shader_parameter("paint"))
	check("drawn in %s" % [shown], shown.size() > 0 and shown.all(func(c: Color) -> bool: return Color(c, 1.0).is_equal_approx(Color("123456"))))
	things.free()
	GogomotionShapes.TENSION = was


func test_a_spring_may_be_damped_as_much_as_one_likes() -> void:
	for row: Array in [[1.0, 1.0, 0.26424], [1.0, 2.0, 0.59399], [1.25, 1.0, 0.23640], [1.25, 2.0, 0.51560], [0.9999, 1.0, 0.26424], [1.0001, 1.0, 0.26424]]:
		same("damping %s after %s" % [row[0], row[1]], GogomotionKernel.share(GogomotionKernel.SPRING, row[1], 1.0 / TAU, row[0]), row[2])


## Damping 1: t e^(1-t). Damping 1.25: (e^(-t/2) - e^(-2t)) / 0.47247, highest at ln(4) / 1.5.
func test_a_kick_may_be_damped_as_much_as_one_likes() -> void:
	for row: Array in [[1.0, 0.0, 0.0], [1.0, 1.0, 1.0], [1.0, 2.0, 0.73576], [1.25, 0.92420, 1.0], [1.25, 2.0, 0.73986], [0.9999, 2.0, 0.73576], [1.0001, 2.0, 0.73576]]:
		same("damping %s after %s" % [row[0], row[1]], GogomotionKernel.share(GogomotionKernel.KICK, row[1], 1.0 / TAU, row[0]), row[2])


func test_a_curve_has_arrived_when_its_time_is_over() -> void:
	for damping: float in [0.3, 0.6, 1.0, 1.25, 3.0]:
		for kind: int in [GogomotionKernel.SPRING, GogomotionKernel.KICK]:
			var end := 1.0 if kind == GogomotionKernel.SPRING else 0.0
			var length := GogomotionKernel.length(kind, 3.0, damping)
			same("%s, damping %s, at its end" % [GogomotionKernel.NAMES[kind], damping], GogomotionKernel.share(kind, length, 3.0, damping), end, 0.02)
			same("%s, damping %s, an hour later" % [GogomotionKernel.NAMES[kind], damping], GogomotionKernel.share(kind, 3600.0, 3.0, damping), end)


func test_no_curve_loses_a_place_or_a_value() -> void:
	for row: Array in [
		["on hit actor.lean + 9deg spring(3hz, 1)", "actor.lean", 9.0],
		["on hit actor.lean + 9deg spring(3hz, 1.5)", "actor.lean", 9.0],
		["on hit actor.lean + 9deg kick(3hz, 1)", "actor.lean", 0.0],
		["on hit actor go 3u along aim spring(3hz, 1)", "actor.pos", Vector3(4, 0, 0)],
		["on hit actor.lean + 9deg in(2, 0ms)", "actor.lean", 9.0],
		["on hit actor.lean + 9deg out(2, 0ms)", "actor.lean", 9.0],
		["on hit actor.lean = 9deg both(2, 0ms)", "actor.lean", 9.0],
		["on hit actor.lean + 9deg follow(0ms)", "actor.lean", 9.0],
		["on hit actor.lean + 9deg decay(0ms)", "actor.lean", 0.0],
		["on hit actor go 3u along aim out(2, 0ms)", "actor.pos", Vector3(4, 0, 0)],
		["on hit actor.vel = 0u/s follow(0ms)", "actor.pos", Vector3(1, 0, 0)],
		["always cam.pos = actor follow(0ms)", "cam.pos", Vector3(1, 0, 0)],
		["while wall cam.zoom * 2 follow(0ms)", "cam.zoom", 2.0],
	]:
		var player := _player(row[0])
		var lost := not is_finite(_size(player.value(row[1])))
		for i in 240:
			player.step(1.0 / 120.0)
			lost = lost or not is_finite(_size(player.value(row[1])))
		check("%s: is not a number on the way" % row[0], not lost)
		same(row[0], player.value(row[1]), row[2], 0.02) # what only comes near its goal ends when the rest cannot be seen


func _size(of: Variant) -> float:
	return of.length() if of is Vector3 else of


func test_hold_for_no_time_shows_nothing() -> void:
	same("flash", _player("on hit actor.flash = 1 hold(0ms)").value("actor.flash"), 0.0)


func test_a_curve_that_cannot_be_is_refused() -> void:
	for curve: String in ["spring(0hz, 0.5)", "kick(0hz, 0.5)", "spring(3hz, -0.2)", "follow(-50ms)", "out(2, -50ms)", "in(-1, 100ms)", "decay(-20ms)", "shake(-4hz)"]:
		var book := GogomotionBook.new()
		book.load_files([_file("t.good: on hit actor.lean + 1deg")])
		check("%s was accepted" % curve, not book.load_files([_file("\nt.bad: on hit actor.lean + 9deg " + curve)]))
		check("%s: the message does not name the line: %s" % [curve, book.errors], book.errors.size() == 1 and book.errors[0].begins_with("test.gogomotion:2: "))
		same("%s: sentences that stay" % curve, book.sentences.keys(), ["t.good"])
