\\ Copyright (C) 2026 UKWEBB and SCROPP. GPL version 3: see README.md.
\\ OneROM Control - the end of a command that changes the image being served.

\\ Load an image. A = 2 switch or 3 recover; v_msg holds the first part of
\\ the message. On success the stub never comes back here, because this ROM
\\ may be the image that was replaced. On failure it does.
.change
pha
lda z_u
STV v_cut
jsr print
equs ", press CTRL-BREAK", 0
lda #0
jsr put
lda #0
sta z_u
pla
sta z_op
cmp #3
bne ch_use
LDV v_boot
cmp z_served
beq ch_go                 ; nothing to recover, so nothing is replaced
.ch_use
LDV v_rst
beq ch_go
jsr print
equs "ROM ID ", 0
lda z_slot
jsr dec
jsr print
equs " is in use, so the computer", 13
equs "waits until you press CTRL-BREAK", 13, 0
.ch_go
lda #8
sta z_retr
lda #3
jsr session              ; stub + 3 = ep_run
\\ Only failures return.
lda z_rc
cmp #rc_enter
bne ch_1
jmp no_onerom
.ch_1
cmp #rc_ver
bne ch_2
jmp old_plugin
.ch_2
cmp #rc_noboot
bne ch_3
jsr print
equs "Boot image unknown", 0
jmp nl_finish
.ch_3
cmp #rc_load
bne ch_4
lda z_sub
cmp #3
bne ch_4
jsr print
equs "One ROM refused image ", 0
lda z_arg
jsr dec
jsr print
equs 13, "Its ROM type, size or chip select", 13
equs "settings differ from the boot image", 0
jmp nl_finish
.ch_4
jsr print
equs "Failed ROM ID ", 0
lda z_slot
jsr dec
jsr print
equs " rc=", 0
lda z_rc
jsr dec
lda #'/'
jsr put
lda z_sub
jsr dec
jmp nl_finish

INCLUDE "busy.asm"
.busy_rom                 ; v_rst = 1 if it is the One ROM found
sta z_t
jsr is_slot
bne br_x
lda z_t                   ; the MOS has no ROM there? Then this is a leftover, as
and #15                   ; from a ROM switched out before
tay
lda (z_tab),Y
cmp #2
bcc br_x
lda #1
STV v_rst
.br_x
rts

.is_slot                  ; Z=1 if ROM number A is the device found. Keeps X
stx z_s
ldy #v_al
jsr in_mask
ldx z_s
cmp #1
rts
