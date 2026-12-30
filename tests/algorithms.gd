extends "run.gd"
## Every algorithm of the library against a reference that does not use the library: Godot's own easing, a formula from
## a textbook, or the equation of motion solved in very small steps. SPEC.GOGOMOTION describes them under the same names.
##
##     godot --headless --fixed-fps 240 --path . --script tests/algorithms.gd
##     godot --fixed-fps 240 --path . --script tests/algorithms.gd -- _G      # those that need a graphics card; opens a window for a moment
##
## 240 pictures and 60 ticks a second, so that there are pictures between the ticks. The numbers behind a name are the
## largest errors found, in u or as a share of the whole.

const STEPS := [1.0 / 30.0, 1.0 / 60.0, 1.0 / 120.0, 1.0 / 240.0] # the library itself never takes longer ones than 1/120
const TINY := 1.0e-4


## Its turn comes after all others, when everything stands where the picture shows it. Also without a window.
class Last extends Node:
	signal seen

	func _process(_dt: float) -> void:
		seen.emit()


var _last: Last


func _pictures() -> Last:
	if not _last:
		_last = Last.new()
		_last.process_priority = 1000
		root.add_child(_last)
	return _last


func _is_mine(name: String) -> bool:
	return name.begins_with("test_algorithm_")


## Solves x'' = force(x, v) by Runge and Kutta and hands back x at 0, every, 2 every ...
func _solve(x: float, v: float, every: float, count: int, force: Callable) -> PackedFloat64Array:
	var found := PackedFloat64Array([x])
	for n in count:
		for i in roundi(every / TINY):
			var a1: float = force.call(x, v)
			var v2 := v + a1 * TINY * 0.5
			var a2: float = force.call(x + v * TINY * 0.5, v2)
			var v3 := v + a2 * TINY * 0.5
			var a3: float = force.call(x + v2 * TINY * 0.5, v3)
			var v4 := v + a3 * TINY
			var a4: float = force.call(x + v3 * TINY, v4)
			x += TINY / 6.0 * (v + 2.0 * v2 + 2.0 * v3 + v4)
			v += TINY / 6.0 * (a1 + 2.0 * a2 + 2.0 * a3 + a4)
		found.append(x)
	return found


## Plays a sentence with every step length and compares a value with `truth` 30 times a second.
func _follow(what: String, sentences: String, seconds: float, key: String, truth: Callable, limit: float, ready := Callable(), each := Callable()) -> void:
	var worst: Array[float] = []
	for dt: float in STEPS:
		var book := GogomotionBook.new()
		if not book.load_files([_file(sentences)]):
			check("%s is refused: %s" % [what, book.errors], false)
			return
		var p := GogomotionPlayer.new()
		p.put("actor", Vector3(1, 0, 0))
		p.where = func(words: Array, _about: Variant) -> Variant: return {"aim": Vector3.RIGHT, "anchor": Vector3(1, 0, 3), "orb": Vector3(-2, 4, 0), "normal": Vector3.BACK}.get(words[0])
		if ready.is_valid(): ready.call(p)
		p.use_book(book)
		p.settle()
		if ready.is_valid() and p.signals.has("begin"): p.signals.stick = 1.0
		p.send("hit")
		p.answer()
		var off := 0.0
		var per := roundi(1.0 / 30.0 / dt)
		for i in roundi(seconds * 30.0) * per:
			if each.is_valid(): each.call(p, (i + 1) * dt)
			p.step(dt)
			if (i + 1) % per == 0:
				var got: Variant = p.value(key)
				var want: Variant = truth.call((i + 1) * dt)
				off = maxf(off, (got - want).length() if got is Vector3 else absf(got - want))
		worst.append(off)
	note("%s   at 1/30 s %.5f   1/60 %.5f   1/120 %.5f   1/240 %.5f" % [what.rpad(34), worst[0], worst[1], worst[2], worst[3]])
	check("%s is off by %f at 1/120 s" % [what, worst[2]], worst[2] <= limit)


# --- no keyframes ---------------------------------------------------------

func test_algorithm_nothing_is_animated_by_keyframes_or_tweens() -> void:
	for path: String in ["res://addons/gogomotion/example/example.tscn", "res://addons/gogomotion/example/crowd.tscn"]:
		var scene: Node3D = (load(path) as PackedScene).instantiate()
		scene.set_meta("of_a_test", true)
		root.add_child(scene)
		var seen := 0
		for i in 240:
			await physics_frame
			if scene.has_method("press"):
				scene.hands.right = 1.0
				if i % 40 == 20: scene.press("jump", true)
				if i % 90 == 60: scene.press("dash", true)
			seen += get_processed_tweens().size() + root.find_children("*", "AnimationMixer", true, false).size()
		same("%s: tweens and animation players in 240 ticks" % path, seen, 0)


# --- C: the ten curves ----------------------------------------------------

func test_algorithm_C1_C2_C3_easing_equals_the_one_of_godot() -> void:
	var worst := 0.0
	for row: Array in [[1.0, Tween.TRANS_LINEAR], [2.0, Tween.TRANS_QUAD], [3.0, Tween.TRANS_CUBIC], [4.0, Tween.TRANS_QUART], [5.0, Tween.TRANS_QUINT]]:
		for pair: Array in [[GogomotionKernel.IN, Tween.EASE_IN], [GogomotionKernel.OUT, Tween.EASE_OUT], [GogomotionKernel.BOTH, Tween.EASE_IN_OUT]]:
			for i in 101:
				var t := 0.4 * i / 100.0
				worst = maxf(worst, absf(GogomotionKernel.share(pair[0], t, row[0], 0.4) - float(Tween.interpolate_value(0.0, 1.0, t, 0.4, row[1], pair[1]))))
	note("in, out, both against Tween.interpolate_value: %.7f" % worst)
	check("off by %f" % worst, worst < 1.0e-5)
	var own := 0.0
	for power: float in [1.0, 1.3, 1.5, 1.6, 2.0, 2.5, 3.0]: # any power, not only the whole ones a Tween has
		for i in 101:
			var s := i / 100.0
			for pair: Array in [[GogomotionKernel.IN, power], [GogomotionKernel.OUT, 1.0 / power], [GogomotionKernel.BOTH, -power]]:
				if pair[0] == GogomotionKernel.BOTH and power == 1.0: continue
				own = maxf(own, absf(GogomotionKernel.share(pair[0], s, power, 1.0) - ease(s, pair[1])))
	note("in, out, both against ease(): %.7f" % own)
	check("off by %f from ease()" % own, own < 1.0e-5)


func test_algorithm_C4_C6_follow_and_decay_solve_their_equation() -> void:
	var worst := 0.0
	var x := 1.0 # dx/dt = -x / 0.12, in steps so small that the plain sum is good enough
	for i in 60000:
		if i % 600 == 0:
			worst = maxf(worst, maxf(absf(GogomotionKernel.share(GogomotionKernel.DECAY, i * 1.0e-5, 0.12) - x), absf(1.0 - GogomotionKernel.share(GogomotionKernel.FOLLOW, i * 1.0e-5, 0.12) - x)))
		x -= x / 0.12 * 1.0e-5
	note("follow, decay against dx/dt = -x / tau: %.7f" % worst)
	check("off by %f" % worst, worst < 1.0e-4)


