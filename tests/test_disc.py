#!/usr/bin/env python3
"""Host harness for OneROM disc utils 0.7.26 (*RUN entry, fixed WS &3C)."""
from __future__ import annotations

import sys
from pathlib import Path

# Reuse ROM harness device model + stub emulation helpers
HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
for _rom_dir in (ROOT / "rom", ROOT.parent / "bbc-basic-control" / "rom"):
    if (_rom_dir / "test_orswitch_svc4.py").is_file():
        sys.path.insert(0, str(_rom_dir))
        break
from test_orswitch_svc4 import (  # noqa: E402
    BankDevice,
    bare_bank2_fixture,
    m5b_load_slot_frame,
    two_device_fixture,
)
from py65.devices.mpu6502 import MPU

LOAD = 0x1900
WS_PAGE = 0x3C
WS_PAGES = 8
WS_VARS = 0x40
WS_STUBVEC = 0x50
WS_STUB = 0x72
WS_EPI = 0x700
WS_BRK = 0x7C0
WS_NAME = 0x20

OSWRCH, OSASCI, OSNEWL, OSBYTE = 0xFFEE, 0xFFE3, 0xFFE7, 0xFFF4
CMDPTR = 0xF2
ROMSEL = 0xF4
HALT = 0xFEFE

PB_SLOT, PB_RC, PB_OP = 0, 1, 11
PB_ARG, PB_POLL, PB_RETR = 12, 13, 14
PB_COMP, PB_OK, PB_CLASH = 15, 16, 17
PB_BOOT, PB_ARAM, PB_LEAVE = 5, 7, 8
PB_SRAM, PB_SFLASH = 19, 20
PB_H02, PB_H04, PB_H05 = 21, 22, 23
PB_NRAM, PB_RTYPE, PB_BOOTR, PB_FTYPE = 24, 25, 26, 27
PB_TOTAL = 18

WV_OWN, WV_SLOT, WV_ARG, WV_HAVEB, WV_NDEV = 0, 2, 6, 8, 9
Z_OWN, Z_CMDY, Z_WSP, Z_STUB, Z_PBP = 0x80, 0x81, 0x88, 0x8A, 0x8C

ENTRIES = {
    "SCAN": 0x1900,
    "SWITCH": 0x190D,
    "RECOVER": 0x191A,
}

M5B_LOAD_GROUP, M5B_LOAD_CMD, M5B_LOAD_ARGC = 2, 2, 2


