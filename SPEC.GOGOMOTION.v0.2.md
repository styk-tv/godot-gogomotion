# SPEC.GOGOMOTION v0.2: how gogomotion moves things

This is a guide to every algorithm in the gogomotion library: what it is for, the mathematics behind it, which parts Godot does, and how exact it is. You need no background in animation or mathematics beyond school level. If you only want to use the library, start with the [README](README.md). To see each algorithm move, with charts and a sentence to change, open [site/algorithms.html](site/algorithms.html).

Every number here was measured on this version with Godot 4.8, by [tests/algorithms.gd](tests/algorithms.gd) unless the text says otherwise. [Section 9](#9-check-it-yourself) shows how to repeat it.

**Contents:** [1 The short answer](#1-the-short-answer) · [2 Words](#2-words-you-need) · [3 One jump, from text to picture](#3-one-jump-from-text-to-picture) · [4 The catalog](#4-the-catalog) · [5 Which Godot features are used](#5-which-godot-features-are-used) · [6 Is it optimal?](#6-is-it-optimal) · [7 What was wrong](#7-what-was-wrong) · [8 All 119 pieces](#8-all-119-pieces) · [9 Check it yourself](#9-check-it-yourself)

## 1. The short answer

**Is anything in gogomotion a keyframe animation? No.** The library and its examples contain no `AnimationPlayer`, `AnimationTree`, `Tween`, `Curve` or `Path3D`. While both example scenes ran for 240 ticks each, Godot had no tween and no animation player at work.

A *keyframe animation* is a list of poses at fixed times, recorded beforehand; the computer fills in what lies between. Gogomotion records nothing. It asks "how long ago did this begin?" and calculates the answer. That is why an effect can start at any moment, overlap with others, and change while the game runs.

The values in between come from four sources:

| Source | What it does | How exact |
|---|---|---|
| **A formula of age** | Most effects and moves: the ten curves, jumps, dashes, coasting | Exact at every frame rate |
| **Small steps** | Whatever depends on something that keeps changing: a camera chasing a body, a rope, walking with the stick | Nearly exact; the error halves when the step halves |
| **Godot's engine** | Collisions, rays, and the pictures between two ticks | Godot's own |
| **The graphics card** | Crowds, smoke and render styles | Same curves as the processor, within 0.002 |

**Does it use the best Godot primitives?** For moving bodies, colliding and smoothing between ticks: yes. The curves are gogomotion's own formulas in GDScript. They are slower per call than Godot's built-in ones, but make up only about 1 to 4 % of a tick. The one place where real time can be saved is the search for the floor. [Section 6](#6-is-it-optimal) has the numbers.

**Is everything right?** Every algorithm now passes its test. Checking them one by one found five small mistakes; [section 7](#7-what-was-wrong) says what they were and how they were fixed.

## 2. Words you need

| Word | Meaning |
|---|---|
| **u** | The unit of length: the edge of one cube. `u/s` is speed, `u/s2` is acceleration |
| **tick** | One round of Godot's physics, normally 60 a second. Gogomotion works in ticks |
| **picture** | One image on the screen. A quick screen shows several for each tick |
| **step** | Gogomotion cuts a tick into steps of at most 1/120 s, so that nothing is missed in between |
| **age** | Seconds since an effect began |
| **share** | How much of an effect applies now: 0 is nothing, 1 is all of it. It can go above 1 or below 0 when something swings |
| **curve** | A formula that turns age into share |
| **lerp** | "Linear interpolation": the point between A and B. `lerp(A, B, 0.25)` lies a quarter of the way |
| **τ** (tau) | How quickly something fades or catches up: after one τ about 63 % is done, after three τ 95 % |
| **hz** | Swings per second |
| **damping** | How soon a swing dies down: 0 never, 1 just so much that it no longer swings |
| **event** | Something that happens at one moment: `jump`, `hit`, `land` |
| **signal** | A strength that changes all the time: `stick`, `speed` |
| **state** | Something that is true for a while: `air`, `wall` |
| **clause, sentence** | `actor.stretch * 0.8 decay(50ms)` is a clause: what, how much, along which curve. A sentence is a line of clauses with the event, signal or state they belong to |

## 3. One jump, from text to picture

```
hero.jump: on jump actor go 2.6u along up fall(74u/s2) if ground
```

1. **Reading.** `GogomotionBook` checks each word against [words.txt](addons/gogomotion/words.txt) and turns the line into data. A line with a mistake is refused, and the last good version stays.
2. **The event.** The game calls `motion.send("jump")`. The player finds the clause that listens to `jump` and checks `if ground`.
3. **The start.** How fast must a body leave the floor to get 2.6 u high when gravity is 74 u/s²? `v = √(2 · 74 · 2.6) = 19.6 u/s`.
4. **Every step** (1/120 s) the body moves on by the law of falling: `height = 19.6 · t − ½ · 74 · t²`.

   | Time | 0 | 100 ms | 200 ms | 265 ms | 300 ms | 400 ms | 500 ms | 530 ms |
   |---|---|---|---|---|---|---|---|---|
   | Height | 0 | 1.59 u | 2.44 u | **2.60 u** | 2.56 u | 1.93 u | 0.56 u | 0, lands |

5. **Collisions.** After each step Godot's `move_and_collide` takes the real body there. If a wall is in the way, the body stops at it, and gogomotion sends the event `touch`.
6. **Landing** almost never falls exactly on a step. Gogomotion works out the precise moment, sends `land`, and tells the answer how late it is. Nine jumps in a row stay within 0.00001 u of the exact path.
7. **The picture.** Between two ticks Godot itself places the body, so it moves smoothly on a 144 Hz screen as well.

## 4. The catalog

Each entry has a short name, such as **M4**, that the tests and the index of pieces use too. On the site it also has a name in words, `moves.jump`, which is its address: [site/algorithms-moves.html#moves.jump](site/algorithms-moves.html#moves.jump). The column *Kind* means:

- **exact**: calculated directly, without step errors. The largest error measured on a curve or a move was 0.00005; the other entries were checked to 0.001.
- **steps**: worked out step by step. The error is given for the steps gogomotion really takes (1/120 s).
- **Godot**: the engine does it.

### C. The ten curves

All of them are in [gogomotion_kernel.gd](addons/gogomotion/gogomotion_kernel.gd), in one function: `GogomotionKernel.share(kind, age, a, b)`. In the formulas `t` is the age, `T` the duration, `s = t / T` runs from 0 to 1, and `w = 2π · hz`.

**Curves that arrive and stay**

| | Curve | Feels like | Formula for the share |
|---|---|---|---|
| **C1** | `in(p, T)` | Starts slowly, ends fast: a strike, a slam. `in(1, T)` is an even speed | `s^p` |
| **C2** | `out(p, T)` | Starts fast, ends slowly: an arrow that sticks, a door that settles | `1 − (1 − s)^p` |
| **C3** | `both(p, T)` | Slow, fast, slow: a deliberate movement | `½ · (2s)^p` up to the middle, then the mirror image |
| **C4** | `follow(τ)` | Catches up quickly, then ever more slowly | `1 − e^(−t/τ)` |
| **C5** | `spring(hz, d)` | Overshoots and swings into place | `1 − e^(−d·w·t) · (cos(v·t) + d·w/v · sin(v·t))` with `v = w · √(1 − d²)` |

**Curves that jump up and come back**

| | Curve | Feels like | Formula for the share |
|---|---|---|---|
| **C6** | `decay(τ)` | There at once, then fades: a flash, a squash | `e^(−t/τ)` |
| **C7** | `kick(hz, d)` | Is knocked away and swings back: a hit, a landing | `e^(−d·w·t) · sin(v·t)`, scaled so that its highest point is 1 |
| **C8** | `shake(hz, τ)` | Trembles from side to side by a different amount each time | Random heights, joined by `smoothstep`, times `e^(−t/τ)` |
| **C9** | `hold(T)` | On, then off | 1 until `T`, then 0 |

**The one that is not a share**

| | Curve | Feels like | Formula |
|---|---|---|---|
| **C10** | `fall(g)` | Gravity | `v · t − ½ · g · t²`, see M4 |

This is how they run over 400 ms, taken from the library's own function:

| Curve | Shape | 0 ms | 50 | 100 | 200 | 300 | 400 ms |
|---|---|---|---|---|---|---|---|
| `in(1, 400ms)` | `▁▁▁▁▁▂▂▂▂▃▃▃▃▄▄▄▄▅▅▅▅▆▆▆▆▇▇▇▇████` | 0.00 | 0.12 | 0.25 | 0.50 | 0.75 | 1.00 |
| `in(2, 400ms)` | `▁▁▁▁▁▁▁▁▁▁▁▁▂▂▂▂▂▃▃▃▄▄▄▅▅▅▆▆▇▇███` | 0.00 | 0.02 | 0.06 | 0.25 | 0.56 | 1.00 |
| `in(3, 400ms)` | `▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁▂▂▂▂▃▃▃▄▄▅▅▆▆▇██` | 0.00 | 0.00 | 0.02 | 0.12 | 0.42 | 1.00 |
| `out(2, 400ms)` | `▁▁▁▂▂▃▃▄▄▄▅▅▅▆▆▆▆▇▇▇▇████████████` | 0.00 | 0.23 | 0.44 | 0.75 | 0.94 | 1.00 |
| `both(2, 400ms)` | `▁▁▁▁▁▁▁▁▁▂▂▂▃▃▄▄▄▅▅▆▆▇▇▇▇████████` | 0.00 | 0.03 | 0.12 | 0.50 | 0.88 | 1.00 |
| `follow(80ms)` | `▁▂▃▃▄▅▅▆▆▇▇▇▇▇███████████████████` | 0.00 | 0.46 | 0.71 | 0.92 | 0.98 | 0.99 |
| `spring(4hz, 0.35)` | `▁▁▂▃▄▅▆▇███████▇▇▇▆▆▆▆▆▆▆▆▆▇▇▇▇▇▇` | 0.00 | 0.53 | 1.18 | 1.06 | 0.93 | 1.03 |
| `spring(4hz, 1)` | `▁▁▂▂▃▄▅▆▆▇▇▇█████████████████████` | 0.00 | 0.36 | 0.72 | 0.96 | 1.00 | 1.00 |
| `decay(80ms)` | `█▇▆▆▅▄▄▃▃▂▂▂▂▂▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁` | 1.00 | 0.54 | 0.29 | 0.08 | 0.02 | 0.01 |
| `kick(4hz, 0.35)` | `▂▅▇████▇▅▄▃▂▁▁▁▁▁▁▁▂▂▂▃▃▃▃▃▃▃▃▃▂▂` | 0.00 | 1.00 | 0.49 | −0.29 | 0.08 | 0.00 |
| `shake(9hz, 150ms)` | `█▇▄▂▁▁▂▄▅▅▅▄▃▂▃▃▄▄▄▄▄▃▃▃▃▄▄▄▄▄▃▃▃` | 1.00 | −0.61 | 0.28 | 0.04 | −0.02 | −0.03 |
| `hold(200ms)` | `████████████████▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁▁` | 1.00 | 1.00 | 1.00 | 0.00 | 0.00 | 0.00 |

The shape runs from its lowest to its highest value; `kick` and `shake` also go below 0.

A few things worth knowing:

- **C1 to C3 are Godot's own easing.** They equal `Tween.interpolate_value` to 0.0000003 and `ease()` to the last digit, for powers from 1 to 3. Powers may be fractions: `in(1.5, 120ms)` is common.
- **C4 and C6 are the same law**, once towards a goal and once away from the start: the further there is to go, the faster it goes. Unlike the well-known `x = lerp(x, goal, 0.1)` in every frame, they do not depend on the frame rate.
- **C5 and C7 solve the equation of a real spring**, `acceleration = −w² · x − 2 · d · w · speed`. Compared with a very fine step-by-step solution they are off by at most 0.00005, for dampings of 0.2, 0.6, 1 and 1.5. From damping 1 on there is no swing, and a second formula takes over.
- **C8 is not noise that wanders.** It changes sides with every half swing, so it always reads as a shake. The same effect shakes the same way each time it is calculated.
- **Curves that never quite arrive are cut off** when almost nothing is left: at most 1 %, for every damping tried from 0.1 to 1.5 ([D4](#7-what-was-wrong)).

### M. The ways to move a body

All of them are in [gogomotion_player.gd](addons/gogomotion/gogomotion_player.gd). A body has one move at a time; a new one replaces the old.

| | Sentence | What it does | How | Kind |
|---|---|---|---|---|
| **M1** | `go 5u along aim out(1.3, 220ms)` | A given distance in a direction: a dash | Each step adds `distance × (share now − share before)`, so other pushes are kept. Towards `stick`, `best` or `rail` it may bend on the way | exact |
| **M2** | `go to target in(1.5, 120ms)` | To a place: a strike | `from.lerp(to, share)` | exact |
| **M3** | `go 6u round anchor in(1, 500ms)` | Along a circle on the floor | Turns the arm from the centre by `distance × share / radius` with `rotated()` | exact |
| **M4** | `go 2.6u along up fall(74u/s2)` | A jump of a given height | Start speed `√(2 · g · height)`, then the law of falling | exact |
| **M5** | `go 2u to target fall(80u/s2)` | A leap that lands on a place | Time up `√(2h/g)` and time down give the level speed. Without a height it is a slam: straight into the place, ever faster | exact |
| **M6** | `go round anchor fall(40u/s2)` | Swinging on a rope | Falls a quarter of a step, is pulled back to the rope's length, four times in each step | steps: 0.045 u after 2 s on a rope of 5 u |
| **M7** | `go over wall keep 1` | Running along a wall, a ramp or a rail | Takes away the part of the speed that points into the surface: `v − n · (v · n)` | exact |
| **M8** | `actor.vel = 0u/s follow(200ms)` | Coasting to a stop | The distance is `v · τ · (1 − e^(−t/τ))` | exact |
| **M9** | `actor.vel * -1 both(2, 200ms)` | Gliding from one speed to another: a quick turn | The speed is blended along the curve and added up in four slices | steps: 0.00004 u ([D2](#7-what-was-wrong)) |
| **M10** | `with stick actor.vel = 0u/s..13u/s follow(60ms)` | Walking and steering in the air | Each step the speed moves on towards what the stick wants, by `1 − e^(−step/τ)` | steps: 0.043 u at 10 u/s, does not grow |
| **M11** | *(always, on the floor)* | Follows slopes, steps and lifts | The height comes from a ray to the floor. On slopes of 20° and 40° the feet stay on it exactly, at the full level speed. Steps up to 0.6 u are climbed | Godot's ray |
| **M12** | `actor.vel * 0.5 along up` | Changes the speed at once: a short hop when the button is let go | Only the part of the speed along that direction changes | exact |

### H. Meeting the world

The Gogomotion node moves a `CharacterBody3D` with Godot's collision functions. See [gogomotion.gd](addons/gogomotion/gogomotion.gd).

| | What | How | Measured |
|---|---|---|---|
| **H1** | Nothing is run through | `move_and_collide` sweeps the whole way instead of jumping to its end | A dash at 300 u/s stops 0.0003 u before a wall only 0.1 u thick |
| **H2** | Sliding along walls | What is left of the way is turned along the wall with `slide()`, up to four times a step | 10 u/s into a wall at 45° goes on at 7.071 u/s, which is 10 · cos 45° |
| **H3** | A corner that only just catches lets by | `test_move` tries places up to 0.3 u to the side | A corner 0.2 u over the body: the jump gets its full 3 u. At 0.4 u it bumps its head |
| **H4** | A body stands until its last edge has left | One ray in the middle; if that finds nothing near, four more at 0.45 u around it | Stands 0.4 u past the edge, falls at 0.5 u |

Surfaces steeper than about 45° count as walls. A walking body climbs steps of up to 0.6 u (`GogomotionPlayer.STEP_UP`) without a `leave` or `land`. When its collision shape runs into a step, `test_move` looks for room above it, and the body is lifted onto the edge. These are no steps and are touched like a wall: whatever is higher, a `RigidBody3D` or `CharacterBody3D`, and a thing whose name some sentence waits for, as in `on touch(crate)`. A body that walks off an edge falls, sends `leave` and `land`, and walks on.

### T. Time

| | What | How | Kind |
|---|---|---|---|
| **T1** | A timeline: `score windup 340ms, strike 120ms` | Counts down and sends each event with how late it is | exact |
| **T2** | `… after 130ms` | Waits, then begins, told how late it is | exact ([D1](#7-what-was-wrong)) |
| **T3** | A freeze: `world.time = 0 hold(90ms)` | The step is cut where the freeze ends, and the rest of it runs. The camera and `world.time` itself keep running | exact |
| **T4** | Something happens between two steps | The body is taken back to that moment, begins the new move there and is moved on by the time that has passed since | exact |
| **T5** | Slow motion: `world.time * 0.3 decay(200ms)` | Each step is shortened by the pace at its beginning | steps: 0.058 u at 20 u/s |
| **T6** | A jump pressed too early: `send("jump", "", 0.12)` | Tried again after every step until a sentence can answer it | begins up to one step (8 ms) after the landing |
| **T7** | Short steps | A tick is cut into steps of at most 1/120 s: two at 60 ticks a second, four at 30 | – |

`GogomotionPlayer` does T7 only when the Gogomotion node drives it. If you call `player.step()` yourself, ask `GogomotionPlayer.steps_for(dt)` how many steps to take.

### V. Values

A value such as `cam.dist` or `actor.lean` can be changed by many clauses at once.

| | What | How | Kind |
|---|---|---|---|
| **V1** | Many effects on one value | First the last `=`, then every `+`, then every `*`. With `= 3deg`, `+ 2deg` and `* 4` the lean is (3 + 2) · 4 = 20°. An `=` that begins later starts from where the value is | exact |
| **V2** | `always cam.pos = actor follow(120ms)` | Goes a part of the way to the goal in each step: `lerp(y, goal, 1 − e^(−step/τ))` | steps: 0.041 u at 10 u/s, does not grow |
| **V3** | `with speed actor.bend = 0deg..75deg spring(4hz, 0.35)` | A spring towards a goal that moves, in four small steps for each step | steps: 0.7° on a swing of 30° |
| **V4** | `while lock cam.dist * 0.8 both(2, 200ms)` | Blends in when the state begins and out when it ends, from wherever it is. With `follow` it also goes after a goal that changes in between, like V2 | exact; steps while the goal changes |
| **V5** | `… outside 2.7u` | A dead zone: nothing moves until the goal is further away than that | exact |
| **V6** | `actor.yaw = target` | Turns the short way: from 350° to 90° it goes 100° forward, not 260° back. Uses `wrapf` | exact |
| **V7** | `… inside world` | Keeps a place in a box with `clamp` | exact |
| **V8** | `actor.lean = normal` | Stands square on a slope: the angle comes from the floor's normal with `atan2` | exact |
| **V9** | `with speed cam.dist * 1..1.4` | A signal of 0 to 1 picks from the range with `lerpf`. Signals that point both ways (`turn`, `stick`, `travel`, `accel`, `climb`) are neutral at 0 | exact |
| **V10** | The signals `speed`, `accel`, `turn` and `climb` | Read off the body's own speed. `speed` 1 is `top_speed`, `accel` 1 is full speed within 200 ms, `turn` 1 is half a turn a second | exact |

Why are V2, V3 and M10 not exact? Their goal keeps moving, and a formula of age would need to know where it will be. In steps of 1/120 s a camera that chases a body at an even speed is 4 ms ahead of the exact answer, always by the same amount, so nobody can see it.

### P. How a body is held

| | What | How | Kind |
|---|---|---|---|
| **P1** | Squash and stretch | A body that gets longer gets thinner by the same factor: `Basis.from_scale(Vector3(s, 1/s, 1))`. Its volume stays 1 | exact |
| **P2** | It stays on the floor when it spins | Its middle is lifted by `½ · (│sin│ · length + │cos│ · height)` | exact, checked every 15° ([D3](#7-what-was-wrong)) |

Only the mesh (`looks`) is stretched and leaned, never the body that collides. The *target* does not keep its volume: it is scaled by `(s, s^−0.72, s)`, so it gets smaller overall when squashed. Leaning is not lifted: a body leaning by 10° on level ground dips its lower edge by 0.08 u.

### K. The camera

| | What | How | Kind |
|---|---|---|---|
| **K1** | `cam.zoom * 1.38` | Things look 1.38 times as big, seen where the camera looks: `angle = 2 · atan(tan(½ · angle at rest) / zoom)` | exact |
| **K2** | `cam.zoom … at contact` | The place named stays where it is on the screen while everything grows around it | within 0.16 points of a picture 800 points high, also between two ticks ([D5](#7-what-was-wrong)) |
| **K3** | Where it stands | `away · cam.dist` behind what it looks at, turned by `pitch`, `yaw` and `roll` | exact |

### E. What is thrown out

Rings, dust, sparks and debris are not particle systems. Each thing is remembered as "what, where, since when", and [gogomotion_things.gd](addons/gogomotion/gogomotion_things.gd) draws it from its age.

| | What | How | Kind |
|---|---|---|---|
| **E1** | `emit ghost … every 0.5u` | One for every half cube of way. If a step was longer, the thing is put back to where it was due | exact spacing at every step length |
| **E2** | `emit spark every 40ms` | One for each 40 ms, as old as it should be by now | exact |
| **E3** | How a thing grows and fades | Size `lerp(small, big, share)`, fading with its age. Drawn for the very moment of the picture, not for the last tick | exact: at 240 pictures a second a ring grows by the same 0.0417 u in every one |
| **E4** | Chance | Each thing keeps a number that seeds its random generator, so its dust looks the same in every picture | exact |
| **E5** | Debris | Flies by the law of falling, like M4 | exact |

### G. On the graphics card

| | What | How | Measured |
|---|---|---|---|
| **G1** | The curves of a crowd | [crowd.gdshader](addons/gogomotion/crowd.gdshader) has C1 to C9 once more. The processor only says what happened when; the card works out the rest | C1 to C7 and C9 agree within 0.002, the finest step of the picture used to measure. C8 has another random generator there, so a crowd body shakes differently from a single one; it was not measured |
| **G2** | A whole crowd body | Position, stretch, spin and lean as for a single body | Its outline fits to half a picture point in 12 pictures |
| **G3** | A wave: `send_from("hit", at, 20, 16)` | Each body hears the event at `distance / speed`, weaker with distance, and is pushed away from it | exact |
| **G4** | Fading | A 4 × 4 pattern leaves out points, so nothing has to be sorted | `alpha` 0.25, 0.5 and 0.75 draw exactly that share of the points |
| **G5** | Smoke | Flat pieces that face the camera, torn by layered noise that wears them away. At most 512 puffs, all in one draw call | Gets fainter in every quarter of its life |
| **G6** | Render styles | Two helper pictures (light, and which way surfaces face) are turned into a look by three passes: surface, light, finish. A new style wipes across the screen | The edge of the wipe is where its curve says, to one point. The looks themselves are a matter of taste and were not measured |

A crowd body remembers its last two events, and only understands `on` clauses. What it had to leave out is listed in `crowd.left_out`.

### S. Between two ticks

Gogomotion works 60 times a second. What happens on a screen that shows 240 pictures?

| What | Between two ticks | Who does it |
|---|---|---|
| Place, turn and stretch of the body; place and turn of the camera | moves in every picture | Godot's physics interpolation |
| The camera's angle (`cam.zoom`) | moves in every picture | Gogomotion, once per picture ([D5](#7-what-was-wrong)) |
| Thrown things | move in every picture | Gogomotion, from their age |
| Crowds | move in every picture | The graphics card |
| `flash` | changes only with the tick | Nobody yet |

## 5. Which Godot features are used

| Godot feature | What gogomotion uses it for |
|---|---|
| `_physics_process` | The fixed rhythm for everything that moves |
| Physics interpolation | Smooth pictures between two ticks. Gogomotion switches it on if the project has not |
| `CharacterBody3D.move_and_collide`, `test_move` | Walls, ceilings, corners |
| `intersect_ray` | Floors, slopes, steps, edges |
| `Basis`, `Transform3D` (`from_scale`, `from_euler`, `rotated`) | Turning, leaning, stretching |
| `lerp`, `lerpf`, `smoothstep`, `clampf`, `wrapf`, `exp`, `pow` | Everything in between |
| `MultiMesh` with shaders | Crowds and smoke |
| `SubViewport`, `CanvasLayer`, `canvas_item` shaders | Render styles |
| `RandomNumberGenerator` with a seed | Chance that repeats |

And which are not used, and why:

| Godot feature | Why not |
|---|---|
| `AnimationPlayer`, `AnimationTree` | Play what was recorded. Gogomotion's effects depend on what is happening right now |
| `Tween` | Runs one value from A to B. It has no order for several effects on one value (V1), no cut inside a step (T3), and no springs with a given frequency |
| `Curve` | A drawn shape. A sentence such as `out(2, 300ms)` can be read, compared and changed in a text file |
| `move_and_slide` | Decides by itself how to slide. Here the sentences decide first |
| Particle nodes | Gogomotion's shapes have to freeze with the world and look the same each time. Listen to `threw` if you want to use your own |

## 6. Is it optimal?

**The curves are not the fastest possible, and it does not matter.** One value costs, in the editor build of Godot 4.8 on an Apple M2 Max:

| Function | Time for one value |
|---|---|
| Godot `ease()` | 0.02 µs |
| Godot `Tween.interpolate_value` | 0.05 to 0.07 µs |
| Gogomotion `in`, `out`, `both` | 0.26 to 0.45 µs |
| Gogomotion `follow`, `decay`, `spring`, `hold` | 0.48 to 0.82 µs |
| Gogomotion `kick` | 0.85 to 0.93 µs |
| Gogomotion `shake` | 1.3 µs |

Most of that is the price of calling any GDScript function. The body of the example scene needs about 19 such values in a tick, some 10 µs together. A tick has 16,667 µs.

**Where a tick's time really goes**, for that same body:

| The body | Whole tick | Searching for the floor | Curves (estimated) |
|---|---|---|---|
| stands | 195 µs | 22 µs, 4 rays | 2 µs |
| runs | 260 µs | 27 µs, 4 rays | 10 µs |
| is in the air | 640 µs | **435 µs, 95 rays** | 10 µs |

In the air gogomotion looks for the floor 19 times in each tick, often at the same place, with five rays each time.

**What would help:** remembering the floor within a step. Tried in a copy, it brought 95 rays down to 20 and a tick in the air from 640 to 330 µs. It is not in the library yet, and its side effects have not been checked.

**What would not help:** replacing `in`, `out` and `both` by `ease()`. The numbers would be the same, and a tick would be 2 % shorter at the very most.

For thousands of bodies use a crowd (G1): there the processor only works when an event is sent.

## 7. What was wrong

Checking the algorithms one by one found the first five of these mistakes, and making the pages in `site` the other three. All are fixed in this version, and each has a test that failed before and passes now.

| | What happened | Who could notice | Cause | Fix |
|---|---|---|---|---|
| **D1** | A clause with `after 130ms` began one step (up to 8 ms) early | Six pieces: `contact.follow_through`, `dash.air_dash`, `dash.dash_jump`, `dash.stretch`, `jump.dive_roll`, `tell.combo_endings` | What waited was started before the moves and effects of a step, which then moved it on once more | It starts after them, in `GogomotionPlayer._step` |
| **D2** | When a glide (M9) ended, the body stood still for one step: 0.08 u at 10 u/s | `ground.quick_turns`, `jump.pivot_jump` | The walk that follows began, but was not moved in that step | It is moved, by the rest of the last step too, in `GogomotionPlayer._run_moves` |
| **D3** | A stretched body that spun sank into the floor at 90° and 270° (within 0.3°): 0.93 u at a stretch of 2.3 | Anything that stretches and spins on the ground at the same time. In the library only `jump.dive_roll` does both | A shortcut meant for 0° and 180° was taken at 90° and 270° as well | The shortcut is gone, from `GogomotionThings.pose` and `crowd.gdshader` |
| **D4** | `spring` and `kick` with a damping between 0.7 and 1 were cut off too early, with 1 to 8 % left: a small jump at the end | No piece of the library; the highest damping there is 0.6 | Their length was worked out from the damping alone | They never end before `8 / w`, in `GogomotionKernel.length` |
| **D5** | The camera's angle changed only with the tick. When a zoom began `at` a place, that place moved by up to 8.8 points on a picture 800 points high | `lens.fov_kick`; every zoom on a screen faster than the tick | Godot moves the camera between two ticks, but does not open it | `Gogomotion._process` sets the angle once per picture. The place now moves by 0.07 points |
| **D6** | An `=` with a curve jumped at its start if other sentences already added to the same value or multiplied it: with `* 4` on a lean of 12° to 48° | Any two sentences that share a value like this | It started from the finished value, and the part of the others then came on top once more | It starts from the value without their part, in `GogomotionPlayer._start_set` |
| **D7** | Steps were climbed only up to 0.3 u, each with a `leave` and a `land`. A body set going by a single event stopped at a step, and after any fall | Stairs and kerbs; `on run actor.vel = 7u/s` | The rule for slopes was used for steps too, the shape took every edge for a wall, and a fall forgot the walk before it | `GogomotionPlayer._step_on` and `_fly`, `Gogomotion._climb` |
| **D8** | `while ground actor.lean = normal follow(60ms)` snapped from one slope to the next | `ground.slope_alignment`, `parkour.ramp_launch` | Only the beginning and the end of the state were blended, the goal was taken over at once | With `follow` the value goes after its goal, in `GogomotionPlayer._stand_set` |

**Things to know that are not mistakes**

- Not everything is a formula of elapsed time. The ten curves and most moves are; M6, M9, M10, V2, V3 and T5 work in small steps, as shown above.
- `flash` still changes only with the tick, 60 times a second.
- Some pieces only calculate a value, and your game has to show it. They are marked **show** in the index: Gogomotion cannot know what your background or your wheels are.
- A `while` with another curve than `follow` blends only when the state begins and when it ends. If its goal moves in between, the value moves with it at once.
- If the others multiply a value by 0, an `=` that begins then cannot be seen until they let go.
- `go … follow(…)` and `go … spring(…)` stop when the curve is cut off (see C), not exactly on the spot: `follow` ends 0.09 % short.

## 8. All 119 pieces

How to read the table:

- **Algorithms** are the short names from the catalog. `use` takes in another piece. V1 alone means that only simple effects are at work.
- **From your game** says what a piece waits for:
  - *send*: an event, `motion.send("jump")`
  - *play*: a timeline, `motion.player.play("tell.anticipation")`
  - *signal*: `motion.player.signals.stick = 0.7`
  - *state*: `motion.player.states.lock = true`
  - *place*: `motion.places.anchor = $Hook`
  - **show**: a value or thing that gogomotion works out but does not draw, `motion.player.value("look.focus")`. For `sound` and `car` listen to `motion.threw`
- What gogomotion notices by itself is left out: `land`, `leave`, `touch`, the states `air`, `ground`, `wall`, `ramp` and `rail`, and the signals `speed`, `accel`, `turn` and `climb`.

Nine more sentences are shared parts that others build on: `contact.base`, `contact.nudge`, `dash.base`, `dash.body`, `dash.tilt`, `ground.run`, `jump.body`, `jump.base` and `style.base`. The timelines in `contact.base` and `style.base` send the events that the pieces of their sections wait for.

### Contact ([contact.gogomotion](addons/gogomotion/sets/contact.gogomotion))

| Piece | What you see | Curves | Algorithms | From your game |
|---|---|---|---|---|
| `anticipation` | Anticipation: Pulls back 1.13 u in 260 ms and leans 10° away, holds 80 ms, then strikes | both | M1 | send windup, strike |
| `speed_ramping` | Speed ramping: Same 120 ms strike, but most of the distance falls in the last 40 ms | in | M2 | send strike |
| `squash_stretch` | Squash & stretch: Stretches up to 2.3 on approach, squashes to 0.6 on contact, recovers in about 180 ms; the target squashes too | in decay | V1 | send strike, hit |
| `hit_stop` | Hit stop: Everything freezes for five frames (90 ms) at contact with the target pressed flat, then it springs back and is shoved | hold decay | T3 | send hit |
| `hit_reactions` | Hit reactions: Target is knocked 1.35 u away within 50 ms, swings back slightly past its place, still after 300 ms | kick | V1 | send hit |
| `follow_through` | Follow-through: Attacker carries on 1.3 u, pushing the target along, and rotates 37° over 240 ms instead of bouncing back | follow out both | M1 M2 T2 | send hit, recover |
| `hit_flash` | Hit flash: Target is solid for 80 ms | hold | V1 | send hit |
| `secondary_motion` | Secondary motion: An antenna on the target whips at 5.6 Hz, still after 300 ms | kick | V1 | send hit; **show** target.bend |
| `haptics` | Haptics: The target trembles by 0.16 u, arcs on both sides show the controller rumble, faded after 200 ms | decay shake | E3 | send hit |
| `sound` | Sound design: Loudest at contact, fades with τ = 130 ms | decay | E3 | send hit; **show** sound |
| `vfx` | Impact VFX: A ring grows from 0.7 u to 3 u at an even speed, 11 long sparks fly 2.6 u out and shrink, gone after 240 ms | in | E3 | send hit |
| `world_response` | World response: A jagged crack opens at once below the contact point, debris rises up to 1.7 u from under the target, faded after 480 ms | hold fall | E3 | send hit |

### Traces ([trace.gogomotion](addons/gogomotion/sets/trace.gogomotion))

| Piece | What you see | Curves | Algorithms | From your game |
|---|---|---|---|---|
| `weapon_trails` | Weapon trails: Ribbon behind the attacker, longer with speed, gone about 120 ms after contact | follow | V2 V9 | – |
| `motion_smears` | Motion smears: During the strike the body itself becomes a wedge up to 3.6 u long, gone at contact | – | V9 | **show** actor.smear |
| `strike_blur` | Dynamic motion blur: During the strike the blur's length follows speed, gone at contact | – | V9 | – |
| `afterimages` | Afterimages: Copies left at even spacing, faded after about 300 ms | decay | E1 V4 | – |
| `dash_dust` | Dust trails: Puffs left all along the dash grow and fade in 300 ms | out | E1 | – |
| `speed_blur` | Motion blur: Blur length follows speed | – | V9 | – |
| `dust_trail` | Dust trail: More dust with more speed | out | E2 V9 | – |
| `rotational_smearing` | Rotational smearing: Wheel spokes blur into a disc | – | V9 | **show** wheel.blur |
| `object_wake` | Object wake: Small things are thrown up behind the cube | fall | E3 | send pass |

### Dash ([dash.gogomotion](addons/gogomotion/sets/dash.gogomotion))

| Piece | What you see | Curves | Algorithms | From your game |
|---|---|---|---|---|
| `fixed_distance` | Fixed distance: 6.5 u in 340 ms, always the same length | out | M1 | send dash |
| `steering` | Steering: Same dash on a curve round an obstacle, 360 ms, body turns with the curve | in follow | M1 V4 V6 | send dash |
| `phasing` | Phasing: Passes through an obstacle at 30 % opacity | in | M1 V4 | send dash; state overlap; **show** actor.alpha |
| `wall_sliding` | Wall sliding: Hits the wall and continues along it with sparks | in | E2 M1 M7 | send dash; place wall |
| `chained` | Chained dashes: Two 200 ms dashes in different directions, 120 ms pause between | in out | E3 M1 T1 | play |
| `momentum_carry` | Momentum carry: 3.4 u dash in 225 ms, then coasts another 3.1 u with τ = 205 ms | in follow | M1 M8 | send dash |
| `constant_speed` | Constant speed: 7.7 u in 460 ms, even spacing | in | M1 | send dash |
| `fast_start` | Fast start: Same distance and time, most of it early | out | M1 | send dash |
| `fast_finish` | Fast finish: Same distance and time, most of it late | in | M1 | send dash |
| `air_dash` | Air dash: Jump, then 6 u straight across in 300 ms with no gravity, then a fall at 70 % gravity | in hold out | E3 M1 T2 | send dash |
| `dash_jump` | Dash jump: A jump out of the dash keeps 68 % of its speed: 2.7 u high, 600 ms in the air | in fall out both | M1 M4 T2 | send dash, jump |
| `reset` | Dash reset: Touching the orb gives the dash back; gravity drops to a third for 240 ms, enough to reach the next one | in hold out | E3 M1 | send dash; place orb; **show** actor.dashes |
| `stretch` | Stretch: Body swells to twice its length halfway and is back to normal on arrival | out in | T2 | send dash |

### On the ground ([ground.gogomotion](addons/gogomotion/sets/ground.gogomotion))

| Piece | What you see | Curves | Algorithms | From your game |
|---|---|---|---|---|
| `turn_in_place` | Turn in place: 90° in 240 ms with a small hop, lean and overshoot | spring decay | V1 | send turn |
| `motion_matching` | Motion matching: Compares three possible ways, takes the best and turns into it, decides again every 820 ms | in follow | M1 V2 V6 | place best |
| `slope_alignment` | Slope alignment: Body turns to match the ground | follow | V4 V8 | – |
| `independent_facing` | Independent facing: Circles in 1.64 s while always facing the centre | in follow | M3 V2 V6 | place pillar |
| `analog_speed` | Analog speed: 5, 9 or 16 u/s depending on how far the stick is pushed; leans and dusts with speed | follow out | E2 M10 V2 V9 | signal stick |
| `quick_turns` | Quick turns: Reverses in 200 ms with lean and dust | both decay out | E3 M9 | send turn |
| `carve_turn` | Carve a turn: Leans up to 20° into the curve | follow | V2 V6 V9 | – |
| `momentum_skidding` | Momentum & skidding: Braking slides on for 3.6 u with a short tilt and dust, then it comes to rest | follow hold out | E2 M8 | send brake |

### Jumps ([jump.gogomotion](addons/gogomotion/sets/jump.gogomotion))

| Piece | What you see | Curves | Algorithms | From your game |
|---|---|---|---|---|
| `air_steering` | Air steering: Direction can change in the air: up to 8 u/s sideways, reached with τ = 120 ms | follow | M10 V9 | signal travel |
| `running_start` | Running start: The same 1.85 u jump covers 2.5 u from a walk and over 6 u from a full run | fall | M4 | send jump |
| `pivot_jump` | Pivot jump: Reversing into a jump: 2.5 u high with a full spin in 340 ms | both fall out | E3 M4 M9 | send turn, jump; state near(turn) |
| `jump_chaining` | Jump chaining: Three jumps in rhythm: 1.2, 1.9, then 2.8 u with a spin | fall out | M4 | send jump(1), jump(2), jump(3) |
| `hold_for_height` | Hold for height: Tap for 1.1 u, hold for 2.8 u: letting go halves the speed upwards | fall | M12 M4 | send jump, release(jump) |
| `slide_jump` | Slide jump: Flattens to 1.7 : 1, then jumps 1.45 u out of the slide and keeps its speed | follow out fall | E2 M4 V4 | send jump; state slide |
| `dive_roll` | Dive & roll: Dives forward from the top of a 2 u jump, rolls once on landing | fall out both | M4 T2 | send jump, dive |
| `lift_momentum` | Lift momentum: The rising platform gives its speed to the jump: 1.1 u from the ground, nearly 2 u from the lift | fall | M4 | send jump |

### Surfaces and obstacles ([parkour.gogomotion](addons/gogomotion/sets/parkour.gogomotion))

| Piece | What you see | Curves | Algorithms | From your game |
|---|---|---|---|---|
| `ramp_launch` | Ramp launch: Follows the ramp's angle and leaves with it | follow fall | M4 V4 V8 | – |
| `landing_slide` | Landing slide: Drops off a ledge, lands flattened and slides under a low block, then jumps 2.8 u back up | follow out fall | E2 M4 V4 | send jump; state slide |
| `vaulting` | Vaulting: Goes over a box in 360 ms with half a turn | fall both out | E3 M4 | – |
| `wall_kick` | Wall kick: Bounces between two walls every 480 ms, sticks for 40 ms, 1.65 u up each time | hold fall decay kick out | E3 M12 M4 T3 | – |
| `swing_release` | Swing release: Swings on a 3 u rope, lets go, keeps the speed | fall follow | M4 M6 V4 V8 | send release(rope); state rope; place anchor |
| `wall_run` | Wall run: Runs 360 ms along a wall with sparks, drops off its end | fall | E2 M4 M7 | place wall |
| `rail_transfer` | Rail transfer: Hops 1.4 u from one thin rail to the next | fall | E2 M5 M7 | send jump; place next |
| `chaining_moves` | Chaining moves: Ramp, slide, vault, swing, rails, wall run in one 8 s flow. Each move answers to the surface it meets; the camera turns behind the player and back where the course says so | both fall | M4 V4 use | send leap; state near |

### Sense of speed ([speed.gogomotion](addons/gogomotion/sets/speed.gogomotion))

| Piece | What you see | Curves | Algorithms | From your game |
|---|---|---|---|---|
| `stretch` | Stretch: Up to 1.3 long at speed; pulls to 1.5 while starting, shrinks to 0.7 while braking | follow | V2 V9 | – |
| `secondary_motion` | Secondary motion: Antenna bends back with speed, swings forward past upright on braking | spring | V3 V9 | **show** actor.bend |
| `foreground_motion` | Foreground motion: Near rail moves 2.5 times as fast and blurs | – | V9 | **show** near.rate, near.blur |
| `combined_2d` | Combined 2D: The methods above at once | – | use | – |
| `progressive_spacing` | Progressive spacing: Road marks spread apart | follow | V2 V9 | **show** road.gap |
| `radial_streaks` | Radial streaks: Lines stream from the centre | follow | V2 V9 | **show** look.streak |
| `peripheral_blur` | Peripheral blur: Only the edges blur | follow | V2 V9 | **show** look.edge_blur |
| `environmental_compression` | Environmental compression: A tunnel stands at 27 % of the open width: at full speed the surroundings close in within 150 ms | – | V1 | **show** world.gap |
| `relative_velocity` | Relative velocity: A second cube falls behind or keeps level | follow | V2 V9 | **show** rival.pos |
| `oncoming_traffic` | Oncoming traffic: Hollow cubes rush past, player weaves | in follow | E1 V2 V9 | signal travel; **show** car |
| `combined_3d` | Combined 3D: Wider view, spreading marks, streaks, tremble, roll and blurred edges at once | – | use | – |

### Camera: following ([camera.gogomotion](addons/gogomotion/sets/camera.gogomotion))

| Piece | What you see | Curves | Algorithms | From your game |
|---|---|---|---|---|
| `direct_follow` | Direct follow: Cube pinned to the centre, the world slides | – | V1 | – |
| `damping` | Damping: Camera trails and eases in with τ = 140 ms | follow | V2 | – |
| `dead_zone` | Dead zone: Camera moves only when the cube is more than 2.7 u from the centre | – | V5 | – |
| `look_ahead` | Look-ahead: Camera leads by 1.5 u in the travel direction, about 300 ms to swing over | follow | V2 V9 | signal travel |
| `vertical_framing` | Vertical framing: Small hops (1.5 u) are ignored, tall jumps are followed | – | V5 | – |
| `bounds` | Camera bounds: Stops at the edge of the world | – | V7 | place world |
| `room_transitions` | Room transitions: Pans one room in 200 ms when the cube crosses the door | both | M2 | send enter; place room |
| `rails` | Camera rails: Camera stays on its own curve next to the path | follow | V2 | place nearest |
| `orbit_recenter` | Orbit & recenter: The player turns the view up to 90°, let go it is back within 280 ms | follow | V2 V9 | signal stick |
| `shoulder_switch` | Shoulder switch: Side swaps in 180 ms | both | V1 | send switch; **show** cam.side |
| `state_blending` | State blending: Close over the shoulder to aim, high and wide in combat, low and wide in a sprint, blended in 160 to 260 ms | both | V4 | state aim, combat, sprint |
| `low_camera` | Low camera: At speed the camera sinks from 2.1 u to 0.8 u above the ground | follow | V2 V9 | – |
| `camera_lag` | Camera lag: Camera falls back to 1.7 times the distance | follow | V2 V9 | – |

### Camera: framing ([framing.gogomotion](addons/gogomotion/sets/framing.gogomotion))

| Piece | What you see | Curves | Algorithms | From your game |
|---|---|---|---|---|
| `point_of_interest` | Point of interest: Moves 4.2 u towards a nearby point within 180 ms, so that both are in view | both | V4 | state near |
| `target_framing` | Target framing: Player and target both stay in view, distance adapts | follow | V2 | place between, fit |
| `lock_on` | Lock-on framing: Target stays centred with a reticle, camera swings round behind the player | follow | E3 V4 V6 | state lock |
| `collision` | Camera collision: Pulled in when a wall is behind it, let out again | follow | V2 | place clear |
| `occlusion` | Occlusion handling: Rises over a blocking object in 240 ms, sinks back when the way is clear | both | V4 | state hidden |
| `silhouette` | Silhouette reveal: The hidden part of the player is drawn as an outline | – | V4 | state hidden; **show** actor.outline |
| `obstacle_fading` | Obstacle fading: The blocking object fades to 15 % in 220 ms | both | V4 | state hidden; **show** blocker.alpha |

### Camera: reactions ([lens.gogomotion](addons/gogomotion/sets/lens.gogomotion))

| Piece | What you see | Curves | Algorithms | From your game |
|---|---|---|---|---|
| `camera_shake` | Camera shake: ±0.27 u, alternating, over in about 120 ms | shake | V1 | send hit |
| `fov_kick` | FOV kick: Zoom jumps to 1.38 around the contact point, which stays where it is on screen, fades with τ = 85 ms | decay | K2 | send hit |
| `focus_kick` | Focus kick: Background goes out of focus at contact, sharp again after 320 ms | decay | V1 | send hit; **show** look.focus |
| `directional_shake` | Directional shake: Kicks 0.72 u along the hit direction at 5.7 Hz, still after about 300 ms | kick | V1 | send hit |
| `landing_spring` | Landing spring: Camera dips 0.63 u, swings at 3.6 Hz, still after about 400 ms | kick out | E3 | – |
| `speed_fov` | Speed-based FOV: View widens with speed, cube shrinks to 0.6 | follow | V2 V9 | – |
| `dynamic_fov` | Dynamic FOV: Cube shrinks to 0.65 at full speed | follow | V2 V9 | – |
| `dynamic_shake` | Dynamic camera shake: Tremble grows with speed | shake | V9 | – |
| `camera_banking` | Camera banking: View rolls up to 10° into the curves | follow | V2 V9 | – |

### Warnings ([tell.gogomotion](addons/gogomotion/sets/tell.gogomotion))

| Piece | What you see | Curves | Algorithms | From your game |
|---|---|---|---|---|
| `anticipation` | Anticipation: Leans back 280 ms, holds 480 ms, strikes in 100 ms with ghosts, returns over 700 ms | both in decay | E1 M1 M2 T1 | play |
| `attack_poses` | Distinct attack poses: Each attack has its own wind-up: tilted back means three shots, turned sideways means a lunge | both in | E3 M1 | send windup(fan), strike(fan), windup(lunge), strike(lunge) |
| `direction_reach` | Direction and reach: The danger area lies on the floor about 1 s before blocks rise from it | both hold out | E3 | send windup(lane), strike(lane), windup(star), strike(star) |
| `tracking_cutoff` | Tracking cutoff: Aim follows the target for 880 ms, locks its last place for 320 ms, then fires there | both in | E3 T1 V4 | play; **show** actor.aim |
| `release_cue` | Release cue: A ring flashes for 120 ms just before the slam, then a shock ring grows to 2.3 u in 500 ms | both hold in | E3 T1 | play |
| `recovery` | Recovery: Missed charge leaves the attacker stuck for about 1.5 s, a clear window to punish | both out in hold | E3 M2 T1 | play; place wall |
| `combo_endings` | Combo endings: Two quick hits, a leap of 350 ms, a slam, then an opening of 1.5 s after the last | both in fall | E3 M2 M5 T1 T2 | play |
| `offscreen_warnings` | Off-screen warnings: A dot at the screen edge warns for 740 ms, then the shot crosses in 340 ms | hold in | E3 T1 | play; place edge |
| `attack_coordination` | Attack coordination: Three attackers share one token; only its holder attacks, then it goes to the next, every 750 ms | hold both in | E3 M2 T1 | play |

### Render styles ([style.gogomotion](addons/gogomotion/sets/style.gogomotion))

| Piece | What you see | Curves | Algorithms | From your game |
|---|---|---|---|---|
| `painted_toon` | Painted toon: Warm palette → cel shading → ink, 12 fps | – | G6 | send style |
| `rubber_hose` | Rubber hose: Flat cel colours → curved limbs → stretch and follow-through | – | G6 | send style |
| `noir` | Noir: Black & white → hard light and shadow → patterned light and rim | – | G6 | send style |
| `pbr_realism` | PBR realism: Skin and fabric detail → lighting and reflections → fog and film grade | – | G6 | send style |
| `claymation` | Claymation: Clay pigment → soft light → stop-motion and drips | – | G6 | send style |
| `blueprint` | Blueprint: Cyanotype palette → contour drawing → facets and drafting grid | – | G6 | send style |
| `pixel_art` | Pixel art: Limited palette → pixelated rendering → 6-frame sprite walk | – | G6 | send style |
| `retro_dither` | Retro dither: Four-tone palette → ordered dithering → pixels, 12 fps | – | G6 | send style |
| `pop_art` | Pop art: Spot colours → flat shadow shapes → graphic outlines | – | G6 | send style |
| `iridescent_chrome` | Iridescent chrome: Silver → mirror reflections → iridescent finish | – | G6 | send style |
| `jelly` | Jelly: Translucent gel → refraction and gloss → elastic body motion | – | G6 | send style |
| `woodcut` | Woodcut: Bold shadow masses → carved light strokes → rough ink edges | – | G6 | send style |

## 9. Check it yourself

```
godot --headless --path . --import                                          # once, after a fresh clone
godot --headless --fixed-fps 60 --path . --script tests/run.gd              # does the library do what it promises?
godot --headless --fixed-fps 240 --path . --script tests/algorithms.gd      # is every algorithm right?
godot --fixed-fps 240 --path . --script tests/algorithms.gd -- _G           # the graphics card; opens a window for a moment
```

- In this version `run.gd` passes all 26 tests and `algorithms.gd` all 59, six of which need a graphics card.
- A name after `--` runs only the tests that contain it: `-- _M4` is the jump.
- Each algorithm is compared with something that does not come from gogomotion: Godot's own easing, a formula from a textbook, or the equation of motion solved in steps of 0.0001 s. Moves are played with four step lengths, from 1/30 to 1/240 s, to show whether the frame rate matters.
- Without a graphics card the tests G1 to G6 are left out and say so.
- The times in section 6 were measured with separate scripts and will differ on other machines.
