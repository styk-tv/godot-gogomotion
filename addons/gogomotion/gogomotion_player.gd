class_name GogomotionPlayer
extends RefCounted
## Plays the sentences of a GogomotionBook. The game sends events, signals and states and
## reads back values such as "actor.pos" or "cam.zoom". It never sees a node.

signal raised(event: String, detail: String)
signal threw(thing: Dictionary) # one `emit`: what, how many, where, how long

const VECTORS := ["pos", "vel", "aim"]
const ONES := ["stretch", "alpha", "gravity", "zoom", "time", "gap", "dist", "side", "rate"]
const SIGNED := ["accel", "travel", "turn", "stick", "climb"]
const DIRECTIONS := ["aim", "vel", "up", "down", "side", "hit", "normal", "stick", "rail", "ramp", "best", "behind"] # places that are ways, not points
const BENDS := ["stick", "best", "rail"] # ways that are asked for again at every step
const ENOUGH := 1.0e-6
const STEP_UP := 0.6 # u a walking body can step up
const LONGEST := 1.0 / 120.0 # s; contacts are noticed between steps, so steps are short, however slowly pictures come

var signals := {} # name -> number, set by the game
var states := {} # name -> true, set by the game
var where := Callable() # where.call(words, subject) -> Vector3; the game's own places
var base := {} # values at rest
var emitted: Array[Dictionary] = []
var ground := 0.0 # height of the floor where `floor_at` is not used
var floor_at := Callable() # floor_at.call(pos) -> [height, name of the surface]; -INF where there is none
var gravity := 0.0 # u/s2 for a body that walks off an edge, unless a sentence takes over
var top_speed := 0.0 # u/s; above 0 the signals speed, accel, climb and turn are read off the actor itself
var clock := 0.0
var cast: PackedStringArray = [] # the subjects it plays; empty: all. So each of many doors can have a player of its own

var _listeners := {} # event -> [[id, part number, detail, clauses]]
var _standing: Array[Dictionary] = [] # clauses under with, while and always
var _scores_of := {} # id -> steps
var _scores: Array[Dictionary] = []
var _effects: Array[Dictionary] = []
var _waiting: Array[Dictionary] = []
var _repeats: Array[Dictionary] = []
var _moves := {} # subject -> what is moving it now
var _velocity := {}
var _home := {}
var _last_gravity := {}
var _was := Vector3.ZERO # the actor's level speed one step ago
var _queue: Array[Dictionary] = []
var _kept: Array[Dictionary] = [] # sent, but nothing could answer yet
var _set := {} # what some sentence gives a value of its own, not only an addition
var _dice := 0
var _pace := 1.0 # how fast time ran up to the event that is being answered


func put(subject: String, pos: Vector3) -> void:
	base[subject + ".pos"] = pos
	_home[subject] = pos


## Puts it somewhere without anything that still moves it, and gives it another place to return to.
func put_back(subject: String, pos: Vector3, home: Vector3) -> void:
	_moves.erase(subject)
	_velocity[subject] = Vector3.ZERO
	base[subject + ".pos"] = pos
	_home[subject] = home


## Something is already moving when the game begins.
func push(subject: String, v: Vector3) -> void:
	_velocity[subject] = v


## Nothing moves, nothing is in the air, every value is at rest. Signals and the sentences stay.
func start_over() -> void:
	for store: Variant in [base, states, emitted, _scores, _moves, _velocity, _home, _last_gravity, _queue, _kept]:
		store.clear()
	_was = Vector3.ZERO


## Uses the sentences named in `only`, and what they `use`; every sentence of the book when it is
## empty. Positions and running moves survive this, so
## a changed file can be swapped in while things are in the air.
func use_book(book: GogomotionBook, only: Array = []) -> void:
	_listeners.clear()
	_standing.clear()
	_scores_of.clear()
	_effects.clear()
	_waiting.clear()
	_repeats.clear()
	_set.clear()
	for id: String in (book.with_used(only) if only else book.sentences.keys()):
		var parts: Array = book.sentences[id]
		for n in parts.size():
			var part: Dictionary = parts[n]
			if cast and part.has("clauses"):
				part = part.merged({clauses = part.clauses.filter(func(c: Dictionary) -> bool: return c.subject in cast)}, true)
			for c: Dictionary in part.get("clauses", []):
				if c.kind == "go" or c.kind == "set" and c.op == "=":
					_set[c.subject + ".pos" if c.kind == "go" else c.key] = true
			match part.lead:
				"score":
					_scores_of[id] = part.steps
				"on":
					var detail := "/".join(part.event.slice(1))
					if not _listeners.has(part.event[0]):
						_listeners[part.event[0]] = []
					_listeners[part.event[0]].append([id, n, detail, part.clauses])
				"with", "while", "always":
					for c: Dictionary in part.clauses:
						_standing.append({
							c = c, id = id, lead = part.lead, watch = part.get("signal", part.get("state", "")),
							on = false, fresh = false, age = 0.0, from = 0.0, level = 0.0, y = null, speed = 0.0, due = 0.0, last = Vector3.ZERO,
						})


## Starts a sentence's timeline, `wait` seconds from now.
func play(id: String, wait := 0.0) -> void:
	if _scores_of.has(id):
		_scores.append({steps = _scores_of[id], next = 0, left = wait})


## `keep`: for so many seconds it is tried again when no sentence could answer it, so that
## a jump pressed just before landing still counts.
func send(event: String, detail := "", late := 0.0, keep := 0.0) -> void:
	_queue.append({event = event, detail = detail, late = late, keep = keep})


