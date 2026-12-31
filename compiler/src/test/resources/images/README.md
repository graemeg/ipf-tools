# Test image fixtures

PNGs are generated once with a small Python script (signature +
IHDR + IDAT + IEND, filter-0 scanlines, CRCs via `zlib`). WebPs are
produced from the source PNGs with `cwebp` (Homebrew `webp` package).
Only the headers are ever read by infwright, so pixel data is irrelevant
beyond keeping the files valid.

Fixtures used by `TestImages.pas`:

| File | Contents |
|---|---|
| `pixel.png` | 1×1 RGBA PNG (70 bytes) |
| `wide.png` | 300×2 RGBA PNG — width past 255 checks the big-endian IHDR read |
| `lossy.webp` | 3×2 `VP8 ` (lossy) |
| `lossless.webp` | 3×2 `VP8L` (lossless, no alpha) |
| `alpha.webp` | 3×2 `VP8X` (extended, lossy with alpha) |
| `truncated.png` | First 20 bytes of `pixel.png` (IHDR width present, height cut off) |
| `three_rgb.png`, `three_rgba.png` | 3×2 sources for the WebP encodes above |

Regeneration:

```sh
# 1. PNGs (script below), then:
cwebp -quiet -q 80 three_rgb.png -o lossy.webp
cwebp -quiet -lossless three_rgb.png -o lossless.webp
cwebp -quiet -q 80 -alpha_q 100 three_rgba.png -o alpha.webp
head -c 20 pixel.png > truncated.png
```

Verify the chunk FourCC at offset 12 is `VP8 `, `VP8L` and `VP8X`
respectively (`xxd -l 30 <file>`).

PNG generator:

```python
import struct, sys, zlib

def chunk(tag, payload):
    crc = zlib.crc32(tag + payload) & 0xFFFFFFFF
    return struct.pack(">I", len(payload)) + tag + payload + struct.pack(">I", crc)

def write_png(path, width, height, pixels, color_type):
    channels = 3 if color_type == 2 else 4
    raw = b""
    for row in pixels:
        raw += b"\x00"  # filter: none
        for px in row:
            raw += bytes(px[:channels])
    ihdr = struct.pack(">IIBBBBB", width, height, 8, color_type, 0, 0, 0)
    data = b"\x89PNG\r\n\x1a\n"
    data += chunk(b"IHDR", ihdr)
    data += chunk(b"IDAT", zlib.compress(raw))
    data += chunk(b"IEND", b"")
    with open(path, "wb") as fh:
        fh.write(data)

write_png("pixel.png", 1, 1, [[(255, 0, 0, 255)]], 6)
write_png("wide.png", 300, 2, [[(0, 128, 0, 255)] * 300 for _ in range(2)], 6)
write_png("three_rgb.png", 3, 2,
          [[(255, 0, 0), (0, 255, 0), (0, 0, 255)],
           [(255, 255, 0), (0, 255, 255), (255, 0, 255)]], 2)
write_png("three_rgba.png", 3, 2,
          [[(255, 0, 0, 255), (0, 255, 0, 128), (0, 0, 255, 0)],
           [(255, 255, 0, 64), (0, 255, 255, 192), (255, 0, 255, 255)]], 6)
```