func test_algorithm_C5_C7_spring_and_kick_solve_the_swing_equation() -> void:
	for damping: float in [0.2, 0.6, 1.0, 1.5]:
		var w := TAU * 3.0
		var pull := func(x: float, v: float) -> float: return -w * w * x - 2.0 * damping * w * v
		var spring := _solve(-1.0, 0.0, 0.01, 60, pull)
		var kick := _solve(0.0, 1.0, 0.01, 60, pull)
		var fine := _solve(0.0, 1.0, 0.001, 200, pull) # its highest point is 1
		var top := 0.0
		for y in fine: top = maxf(top, y)
		var worst := Vector2.ZERO
		for i in 61:
			worst.x = maxf(worst.x, absf(GogomotionKernel.share(GogomotionKernel.SPRING, i * 0.01, 3.0, damping) - 1.0 - spring[i]))
			worst.y = maxf(worst.y, absf(GogomotionKernel.share(GogomotionKernel.KICK, i * 0.01, 3.0, damping) - kick[i] / top))
		note("damping %.1f: spring %.6f, kick %.6f" % [damping, worst.x, worst.y])
		check("damping %s is off by %s" % [damping, worst], maxf(worst.x, worst.y) < 0.001)


func test_algorithm_C8_shake_swings_from_side_to_side() -> void:
	for dice in 40:
		for n in 20:
			var here := GogomotionKernel.tremble(n * 0.5, dice)
			check("dice %d, half swing %d: %f" % [dice, n, here], (here > 0.0) == (n % 2 == 0) and absf(here) >= 0.4 and absf(here) <= 1.0)
			same("the same again", GogomotionKernel.tremble(n * 0.5, dice), here)
			var jump := absf(GogomotionKernel.tremble(n * 0.5 + 0.5 - 1.0e-6, dice) - GogomotionKernel.tremble(n * 0.5 + 0.5, dice))
			check("it jumps by %f" % jump, jump < 1.0e-4)


func test_algorithm_C9_hold_is_all_or_nothing() -> void:
	for row: Array in [[0.0, 1.0], [0.0899, 1.0], [0.09, 0.0], [5.0, 0.0]]:
		same("after %s" % row[0], GogomotionKernel.share(GogomotionKernel.HOLD, row[0], 0.09), row[1])


## A curve that never quite arrives is cut off at some time. How far is it from its end by then?
func test_algorithm_C_curves_end_where_nothing_is_seen_any_more() -> void:
	var worst := {}
	for row: Array in [[GogomotionKernel.FOLLOW, 0.1, 0.0], [GogomotionKernel.DECAY, 0.1, 0.0], [GogomotionKernel.SHAKE, 9.0, 0.1], [GogomotionKernel.SPRING, 3.0, 0.3], [GogomotionKernel.SPRING, 3.0, 0.6], [GogomotionKernel.SPRING, 3.0, 0.9],
			[GogomotionKernel.SPRING, 3.0, 0.99], [GogomotionKernel.SPRING, 3.0, 1.0], [GogomotionKernel.SPRING, 3.0, 1.5], [GogomotionKernel.KICK, 3.0, 0.3], [GogomotionKernel.KICK, 3.0, 0.6], [GogomotionKernel.KICK, 3.0, 0.9], [GogomotionKernel.KICK, 3.0, 0.99], [GogomotionKernel.KICK, 3.0, 1.0], [GogomotionKernel.KICK, 3.0, 1.5]]:
		var end := GogomotionKernel.length(row[0], row[1], row[2])
		var left := 0.0
		for i in 50: # it swings, so a little later may be worse
			left = maxf(left, absf(GogomotionKernel.share(row[0], end * (1.0 + i * 0.01), row[1], row[2], i) - (0.0 if GogomotionKernel.returns(row[0]) else 1.0)))
		var name := "%s(%s%s)" % [GogomotionKernel.NAMES[row[0]], row[1], ", %s" % row[2] if row[2] else ""]
		note("%s after %.3f s: %.4f left" % [name.rpad(18), end, left])
		worst[name] = left
	for name: String in worst: check("%s is cut off with %f left" % [name, worst[name]], worst[name] < 0.02)


# --- M: the ways to move --------------------------------------------------

func test_algorithm_M1_go_along() -> void:
	_follow("M1 go along, out(2, 400ms)", "t.t: on hit actor go 6u along aim out(2, 400ms)", 0.4, "actor.pos",
		func(t: float) -> Vector3: return Vector3(7.0 - 6.0 * pow(1.0 - t / 0.4, 2.0), 0, 0), 0.001)


func test_algorithm_M2_go_to() -> void:
	_follow("M2 go to, in(1.5, 300ms)", "t.t: on hit actor go to target in(1.5, 300ms)", 0.3, "actor.pos",
		func(t: float) -> Vector3: return Vector3(1, 0, 0).lerp(Vector3(7, 2, 1), pow(t / 0.3, 1.5)), 0.001, func(p: GogomotionPlayer) -> void: p.put("target", Vector3(7, 2, 1)))


func test_algorithm_M3_go_round_something_on_the_floor() -> void:
	_follow("M3 go round, in(1, 500ms)", "t.t: on hit actor go 6u round anchor in(1, 500ms)", 0.5, "actor.pos",
		func(t: float) -> Vector3: return Vector3(1.0 - 3.0 * sin(4.0 * t), 0, 3.0 - 3.0 * cos(4.0 * t)), 0.001)


func test_algorithm_M4_jump_to_a_height() -> void:
	var speed := sqrt(2.0 * 74.0 * 2.6)
	_follow("M4 go along up, fall(74)", "t.t: on hit actor go 2.6u along up fall(74u/s2)", 0.5, "actor.pos",
		func(t: float) -> Vector3: return Vector3(1, speed * t - 37.0 * t * t, 0), 0.001)


func test_algorithm_M5_leap_to_a_place() -> void:
	var up := sqrt(2.0 * 2.0 / 80.0)
	var air := up + sqrt(2.0 * 1.0 / 80.0) # 2 u up, and 1 u down to a place that is 1 u higher
	_follow("M5 go 2u to, fall(80)", "t.t: on hit actor go 2u to target fall(80u/s2)", 0.366, "actor.pos",
		func(t: float) -> Vector3: return Vector3(1.0 + 6.0 * t / air, 80.0 * up * t - 40.0 * t * t, 0), 0.001, func(p: GogomotionPlayer) -> void: p.put("target", Vector3(7, 1, 0)))
	_follow("M5b go to, fall(200): a slam", "t.t: on hit actor go to target fall(200u/s2)", 0.166, "actor.pos",
		func(t: float) -> Vector3: return Vector3(1.0 + 3.0 * 100.0 * t * t / 3.0, 3.0 - 100.0 * t * t, 0), 0.001, func(p: GogomotionPlayer) -> void:
			p.put("actor", Vector3(1, 3, 0))
			p.put("target", Vector3(4, 0, 0)))


func test_algorithm_M6_swing_on_a_rope() -> void:
	var swing := _solve(atan2(3.0, 4.0), 0.0, 1.0 / 30.0, 60, func(a: float, _v: float) -> float: return -40.0 / 5.0 * sin(a))
	_follow("M6 go round, fall(40): a rope, 2 s", "t.t: on hit actor go round orb fall(40u/s2)", 2.0, "actor.pos",
		func(t: float) -> Vector3: return Vector3(-2, 4, 0) + 5.0 * Vector3(sin(swing[roundi(t * 30.0)]), -cos(swing[roundi(t * 30.0)]), 0), 0.05)


