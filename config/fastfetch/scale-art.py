#!/usr/bin/env python3
"""Shrink Braille art to fit within COLS x ROWS, keeping its shape.

Usage: scale-art.py ART COLS ROWS
Each Braille character is a 2x4 dot grid, so the art is resized as a bitmap.
The art is never enlarged. Colour markers ($1) are not supported.
"""
import sys

# (x, y, bit) of every dot in a Braille cell
DOTS = [(0, 0, 1), (0, 1, 2), (0, 2, 4), (1, 0, 8),
        (1, 1, 16), (1, 2, 32), (0, 3, 64), (1, 3, 128)]


def load(path):
    with open(path, encoding="utf-8") as f:
        lines = f.read().splitlines()
    cols = max(map(len, lines))
    pix = [[0] * (cols * 2) for _ in range(len(lines) * 4)]
    for r, line in enumerate(lines):
        for c, ch in enumerate(line):
            code = ord(ch) - 0x2800
            if 0 <= code < 256:
                for x, y, bit in DOTS:
                    pix[r * 4 + y][c * 2 + x] = 1 if code & bit else 0
    return pix, cols, len(lines)


def resize(pix, w, h):
    """Area-average to w x h, then dither so shading survives."""
    sh, sw = len(pix), len(pix[0])
    fx, fy = sw / w, sh / h

    def spans(i, f, limit):
        a, b = i * f, (i + 1) * f
        return [(j, min(b, j + 1) - max(a, j))
                for j in range(int(a), min(limit, int(b - 1e-9) + 1))]

    xs = [spans(x, fx, sw) for x in range(w)]
    grey = [[sum(pix[j][i] * wx * wy for j, wy in spans(y, fy, sh)
                 for i, wx in xs[x]) / (fx * fy)
             for x in range(w)] for y in range(h)]
    out = [[0] * w for _ in range(h)]
    for y in range(h):  # Floyd-Steinberg
        for x in range(w):
            out[y][x] = 1 if grey[y][x] >= 0.5 else 0
            err = grey[y][x] - out[y][x]
            for dx, dy, k in ((1, 0, 7), (-1, 1, 3), (0, 1, 5), (1, 1, 1)):
                if 0 <= x + dx < w and y + dy < h:
                    grey[y + dy][x + dx] += err * k / 16
    return out


def main():
    path, max_cols, max_rows = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
    pix, cols, rows = load(path)
    scale = min(1.0, max_cols / cols, max_rows / rows)
    if scale < 1:
        cols, rows = max(1, int(cols * scale)), max(1, int(rows * scale))
        pix = resize(pix, cols * 2, rows * 4)
    for r in range(rows):
        print("".join(
            chr(0x2800 + sum(bit for x, y, bit in DOTS
                             if pix[r * 4 + y][c * 2 + x]))
            for c in range(cols)))


if __name__ == "__main__":
    main()
