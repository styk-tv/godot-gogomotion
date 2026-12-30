class_name FeelThings
extends FeelShapes
## Draws what sentences throw out (`emit dust 6 out(2, 300ms) at feet`) and what a body trails behind it.
## Everything is worked out from its age, so it can be drawn for any moment, also between two steps.

var player := FeelPlayer.new()
var face := Basis.IDENTITY # of the camera that looks on; flat things turn towards it
var wall := Vector3.ZERO # which way the wall faces that was touched last, if any
var colors := {} # place -> colour, for what is thrown out there: {"socket": DONE}
var ring_size := 0.855 # outer edge of the target, in cubes

var _trail_way := Vector3.RIGHT
var _trail_was := 0.0


## Turned so that +x goes along `way`.
static func heading(way: Vector3) -> Basis:
	return Basis(Vector3.UP, atan2(-way.z, way.x)) if Vector2(way.x, way.z).length() > 0.01 else Basis.IDENTITY


## How a body is held now: turned, leaning, stretched. The origin is its middle, seen from its feet.
## `ahead` is the way it faces, `up` the way out of the floor when it stands on one, `thin` how much
## of a longer body comes out of its height.
func pose(ahead: Basis, stands: bool, up := Vector3.UP, thin := 1.0) -> Transform3D:
	var s: float = player.value("actor.stretch")
	var spin := deg_to_rad(player.value("actor.spin"))
	var high := pow(s, -thin)
	var turn := ahead * Basis(Vector3.RIGHT, deg_to_rad(player.value("actor.roll"))) * Basis(Vector3.BACK, deg_to_rad(-player.value("actor.lean")) - spin)
	var rise := 0.5 * high if stands else 0.5 # on the ground it stays on the ground, also on its corners
	if stands and absf(sin(spin * 2.0)) > 0.01:
		rise = 0.5 * (absf(sin(spin)) * s + absf(cos(spin)) * high)
	return Transform3D(turn * Basis.from_scale(Vector3(s, high, 1.0)), up * rise)


## The ribbon and the smear behind a quick body whose middle is at `middle`. `depth` is for bodies seen from above.
func draw_wake(middle: Vector3, back: Basis, held: Transform3D, depth: bool) -> void:
	var trail: float = player.value("actor.trail")
	if trail > _trail_was or trail < 0.05: # a fading trail stays where it was drawn
		_trail_way = back.x
	_trail_was = trail
	if trail > 0.05:
		back = heading(_trail_way)
		shape(_ribbon, middle - back.x * 0.45, back * Basis.from_scale(Vector3(trail, 0.25 + 0.08 * trail, 1.0)), TENSION, 0.9)
	var blur: float = player.value("actor.blur")
	if blur <= 0.05:
		return
	var long := held.basis.x.length()
	var turn := held.basis.orthonormalized()
	for i in 3 if depth else 1: # one smooth strip, or a few beside each other where the body has depth
		shape(_fade, middle - back.x * 0.45 * long + turn.z * (i - 1) * 0.45 * float(depth), back * Basis.from_scale(Vector3(blur * 1.25, 0.98 * held.basis.y.length(), 1.0)), SHAPE, 0.66)
	if depth:
		for i in 3: # a few lines that show the speed
			var at := middle - back.x * (0.5 + blur * (0.9 - 0.15 * i)) + Vector3.UP * (i - 1) * 0.3 + back.z * (i - 1) * 0.25
			box(at, Vector3(blur * (1.6 - 0.3 * i), 0.03, 0.03), SHAPE, 0.6, back)


## Everything in the air. `ago` seconds ago, for pictures between two steps.
func draw_things(ago := 0.0) -> void:
	for e in player.emitted:
		var age: float = e.age
		e.age = maxf(0.0, age - ago)
		draw_thing(e)
		e.age = age


