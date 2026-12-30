extends SceneTree
## What do many bodies cost? godot --headless --fixed-fps 60 --path . --script pages/scale.gd -- <out.json>
## Three ways to move them: a Gogomotion node with a body that collides, a bare GogomotionPlayer, and a crowd on the graphics card.

const HERO := """hero.run: with stick actor.vel = 0u/s..13u/s follow(60ms) along aim if ground
hero.jump: on jump actor go 2.6u along up fall(74u/s2) if ground keep 1, actor.stretch * 0.8 decay(60ms); on land actor.stretch * 1.35 decay(60ms), actor.lean + 8deg kick(3hz, 0.3)
"""
const TICK := 1.0 / 60.0


func _initialize() -> void:
	_go()


func _go() -> void:
	await process_frame
	var path := OS.get_temp_dir().path_join("scale_%d.gogomotion" % OS.get_process_id())
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(HERO)
	file.close()
	var out := {node = [], player = [], crowd_event = [], crowd_tick = []}
	for n: int in [1, 3, 10, 30, 100]: out.node.append([n, await _motion(n, path)])
	for n: int in [1, 10, 100, 1000]: out.player.append([n, _players(n, path)])
	for n: int in [100, 1000, 10000, 100000]:
		var c := _crowd(n)
		out.crowd_event.append([n, c[0]])
		out.crowd_tick.append([n, c[1]])
	print(JSON.stringify(out))
	FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE).store_string(JSON.stringify(out))
	quit()


## Milliseconds for one tick of all: they run, jump and land.
func _motion(n: int, path: String) -> float:
	var ground := StaticBody3D.new()
	var plate := CollisionShape3D.new()
	plate.shape = BoxShape3D.new()
	(plate.shape as BoxShape3D).size = Vector3(4000, 1, 4000)
	plate.position.y = -0.5
	ground.add_child(plate)
	root.add_child(ground)
	var all: Array[Gogomotion] = []
	for i in n:
		var body := CharacterBody3D.new()
		var hull := CollisionShape3D.new()
		hull.shape = BoxShape3D.new()
		(hull.shape as BoxShape3D).size = Vector3(0.96, 0.66, 0.96)
		hull.position.y = 0.65
		body.add_child(hull)
		var looks := Node3D.new()
		looks.position.y = 0.5
		body.add_child(looks)
		body.position = Vector3(0, 0, i * 3.0)
		root.add_child(body)
		var motion := Gogomotion.new()
		motion.body = body
		motion.looks = looks
		motion.setup = [path]
		root.add_child(motion)
		motion.player.signals.stick = 1.0
		all.append(motion)
	for i in 5: await physics_frame
	for motion in all: motion.set_physics_process(false)
	var spent := 0
	for t in 120:
		await physics_frame
		if t % 40 == 0: for motion in all: motion.send("jump")
		var from := Time.get_ticks_usec()
		for motion in all: motion._physics_process(TICK)
		spent += Time.get_ticks_usec() - from
	for motion in all:
		motion.body.free()
		motion.free()
	ground.free()
	return spent / 120.0 / 1000.0


func _players(n: int, path: String) -> float:
	var book := GogomotionBook.new()
	book.load_files([path])
	var all: Array[GogomotionPlayer] = []
	for i in n:
		var one := GogomotionPlayer.new()
		one.put("actor", Vector3.ZERO)
		one.gravity = 74.0
		one.top_speed = 24.0
		one.where = func(words: Array, _who: Variant) -> Variant: return Vector3.RIGHT if words[0] == "aim" else null
		one.use_book(book)
		one.signals.stick = 1.0
		all.append(one)
	var spent := 0
	for t in 120:
		if t % 40 == 0: for one in all: one.send("jump")
		var from := Time.get_ticks_usec()
		for one in all:
			for i in 2: one.step(TICK / 2.0)
			one.value("actor.pos")
			one.value("actor.stretch")
			one.value("actor.lean")
		spent += Time.get_ticks_usec() - from
	return spent / 120.0 / 1000.0


## [one event for all, one picture without an event], both in milliseconds of the processor.
func _crowd(n: int) -> Array:
	var book := GogomotionBook.new()
	var path := OS.get_temp_dir().path_join("scale_crowd.gogomotion")
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string("many.hit: on hit actor.pos + 2u kick(2hz, 0.3) along up, actor.stretch * 0.7 decay(80ms)\n")
	file.close()
	book.load_files([path])
	var crowd := GogomotionCrowd.new()
	crowd.runs = false
	root.add_child(crowd)
	crowd.use_book(book)
	var places := []
	for i in n: places.append(Transform3D(Basis.IDENTITY, Vector3(i % 300, 0, i / 300)))
	crowd.fill(places)
	crowd.show_now()
	var event := 0
	var still := 0
	for i in 8:
		var from := Time.get_ticks_usec()
		crowd.send_all("hit")
		crowd.show_now()
		event += Time.get_ticks_usec() - from
		from = Time.get_ticks_usec()
		for k in 10: crowd.show_now()
		still += Time.get_ticks_usec() - from
	crowd.free()
	return [event / 8.0 / 1000.0, still / 80.0 / 1000.0]
