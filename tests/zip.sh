#!/bin/bash
# Checks a zip of the addon as somebody meets it who installs it: in a project that holds nothing else.
#
#     git archive --format=zip -o gogomotion.zip HEAD
#     tests/zip.sh gogomotion.zip          # GODOT says where Godot is
#
# It must follow the rules of https://store.godotengine.org/guidelines/, be imported without a fault, have no script
# warnings, and move a body in an exported game.
set -uo pipefail
zip=$(cd "$(dirname "$1")" && pwd)/$(basename "$1")
godot=${GODOT:-godot}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
failed=0

say() { # what it is about, then what is wrong with it, if anything
	if [ -z "$2" ]; then echo "ok    $1"; else echo "FAIL  $1"; printf '%s\n' "$2" | sed 's/^/      ! /' | head -30; failed=1; fi
}

# A project with the addon and nothing else. $1: its folder, $2: more lines for project.godot
project() {
	mkdir -p "$work/$1" && unzip -q "$zip" -d "$work/$1" || exit 1
	cat > "$work/$1/project.godot" <<-END
		config_version=5
		[application]
		config/name="zip test $1"
		run/main_scene="res://addons/gogomotion/example/example.tscn"
		[physics]
		common/physics_interpolation=true
		[rendering]
		renderer/rendering_method="gl_compatibility"
		$2
	END
}

faults() { grep -E "ERROR|WARNING|Parse Error" | sort -u; }

# Exports the example and lets it play for two seconds, away from the project. $1: the folder of the project
play_exported() {
	cat > "$work/$1/probe.gd" <<-END
		extends Node
		func _ready() -> void:
		 for i in 20: await get_tree().physics_frame
		 var scene: Node3D = get_tree().current_scene
		 var from: Vector3 = scene.hero.position
		 var far := 0.0
		 var high := 0.0
		 scene.hands.right = 1.0
		 for i in 90:
		  if i == 10: scene.press("jump", true)
		  await get_tree().physics_frame
		  far = maxf(far, scene.hero.position.x - from.x)
		  high = maxf(high, scene.hero.position.y - from.y)
		 print("PROBE ran %.1f u and jumped %.1f u: %s" % [far, high, "moves" if far > 2.0 and high > 1.5 else "stands"])
		 get_tree().quit()
	END
	cat > "$work/$1/export_presets.cfg" <<-END
		[preset.0]
		name="Linux"
		platform="Linux"
		runnable=true
		export_filter="all_resources"
		include_filter=""
		exclude_filter=""
		export_path=""
		[preset.0.options]
		binary_format/embed_pck=false
	END
	mkdir -p "$work/$1.game"
	"$godot" --headless --path "$work/$1" --import > "$work/$1.import.log" 2>&1
	"$godot" --headless --path "$work/$1" --export-pack Linux "$work/$1.game/game.pck" > "$work/$1.export.log" 2>&1
	(cd "$work/$1.game" && "$godot" --headless --fixed-fps 60 --main-pack game.pck --quit-after 600 2>&1)
}

# --- what is in it --------------------------------------------------------

names=$(unzip -Z1 "$zip")
say "all of it lies in addons/gogomotion" "$(grep -v '^addons/gogomotion/' <<< "$names" | grep -vx 'addons/')"
say "nothing of git, macOS or Windows is in it" "$(grep -E '(^|/)(\.[^/]*|__MACOSX|Thumbs\.db)(/|$)' <<< "$names")"
say "it brings its license, a readme and plugin.cfg" "$(for f in LICENSE README.md plugin.cfg; do grep -qx "addons/gogomotion/$f" <<< "$names" || echo "$f is missing"; done)"

# --- in the editor --------------------------------------------------------

project plain ""
say "Godot imports it without a fault" "$("$godot" --headless --path "$work/plain" --import 2>&1 | faults)"

# every warning that is on in a new project becomes an error, in addons too, where Godot does not show them otherwise
cat > "$work/plain/list.gd" <<'END'
extends SceneTree
func _initialize() -> void:
	for p in ProjectSettings.get_property_list():
		if p.name.begins_with("debug/gdscript/warnings/") and typeof(ProjectSettings.get_setting(p.name)) == TYPE_INT and ProjectSettings.get_setting(p.name) == 1:
			print("SET ", p.name.trim_prefix("debug/"), "=2")
	quit()
END
cat > "$work/plain/load.gd" <<'END'
extends SceneTree
func _initialize() -> void:
	_load("res://addons/gogomotion")
	quit()
func _load(folder: String) -> void:
	for file in DirAccess.get_files_at(folder):
		if file.ends_with(".gd"): print("LOADED ", load(folder.path_join(file)))
	for sub in DirAccess.get_directories_at(folder): _load(folder.path_join(sub))
END
strict=$("$godot" --headless --path "$work/plain" --script list.gd 2>&1 | sed -n 's/^SET //p')
printf '[debug]\ngdscript/warnings/exclude_addons=false\ngdscript/warnings/directory_rules={}\n%s\n' "$strict" >> "$work/plain/project.godot"
loaded=$("$godot" --headless --path "$work/plain" --script load.gd 2>&1)
say "its scripts have no warnings" "$(grep -A1 -E 'Parse Error' <<< "$loaded" | grep -v '^--'; [ -n "$strict" ] && grep -q '^LOADED' <<< "$loaded" || echo "nothing was checked")"

# --- in an exported game --------------------------------------------------

project game '[editor_plugins]
enabled=PackedStringArray("res://addons/gogomotion/plugin.cfg")
[autoload]
Probe="*res://probe.gd"'
played=$(play_exported game)
say "a body moves in an exported game" "$(grep -q '^PROBE.*moves$' <<< "$played" || { grep -E '^PROBE|ERROR' <<< "$played" || echo "it did not play"; }; faults <<< "$played")"
grep '^PROBE' <<< "$played" | sed 's/^PROBE/        it/; s/: moves//'

project forgot '[autoload]
Probe="*res://probe.gd"'
# files of the game's own: sentences and the words beside them go along, what Godot shall ignore and other lists do not
project own '[editor_plugins]
enabled=PackedStringArray("res://addons/gogomotion/plugin.cfg")'
mkdir -p "$work/own/mine" "$work/own/hidden" "$work/own/other"
touch "$work/own/hidden/.gdignore"
for file in mine/a.gogomotion mine/words.txt mine/notes.txt hidden/b.gogomotion other/words.txt; do echo "# nothing" > "$work/own/$file"; done
play_exported own > /dev/null
packed=$(LC_ALL=C grep -aoE '(mine|hidden|other)/[a-z]+\.(gogomotion|txt)' "$work/own.game/game.pck" | sort -u | tr '\n' ' ')
say "the plugin packs the sentences of the game and their words, and nothing else" "$([ "$packed" = "mine/a.gogomotion mine/words.txt " ] || echo "packed: $packed")"

told=$(play_exported forgot)
say "a game exported without the plugin says what to do" "$(grep -q 'Project Settings > Plugins' <<< "$told" || echo "it does not say that the plugin is off")"

exit $failed
