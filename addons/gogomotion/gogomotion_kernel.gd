class_name GogomotionKernel
## The ten ways to move, as formulas of age in seconds. Nothing here remembers
## anything between frames, so the result does not depend on the frame rate.

enum { NONE, IN, OUT, BOTH, FOLLOW, SPRING, DECAY, KICK, SHAKE, HOLD, FALL }

const NAMES := ["none", "in", "out", "both", "follow", "spring", "decay", "kick", "shake", "hold", "fall"]
const FOREVER := 1.0e9


## Share of the full amount at age `t`. `a` and `b` are the kernel's arguments.
static func share(kind: int, t: float, a := 0.0, b := 0.0, dice := 0) -> float:
	if t < 0.0:
		return 0.0
	match kind:
		IN:
			return pow(clampf(t / b, 0.0, 1.0), a)
		OUT:
			return 1.0 - pow(1.0 - clampf(t / b, 0.0, 1.0), a)
		BOTH:
			var s := clampf(t / b, 0.0, 1.0)
			return 0.5 * pow(2.0 * s, a) if s < 0.5 else 1.0 - 0.5 * pow(2.0 - 2.0 * s, a)
		FOLLOW:
			return 1.0 - exp(-t / a)
		SPRING:
			var w := TAU * a
			if absf(b - 1.0) < 1.0e-4: # damped just so much that it no longer swings
				return 1.0 - (1.0 + w * t) * exp(-w * t)
			if b > 1.0: # creeps there, with a slow part and a quick one
				var slow := _slow(w, b)
				var quick := w * w / slow
				return 1.0 - (quick * exp(-slow * t) - slow * exp(-quick * t)) / (quick - slow)
			var wd := w * sqrt(1.0 - b * b)
			return 1.0 - exp(-b * w * t) * (cos(wd * t) + b * w / wd * sin(wd * t))
		DECAY:
			return exp(-t / a)
		KICK:
			var w := TAU * a
			if absf(b - 1.0) < 1.0e-4:
				return w * t * exp(1.0 - w * t)
			if b > 1.0:
				var slow := _slow(w, b)
				var quick := w * w / slow
				var top := log(quick / slow) / (quick - slow)
				return (exp(-slow * t) - exp(-quick * t)) / (exp(-slow * top) - exp(-quick * top))
			var wd := w * sqrt(1.0 - b * b)
			var peak := atan2(sqrt(1.0 - b * b), b) / wd
			return exp(-b * w * (t - peak)) * sin(wd * t) / sin(wd * peak)
		SHAKE:
			return tremble(t * a, dice) * (exp(-t / b) if b > 0.0 else 1.0)
		HOLD:
			return 1.0 if t < a - 1.0e-6 else 0.0
	return 1.0


## How fast the slow part of a spring fades that is damped with 1 or more.
static func _slow(w: float, b: float) -> float:
	return w * (b - sqrt(b * b - 1.0))


## Swings from side to side once per cycle, by a different amount each time.
static func tremble(cycles: float, dice: int) -> float:
	var half := cycles * 2.0
	var n := int(floor(half))
	return lerpf(_swing(n, dice), _swing(n + 1, dice), smoothstep(0.0, 1.0, half - n))


static func _swing(n: int, dice: int) -> float:
	var size := 1.0 if n == 0 else 0.4 + 0.6 * float(absi(hash(n * 7919 + dice)) % 1000) / 1000.0
	return size if n % 2 == 0 else -size


## Seconds until nothing visible happens any more.
static func length(kind: int, a := 0.0, b := 0.0) -> float:
	match kind:
		IN, OUT, BOTH: return b
		FOLLOW: return 7.0 * a
		SPRING, KICK: return maxf(5.0 / b, 8.0) / (TAU * a) if b < 1.0 else 8.0 / _slow(TAU * a, b)
		DECAY: return 6.0 * a
		SHAKE: return 6.0 * b if b > 0.0 else FOREVER
		HOLD: return a
	return 0.0


## True for kernels that jump and come back, false for those that arrive and stay.
static func returns(kind: int) -> bool:
	return kind in [DECAY, KICK, SHAKE, HOLD]
