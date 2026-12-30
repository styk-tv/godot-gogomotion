# The page in the Godot Asset Store

What stands in the forms of https://store.godotengine.org. A change there belongs here too: `asset-guard.json` lets the tests hold it to the rules of the store.

- **Name:** Gogomotion
- **Summary:** Movement, impact and camera feel for 3D games, written as sentences in text files. No keyframes: change a number while the game runs, save, and the next jump is different.
- **Asset type:** Addon
- **License:** MIT
- **Source:** https://github.com/styk-tv/godot-gogomotion
- **Documentation:** https://godot-gogomotion.styk.tv
- **Minimum Godot version:** 4.6
- **Version:** 0.2.0
- **Tags:** Game-feel, Juice, Animation, Movement, Camera Shake, 3D, Procedural, Easing, VFX, CharacterBody3D
- **Archive:** `gogomotion-0.2.0.zip`
- **Thumbnail:** `store/thumbnail.jpg`
- **Screenshots:** the `.webp` files in `store`, drawn by `node pages/cards.mjs --store <page …>`

## Detailed description

Gogomotion gives a body its feel: how it runs, jumps, dashes, hits a wall and lands, and how the camera answers. You write it as short sentences in a text file.

```
hero.jump: on jump actor go 2.6u along up fall(74u/s2) if ground keep 1
hero.dust: on jump emit dust 5 out(2, 300ms) at feet if ground
hero.crash: on touch(wall) actor.stretch * 0.8 decay(50ms)
hero.camera: always cam.pos = actor follow(120ms)
hero.library: use jump.body, trace.afterimages, camera.look_ahead
```

There are no keyframes and no tweens. Every effect is calculated from elapsed time, so it can start at any moment, overlap with others and be changed while the game runs. Save the file, and the next jump is a different one. A line with a mistake is named in the output and refused, and the last good version stays.

**See every effect move, with its film and its sentence: [godot-gogomotion.styk.tv](https://godot-gogomotion.styk.tv)**

### What is in it

- **119 ready-made pieces:** contact, traces, dashes, ground, jumps, walls and ledges, speed, camera, warnings and render styles. `use jump.body` takes one into your own file.
- **Collisions, steps, ramps and gravity** for a `CharacterBody3D`, with input that still counts when it comes a little early.
- **Squash, stretch, lean, dust, sparks, afterimages and freeze** on impact.
- **A camera** that follows, looks ahead, shakes, zooms and keeps to its bounds.
- **Crowds:** thousands of bodies that answer the same sentences, worked out by the graphics card.
- **Render styles** for simple shapes, such as noir, blueprint and pixel art, that wipe over the picture.
- **Two example scenes:** a course to run through, and a crowd of ten thousand bodies.

### Begin

1. Switch on **gogomotion** under *Project Settings → Plugins*. It packs your sentences into exported games.
2. Switch on *Project Settings → Physics → Common → Physics Interpolation*.
3. Run `addons/gogomotion/example/example.tscn`. Arrows run, space jumps, shift dashes.

### Good to know

- It is made for 3D and is all GDScript and shaders.
- It needs Godot 4.6 or later. Every release is tested on 4.6, 4.7 and 4.8 with the Forward+, Mobile and Compatibility renderers.
- Each algorithm is checked against a textbook formula or Godot's own functions. The tests are in the repository.
- The zip is built by GitHub Actions from the public source, and its checksum and attestation are on the release page.

## AI usage disclosure

> This addon contains no AI and uses none when it runs. It was made with the assistance of AI (code, tests, documentation, website), directed by Peter Styk. Pictures and films are rendered by the library itself.
