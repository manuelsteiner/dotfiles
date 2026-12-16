#!/usr/bin/env bash
#
# Resize the active scrolling-layout column by DELTA (e.g. +0.1, -0.02) and
# resize a neighbouring column by the opposite amount, so the visible columns
# keep filling the screen instead of leaving blank space. Prefers the column to
# the right, falls back to the left one. Without a neighbour it is a plain
# colresize.

set -o nounset
set -o errexit
set -o pipefail

delta="${1:?usage: colresize.sh <+delta|-delta>}"

case "$delta" in
    +*) opposite="-${delta#+}" ;;
    -*) opposite="+${delta#-}" ;;
    *)  echo "delta must start with + or -" >&2; exit 1 ;;
esac

# Key repeat fires faster than four dispatches finish: drop overlapping calls
# instead of queueing them up.
exec 9>"${XDG_RUNTIME_DIR:-/tmp}/hypr-colresize.lock"
flock -n 9 || exit 0

layout() { hyprctl dispatch "hl.dsp.layout(\"$1\")" >/dev/null; }
focus()  { hyprctl dispatch "hl.dsp.focus({ window = \"address:$1\" })" >/dev/null; }

active="$(hyprctl -j activewindow)"
[[ "$(jq -r '.floating' <<<"$active")" == "false" ]] || exit 0

active_addr="$(jq -r '.address' <<<"$active")"
active_x="$(jq -r '.at[0]' <<<"$active")"
workspace="$(jq -r '.workspace.id' <<<"$active")"

# One representative window per neighbouring column, chosen by x position.
neighbour="$(hyprctl -j clients | jq -r \
    --argjson ws "$workspace" --argjson x "$active_x" '
    [ .[] | select(.workspace.id == $ws and .floating == false and .mapped and (.hidden | not)) ] as $tiled
    | ([ $tiled[] | select(.at[0] > $x) ] | min_by(.at[0]) // null) as $right
    | ([ $tiled[] | select(.at[0] < $x) ] | max_by(.at[0]) // null) as $left
    | ($right // $left // {}) | .address // empty')"

layout "colresize $delta"
[[ -n "$neighbour" ]] || exit 0

focus "$neighbour"
layout "colresize $opposite"
focus "$active_addr"