## Answers everything that was sent, now instead of at the end of the next step. For what the game
## notices after a step: `send("touch", "wall", 0.004)` and then this.
func answer() -> void:
	if _queue.is_empty():
		return
	var guard := 100
	while not _queue.is_empty() and guard > 0:
		guard -= 1
		_handle(_queue.pop_front())
	_read_speed(0.0) # what depends on a state shows in the same frame as the event that began it
	_run_standing(0.0, 0.0)


func has_state(name: String) -> bool:
	if name == "air":
		return _is_up("actor")
	if name == "rising" or name == "falling":
		return _is_up("actor") and (velocity_of("actor").y > 0.0) == (name == "rising")
	if name == "ground":
		return not _is_up("actor")
	if _scores.any(func(s: Dictionary) -> bool: return s.get("now", "") == name):
		return true # this step of a timeline is running
	var m: Dictionary = _moves.get("actor", {})
	return states.get(name, false) or (m.get("event", "") == name and not m.done)


## True if some sentence decides this value, so nobody else has to.
func sets(key: String) -> bool:
	return _set.has(key)


## True while it moves over the floor by its own speed: it walks, coasts or turns round.
func walks(subject: String) -> bool:
	return _moves.get(subject, {}).get("kind", "") in ["walk", "coast", "glide"] and not _is_up(subject)


## True if some sentence waits for this very event.
func hears(event: String, detail: String) -> bool:
	return _listeners.get(event, []).any(func(l: Array) -> bool: return l[2] == detail)


## The game's own physics had the last word: the body got as far as `pos` and cannot go on against `normal`.
func blocked(subject: String, pos: Vector3, normal: Vector3) -> void:
	base[subject + ".pos"] = pos
	var v := velocity_of(subject)
	v -= normal * minf(0.0, v.dot(normal))
	_velocity[subject] = v
	if _moves.has(subject):
		var mine: Vector3 = _moves[subject].v
		_moves[subject].v = mine - normal * minf(0.0, mine.dot(normal))


## Something else carried the body along: a lift, a door, a scene that begins elsewhere.
func shift(subject: String, by: Vector3) -> void:
	base[subject + ".pos"] += by
	if _moves.has(subject):
		_moves[subject].from += by


## Up is another way now. Everything that has a place or a direction is seen from there.
func turn(change: Basis) -> void:
	for store: Dictionary in [base, _velocity, _home]:
		for key: String in store:
			if store[key] is Vector3:
				store[key] = change * store[key]
	_was = change * _was
	for list: Array in [_moves.values(), emitted, _standing, _effects, _repeats]:
		for one: Dictionary in list:
			for key: String in one:
				if one[key] is Vector3:
					one[key] = change * one[key]


## True while something moves it, or is about to.
func moves(subject: String) -> bool:
	return _moves.has(subject) and not _moves[subject].done or _waiting.any(func(w: Dictionary) -> bool: return w.c.kind == "go" and w.c.subject == subject)


func velocity_of(subject: String) -> Vector3:
	return _velocity.get(subject, Vector3.ZERO)


## Where `go to home` leads.
func home_of(subject: String) -> Vector3:
	return _home.get(subject, Vector3.ZERO)


## In how many steps a game should take `dt`, looking for contacts after each.
static func steps_for(dt: float) -> int:
	return maxi(1, ceili(dt / LONGEST - 0.01))


## Puts everything that always holds in its place at once. For the first picture, which has no step before it.
func settle() -> void:
	_read_speed(0.0)
	_run_standing(0.0, 0.0)


func step(dt: float) -> void:
	while dt > ENOUGH: # a freeze can end in the middle of a frame; the rest of the frame then runs
		var part := dt
		for e in _effects:
			if e.c.key == "world.time" and e.c.kernel == GogomotionKernel.HOLD and e.c.a - e.age > ENOUGH:
				part = minf(part, e.c.a - e.age)
		_step(part)
		dt -= part


func _step(dt: float) -> void:
	clock += dt
	_pace = maxf(0.0, value("world.time"))
	var motion_dt := dt * _pace
	_run_scores(motion_dt)
	_run_moves(motion_dt)
	_read_speed(motion_dt)
	_run_effects(dt, motion_dt)
	_run_waiting(motion_dt)
	_run_standing(dt, motion_dt)
	_run_repeats(motion_dt)
	_run_emitted(motion_dt)
	for q in _kept:
		q.keep -= dt
		if q.keep > 0.0:
			_queue.append(q)
	_kept.clear()
	answer()


## accel is 1 when full speed is reached within 200 ms, turn is 1 at half a turn per second.
func _read_speed(dt: float) -> void:
	if top_speed <= 0.0:
		return
	var v := velocity_of("actor")
	var level := Vector3(v.x, 0.0, v.z)
	signals.speed = minf(1.0, v.length() / top_speed)
	signals.climb = clampf(v.y / top_speed, -1.0, 1.0)
	if dt > ENOUGH:
		signals.accel = clampf((level.length() - _was.length()) / top_speed / dt * 0.2, -1.0, 1.0)
		signals.turn = clampf(-_was.signed_angle_to(level, Vector3.UP) / dt / PI, -1.0, 1.0) if minf(level.length(), _was.length()) > 0.5 else 0.0
		_was = level


## What a value is right now: the last `=`, plus every `+`, times every `*`.
func value(key: String) -> Variant:
	var parts := _parts(key)
	return parts[0] if parts[0] is String else (parts[0] + parts[1]) * parts[2]


