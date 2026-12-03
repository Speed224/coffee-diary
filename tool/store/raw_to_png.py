#!/usr/bin/env python3
"""Turns `adb exec-out screencap` raw output (stdin) into a 24-bit RGB PNG.

Google Play wants phone screenshots as JPEG or 24-bit PNG without alpha;
`screencap -p` writes RGBA. Standard library only.

    adb exec-out screencap | python3 -I tool/store/raw_to_png.py out.png
"""
import struct
import sys
import zlib


def main(out_path: str) -> None:
    data = sys.stdin.buffer.read()
    width, height, fmt = struct.unpack_from("<III", data, 0)
    if fmt != 1:  # PIXEL_FORMAT_RGBA_8888
        sys.exit(f"unexpected pixel format {fmt}")
    pixels = width * height * 4
    header = len(data) - pixels  # 12 bytes, 16 with the colour space
    if header not in (12, 16):
        sys.exit(f"unexpected screencap size {len(data)} for {width}x{height}")
    rgba = memoryview(data)[header:]
    rows = bytearray()
    for y in range(height):
        row = rgba[y * width * 4 : (y + 1) * width * 4]
        rows.append(0)  # filter: none
        rgb = bytearray(width * 3)
        rgb[0::3] = row[0::4]
        rgb[1::3] = row[1::4]
        rgb[2::3] = row[2::4]
        rows += rgb

    def chunk(kind: bytes, body: bytes) -> bytes:
        return (
            struct.pack(">I", len(body))
            + kind
            + body
            + struct.pack(">I", zlib.crc32(kind + body) & 0xFFFFFFFF)
        )

    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(bytes(rows), 9))
    png += chunk(b"IEND", b"")
    with open(out_path, "wb") as f:
        f.write(png)


if __name__ == "__main__":
    main(sys.argv[1])
