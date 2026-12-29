\\ Copyright (C) 2026 UKWEBB and SCROPP. GPL version 3: see README.md.
\\ Start of a disc program that uses onerom-core.asm. The including file has
\\ set base and vw and included onerom-defs.asm, and gives its commands with ENTRY.
\\
\\ The program has several commands, and is on the disc once for each. It
\\ loads at &1F00, above PAGE on a machine with ADFS or a second filing
\\ system, and all of it, workspace included, stays below &3000 so it is
\\ clear of the screen in every mode. The load addresses are in the I/O
\\ processor, so that is where it runs when a second processor is fitted.

args = &A8                ; 4 bytes, star-command scratch

MACRO ENTRY command
 lda #(command - 1) MOD 256
 ldx #(command - 1) DIV 256
 jmp disc_start
ENDMACRO
MACRO PROGRAM name$, entry
 SAVE name$, start, ram_end, &FF0000 + entry, &FF0000 + start
ENDMACRO

ORG base
.start
.disc_start
sta args
stx args+1
ldx #31
.en_z
lda &70,X
sta vw+v_zp,X
dex
bpl en_z
lda #0
sta z_ws
lda #vw DIV 256
sta z_ws+1
lda args+1                ; the command, for the last RTS
pha
lda args
pha
\\ OSARGS 1: where the rest of the command line is. Every filing system
\\ gives this; not all of them leave (&F2),Y pointing at it.
lda #1
ldx #args
ldy #0
sty z_y
jsr osargs
lda args
sta cmdptr
lda args+1
sta cmdptr+1
lda romsel
sta vw+v_own
\\ Loaded over another ROM's workspace? Too late to undo, but say so.
lda #&83
jsr osbyte
cpx #1
tya
sbc #start DIV 256
bcs en_page
rts
.en_page
jsr raise
equb &A9
equs "PAGE too high: press BREAK", 0
