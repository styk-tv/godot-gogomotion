// All addresses of the site, and what a search engine or a shared link says about each page.
//
// A page is called after a part of the library, an anchor after that part and a name, as in the .gogomotion files:
//   algorithms-moves.html#moves.go_to        an algorithm
//   pieces-jump.html#jump.pivot_jump         a ready-made piece: the sentence jump.pivot_jump in sets/jump.gogomotion
// The short signs of the catalog (M2) stay in the lists and texts. An address that ends in #M2 still leads there.
export const NAMES = {
  C: ["curves", "in", "out", "both", "follow", "spring", "decay", "kick", "shake", "hold", "fall"],
  M: ["moves", "go_along", "go_to", "go_round", "jump", "leap", "swing", "go_over", "coast", "glide", "steer", "on_floor", "change_speed"],
  H: ["collision", "sweep", "slide", "corner", "ledge"],
  T: ["time", "score", "after", "freeze", "late", "slow_motion", "input_buffer", "steps"],
  V: ["values", "add_multiply", "always_follow", "with_spring", "while", "dead_zone", "turn", "inside", "lean_normal", "range", "signals"],
  P: ["pose", "stretch", "spin"],
  K: ["camera", "zoom", "zoom_at", "boom"],
  E: ["things", "every_distance", "every_moment", "emit", "seed", "debris"],
  G: ["graphics", "share", "crowd", "wave", "alpha", "smoke", "style"],
  S: ["ticks", "interpolation"],
};
export const part = id => NAMES[id[0]][0], name = id => `${part(id)}.${NAMES[id[0]][+id.slice(1)]}`, section = id => `algorithms-${part(id)}.html`, place = id => `${section(id)}#${name(id)}`, piecePage = set => `pieces-${set}.html`;

// Names of pages that were public before 31 December 2026. 404.html leads from there to the new ones.
export const OLD = { "algorithms-contact": "algorithms-collision", "algorithms-thrown": "algorithms-things", ...Object.fromEntries(["contact", "trace", "dash", "ground", "jump", "parkour", "speed", "camera", "framing", "lens", "tell", "style"].map(s => [s, "pieces-" + s])) };

