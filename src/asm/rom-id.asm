\\ Copyright (C) 2026 UKWEBB and SCROPP. GPL version 3: see README.md.
\\ OneROM Control - for commands where the ROM ID can be left out, and printing
\\ that only those need.

.find                     ; the One ROM to use, or an error
jsr pick_id
jmp find_1

\\ Go on to the next ROM ID: C=1 if there are no more. If a quick look through
\\ them all found nothing, start again and look harder.
.next_id
inc z_slot
lda z_slot
cmp #16
bcc ni_x
LDV v_found
bne ni_end
LDV v_full
bne ni_end
sta z_slot                ; A = 0
STV v_dead
STV v_dead+1
lda #1
STV v_full
clc
.ni_x
rts
.ni_end
sec
rts

.opt_id
jsr num
bcs pb_out
jmp set_id

\\ Use the ROM ID given, else the only One ROM fitted.
.pick_id
LDV v_haveid
bne pb_out
.pb_lp
jsr is_seen
bne pb_nx
jsr detect
beq pb_hit
cmp #rc_ver
bne pb_nx
.pb_hit
LDV v_found
clc
adc #1
STV v_found
lda z_slot
STV v_first
.pb_nx
jsr next_id
bcc pb_lp
LDV v_found
beq pb_none
cmp #2
bcs pb_many
LDV v_first
sta z_slot
.pb_out
rts
.pb_none
jmp no_onerom
.pb_many
jsr raise
equb &A8
equs "Need ROM ID", 0

.decq                     ; &FF prints as ?
cmp #&FF
bne dq_n
lda #'?'
jmp put
.dq_n
jmp dec

.put_proto                ; the protocol version
LDV v_pmaj
jsr dec
lda #'.'
jsr put
LDV v_pmin
jsr dec
lda #'.'
jsr put
LDV v_ppat
jmp dec

.hex
pha
lsr A
lsr A
lsr A
lsr A
jsr hx_n
pla
and #15
.hx_n
cmp #10
bcc hx_d
adc #6
.hx_d
adc #'0'
jmp put