func _parts(key: String) -> Array:
	var channel := key.get_slice(".", 1)
	@warning_ignore("incompatible_ternary")
	var rest: Variant = Vector3.ZERO if channel in VECTORS else (1.0 if channel in ONES else 0.0)
	var v: Variant = base.get(key, rest)
	if v is String: return [v] # a name, as in look.surface = warm
	@warning_ignore("incompatible_ternary")
	var plus: Variant = Vector3.ZERO if channel in VECTORS else 0.0
	var times := 1.0
	for s in _standing:
		if s.c.key != key or s.y == null:
			continue
		match s.c.op:
			"=": v = lerp(v, s.y, s.level)
			"+": plus += s.y * s.level
			"*": times *= lerpf(1.0, s.y, s.level)
	for e in _effects:
		if e.c.key != key:
			continue
		var share := GogomotionKernel.share(e.c.kernel, e.age, e.c.a, e.c.b, e.dice)
		match e.c.op:
			"=": v = lerp(v if GogomotionKernel.returns(e.c.kernel) else e.from, e.amount, share)
			"+": plus += _spread_shake(e, share) if e.shaky else e.amount * share
			"*": times *= lerpf(1.0, e.amount, share)
	return [v, plus, times]


## Where the camera looks when it would look at `centre`: turned to cam.aim, moved by cam.pos and cam.height, and so that
## the place named by a zoom (`cam.zoom * 1.4 decay(85ms) at contact`) stays where it is on screen.
func framed(centre: Vector3) -> Vector3:
	base["cam.aim"] = centre
	var c: Vector3 = value("cam.aim") + value("cam.pos") + Vector3.UP * value("cam.height")
	for e in _effects:
		if e.get("pivot") != null:
			c = e.pivot + (c - e.pivot) / float(value("cam.zoom"))
			break
	return c


## A tremble without a direction runs on two axes that do not agree.
func _spread_shake(e: Dictionary, share: float) -> Vector3:
	return Vector3(share, 0.7 * GogomotionKernel.share(e.c.kernel, e.age, e.c.a, e.c.b, e.dice + 1), 0.0) * e.amount


# --- events ---------------------------------------------------------------

func _handle(q: Dictionary) -> void:
	_pace = maxf(0.0, value("world.time"))
	var heard: Array = _listeners.get(q.event, []).filter(func(l: Array) -> bool: return l[2] == "" or l[2] == q.detail)
	if q.get("keep", 0.0) > 0.0 and not _can_answer(heard):
		_kept.append({event = q.event, detail = q.detail, late = 0.0, keep = q.keep})
		return
	raised.emit(q.event, q.detail)
	var ready := heard.map(func(l: Array) -> Array: return [l[0], l[3].filter(func(c: Dictionary) -> bool: return not c.cond or has_state(c.cond))])
	for l: Array in ready: # what held when it began holds for the whole sentence
		for c: Dictionary in l[1]:
			_begin(l[0], c, q.late, q.event)


## Whether something would move now. A squash alone is no answer to a jump.
func _can_answer(heard: Array) -> bool:
	var going := []
	for l: Array in heard:
		going.append_array(l[3].filter(func(c: Dictionary) -> bool: return c.kind == "go" or c.get("channel", "") == "vel"))
	return going.is_empty() or going.any(func(c: Dictionary) -> bool: return not c.cond or has_state(c.cond))


func _begin(id: String, c: Dictionary, late: float, event: String) -> void:
	if c.after > late + ENOUGH:
		var later := c.duplicate()
		later.after = 0.0
		_waiting.append({id = id, c = later, left = c.after - late, event = event})
		return
	late -= c.after
	match c.kind:
		"set": _start_set(id, c, late, event)
		"go": _start_go(id, c, late, event)
		"emit":
			if c.every > 0.0 or c.every_u > 0.0:
				_repeats.append({c = c, left = c.count if c.count > 0 else -1, due = 0.0, event = event, last = value(c.subject + ".pos")})
			else:
				_emit(c, late, signals.get(c.by, 1.0) if c.by else 1.0)


func _run_scores(dt: float) -> void:
	for s in _scores.duplicate():
		s.left -= dt
		while s.left <= ENOUGH:
			if s.next == s.steps.size():
				_scores.erase(s)
				break
			var step_now: Array = s.steps[s.next]
			s.now = "/".join(step_now[0])
			send(step_now[0][0], "/".join(step_now[0].slice(1)), maxf(0.0, -s.left))
			s.left += step_now[1]
			s.next += 1


func _run_waiting(dt: float) -> void:
	for w in _waiting.duplicate():
		w.left -= dt
		if w.left <= ENOUGH:
			_waiting.erase(w)
			_begin(w.id, w.c, maxf(0.0, -w.left), w.event)


# --- set ------------------------------------------------------------------

func _start_set(id: String, c: Dictionary, late: float, event := "") -> void:
	if c.channel == "vel":
		_start_velocity(c, late, event)
		return
	var now: Variant = value(c.key)
	for e in _effects.duplicate():
		if e.id != id or e.c.key != c.key:
			continue
		if not GogomotionKernel.returns(e.c.kernel) and (is_same(e.c, c) or e.age >= GogomotionKernel.length(e.c.kernel, e.c.a, e.c.b)):
			base[c.key] = _applied(e.c, base.get(c.key, value(c.key)), e.amount) # it had arrived; start from here
		_effects.erase(e)
	var beside := _parts(c.key)
	if beside.size() == 3 and beside[2] != 0.0: # what the others add and multiply comes on top again
		now = now / beside[2] - beside[1]
	for s in _standing:
		if s.id == id and s.c.key == c.key:
			s.y = null # starts again from nothing
	var amount: Variant = _amount(c)
	if c.kernel == GogomotionKernel.NONE:
		base[c.key] = _applied(c, base.get(c.key, now), amount)
		return
	_dice += 17
	var shaky: bool = c.channel in VECTORS and amount is float
	@warning_ignore("incompatible_ternary")
	_effects.append({id = id, c = c, age = late, from = now, amount = amount, dice = _dice, shaky = shaky,
		pivot = _where(c.at, c.subject) if c.at and c.channel == "zoom" else null})


