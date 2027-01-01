#!/usr/bin/env bash
# harness: outputs=2
# Three and four fingers on a touchscreen run the touchpad's swipes on the output they touch, with the content staying
# under them. The client loses the touches a swipe claims, and fingers on a panel never become one.
set -euo pipefail

readonly EVENTS="$UMBRIEL_RUNTIME_DIR/overview-events.log"

cat >> "$UMBRIEL_CONFIG" <<'EOF'

[animation]
enabled = false

[layout.scrolling]
default_extent_fraction = 0.5

[input.touch]
map_to_output = "HEADLESS-1"

[input.touchpad.gestures.four_finger]
up = "overview"
down = "overview_spread"

[output.HEADLESS-1]
position = [0, 0]
workspaces = 3

[output.HEADLESS-2]
position = [1280, 0]
workspaces = 3
EOF
"$UMBRIEL" msg config-reload > /dev/null

time=1000
touch() {
  time=$((time + 10))
  "$UMBRIEL" touch-test "$1" "$time" "${@:2}" > /dev/null
}
# Long enough after the last motion that the release carries no speed.
rest() { time=$((time + 1000)); }

# Where the fingers of a swipe are, side by side from here, in thousandths of the screen.
x=0
y=0
# $1 fingers land at $2, $3.
land() {
  x=$2
  y=$3
  for ((finger = 0; finger < $1; finger++)); do
    touch down "$finger" "0.$(printf %03d $((x + finger * 50)))" "0.$(printf %03d "$y")"
  done
}
# $1 fingers move together by $2, $3, in two steps.
move() {
  for _ in 1 2; do
    x=$((x + $2 / 2))
    y=$((y + $3 / 2))
    for ((finger = 0; finger < $1; finger++)); do
      touch motion "$finger" "0.$(printf %03d $((x + finger * 50)))" "0.$(printf %03d "$y")"
    done
  done
}
lift() {
  rest
  for ((finger = 0; finger < $1; finger++)); do
    touch up "$finger"
  done
  "$UMBRIEL" settle > /dev/null
}

active_workspace() {
  "$UMBRIEL" workspaces --json | jq -r --arg output "$1" '.[] | select(.active and .output == $output) | .index'
}
overview_state() { jq -s -r 'map(select(.event == "overview")) | last | "\(.data.open) \(.data.mode)"' "$EVENTS"; }
focused() { "$UMBRIEL" focused-window --json | jq -r .title; }
window_x() { "$UMBRIEL" windows --json | jq -r --arg title "$1" '.[] | select(.title == $title) | .x'; }

expect() {
  local actual
  for _ in $(seq 60); do
    actual=$("${@:3}")
    # shellcheck disable=SC2053
    [[ $actual == $2 ]] && return 0
    sleep 0.05
  done
  echo "$1: expected '$2', got '$actual'"
  exit 1
}

"$UMBRIEL_POINTER_CLIENT" 2560 720 move 640 360
for title in first second third; do
  "$UMBRIEL_UNMAP_CLIENT" "$title" 600 400 > /dev/null 2>&1 &
  expect "mapping $title" "$title" focused
done
"$UMBRIEL" subscribe overview > "$EVENTS" &
"$UMBRIEL" settle > /dev/null

# The pointer rests on the other output throughout.
"$UMBRIEL_POINTER_CLIENT" 2560 720 move 1920 360

land 3 400 800
move 3 0 -600
lift 3
expect "a swipe up" 2 active_workspace HEADLESS-1
expect "a swipe up beside the pointer's output" 1 active_workspace HEADLESS-2
land 3 400 200
move 3 0 600
lift 3
expect "a swipe down" 1 active_workspace HEADLESS-1

land 2 400 800
move 2 0 -600
lift 2
expect "two fingers" 1 active_workspace HEADLESS-1

# Less than half the screen, at rest, is not enough to switch.
land 3 400 800
move 3 0 -300
lift 3
expect "a short swipe" 1 active_workspace HEADLESS-1

"$UMBRIEL" msg column-focus-last > /dev/null
"$UMBRIEL" settle > /dev/null
before=$(window_x third)
land 3 300 500
move 3 200 0
"$UMBRIEL" settle > /dev/null
expect "the strip under a 256 px swipe" $((before + 256)) window_x third
move 3 200 0
lift 3
expect "the strip after a swipe right" 10 window_x first

# A finger that lands before the swipe has a direction joins it.
land 3 400 800
touch down 3 0.550 0.800
move 4 0 -400
lift 4
expect "four fingers up" "true workspaces" overview_state
land 3 400 800
move 3 0 -400
lift 3
expect "three fingers in the overview" 2 active_workspace HEADLESS-1
expect "three fingers in the overview" "true workspaces" overview_state
land 4 400 300
move 4 0 400
lift 4
expect "four fingers down" "false *" overview_state
"$UMBRIEL" msg workspace-switch --index 1 > /dev/null

# The swipe ends with the first finger to lift. The rest stay its own, so a finger that joins them starts nothing.
land 3 400 800
move 3 0 -100
rest
touch up 0
touch down 0 0.400 0.700
move 3 0 -600
lift 3
expect "the fingers left after a swipe" 1 active_workspace HEADLESS-1

# A client that reads touches hears them end as cancelled, and nothing of the swipe.
touches() { tr '\n' ' ' < "$UMBRIEL_RUNTIME_DIR/touches.log"; }
"$UMBRIEL" msg workspace-switch --index 3 > /dev/null
LOG_TOUCHES=1 "$UMBRIEL_SEAT_LOG_CLIENT" reader > "$UMBRIEL_RUNTIME_DIR/touches.log" 2>&1 &
expect "mapping the reader" reader focused
expect "the reader's touchscreen" "*touch-ready*" touches
"$UMBRIEL" settle > /dev/null
land 1 400 500
lift 1
expect "a touch" "*touch-down 0 touch-up 0 " touches
land 3 400 500
move 3 0 200
lift 3
land 1 400 500
lift 1
expect "a swipe over the reader" "*touch-up 0 touch-down 0 touch-down 1 touch-cancel *" touches
[[ $(touches) != *"touch-down 2"* && $(touches) != *"touch-up 1"* ]] || { echo "the reader heard the swipe: $(touches)"; exit 1; }
"$UMBRIEL" msg workspace-switch --index 2 > /dev/null
"$UMBRIEL" settle > /dev/null

"$UMBRIEL_LAYER_CLIENT" HEADLESS-1 200 overlay-layer > "$UMBRIEL_RUNTIME_DIR/panel.log" 2>&1 &
expect "mapping a panel" "*overlay*" "$UMBRIEL" layers
land 3 20 100
move 3 0 700
lift 3
expect "fingers on a panel" 2 active_workspace HEADLESS-1
echo "a touchscreen swipes like a touchpad, on the output it belongs to"
