/* SPDX-License-Identifier: GPL-3.0-only
 *
 * The player's controller mapping on the PC: every button of the pad as every
 * button of the NES, for both players, wired and over the link; the left stick
 * steering whatever the mapping; and the defaults as they always were.
 */
#include <cstdio>
#include <cstring>

#include "tinynes.h"

static uint32_t status[4], data[4], data2[4], link_pads;
#undef TN_PAD_STATUS
#undef TN_PAD_DATA
#undef TN_PAD_DATA2
#undef TN_LINK_PADS
#define TN_PAD_STATUS(n) status[n]
#define TN_PAD_DATA(n) data[n]
#define TN_PAD_DATA2(n) data2[n]
#define TN_LINK_PADS link_pads
#define NES_PALETTE 0

const uint8_t JOY_A = 0x01, JOY_B = 0x02, JOY_SELECT = 0x04, JOY_START = 0x08,
	      JOY_UP = 0x10, JOY_DOWN = 0x20, JOY_LEFT = 0x40, JOY_RIGHT = 0x80;
#include "pad.inc"

static int checks, failed;

static void check(bool ok, const char *what)
{
	checks++;
	failed += !ok;
	printf("%s  %s\n", ok ? "ok  " : "FAIL", what);
}

// What player n presses with these bits held and the stick there.
static uint8_t press(unsigned n, uint16_t wii, unsigned lx = 32, unsigned ly = 32)
{
	uint16_t held;
	status[n] = TN_PAD_PRESENT | TN_PAD_CLASSIC;
	data[n] = lx | ly << 8;
	data2[n] = (uint16_t)~wii;
	return read_pad(n, held);
}

int main()
{
	// The host's order, with report bytes 4 and 5 as WII-003 has them.
	const uint16_t order[] = { 0x4000, 0x2000, 0x0100, 0x0040, 0x0200, 0x0080, 0x0010,
				   0x0004, 0x1000, 0x0800, 0x0020, 0x0002, 0x8000, 0x0400 };
	const unsigned count = sizeof order / sizeof order[0];
	const HostSettings defaults = host_settings;
	check(PAD_BITS == count && !memcmp(PAD_BIT, order, sizeof order),
	      "the pad's 14 buttons are in the host's order");

	bool same = true;
	const uint8_t was[] = { JOY_A, JOY_B, JOY_UP, JOY_DOWN, JOY_LEFT, JOY_RIGHT,
				JOY_SELECT, JOY_START, 0, 0, 0, 0, 0, 0 };
	for (unsigned n = 0; n < 2; n++)
		for (unsigned b = 0; b < count; b++)
			same &= press(n, order[b]) == was[b];
	check(same, "the defaults are what they were, and the other six do nothing");

	bool each = true, stick = true;
	for (unsigned n = 0; n < 2; n++)
		for (unsigned nes = 0; nes < 8; nes++)
			for (unsigned b = 0; b < count; b++) {
				memset(host_settings.pad_map, 0xff, sizeof host_settings.pad_map);
				host_settings.pad_map[8 * n + nes] = (uint8_t)b;
				for (unsigned h = 0; h < count; h++)
					each &= press(n, order[h]) == (h == b ? 1u << nes : 0);
				each &= press(!n, order[b]) == 0;
				stick &= press(n, 0, 32, 60) == JOY_UP && press(n, 0, 32, 4) == JOY_DOWN &&
					 press(n, 0, 4, 32) == JOY_LEFT && press(n, 0, 60, 32) == JOY_RIGHT;
			}
	check(each, "every button is what it is mapped to and nothing else, the D-pad too");
	check(stick, "the stick steers whatever the mapping");

	host_settings = defaults;
	check(press(0, 0x0100 | 0x0040) == 0 && press(0, 0x0100, 32, 4) == 0 && press(0, 0x0200 | 0x0080) == 0,
	      "opposite directions are neither");
	check(press(0, 0x0008) == 0, "HOME presses nothing");

	const uint16_t link[] = { TN_LINK_PAD_B, TN_LINK_PAD_Y, TN_LINK_PAD_UP, TN_LINK_PAD_DOWN,
				  TN_LINK_PAD_LEFT, TN_LINK_PAD_RIGHT, TN_LINK_PAD_SELECT, TN_LINK_PAD_START,
				  TN_LINK_PAD_A, TN_LINK_PAD_X, TN_LINK_PAD_L, TN_LINK_PAD_R };
	bool linked = true;
	memset(status, 0, sizeof status);
	for (unsigned n = 0; n < 2; n++)
		for (unsigned b = 0; b < sizeof link / sizeof link[0]; b++) {
			uint16_t held;
			host_settings.pad_map[8 * n] = (uint8_t)b;
			for (unsigned half = 0; half < 2; half++) {
				link_pads = (uint32_t)link[b] << 16 * half;
				if (TN_LINK_PAD(link_pads, n) == link[b])
					linked &= read_pad(n, held) & JOY_A;
			}
		}
	check(linked, "a Bluetooth pad's twelve are mapped in the same way");
	printf("%d checks, %d failed\n", checks, failed);
	return failed != 0;
}