func _applied(c: Dictionary, v: Variant, amount: Variant) -> Variant:
	match c.op:
		"+": return v + amount
		"*": return v * amount
	return amount


func _run_effects(dt: float, motion_dt: float) -> void:
	for e in _effects.duplicate():
		e.age += dt if e.c.subject == "cam" or e.c.channel == "time" else motion_dt
		if e.age < GogomotionKernel.length(e.c.kernel, e.c.a, e.c.b) - ENOUGH:
			continue
		if GogomotionKernel.returns(e.c.kernel):
			_effects.erase(e)
		elif e.c.op == "=":
			base[e.c.key] = e.amount
			_effects.erase(e)


## The amount of a clause, with its direction or place worked in.
func _amount(c: Dictionary, from: Variant = null) -> Variant:
	if c.named: return c.named
	if c.place:
		var there := _where(c.place, c.subject)
		if c.channel in ["yaw", "lean"] and c.place[0] not in DIRECTIONS:
			there -= value(c.subject + ".pos")
		match c.channel:
			"yaw": # turn towards it the short way; without a direction stay as it is
				var now: float = base.get(c.key, 0.0) if from == null else from
				return now + wrapf(rad_to_deg(atan2(-there.z, there.x)) - now, -180.0, 180.0) if Vector2(there.x, there.z).length() > 0.5 else now
			"lean": # stands upright on a slope, seen in the direction it moves
				var ahead := velocity_of(c.subject) * Vector3(1, 0, 1)
				return rad_to_deg(atan2(there.dot((ahead if ahead.length() > 0.5 else _where(["aim"], c.subject)).normalized()), there.y)) if there != Vector3.ZERO else 0.0
			"height": return there.y
		if c.channel in VECTORS:
			var way := _where(c.along, c.subject).normalized() if c.along else Vector3.ZERO
			return way * there.dot(way) if c.along else there # with `along`, only that part of it
		return there.x
	var size: float = c.lo
	if c.by:
		var s: float = signals.get(c.by, 0.0)
		size = lerpf(c.lo, c.hi, s) if c.lo != c.hi else c.lo * s
	@warning_ignore("incompatible_ternary")
	return _where(c.along, c.subject).normalized() * size if c.along and c.channel in VECTORS else size


# --- with, while, always --------------------------------------------------

func _run_standing(dt: float, motion_dt: float) -> void:
	for s in _standing:
		var c: Dictionary = s.c
		var d: float = dt if c.subject == "cam" else motion_dt
		var on: bool = s.lead != "while" or has_state(s.watch)
		if c.cond and not has_state(c.cond):
			on = false
		if on != s.on:
			s.on = on
			s.fresh = on
			s.age = 0.0
			s.from = s.level
			if s.has("shown"):
				emitted.erase(s.shown)
				s.erase("shown")
			if on and c.kind == "go":
				_start_go(s.id, c, 0.0, "") # not named after the state, or the move would keep its own reason alive
			elif c.kind == "go" and _moves.has(c.subject) and is_same(_moves[c.subject].c, c):
				_moves[c.subject].done = true # the rope or the rail ends here
				_moves[c.subject].falls = gravity
			s.due = 0.0
		else:
			s.age += d
		match c.kind:
			"emit": _stand_emit(s, d)
			"set": _stand_set(s, d)


func _stand_set(s: Dictionary, d: float) -> void:
	var c: Dictionary = s.c
	if c.channel == "vel":
		_steer(s, d)
		return
	var goal := 1.0 if s.on else 0.0
	if s.lead != "while":
		s.level = goal
	elif c.kernel == GogomotionKernel.FOLLOW:
		s.level = lerpf(s.level, goal, 1.0 - exp(-d / c.a))
	else:
		s.level = lerpf(s.from, goal, GogomotionKernel.share(c.kernel, s.age, c.a, c.b) if not GogomotionKernel.returns(c.kernel) else 1.0)
	if not s.on and s.level < 0.001:
		s.y = null
		return
	var x: Variant = _amount(c, s.y) if c.place else _ranged(s)
	if c.along and not c.place and c.channel in VECTORS:
		x = _where(c.along, c.subject).normalized() * x
	if c.kernel == GogomotionKernel.SHAKE:
		var size: float = x if x is float else x.length()
		var t := Vector3(GogomotionKernel.tremble(clock * c.a, 1), 0.7 * GogomotionKernel.tremble(clock * c.a, 2), 0.0)
		@warning_ignore("incompatible_ternary")
		s.y = t * size if c.channel in VECTORS else t.x * size
	elif s.y == null or c.kernel == GogomotionKernel.NONE or s.lead == "while" and c.kernel != GogomotionKernel.FOLLOW:
		s.y = _held_back(c, base.get(c.key, x * 0.0) if s.y == null else s.y, x) if c.outside > 0.0 else x
	elif c.kernel == GogomotionKernel.FOLLOW:
		s.y = lerp(s.y, _held_back(c, s.y, x), 1.0 - exp(-d / c.a))
	elif c.kernel == GogomotionKernel.SPRING:
		var w: float = TAU * c.a
		for i in 4: # small steps keep a stiff spring steady
			s.speed += (w * w * (x - s.y) - 2.0 * c.b * w * s.speed) * d / 4.0
			s.y += s.speed * d / 4.0
	if c.inside and c.channel in VECTORS and where.is_valid():
		var kept: Variant = where.call(["inside"] + c.inside, s.y)
		if kept is Vector3:
			s.y = kept