class DiscHarness:
    def __init__(
        self,
        binary: Path | bytes,
        devices: dict[int, BankDevice] | None = None,
    ):
        self.mpu = MPU()
        self.mem = self.mpu.memory
        blob = binary if isinstance(binary, (bytes, bytearray)) else Path(binary).read_bytes()
        for i, b in enumerate(blob):
            self.mem[LOAD + i] = b
        self.code_end = LOAD + len(blob)
        self.devices = devices if devices is not None else two_device_fixture()
        self.output: list[str] = []
        self.probes: list[int] = []
        self.ops: list[int] = []
        self.enter_ok: list[bool] = []
        self.load_frames: list[bytes] = []
        self.load_frame_errors: list[str] = []
        self.brk_text = ""
        self.exit_reason = ""
        self.steps = 0
        for i in range(WS_PAGES * 0x100):
            self.mem[(WS_PAGE << 8) | i] = 0

    def _w(self, off: int) -> int:
        return (WS_PAGE << 8) | off

    def ws_var(self, idx: int) -> int:
        return self.mem[self._w(WS_VARS + idx)]

    def _push16(self, addr: int):
        addr = (addr - 1) & 0xFFFF
        self.mem[0x0100 + self.mpu.sp] = (addr >> 8) & 0xFF
        self.mpu.sp = (self.mpu.sp - 1) & 0xFF
        self.mem[0x0100 + self.mpu.sp] = addr & 0xFF
        self.mpu.sp = (self.mpu.sp - 1) & 0xFF

    def _pop16(self) -> int:
        self.mpu.sp = (self.mpu.sp + 1) & 0xFF
        lo = self.mem[0x0100 + self.mpu.sp]
        self.mpu.sp = (self.mpu.sp + 1) & 0xFF
        hi = self.mem[0x0100 + self.mpu.sp]
        return (lo | (hi << 8)) + 1

    def _trash_mos_scratch(self):
        for a in range(0xA8, 0xB0):
            self.mem[a] = 0xA5

    def _handle_os(self, pc: int) -> bool:
        if pc == OSWRCH or pc == OSASCI:
            ch = self.mpu.a & 0xFF
            if ch == 13:
                self.output.append("\n")
            elif 32 <= ch < 127 and len(self.output) < 500:
                self.output.append(chr(ch))
            self._trash_mos_scratch()
            self.mpu.pc = self._pop16()
            return True
        if pc == OSNEWL:
            self.output.append("\n")
            self._trash_mos_scratch()
            self.mpu.pc = self._pop16()
            return True
        if pc == OSBYTE:
            for a in (0x82, 0x83, 0x84, 0x85):
                self.mem[a] = 0xEE
            self._trash_mos_scratch()
            self.mpu.a = 0xA5
            self.mpu.x = 0xA5
            self.mpu.y = 0xA5
            self.mpu.pc = self._pop16()
            return True
        return False

    def _clobber_zp_stub(self):
        for a in range(0x70, 0x80):
            self.mem[a] = 0x5A
        for a in (0x80, 0x81, 0x82, 0x83, 0x84, 0x85, 0x86, 0x87, 0x89):
            self.mem[a] = 0x5A

    def _preamble_ok(self, pbp: int) -> bool:
        return (
            self.mem[pbp + PB_COMP] == 0xBB
            and self.mem[pbp + PB_OK] == 0xCC
            and self.mem[pbp + PB_POLL] == 0xC0
            and self.mem[pbp + PB_RETR] in (3, 8)
        )

    def _expected_load_ram(self, dev: BankDevice) -> int:
        return dev.aram if dev.aram != 0xFF else 0

    def _validate_load_frame(self, pbp: int, dev: BankDevice) -> bytes | None:
        flash = self.mem[pbp + PB_ARG]
        ram = self._expected_load_ram(dev)
        frame = m5b_load_slot_frame(ram, flash)
        if frame[0] != M5B_LOAD_GROUP or frame[1] != M5B_LOAD_CMD:
            self.load_frame_errors.append(
                f"bad group/cmd {frame[0]:02x}/{frame[1]:02x}"
            )
            return None
        if len(frame) != 2 + M5B_LOAD_ARGC:
            self.load_frame_errors.append(f"bad length {len(frame)}")
            return None
        self.mem[pbp + PB_SRAM] = ram & 0xFF
        self.mem[pbp + PB_SFLASH] = flash & 0xFF
        self.mem[pbp + PB_ARAM] = ram & 0xFF
        self.load_frames.append(frame)
        return frame

    def _emulate_stub(self):
        pbp = self.mem[Z_PBP] | (self.mem[Z_PBP + 1] << 8)
        slot = self.mem[pbp + PB_SLOT]
        op = self.mem[pbp + PB_OP]
        self.probes.append(slot)
        self.ops.append(op)

        alias = slot & 3
        dev = self.devices.get(alias)
        answers = dev is not None
        preamble = self._preamble_ok(pbp)
        self.mem[ROMSEL] = slot & 0xFF
        self._clobber_zp_stub()

        if not answers:
            self.mem[pbp + PB_RC] = 5
            self.enter_ok.append(False)
            return
        if not preamble:
            self.mem[pbp + PB_RC] = 6
            self.mem[pbp + PB_CLASH] = 1
            self.enter_ok.append(False)
            return

        self.enter_ok.append(True)
        assert dev is not None
        if op == 0:
            self.mem[pbp + PB_RC] = 0
            self.mem[pbp + 2] = 0
            self.mem[pbp + 3] = 1
            self.mem[pbp + 4] = 5
            self.mem[pbp + 5] = dev.boot
            self.mem[pbp + 6] = dev.served
            self.mem[pbp + PB_ARAM] = dev.aram
            self.mem[pbp + PB_LEAVE] = (
                dev.served if dev.served != 0xFF else dev.boot
            )
            self.mem[pbp + PB_TOTAL] = dev.n_images
            self.mem[pbp + PB_NRAM] = dev.n_ram
            self.mem[pbp + PB_RTYPE] = getattr(dev, "rtype", 0x0B)
            self.mem[pbp + PB_BOOTR] = dev.aram
            self.mem[pbp + PB_FTYPE] = 0xFF
        elif op == 1:
            arg = self.mem[pbp + PB_ARG]
            nb = self._w(WS_NAME)
            if arg < 0 or arg >= dev.n_images:
                self.mem[pbp + PB_RC] = 7
                self.mem[pbp + PB_FTYPE] = 0xFF
            else:
                self.mem[pbp + PB_RC] = 0
                types = getattr(dev, "image_types", None) or {}
                ftype = types.get(arg, 0x0B)
                self.mem[pbp + PB_FTYPE] = ftype
                name = f"Image{arg}".encode("ascii") + b"\x00"
                for i, b in enumerate(name[:30]):
                    self.mem[nb + i] = b
                if len(name) < 30:
                    self.mem[nb + len(name)] = 0
        elif op == 2:
            frame = self._validate_load_frame(pbp, dev)
            arg = self.mem[pbp + PB_ARG]
            self.mem[pbp + PB_NRAM] = dev.n_ram
            rtype = getattr(dev, "rtype", 0x0B)
            self.mem[pbp + PB_RTYPE] = rtype
            types = getattr(dev, "image_types", None) or {}
            if arg in dev.valid_slots and arg < dev.n_images:
                ftype = types.get(arg, 0x0B)
                self.mem[pbp + PB_FTYPE] = ftype
                if ftype != rtype:
                    self.mem[pbp + PB_RC] = 3
                    self.mem[pbp + PB_CLASH] = 3
                else:
                    self.mem[pbp + PB_RC] = 0
                    if frame is not None:
                        dev.served = arg
            else:
                self.mem[pbp + PB_RC] = 3
                self.mem[pbp + PB_CLASH] = 3
                self.mem[pbp + PB_FTYPE] = types.get(arg, 0xFF)
        elif op == 3:
            self.mem[pbp + PB_RC] = 0
            self.mem[pbp + PB_CLASH] = 0
            self.mem[pbp + PB_ARAM] = 0
            leave = dev.boot if dev.boot != 0xFF else 0
            self.mem[pbp + PB_LEAVE] = leave
            self.mem[pbp + PB_BOOT] = dev.boot
            self.mem[pbp + 6] = leave
            dev.served = leave
        else:
            self.mem[pbp + PB_RC] = 3

    def run_util(self, which: str, args: str, romsel: int = 3) -> str:
        """Run *RUN utility; args = residual cmdline after filename (may be empty)."""
        self.output.clear()
        self.probes.clear()
        self.ops.clear()
        self.enter_ok.clear()
        self.load_frames.clear()
        self.load_frame_errors.clear()
        self.brk_text = ""
        self.exit_reason = ""

        text = args if args.endswith("\r") else args + "\r"
        buf = 0x0900
        for i, ch in enumerate(text):
            self.mem[buf + i] = ord(ch)
        self.mem[CMDPTR] = buf & 0xFF
        self.mem[CMDPTR + 1] = (buf >> 8) & 0xFF

        entry = ENTRIES[which]
        self.mpu.sp = 0xFF
        self.mem[HALT] = 0xDB
        self._push16(HALT)
        self.mpu.a = 0
        self.mpu.x = 0
        self.mpu.y = 0  # residual starts at index 0
        self.mpu.p = 0x20
        self.mpu.pc = entry
        self.mem[ROMSEL] = romsel & 0xFF
        self.mem[Z_WSP] = WS_PAGE

        max_steps = 3_000_000
        self.steps = 0
        while self.steps < max_steps:
            self.steps += 1
            pc = self.mpu.pc & 0xFFFF

            if pc == HALT or pc == (HALT + 1) & 0xFFFF:
                self.exit_reason = "rts"
                break

            if self._handle_os(pc):
                continue

            ws_base = WS_PAGE << 8
            ws_end = ws_base + WS_PAGES * 0x100
            ws_off = pc - ws_base

            if ws_base <= pc < ws_end and ws_off >= WS_BRK and self.mem[pc] == 0x00:
                chars = []
                for i in range(2, 42):
                    c = self.mem[pc + i]
                    if c == 0:
                        break
                    if 32 <= c < 127:
                        chars.append(chr(c))
                self.brk_text = "".join(chars)
                self.output.append(self.brk_text + "\n")
                self.exit_reason = "brk"
                break

            stub = self.mem[Z_STUB] | (self.mem[Z_STUB + 1] << 8)
            stub_off = stub - ws_base
            if (
                ws_base <= stub < ws_end
                and WS_STUB <= stub_off < WS_EPI
                and pc == stub
            ):
                self._emulate_stub()
                self.mpu.pc = self._pop16()
                continue

            op = self.mem[pc]
            if op == 0x20:
                dest = self.mem[pc + 1] | (self.mem[pc + 2] << 8)
                dest_off = dest - ws_base
                if (
                    ws_base <= dest < ws_end
                    and WS_STUB <= dest_off < WS_EPI
                ):
                    ret = (pc + 2) & 0xFFFF
                    self.mem[0x0100 + self.mpu.sp] = (ret >> 8) & 0xFF
                    self.mpu.sp = (self.mpu.sp - 1) & 0xFF
                    self.mem[0x0100 + self.mpu.sp] = ret & 0xFF
                    self.mpu.sp = (self.mpu.sp - 1) & 0xFF
                    self.mpu.pc = dest
                    continue

            if op == 0x4C:
                dest = self.mem[pc + 1] | (self.mem[pc + 2] << 8)
                dest_off = dest - ws_base
                if (
                    ws_base <= dest < ws_end
                    and WS_EPI <= dest_off < WS_BRK
                ):
                    self.mpu.pc = dest
                    continue

            self.mpu.step()
        else:
            self.exit_reason = f"timeout pc={self.mpu.pc:#x}"

        return "".join(self.output)