func test_algorithm_M7_slide_along_a_surface() -> void:
	_follow("M7 go over", "t.t: on hit actor go over wall keep 1", 0.5, "actor.pos",
		func(t: float) -> Vector3: return Vector3(1.0 + 10.0 * t, 0, 0), 0.001, func(p: GogomotionPlayer) -> void: p.push("actor", Vector3(10, 3, -5)))


func test_algorithm_M8_coast() -> void:
	var push := func(p: GogomotionPlayer) -> void: p.push("actor", Vector3(10, 0, 0))
	_follow("M8 vel = 0 follow(200ms): coast", "t.t: on hit actor.vel = 0u/s follow(200ms)", 0.8, "actor.pos",
		func(t: float) -> Vector3: return Vector3(1.0 + 2.0 * (1.0 - exp(-t / 0.2)), 0, 0), 0.001, push)


func test_algorithm_M9_glide_from_one_speed_to_another() -> void:
	var push := func(p: GogomotionPlayer) -> void: p.push("actor", Vector3(10, 0, 0))
	_follow("M9 vel * -1 both(2, 200ms): glide", "t.t: on hit actor.vel * -1 both(2, 200ms)", 0.4, "actor.pos",
		func(t: float) -> Vector3: # the integral of 10 (1 - 2 share), by hand
			var s := t / 0.2
			var gone := s - 4.0 / 3.0 * pow(s, 3.0) if s < 0.5 else 1.0 / 3.0 - (s - 0.5) + 4.0 / 3.0 * (0.125 - pow(maxf(0.0, 1.0 - s), 3.0)) if s < 1.0 else 1.0 - s
			return Vector3(1.0 + 2.0 * gone, 0, 0), 0.01, push)


func test_algorithm_M10_steer_with_the_stick() -> void:
	_follow("M10 with stick vel, follow(60ms)", "t.t: with stick actor.vel = 0u/s..10u/s follow(60ms) along aim if ground", 0.8, "actor.pos",
		func(t: float) -> Vector3: return Vector3(1.0 + 10.0 * (t - 0.06 * (1.0 - exp(-t / 0.06))), 0, 0), 0.05,
		func(p: GogomotionPlayer) -> void: p.signals.stick = 0.0; p.signals.begin = 1.0)


func test_algorithm_M11_walk_on_a_slope() -> void:
	for degrees: float in [20.0, 40.0]:
		var motion := _scene(_file("t.run: with stick actor.vel = 0u/s..10u/s follow(60ms) along aim if ground"))
		var ramp := _block(motion, Vector3(40, 1, 6), Vector3.ZERO)
		ramp.basis = Basis(Vector3.BACK, deg_to_rad(degrees))
		ramp.position = Vector3(3, 0, 0) + ramp.basis * Vector3(20, -0.5, 0) # its upper side begins at x = 3
		await _ticks(5)
		motion.player.signals.stick = 1.0
		var worst := 0.0
		var from := 0.0
		for i in 60:
			await physics_frame
			var at: Vector3 = motion.player.base["actor.pos"]
			if i == 30: from = at.x
			worst = maxf(worst, absf(at.y - maxf(0.0, (at.x - 3.0) * tan(deg_to_rad(degrees)))))
		note("M11 slope of %d degrees: feet off the floor by %.5f, %.2f u/s across" % [degrees, worst, (motion.player.base["actor.pos"].x - from) / (29.0 / 60.0)])
		check("feet are %f off a slope of %d degrees" % [worst, degrees], worst < 0.03)
		motion.get_parent().queue_free()
		await process_frame


## Everything a body hears on its way, and how high its feet were.
func _walk_over(sentence: String, ticks: int, blocks: Callable) -> Dictionary:
	var motion := _scene(_file("t.run: " + sentence))
	blocks.call(motion)
	await _ticks(5)
	var way := {heard = [], heights = [], motion = motion}
	motion.raised.connect(func(e: String, d: String) -> void: if e != "run": way.heard.append(e + "(" + d + ")" if d else e))
	motion.player.signals.stick = 1.0
	motion.send("run")
	for i in ticks:
		await physics_frame
		way.heights.append(motion.body.global_position.y)
	way.at = motion.body.global_position
	motion.get_parent().queue_free()
	await process_frame
	return way


const WALKS := ["with stick actor.vel = 0u/s..%su/s follow(60ms) along aim if ground", "on run actor.vel = %su/s along aim"]


func test_algorithm_M11_steps_are_climbed_without_leaving_the_floor() -> void:
	for walk: String in WALKS:
		for high: float in [0.1, 0.3, 0.33, 0.45, 0.6]:
			for pace: float in [1.0, 8.0]:
				var way := await _walk_over(walk % pace, int(60 * 4.0 / pace), func(motion: Gogomotion) -> void: _block(motion, Vector3(20, high, 6), Vector3(12, high / 2, 0)))
				var what := "%s, step of %s:" % [walk % pace, high]
				check("%s it gets to %s" % [what, way.at], way.at.x > 3.0 and absf(way.at.y - high) < 0.002)
				check("%s it hears %s" % [what, way.heard], way.heard.is_empty())
				var last := 0.0
				for y: float in way.heights:
					check("%s it sinks from %f to %f" % [what, last, y], y > last - 0.002)
					last = y


func test_algorithm_M11_a_staircase_is_climbed() -> void:
	for deep: float in [0.5, 1.0]:
		var way := await _walk_over(WALKS[1] % 6, 90, func(motion: Gogomotion) -> void:
			for i in 5: _block(motion, Vector3(20, 0.5, 6), Vector3(12 + i * deep, 0.25 + i * 0.5, 0)))
		check("%s deep: it gets to %s" % [deep, way.at], absf(way.at.y - 2.5) < 0.002 and way.at.x > 6.0)
		check("%s deep: it hears %s" % [deep, way.heard], way.heard.is_empty())


func test_algorithm_M11_what_is_no_step_is_still_a_wall() -> void:
	for row: Array in [
		["higher than a step", func(motion: Gogomotion) -> void: _block(motion, Vector3(4, 0.65, 6), Vector3(4, 0.325, 0)), "touch(wall)"],
		["no room above the step", func(motion: Gogomotion) -> void: _block(motion, Vector3(4, 0.5, 6), Vector3(4, 0.25, 0)); _block(motion, Vector3(4, 1, 6), Vector3(4, 1.8, 0)), "touch(wall)"],
		["a thing that a sentence waits for", func(motion: Gogomotion) -> void: _block(motion, Vector3(4, 0.5, 6), Vector3(4, 0.25, 0)).set_meta("gogomotion", "crate"), "touch(crate)"],
	]:
		var way := await _walk_over(WALKS[1] % 8 + "; on touch(crate) actor.flash = 1 decay(90ms)", 60, row[1])
		check("%s: it gets to %s" % [row[0], way.at], way.at.x < 1.6 and absf(way.at.y) < 0.002)
		check("%s: it hears %s" % [row[0], way.heard], way.heard == [row[2]])


func test_algorithm_M11_a_body_runs_on_after_it_fell_off_an_edge() -> void:
	for walk: String in WALKS:
		var way := await _walk_over(walk % 8, 90, func(motion: Gogomotion) -> void: _block(motion, Vector3(3, 0.5, 6), Vector3(3, 0.25, 0)))
		check("%s: it gets to %s" % [walk, way.at], way.at.x > 9.0 and absf(way.at.y) < 0.002)
		check("%s: it hears %s" % [walk, way.heard], way.heard == ["leave(floor)", "land"])


