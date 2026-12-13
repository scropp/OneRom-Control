# OneROM 0.7.18 — BBC Model B

16K service ROM. Talks to a One ROM (firmware 0.8.2, host-control 0.1.8, RBCP 0.1.5) over the bus.

## Package

| File | Contents |
|------|----------|
| `onerom-0.7.18.rom` | 16384-byte image (`*HELP` shows `OneROM 0.7.18`) |
| `onerom-0.7.18.asm` | BeebAsm source |

## Install

1. Program `onerom-0.7.18.rom` onto a One ROM over USB (boot/served image for that device).
2. Fit that One ROM in a sideways socket that is **not** the OS or BASIC socket.
3. Fit the target One ROM (host-control plus its flash images) in another free sideways socket. For a single-device setup the command image and the managed images share one One ROM.
4. Power on. `*HELP` should show `OneROM 0.7.18` and `ONEROM`. `*HELP ONEROM` lists the commands.

Bank arguments are decimal 0–15. Any Model B alias of the same socket is accepted (`2` and `14`, `3` and `15`); the ROM stores `bank AND 3`. `*ORSCAN` prints the lowest alias (`Bank 2`, `Bank 3`, …).

## Commands

| Command | Use |
|---------|-----|
| `*ORSCAN (<V/B>) (<BANK>)` | Both optional. **V** (default) lists every populated flash image. **B** prints bank, protocol, and Boot/current/ram only. No bank → every answering One ROM. |
| `*ORSWITCH (<BANK>) <n>` | Serve flash index `n` on that device. Bank required when more than one One ROM answers (`Need bank`). Same-type images only; otherwise `Incompatible image bN (RT/FT)` and no load. |
| `*ORRECOVER (<BANK>)` | Double RBCP reset, enter command-response, then `LOAD_AND_EXIT` of the **boot** flash. Use after a dirty or desynchronised session. Bank required when more than one One ROM. Prints `Recovered`, or `Recover failed s=<step> rc=<n>`. |

`*ORSCAN` with no arguments is enough for a first check. After `*ORSWITCH`, the new image is what starts on the next BREAK. There is no on-screen prompt for that.

## Errors (selected)

| Message | Meaning |
|---------|---------|
| `No One ROM` | Nothing answered RBCP on the chosen bank (or any bank). |
| `Need bank` | More than one One ROM; supply the bank. |
| `Incompatible image bN (RT/FT)` | Target flash type differs from the currently served type. |
| `Recover failed s=<step> rc=<n>` | Recover path stopped at that step; try again or BREAK. |

Do not leave an RBCP session open without `LOAD_AND_EXIT`. If the bus is left dirty, `*ORRECOVER (<BANK>)` is the intended repair.
