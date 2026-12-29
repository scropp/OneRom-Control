# OneROM Control tool 0.8.0 - BBC Model B, B+, Master, Master Compact and Electron

A small suite of commands to manage OneROM on a BBC Micro, BBC Master or Acorn Electron.

New here? Follow `START HERE - Installation Guide.pdf`, in the folder above this one.

## About

The inspiration for this was a desire to switch between images on OneROM without having to keep opening up the case of the computer or having to drill additional holes. This has been slightly undermined by the fact that I now have a USB cable poking out of the back of the machine so that I can update the OneROM images on the fly!

## Limitations

* There are lots of ways to make a computer lock up spectacularly by getting it to swap rom images on the fly.
* A switch survives a CTRL-BREAK but not a power cycle. That said, if you have your OneROM plugged into USB, the change will happily survive a power cycle of the computer.
* At the moment it is not possible to switch between images of differing sizes. So if you have a mix of 8k and 16k images you will want to pad the 8k images and make them all target the same size roms.
* On a Model B with DFS, ADFS and a second processor together, the disc programs stop with `PAGE too high`.
* One ROMs in the OS socket are not found, only those in sideways ROM sockets and cartridges.

## Package

| Folder | Contents |
|--------|----------|
| Top level | `START HERE - Installation Guide.pdf`, step-by-step installation for Windows |
| `doc` | This file |
| `release/BBC` | `onerom.rom`, the control ROM, a 16K image |
| | `onerom.ssd`, a DFS disc with the commands as programs, `ORSCAN`, `ORSWITC` and `ORRECOV`, and a README |
| `src` | `build.sh` and `asm` build the ROM and the disc. `guide-source.html` is the installation guide |
| `src/tests/control` | Tests of the ROM and the disc programs against a simulated One ROM |
| `src/tests/emulator` | Tests on emulated machines, with [jsbeeb](https://github.com/mattgodbolt/jsbeeb) |

## Install

See the installation guide. In short, with the [`onerom` tool](https://onerom.org/cli):

1. Back up the One ROM: `onerom save --path backup`
2. Add the standard host-control plugin, version 0.1.3 or later: `onerom update plugin --plugin host-control`
3. Add your images, all for the same type of chip: `onerom update add-slot --slot file=myrom.rom,type=27128,label=MYROM`. Add `,size-handling=duplicate` for an 8K ROM.
4. Use the commands from `onerom.ssd`, or fit the control ROM, `onerom.rom`. It goes in a sideways socket that is **not** the OS or BASIC socket, or in the One ROM as one of its images.

Type `27128` is 16K and suits every BBC sideways socket. A 32K socket, such as in a B+ or Master, shows the same 16K at both of its ROM IDs.

## Commands

`<XXX>` is needed. `(<XXX>)` can be left out.

| In the ROM | On the disc | Use |
|------------|-------------|-----|
| `*ORSCAN (<V/B>) (<ROM ID>)` | `*ORSCAN` | **V** (default) lists the images: number, chip type, and the name given on the PC. **B** leaves out the list. If no ROM ID is given, all installed OneROMs are listed. For a long list, press CTRL-N first and SHIFT for each page. |
| `*ORSWITCH <ROM ID> <n>` | `*ORSWITC` | Switch OneROM to serve selected image. With a single OneROM fitted, `*ORSWITCH <n>` also works. |
| `*ORRECOVER <ROM ID>` | `*ORRECOV` | Goes back to the image used at power on. With a single OneROM fitted, the ROM ID can be left out. Probably pointless fix for when the tool gets hung up in command mode. The problem is that by the time you realise that this has happened a power cycle will probably be a better bet to get the rom back into normal mode. |

DFS only allows seven letters in a name, so two are shorter on the disc. With the control ROM fitted, `*HELP ONEROM` lists its commands.

After a switch, press CTRL-BREAK rather than BREAK, as a Master or Compact does not look for new ROMs on a plain BREAK. If the ROM replaced is in use, as the current language or filing system, the computer can't carry on without it, so it says so and waits until you press CTRL-BREAK.

The ROM claims 1.25K of workspace. Its commands leave your BASIC program and the screen memory alone, in any screen mode. After CTRL-BREAK, type `OLD` to get the program back. That doesn't work if the switch added or removed a ROM that claims memory, such as the control ROM itself, because `PAGE` moves.

The disc programs use `&1F00` to `&2FFF`, so save your program before using those.

## ROM IDs

The ROM ID is the number of a ROM, 0 to 15. `*ROMS` on a Master shows 10 to 15 as A to F. Give any that the One ROM shows in.

| Machine | ROM IDs |
|---------|-------|
| Model B, no ROM board | Four sockets, each repeated every four ROM IDs: socket 14 is also 2, 6 and 10, and is listed as 2 |
| B+ | Each socket has two ROM IDs, such as 4 and 5. A 16K image shows in both |
| Master | Cartridges 0 to 3; internal sockets 4 and 5, 6 and 7, and 8 |
| Master Compact | 32K socket 0 and 1, and others |
| Electron | Plus 1 cartridges 0 to 3; expansions vary. BASIC is 10 and 11 |

## Errors (selected)

| Message | Meaning |
|---------|---------|
| `No One ROM` | Nothing answered RBCP at that ROM ID (or any). |
| `Need ROM ID` | More than one OneROM is fitted, so give the ROM ID. |
| `Out of range` | There is no image with that number. |
| `Incompatible image, ROM ID N (27128, needs 27256)` | The image was made for another chip type than the one in use. |
| `One ROM refused image N` | The type matches but another setting, such as the chip selects, differs from the boot image. |
| `Update host-control on One ROM` | The plugin is older than 0.1.3. On these, 8 bytes at offset `&100` of the served image stay changed until it is reloaded. |
| `Boot image unknown` | The One ROM cannot say which image it booted, so there is nothing to recover to. |
| `No workspace` | Press BREAK so that the ROM can claim its memory. |
| `PAGE too high` | The disc programs load at `&1F00`, which another ROM is using. Press BREAK. |

## Build

With [BeebAsm](https://github.com/stardot/beebasm). The ROM and disc go in `release/BBC`:

```
BEEBASM=/path/to/beebasm sh src/build.sh
```

## Test

From `src/tests/control`, with Python 3:

```
pip install py65
python3 test_onerom.py
```

Add `--mmfs MMFS.rom` to include the test with a real MMFS ROM.

From `src/tests/emulator`, with Node. These look for copies of [jsbeeb](https://github.com/mattgodbolt/jsbeeb), [b2](https://github.com/tom-seddon/b2) and [ElectronFpga](https://github.com/hoglet67/ElectronFpga) in `/tmp/ref`, so change the paths if yours are elsewhere:

| Test | What it covers |
|------|----------------|
| `node matrix.mjs` | The ROM's commands on every machine, in many sockets |
| `node disc.mjs` | The disc programs under DFS |
| `node extra.mjs <part>` | `wide`, `high` and `dup`: 32K images and sockets. `brk`: BREAK after a switch. `mos`: other MOS versions. `elkdisc`: the disc programs on an Electron |
| `node memory.mjs <machine> [own]` | The ROM's commands leave your program and memory alone |
| `node optional.mjs <machine> [disc]` | Two One ROMs at once |
| `node speed.mjs` | How long each command takes |

## Copyright and licence

OneROM Control is copyright (C) 2026 UKWEBB and SCROPP. It is free software under the [GNU General Public License version 3](https://www.gnu.org/licenses/gpl-3.0.html), and comes with no warranty.
