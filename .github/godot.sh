#!/bin/bash
# Puts the official build of a Godot version into $RUNNER_TEMP/godot, after comparing it with the checksum Godot publishes.
#     .github/godot.sh 4.8
set -euo pipefail
cd "$RUNNER_TEMP"
name=Godot_v$1-stable_linux.x86_64
from=https://github.com/godotengine/godot-builds/releases/download/$1-stable
curl -sfL --retry 3 -O "$from/$name.zip" -O "$from/SHA512-SUMS.txt"
grep " $name.zip\$" SHA512-SUMS.txt | sha512sum --check --strict
unzip -q "$name.zip" && mv "$name" godot && ./godot --version
echo "GODOT=$RUNNER_TEMP/godot" >> "$GITHUB_ENV"
