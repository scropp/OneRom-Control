#!/usr/bin/env python3
"""Regression: OneROM must not dirty private WS on *TYPE; MMFS still claims.

Hardware (OS 1.20, MMFS 1.60 @13, OneROM @14/15): *TYPE README failed with
Bad command + Bad program when 0.7.18 wrote WS/ZP before rejecting TYPE.
"""
from __future__ import annotations

import sys
from pathlib import Path

from py65.devices.mpu6502 import MPU

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
ONEROM = ROOT / "onerom.rom"
MMFS_CANDIDATES = [
    Path(r"C:\Users\steph\Downloads\mmfs_1_60_20251201_1642\MMFS\U\MMFS.rom"),
    Path(r"C:\Users\steph\Downloads\mmfs_1_60_20251201_1642\MMFS\1\MMFS.rom"),
]
HALT = 0xFEFE
CLAIM_PAT = bytes([0xBA, 0xA9, 0x00, 0x9D, 0x07, 0x01])  # TSX LDA#0 STA &0107,X


def find_mmfs() -> Path:
    for p in MMFS_CANDIDATES:
        if p.is_file():
            return p
    raise SystemExit("MMFS 1.60 ROM not found under Downloads")


def push16(mem, mpu, addr: int) -> None:
    addr = (addr - 1) & 0xFFFF
    mem[0x0100 + mpu.sp] = (addr >> 8) & 0xFF
    mpu.sp = (mpu.sp - 1) & 0xFF
    mem[0x0100 + mpu.sp] = addr & 0xFF
    mpu.sp = (mpu.sp - 1) & 0xFF


def pop16(mem, mpu) -> int:
    mpu.sp = (mpu.sp + 1) & 0xFF
    lo = mem[0x0100 + mpu.sp]
    mpu.sp = (mpu.sp + 1) & 0xFF
    hi = mem[0x0100 + mpu.sp]
    return (lo | (hi << 8)) + 1


def call_svc(mem, mpu, blob: bytes, slot: int, a: int, y: int, page: int):
    for i, v in enumerate(blob):
        mem[0x8000 + i] = v
    mem[0xF4] = slot
    mpu.sp = 0xFF
    push16(mem, mpu, HALT)
    mpu.a, mpu.x, mpu.y = a, slot, y
    mpu.pc = mem[0x8004] | (mem[0x8005] << 8)
    hit_claim = False
    steps = 0
    while steps < 200000:
        pc = mpu.pc
        if pc == HALT:
            break
        if bytes(mem[pc : pc + 6]) == CLAIM_PAT:
            hit_claim = True
        if pc in (0xFFEE, 0xFFE3, 0xFFE7):
            mpu.pc = pop16(mem, mpu)
            continue
        if pc == 0xFFF4:
            if mpu.a == 0x83:
                mpu.x, mpu.y = 0, page
            elif mpu.a == 0x84:
                mpu.x, mpu.y = 0, 0x7C
            mpu.pc = pop16(mem, mpu)
            continue
        if pc == 0xFFC2:
            ptr = mem[0xF2] | (mem[0xF3] << 8)
            while mem[ptr + mpu.y] == 32:
                mpu.y = (mpu.y + 1) & 0xFF
            ch = mem[ptr + mpu.y]
            mpu.a = ch
            mpu.p = (mpu.p & 0xFC) | (0x02 if ch == 13 else 0)
            mpu.pc = pop16(mem, mpu)
            continue
        if pc == 0xFFC5:
            ptr = mem[0xF2] | (mem[0xF3] << 8)
            ch = mem[ptr + mpu.y]
            mpu.y = (mpu.y + 1) & 0xFF
            mpu.a = ch
            mpu.p = (mpu.p & 0xFC) | (0x02 if ch == 13 else 0)
            mpu.pc = pop16(mem, mpu)
            continue
        if mem[pc] == 0x00:
            break
        mpu.step()
        steps += 1
    return mpu.a & 0xFF, mpu.y & 0xFF, hit_claim, steps