## Walking, and steering while in the air. A dash is not steered; on a rope one can only add speed, with `if rope`.
func _steer(s: Dictionary, d: float) -> void:
	var c: Dictionary = s.c
	var who: String = c.subject
	var m: Dictionary = _moves.get(who, {})
	if not s.on or d <= 0.0 or m.get("kind", "walk") not in ["walk", "fly", "coast", "round" if c.cond == "rope" else ""]:
		return
	var way := _where(c.along if c.along else ["stick"], who).normalized()
	if m.get("kind", "") == "round" and m.v.dot(way) >= _ranged(s):
		return
	var v: Vector3 = m.v if m else velocity_of(who)
	var share := 1.0 - exp(-d / c.a) if c.kernel == GogomotionKernel.FOLLOW else 1.0
	var now := Vector3(v.x, 0.0, v.z)
	if m.get("kind", "") == "coast" and c.op == "=":
		if _ranged(s) <= now.length():
			return # it slides on until more speed is asked for than it still has
		m = {}
	if m.is_empty() and c.op == "+":
		return # nothing to steer
	if m.is_empty():
		m = _walk(who, c, now)
	# with `+` it only pushes along its own direction and leaves the rest of the speed alone
	m.v = (now + way * (_ranged(s) - now.dot(way)) * share if c.op == "+" else now.lerp(way * _ranged(s), share)) + Vector3.UP * v.y


func _walk(who: String, c: Dictionary, v: Vector3) -> Dictionary:
	var m := {id = "", c = c, event = "", age = 0.0, from = base[who + ".pos"], v = v, g = 0.0, kind = "walk", ends = GogomotionKernel.FOREVER, done = false}
	_moves[who] = m
	return m


## True while a sentence such as `with stick actor.vel = …` drives this body on the ground.
func _is_driven(who: String) -> bool:
	return _standing.any(func(s: Dictionary) -> bool: return (s.on or s.c.cond == "ground") and s.c.channel == "vel" and s.c.subject == who and s.c.op == "=")


## `outside 2u`: nothing happens until the goal is further away than that.
func _held_back(c: Dictionary, y: Variant, goal: Variant) -> Variant:
	if c.outside <= 0.0:
		return goal
	if c.at == ["home"]: # measured from where it rests, not from where it is now
		y = base.get(c.key, goal * 0.0)
	var gap: Variant = goal - y
	var far: float = gap.length() if gap is Vector3 else absf(gap)
	return y if far <= c.outside else goal - gap / far * c.outside


## Signals that point both ways are neutral in the middle, whatever the range is.
func _ranged(s: Dictionary) -> float:
	var c: Dictionary = s.c
	if s.lead != "with":
		return c.lo
	var x: float = signals.get(s.watch, 0.0)
	if s.watch not in SIGNED or c.lo == c.hi:
		return lerpf(c.lo, c.hi, x)
	var middle := 1.0 if c.op == "*" else 0.0
	return lerpf(middle, c.hi, x) if x >= 0.0 else lerpf(middle, c.lo, -x)


# --- go -------------------------------------------------------------------

func _start_go(id: String, c: Dictionary, late: float, event: String) -> void:
	var s: String = c.subject
	_rewind(s, late)
	late *= maxf(0.0, value("world.time")) # a freeze that begins in the same sentence holds it here
	var pos: Vector3 = value(s + ".pos") if not _moves.has(s) else base[s + ".pos"]
	base[s + ".pos"] = base.get(s + ".pos", pos) # the camera may never have been put anywhere
	var old: Dictionary = _moves.get(s, {})
	var v: Vector3 = velocity_of(s) * c.keep
	var m := {id = id, c = c, event = event, age = 0.0, from = pos, v = v, g = 0.0, kind = "path", ends = GogomotionKernel.length(c.kernel, c.a, c.b), done = false}
	m.to = _reach(c.place, s) if c.guide == "to" else Vector3.ZERO
	m.had = Vector2(velocity_of(s).x, velocity_of(s).z).length()
	m.dir = _where(c.place, s).normalized() if c.guide == "along" else Vector3.ZERO
	match c.guide:
		"over": # the rest of the move it interrupts, turned along the surface
			var normal := _where(["normal"], s).normalized()
			m.kind = "slide"
			m.v = v - normal * v.dot(normal)
			m.ends = old.ends - old.age if old.get("kind", "") in ["path", "slide"] else GogomotionKernel.FOREVER
			if c.place[0] == "wall": # runs level, however fast it was still rising when it got there
				m.v.y = 0.0
			if c.place[0] == "rail": # keeps what it has along the rail
				m.v = _where(["rail"], s).normalized() * v.length()
		"round":
			m.to = _where(c.place, s)
			m.kind = "round"
			if c.kernel == GogomotionKernel.FALL or c.lo == INF:
				m.ends = GogomotionKernel.FOREVER
				m.g = c.a if c.kernel == GogomotionKernel.FALL else 0.0
			else:
				m.kind = "orbit" # a given way along the circle in a given time
		_:
			if c.kernel == GogomotionKernel.FALL:
				m.kind = "fly"
				m.g = c.a
				m.ends = GogomotionKernel.FOREVER
				if c.guide == "to" and c.lo == INF:
					m.v = Vector3.ZERO
				elif c.guide == "to": # up to the given height, and down again just there
					var up := sqrt(2.0 * c.lo / c.a)
					var down := sqrt(2.0 * maxf(0.0, c.lo + pos.y - m.to.y) / c.a)
					m.v = ((m.to - pos) * Vector3(1, 0, 1)) / (up + down) + Vector3.UP * c.a * up
				elif c.lo != INF:
					var height: float = lerpf(c.lo, c.hi, signals.get(c.by, 0.0)) if c.by else c.lo
					var has := v.dot(m.dir) # a rising platform gives its speed to the jump
					m.v = v - m.dir * has + m.dir * (sqrt(2.0 * c.a * height) + maxf(0.0, has))
	_moves[s] = m
	if m.kind == "fly":
		_velocity[s] = m.v # known at once, also to the clauses that follow in the same sentence
	if late > 0.0:
		_run_move(s, m, late)