func test_algorithm_M12_a_speed_that_changes_at_once() -> void:
	for row: Array in [["actor.vel * 0.5 along up", Vector3(3, 5, 0)], ["actor.vel = 13u/s along aim", Vector3(13, 10, 0)], ["actor.vel + 2u/s along aim", Vector3(5, 10, 0)]]:
		var player := _player("on lock " + row[0])
		player.push("actor", Vector3(3, 10, 0))
		player.send("lock")
		player.answer()
		same(row[0], player.velocity_of("actor"), row[1])


# --- H: bodies that meet others -------------------------------------------

func _block(motion: Gogomotion, size: Vector3, at: Vector3, turned := 0.0) -> StaticBody3D:
	var block := StaticBody3D.new()
	block.add_child(_solid(size))
	block.position = at
	block.rotation.y = turned
	motion.get_parent().add_child(block)
	return block


func test_algorithm_H1_nothing_is_run_through() -> void:
	var motion := _scene(_file("t.dash: on dash actor go 30u along aim in(1, 100ms)"))
	_block(motion, Vector3(0.1, 4, 4), Vector3(10, 2, 0))
	await _ticks(5)
	motion.send("dash")
	await _ticks(20)
	var x := motion.body.global_position.x
	note("H1 a wall 0.1 u thick at 300 u/s: stops %.4f u in front of it" % (10.0 - 0.05 - 0.48 - x))
	check("it stands at %f" % x, x > 9.4 and x < 9.471)


func test_algorithm_H2_what_runs_into_a_wall_slides_along() -> void:
	var motion := _scene(_file("t.run: with stick actor.vel = 0u/s..10u/s follow(60ms) along aim if ground"))
	_block(motion, Vector3(0.2, 4, 40), Vector3(3, 2, 0), PI * 0.25)
	await _ticks(5)
	motion.player.signals.stick = 1.0
	await _ticks(45)
	var v := motion.player.velocity_of("actor")
	note("H2 10 u/s into a wall at 45 degrees: goes on at %.3f u/s, 10 cos 45 is %.3f" % [v.length(), 10.0 * cos(PI * 0.25)])
	same("speed along the wall", v.length(), 10.0 * cos(PI * 0.25), 0.05)


func test_algorithm_H3_a_corner_that_only_just_catches_lets_by() -> void:
	for overlap: float in [0.2, 0.4]:
		var motion := _scene(_file("t.jump: on jump actor go 3u along up fall(74u/s2)"))
		_block(motion, Vector3(4, 1, 4), Vector3(2.48 - overlap, 2.5, 0)) # its lower side is 2 u up
		await _ticks(5)
		motion.send("jump")
		var top := 0.0
		for i in 40:
			await physics_frame
			top = maxf(top, motion.body.global_position.y)
		note("H3 a corner %.1f u over the body: jumps %.3f of 3 u, moved aside by %.2f" % [overlap, top, motion.body.global_position.x])
		check("caught by %s it gets %f high" % [overlap, top], absf(top - 3.0) < 0.02 if overlap < 0.3 else top < 1.1)
		motion.get_parent().queue_free()
		await process_frame


func test_algorithm_H4_a_body_stands_until_its_last_edge_has_left() -> void:
	for row: Array in [[100.4, 0.0], [100.5, -1.0]]: # the floor ends at 100
		var motion := _scene(_file("t.t: on jump actor go 1u along up fall(74u/s2)"))
		motion.body.position.x = row[0]
		await _ticks(20)
		check("at %s it is at a height of %f" % [row[0], motion.body.global_position.y], motion.body.global_position.y > -0.001 if row[1] == 0.0 else motion.body.global_position.y < -1.0)
		motion.get_parent().queue_free()
		await process_frame


# --- T: time --------------------------------------------------------------

func test_algorithm_T1_a_timeline() -> void:
	_follow("T1 a timeline, 130 ms in", "t.t: score windup 130ms, strike 500ms; on strike actor go 6u along aim in(1, 300ms)", 0.4, "actor.pos",
		func(t: float) -> Vector3: return Vector3(1.0 + 6.0 * clampf((t - 0.13) / 0.3, 0.0, 1.0), 0, 0), 0.001, Callable(),
		func(p: GogomotionPlayer, t: float) -> void: if p.clock == 0.0: p.play("t.t"))


func test_algorithm_T2_after() -> void:
	_follow("T2 after 130ms", "t.t: on hit actor go 6u along aim in(1, 300ms) after 130ms", 0.4, "actor.pos",
		func(t: float) -> Vector3: return Vector3(1.0 + 6.0 * clampf((t - 0.13) / 0.3, 0.0, 1.0), 0, 0), 0.001)


func test_algorithm_T3_a_freeze() -> void:
	_follow("T3 a freeze of 90 ms", "t.t: on hit world.time = 0 hold(90ms), actor go 6u along aim in(1, 300ms)", 0.4, "actor.pos",
		func(t: float) -> Vector3: return Vector3(1.0 + 6.0 * clampf((t - 0.09) / 0.3, 0.0, 1.0), 0, 0), 0.001)


func test_algorithm_T4_an_event_between_two_steps() -> void:
	var up := sqrt(2.0 * 50.0 * 1.1)
	var air := 2.0 * up / 50.0 # 0.4195 s, so that no landing falls on a step
	_follow("T4 landing and jumping, 9 times", "t.t: on hit actor go 1.1u along up fall(50u/s2); on land actor go 1.1u along up fall(50u/s2)", 3.9, "actor.pos",
		func(t: float) -> Vector3: return Vector3(1, up * fposmod(t, air) - 25.0 * pow(fposmod(t, air), 2.0), 0), 0.01)


func test_algorithm_T5_slow_motion() -> void:
	_follow("T5 world.time * 0.3 decay(200ms)", "t.t: on hit world.time * 0.3 decay(200ms), actor go 20u along aim in(1, 1000ms)", 0.8, "actor.pos",
		func(t: float) -> Vector3: return Vector3(1.0 + 20.0 * (t - 0.7 * 0.2 * (1.0 - exp(-t / 0.2))), 0, 0), 0.1)


func test_algorithm_T6_a_jump_that_is_pressed_too_early_is_kept() -> void:
	var pressed := [false]
	var up := sqrt(2.0 * 50.0 * 1.1)
	var air := 2.0 * up / 50.0
	_follow("T6 pressed 80 ms before landing", "t.t: on hit actor go 1.1u along up fall(50u/s2); on jump actor go 1.1u along up fall(50u/s2) if ground", 0.7, "actor.pos",
		func(t: float) -> Vector3: return Vector3(1, up * fposmod(t, air) - 25.0 * pow(fposmod(t, air), 2.0), 0), 0.1, Callable(),
		func(p: GogomotionPlayer, t: float) -> void:
			if p.clock == 0.0: pressed[0] = false
			if t > 0.34 and not pressed[0]:
				pressed[0] = true
				p.send("jump", "", 0.0, 0.15))


func test_algorithm_T7_steps_are_short_however_long_a_tick_is() -> void:
	for row: Array in [[30, 4], [60, 2], [120, 1], [144, 1], [240, 1]]: same("steps in a tick of 1/%d s" % row[0], GogomotionPlayer.steps_for(1.0 / row[0]), row[1])


# --- V: values ------------------------------------------------------------

func test_algorithm_V1_values_add_up_in_a_fixed_order() -> void:
	var book := GogomotionBook.new()
	book.load_files([_file("t.a: on hit actor.lean = 3deg\nt.b: always actor.lean + 2deg\nt.c: always actor.lean * 4")])
	var p := GogomotionPlayer.new()
	p.use_book(book)
	p.send("hit")
	p.answer()
	same("(3 + 2) * 4", p.value("actor.lean"), 20.0)


