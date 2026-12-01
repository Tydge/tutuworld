#!/bin/zsh
set -e
project_dir="$(cd -- "$(dirname -- "$0")/.." && pwd)"
godot_executable="${GODOT_BIN:-$HOME/Desktop/Godot.app/Contents/MacOS/Godot}"
exec "$godot_executable" --path "$project_dir" "$@" --script res://tools/local_kart_preview.gd -- --test --benchmark

