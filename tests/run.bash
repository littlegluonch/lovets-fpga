#!/usr/bin/env bash

set -euo pipefail

root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
mkdir -p "$root/tests/run"
cd "$root/tests/run"

iverilog -g2012 -s tb -o sim \
    -I "$root/source_code" -I "$root/labs/common" -I "$root/peripherals" \
    "$root/source_code/game_top.sv" \
    "$root/source_code/game_mixer.sv" \
    "$root/source_code/game_random.sv" \
    "$root/tests/tb.sv"

vvp sim | tee log.txt