func test_algorithm_V2_to_V6_standing_values() -> void:
	_follow("V2 always = actor follow(120ms)", "t.t: always cam.pos = actor follow(120ms)", 1.0, "cam.pos",
		func(t: float) -> Vector3: return Vector3(1.0 + 10.0 * (t - 0.12 * (1.0 - exp(-t / 0.12))), 0, 0), 0.05, Callable(),
		func(p: GogomotionPlayer, t: float) -> void: p.base["actor.pos"] = Vector3(1.0 + 10.0 * t, 0, 0))
	var w := TAU * 4.0
	var bend := _solve(-30.0, 0.0, 1.0 / 30.0, 24, func(x: float, v: float) -> float: return -w * w * x - 0.7 * w * v)
	_follow("V3 with stick, spring(4hz, 0.35)", "t.t: with stick actor.bend = 0deg..30deg spring(4hz, 0.35)", 0.8, "actor.bend",
		func(t: float) -> float: return 30.0 + bend[roundi(t * 30.0)], 1.0,
		func(p: GogomotionPlayer) -> void: p.signals.stick = 0.0; p.signals.begin = 1.0)
	_follow("V4 while, both(2, 200ms)", "t.t: while lock cam.dist * 3 both(2, 200ms)", 0.3, "cam.dist",
		func(t: float) -> float: return 1.0 + 2.0 * (0.5 * pow(t / 0.1, 2.0) if t < 0.1 else 1.0 - 0.5 * pow(maxf(0.0, 2.0 - t / 0.1), 2.0)), 0.001, Callable(),
		func(p: GogomotionPlayer, _t: float) -> void:
			if not p.states.get("lock", false):
				p.states.lock = true
				p.settle())
	_follow("V5 outside 2.7u", "t.t: always cam.pos = actor outside 2.7u", 1.0, "cam.pos",
		func(t: float) -> Vector3: return Vector3(maxf(0.0, 1.0 + 10.0 * t - 2.7), 0, 0), 0.001, Callable(),
		func(p: GogomotionPlayer, t: float) -> void: p.base["actor.pos"] = Vector3(1.0 + 10.0 * t, 0, 0))


func test_algorithm_V1_a_value_that_is_set_starts_from_where_it_is() -> void:
	for others: String in ["t.b: always actor.lean + 2deg", "t.b: always actor.lean * 4", "t.b: on hit actor.lean + 5deg hold(1000ms)", "t.b: always actor.lean + 2deg\nt.c: while air actor.lean * 0\nt.d: always actor.lean * 3"]:
		for own: String in ["on lock actor.lean = 10deg out(1, 100ms)", "on hit actor.lean + 6deg hold(1000ms); on lock actor.lean = 10deg out(1, 100ms)", "always actor.lean + 1deg; on lock actor.lean = 10deg out(1, 100ms)"]:
			var book := GogomotionBook.new()
			var read := book.load_files([_file("t.a: %s\n%s" % [own, others])])
			check("refused: %s" % [book.errors], read)
			var p := GogomotionPlayer.new()
			p.use_book(book)
			p.base["actor.lean"] = 3.0
			p.settle()
			p.send("hit")
			p.answer()
			var before: float = p.value("actor.lean")
			p.send("lock")
			p.answer()
			same("%s beside %s" % [own, others], p.value("actor.lean"), before)
			p.step(0.05)
			var half: float = p.value("actor.lean")
			p.step(0.1)
			var after: float = p.value("actor.lean")
			same("half way, %s beside %s" % [own, others], half, (before + after) / 2.0, 0.01)
			p.base["actor.lean"] = 10.0
			same("in the end, %s beside %s" % [own, others], after, p.value("actor.lean"))


func test_algorithm_V4_while_follows_a_goal_that_changes() -> void:
	var out := [Vector3.UP]
	var tilt := func(degrees: float) -> Vector3: return Vector3.UP.rotated(Vector3.BACK, deg_to_rad(degrees))
	var player := _player("while lock actor.lean = normal follow(50ms)")
	player.where = func(words: Array, _about: Variant) -> Variant: return {"aim": Vector3.RIGHT, "normal": out[0]}.get(words[0])
	out[0] = tilt.call(20.0)
	player.states.lock = true
	var worst := 0.0
	var goal := -20.0
	for part in 2: # the state begins; then the slope changes under it
		var from: float = player.value("actor.lean")
		for i in 36:
			player.step(1.0 / 120.0)
			worst = maxf(worst, absf(player.value("actor.lean") - lerpf(goal, from, exp(-(i + 1) / 120.0 / 0.05))))
		out[0] = tilt.call(-30.0)
		goal = 30.0
	note("V4 while, goal changes by 50 degrees: off by %f" % worst)
	check("off by %f" % worst, worst < 0.05)
	player.states.lock = false
	player.step(1.0 / 120.0)
	check("it blends away when the state ends: %f" % player.value("actor.lean"), absf(player.value("actor.lean") - 30.0 * exp(-1.0 / 6.0)) < 0.1)


func test_algorithm_V6_turning_goes_the_short_way_round() -> void:
	for row: Array in [[350.0, 450.0], [120.0, 90.0], [-100.0, -270.0]]: # it looks at 90 degrees, or a full turn away from that
		var player := _player("on lock actor.yaw = target")
		player.base["actor.yaw"] = row[0]
		player.put("target", Vector3(1, 0, -5))
		player.send("lock")
		player.answer()
		same("from %s" % row[0], player.value("actor.yaw"), row[1])


func test_algorithm_V7_inside_keeps_a_place_in_a_box() -> void:
	var motion := _scene(_file("t.t: always cam.pos = actor inside world"))
	motion.places.world = AABB(Vector3(-2, 0, -1), Vector3(5, 4, 2))
	await _ticks(5)
	for row: Array in [[Vector3(1, 0, 0), Vector3(1, 0, 0)], [Vector3(9, 0, 0), Vector3(3, 0, 0)], [Vector3(-9, 0, 5), Vector3(-2, 0, 1)]]:
		motion.put(row[0])
		await _ticks(3)
		same("from %s" % row[0], motion.player.value("cam.pos"), row[1])


func test_algorithm_V8_a_body_stands_square_on_a_slope() -> void:
	for degrees: float in [-30.0, 0.0, 20.0]:
		var player := _player("always actor.lean = normal")
		var out := Vector3.UP.rotated(Vector3.BACK, deg_to_rad(degrees)) # of a slope that rises towards +x
		player.where = func(words: Array, _about: Variant) -> Variant: return {"aim": Vector3.RIGHT, "normal": out}.get(words[0])
		player.settle()
		var things := GogomotionThings.new()
		things.player = player
		same("its up on %s degrees" % degrees, things.pose(Basis.IDENTITY, true, out).basis.y, out)
		things.smoke.free()
		things.free()


func test_algorithm_V9_a_signal_picks_from_a_range() -> void:
	for row: Array in [["with speed cam.dist * 1..1.4", "speed", 0.5, "cam.dist", 1.2], ["with turn actor.lean = -12deg..20deg", "turn", 0.5, "actor.lean", 10.0],
			["with turn actor.lean = -12deg..20deg", "turn", -0.5, "actor.lean", -6.0], ["with climb actor.stretch * 0.8..1.4", "climb", 0.0, "actor.stretch", 1.0]]:
		var player := _player(row[0])
		player.signals[row[1]] = row[2]
		player.settle()
		same("%s at %s" % [row[0], row[2]], player.value(row[3]), row[4])


