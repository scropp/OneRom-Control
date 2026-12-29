\\ Copyright (C) 2026 UKWEBB and SCROPP. GPL version 3: see README.md.
\\ OneROM Control - RAM code for z_op 4: get every One ROM out of a session.
\\ Part of overlay 1 in the ROM, and of the program itself on disc.

.st_extra
\\ The reset sequence of the protocol, but in every ROM ID before each pause
lda #3
sta z_tries
.re_p
lda #15
sta z_cnt
.re_b
lda z_cnt
jsr pgrom
lda z_tries
lsr A
bne re_1                  ; the last time, with a knock
jsr knock
.re_1
ldx #5
.re_f
jsr reset_frame
dex
bne re_f
dec z_cnt
bpl re_b
jsr long_pause
dec z_tries
bne re_p
.re_x
jmp st_end