## The way of one of several things that go out together.
func spread(e: Dictionary, i: int, of := 0) -> Vector3:
	var n: int = of if of > 0 else e.count
	var way: Vector3 = e.dir if e.dir != Vector3.ZERO else Vector3.RIGHT
	if n < 2:
		return way
	var share := i / float(n) if e.spread >= 360.0 else i / float(n - 1) - 0.5
	return way.rotated(Vector3.UP, deg_to_rad(e.spread * share + (22.5 if e.spread >= 360.0 else 0.0)))


## Each kind of emitted thing is one simple shape whose size and fade follow its kernel.
func draw_thing(e: Dictionary) -> void:
	var k := FeelKernel.share(e.kernel, e.age, e.a, e.b)
	var gone := clampf(e.age / e.life, 0.0, 1.0)
	var lo: float = e.size[0] if e.size.size() > 0 else 0.3
	var hi: float = e.size[-1] if e.size.size() > 0 else 1.2
	var rng := RandomNumberGenerator.new()
	rng.seed = e.dice
	var color: Color = colors.get(e.place, TENSION)
	match e.thing:
		"zone": # where it will hit, on the floor
			for i in e.count:
				var way := spread(e, i)
				var from: Vector3 = e.at + way * 0.75 + Vector3.UP * 0.02
				var aside := way.cross(Vector3.UP) * (0.65 if e.count == 1 else 0.3)
				var to: Vector3 = e.at + way * hi + Vector3.UP * 0.02
				for off: Vector3 in [aside, -aside]:
					line(from + off * (1.0 if e.count == 1 else 0.3), to + off, TENSION, 1.0, 0.05)
				line(to + aside, to - aside, TENSION, 1.0, 0.05)
				var flat_way := Basis(way, Vector3.UP, way.cross(Vector3.UP))
				box((from + to) * 0.5, Vector3(from.distance_to(to), 0.01, aside.length() * 1.6), TENSION, 0.16, flat_way)
		"spike": # rises one after the other along the way
			var rows: int = 8 if e.count > 8 else 1
			for i in e.count:
				var way := spread(e, i % rows, rows)
				var n: int = i / rows
				var steps: int = e.count / rows
				var t: float = e.age - n * 0.035
				var up := sin(clampf(t / 0.34, 0.0, 1.0) * PI)
				if t > 0.0 and up > 0.01:
					var big := lerpf(0.45, 0.85, n / float(steps))
					box(e.at + way * lerpf(1.1, hi, n / float(maxi(1, steps - 1))) + Vector3.UP * (up * big * 0.5), Vector3(big * 0.75, up * big, big * 0.75), TENSION, 1.0, Basis(way, Vector3.UP, way.cross(Vector3.UP)), true)
		"shot":
			for i in e.count:
				var way := spread(e, i)
				for n in 6:
					ball(e.at + Vector3.UP * 0.5 + way * maxf(0.0, hi * k - n * 0.16), 0.3, TENSION, 1.0 if n == 0 else 0.3 * (1.0 - n / 6.0))
		"reticle":
			var look := face
			for x: float in [-1.0, 1.0]:
				for y: float in [-1.0, 1.0]:
					var corner: Vector3 = e.at + Vector3.UP * (ring_size if player.base.has("target.pos") and player.has_state("lock") else 0.1) + look.x * x * 1.15 + look.y * y * 1.15
					box(corner - look.x * x * 0.17, Vector3(0.38, 0.07, 0.07), TENSION, 1.0, look, false, true)
					box(corner - look.y * y * 0.17, Vector3(0.07, 0.38, 0.07), TENSION, 1.0, look, false, true)
		"dot": # a warning at the edge, with a ring that closes
			ball(e.at + Vector3.UP * 0.5, 0.42, TENSION)
			ring(e.at + Vector3.UP * 0.5, Vector2.ONE * lerpf(1.3, 0.3, gone), TENSION)
		"crack" when wall != Vector3.ZERO: # in the wall it ran into
			for n in 5:
				var turn := TAU * (n + 0.3 * rng.randf()) / 5.0 + 0.4
				var from: Vector3 = e.at + wall * 0.05 + Vector3.UP * 0.7
				var along := wall.cross(Vector3.UP)
				for j in 3:
					turn += rng.randf_range(-0.6, 0.6)
					var to := from + (Vector3.UP * sin(turn) + along * cos(turn)) * 0.5
					if to.y > 0.02:
						line(from, to, TENSION, 1.0, 0.06)
					from = to
		"ring" when e.dir != Vector3.ZERO: # flies along its axis, seen almost from the side
			hoop(e.at + Vector3.UP * 0.5, lerpf(lo, hi, k), TENSION, 1.0 - gone, Basis(Vector3.UP, 0.28) * Basis(Vector3.BACK, -PI * 0.5))
		"ring": hoop(e.at + Vector3.UP * (0.0 if e.at.y > 0.3 else 0.5) + face.z * 0.55, lerpf(lo, hi, k), color, 1.0 - gone, face * Basis(Vector3.RIGHT, PI * 0.5))
		"shock": ring(e.at + Vector3.UP * 0.03, Vector2.ONE * lerpf(lo, hi, k), color, 1.0 - gone, true)
		"shard", "spark":
			for i: int in e.count if e.place == "feet" and e.thing == "shard" else 0: # along the floor
				var turn := Basis(Vector3.UP, TAU * (i + rng.randf() * 0.4) / e.count)
				line(e.at + turn.x * (0.6 + 0.7 * k) + Vector3.UP * 0.04, e.at + turn.x * (1.05 + 0.75 * k) + Vector3.UP * 0.04, SHAPE, 1.0 - gone * gone, 0.07)
			for i: int in 0 if e.place == "feet" and e.thing == "shard" else e.count:
				var angle: float = TAU * (i + rng.randf() * 0.5) / e.count if e.count > 1 else rng.randf_range(0.4, 2.7)
				var dir := face * Vector3(cos(angle), sin(angle), 0.25 * rng.randf_range(-1, 1))
				var far := gone * 0.9 + 0.25
				var long := 0.32 * (1.0 - gone) + 0.05
				if e.thing == "shard":
					far = lerpf(lo, hi, k) * rng.randf_range(0.7, 1.0) if e.size else 0.25 + 1.5 * k
					long = long if e.size.is_empty() else (0.8 * (1.0 - gone) + 0.05) * rng.randf_range(0.35, 1.0)
				box(e.at + (face.z * 0.55 if player.base.has("target.pos") else Vector3.ZERO) + dir * far, Vector3(long, 0.07, 0.06), TENSION, 1.0 - gone * gone, face * Basis(Vector3.BACK, angle))
		"pip": # small specks left behind, or thrown aside by a jump
			for i in e.count:
				var side: Vector3 = -e.dir * (0.15 + 0.8 * k * rng.randf()) if absf(e.dir.y) < 0.5 else Vector3.RIGHT * rng.randf_range(-0.7, 0.7) * k
				var at: Vector3 = e.at + side + Vector3(0, 0.06 + rng.randf() * (0.9 if absf(e.dir.y) < 0.5 else 0.5) * k, rng.randf_range(-0.4, 0.4))
				box(at, Vector3.ONE * rng.randf_range(0.06, 0.12), SHAPE, 1.0 - gone * gone, Basis(Vector3.BACK, i * 0.7))
		"dust": # torn puffs, blown back by a body that passes or outwards by one that lands
			var across := Vector3(face.x.x, 0.0, face.x.z).normalized()
			var deep := across.cross(Vector3.UP)
			var speed: float = (e.vel * Vector3(1, 0, 1)).length()
			var flow: Vector3 = -e.vel * Vector3(1, 0, 1) / speed if speed > 3.0 else Vector3.ZERO
			for i in e.count if e.place == "contact" and wall != Vector3.ZERO else 0: # knocked off a wall, it falls along it
				var out: Vector3 = wall * rng.randf_range(0.1, 0.7) + Vector3(0, rng.randf_range(-1.6, 0.2), rng.randf_range(-0.4, 0.4))
				smoke.puff(e.at + wall * 0.15 + out * k, lerpf(0.25, 0.8, k) * rng.randf_range(0.65, 1.3), out.normalized(), gone, rng.randf(), SHAPE, (1.0 - gone) * 0.6, 1.5)
				box(e.at + wall * 0.1 + out * (0.3 + 1.2 * k), Vector3(0.07, 0.04, 0.04), SHAPE, 1.0 - gone, Basis(Vector3.BACK, rng.randf_range(-1.5, 1.5)))
			for i in 0 if e.place == "contact" and wall != Vector3.ZERO else e.count:
				var out: Vector3 = flow * rng.randf_range(0.1, 1.0) + Vector3(0, rng.randf_range(-0.12, 0.3), rng.randf_range(-0.3, 0.3)) if flow else across * (1.0 if i % 2 else -1.0) * rng.randf_range(0.5, 1.0) - deep * rng.randf_range(-0.6, 0.6)
				var lift := rng.randf_range(0.15, 1.0)
				var strong: float = sqrt(e.strength)
				var at: Vector3 = e.at + flow * 0.45 + out * (0.1 + 1.0 * k) + Vector3.UP * (0.14 + lift * k)
				smoke.puff(at, lerpf(0.3, 1.2, k) * rng.randf_range(0.65, 1.3), out.normalized() + Vector3.UP * 0.3 * lift, gone, rng.randf(), SHAPE, strong * (1.0 - gone) * 0.6, 1.7)
				for n in rng.randi_range(0, 1): # flecks that fly further than the dust
					var fleck: Vector3 = e.at + out * (0.2 + rng.randf_range(0.8, 1.7) * k) + Vector3.UP * (0.1 + (lift + rng.randf_range(0.0, 0.6)) * k)
					box(fleck, Vector3(rng.randf_range(0.04, 0.1), 0.035, 0.035), SHAPE, strong * (1.0 - gone), Basis(Vector3.BACK, rng.randf_range(-1.5, 1.5)))
		"debris":
			for i in e.count:
				var up := rng.randf_range(2.0, 6.5)
				var at: Vector3 = e.at + Vector3(0, 0.05, 0.3) + Vector3(rng.randf_range(-4.0, 4.0) * e.age, maxf(0.0, up * e.age - 0.5 * e.a * e.age * e.age), rng.randf_range(-1, 1) * e.age)
				box(at, Vector3(1.0, 0.6, 1.0) * rng.randf_range(0.05, 0.13), SHAPE, 1.0 - gone * gone, Basis(Vector3(1, 1, 0).normalized(), e.age * 9.0 + i))
		"block": # a small thing thrown up behind a fast body
			for i in e.count:
				var up: float = (7.0 + 4.0 * rng.randf()) * e.strength
				var at: Vector3 = e.at + Vector3(rng.randf_range(1.0, 5.0) * e.age * e.strength, 0.2 + maxf(0.0, up * e.age - 0.5 * e.a * e.age * e.age), 0.0)
				if e.dice % 2: frame(at, Vector3.ONE * 0.36, SHAPE, 1.0, 0.045, Basis(Vector3.BACK, e.age * 9.0))
				else: ring(at, Vector2.ONE * 0.2, SHAPE, 1.0, false, 0.03)
		"crack": # a jagged line that runs down into the ground, there at once
			var floor_here := Vector3(e.at.x, player.floor_under(e.at), e.at.z) + face.z * 0.05
			var at := floor_here
			for joint: Vector3 in [Vector3(0.24, -0.26, 0), Vector3(0.1, -0.36, 0), Vector3(0.62, -0.6, 0), Vector3(1.0, -0.46, 0)]:
				var to := floor_here + joint * lo
				box((at + to) * 0.5, Vector3(at.distance_to(to) + 0.03, 0.06, 0.06), TENSION, 1.0 - gone * gone, Basis(Vector3.BACK, atan2(to.y - at.y, to.x - at.x)))
				at = to
		"ghost":
			var turn := heading(e.vel) * Basis(Vector3.BACK, deg_to_rad(-e.lean))
			box(e.at + Vector3.UP * 0.5 - face.z * 0.05, Vector3(e.stretch, 1.0 / e.stretch, 0.9), SHAPE, 0.8 * k, turn)
