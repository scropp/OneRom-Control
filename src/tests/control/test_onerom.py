#!/usr/bin/env python3
"""Tests for OneROM Control. Usage: python3 test_onerom.py [name ...] [--mmfs MMFS.rom]"""
import sys
from pathlib import Path

from sim import Device, run

ROOT = Path(__file__).resolve().parents[3]
ROM = (ROOT / "release/BBC/onerom.rom").read_bytes()
SSD = (ROOT / "release/BBC/onerom.ssd").read_bytes()
DFS = bytes([0, 0, 0]) + b"\x60" * 16381
MMFS = None


def image(n):
    """Image full of junk, so returning into it by mistake is noticed."""
    b = bytearray((i * 7 + n * 31 + (i >> 8)) & 255 for i in range(16384))
    b[0:3] = b"\x4c\x00\x90"
    return bytes(b)


def catalogue():
    files = {}
    for i in range(SSD[0x105] // 8):
        e = SSD[0x108 + i * 8:0x110 + i * 8]
        length = e[4] | e[5] << 8 | (e[6] & 0x30) << 12
        start = (e[7] | (e[6] & 3) << 8) * 256
        name = SSD[8 + i * 8:15 + i * 8].decode().strip()
        assert name == "README" or e[6] & 0xCC == 0xCC, "must load and run in the I/O processor"
        files[name] = (SSD[start:start + length], e[0] | e[1] << 8, e[2] | e[3] << 8)
    return files


DISC = catalogue()


def rom(sockets, line, own=1, **kw):
    sockets.setdefault(own, ROM)
    r = run(sockets, line, rom=own, **kw)
    assert r.guard, "wrote past the workspace"
    if r.end == "returned":
        assert (r.a, r.x, r.sp) == (0, own, 0xFF), (r.a, r.x, r.sp)
    if r.end != "waits":
        assert not r.zp, f"zero page changed: {[hex(i) for i in r.zp]}"
    return r


def disc(sockets, name, args, **kw):
    sockets.setdefault(3, DFS)
    r = run(sockets, args, disc=DISC[name], **kw)
    assert r.guard, "wrote at or above &3000"
    if r.end != "waits":
        assert not r.zp, r.zp
    return r


def whole(d, n):
    assert d.served == n, d.served
    assert bytes(d.image) == d.images[n], "served image is damaged"


def pair(**kw):
    return Device([image(0), image(1)], **kw)


# --- switching ------------------------------------------------------------
def test_switch_other_socket():
    d = pair()
    r = rom({2: d}, "ORSWITCH 2 1")
    assert (r.end, r.out) == ("returned", "Switched 1, press CTRL-BREAK\n"), (r.end, r.out)
    whole(d, 1)
    assert r.types == [0 if i & 3 == 2 else 0x82 for i in range(16)], r.types


def test_switch_only_device_without_id():
    d = pair()
    assert rom({0: d}, "orswitch  1 ").out == "Switched 1, press CTRL-BREAK\n"
    whole(d, 1)


def test_switch_own_socket():
    for other in (image(1), b"\xff" * 16384, ROM[:256] + bytes(16128)):
        d = Device([ROM, other])
        r = rom({2: d}, "ORSWITCH 14 1", own=2)
        assert r.end == "returned", r.end
        assert r.out == "Leaving command image\nSwitched 1, press CTRL-BREAK\n", r.out
        whole(d, 1)


def test_switch_language_socket_waits():
    d = pair()
    r = rom({3: d}, "ORSWITCH 3 1", language=15)
    assert (r.end, r.out) == ("waits", "ROM ID 3 is in use, so the computer\nwaits until you press CTRL-BREAK\n"), (r.end, r.out)
    whole(d, 1)


def test_switch_filing_system_socket_waits():
    d = pair()
    r = rom({2: d}, "ORSWITCH 2 1", vectors=[(9, 14), (15, 14)])
    assert r.end == "waits", r.end
    whole(d, 1)
    d = pair()
    assert rom({2: d}, "ORSWITCH 2 1", vectors=[(9, 13)]).end == "returned"


def test_switch_leftover_vector():
    """A vector still pointing at a ROM ID the MOS has no ROM in is no reason to wait."""
    for language, vectors in ((3, [(9, 14)]), (14, [])):
        d = pair()
        r = rom({2: d}, "ORSWITCH 2 1", language=language, vectors=vectors, types={14: 0})
        assert (r.end, r.out) == ("returned", "Switched 1, press CTRL-BREAK\n"), (r.end, r.out)
        whole(d, 1)


def test_recover_in_use():
    d = pair(served=1, aram=0)
    r = rom({2: d}, "ORRECOVER 2", language=14)
    assert (r.end, r.out) == ("waits", "ROM ID 2 is in use, so the computer\nwaits until you press CTRL-BREAK\n"), (r.end, r.out)
    whole(d, 0)
    d = pair()                            # nothing to change, so no need to wait
    r = rom({2: d}, "ORRECOVER 2", language=14)
    assert (r.end, r.out) == ("returned", "Recovered\n"), (r.end, r.out)
    whole(d, 0)


def test_switch_already():
    d = pair()
    r = rom({2: d}, "ORSWITCH 2 0")
    assert r.out == "Already 0\n" and set(r.types) == {0x82}
    whole(d, 0)


def test_switch_errors():
    for line, err in (("ORSWITCH", "A4: Syntax"), ("ORSWITCH X", "A4: Syntax"),
                      ("ORSWITCH 16 1", "A4: Syntax"), ("ORSWITCH 2 1 3", "A4: Syntax"),
                      ("ORSWITCH 2 256", "A4: Syntax"), ("ORSWITCH 2 1X", "A4: Syntax"),
                      ("ORSWITCH 2,1", "A4: Syntax"),
                      ("ORSWITCH 2 2", "A7: Out of range"), ("ORSWITCH 0 1", "A0: No One ROM")):
        d = pair()
        r = rom({2: d}, line)
        assert r.end == "error " + err, (line, r.end)
        whole(d, 0)
    r = rom({2: pair(), 0: pair()}, "ORSWITCH 1")
    assert r.end == "error A8: Need ROM ID", r.end


def test_switch_incompatible():
    d = pair(types=[0x0A, 0x0B])
    r = rom({2: d}, "ORSWITCH 2 1")
    assert r.out == "Incompatible image, ROM ID 2 (27128, needs 2764)\n", r.out
    whole(d, 0)


def test_switch_refused():
    for own, imgs in ((1, [image(0), image(1)]), (2, [ROM, image(1)])):
        d = Device(imgs, refuse=(1,))
        r = rom({2: d}, "ORSWITCH 2 1", own=own)
        assert r.end == "returned" and "One ROM refused image 1\n" in r.out, (r.end, r.out)
        assert set(r.types) == {0x82}
        whole(d, 0)


def test_header_value_clashes():
    for a, b in ((0xBB, 0xCC), (0x44, 0x33), (0xBB, 0), (0, 0xCC), (0xB5, 0xC3)):
        i = bytearray(image(0))
        i[0x104], i[0x105] = a, b
        d = Device([i, image(1)])
        assert rom({2: d}, "ORSWITCH 2 1").out.startswith("Switched 1")
        whole(d, 1)
        d = Device([image(1), i])        # clash arrives with the new image
        assert rom({2: d}, "ORSWITCH 2 1").out.startswith("Switched 1")
        whole(d, 1)


# --- scanning ---------------------------------------------------------------
def test_scan():
    d = Device([ROM, image(1)])
    r = rom({2: d}, "ORSCAN", own=2)
    assert r.out == ("\nORSCAN\n\nROM ID 2 proto 0.1.5\n 0 27128 Image 0\n 1 27128 Image 1\n"
                     "Started with image 0, now using 0\n"), r.out
    whole(d, 0)


def test_scan_types():
    """Each image has its chip type before its name, as a number if it is unusual."""
    for go in (lambda s: rom(s, "ORSCAN"), lambda s: disc(s, "ORSCAN", "")):
        d = Device([image(0), image(1), image(2)], types=[0x0B, 0x0A, 0x28])
        r = go({2: d})
        assert " 0 27128 Image 0\n 1 2764 Image 1\n 2 type 28 Image 2\nStarted with" in r.out, r.out
        whole(d, 0)


def test_scan_options():
    for line, rom_id in (("ORSCAN B", 2), ("ORSCAN b 2", 2), ("ORSCAN B 14", 14)):
        assert rom({2: pair()}, line).out == \
            f"\nORSCAN\n\nROM ID {rom_id} proto 0.1.5\nStarted with image 0, now using 0\n"
    assert "Image 1" in rom({2: pair()}, "ORSCAN V 2").out
    for line in ("ORSCAN B2", "ORSCAN X", "ORSCAN 2 2", "ORSCAN 16", "ORSCAN 300"):
        assert rom({2: pair()}, line).end == "error A4: Syntax", line
    assert rom({}, "ORSCAN").end == "error A0: No One ROM"


def test_scan_two_devices():
    out = rom({0: pair(), 2: pair()}, "ORSCAN B").out
    assert "ROM ID 0" in out and "ROM ID 2" in out


def test_scan_keeps_live_image():
    """Served image unknown: scanning must leave it exactly as it was."""
    for patch in (2, 4, 5):
        live = image(9)
        d = Device([image(0), image(1)], served=255, patch=patch, live=live, aram=1)
        r = rom({2: d}, "ORSCAN")
        assert "now using ?" in r.out, r.out
        assert bytes(d.image) == live, f"patch {patch}: image changed"


def test_scan_after_switch_on_older_plugin():
    d = pair(patch=4)
    rom({2: d}, "ORSWITCH 2 1")
    assert bytes(d.image) == d.images[1]
    rom({2: d}, "ORSCAN")
    assert bytes(d.image) == d.images[1], "scan undid the switch"


def test_scan_many_images():
    out = rom({2: Device([image(i) for i in range(20)])}, "ORSCAN 2").out
    assert " 19 27128 Image 19\n" in out


def test_too_old_plugin():
    for kw in (dict(patch=1), dict(patch=0), dict(minor=2, patch=0)):
        d = pair(**kw)
        r = rom({2: d}, "ORSCAN")
        assert "Needs host-control 0.1.3 or later" in r.out, r.out
        # RBCP 0.1.1 has no way to restore the 8 header bytes
        assert d.image[:0x100] + d.image[0x108:] == d.images[0][:0x100] + d.images[0][0x108:]
        r = rom({2: d}, "ORSWITCH 2 1")
        assert r.end == "error A6: Update host-control on One ROM", r.end
        assert d.image[:0x100] + d.image[0x108:] == d.images[0][:0x100] + d.images[0][0x108:]
    d = Device([ROM, image(1)], patch=1)
    for _ in range(2):                    # our own ROM keeps working
        assert "Needs host-control" in rom({2: d}, "ORSCAN", own=2).out


def test_other_rbcp_device_ignored():
    d = pair(name=b"Other")
    assert rom({2: d}, "ORSCAN").end == "error A0: No One ROM"
    whole(d, 0)


# --- other machines ---------------------------------------------------------
PLACES = [("B16", b) for b in (0, 5, 7, 8, 13, 15)] + [("Electron", b) for b in (0, 3, 7, 12, 13, 15)]


def wide(n):
    return image(n) + image(n + 50)


def test_machine_every_command():
    for machine, rom_id in PLACES:
        own = 14
        d = pair()
        r = rom({rom_id: d}, "ORSCAN B", own=own, machine=machine, language=11)
        assert r.out == f"\nORSCAN\n\nROM ID {rom_id} proto 0.1.5\nStarted with image 0, now using 0\n", (machine, r.out)
        whole(d, 0)
        r = rom({rom_id: d}, f"ORSWITCH {rom_id} 1", own=own, machine=machine, language=11)
        assert r.out.startswith("Switched 1"), (machine, rom_id, r.out)
        assert r.types == [0 if i == rom_id else 0x82 for i in range(16)], r.types
        assert r.sel == (own, own) and not r.stray, (r.sel, r.stray)
        whole(d, 1)
        assert rom({rom_id: d}, "ORRECOVER", own=own, machine=machine, language=11).out.startswith("Recovered")
        whole(d, 0)


def test_machine_own_socket():
    for machine, rom_id in PLACES:
        d = Device([ROM, image(1)])
        r = rom({rom_id: d}, "ORSWITCH 1", own=rom_id, machine=machine, language=11)
        assert (r.end, r.out.split("\n")[0]) == ("returned", "Leaving command image"), (r.end, r.out)
        whole(d, 1)


def test_16k_image_in_32k_socket():
    d, e = pair(), pair()
    s = {4: d, 5: d, 9: e}
    out = rom(s, "ORSCAN B", machine="B16").out
    assert out.count("ROM ID") == 2 and "ROM ID 4 " in out and "ROM ID 9 " in out, out
    assert rom(s, "ORSWITCH 1", machine="B16").end == "error A8: Need ROM ID"
    r = rom(s, "ORSWITCH 5 1", machine="B16")
    assert r.types == [0 if i in (4, 5) else 0x82 for i in range(16)], r.types
    whole(d, 1)
    whole(e, 0)


def test_32k_image_in_32k_socket():
    for machine in ("B16", "Electron"):
        for served in (None, 255):
            for rom_id in ("", " 6", " 7"):
                d = Device([wide(0), wide(1)], served=served)
                r = rom({6: d, 7: d}, "ORSCAN" + rom_id, machine=machine)
                assert r.out.count("ROM ID") == 1 and "Image 1" in r.out, r.out
                assert bytes(d.image) == d.images[0], "scan changed the image"
        d = Device([wide(0), wide(1)])
        r = rom({6: d, 7: d}, "ORSWITCH 6 1", machine=machine)
        assert r.types == [0 if i in (6, 7) else 0x82 for i in range(16)], r.types
        whole(d, 1)


def test_32k_image_in_16k_socket():
    """Only the upper half shows, and the ROM ID below may be another chip."""
    for machine, rom_id, own in (("B", 2, 1), ("B", 0, 1), ("B16", 8, 14), ("Electron", 0, 14)):
        d = Device([wide(0), wide(1)])
        r = rom({rom_id: d}, "ORSWITCH 1", own=own, machine=machine)
        assert r.out.startswith("Switched 1"), (machine, rom_id, r.end)
        whole(d, 1)
    d, e = Device([wide(0), wide(1)]), Device([wide(3), wide(4)])
    out = rom({8: d, 9: e}, "ORSCAN B", own=14, machine="B16").out
    assert "ROM ID 8 " in out and "ROM ID 9 " in out, out
    whole(d, 0)
    whole(e, 0)


def test_wait_gives_mos_the_new_type():
    """A Master does not look for ROMs again on a plain reset."""
    new = bytearray(image(1))
    new[6:8] = 0xC2, 0x20
    new[0x20:0x24] = b"\0(C)"
    for img, kind in ((new, 0xC2), (image(1), 0)):
        d = Device([image(0), img])
        r = rom({12: d}, "ORSWITCH 12 1", machine="B16", language=12)
        assert r.end == "waits" and r.types[12] == kind, (r.end, r.types)


def test_disc_on_other_machines():
    for machine in ("B16", "Electron"):
        for rom_id in (0, 7, 13):
            d = pair()
            r = disc({rom_id: d}, "ORSWITC", f" {rom_id} 1", machine=machine)
            assert r.out.startswith("Switched 1") and not r.stray, (r.end, r.out)
            whole(d, 1)


# --- recover ----------------------------------------------------------------
def test_recover():
    for aram in (0, 1):
        d = pair(served=1, aram=aram)
        r = rom({2: d}, "ORRECOVER 2")
        assert r.out == "Recovered, press CTRL-BREAK\n", r.out
        whole(d, 0)


def test_recover_own_socket():
    d = Device([image(0), ROM], served=1)
    r = rom({2: d}, "ORRECOVER", own=2)
    assert (r.end, r.out) == ("returned", "Recovered, press CTRL-BREAK\n"), (r.end, r.out)
    whole(d, 0)


def test_recover_same_image():
    d = Device([ROM, image(1)])
    r = rom({2: d}, "ORRECOVER 2", own=2, language=2)
    assert (r.end, r.out) == ("returned", "Recovered\n"), (r.end, r.out)
    assert set(r.types) == {0x82}
    whole(d, 0)


def test_recover_stuck_session():
    """Device left in command-response mode with its header dirty."""
    d = pair()
    d.active, d.comp, d.ok = True, 0xBB, 0xCC
    d.image[0x100:0x108] = b"\1\2\3\4\xbb\xcc\0\0"
    assert rom({2: d}, "ORRECOVER 2").out == "Recovered\n"
    whole(d, 0)


def test_recover_unknown_boot():
    d = pair(boot=255, served=255)
    assert rom({2: d}, "ORRECOVER 2").out == "Boot image unknown\n"
    assert bytes(d.image) == d.images[0]


# --- living with other ROMs --------------------------------------------------
def test_foreign_commands_untouched():
    for line in ("TYPE README", "OTHER", "ORSCANX", "ORSWIT 1", "O", ""):
        r = run({1: ROM}, line, rom=1)
        assert (r.end, r.a, r.x, r.y) == ("returned", 4, 1, 0), (line, r.end, r.a, r.x, r.y)
        assert all(0xA8 <= i <= 0xAF or 0x100 <= i < 0x200 for i in r.dirty), (line, r.dirty)


def test_no_workspace():
    assert run({1: ROM}, "OTHER", rom=1, ws=0).a == 4
    r = run({1: ROM}, "ORSCAN", rom=1, ws=0)
    assert r.end == "error A5: No workspace: press BREAK", r.end


def test_help():
    r = run({1: ROM}, "", rom=1, a=9)
    assert (r.a, r.x, r.y) == (9, 1, 0) and r.out == "\nOneROM 0.8.0\n  ONEROM\n"
    r = run({1: ROM}, "onerom", rom=1, a=9)
    assert r.out == ("\nOneROM 0.8.0\n  ORSCAN (<V/B>) (<ROM ID>)\n  ORSWITCH <ROM ID> <n>\n"
                     "  ORRECOVER <ROM ID>\n"), r.out
    assert run({1: ROM}, "DFS", rom=1, a=9).out == ""


def test_names():
    """Capitals or not, but only the whole name."""
    d = pair()
    assert rom({2: d}, "orSwitch 2 1").out == "Switched 1, press CTRL-BREAK\n"
    assert rom({2: d}, "  ORRECOVER").out == "Recovered, press CTRL-BREAK\n"
    whole(d, 0)
    for line in ("ORSWITC 2 1", "ORSWITCHX 2 1", "ORSWITCH. 1", "ORRECOVE", "ORRECOVERS", "ORSC.", "OR", "ORSCA",
                 "ORLOAD 2 1 X", "ORROMS"):
        r = run({1: ROM, 2: d}, line, rom=1)
        assert r.a == 4 and not r.out, line


def test_every_workspace_page():
    """The RAM code is moved correctly wherever the MOS puts it."""
    for ws in (0x0E, 0x19, 0x1D, 0x3F, 0x40, 0x41, 0x42, 0x55, 0x7A):
        d = pair()
        assert rom({2: d}, "ORSWITCH 2 1", ws=ws).out.startswith("Switched 1"), hex(ws)
        whole(d, 1)


def test_mmfs_claims_type():
    if not MMFS:
        return "skipped: give --mmfs MMFS.rom"
    r = run({1: ROM}, "TYPE README", rom=1)
    assert r.a == 4 and not r.zp
    # A real filing system needs a real MOS; here just check it takes *TYPE.
    try:
        r = run({1: MMFS}, "TYPE README", rom=1, limit=200000)
    except AssertionError as e:
        assert "OSBYTE" in str(e)        # it recognised the command and went on
    else:
        assert r.a != 4 or r.end != "returned", "MMFS did not claim *TYPE"


# --- disc programs --------------------------------------------------------
def test_disc_switch():
    d = pair()
    r = disc({2: d}, "ORSWITC", " 2 1")
    assert (r.end, r.out) == ("returned", "Switched 1, press CTRL-BREAK\n"), (r.end, r.out)
    whole(d, 1)


def test_disc_scan():
    r = disc({2: pair()}, "ORSCAN", "B 2")
    assert r.out == "\nORSCAN\n\nROM ID 2 proto 0.1.5\nStarted with image 0, now using 0\n", r.out


def test_disc_recover():
    d = pair(served=1, aram=1)
    assert disc({2: d}, "ORRECOV", "").out == "Recovered, press CTRL-BREAK\n"
    whole(d, 0)


def test_disc_own_filing_system_waits():
    d = Device([DFS, image(1)])
    r = disc({3: d}, "ORSWITC", "3 1", language=0, vectors=[(9, 15)])
    assert r.end == "waits", r.end
    whole(d, 1)


def test_disc_layout():
    assert sorted(DISC) == ["ORRECOV", "ORSCAN", "ORSWITC", "README"], sorted(DISC)
    for name in ("ORSCAN", "ORSWITC", "ORRECOV"):
        blob, load, _ = DISC[name]
        assert load == 0x1F00 and load + len(blob) <= 0x3000, (name, load, len(blob))
    r = disc({2: pair()}, "ORSCAN", "")
    assert all(0x1F00 <= i < 0x3000 for i in r.dirty if i >= 0x300), "wrote outside itself"
    assert disc({2: pair()}, "ORSCAN", "", oshwm=0x2000).end == "error A9: PAGE too high: press BREAK"
    assert disc({2: pair()}, "ORSCAN", "", oshwm=0x1F00).end == "returned"


def test_disc_readme():
    text = DISC["README"][0]
    assert text == (ROOT / "src/asm/README.txt").read_bytes()
    assert b"0.8.0" in text and all(len(x) <= 35 for x in text.split(b"\r\n"))


def main():
    global MMFS
    args = sys.argv[1:]
    if "--mmfs" in args:
        i = args.index("--mmfs")
        MMFS = Path(args[i + 1]).read_bytes().ljust(16384, b"\xff")
        del args[i:i + 2]
    failed = count = 0
    for name, fn in list(globals().items()):
        if not name.startswith("test_") or (args and name[5:] not in args and name not in args):
            continue
        count += 1
        try:
            note = fn()
            print("ok  ", name[5:], note or "")
        except AssertionError as e:
            failed += 1
            print("FAIL", name[5:], e)
    print(f"{count - failed} of {count} passed")
    return 1 if failed or not count else 0


if __name__ == "__main__":
    sys.exit(main())
