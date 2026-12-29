"""BBC Micro sockets + One ROM model for testing OneROM Control.

The 6502 runs the real ROM or disc program. The One ROM model sees only the
addresses read in its socket, as the hardware does, and follows the
host-control plugin (RBCP 0.1.x). Nothing in the program under test is
stubbed except MOS calls. Needs: pip install py65
"""
from py65.devices.mpu6502 import MPU

HALT = 0xFE00
RESET = 0xFD00          # where (&FFFC) points
TYPES, EXTVEC = 0x2A1, 0xD9F
PAGES = 5               # ws_pages


class Device:
    """images: list of images, all 16K or all 32K. served=None: boot image; 255: not known."""
    ARGC = {(0, 1): 9, (0, 4): 1, (0, 5): 2, (0, 6): 9, (1, 1): 1, (1, 7): 5,
            (2, 0): 5, (2, 1): 1, (2, 2): 2, (2, 3): 2}
    KNOCK = list(b"!RBCP!")

    def __init__(self, images, boot=0, served=None, patch=5, minor=1,
                 types=None, aram=0, refuse=(), name=b"One ROM", lag=400, live=None):
        self.images = [bytes(i) for i in images]
        self.boot, self.patch, self.minor = boot, patch, minor
        self.types = types or [0x0C if len(images[0]) > 16384 else 0x0B] * len(images)
        self.refuse, self.name, self.lag = refuse, name, lag
        first = boot if boot != 255 else 0
        now = first if served in (None, 255) else served
        self.rtype = self.types[now]
        self.ram = {n: bytearray(self.images[first]) for n in range(4)}
        self.aram = aram
        self.ram[aram] = bytearray(live if live is not None else self.images[now])
        self.served = first if served is None else served
        self.active, self.recent, self.buf = False, [], None
        self.page = self.base = 0        # command page, start of the response area - &100
        self.todo, self.log, self.clock = None, [], None

    @property
    def image(self):
        return self.ram[self.aram]

    def read(self, offset):
        if self.todo:
            if self.clock() >= self.todo[0]:
                finish, self.todo = self.todo[1], None
                finish()
        value, low = self.image[offset], offset & 255
        if self.active:
            if offset >> 8 == self.page:
                assert not self.todo, "command sent while one is outstanding"
                self.byte(low)
        elif self.buf is not None:
            self.byte(low)
        else:
            self.recent = (self.recent + [low])[-6:]
            if self.recent == self.KNOCK:
                self.buf, self.recent = [], []
        return value

    def byte(self, value):
        self.buf = (self.buf or []) + [value]
        if len(self.buf) < 2:
            return
        group, cmd, args = self.buf[0], self.buf[1], self.buf[2:]
        if len(args) < self.ARGC.get((group, cmd), 0):
            return
        self.buf = None
        if (group, cmd) == (0xAA, 0xAA):
            self.active = False
        elif self.active or group in (0, 2):
            self.run(group, cmd, args)

    def respond(self, group, cmd, work):
        m, b = self.image, self.base
        m[b + 0x104] = self.comp ^ 255
        m[b + 0x102] = (m[b + 0x102] + 1) & 255
        m[b + 0x100], m[b + 0x101] = group, cmd

        ok = work()

        def finish():
            self.image[b + 0x105] = self.ok if ok else self.ok ^ 255
            if (group, cmd) == (0, 1):
                self.image[b + 0x106:b + 0x108] = b"\0\0"
            self.image[b + 0x104] = self.comp
        self.todo = [self.clock() + self.lag, finish]

    def run(self, group, cmd, a):
        self.log.append((group, cmd, *a))
        key = (group, cmd)
        if key == (0, 1):
            if self.active:
                return self.respond(group, cmd, lambda: False)
            m = self.image
            assert a[0] in (0, 0x40, 0x80, 0xC0) and a[1:5] == [0, 0, a[0] | 1, 0]
            assert a[5] + a[6] * 256 >= 64
            if a[0] * 256 >= len(m):
                return                   # no such page in this image: discarded
            self.page, b = a[0], a[0] * 256
            self.base = b
            self.comp, self.ok = a[7], a[8]
            if a[0] * 256 + 256 + a[5] + a[6] * 256 > len(m):
                # too large: refused, and nothing is opened. Before 0.1.2, discarded
                return self.respond(group, cmd, lambda: False) if self.patch >= 2 else None
            assert a[7] not in (m[b + 0x104], m[b + 0x104] ^ 255), "complete clashes"
            assert a[8] not in (m[b + 0x105], m[b + 0x105] ^ 255), "OK clashes"
            self.active = True
            return self.respond(group, cmd, lambda: True)
        if key == (2, 0):
            def poke():
                self.ram[a[4]][a[1] + a[2] * 256] = a[0]
                self.served = 255
                return True
            return self.respond(group, cmd, poke) if self.active else poke()
        if key == (0, 3):
            self.active = False
            return
        if self.patch >= 2 and key == (0, 5):
            self.load(*a)
            self.active = False
            return
        if self.patch >= 2 and key == (0, 6):
            self.image[self.base + 0x100:self.base + 0x100 + a[8]] = bytes(a[:a[8]])
            self.active = False
            return
        self.respond(group, cmd, lambda: self.query(group, cmd, a))

    def query(self, group, cmd, a):
        if (group, cmd) == (2, 2):
            return self.load(*a)
        if group != 1:
            return False
        n, d = len(self.images), None
        if cmd == 0:
            d = [n]
        elif cmd == 1 and a[0] < n:
            d = [self.types[a[0]]] + list(b"Image %d" % a[0])
            d += [0] * (32 - len(d))
        elif cmd == 3:
            d = [4, self.aram, self.rtype, 0]
        elif cmd == 4:
            d = list(self.name.ljust(24, b"\0"))
        elif cmd == 6:
            d = [0, self.minor, self.patch, 0]
        elif cmd == 7:
            at = a[1] | a[2] << 8 | a[3] << 16
            d = list(self.ram[a[4]][at:at + (a[0] or 256)])
        elif cmd == 8 and self.patch >= 2:
            d = [self.boot, 0, 0, 0]
        elif cmd == 9 and self.patch >= 5:
            d = [self.served, self.aram, 0, 0]
        if d is None:
            return False
        self.image[self.base + 0x108:self.base + 0x108 + len(d)] = bytes(d)
        return True

    def load(self, ram, flash):
        if ram not in self.ram or flash >= len(self.images) or flash in self.refuse:
            return False
        self.ram[ram][:] = self.images[flash]
        if ram == self.aram:
            self.served = flash
        return True


