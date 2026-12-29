\\ Copyright (C) 2026 UKWEBB and SCROPP. GPL version 3: see README.md.
\\ Call busy_rom with A = the ROM ID of the current language, then of each ROM
\\ that has claimed a MOS vector, such as the filing system. Coming back to one
\\ of those after it has been replaced would crash, so we wait for BREAK instead.
.busy
jsr type_table
lda #&FC
ldx #0
ldy #&FF
jsr osbyte
txa
jsr busy_rom
lda #&A8                  ; extended vector table
ldx #0
ldy #&FF
jsr osbyte
stx z_p
sty z_p+1
ldx #0
ldy #2
.bz_lp
lda &0201,X
cmp #&FF
bne bz_nx
tya
sec
sbc #2
cmp &0200,X
bne bz_nx
txa
pha
tya
pha
lda (z_p),Y
jsr busy_rom
pla
tay
pla
tax
.bz_nx
inx
inx
iny
iny
iny
cpx #54
bcc bz_lp
rts
