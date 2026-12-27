#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-only
# The player's notices over the game on the PC (tests/notice_host.cpp).
set -euo pipefail

root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

python3 -I "$root/tools/gen_notice_font.py" "$root/fpga/ae350_soc/desk_font.hex" -o "$work/notice_font.h"
c++ -std=gnu++20 -O1 -Wall -Wextra -Werror -fsanitize=address,undefined \
    -I "$work" -I "$root/firmware/apps/nes_bench" "$root/tests/notice_host.cpp" -o "$work/tb"
"$work/tb" "$@"