class Memory(list):
    """machine: "B" has four sockets, each showing in four ROM IDs. "B16" has 16
    at &FE30, like a B+, Master or Compact. "Electron" has 16 at &FE05.
    A 32K Device given for both ROM IDs of a pair shows one half in each; given
    for one ROM ID, it shows the upper half (pin 27 high)."""

    def __init__(self, sockets, machine="B"):
        super().__init__([0] * 65536)
        self.sockets, self.sel, self.machine = sockets, 0, machine
        self.stray = []

    def rom_id(self):
        return self.sel & (3 if self.machine == "B" else 15)

    def device(self):
        return self.sockets.get(self.rom_id())

    def __getitem__(self, a):
        if isinstance(a, int) and 0x8000 <= a < 0xC000:
            d = self.device()
            if d is None:
                return 0xFF
            if not isinstance(d, Device):
                return d[a - 0x8000]
            b, half = self.rom_id(), 0
            if len(d.image) == 0x8000 and (b & 1 or self.sockets.get(b ^ 1) is not d):
                half = 0x4000
            return d.read(a - 0x8000 + half)
        return list.__getitem__(self, a)

    def __setitem__(self, a, v):
        if self.machine == "Electron":
            if a == 0xFE05:
                # 8-11 are the keyboard and BASIC: only 8-15 replaces them
                if v & 15 >= 8 or not 8 <= self.sel <= 11:
                    self.sel = v & 15
            elif isinstance(a, int) and a >> 8 == 0xFE:
                self.stray.append(a)
        elif a == 0xFE30:
            self.sel = v
        if isinstance(a, int) and 0x8000 <= a < 0xC000:
            return
        list.__setitem__(self, a, v)


class Result:
    end = out = None