def test_type_no_ws_dirty(slot: int = 15) -> None:
    rom = ONEROM.read_bytes()
    assert len(rom) == 16384
    assert rom[0:3] == b"\x00\x00\x00"
    assert b"0.7.26" in rom[:40]

    mpu = MPU()
    mem = mpu.memory
    for i, v in enumerate(rom):
        mem[0x8000 + i] = v
    mem[0x0DF0 + slot] = 0x17
    ws = 0x1700
    before = bytes(mem[ws : ws + 0x100])
    for i, c in enumerate(b"TYPE README\r"):
        mem[0x0100 + i] = c
    mem[0xF2], mem[0xF3], mem[0xF4] = 0x00, 0x01, slot
    mem[HALT] = 0xEA

    a, y, _, steps = call_svc(mem, mpu, rom, slot, 4, 0, 0x21)
    after = bytes(mem[ws : ws + 0x100])
    assert a == 4 and y == 0, (a, y)
    assert before == after, "private WS must be untouched for *TYPE"
    assert steps < 40, steps
    print(f"PASS: OneROM@{slot} *TYPE early-out steps={steps} WS clean")


def test_mmfs_claims_after_onerom() -> None:
    mmfs_path = find_mmfs()
    onerom = ONEROM.read_bytes()
    mmfs = mmfs_path.read_bytes()
    mpu = MPU()
    mem = mpu.memory
    mem[0x0DF0 + 15] = 0x17
    mem[0x0DF0 + 13] = 0x1F | 0x40
    for i, c in enumerate(b"TYPE README\r"):
        mem[0x0100 + i] = c
    mem[0xF2], mem[0xF3] = 0x00, 0x01
    mem[HALT] = 0xEA

    a, y, _, _ = call_svc(mem, mpu, onerom, 15, 4, 0, 0x21)
    assert a == 4 and y == 0
    a2, y2, hit_claim, steps = call_svc(mem, mpu, mmfs, 13, a, y, 0x21)
    assert hit_claim, (a2, y2, steps, mmfs_path.name)
    print(f"PASS: MMFS claims TYPE after OneROM ({mmfs_path.parent.name})")


def test_orscan_still_arms_ws() -> None:
    """Sanity: our own commands still use workspace (first char O)."""
    rom = ONEROM.read_bytes()
    mpu = MPU()
    mem = mpu.memory
    for i, v in enumerate(rom):
        mem[0x8000 + i] = v
    mem[0x0DF0 + 15] = 0x17
    for i in range(0x800):
        mem[0x1700 + i] = 0
    before = bytes(mem[0x1740:0x1750])
    for i, c in enumerate(b"ORSCAN\r"):
        mem[0x0100 + i] = c
    mem[0xF2], mem[0xF3], mem[0xF4] = 0x00, 0x01, 15
    mem[HALT] = 0xEA
    # Run briefly — will try device I/O; only need to see WS writes start
    push16(mem, mpu, HALT)
    mpu.a, mpu.x, mpu.y = 4, 15, 0
    mpu.pc = mem[0x8004] | (mem[0x8005] << 8)
    for _ in range(500):
        if mpu.pc == HALT:
            break
        if mem[mpu.pc] == 0:
            break
        if mpu.pc in (0xFFEE, 0xFFE3, 0xFFE7, 0xFFF4):
            mpu.pc = pop16(mem, mpu)
            continue
        mpu.step()
    after = bytes(mem[0x1740:0x1750])
    assert before != after, "ORSCAN should arm workspace"
    print("PASS: ORSCAN still arms private WS")


def main() -> int:
    assert ONEROM.is_file(), ONEROM
    test_type_no_ws_dirty(15)
    test_type_no_ws_dirty(14)
    test_mmfs_claims_after_onerom()
    test_orscan_still_arms_ws()
    print("PASS: test_mmfs_type 0.7.26")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