## An event that came `late` seconds before the end of a step finds the body where it was then, not where
## the step has taken it. That makes a jump the same height and length however long the steps are.
func _rewind(s: String, late: float) -> void:
	var m: Dictionary = _moves.get(s, {})
	late *= _pace
	if late <= 0.0 or m.is_empty() or m.done:
		return
	if m.kind == "fly":
		late = minf(late, m.age)
		var g: float = m.g * value(s + ".gravity")
		m.v += Vector3.UP * g * late
		base[s + ".pos"] -= m.v * late + Vector3.DOWN * 0.5 * g * late * late
		_velocity[s] = m.v
	else:
		base[s + ".pos"] -= velocity_of(s) * late


## `actor.vel = 0u/s follow(240ms)`: the body coasts on by itself. `actor.vel * -1 both(2, 200ms)` turns
## it round within that time. Without a kernel the speed changes at once, also in the air.
func _start_velocity(c: Dictionary, late: float, event: String) -> void:
	var s: String = c.subject
	_rewind(s, late)
	late *= maxf(0.0, value("world.time"))
	var v := velocity_of(s)
	var way := _where(c.along, s).normalized() if c.along else v.normalized()
	var part := way * v.dot(way)
	var goal: Vector3 = v - part + (part * c.lo if c.op == "*" else (part if c.op == "+" else Vector3.ZERO) + way * c.lo)
	if c.kernel == GogomotionKernel.NONE:
		_velocity[s] = goal
		if _moves.has(s):
			_moves[s].v = goal
			if late > 0.0:
				_run_move(s, _moves[s], late)
		else:
			_walk(s, c, goal)
		return
	var m := {id = "", c = c, event = event, age = 0.0, from = base[s + ".pos"], v = v, was = v, to = goal, g = 0.0,
		kind = "coast" if c.kernel == GogomotionKernel.FOLLOW else "glide", ends = GogomotionKernel.length(c.kernel, c.a, c.b), done = false}
	_moves[s] = m
	if late > 0.0:
		_run_move(s, m, late)


func _run_moves(dt: float) -> void:
	for s: String in _moves.keys():
		var m: Dictionary = _moves[s]
		if m.done and m.kind == "fly" and not m.has("rests"):
			m.rests = true # for one step it still has its speed, for a move that wants to keep it
		elif m.done:
			_moves.erase(s)
			if m.kind == "glide":
				_run_move(s, _walk(s, m.c, m.to), dt + m.age - m.ends)
				continue
			_velocity[s] = Vector3.ZERO
			if _is_up(s) and m.get("falls", 0.0) > 0.0:
				_moves[s] = _falling(m)
				_run_move(s, _moves[s], dt)
		else:
			_run_move(s, m, dt)
	if _hangs():
		_moves.actor = _falling({id = "", kind = "walk", age = 0.0, from = base["actor.pos"], v = velocity_of("actor"), c = {}, falls = gravity})
		_run_move("actor", _moves.actor, dt)


## In the air, and nothing moves it or is about to. Only for a body that feels the floor: what has none may float.
func _hangs() -> bool:
	return gravity > 0.0 and floor_at.is_valid() and base.has("actor.pos") and not _moves.has("actor") and not moves("actor") and _is_up("actor") and not _is_called("actor")


## Something that was sent, or a later step of a running timeline, will move it. It waits for its cue where it is.
func _is_called(subject: String) -> bool:
	var coming := _queue.map(func(q: Dictionary) -> Array: return [q.event, q.detail])
	for s in _scores:
		for one: Array in s.steps.slice(s.next):
			coming.append([one[0][0], "/".join(one[0].slice(1))])
	for one: Array in coming:
		for l: Array in _listeners.get(one[0], []):
			if (l[2] == "" or l[2] == one[1]) and l[3].any(func(c: Dictionary) -> bool: return c.kind == "go" and c.subject == subject):
				return true
	return false


func _falling(after: Dictionary) -> Dictionary:
	return after.merged({kind = "fly", v = after.v if after.kind in ["slide", "walk"] else Vector3.ZERO, g = after.falls, ends = GogomotionKernel.FOREVER, done = false, event = "", c = after.c.merged({then = [], guide = "along"}, true)}, true)