def run(sockets, line, rom=None, disc=None, ws=0x19, a=4, language=3,
        vectors=(), oshwm=0x1F00, limit=8_000_000, machine="B", types={}):
    """Issue a command line. rom = socket of the ROM, or disc = (blob, load, exec)."""
    m, res, out = Memory(sockets, machine), Result(), []
    cpu = MPU(memory=m)
    for i, c in enumerate(line.encode() + b"\r"):
        m[0x700 + i] = c
    m[0xF2], m[0xF3] = 0, 7
    for i in range(0x70, 0x90):
        m[i] = 0xE0 + i - 0x70
    for i in range(16):
        m[TYPES + i] = types.get(i, 0x82)
    for n, rom_id in vectors:
        m[0x200 + 2 * n], m[0x201 + 2 * n] = 3 * n, 0xFF
        m[EXTVEC + 3 * n + 2] = rom_id
    m[0xFFFC], m[0xFFFD] = RESET & 255, RESET >> 8
    cpu.sp = 0xFD
    m[0x1FE], m[0x1FF] = (HALT - 1) & 255, (HALT - 1) >> 8
    if disc:
        blob, load, entry = disc
        for i, b in enumerate(blob):
            m[load + i] = b
        m[0xF4] = m.sel = 3
        # The program must ask OSARGS for its arguments, not use (&F2),Y
        m[0xF2], m[0xF3] = 0, 0x44
        cpu.pc, cpu.y, guard = entry & 0xFFFF, 0x99, 0x3000
        brk = None
    else:
        m[0xF4] = m.sel = rom
        m[0xDF0 + rom] = ws
        cpu.pc, cpu.a, cpu.x, cpu.y = 0x8003, a, rom, 0
        guard = (ws + PAGES) * 256
    for i in range(256):
        m[guard + i] = 0x5A
    before = list(list.__getitem__(m, slice(0, 0x8000)))
    zp = lambda: [i for i in range(0x70, 0x90) if m[i] != 0xE0 + i - 0x70]
    now = [0]
    for d in sockets.values():
        if isinstance(d, Device):
            d.clock = lambda: now[0]
    raw = lambda a: list.__getitem__(m, a)
    for step in range(limit):
        now[0] = step
        pc = cpu.pc
        if pc == HALT:
            res.end = "returned"
            break
        if pc == RESET:
            res.end = "restarted"
            break
        if raw(pc) == 0xD0 and raw(pc + 1) == 0xFE and not cpu.p & 2 and not 0x8000 <= pc < 0xC000:
            assert cpu.p & 4, "waits with interrupts on"
            res.end = "waits"
            break
        d = m.device()
        in_rom = 0x8000 <= pc < 0xC000
        if isinstance(d, Device) and (d.active or d.buf is not None):
            assert not in_rom, f"code ran from ROM at {pc:04X} during a session"
            assert cpu.p & 4, "interrupts on during a session"
        if pc in (0xFFEE, 0xFFE3, 0xFFE7, 0xFFF4, 0xFFDA):
            if pc == 0xFFDA:
                assert (cpu.a, cpu.y) == (1, 0), "unexpected OSARGS"
                for i, b in enumerate((0, 7, 0xFF, 0xFF)):
                    m[cpu.x + i] = b
            elif pc == 0xFFF4:
                if cpu.a == 0x81:
                    assert (cpu.x, cpu.y) == (0, 255)
                    cpu.x = 1 if machine == "Electron" else 0xFF
                elif cpu.a == 0xFC:
                    cpu.x, cpu.y = language, 0
                elif cpu.a == 0xA8:
                    cpu.x, cpu.y = EXTVEC & 255, EXTVEC >> 8
                elif cpu.a == 0xAA:
                    cpu.x, cpu.y = TYPES & 255, TYPES >> 8
                elif cpu.a == 0x83:
                    cpu.x, cpu.y = oshwm & 255, oshwm >> 8
                else:
                    raise AssertionError(f"unexpected OSBYTE {cpu.a:02X}")
            else:
                out.append("\n" if pc == 0xFFE7 or cpu.a == 13 else chr(cpu.a))
            cpu.sp = (cpu.sp + 2) & 255
            cpu.pc = (m[0x100 + cpu.sp] * 256 + m[0x100 + ((cpu.sp - 1) & 255)] + 1) & 0xFFFF
            continue
        if not in_rom and raw(pc) == 0:
            text, q = "", pc + 2
            while raw(q) and len(text) < 60:
                text += chr(raw(q))
                q += 1
            res.end = f"error {raw(pc + 1):02X}: {text}"
            break
        if in_rom and d is None:
            res.end = f"crashed at {pc:04X}"
            break
        cpu.step()
    else:
        res.end = f"hung at {cpu.pc:04X}"
    res.out, res.a, res.x, res.y, res.sp = "".join(out), cpu.a, cpu.x, cpu.y, cpu.sp
    res.zp, res.steps = zp(), step
    res.sel, res.stray = (raw(0xF4), m.sel), m.stray
    res.types = [m[TYPES + i] for i in range(16)]
    res.guard = all(raw(guard + i) == 0x5A for i in range(256))
    after = list.__getitem__(m, slice(0, 0x8000))
    res.dirty = [i for i in range(0x8000) if after[i] != before[i]]
    return res