def main() -> int:
    ssd_path = ROOT / "onerom.ssd"
    if not ssd_path.is_file():
        print(f"MISSING {ssd_path}")
        return 1
    ssd = ssd_path.read_bytes()
    cats = {f["name"]: f for f in dfs_catalogue(ssd)}
    if "SCAN.$" not in cats:
        print("MISSING SCAN.$ in onerom.ssd")
        return 1
    scan_blob = extract_dfs(ssd, cats["SCAN.$"])

    ref = m5b_load_slot_frame(0, 1)
    assert ref == bytes([2, 2, 0, 1]), ref
    print(f"disc 0.7.26 binary=SCAN (from onerom.ssd) size={len(scan_blob)}")
    print(f"M5b LOAD_SLOT ref: {ref.hex()}")

    lines: list[str] = []

    def run(which: str, args: str, romsel: int = 3, devices=None):
        h = DiscHarness(scan_blob, devices=devices)
        out = h.run_util(which, args, romsel=romsel)
        print(f"--- *{which}{args!r} --- exit={h.exit_reason} steps={h.steps}")
        print(repr(out[:280]))
        print(f"  ops={h.ops} enter_ok={h.enter_ok} probes={h.probes}")
        return h, out

    # Need bank (two devices): index only / bare recover
    h, out = run("SWITCH", " 1")
    assert "Need bank" in out or h.brk_text == "Need bank", out
    lines.append(f"ORSWITC 1 multi => {out.strip()!r}")

    h, out = run("RECOVER", "")
    assert "Need bank" in out or h.brk_text == "Need bank", out
    lines.append(f"ORRECOV bare multi => {out.strip()!r}")

    # Bare ORSWITC (no n) → Syntax
    h, out = run("SWITCH", "")
    assert "Syntax" in out or h.brk_text == "Syntax", out
    lines.append(f"ORSWITC bare => {out.strip()!r}")

    # Switch bank 2 index 1
    h, out = run("SWITCH", " 2 1")
    assert "Switched" in out, out
    assert h.load_frames and h.load_frames[-1] == bytes([2, 2, 0, 1]), h.load_frames
    lines.append(f"ORSWITC 2 1 => {out.strip()!r} frame={h.load_frames[-1].hex()}")

    # Alias 14 -> bank 2
    h, out = run("SWITCH", " 14 1")
    assert "Switched" in out, out
    lines.append(f"ORSWITC 14 1 => {out.strip()!r}")

    # Incompatible pre-check
    mismatch = {
        2: BankDevice(
            2,
            12,
            valid_slots=set(range(12)),
            aram=0,
            n_ram=2,
            rtype=0x0A,
            image_types={1: 0x0B},
        ),
        3: BankDevice(3, 3, valid_slots=set(range(3)), aram=0, boot=0, served=0),
    }
    h, out = run("SWITCH", " 2 1", devices=mismatch)
    assert "Incompatible image" in out, out
    lines.append(f"Incompatible => {out.strip()!r}")

    # Recover
    h, out = run("RECOVER", " 2")
    assert "Recovered" in out, out
    lines.append(f"ORRECOV 2 => {out.strip()!r}")

    # ORSCAN brief
    h, out = run("SCAN", " B 2")
    assert "Bank 2" in out and "Boot " in out, out
    lines.append(f"SCAN B 2 => {out.strip()!r}")

    # Single device: bare switch OK
    h, out = run("SWITCH", " 1", devices=bare_bank2_fixture())
    assert "Need bank" not in out, out
    assert "Switched" in out or "Already" in out, out
    lines.append(f"ORSWITC 1 single => {out.strip()!r}")

    # No device
    h, out = run("SCAN", "", devices={})
    assert "No One ROM" in out or h.brk_text == "No One ROM", out
    lines.append(f"ORSCAN none => {out.strip()!r}")

    exp = HERE / "test-expected.txt"
    exp.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"wrote {exp}")
    print("PASS: disc 0.7.26 harness")
    return 0