func test_algorithm_V10_signals_are_read_off_the_movement() -> void:
	var player := _player("on lock actor.lean = 1deg")
	player.top_speed = 10.0
	var dt := 1.0 / 120.0
	for i in range(1, 13):
		player.push("actor", Vector3(10.0 * i * dt / 0.2, 0, 0)) # to full speed within 200 ms
		player.step(dt)
	same("speed", player.signals.speed, 0.5)
	same("accel", player.signals.accel, 1.0)
	for i in range(1, 13):
		player.push("actor", Vector3(5, 0, 0).rotated(Vector3.UP, -PI * 0.5 * i * dt)) # a quarter of a turn each second
		player.step(dt)
	same("turn", player.signals.turn, 0.5)
	player.push("actor", Vector3(0, -2.5, 0))
	player.step(dt)
	same("climb", player.signals.climb, -0.25)


# --- E: things thrown out -------------------------------------------------

func test_algorithm_E1_E2_things_are_spaced_evenly_whatever_the_step() -> void:
	for dt: float in STEPS:
		var book := GogomotionBook.new()
		book.load_files([_file("t.t: on hit actor go 6u along aim in(1, 300ms), emit ghost decay(100ms) every 0.5u, emit spark every 40ms")])
		var p := GogomotionPlayer.new()
		p.put("actor", Vector3.ZERO)
		p.where = func(_words: Array, _about: Variant) -> Variant: return Vector3.RIGHT
		p.use_book(book)
		var ghosts: Array[float] = []
		var sparks := [0]
		p.threw.connect(func(e: Dictionary) -> void:
			if e.thing == "ghost": ghosts.append(e.at.x)
			else: sparks[0] += 1)
		p.send("hit")
		p.answer()
		for i in roundi(0.4 / dt): p.step(dt)
		var worst := 0.0
		for i in range(1, ghosts.size()): worst = maxf(worst, absf(ghosts[i] - ghosts[i - 1] - 0.5))
		note("steps of 1/%d s: %d ghosts, spacing off by %.6f, %d sparks" % [roundi(1.0 / dt), ghosts.size(), worst, sparks[0]])
		check("spacing is off by %f" % worst, worst < 0.001)


func test_algorithm_E3_thrown_things_are_drawn_for_the_moment_of_the_picture() -> void:
	var motion := _scene(_file("t.t: on hit emit shock out(1, 300ms) at feet size 0.5u..3.5u"))
	await _ticks(5)
	motion.send("hit")
	var seen: Array[float] = []
	for i in 48:
		await _pictures().seen
		if motion.things._used: seen.append(motion.things._pool[0].transform.basis.x.length())
	var steps: Array[float] = []
	for i in range(3, seen.size() - 1): steps.append(seen[i + 1] - seen[i])
	var per := Engine.physics_ticks_per_second / roundf(1.0 / root.get_process_delta_time())
	note("E3 a ring grows by %.4f to %.4f u from picture to picture, 10 u/s would be %.4f" % [steps.min(), steps.max(), 10.0 / 60.0 * per])
	check("uneven: %f to %f" % [steps.min(), steps.max()], steps.max() - steps.min() < 0.002)


func test_algorithm_E4_what_is_thrown_by_chance_looks_the_same_each_time() -> void:
	var things := GogomotionThings.new()
	things.player = GogomotionPlayer.new()
	for thing: String in ["dust", "debris", "shard", "spark", "pip", "block"]:
		var shown := []
		for dice: int in [17, 17, 34]:
			things.begin_drawing()
			things.draw_thing({thing = thing, count = 6, at = Vector3.ZERO, dir = Vector3.ZERO, spread = 0.0, size = [], kernel = GogomotionKernel.OUT, a = 2.0, b = 0.3, age = 0.1, life = 0.3,
				dice = dice, strength = 1.0, vel = Vector3.ZERO, place = "", stretch = 1.0, lean = 0.0})
			shown.append(things._pool.slice(0, things._used).map(func(n: MeshInstance3D) -> Transform3D: return n.transform) + [things.smoke._numbers.slice(0, things.smoke._count * 20)])
			things.end_drawing()
		check("%s: the same number throws the same way" % thing, shown[0] == shown[1])
		check("%s: another number throws another way" % thing, shown[0] != shown[2])
	things.free()


func test_algorithm_E5_debris_falls_like_everything_else() -> void:
	var things := GogomotionThings.new()
	things.player = GogomotionPlayer.new()
	var high := []
	for age: float in [0.03, 0.05, 0.07]:
		things.begin_drawing()
		things.draw_thing({thing = "debris", count = 4, at = Vector3.ZERO, dir = Vector3.ZERO, spread = 0.0, size = [], kernel = GogomotionKernel.FALL, a = 30.0, b = 0.0, age = age, life = 0.5,
			dice = 17, strength = 1.0, vel = Vector3.ZERO, place = "", stretch = 1.0, lean = 0.0})
		high.append(things._pool.slice(0, 4).map(func(n: MeshInstance3D) -> float: return n.position.y))
		things.end_drawing()
	for i in 4: same("how its speed changes", (high[2][i] - 2.0 * high[1][i] + high[0][i]) / 0.02 / 0.02, -30.0, 0.05)
	things.free()


# --- P: how a body is held ------------------------------------------------

func test_algorithm_P1_P2_a_body_keeps_its_volume_and_stays_on_the_floor() -> void:
	var things := GogomotionThings.new()
	things.player = GogomotionPlayer.new()
	var low := 0.0
	for stretch: float in [0.6, 1.0, 1.4, 2.3]:
		for spin in range(0, 361, 15):
			things.player.base = {"actor.stretch": stretch, "actor.spin": float(spin)}
			var held := things.pose(Basis.IDENTITY, true)
			same("volume at %s" % stretch, held.basis.determinant(), 1.0)
			var least := INF
			for i in 8: least = minf(least, (held * (Vector3(i & 1, i >> 1 & 1, i >> 2) - Vector3.ONE * 0.5)).y)
			low = maxf(low, absf(least))
	note("lowest corner off the floor by %.6f at most" % low)
	check("a corner is %f away from the floor" % low, low < 0.001)
	things.smoke.free()
	things.free()


# --- K: the camera --------------------------------------------------------

func test_algorithm_K1_K2_zoom_keeps_its_place_on_the_screen() -> void:
	var motion := _scene(_file("t.kick: on hit cam.zoom * 1.38 decay(85ms) at contact"))
	await _ticks(5)
	var place := Vector3(0.5, 0.6, 0.0) # half a cube ahead of the body, 0.6 up
	var before := motion.camera.unproject_position(place)
	var wide := motion.camera.unproject_position(place + Vector3.UP).distance_to(before)
	motion.send("hit")
	var most := 0.0
	var grown := 0.0
	for i in 30:
		await physics_frame
		motion.camera.fov = rad_to_deg(2.0 * atan(motion._opens.y)) # it stands where this tick has put it, so it opens as wide as in this tick
		most = maxf(most, motion.camera.unproject_position(place).distance_to(before))
		grown = maxf(grown, motion.camera.unproject_position(place + Vector3.UP).distance_to(motion.camera.unproject_position(place)) / wide)
	note("the place moves by %.4f points, what is there grows %.3f times" % [most, grown])
	check("the place moves by %f points" % most, most < 0.05)
	check("it grows %f times" % grown, grown > 1.25 and grown <= 1.39)


