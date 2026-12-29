\\ Copyright (C) 2026 UKWEBB and SCROPP. GPL version 3: see README.md.
\\ Page in ROM ID A. A = the ROM's type byte, or 0 if it is not a ROM: a ROM has
\\ 0,"(C)" where its byte 7 points, or the MOS ignores it. Keeps Y.
.rom_type
jsr pgrom
ldx &8007
lda &8000,X
bne rt_no
lda &8001,X
cmp #'('
bne rt_no
lda &8002,X
cmp #'C'
bne rt_no
lda &8003,X
cmp #')'
bne rt_no
lda &8006
rts
.rt_no
lda #0
rts
