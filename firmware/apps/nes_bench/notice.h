/* SPDX-License-Identifier: GPL-3.0-only
 *
 * A line of text over the game for a second, in the picture's bottom left
 * corner: white with a black outline, so that it can be read on anything. It
 * is drawn into each finished frame on its way to the screen, so the core, its
 * save states and its sound know nothing of it. tests/test_notice.sh checks it
 * on the PC.
 */
#ifndef NOTICE_H
#define NOTICE_H

#include <cstdint>

#include "notice_font.h"

const unsigned NOTICE_FRAMES = 60;	// a second
const unsigned NOTICE_MARGIN = 8;	// from the left and the bottom edge
// The NES's own white and black, $30 and $0F, as FCEUmm has them in a picture:
// the low six bits are the colour on a line with emphasis too.
const uint8_t NOTICE_WHITE = 0x80 | 0x30, NOTICE_BLACK = 0x80 | 0x0f;

struct Notice {
	const char *text = nullptr;
	unsigned left = 0;		// frames still to show it on

	// In place of the one that is there, if any.
	void show(const char *what)
	{
		text = what;
		left = NOTICE_FRAMES;
	}

	// Onto a finished frame, one byte a pixel. Text that does not fit is cut.
	void draw(uint8_t *fb, unsigned width, unsigned height)
	{
		if (left == 0)
			return;
		left--;
		const unsigned top = height - NOTICE_MARGIN - 8;
		// All of the outline first, as letters next to each other share it.
		for (int outline = 1; outline >= 0; outline--) {
			unsigned x0 = NOTICE_MARGIN;
			for (const char *c = text; *c && x0 + 8 < width; c++, x0 += 8)
				for (unsigned i = 0; i < 64; i++)
					if (notice_font[*c & 0x7f][i / 8] >> (i % 8) & 1)
						dot(fb + (top + i / 8) * width + x0 + i % 8,
						    width, outline);
		}
	}

private:
	static void dot(uint8_t *p, unsigned width, bool outline)
	{
		if (!outline) {
			*p = NOTICE_WHITE;
			return;
		}
		for (int y = -1; y <= 1; y++)
			for (int x = -1; x <= 1; x++)
				p[y * (int)width + x] = NOTICE_BLACK;
	}
};

#endif
