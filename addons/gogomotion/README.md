# gogomotion

Movement, impact and camera feel for Godot 4, written as sentences in text files. There are no keyframes: every effect is calculated from elapsed time, so it can start at any moment, overlap with others and be changed while the game runs.

```
hero.jump: on jump actor go 2.6u along up fall(74u/s2) if ground keep 1, emit dust 5 out(2, 300ms) at feet
hero.crash: on touch(wall) actor.stretch * 0.8 decay(50ms)
hero.camera: always cam.pos = actor follow(120ms)
hero.library: use jump.body, trace.afterimages, camera.look_ahead
```

- **Every effect, with its film and its sentence:** [godot-gogomotion.styk.tv](https://godot-gogomotion.styk.tv)
- **Source, full guide and issues:** [github.com/styk-tv/godot-gogomotion](https://github.com/styk-tv/godot-gogomotion)

## Begin

1. Switch on **gogomotion** under *Project Settings → Plugins*. It packs your sentences into exported games; without it nothing moves there.
2. Switch on *Project Settings → Physics → Common → Physics Interpolation*.
3. Run `example/example.tscn`: arrows run, space jumps, shift dashes. `example/crowd.tscn` shows ten thousand bodies at once.

While the example runs, change `2.6u` in `example/hero.gogomotion` and save. The next jump is a different one. A line with a mistake is named in the output and refused, and the last good version stays.

## In your own scene

Save this as `hero.gogomotion` in your project:

```
hero.run: with stick actor.vel = 0u/s..13u/s follow(60ms) along aim if ground
hero.jump: on jump actor go 2.6u along up fall(74u/s2) if ground keep 1, emit dust 5 out(2, 300ms) at feet
hero.camera: always cam.pos = actor follow(120ms)
```

Then give the node a body, its mesh and the camera:

```gdscript
var motion := Gogomotion.new()

func _ready() -> void:
	motion.body = $Hero        # a CharacterBody3D, or any Node3D that needs no walls
	motion.looks = $Hero/Mesh  # is squashed, leaned and turned; the body itself never is
	motion.camera = $Camera3D
	motion.setup = ["res://hero.gogomotion"]
	add_child(motion)

func _physics_process(_dt: float) -> void:
	var way := Input.get_axis("ui_left", "ui_right")
	if way: motion.aim = Vector3.RIGHT * signf(way)
	motion.player.signals.stick = absf(way)
	if Input.is_action_just_pressed("ui_accept"): motion.send("jump", "", 0.12)
```

The collision shape should begin 0.3 above the feet: floors, steps and ramps are felt with rays.

`sets/` holds 119 ready-made sentences. `use jump.body, trace.afterimages` takes them into your own. `words.txt` lists every word the language knows.

To open `.gogomotion` files in Godot's own text editor, add `gogomotion` to *Editor Settings → Docks → FileSystem → Textfile Extensions*.

## Needs

Godot 4.6 or later. It is all GDScript and shaders, and works with the Forward+, Mobile and Compatibility renderers.

## License

[MIT](LICENSE), © 2026 [Peter Styk](https://styk.tv).
