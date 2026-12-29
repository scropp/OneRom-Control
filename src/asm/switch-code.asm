\\ Copyright (C) 2026 UKWEBB and SCROPP. GPL version 3: see README.md.
\\ OneROM Control - *ORSCAN, *ORSWITCH and *ORRECOVER.

\\ ORSCAN (<V/B>) (<ROM ID>)
.do_scan
jsr begin
jsr skipsp
jsr upcase
cmp #'V'
beq sc_mode
cmp #'B'
bne sc_args
lda #1
STV v_brief
.sc_mode
inc z_y
ldy z_y
lda (cmdptr),Y
cmp #13
beq sc_args
cmp #32
bne sc_syn
.sc_args
jsr opt_id
jsr eol
jsr print
equs 13, "ORSCAN", 13, 0
LDV v_haveid
bne sc_one
.sc_lp                    ; z_slot starts at 0
jsr is_seen
bne sc_nx                 ; a device already listed, showing here as well
jsr detect
jsr sc_report
.sc_nx
jsr next_id
bcc sc_lp
bcs sc_end
.sc_one
jsr detect
jsr sc_report
.sc_end
LDV v_found
beq sc_none
jmp finish
.sc_none
jmp no_onerom
.sc_syn
jmp syntax

\\ Report the socket just tried. A = z_rc.
.sc_report
tax
beq sr_ok
cmp #rc_ver
beq sr_old
rts
.sr_old
jsr sr_head
jsr print
equs 13, "Needs host-control 0.1.3 or later", 13, 0
rts
.sr_head
ldy #v_found
lda #1
sta (z_ws),Y
jsr print
equs 13, "ROM ID ", 0
lda z_slot
jsr dec
jsr print
equs " proto ", 0
jmp put_proto
.sr_ok
jsr sr_head
jsr osnewl
lda z_served
STV v_served
LDV v_brief
bne sr_stat
sta z_arg                 ; A = 0
jsr fast_start
.sr_lp
lda z_arg
ldy #v_tot
cmp (z_ws),Y
bcs sr_stat
jsr info
pha
lda #' '
jsr put
lda z_arg
jsr dec
lda #' '
jsr put
pla
bne sr_bad
LDV v_buf                 ; chip type, then the name given on the PC
jsr put_type
lda #' '
jsr put
ldy #1
.sr_nm
lda (z_ws),Y              ; v_buf + 1 = name
beq sr_nl
jsr put_name
iny
cpy #32
bne sr_nm
beq sr_nl                 ; always
.sr_bad
jsr print
equs "(no reply)", 0
.sr_nl
jsr osnewl
lda z_arg
clc
adc #1
sta z_arg
bne sr_lp
.sr_stat
jsr tidy
jsr print
equs "Started with image ", 0
LDV v_boot
jsr decq
jsr print
equs ", now using ", 0
LDV v_served
jsr decq
jmp osnewl

.put_type                 ; print chip type A by name, or its number if unusual
sta z_t
ldx #0
.py_l
lda py_table,X
beq py_hex
cmp z_t
beq py_found
.py_skip
inx
lda py_table,X
bne py_skip
inx
bne py_l                  ; always
.py_found
inx
lda py_table,X
beq py_x
jsr put
jmp py_found
.py_hex
jsr print
equs "type ", 0
lda z_t
jmp hex
.py_x
rts
.py_table                 ; type, name, 0
equb 2
equs "2364", 0, 3, "23128", 0, 4, "23256", 0, 5, "23512", 0
equs 10, "2764", 0, 11, "27128", 0, 12, "27256", 0, 13, "27512", 0
equs 27, "28C64", 0, 28, "28C256", 0, 29, "28C512", 0, 0

\\ ORSWITCH <ROM ID> <n>. The ROM ID can be left out if only one is fitted
.do_switch
jsr begin
jsr need_num
sta z_arg
jsr num
bcs sw_one
pha
lda z_arg
jsr set_id
pla
sta z_arg
.sw_one
jsr eol
jsr find
lda z_arg
ldy #v_tot
cmp (z_ws),Y
bcc sw_range
jsr raise
equb &A7
equs "Out of range", 0
.sw_range
cmp z_served
bne sw_new
jsr print
equs "Already ", 0
lda z_arg
jsr dec
jmp nl_finish
.sw_new
jsr info
bne sw_go                 ; no type to compare: let the device decide
LDV v_buf
ldy #v_rtype
cmp (z_ws),Y
beq sw_go
jsr print
equs "Incompatible image, ROM ID ", 0
lda z_slot
jsr dec
jsr print
equs " (", 0
LDV v_buf
jsr put_type
jsr print
equs ", needs ", 0
LDV v_rtype
jsr put_type
lda #')'
jsr put
jmp nl_finish
.sw_go
jsr busy
IF NOT(DISC)
LDV v_own
jsr is_slot
bne sw_notown
jsr print
equs "Leaving command image", 13, 0
.sw_notown
ENDIF
lda #v_msg
sta z_u
jsr print
equs "Switched ", 0
lda z_arg
jsr dec
lda #2
jmp change

\\ ORRECOVER <ROM ID>. The same goes for this one
.do_recover
jsr begin
jsr opt_id
jsr eol
jsr pick_id
jsr find_1
jsr busy
lda #v_msg
sta z_u
jsr print
equs "Recovered", 0
lda #3
jmp change
