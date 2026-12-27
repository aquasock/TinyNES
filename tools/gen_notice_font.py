#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-only
"""Write the desk layer's font, fpga/ae350_soc/desk_font.hex, as a C header for
the player's notices (firmware/apps/nes_bench/notice.h): eight row bytes a
glyph, the least significant bit the leftmost pixel."""
import argparse
import sys


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("hex", help="desk_font.hex")
    ap.add_argument("-o", "--output", required=True)
    args = ap.parse_args()
    with open(args.hex, encoding="ascii") as f:
        rows = [int(line, 16) for line in f if not line.startswith("//")]
    if len(rows) != 1024:
        sys.exit(f"{args.hex}: {len(rows)} rows, expected 1024")
    with open(args.output, "w", encoding="ascii") as out:
        out.write("// font8x8_basic by Daniel Hepper, public domain (tools/gen_notice_font.py)\n")
        out.write("static const uint8_t notice_font[128][8] = {\n")
        for c in range(128):
            out.write("\t{" + ", ".join(f"0x{row:02x}" for row in rows[8 * c:8 * c + 8]) + "},\n")
        out.write("};\n")


if __name__ == "__main__":
    main()