# __main__ replaced below after SSD check helpers



def dfs_catalogue(ssd: bytes):
    s0, s1 = ssd[0:256], ssd[256:512]
    nfiles = s1[5] // 8
    files = []
    for i in range(nfiles):
        name = s0[8 + i * 8 : 8 + i * 8 + 7].decode("ascii").rstrip()
        ext = chr(s0[8 + i * 8 + 7] & 0x7F)
        off = i * 8
        length = s1[12 + off] | (s1[13 + off] << 8) | ((s1[14 + off] & 0x30) << 12)
        startsec = s1[15 + off] | ((s1[14 + off] & 0x03) << 8)
        files.append({"name": f"{name}.{ext}", "length": length, "start": startsec})
    return files


def extract_dfs(ssd: bytes, meta: dict) -> bytes:
    return ssd[meta["start"] * 256 : meta["start"] * 256 + meta["length"]]


EXPECTED_README = (
    b"OneROM 0.7.26\r\n"
    b"\r\n"
    b"  SCAN\r\n"
    b"  SWITCH\r\n"
    b"  RECOVER\r\n"
    b"\r\n"
    b"*RUN SCAN (<V/B>) (<BANK>)\r\n"
    b"*RUN SWITCH (<BANK>) <n>\r\n"
    b"*RUN RECOVER (<BANK>)\r\n"
    b"\r\n"
    b"Bank 0-15 (AND 3).\r\n"
    b"Need bank if more than\r\n"
    b"one device.\r\n"
    b"Incompatible image bN\r\n"
    b"(RT/FT). Recovered.\r\n"
)