// title: what somebody would look for, at most 60 letters with the name of the project where that fits; about: at most 160 letters;
// big, pic, say: the words on the picture of a shared link, what it shows (a still, or a piece), the sentence below.
const P = (title, about, big, pic, say) => ({ title, about, big, pic, say });
export const PAGES = {
  "index.html": P("godot-gogomotion: game feel for Godot 4, no keyframes", "A free GDScript library for movement, impact and camera feel: jumps, dashes, hit stop, camera shake, squash and stretch, written as sentences in a text file.", "Movement, impact and camera feel for Godot 4", "plates/G3.jpg", "on jump actor go 2.6u along up fall(74u/s2)"),
  "algorithms.html": P("60 game feel algorithms for Godot 4", "How movement, collision, hit stop, springs and cameras work in Godot 4: sixty algorithms with film, live charts, the formula and sliders to try them.", "Sixty algorithms for movement and game feel", "plates/M4.jpg", "film · chart · formula · sliders"),
  "algorithms-curves.html": P("Easing, spring and shake curves for Godot 4", "Ten curves for game feel in Godot 4: ease in, ease out, follow, spring, decay, kick, shake, hold and gravity. Each with its formula and sliders to try it.", "Ten curves: easing, spring, decay, shake", "plates/C2.jpg", "in · out · both · follow · spring · decay"),
  "algorithms-moves.html": P("Jump, dash and movement formulas for Godot 4", "Twelve ways to move a CharacterBody3D in Godot 4: dash, strike, jump by height, leap to a place, rope swing, coasting, quick turns, slopes and short hops.", "Jump, dash, swing: twelve ways to move", "plates/M5.jpg", "on leap actor go to target fall(60u/s2)"),
  "algorithms-collision.html": P("Wall slide, corners and ledges in Godot 4", "How a fast body meets walls and floors in Godot 4: sweeps that never pass through, sliding along walls, corner correction and standing on ledges.", "Walls, corners and ledges", "plates/H2.jpg", "on touch(wall) actor go over wall keep 1"),
  "algorithms-time.html": P("Hit stop, slow motion and input buffer in Godot 4", "Exact timing for games in Godot 4: hit stop, slow motion, timelines, delays, input buffering and events that fall between two physics ticks.", "Hit stop, slow motion, input buffer", "plates/T5.jpg", "on hit world.time = 0 hold(90ms)"),
  "algorithms-values.html": P("Dead zones, springs and blending in Godot 4", "How several effects share one value in Godot 4: adding and multiplying, chasing a target, springs, dead zones, limits, the short way round and input ranges.", "Follow, spring, dead zone, limits", "plates/V8.jpg", "always cam.pos = actor follow(120ms)"),
  "algorithms-pose.html": P("Squash and stretch in Godot 4", "Squash and stretch that keeps the volume, and boxes that roll without sinking into the floor, in Godot 4. With charts, formulas and sliders to try them.", "Squash and stretch", "plates/P1.jpg", "on land actor.stretch * 1.4 decay(60ms)"),
  "algorithms-camera.html": P("Camera zoom and boom in Godot 4", "Zoom that is exact, zoom that keeps one place still on the screen, and a camera boom with distance, pitch, yaw and roll in Godot 4. With sliders to try them.", "Zoom, and the boom of a camera", "lens/fov_kick", "on hit cam.zoom * 1.5 decay(200ms)"),
  "algorithms-things.html": P("Afterimages, sparks and debris in Godot 4", "Afterimages, sparks, dust, rings and debris in Godot 4 without a particle system: each is drawn from its age, and looks the same at every frame rate.", "Rings, dust, sparks and debris", "plates/E3.jpg", "on hit emit ring, emit spark 12 at contact"),
  "algorithms-graphics.html": P("Shader crowds, smoke and styles in Godot 4", "Thousands of moving bodies in one Godot 4 shader: curves on the graphics card, waves through a crowd, fading without sorting, smoke and render styles.", "Thousands of bodies in one shader", "plates/G1.jpg", "crowd.send_from(\"push\", at, 30.0, 12.0)"),
  "algorithms-ticks.html": P("Physics interpolation in Godot 4, shown", "What a fast screen shows between two physics ticks in Godot 4, with and without physics interpolation, at 60 and at 30 ticks a second.", "What happens between two physics ticks", "", "60 ticks a second · 240 pictures"),
  "algorithms-scale.html": P("How many bodies? GDScript and shader speed in Godot 4", "What 1 to 100 000 moving bodies cost in Godot 4.8: a CharacterBody3D with collisions, bare GDScript, and a crowd on the graphics card, measured.", "From one hero to a hundred thousand", "plates/G2.jpg", "measured with Godot 4.8"),
  "pieces.html": P("119 ready-made game feel effects for Godot 4", "119 effects for Godot 4 to copy: hit stop, dashes, jumps, wall runs, follow cameras, camera shake, attack warnings and render styles, each with a film.", "119 ready-made pieces of game feel", "mosaic", ""),
  "pieces-contact.html": P("Hit stop, hit flash and impact effects in Godot 4", "Twelve impact effects for Godot 4: anticipation, squash and stretch, hit stop, hit flash, knockback, haptics, sound and impact VFX. Film and code for each.", "Hit stop, hit flash, impact", "contact/hit_flash", "use contact.hit_flash"),
  "pieces-trace.html": P("Weapon trails, afterimages and motion blur in Godot 4", "Nine effects for fast bodies in Godot 4: weapon trails, motion smears, afterimages, dust trails and motion blur. A film and a sentence to copy for each.", "Trails, afterimages, motion blur", "trace/afterimages", "use trace.afterimages"),
  "pieces-dash.html": P("Dash and air dash for Godot 4: 13 variations", "Thirteen dashes for Godot 4: fixed distance, steering, phasing, wall sliding, chained dashes, air dash, dash jump and reset. A film and code for each.", "Thirteen dashes, air dash included", "dash/chained", "use dash.chained"),
  "pieces-ground.html": P("Running, quick turns and skidding in Godot 4", "Eight ground movements for Godot 4: analog speed, turning in place, quick turns, carving, skidding, slope alignment and motion matching. Film and code each.", "Running, turning, skidding", "ground/quick_turns", "use ground.quick_turns"),
  "pieces-jump.html": P("Jump mechanics for Godot 4: air control, pivot, chain", "Eight jumps for Godot 4: air steering, running start, pivot jump, jump chaining, hold for height, slide jump, dive roll and lift momentum. Film and code.", "Eight jumps with real air control", "jump/pivot_jump", "use jump.pivot_jump"),
  "pieces-parkour.html": P("Wall run, wall kick and vaulting in Godot 4", "Eight parkour moves for Godot 4: ramp launch, landing slide, vaulting, wall kick, rope swing release, wall run, rail transfer and chaining. Film and code.", "Wall run, wall kick, vault", "parkour/wall_kick", "use parkour.wall_kick"),
  "pieces-speed.html": P("Sense of speed effects for Godot 4", "Eleven ways to make a game feel fast in Godot 4: speed streaks, edge blur, foreground motion, stretch, oncoming traffic and more. Film and code for each.", "Making it feel fast", "speed/radial_streaks", "use speed.radial_streaks"),
  "pieces-camera.html": P("Follow camera in Godot 4: damping, dead zone, look-ahead", "Thirteen follow cameras for Godot 4: damping, dead zone, look-ahead, camera bounds, room transitions, rails, orbit, shoulder switch and camera lag.", "Follow cameras that keep up", "camera/orbit_recenter", "use camera.orbit_recenter"),
  "pieces-framing.html": P("Lock-on camera and camera collision in Godot 4", "Seven ways to keep things in view in Godot 4: points of interest, target framing, lock-on, camera collision, occlusion, silhouettes and fading obstacles.", "Lock-on, collision, occlusion", "framing/lock_on", "use framing.lock_on"),
  "pieces-lens.html": P("Camera shake and FOV kick in Godot 4", "Nine camera reactions for Godot 4: camera shake, directional shake, FOV kick, focus kick, landing spring, speed-based FOV and banking. Film and code each.", "Camera shake and FOV kick", "lens/directional_shake", "use lens.directional_shake"),
  "pieces-tell.html": P("Attack telegraphs and enemy warnings in Godot 4", "Nine ways to show an attack before it comes in Godot 4: anticipation, poses, reach, release cues, combo endings and off-screen warnings. Film and code each.", "Show the attack before it comes", "tell/direction_reach", "use tell.direction_reach"),
  "pieces-style.html": P("Toon, pixel art, noir and more: 12 Godot 4 styles", "Twelve render styles for Godot 4 to switch while the game runs: painted toon, noir, claymation, blueprint, pixel art, retro dither, pop art, woodcut and more.", "Twelve looks for one scene", "styles", ""),
  "licences.html": P("Licences and attribution", "The library is free under the MIT License, the texts, films and charts of the site under CC BY 4.0. What that means, and how to credit godot-gogomotion.", "Free to use: MIT and CC BY 4.0", "plates/C1.jpg", "free, with credit to Peter Styk"),
};
