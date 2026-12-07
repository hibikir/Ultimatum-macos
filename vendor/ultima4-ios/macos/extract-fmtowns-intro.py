#!/usr/bin/env python3
"""
Extract FM Towns Ultima IV intro artwork (15-bit TIFs from Track 1 ISO9660)
into local graphics/fmtowns/*.png overrides for VGA mode.

Usage:
  python3 macos/extract-fmtowns-intro.py "/path/to/Ultima IV ... (Track 1).bin" [output_dir]
"""

import os
import struct
import sys
import zlib


def read_iso_files(bin_path):
    f = open(bin_path, "rb")

    def read_sector(lba):
        f.seek(lba * 2352 + 16)
        return f.read(2048)

    pvd = read_sector(16)
    if pvd[0:6] != b"\x01CD001":
        raise RuntimeError("Not a valid Mode1/2352 ISO9660 Track 1 image")

    root_rec = pvd[156:190]
    root_lba = struct.unpack_from("<I", root_rec, 2)[0]
    root_len = struct.unpack_from("<I", root_rec, 10)[0]

    files = {}

    def walk(lba, length, prefix=""):
        data = b"".join(read_sector(lba + i) for i in range((length + 2047) // 2048))[:length]
        pos = 0
        while pos < len(data):
            rec_len = data[pos]
            if rec_len == 0:
                pos = ((pos // 2048) + 1) * 2048
                continue
            elba = struct.unpack_from("<I", data, pos + 2)[0]
            esize = struct.unpack_from("<I", data, pos + 10)[0]
            flags = data[pos + 25]
            nlen = data[pos + 32]
            name = data[pos + 33 : pos + 33 + nlen].decode("ascii", "replace").split(";")[0]
            pos += rec_len
            if name in ("\x00", "\x01"):
                continue
            full = prefix + "/" + name
            if flags & 2:
                walk(elba, esize, full)
            else:
                files[full.upper()] = (elba, esize)

    walk(root_lba, root_len)

    def extract(iso_path):
        lba, size = files[iso_path.upper()]
        return b"".join(read_sector(lba + i) for i in range((size + 2047) // 2048))[:size]

    return f, extract


def decode_fmtowns_tif(data):
    ifd_off = struct.unpack_from("<I", data, 4)[0]
    count = struct.unpack_from("<H", data, ifd_off)[0]
    w = h = 0
    for i in range(count):
        tag, _typ, _cnt, val = struct.unpack_from("<HHII", data, ifd_off + 2 + i * 12)
        if tag == 256:
            w = val
        elif tag == 257:
            h = val
    offset = len(data) - w * h * 2
    pix = data[offset : offset + w * h * 2]
    rgba = bytearray(w * h * 4)
    for i in range(w * h):
        v = struct.unpack_from("<H", pix, i * 2)[0]
        b = ((v >> 0) & 0x1F) * 255 // 31
        r = ((v >> 5) & 0x1F) * 255 // 31
        g = ((v >> 10) & 0x1F) * 255 // 31
        a = 0 if (v & 0x8000) else 255
        rgba[i * 4 : i * 4 + 4] = bytes((r, g, b, a))
    return w, h, rgba


def write_png(path, w, h, rgba):
    def chunk(tag, data):
        return (
            struct.pack(">I", len(data))
            + tag
            + data
            + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)
        )

    raw = bytearray()
    for y in range(h):
        raw.append(0)
        raw.extend(rgba[y * w * 4 : (y + 1) * w * 4])
    ihdr = struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)
    with open(path, "wb") as out:
        out.write(
            b"\x89PNG\r\n\x1a\n"
            + chunk(b"IHDR", ihdr)
            + chunk(b"IDAT", zlib.compress(bytes(raw), 6))
            + chunk(b"IEND", b"")
        )


def blit(dst, dw, dh, src, sw, sh, dx, dy, opaque_only=False):
    for sy in range(sh):
        ty = dy + sy
        if ty < 0 or ty >= dh:
            continue
        for sx in range(sw):
            tx = dx + sx
            if tx < 0 or tx >= dw:
                continue
            si = (sy * sw + sx) * 4
            if opaque_only and src[si + 3] == 0:
                continue
            di = (ty * dw + tx) * 4
            dst[di : di + 4] = src[si : si + 4]


def fill_rect(buf, w, h, x0, y0, rw, rh, rgba_tuple):
    c = bytes(rgba_tuple)
    for y in range(max(0, y0), min(h, y0 + rh)):
        for x in range(max(0, x0), min(w, x0 + rw)):
            di = (y * w + x) * 4
            buf[di : di + 4] = c


def crop_scene_320x200(src, sw, sh, y_shift=20):
    out = bytearray(320 * 200 * 4)
    fill_rect(out, 320, 200, 0, 0, 320, 200, (0, 0, 0, 255))
    for y in range(152):
        sy = y + y_shift
        if 0 <= sy < sh:
            out[y * 320 * 4 : (y + 1) * 320 * 4] = src[sy * sw * 4 : (sy + 1) * sw * 4]
    return out


def make_framed_card_90x124(card_rgba, cw, ch, felt_color):
    """Frame a 74x116 FM Towns card cleanly inside a 90x124 rounded white card."""
    w, h = 90, 124
    out = bytearray(w * h * 4)
    fill_rect(out, w, h, 0, 0, w, h, felt_color)
    # Rounded white card border matching the FM Towns aesthetic
    for y in range(h):
        for x in range(w):
            in_corner = False
            if x < 5 and y < 5:
                in_corner = (x - 5) ** 2 + (y - 5) ** 2 > 25
            elif x >= w - 5 and y < 5:
                in_corner = (x - (w - 6)) ** 2 + (y - 5) ** 2 > 25
            elif x < 5 and y >= h - 5:
                in_corner = (x - 5) ** 2 + (y - (h - 6)) ** 2 > 25
            elif x >= w - 5 and y >= h - 5:
                in_corner = (x - (w - 6)) ** 2 + (y - (h - 6)) ** 2 > 25
            if not in_corner:
                di = (y * w + x) * 4
                out[di : di + 4] = b"\xff\xff\xff\xff"
    # Center the 74x116 card inside 90x124 (offset 8, 4)
    blit(out, w, h, card_rgba, cw, ch, (w - cw) // 2, (h - ch) // 2)
    return out


def build_tree_png(extract):
    w, h, src = decode_fmtowns_tif(extract("/U4OPEN/U4_6.TIF"))
    out = crop_scene_320x200(src, w, h, y_shift=20)
    # Copy stone-circle background patch (72, 68, 24x24) to subimage slots (0, 152) and (24, 152)
    # so animateTree("moongate") and animateTree("items") blend seamlessly into the FM Towns art.
    patch_gate = bytearray(24 * 24 * 4)
    patch_items = bytearray(24 * 24 * 4)
    for py in range(24):
        for px in range(24):
            si = ((68 + py) * 320 + (72 + px)) * 4
            di = (py * 24 + px) * 4
            patch_gate[di : di + 4] = out[si : si + 4]
            patch_items[di : di + 4] = out[si : si + 4]

    # Subtle glowing blue moongate oval in center of patch_gate
    for py in range(24):
        for px in range(24):
            dx = (px - 11.5) / 6.0
            dy = (py - 11.5) / 8.5
            d = dx * dx + dy * dy
            if d < 1.0:
                di = (py * 24 + px) * 4
                blend = 0.85 if d < 0.55 else (1.0 - d) * 1.8
                blend = max(0.0, min(1.0, blend))
                r = int(patch_gate[di] * (1 - blend) + (170 if d < 0.35 else 60) * blend)
                g = int(patch_gate[di + 1] * (1 - blend) + (235 if d < 0.35 else 155) * blend)
                b = int(patch_gate[di + 2] * (1 - blend) + 255 * blend)
                patch_gate[di : di + 4] = bytes((r, g, b, 255))

    # Subtle golden glint on the ground in patch_items (ankh + book)
    for py in range(11, 18):
        for px in range(9, 16):
            if (px == 12 and py >= 12) or (py == 13 and 10 <= px <= 14) or (py == 11 and 11 <= px <= 13):
                di = (py * 24 + px) * 4
                patch_items[di : di + 4] = bytes((255, 232, 110, 255))

    blit(out, 320, 200, patch_gate, 24, 24, 0, 152)
    blit(out, 320, 200, patch_items, 24, 24, 24, 152)
    return out


def build_abacus_and_beads(extract):
    w, h, src = decode_fmtowns_tif(extract("/U4OPEN/U4_TAMA.TIF"))
    # Sample exact felt green color from top-left
    felt = tuple(src[5 * w * 4 + 5 * 4 : 5 * w * 4 + 5 * 4 + 4])

    # Shift up by 11px so abacus rails align with DOS drawAbacusBeads(24 + row*15)
    # and card slots align with drawCard(12, 12) and drawCard(218, 12).
    out = bytearray(320 * 200 * 4)
    fill_rect(out, 320, 200, 0, 0, 320, 152, felt)
    fill_rect(out, 320, 200, 0, 152, 320, 48, (0, 0, 0, 255))

    # Copy only the central abacus frame (x = 114..206, y = 11..162 -> dst y = 0..151)
    for dy in range(152):
        sy = dy + 11
        if 0 <= sy < h:
            for x in range(114, 206):
                si = (sy * w + x) * 4
                di = (dy * 320 + x) * 4
                out[di : di + 4] = src[si : si + 4]

    # Clear the pre-drawn rows 0, 1, and row 2's top shadow by copying clean empty rail row 3
    # (in shifted coords, row 3 rail center is at y = 69..70, rows 0..2 are at 24, 39, 54)
    for target_row_y in (24, 39, 54):
        for off in range(-6, 9):
            sy = 69 + off
            ty = target_row_y + off
            if 0 <= sy < 152 and 0 <= ty < 152:
                for x in range(123, 194):
                    si = (sy * 320 + x) * 4
                    di = (ty * 320 + x) * 4
                    out[di : di + 4] = out[si : si + 4]

    # Decode white and black beads (8x15) and place cropped 8x12 at (8, 187) and (24, 187)
    # matching conf/graphics.xml subimages whitebead and blackbead.
    bw, bh, white_raw = decode_fmtowns_tif(extract("/U4OPEN/TAMA_W.TIF"))
    _, _, black_raw = decode_fmtowns_tif(extract("/U4OPEN/TAMA_B.TIF"))
    for bead_raw, bx in ((white_raw, 8), (black_raw, 24)):
        for by in range(12):
            sy = by + 1  # center 12px vertically out of 15px
            for px in range(8):
                si = (sy * bw + px) * 4
                di = ((187 + by) * 320 + (bx + px)) * 4
                if bead_raw[si + 3] == 0:
                    out[di : di + 4] = bytes(felt)
                else:
                    out[di : di + 4] = bead_raw[si : si + 4]

    return out, felt


def build_card_pair_png(extract, iso_a, iso_b, felt):
    wa, ha, ca = decode_fmtowns_tif(extract(iso_a))
    wb, hb, cb = decode_fmtowns_tif(extract(iso_b))
    card_a = make_framed_card_90x124(ca, wa, ha, felt)
    card_b = make_framed_card_90x124(cb, wb, hb, felt)
    out = bytearray(320 * 200 * 4)
    fill_rect(out, 320, 200, 0, 0, 320, 200, (0, 0, 0, 255))
    blit(out, 320, 200, card_a, 90, 124, 12, 12)
    blit(out, 320, 200, card_b, 90, 124, 218, 12)
    return out


def main():
    if len(sys.argv) < 2:
        print(f"Usage: {sys.argv[0]} <Track1.bin> [output_dir]", file=sys.stderr)
        sys.exit(1)

    bin_path = sys.argv[1]
    out_dir = sys.argv[2] if len(sys.argv) > 2 else "graphics/fmtowns"
    os.makedirs(out_dir, exist_ok=True)

    f, extract = read_iso_files(bin_path)
    try:
        write_png(os.path.join(out_dir, "tree.png"), 320, 200, build_tree_png(extract))

        for name, iso in (
            ("portal", "/U4OPEN/U4_7.TIF"),
            ("outside", "/U4OPEN/U4_8.TIF"),
            ("inside", "/U4OPEN/U4_9.TIF"),
            ("wagon", "/U4OPEN/U4_10.TIF"),
            ("gypsy", "/U4OPEN/U4_11.TIF"),
        ):
            w, h, src = decode_fmtowns_tif(extract(iso))
            write_png(os.path.join(out_dir, f"{name}.png"), 320, 200, crop_scene_320x200(src, w, h, 20))

        abacus_rgba, felt = build_abacus_and_beads(extract)
        write_png(os.path.join(out_dir, "abacus.png"), 320, 200, abacus_rgba)

        for pair_name, iso_a, iso_b in (
            ("honcom", "/U4OPEN/U4_16.TIF", "/U4OPEN/U4_18.TIF"),
            ("valjus", "/U4OPEN/U4_12.TIF", "/U4OPEN/U4_14.TIF"),
            ("sachonor", "/U4OPEN/U4_13.TIF", "/U4OPEN/U4_19.TIF"),
            ("spirhum", "/U4OPEN/U4_17.TIF", "/U4OPEN/U4_15.TIF"),
        ):
            write_png(
                os.path.join(out_dir, f"{pair_name}.png"),
                320,
                200,
                build_card_pair_png(extract, iso_a, iso_b, felt),
            )

        print(f"Extracted 11 FM Towns intro PNGs into {out_dir}")
    finally:
        f.close()


if __name__ == "__main__":
    main()