func test_algorithm_K1_zoom_makes_things_so_many_times_as_big() -> void:
	var motion := _scene(_file("t.t: on hit cam.zoom * 2.5 hold(500ms)"))
	await _ticks(5)
	var middle := Vector3.UP * motion.above
	var wide := func() -> float: return motion.camera.unproject_position(middle).distance_to(motion.camera.unproject_position(middle + motion.camera.global_basis.x))
	var before: float = wide.call()
	motion.send("hit")
	await _ticks(3)
	same("so many times as big", wide.call() / before, 2.5)


func test_algorithm_K3_the_camera_stands_where_it_should() -> void:
	var motion := _scene(_file("t.t: on hit cam.dist * 1.5 hold(500ms), cam.yaw + 30deg hold(500ms), cam.roll + 10deg hold(500ms)"))
	await _ticks(5)
	motion.send("hit")
	await _ticks(3)
	var middle := Vector3.UP * motion.above
	same("distance", motion.camera.global_position.distance_to(middle), motion.away * 1.5, 0.001)
	same("it looks at the middle", (middle - motion.camera.global_position).normalized().dot(-motion.camera.global_basis.z), 1.0, 1.0e-5)


# --- S: smooth between two ticks ------------------------------------------

## What stands still between two ticks shows as steps on a quick screen. A picture is 800 points high here.
func test_algorithm_S_what_changes_between_two_ticks() -> void:
	var motion := _scene(_file("t.run: with stick actor.vel = 0u/s..10u/s follow(60ms) along aim if ground\nt.hit: on hit cam.zoom * 1.38 decay(85ms) at contact, actor.stretch * 1.5 decay(85ms), actor.flash = 1 decay(85ms)"))
	await _ticks(5)
	motion.player.signals.stick = 1.0
	await _ticks(40)
	var per := roundi(1.0 / root.get_process_delta_time() / Engine.physics_ticks_per_second)
	if per < 2:
		note("left out: needs more pictures than ticks, --fixed-fps 240")
		return
	var place := Vector3.ZERO
	var was := {}
	var still := {}
	var wobble := 0.0
	var stood := Vector2.INF
	for i in per * 12:
		if i == per * 2:
			motion.player.signals.stick = 0.0
			motion.player.push("actor", Vector3.ZERO)
		if i == per * 2: motion.send("hit")
		await _pictures().seen
		var eye := motion.camera.get_global_transform_interpolated()
		var now := {"place of the body": motion.body.get_global_transform_interpolated().origin.x, "its stretch": motion.looks.get_global_transform_interpolated().basis.x.length(),
			"place of the camera": eye.origin.length(), "its angle (cam.zoom)": motion.camera.fov, "flash": motion._overlays.actor.albedo_color.a if motion._overlays.has("actor") else 0.0}
		for key: String in now:
			if not still.has(key): still[key] = [0, 0]
			if was.has(key) and i > per * 3:
				still[key][1] += 1
				still[key][0] += int(absf(now[key] - was[key]) < 1.0e-6)
		was = now
	for key: String in still: note("%s stands still in %d of %d pictures" % [key.rpad(24), still[key][0], still[key][1]])


## The place that a zoom holds fast, in every picture.
func test_algorithm_S_zoom_holds_its_place_between_two_ticks() -> void:
	var motion := _scene(_file("t.kick: on hit cam.zoom * 1.38 decay(85ms) at contact"))
	await _ticks(5)
	var place := Vector3(0.5, 0.6, 0.0)
	var seen := func() -> Vector2:
		var eye := motion.camera.get_global_transform_interpolated()
		var p := eye.affine_inverse() * place
		return Vector2(p.x, p.y) / -p.z / tan(deg_to_rad(motion.camera.fov * 0.5)) * 400.0
	await _pictures().seen
	var stood: Vector2 = seen.call()
	motion.send("hit")
	var worst := 0.0
	var after := 0.0
	for i in 60:
		await _pictures().seen
		var off: float = (seen.call() as Vector2).distance_to(stood)
		worst = maxf(worst, off)
		if i > 12: after = maxf(after, off)
	note("the place is off by up to %.2f points of 800 when the zoom begins, %.2f while it fades" % [worst, after])
	check("the place moves by %f points" % worst, worst < 1.0)


# --- G: the crowd on the graphics card ------------------------------------

## Takes the curves out of crowd.gdshader as they stand there and lets the graphics card fill a picture with their values.
func test_algorithm_G1_graphics_card_and_processor_agree() -> void:
	if DisplayServer.get_name() == "headless":
		note("left out: needs a graphics card")
		return
	var text := FileAccess.get_file_as_string("res://addons/gogomotion/crowd.gdshader")
	var curves := text.substr(text.find("const float TURN"), text.find("// The values of one body") - text.find("const float TURN"))
	var rows := [[1, 1.5, 0.4], [2, 2.0, 0.4], [3, 2.0, 0.4], [4, 0.12, 0.0], [5, 3.0, 0.3], [5, 3.0, 1.0], [5, 3.0, 1.5], [6, 0.1, 0.0], [7, 4.0, 0.36], [7, 4.0, 1.0], [7, 4.0, 1.5], [9, 0.09, 0.0]]
	for row: Array in rows:
		var shader := Shader.new()
		shader.code = "shader_type canvas_item;\nrender_mode unshaded, blend_disabled;\nuniform int of_kind;\nuniform float of_a;\nuniform float of_b;\n%s\nvoid fragment() { COLOR = vec4(share(of_kind, floor(FRAGCOORD.x) * 0.01, of_a, of_b, 0.0) * 0.25 + 0.5, 0.0, 0.0, 1.0); }\n" % curves
		var paint := ShaderMaterial.new()
		paint.shader = shader
		for i in 3: paint.set_shader_parameter(["of_kind", "of_a", "of_b"][i], row[i])
		var view := SubViewport.new()
		view.size = Vector2i(60, 2)
		view.use_hdr_2d = true
		view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		var sheet := ColorRect.new()
		sheet.size = Vector2(60, 2)
		sheet.material = paint
		view.add_child(sheet)
		root.add_child(view)
		for i in 3: await RenderingServer.frame_post_draw
		var picture := view.get_texture().get_image()
		var worst := 0.0
		for x in 60:
			worst = maxf(worst, absf((picture.get_pixel(x, 0).r - 0.5) * 4.0 - GogomotionKernel.share(row[0], x * 0.01, row[1], row[2])))
		note("%s(%s, %s): %.5f   format %d" % [GogomotionKernel.NAMES[row[0]], row[1], row[2], worst, picture.get_format()])
		check("%s is off by %f" % [GogomotionKernel.NAMES[row[0]], worst], worst < 0.01)
		view.queue_free()


## A view of its own on nothing but black, 100 points for each u, its lower left corner at (-3, -1).
func _studio() -> SubViewport:
	var view := SubViewport.new()
	view.own_world_3d = true
	view.size = Vector2i(600, 600)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	var eye := Camera3D.new()
	eye.projection = Camera3D.PROJECTION_ORTHOGONAL
	eye.size = 6.0
	eye.position = Vector3(0, 2, 10)
	eye.environment = Environment.new()
	eye.environment.background_mode = Environment.BG_COLOR
	eye.environment.background_color = Color.BLACK
	eye.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	eye.environment.ambient_light_color = Color.WHITE
	view.add_child(eye)
	return view


func _photo(view: SubViewport, wait := 2) -> Image:
	for n in wait: await RenderingServer.frame_post_draw
	return view.get_texture().get_image()