func _run_move(s: String, m: Dictionary, dt: float) -> void:
	if dt <= 0.0:
		return
	var key := s + ".pos"
	var c: Dictionary = m.c
	var was: Vector3 = base[key]
	var used := minf(dt, m.ends - m.age) if m.kind != "fly" else dt
	var before: float = m.age
	m.age += dt
	match m.kind:
		"path":
			var share := GogomotionKernel.share(c.kernel, minf(m.age, m.ends), c.a, c.b)
			if c.guide == "to":
				base[key] = m.from.lerp(m.to, share)
			else:
				if c.place[0] in BENDS:
					m.dir = _where(c.place, s).normalized() # may bend on the way
				base[key] = was + m.dir * c.lo * (share - GogomotionKernel.share(c.kernel, before, c.a, c.b))
			if _flies_with(s) > 0.0:
				m.falls = _flies_with(s)
		"slide":
			base[key] = was + m.v * used
		"walk":
			_step_on(s, key, m, used)
			if m.kind == "fly":
				return
		"glide": # small steps, because the speed changes on the way
			for i in 4:
				var share := GogomotionKernel.share(c.kernel, before + used * (i + 0.5) / 4.0, c.a, c.b)
				m.v = m.was.lerp(m.to, share)
				base[key] += m.v * used / 4.0
		"orbit":
			var arm: Vector3 = m.from - m.to
			var turned: float = c.lo * GogomotionKernel.share(c.kernel, minf(m.age, m.ends), c.a, c.b) / maxf(0.01, Vector2(arm.x, arm.z).length())
			base[key] = m.to + arm.rotated(Vector3.UP, turned)
		"coast":
			var gone := exp(-used / c.a)
			base[key] = was + m.to * used + (m.v - m.to) * c.a * (1.0 - gone)
			m.v = m.to + (m.v - m.to) * gone
		"round":
			_swing(key, m, dt)
		"fly":
			_fly(s, key, m, dt)
			return
	if used > 0.0:
		_velocity[s] = (base[key] - was) / used if m.kind != "coast" else m.v
	if m.age >= m.ends - ENOUGH:
		m.done = true
		if c.then:
			send(c.then[0], "/".join(c.then.slice(1)), maxf(0.0, m.age - m.ends))


## Height of the floor under a place.
func floor_under(pos: Vector3) -> float:
	return _floor(pos)[0]


## Height of the floor under a place, and what it is called.
func _floor(pos: Vector3) -> Array:
	return floor_at.call(pos) if floor_at.is_valid() else [ground, ""]


## A walking body follows the floor up, down and on a lift, and climbs steps. Where the floor falls away it leaves it.
func _step_on(s: String, key: String, m: Dictionary, dt: float) -> void:
	var was: Vector3 = base[key]
	var under := _floor(was)
	var lift: float = clampf(under[0] - was.y, -0.6, 0.6) if under[0] > -INF else 0.0
	var next: Vector3 = was + Vector3(m.v.x, 0.0, m.v.z) * dt
	var there := _floor(next + Vector3.UP * lift)
	var rise: float = there[0] - was.y - lift
	var slope := 1.3 * Vector2(next.x - was.x, next.z - was.z).length() + 0.03
	if rise >= -slope and rise <= maxf(slope, STEP_UP + 0.001):
		base[key] = Vector3(next.x, there[0], next.z)
		m.on = there[1]
		return
	if gravity <= 0.0 and not floor_at.is_valid():
		base[key] = next
		return
	var v := velocity_of(s)
	base[key] = was + v * dt
	m.merge({kind = "fly", v = v, g = gravity, walks = true, c = m.c.merged({then = [], guide = "along"}, true)}, true)
	send("leave", m.get("on", ""))


func _fly(s: String, key: String, m: Dictionary, dt: float) -> void:
	var g: float = m.g * value(s + ".gravity")
	var p: Vector3 = base[key]
	var floor_y: float = m.to.y if m.c.guide == "to" else _floor(p + Vector3(m.v.x, 0.0, m.v.z) * dt)[0]
	var fall := dt
	var landed := false
	var height := p.y - floor_y
	if height + m.v.y * dt - 0.5 * g * dt * dt <= 0.0 and g > 0.0 and m.v.y - g * dt < 0.0:
		fall = maxf(0.0, (m.v.y + sqrt(maxf(0.0, m.v.y * m.v.y + 2.0 * g * height))) / g)
		landed = fall <= dt + ENOUGH
		fall = minf(fall, dt)
	base[key] = p + m.v * fall + Vector3.DOWN * 0.5 * g * fall * fall
	if m.c.guide == "to" and m.c.lo == INF and m.from.y > m.to.y: # comes down on the very place, also from a little beside it
		var share := clampf((m.from.y - base[key].y) / (m.from.y - m.to.y), 0.0, 1.0)
		base[key] = Vector3(lerpf(m.from.x, m.to.x, share), base[key].y, lerpf(m.from.z, m.to.z, share))
	m.v += Vector3.DOWN * g * fall
	_velocity[s] = m.v
	m.falls = m.g
	if landed:
		base[key].y = floor_y
		_velocity[s] = Vector3(m.v.x, 0.0, m.v.z)
		if m.c.guide == "to" and m.get("had", 0.0) > 0.0: # the distance set its speed in the air; now it has its own again
			_velocity[s] = _velocity[s].normalized() * m.had
		m.done = true
		if (_is_driven(s) or m.has("walks")) and m.c.guide != "to": # and runs on
			_step_on(s, key, _walk(s, m.c, _velocity[s]), maxf(0.0, dt - fall))
		var then: Array = m.c.then if m.c.then else ["land"]
		send(then[0], "/".join(then.slice(1)), dt - fall)


