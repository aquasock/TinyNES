#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-only
# The player's controller mapping on the PC (tests/pad_host.cpp), with
# main.cpp's own lines from the buttons to the end of read_pad.
set -euo pipefail

root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

sed -n '/^const uint16_t WII_B = /,/^bool quit_held/p' \
    "$root/firmware/apps/nes_bench/main.cpp" | sed '$d' > "$work/pad.inc"
grep -q '^uint8_t read_pad' "$work/pad.inc"
c++ -std=gnu++20 -O1 -Wall -Wextra -Werror -Wno-unused -fsanitize=address,undefined \
    -I "$work" -I "$root/firmware/include" "$root/tests/pad_host.cpp" -o "$work/tb"
"$work/tb"
