\\ Copyright (C) 2026 UKWEBB and SCROPP. GPL version 3: see README.md.
\\ OneROM Control - disc programs ORSCAN, ORSWITC and ORRECOV.

DISC = TRUE
base = &1F00              ; load address
vw = &2A00                ; variables page; RAM code follows and is not moved
INCLUDE "onerom-defs.asm"
INCLUDE "disc-start.asm"
.scan_entry
ENTRY do_scan
.switch_entry
ENTRY do_switch
.recover_entry
ENTRY do_recover
INCLUDE "switch-code.asm"
INCLUDE "change-core.asm"
INCLUDE "rom-id.asm"
INCLUDE "onerom-core.asm"

PROGRAM "ORSCAN", scan_entry
PROGRAM "ORSWITC", switch_entry
PROGRAM "ORRECOV", recover_entry
PUTFILE "README.txt", "README", &FFFF
