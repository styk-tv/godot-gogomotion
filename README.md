# godot-gogomotion

Movement, impact and camera feel for Godot 4, written as sentences in text files. There are no keyframes: every effect is calculated from elapsed time, so it can start at any moment, overlap with others and be changed while the game runs.

```
hero.jump: on jump actor go 2.6u along up fall(74u/s2) if ground keep 1, emit dust 5 out(2, 300ms) at feet
hero.crash: on touch(wall) actor.stretch * 0.8 decay(50ms)
hero.camera: always cam.pos = actor follow(120ms)
hero.library: use jump.body, trace.afterimages, camera.look_ahead
```

Motion visualisation credit: [Daniel Davis](https://www.linkedin.com/in/daniel-%F0%9F%94%9Cgdc-davis-36670a410/). The motion GIFs in his series of LinkedIn posts were the inspiration for this library and its site.

The folder is `addons/gogomotion`, the classes are `Gogomotion`, `GogomotionPlayer`, `GogomotionCrowd` and so on, and the text files end in `.gogomotion`.

[![A wave runs through 2760 blocks](site/plates/G3.jpg)](https://godot-gogomotion.styk.tv/algorithms-graphics.html#graphics.wave)

**See it all move at [godot-gogomotion.styk.tv](https://godot-gogomotion.styk.tv).** Every push to `main` publishes the `site` folder there. It holds:

- [Sixty algorithms](https://godot-gogomotion.styk.tv/algorithms.html): each with its film, charts, law, the parts of Godot behind it, what happens at walls, with gravity and in a freeze, and a sentence to change on the page.
- [119 ready-made pieces](https://godot-gogomotion.styk.tv/pieces.html), each with its film and its sentence.

| | | | |
|---|---|---|---|
| [![](site/thumbs/contact/vfx.jpg) Contact](https://godot-gogomotion.styk.tv/pieces-contact.html) | [![](site/thumbs/trace/afterimages.jpg) Traces](https://godot-gogomotion.styk.tv/pieces-trace.html) | [![](site/thumbs/dash/air_dash.jpg) Dash](https://godot-gogomotion.styk.tv/pieces-dash.html) | [![](site/thumbs/ground/motion_matching.jpg) On the ground](https://godot-gogomotion.styk.tv/pieces-ground.html) |
| [![](site/thumbs/jump/pivot_jump.jpg) Jumps](https://godot-gogomotion.styk.tv/pieces-jump.html) | [![](site/thumbs/parkour/wall_kick.jpg) Surfaces and obstacles](https://godot-gogomotion.styk.tv/pieces-parkour.html) | [![](site/thumbs/speed/combined_3d.jpg) Sense of speed](https://godot-gogomotion.styk.tv/pieces-speed.html) | [![](site/thumbs/camera/state_blending.jpg) Camera: following](https://godot-gogomotion.styk.tv/pieces-camera.html) |
| [![](site/thumbs/framing/lock_on.jpg) Camera: framing](https://godot-gogomotion.styk.tv/pieces-framing.html) | [![](site/thumbs/lens/focus_kick.jpg) Camera: reactions](https://godot-gogomotion.styk.tv/pieces-lens.html) | [![](site/thumbs/tell/direction_reach.jpg) Warnings](https://godot-gogomotion.styk.tv/pieces-tell.html) | [![](site/thumbs/style/blueprint.jpg) Render styles](https://godot-gogomotion.styk.tv/pieces-style.html) |

## Install

Take the zip of the [latest release](https://github.com/styk-tv/godot-gogomotion/releases/latest) and unzip it into your project, so that `addons/gogomotion` is there. Then switch on

- **Project Settings → Plugins → gogomotion**, which packs your sentences into exported games, and
- **Project Settings → Physics → Common → Physics Interpolation**.

Every release is tested with Godot 4.6, 4.7 and 4.8 and with the Forward+, Mobile and Compatibility renderers.

To see it move first, open this folder in Godot and press F5: a small course with a body that runs, jumps, dashes and kicks off walls. `addons/gogomotion/example/crowd.tscn` shows ten thousand bodies at once.

## From an empty scene

Save this as `hero.gogomotion`:

```
hero.run: with stick actor.vel = 0u/s..13u/s follow(60ms) along aim if ground
hero.jump: on jump actor go 2.6u along up fall(74u/s2) if ground keep 1, emit dust 5 out(2, 300ms) at feet
hero.camera: always cam.pos = actor follow(120ms)
hero.library: use jump.body, trace.afterimages, camera.look_ahead
```

Then add this script to an empty `Node3D` and run the scene:

```gdscript
extends Node3D

var motion := Gogomotion.new()
var hero := CharacterBody3D.new()


func _ready() -> void:
	var ground := StaticBody3D.new()
	ground.position.y = -0.5
	add_child(ground)
	box(ground, Vector3(60, 1, 6), Vector3.ZERO, Color("2A2F35"))
	shape(ground, Vector3(60, 1, 6), Vector3.ZERO)

	add_child(hero)
	shape(hero, Vector3(0.96, 0.66, 0.96), Vector3(0, 0.65, 0)) # begins 0.3 above the feet: floors and steps are felt with rays

	var camera := Camera3D.new()
	camera.fov = 30.0
	add_child(camera)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -30, 0)
	add_child(sun)

	motion.body = hero
	motion.looks = box(hero, Vector3.ONE, Vector3(0, 0.5, 0), Color("C9CDD2")) # is squashed and leaned; the body never is
	motion.camera = camera
	motion.setup = ["res://hero.gogomotion"]
	add_child(motion)


func _physics_process(_dt: float) -> void:
	var way := Input.get_axis("ui_left", "ui_right")
	if way: motion.aim = Vector3.RIGHT * signf(way)
	motion.player.signals.stick = absf(way)
	if Input.is_action_just_pressed("ui_accept"): motion.send("jump", "", 0.12) # 120 ms too early still counts


func box(on: Node3D, size: Vector3, at: Vector3, color: Color) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	mesh.mesh.size = size
	mesh.material_override = StandardMaterial3D.new()
	mesh.material_override.albedo_color = color
	mesh.position = at
	on.add_child(mesh)
	return mesh


func shape(on: Node3D, size: Vector3, at: Vector3) -> void:
	var solid := CollisionShape3D.new()
	solid.shape = BoxShape3D.new()
	solid.shape.size = size
	solid.position = at
	on.add_child(solid)
```

Arrows run, Enter or space jumps. Now change `2.6u` in `hero.gogomotion` while it runs and save: the next jump is a different one. A line with a mistake is named in the output and refused, and the last good version stays.

## How a sentence works

`u` is the edge of one cube. A sentence is one or more clauses, separated by `;`. Each says when, what, how much and along which curve:

| Part | Examples |
|---|---|
| When | `on jump` (an event), `with stick` (as strong as a signal), `while wall` (as long as a state lasts), `always` |
| What | `actor go 2.6u along up`, `actor.stretch`, `cam.pos`, `emit dust 5` |
| How much | `* 0.8`, `+ 0.16u`, `= actor` |
| Curve | `in` `out` `both` `follow` `spring` `decay` `kick` `shake` `hold` `fall` |
| Only if | `if ground`, `keep 1` |

`addons/gogomotion/sets/` holds the ready-made sentences, by section as on the site. `use jump.body, trace.afterimages` takes them into your own. `addons/gogomotion/words.txt` lists every word the language knows.

## The parts

| File | What it is for |
|---|---|
| `gogomotion.gd` | The node. Moves the body with collisions, squashes the mesh, holds the camera, draws dust and sparks |
| `gogomotion_player.gd` | The sentences at work. Knows no nodes; use it directly for enemies, doors or menus |
| `gogomotion_book.gd` | Reads `.gogomotion` files |
| `gogomotion_crowd.gd` | Thousands of small bodies that answer the same sentences, worked out by the graphics card |
| `gogomotion_style.gd` | Draws simple shapes in a style made of three passes: surface, light, finish |
| `gogomotion_things.gd`, `gogomotion_shapes.gd`, `gogomotion_smoke.gd` | Draw thrown things as plain shapes. Their colours can be set, for example `GogomotionShapes.TENSION = Color.CRIMSON`. Set `draws` to false and listen to `threw` to show your own particles or play sounds |
| `tools/film.gd` | Films a running scene with ffmpeg. Only for development |

- **Surfaces:** `set_meta("gogomotion", "ramp")` on a collider gives it a name for `while ramp` or `on touch(box)`.
- **Places:** `motion.places.anchor = $Hook` makes `at anchor` or `round anchor` work. `motion.places.world = AABB(…)`, in u, is the room that `inside world` and `camera.bounds` keep to.
- **Gravity:** `motion.turn(basis)` makes another way up. The body keeps its speed.
- **Many things, one book:** give every door or weight a `GogomotionPlayer` of its own with `player.cast = ["door"]`; it then plays only the clauses about doors. `player.moves("door")` says whether it is still under way.
- **Freeze:** `motion.pace()` is 0 while `world.time = 0`, for everything else that should stop too.
- **Exported games:** the plugin packs every `.gogomotion` file, and a `words.txt` of your own that lies beside one. Words in a file of another name have to be in the export filter. A `.gogomotion` file beside the program, at the same path as in the project, is meant to win over the one inside.

## Tests

```
godot --headless --path . --import      # once, after a fresh clone
godot --headless --fixed-fps 60 --path . --script tests/run.gd
godot --headless --fixed-fps 240 --path . --script tests/algorithms.gd
```

The second compares every algorithm with a textbook formula or with Godot's own functions. [SPEC.GOGOMOTION.v0.2.md](SPEC.GOGOMOTION.v0.2.md) explains them all.

They do not see shaders: without a window Godot does not compile them.

Two more look at the zip that others get, in a project that holds nothing else:

```
git archive --format=zip -o gogomotion.zip HEAD
tests/zip.sh gogomotion.zip             # the rules of the Asset Store, script warnings, and a body that moves in an exported game
tests/suites.sh gogomotion.zip          # both suites above; with names of renderers also what these draw, in windows
```

GitHub runs all of it on every push, on Linux and with all three renderers.

## A release

1. Write the version into `addons/gogomotion/plugin.cfg`, `asset-guard.json`, `store/listing.md` and `CHANGELOG.md`.
2. `git tag v0.2.0 && git push origin v0.2.0`. GitHub tests the zip and publishes that same file with its checksum. `gh attestation verify gogomotion-0.2.0.zip --repo styk-tv/godot-gogomotion` shows that it was made there.
3. Upload it by hand under *Versions* in the [Asset Store](https://store.godotengine.org), which has no other way yet. `store/listing.md` holds the texts of the page.

## The pages in `site`

They are made from the library itself. `pages/catalog.mjs` holds the sixty scenes and texts:

```
node pages/make.mjs               # plays and films every scene, compares, writes the pages
node pages/make.mjs M4 T3         # films only these
node pages/make.mjs --texts       # writes the pages from the last recordings
node pages/cards.mjs              # the pictures that a shared link shows, and the icons (needs Chrome)
```

`pages/names.mjs` holds the address, title and description of every page. A page is called after a part of the library, and an anchor after that part and a name, like the sentences in the `.gogomotion` files: `algorithms-moves.html#moves.jump`, `pieces-jump.html#jump.pivot_jump`.

`site/motion.js` is a copy of the library in JavaScript, so that sentences can be changed on the page. `make.mjs` plays every scene in both and stops if they differ by more than 0.002 cube edges in any tick. After a change to the library, change `site/motion.js` as well. You need Node 20, Godot 4.8 and ffmpeg; `GODOT` and `FFMPEG` say where they are.

## Thousands

An ordinary player costs about 0.014 ms per step on an Apple M2 Max, so a few dozen are free and a thousand are too many. Use a crowd for rubble, tiles, towers and spectators:

```
city.many: many 10000 of city.shock vary 0.55..1.45 seed 7
city.shock: on hit actor.stretch * 1.35 kick(2.2hz, 0.22) by strength, actor.flash + 0..1 decay(170ms) by strength
```

```gdscript
crowd.use_book(book, ["city.many"])
crowd.fill(places)                          # one Transform3D each
crowd.send_from("hit", at, 30.0, 52.0)      # a wave from there: speed, reach
```

`vary` makes each body's amounts and times a little different, `seed` always in the same way. A crowd understands `on` clauses with formulas (`pos`, `stretch`, `lean`, `spin`, `roll`, `yaw`, `flash`, `alpha`, `go … along`). What it leaves out is listed in `left_out`. `addons/gogomotion/example/crowd.gd` is a complete example.

## Styles

A style is three names: `style.noir: on style(noir) look.surface = black_white, look.light = hard_shadow, look.finish = gobo_rim`. Any surface, light and finish go together. In your `.gogomotion` file:

```
hero.look: use style.noir; on style look.wipe = 0, look.wipe = 1 both(2, 800ms)
```

And in the scene above:

```gdscript
var style: GogomotionStyle # beside `motion`

# at the end of _ready()
	style = GogomotionStyle.new(camera)
	style.at_once = true
	style.colors([Color("C9CDD2")]) # of the bodies from number 2 on
	camera.add_child(style)
	add_child(GogomotionStyle.lamp())
	var ground_mesh: MeshInstance3D = ground.get_child(0)
	GogomotionStyle.add(ground_mesh, 1) # 1 is always the ground
	GogomotionStyle.add(motion.looks, 2)
	ground_mesh.layers = 0 # only the style draws them now
	motion.looks.layers = 0
	style.follow(motion.player)
	motion.send("style", "noir")

# and once for each picture
func _process(_dt: float) -> void:
	style.update(Time.get_ticks_msec() / 1000.0, [hero.position])
```

| Field | Does |
|---|---|
| `at_once` | A named style wipes over the old one as a whole. `settle()` ends the wipe at once |
| `keeps` | Lines, sparks and coloured light of the camera's own picture lie over the style |
| `night` | Styles that print dark on paper draw light lines on black |
| `stands_out` | How much of its own colour the first body keeps in every style |
| `panes` | Up to 24 rectangles in the world with a style of their own. Each `GogomotionStyle.Pane` has a player, so `style(noir)` sent there wipes only that one. `at` and `half` say where it is, `light` below 1 puts it in the shade |
| `colors(of, haze)` | The colour of each numbered body, and how far it sinks into the ground |

`look.dark` and `look.reach` leave only a circle of light around the first body. The events `surface`, `light` and `finish` wipe one more pass in, `return` takes them away.

## License

- **The library and all other code** are under the [MIT License](LICENSE), © 2026 [Peter Styk](https://styk.tv). `addons/gogomotion` has a copy of it, so that it comes along when you copy the folder.
- **The content of the site**, its texts, films, pictures and charts, is under [Creative Commons Attribution 4.0](site/CC-BY-4.0.txt). Whoever uses any of it credits the project:

  > From [godot-gogomotion](https://godot-gogomotion.styk.tv) by [Peter Styk](https://styk.tv), [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/). Project: [styk-tv/godot-gogomotion](https://github.com/styk-tv/godot-gogomotion).

- **Motion visualisation** was inspired by the motion GIFs in the LinkedIn posts of [Daniel Davis](https://www.linkedin.com/in/daniel-%F0%9F%94%9Cgdc-davis-36670a410/). The posts are his own.
- **What others made** keeps its own license: the fonts in `site/fonts` (OFL) and `addons/godot_ai` (MIT, only used for development).
