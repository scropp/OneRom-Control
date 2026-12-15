# OneROM Control tool 0.7.26 - BBC Model B

A small suite of commands to manage OneROM on a BBC Micro.

## About

The inspiration for this was a desire to switch between images on OneROM without having to keep opening up the case of the computer or having to drill additional holes. This has been slightly undermined by the fact that I now have a USB cable poking out of the back of the machine so that I can update the OneROM images on the fly!

## Limitations

* Currently I have only tested this on a stock BBC model B with a 1770 dfs module and a MMFS drive.
* I have also only tested this in sockets 14 and 15, so I have not yet played with language roms or OS roms, even though my original reason for getting the OneROM was to be able to switch between test roms and the OS rom while setting up the 1770 module.
* I have not yet tested this on the Electron or other versions of the BBC. This is on my roadmap, but I remember seeing references to mode 7 in early test code, so I suspect there may be changes required.
* I have not hand coded this. It was created by steering a LLM to see what it was capable of.
* There are lots of ways to make a computer lock up spectacularly by getting it to swap rom images on the fly.
* These image changes will survive a Ctrl break, but I not a power cycle. That said, if you have your OneROM plugged into USB, the change will happily survive a power cycle of the computer.
* At the moment it is not possible to switch between images of differing sizes. So if you have a mix of 8k and 16k images you will want to pad the 8k images and make them all target the same size roms.

## Package

| File | Contents |
|------|----------|
| `onerom.rom` | ROM image to install on a 16K ROM |
| `onerom.ssd` | DFS disc with `SCAN` / `SWITCH` / `RECOVER` and on-disc README |
| `src/onerom.asm` | BeebAsm source for the service ROM |
| `src/onerom-disc.asm` | BeebAsm source for the disc utilities |
| `src/README.txt` | On-disc README text (CRLF, Mode 7 line lengths) |
| `tests/` | Host regression tests (`test_mmfs_type.py`, `test_disc.py`) |

## 0.7.26 fix (MMFS `*TYPE`)

With OneROM in a higher socket than MMFS (e.g. 14/15 vs 13), `*TYPE README` could fail with **Bad command** / **Bad program** even though MMFS 1.60 provides `*TYPE`. Cause: service call 4 wrote private workspace and ZP before rejecting foreign commands. Fix: peek the first character; if it is not `O`, return `A=4` without touching workspace. `*ORSCAN` / `*ORSWITCH` / `*ORRECOVER` behaviour is unchanged.

## Install

1. Program `onerom.rom` onto a ROM.
2. Fit that ROM in a sideways socket that is **not** the OS or BASIC socket.
3. Configure the OneROM with all of the images targeting the same type of rom (eg. if you have 27128 and 27256 images make them all 27256 and pad the smaller ones.)
In addition add the host control user plugin to the OneROM.
5. Power on.

## Disc usage

Load `onerom.ssd` and `*RUN SCAN` / `SWITCH` / `RECOVER` (no sideways ROM required for the `*RUN` tools). Bank 0–15 (`AND 3`).

## Commands

| Command | Use |
|---------|-----|
| `*ORSCAN (<V/B>) (<BANK>)` | **V** (default) lists flash images on device. **B** Brief details Only. If no bank is specified all installed OneROMS are identified and listed |
| `*ORSWITCH (<BANK>) <n>` | Switch OneROM to serve selected image. <bank> is required if multiple OneROMs are installed. |
| `*ORRECOVER (<BANK>)` | Probably pointless BS fix for when the tool gets hung up in command mode. The problem is that by the time you realise that this has happened a power cycle will probably be a better bet to get the rom back into normal mode. |

## Errors (selected)

| Message | Meaning |
|---------|---------|
| `No One ROM` | Nothing answered RBCP on the chosen bank (or any bank). |
| `Need bank` | More than one OneROM; supply the bank. |
| `Incompatible image bN (RT/FT)` | Target ROM image type differs from the currently served type. |
