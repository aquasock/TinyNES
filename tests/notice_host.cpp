/* SPDX-License-Identifier: GPL-3.0-only
 *
 * The player's notices on the PC: every pixel of a frame with one, against the
 * font; how long it stays; and one in place of another. With an argument it
 * prints the corner of the picture.
 */
#include <cstdio>
#include <cstring>
#include <vector>

#include "notice.h"

const int W = 256, H = 240;
static int checks, failed;

static void check(bool ok, const char *what)
{
	checks++;
	failed += !ok;
	printf("%s  %s\n", ok ? "ok  " : "FAIL", what);
}

// A game's frame, with nothing in it that a notice draws.
static std::vector<uint8_t> game()
{
	std::vector<uint8_t> fb(W * H);
	for (int i = 0; i < W * H; i++)
		fb[i] = 0x80 | (i * 7 + i / W) % 13;
	return fb;
}

// Is a dot of the text at (x, y) of the picture, when it is 8 from the edges?
static bool lit(const char *text, int x, int y)
{
	x -= 8;
	y -= H - 16;
	if (x < 0 || y < 0 || y > 7 || x >= 8 * (int)strlen(text))
		return false;
	return notice_font[(int)text[x / 8]][y] >> (x % 8) & 1;
}

static bool right(const std::vector<uint8_t> &fb, const char *text)
{
	const std::vector<uint8_t> before = game();
	for (int y = 0; y < H; y++)
		for (int x = 0; x < W; x++) {
			uint8_t want = before[y * W + x];
			for (int d = 0; d < 9; d++)
				if (lit(text, x + d % 3 - 1, y + d / 3 - 1))
					want = 0x8f;
			if (lit(text, x, y))
				want = 0xb0;
			if (fb[y * W + x] != want)
				return false;
		}
	return true;
}

// On how many frames in a row it is there and right.
static int shown(Notice &n, const char *text)
{
	for (int f = 0;; f++) {
		std::vector<uint8_t> fb = game();
		n.draw(fb.data(), W, H);
		if (fb == game() || !right(fb, text))
			return f;
	}
}

int main(int argc, char **)
{
	Notice n;
	std::vector<uint8_t> fb = game();
	n.draw(fb.data(), W, H);
	check(fb == game(), "nothing without a notice");

	n.show("State Saved");
	n.draw(fb.data(), W, H);
	check(right(fb, "State Saved"), "State Saved, every pixel of the frame");
	if (argc > 1)
		for (int y = H - 20; y < H; y++) {
			for (int x = 0; x < 110; x++)
				putchar(fb[y * W + x] == 0xb0 ? '#' : fb[y * W + x] == 0x8f ? '.' : ' ');
			putchar('\n');
		}
	check(shown(n, "State Saved") == 59, "for 60 frames in all");
	fb = game();
	n.draw(fb.data(), W, H);
	check(fb == game(), "and then gone");

	n.show("State Loaded");
	check(shown(n, "State Loaded") == 60, "State Loaded, for 60 frames");

	n.show("State Saved");
	for (int i = 0; i < 40; i++)
		n.draw(fb.data(), W, H);
	n.show("State Loaded");
	check(shown(n, "State Loaded") == 60, "one in place of another, for 60 frames of its own");

	n.show("A text that is much longer than the picture is wide, to its very end");
	fb = game();
	n.draw(fb.data(), W, H);
	bool edge = true;
	for (int y = 0; y < H; y++)
		edge &= fb[y * W + 255] == game()[y * W + 255] || fb[y * W + 255] == 0x8f;
	check(edge && fb[(H - 12) * W] == game()[(H - 12) * W], "a long text stays in the picture");
	printf("%d of %d passed\n", checks - failed, checks);
	return failed != 0;
}