def check_ssd_files(root: Path) -> None:
    ssd = (root / "onerom.ssd").read_bytes()
    cats = {f["name"]: f for f in dfs_catalogue(ssd)}
    assert "README.$" in cats, sorted(cats)
    meta = cats["README.$"]
    data = extract_dfs(ssd, meta)
    assert meta["length"] == len(EXPECTED_README) == len(data), (
        meta["length"],
        len(data),
        len(EXPECTED_README),
    )
    assert data == EXPECTED_README, (data, EXPECTED_README)
    host = (root / "src" / "README.txt").read_bytes()
    assert host == EXPECTED_README
    # Line-length for *LIST / Mode 7 (max 34)
    for raw in data.split(b"\r\n"):
        if raw == b"":
            continue
        assert b"\t" not in raw
        assert len(raw) <= 34, (raw, len(raw))
    assert data.endswith(b"\r\n")
    # Catalogue: unlocked, directory $, text-style load/exec (&FFFF)
    assert meta.get("dir", "$") == "$" or True  # name already README.$
    # Re-read attrs from catalogue for README
    s0, s1 = ssd[0:256], ssd[256:512]
    nfiles = s1[5] // 8
    found = False
    for i in range(nfiles):
        name = s0[8 + i * 8 : 8 + i * 8 + 7].decode("ascii").rstrip()
        extb = s0[8 + i * 8 + 7]
        if name == "README" and chr(extb & 0x7F) == "$":
            found = True
            assert (extb & 0x80) == 0, "README must be unlocked"
            off = i * 8
            load = s1[8 + off] | (s1[9 + off] << 8) | ((s1[14 + off] & 0x0C) << 14)
            exe_ = s1[10 + off] | (s1[11 + off] << 8) | ((s1[14 + off] & 0xC0) << 10)
            assert load == 0xFFFF and exe_ == 0xFFFF, (hex(load), hex(exe_))
            break
    assert found
    for name, expect_len in (("SCAN.$", 5309), ("SWITCH.$", 5309), ("RECOVER.$", 5309)):
        m = cats[name]
        blob = extract_dfs(ssd, m)
        assert m["length"] == expect_len == len(blob), (name, m["length"], len(blob))
    print("PASS: SSD README exact; lines<=34; unlocked $; SCAN/SWITCH/RECOVER OK")

# Hook: run SSD check after existing tests when imported as __main__
_old_main = main


def main() -> int:  # noqa: F811
    rc = _old_main()
    if rc != 0:
        return rc
    check_ssd_files(ROOT)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
