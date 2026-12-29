\\ Copyright (C) 2026 UKWEBB and SCROPP. GPL version 3: see README.md.
\\ Talking to the One ROM: the ROM Bus Control Protocol, host side. Runs in
\\ RAM, with the One ROM paged in and interrupts off. Part of the RAM code
\\ in onerom-core.asm, which defines:
\\   frame         starts a command in z_fr: A = group, X = command, Y = length
\\   RETRIES       macro: A = times to send again

.get                      ; group 1 command A, no arguments
tax
lda #1
ldy #2
jsr frame
\\ fall through

\\ Send z_fr and wait. C=0 accepted, data at hdr+8.
\\ C=1 failed: z_sub = 1 no reply, 2 never completed, 3 refused.
.issue
RETRIES
sta z_tries
.is_1
lda hdr+2
sta z_tok
jsr send
ldx #0
.is_2
lda hdr+2
cmp z_tok
bne is_3
dex
bne is_2
dec z_tries
bpl is_1
lda #1
bne is_f
.is_3
ldy #&20
ldx #0
.is_4
jsr check
beq is_ok
eor #&FF
cmp z_ok
beq is_no                 ; looks refused: make sure
dex
bne is_4
dey
bne is_4
lda #2
bne is_f
.is_no
jsr settled
beq is_ok
lda #3
.is_f
sta z_sub
sec
rts
.is_ok
clc
rts

.settled                  ; pause, then Z=1 if complete and OK
jsr long_pause
.check                    ; Z=1 if complete and OK
lda hdr+4
cmp z_comp
bne ck_x
lda hdr+5
cmp z_ok
.ck_x
rts

\\ Choose the "complete" and "OK" values for an ENTER_CMD_RESP in z_fr. They
\\ must differ from what is there now.
.flags
ldx #1
.fl_l
lda hdr+4,X
cmp t_flag,X
beq fl_a
eor #&FF
cmp t_flag,X
beq fl_a
lda t_flag,X
bne fl_b
.fl_a
lda t_flag+2,X
.fl_b
sta z_comp,X
sta z_fr+9,X
dex
bpl fl_l
rts

.send
lda z_kn
beq se_1
jsr knock
.se_1
ldx #0
.se_l
ldy z_fr,X
lda &8000,Y
inx
cpx z_len
bne se_l
rts

.knock
ldx #0
.kn_l
ldy t_knock,X
lda &8000,Y
inx
cpx #6
bne kn_l
rts

.long_pause               ; about 13 ms at 2 MHz
ldy #20
ldx #0
.lp_l
dex
bne lp_l
dey
bne lp_l
rts

.reset_frame
bit &80AA
bit &80AA
rts

.rbcp_data                ; no code from here on
.t_flag                   ; complete, OK, then the alternatives
equb &BB, &CC, &B5, &C3
.t_knock
equs "!RBCP!"
