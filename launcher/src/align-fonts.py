"""Byte-align the bundled LVGL 8 fonts so lv_font_load can copy bitmap blocks."""
from pathlib import Path
import struct
import sys

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tools"))
from check_font_coverage import codepoints


def align(data):
    if data[40] == 12:
        return data
    # lv_font_conv's 6-bit advance, signed 5-bit x/y and 5-bit w/h total
    # 26 bits. Extend the unsigned advance with six leading zero bits.
    assert data[4:8] == b"head" and data[38:41] == bytes((5, 5, 6))
    loca = data.index(b"loca") - 4
    glyf = data.index(b"glyf") - 4
    assert glyf + struct.unpack_from("<I", data, glyf)[0] == len(data)
    count = struct.unpack_from("<I", data, loca + 8)[0]
    fmt = "<" + str(count) + ("I" if data[34] else "H")
    offsets = struct.unpack_from(fmt, data, loca + 12) + (len(data) - glyf,)
    result = bytearray(data[:glyf + 8])
    result[40] = 12
    positions = []
    for start, end in zip(offsets, offsets[1:]):
        positions.append(len(result) - glyf)
        if start == end:
            continue
        raw = data[glyf + start:glyf + end]
        # Leave trailing zero padding after the compressed bitmap.
        result.extend((int.from_bytes(raw, "big") << 2).to_bytes(len(raw) + 1, "big"))
    result.extend(bytes(-len(result) % 4))
    struct.pack_into(fmt, result, loca + 12, *positions)
    struct.pack_into("<I", result, glyf, len(result) - glyf)
    return result


def trim_simplified(path, data):
    # Only the Launcher SC font is reduced. Its glyph IDs are in Unicode order.
    excluded = (Path(__file__).parent / "zh-cn-excluded.txt").read_text(encoding="utf-8")
    drop = {ord(c) for c in excluded if not c.isspace()}
    codes = sorted(codepoints(path))
    if drop.isdisjoint(codes):
        return data
    assert len(drop) == 1000 and drop.issubset(codes)
    assert data[34] == 1 and len(codes) == 7215
    loca = data.index(b"loca") - 4
    glyf = data.index(b"glyf") - 4
    count = struct.unpack_from("<I", data, loca + 8)[0]
    assert count == len(codes) + 1
    offsets = struct.unpack_from(f"<{count}I", data, loca + 12)
    offsets += (len(data) - glyf,)
    keep, positions, bitmap = [], [8], bytearray()
    for i, code in enumerate(codes, 1):
        if code not in drop:
            keep.append(code)
            positions.append(8 + len(bitmap))
            bitmap.extend(data[glyf + offsets[i]:glyf + offsets[i + 1]])

    # A single SPARSE_TINY cmap maps only retained codepoints to consecutive IDs.
    cmap = struct.pack("<IIIHHHBB", 1, 28, keep[0], keep[-1] - keep[0] + 1, 1, len(keep), 3, 0)
    cmap += struct.pack(f"<{len(keep)}H", *(c - keep[0] for c in keep))
    index = struct.pack(f"<I{len(positions)}I", len(positions), *positions)

    def table(tag, payload):
        payload += bytes(-len(payload) % 4)
        return struct.pack("<I4s", len(payload) + 8, tag) + payload

    header = data[:struct.unpack_from("<I", data)[0]]
    return header + table(b"cmap", cmap) + table(b"loca", index) + table(b"glyf", bitmap)


if __name__ == "__main__":
    for path in (Path(__file__).resolve().parent.parent / "package/font").glob("launcher_ui_*.bin"):
        original = path.read_bytes()
        aligned = align(original)
        if path.name == "launcher_ui_zh_cn_16.bin":
            aligned = trim_simplified(path, aligned)
        if aligned != original:
            path.write_bytes(aligned)