## A rope: the same fall, held at a fixed distance.
func _swing(key: String, m: Dictionary, dt: float) -> void:
	var arm: Vector3 = base[key] - m.to
	var length := arm.length()
	for i in 4:
		var h := dt / 4.0
		m.v += Vector3.DOWN * m.g * h
		var next: Vector3 = base[key] + m.v * h
		var held: Vector3 = m.to + (next - m.to).normalized() * length
		m.v += (held - next) / h
		base[key] = held


## Gravity a body goes back to when a move leaves it in the air.
func _flies_with(s: String) -> float:
	return _last_gravity.get(s, 0.0) if _is_up(s) else 0.0


func _is_up(s: String) -> bool:
	var m: Dictionary = _moves.get(s, {})
	if m.get("kind", "") == "fly":
		_last_gravity[s] = m.g
	var pos: Vector3 = base.get(s + ".pos", Vector3.ZERO)
	return m.get("kind", "") != "walk" and pos.y > _floor(pos)[0] + 0.001


# --- emit -----------------------------------------------------------------

func _emit(c: Dictionary, late: float, strength := 1.0, back := Vector3.ZERO, count := 0) -> void:
	var life := GogomotionKernel.length(c.kernel, c.a, c.b)
	if c.kernel == GogomotionKernel.FALL:
		life = 0.5
	elif c.kernel == GogomotionKernel.NONE:
		life = 0.3
	_dice += 17
	emitted.append({
		thing = c.thing, count = count if count else maxi(1, c.count), at = back + (_where(c.at, c.subject) if c.at else value(c.subject + ".pos")),
		dir = _where(c.along, c.subject).normalized() if c.along else Vector3.ZERO, spread = c.spread, size = c.size,
		kernel = c.kernel, a = c.a, b = c.b, age = late, life = life, dice = _dice, strength = strength, vel = velocity_of(c.subject), place = c.at[0] if c.at else "",
		stretch = value(c.subject + ".stretch"), lean = value(c.subject + ".lean"),
	})
	threw.emit(emitted[-1])


func _run_emitted(dt: float) -> void:
	for e in emitted:
		e.age += dt
	emitted = emitted.filter(func(e: Dictionary) -> bool: return e.age < e.life - ENOUGH)


func _run_repeats(dt: float) -> void:
	for r in _repeats.duplicate():
		var c: Dictionary = r.c
		var running: bool = _moves.has(c.subject) and _moves[c.subject].event == r.event and not _moves[c.subject].done
		if r.left == 0 or (r.left < 0 and not running):
			_repeats.erase(r)
		else:
			_repeat(r, c, dt, 1.0)


func _repeat(r: Dictionary, c: Dictionary, dt: float, strength: float) -> void:
	var pos: Vector3 = value(c.subject + ".pos")
	var way: Vector3 = (r.last - pos).normalized()
	r.due -= dt if c.every > 0.0 else pos.distance_to(r.last)
	r.last = pos
	var one := 1 if r.get("left", -1) > 0 else 0 # `ring 3 every 90ms` is one ring at a time, three times
	while r.due <= ENOUGH and r.get("left", -1) != 0:
		var over := maxf(0.0, -r.due) # how long ago, or how far back, it was really due
		if c.every > 0.0:
			_emit(c, over, strength, Vector3.ZERO, one)
		else:
			_emit(c, 0.0, strength, way * over, one)
		r.due += c.every if c.every > 0.0 else c.every_u
		if r.get("left", -1) > 0:
			r.left -= 1


func _stand_emit(s: Dictionary, d: float) -> void:
	var c: Dictionary = s.c
	var strength: float = signals.get(c.by if c.by else s.watch, 0.0) if c.by or s.lead == "with" else 1.0
	if not s.on or strength < 0.05:
		s.last = value(c.subject + ".pos")
	elif c.every > 0.0 or c.every_u > 0.0:
		_repeat(s, c, d, strength)
	elif s.fresh:
		s.fresh = false
		_emit(c, 0.0, strength)
		if s.lead == "while" and c.kernel == GogomotionKernel.NONE: # there for as long as the state lasts
			s.shown = emitted[-1]
			s.shown.life = GogomotionKernel.FOREVER
	elif s.has("shown"):
		s.shown.at = _where(c.at, c.subject) if c.at else value(c.subject + ".pos")


# --- places ---------------------------------------------------------------

## Where a body stops when it goes to something: the game may say where they touch.
func _reach(words: Array, subject: String) -> Vector3:
	var touching: Variant = where.call(["touching"] + words, subject) if where.is_valid() else null
	return touching if touching is Vector3 else _where(words, subject)


func _where(words: Array, subject: String) -> Vector3:
	if words.is_empty():
		return Vector3.ZERO
	match words[0]:
		"up": return Vector3.UP
		"down": return Vector3.DOWN
		"vel": return velocity_of(subject)
		"home": return home_of(subject)
		"start":
			return _moves[subject].from if _moves.has(subject) else base.get(subject + ".pos", Vector3.ZERO)
		"feet", "ground", "end": return base.get(subject + ".pos", Vector3.ZERO)
		"last" when base.has(words[1] + ".pos"): return value(words[1] + ".pos")
		"toward", "behind": # the level way from the first to the second
			return (_where([words[2]], subject) - _where([words[1]], subject)) * Vector3(1, 0, 1)
	if base.has(words[0] + ".pos"):
		return value(words[0] + ".pos")
	var there: Variant = where.call(words, subject) if where.is_valid() else null
	return there if there is Vector3 else Vector3.ZERO
