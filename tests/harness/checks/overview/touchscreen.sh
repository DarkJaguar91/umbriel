#!/usr/bin/env bash
# A finger on the overview: a tap acts when it lifts, and a drag scrolls with the content staying under the finger, on
# both workspace arrangements. A second finger takes a tap back, and closing the overview lets go of a drag.
set -euo pipefail

readonly EVENTS="$UMBRIEL_RUNTIME_DIR/overview-events.log"

configure() {
  cat > "$UMBRIEL_CONFIG" <<EOF
[general]
xwayland = false
show_cheatsheet = false
autostart = []

[animation]
enabled = false

[layout.scrolling]
default_extent_fraction = 0.5

[overview]
background_blur = false
shortcuts = false
# Neither may change how far a finger scrolls.
scroll_factor_vertical = 3.0
scroll_factor_horizontal = 3.0

[output.HEADLESS-1]
workspaces = 3
workspace_axis = "$1"
EOF
  "$UMBRIEL" msg config-reload > /dev/null
}

time=1000
# $1 is the phase, $2 the finger, and $3 and $4 where on the 1280x720 screen it is.
touch() {
  time=$((time + 10))
  if (($# == 2)); then
    "$UMBRIEL" touch-test "$1" "$time" "$2" > /dev/null
  else
    "$UMBRIEL" touch-test "$1" "$time" "$2" "$(awk "BEGIN { print $3 / 1280 }")" "$(awk "BEGIN { print $4 / 720 }")" \
      > /dev/null
  fi
}
# Long enough after the last motion that the release carries no speed.
rest() { time=$((time + 1000)); }

active_workspace() { "$UMBRIEL" workspaces --json | jq -r '.[] | select(.active) | .index'; }
overview_open() { jq -s -r 'map(select(.event == "overview")) | last | .data.open' "$EVENTS"; }
window() { "$UMBRIEL" windows --json | jq -r --arg title "$1" --arg key "$2" '.[] | select(.title == $title) | .[$key]'; }

expect() {
  local actual
  for _ in $(seq 60); do
    actual=$("${@:3}")
    [[ $actual == "$2" ]] && return 0
    sleep 0.05
  done
  echo "$1: expected '$2', got '$actual'"
  exit 1
}

open_overview() {
  "$UMBRIEL" msg overview-open > /dev/null
  "$UMBRIEL" settle > /dev/null
  expect "opening the overview" true overview_open
}

configure vertical
for title in first second third; do
  "$UMBRIEL_UNMAP_CLIENT" "$title" 600 400 > /dev/null 2>&1 &
  expect "mapping $title" "$title" window "$title" title
done
"$UMBRIEL" subscribe overview > "$EVENTS" &

open_overview
touch down 0 640 360
"$UMBRIEL" settle > /dev/null
expect "a finger that only rests" true overview_open
touch down 1 700 360
touch up 1
touch up 0
"$UMBRIEL" settle > /dev/null
expect "a tap a second finger joined" true overview_open
touch down 0 640 360
touch up 0
expect "a tap" false overview_open
"$UMBRIEL" settle > /dev/null

for axis in vertical horizontal; do
  configure "$axis"
  "$UMBRIEL" msg workspace-switch --index 1 > /dev/null
  open_overview

  # Travel along the workspace axis selects the workspace the drag left closest.
  if [[ $axis == vertical ]]; then
    touch down 0 640 600
    touch motion 0 640 500
    touch motion 0 640 300
  else
    touch down 0 1000 360
    touch motion 0 800 360
    touch motion 0 500 360
  fi
  expect "a $axis drag before it ends" 1 active_workspace
  rest
  touch up 0
  expect "a $axis drag" 2 active_workspace
  expect "a $axis drag leaves the overview" true overview_open

  # A cancelled drag changes nothing.
  touch down 0 640 300
  touch motion 0 1000 600
  touch cancel 0
  expect "a cancelled $axis drag" 2 active_workspace
  "$UMBRIEL" msg overview-close > /dev/null
  "$UMBRIEL" settle > /dev/null
done

# Travel across the workspace axis pans the strip. Previews are drawn at half size, so a window moves twice as far on
# its own desktop as the finger does on the screen.
configure vertical
"$UMBRIEL" msg workspace-switch --index 1 > /dev/null
"$UMBRIEL" msg column-focus-last > /dev/null
"$UMBRIEL" settle > /dev/null
open_overview
before=$(window third x)
touch down 0 600 360
touch motion 0 640 360
touch motion 0 700 360
"$UMBRIEL" settle > /dev/null
expect "a 100 px pan" $((before + 200)) window third x

# Closing lets go of the drag: the finger no longer scrolls, and lifting it selects nothing.
"$UMBRIEL" msg overview-close > /dev/null
expect "closing during a drag" false overview_open
"$UMBRIEL" settle > /dev/null
before=$(window third x)
touch motion 0 900 360
touch up 0
"$UMBRIEL" settle > /dev/null
expect "a finger left over from the overview" "$before" window third x
echo "a tap acts on release, and a drag keeps the previews under the finger"