## One body of a crowd, photographed, beside what a GogomotionPlayer and GogomotionThings.pose say about the same sentence.
func test_algorithm_G2_a_crowd_body_stands_where_a_single_one_would() -> void:
	if DisplayServer.get_name() == "headless":
		note("left out: needs a graphics card")
		return
	var book := GogomotionBook.new()
	book.load_files([_file("t.t: on hit actor go 3u along up fall(60u/s2), actor.stretch * 1.8 decay(150ms), actor.spin + 180deg out(2, 400ms), actor.lean + 25deg kick(3hz, 0.4)")])
	var view := _studio()
	var crowd := GogomotionCrowd.new()
	crowd.runs = false
	crowd.use_book(book)
	view.add_child(crowd)
	crowd.fill([Transform3D.IDENTITY])
	crowd.send("hit", 0)
	var player := GogomotionPlayer.new()
	player.put("actor", Vector3.ZERO)
	player.use_book(book)
	player.send("hit")
	player.answer()
	var things := GogomotionThings.new()
	things.player = player
	var worst := 0.0
	await _photo(view, 5) # the first pictures of a new view are not whole yet
	for i in 12:
		for n in 6: player.step(1.0 / 120.0)
		crowd.clock = player.clock
		crowd.show_now()
		var picture := await _photo(view)
		var low := Vector2(INF, INF)
		var high := -low
		for y in 600:
			for x in 600:
				if picture.get_pixel(x, y).r > 0.2:
					low = low.min(Vector2(x, 600 - y - 1))
					high = high.max(Vector2(x + 1, 600 - y))
		var pos: Vector3 = player.value("actor.pos")
		var held := things.pose(Basis.IDENTITY, pos.y < 0.01)
		var want_low := Vector2(INF, INF)
		var want_high := -want_low
		for n in 8:
			var corner := pos + held * (Vector3(n & 1, n >> 1 & 1, n >> 2) - Vector3.ONE * 0.5)
			want_low = want_low.min(Vector2(corner.x + 3.0, corner.y + 1.0) * 100.0)
			want_high = want_high.max(Vector2(corner.x + 3.0, corner.y + 1.0) * 100.0)
		var off := maxf((low - want_low).abs()[(low - want_low).abs().max_axis_index()], (high - want_high).abs()[(high - want_high).abs().max_axis_index()])
		worst = maxf(worst, off)
	note("G2 its outline is off by %.2f points at most, 100 points are 1 u" % worst)
	check("off by %f points" % worst, worst < 2.0)
	things.smoke.free()
	things.free()
	view.queue_free()


func test_algorithm_G3_a_wave_runs_outwards() -> void:
	if DisplayServer.get_name() == "headless":
		note("left out: without a graphics card Godot forgets where the bodies of a crowd stand")
		return
	var book := GogomotionBook.new()
	book.load_files([_file("t.t: on hit actor go 1u along up fall(60u/s2)")])
	var crowd := GogomotionCrowd.new()
	crowd.use_book(book)
	crowd.fill([Transform3D(Basis.IDENTITY, Vector3(4, 0, 0)), Transform3D(Basis.IDENTITY, Vector3(0, 0, -8)), Transform3D(Basis.IDENTITY, Vector3(30, 0, 0))])
	crowd.clock = 1.0
	crowd.send_from("hit", Vector3.ZERO, 20.0, 16.0)
	for row: Array in [[0, 1.2, 0.75, 0.0], [1, 1.4, 0.5, PI * 0.5]]: # when it gets there, how strong it still is, which way it pushes
		for k in 3: same("body %d, number %d" % [row[0], k], crowd._bodies[row[0] * 12 + [0, 2, 3][k]], row[1 + k])
	same("out of reach", crowd._bodies[2 * 12 + 1], -1.0)
	crowd.free()


func test_algorithm_G4_a_crowd_body_fades_as_a_pattern() -> void:
	if DisplayServer.get_name() == "headless":
		note("left out: needs a graphics card")
		return
	var view := _studio()
	for part: float in [0.25, 0.5, 0.75, 1.0]:
		var book := GogomotionBook.new()
		book.load_files([_file("t.t: on hit actor.alpha = %s hold(1000ms)" % part)])
		var crowd := GogomotionCrowd.new()
		crowd.runs = false
		crowd.use_book(book)
		view.add_child(crowd)
		crowd.fill([Transform3D.IDENTITY])
		crowd.send("hit", 0)
		crowd.clock = 0.1
		crowd.show_now()
		var picture := await _photo(view, 5)
		var lit := 0
		for y in 80:
			for x in 80: lit += int(picture.get_pixel(260 + x, 410 + y).r > 0.2) # well inside the body
		note("G4 alpha %.2f: %.4f of the points are drawn" % [part, lit / 6400.0])
		same("alpha %s" % part, lit / 6400.0, part)
		crowd.queue_free()
		await process_frame
	view.queue_free()


func test_algorithm_G5_a_puff_of_smoke_wears_away() -> void:
	if DisplayServer.get_name() == "headless":
		note("left out: needs a graphics card")
		return
	var view := _studio()
	var smoke := GogomotionSmoke.new()
	view.add_child(smoke)
	await _photo(view, 5)
	var was := INF
	for age: float in [0.0, 0.25, 0.5, 0.75, 1.0]:
		smoke.begin()
		smoke.puff(Vector3(0, 2, 0), 3.0, Vector3.RIGHT, age, 0.3, Color.WHITE, 1.0 - age * 0.9)
		smoke.end()
		var picture := await _photo(view, 4)
		var sum := 0.0
		for y in range(0, 600, 4):
			for x in range(0, 600, 4):
				var seen := picture.get_pixel(x, y)
				sum += seen.r if RenderingServer.get_current_rendering_method() == "gl_compatibility" else seen.srgb_to_linear().r # Forward+ and Mobile mix light, not colours
		note("G5 age %.2f: brightness %.1f" % [age, sum])
		check("it is brighter at %s than before" % age, sum < was)
		was = sum
	check("something was seen", was < 100.0)
	view.queue_free()


func test_algorithm_G6_a_style_is_wiped_across_the_picture() -> void:
	if DisplayServer.get_name() == "headless":
		note("left out: needs a graphics card")
		return
	var view := _studio()
	var book := GogomotionBook.new()
	book.load_files([_file("t.a: on style(noir) look.surface = black_white, look.light = hard_shadow, look.finish = gobo_rim; on style look.wipe = 0, look.wipe = 1 in(1, 400ms)")])
	var player := GogomotionPlayer.new()
	player.use_book(book)
	var style := GogomotionStyle.new(view.get_camera_3d())
	style.at_once = true
	style.follow(player)
	view.get_camera_3d().add_child(style)
	view.add_child(GogomotionStyle.lamp())
	style.colors([Color.WHITE])
	player.send("style", "noir")
	player.answer()
	for i in 3:
		for n in 12: player.step(1.0 / 120.0)
		style.update(0.0, [Vector3.ZERO])
		var picture := await _photo(view, 4)
		var found := []
		for x in 600: if absf(picture.get_pixel(x, 20).r - 0.55) < 0.03: found.append(x)
		note("G6 after %d ms the edge of the wipe is at %s of 600 points" % [(i + 1) * 100, found])
		check("%s should be about %d" % [found, 150 * (i + 1)], found.size() in [1, 2] and absf(found[0] - 150 * (i + 1)) <= 2)
	view.queue_free()
