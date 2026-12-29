\\ Copyright (C) 2026 UKWEBB and SCROPP. GPL version 3: see README.md.
\\ OneROM Control - code shared by the ROM and disc programs.
\\ Needs onerom-defs.asm, DISC and vw.

\\ ------------------------------------------------------------
\\ Ways out of a command. Commands are entered with z_ws, z_y and v_own set
\\ and &70-&8F saved.
.nl_finish
jsr osnewl
.finish
jsr tidy
LDV v_own
pha
lda #6                    ; stub + 6 = zrest
jsr call_stub
pla
tax
lda #0
rts

.find_1
jsr detect
beq fi_x
cmp #rc_ver
beq old_plugin
bne no_onerom
.fi_x
rts

.no_onerom
jsr raise
equb &A0
equs "No One ROM", 0
.old_plugin
jsr raise
equb &A6
equs "Update host-control on One ROM", 0
.syntax
jsr raise
equb &A4
equs "Syntax", 0

\\ ---- Command line -------------------------------------------
.type_table               ; XY and z_tab = the MOS ROM type table
lda #&AA
ldx #0
ldy #&FF
jsr osbyte
stx z_tab
sty z_tab+1
rts

.upcase
cmp #'a'
bcc up_out
cmp #'z'+1
bcs up_out
and #&DF
.up_out
rts

INCLUDE "text.asm"

.set_id
cmp #16
bcs sb_syn
sta z_slot
lda #1
STV v_haveid
STV v_full
.sb_x
rts
.sb_syn
jmp syntax

.is_seen                  ; Z=0 if ROM ID z_slot belongs to a device seen
lda z_slot
ldy #v_seen
\\ A = ROM ID, Y = 16-bit mask in the workspace -> A = 1 if set, else 0, and Z
.in_mask
and #15
cmp #8
bcc im_1
iny
.im_1
and #7
tax
lda (z_ws),Y
.im_2
dex
bmi im_3
lsr A
bpl im_2                  ; always
.im_3
and #1
rts

\\ The Electron selects ROMs at &FE05. Point the RAM code's two writes there.
\\ Nothing else in it depends on the machine.
.begin
lda #&81                  ; INKEY(-256): X = 1 on an Electron
ldx #0
ldy #&FF
jsr osbyte
dex
bne bg_bbc
lda #(pg_1 + 1 - vw) MOD 256
sta z_p
lda z_ws+1
clc
adc #(pg_1 + 1 - vw) DIV 256
sta z_p+1
lda #elklatch MOD 256
ldy #0
sta (z_p),Y
ldy #pg_2 - pg_1
sta (z_p),Y
.bg_bbc
lda #0
sta z_u
STV v_haveid
STV v_brief
STV v_found
STV v_rst
STV v_seen
STV v_seen+1
STV v_dead
STV v_dead+1
STV v_ready
STV v_full
STV v_fast
sta z_slot
lda #&FF
STV v_home
rts

\\ ---- Device -------------------------------------------------
.detect                   ; -> A = z_rc, Z set to match
LDV v_ready
bne de_go
jsr reset_all
.de_go
lda z_slot
jsr de_try
lda z_rc
bne de_got
\\ A 32K image fills two ROM IDs, the upper half in the odd one. If this is the
\\ lower half, go in through the odd one, unless that is another chip.
lda z_slot
lsr A
bcs de_got
LDV v_half
bne de_got
LDV v_rtype
ldx #3
.de_16
cmp t_16k,X
beq de_got
dex
bpl de_16
lda z_slot
ora #1
jsr de_try
lda z_slot
ldy #v_al
jsr in_mask
bne de_got
lda z_slot
jsr de_try
.de_got
ldy #v_al
jsr de_or
iny
jsr de_or
lda z_rc
bne de_out
ldy #7                    ; is it a One ROM?
.de_t
lda (z_ws),Y
cmp t_type,Y
bne de_no
dey
bpl de_t
lda #0
.de_out
rts
.de_no
lda #rc_type
rts
.de_or                    ; add one byte of v_al to v_seen
lda (z_ws),Y
iny
iny
ora (z_ws),Y
sta (z_ws),Y
dey
dey
rts
.de_try                   ; detect through ROM ID A, unless that has failed before
STV v_romid
ldy #v_dead
jsr in_mask
beq de_live
lda #rc_enter
sta z_rc
rts
.de_live
lda #3
sta z_retr
lda #0
STV v_al
STV v_al+1
STV v_pair
jsr op_go
cmp #rc_enter
bne de_pair
LDV v_romid                ; add it to v_dead
ldy #v_dead
cmp #8
bcc de_1
iny
.de_1
and #7
tax
lda #0
sec
.de_2
rol A
dex
bpl de_2
ora (z_ws),Y
sta (z_ws),Y
.de_pair
LDV v_pair
beq de_np
ldy #v_al                 ; the even ROM ID below is the same chip
jsr de_pr
iny
.de_pr
lda (z_ws),Y
lsr A
ora (z_ws),Y
sta (z_ws),Y
.de_np
rts
.t_type
equs "One ROM", 0
.t_16k                    ; chip types of up to 16K: 2364, 23128, 2764, 27128
equb 2, 3, 10, 11
.info                     ; type of image z_arg at v_buf, name at v_buf+1
jsr command
equb 3, 1, 1, 0           ; GET_FLASH_SLOT_INFO
lda z_arg
STV v_cmd+4
\\ Send the command set up by "command". -> A = 0 and Z=1 if accepted, with
\\ the first 32 bytes of the reply at v_buf.
.query
lda #3
sta z_retr
lda #1
jsr op_go
cmp #rc_enter
bne qu_x
jsr reset_all             ; no answer: once more, from a clean start
lda #3
sta z_retr
lda #1
.op_go
sta z_op
lda #0
jsr session
lda z_rc
.qu_x
cmp #0
rts

\\ Get every One ROM out of anything left unfinished. Once is enough for a
\\ command, as each session is closed properly.
.reset_all
lda #1
STV v_ready
lda #4
bne op_go                 ; always

\\ Set up a command for "query". After the JSR: length, group, command and
\\ arguments. Arguments not known yet can be stored from v_cmd+4 on.
.command
pla
sta z_p
pla
sta z_p+1
lda #v_cmd
sta z_j
lda z_ws+1
sta z_j+1
ldy #1
lda (z_p),Y
tax                       ; bytes to copy
dey
sta (z_j),Y
tya
iny
sta (z_j),Y               ; no knock
.co_l
iny
lda (z_p),Y
sta (z_j),Y
dex
bne co_l
tya
clc
adc z_p
tax
lda z_p+1
adc #0
pha
txa
pha
rts

\\ Run a session: stub + 0 = st_run, stub + 3 = ep_run (A).
.session
pha
lda #0
sta z_kn
sta z_sub
ldy #v_sess
.ses_l
sta (z_ws),Y              ; v_sess, v_sw, v_same
iny
cpy #v_same+1
bne ses_l
LDV v_home
sta z_leave
lda #&FF
sta z_served
ldy z_op
bne ses_g
sty z_aram
tya
STV v_boot
.ses_g
IF NOT(DISC)
ldx z_op
lda t_overlay,X
beq ses_o
tax
jsr overlay
.ses_o
ENDIF
pla
\\ fall through

.call_stub
sta z_j
ldx z_ws+1
inx
stx z_j+1
jmp (z_j)

\\ ---- Output -------------------------------------------------
.put                      ; keeps X and Y
sty z_s
ldy z_u
beq pt_scr
sta (z_ws),Y
inc z_u
ldy z_s
rts
.pt_scr
ldy z_s
jmp osasci

\\ Before any way out: end a fast run.
.tidy
LDV v_fast
bne fast_end
rts

\\ ------------------------------------------------------------
\\ A fast run is many short sessions, with the MOS and its interrupts running
\\ between them. Each puts back the bytes it changed, but the One ROM then no
\\ longer knows which image it is serving, so the last one reloads it.
.fast_start
lda z_served
STV v_served
lda #1
bne fa_set
.fast_end
LDV v_served
STV v_home
jsr command
equb 2, 0, 0              ; NOP
lda #0
STV v_fast
jsr query
lda #&FF
STV v_home
rts
.fa_set
STV v_fast
rts

\\ Error: JSR raise, error number, text, 0. The block is built in RAM as the
\\ MOS pages another ROM in before it prints the text.
.raise
jsr tidy
pla
sta z_p
pla
sta z_p+1
lda #0
ldy #v_brk
sta (z_ws),Y
sty z_u
inc z_u
ldy #1
.ra_lp
lda (z_p),Y
jsr put
iny
cmp #0                    ; the error number is never 0
bne ra_lp
lda z_ws+1                ; zrest returns to the BRK block
pha
lda #v_brk-1
pha
lda #6
jmp call_stub

IF NOT(DISC)
.t_overlay                ; for each z_op. 0: any will do
equb 1, 0, 2, 2, 1
ENDIF

\\ ============================================================
\\ The stub: runs in RAM with other ROMs paged in and IRQs off.
\\ ============================================================
IF DISC
\\ Assembled in place, after a page for variables.
INCLUDE "all-ids.asm"
code_end = P%
ORG vw + &100
ELSE
stub_rom = P%
ORG vw + &100
ENDIF

.stub
jmp st_run
jmp ep_run
.zrest                    ; stub + 6
ldx #31
.zr_l
lda vw+v_zp,X
sta &70,X
dex
bpl zr_l
rts

.st_run
php
sei
lda romsel
pha                       ; all of it: bit 7 is private RAM on some machines
lda z_op
cmp #4
bne st_0
jmp st_extra
.st_0
lda vw+v_romid
jsr pgrom
\\ Keep the bytes a session overwrites, to put back if the device cannot
\\ say which image it is serving.
ldx #keep_len-1
.st_k
lda hdr,X
sta vw+v_save,X
dex
bpl st_k
lda z_op
bne st_en
jsr probe
bcc st_en
lda #rc_enter
bcs st_f1                 ; always
.st_en
lda #0
jsr enter
bcc st_in
lda #rc_enter
bne st_f1                 ; always
.st_in
inc vw+v_sess
lda vw+v_fast
bne st_2
lda #3                    ; GET_RAM_SLOT_INFO_ALL
jsr get
lda #rc_ram
bcs st_f1
lda hdr+9
sta z_aram
lda hdr+10
sta vw+v_rtype
lda #6                    ; GET_PROTOCOL_VERSION
jsr get
lda #rc_ver
bcs st_f1
ldx #2
.st_v
lda hdr+8,X
sta vw+v_pmaj,X
dex
bpl st_v
\\ 0.1.2 brought the exits that repair the image; accept later 0.1.x
lda vw+v_pmaj
bne st_old
lda vw+v_pmin
cmp #1
bne st_old
lda vw+v_ppat
cmp #2
bcc st_old
cmp #5
bcc st_2
lda #9                    ; GET_SERVED_SLOT_INFO
jsr get
bcs st_2
lda hdr+8
sta z_served
cmp #&FF
beq st_2
sta z_leave
.st_2
lda z_op
beq st_det
cmp #1
beq st_cmd
jmp st_change
.st_det
jmp st_detect
.st_old
lda #rc_ver
.st_f1
bne st_fail               ; always

.st_cmd                   ; the command at v_cmd
ldx #v_brk - v_cmd - 1
.st_cl
lda vw+v_cmd,X
sta z_len,X
dex
bpl st_cl
jsr issue
.st_done                  ; C = 1 if the One ROM refused
lda #rc_info
bcs st_fail
.st_ok
lda #0
.st_fail
sta z_rc
ldx #31                   ; the last response, for the caller
.st_r
lda hdr+8,X
sta vw+v_buf,X
dex
bpl st_r
lda vw+v_sess
beq x_out
lda z_op
bne st_al
jsr aliases
.st_al
jsr x_leave
.x_out
lda vw+v_sw
beq x_nt
jsr new_types
.x_nt
.st_end
pla
jsr pgrom
plp
rts

\\ Page in ROM A; keeps X and Y. An Electron takes ROM IDs 0-7 only after 12-15
\\ has been written, so that is always done first. It does no harm elsewhere,
\\ because this code is in RAM with interrupts off.
.pgrom
pha
lda #12
sta romsel
.pg_1
sta romlatch
pla
sta romsel
.pg_2
sta romlatch
rts

\\ ENTER_CMD_RESP for the part of the image at v_half. A = high byte of the
\\ size of the response area. An image without that part ignores it.
.enter
jsr en_frame
jsr issue
lda #0
sta z_kn
rts
.en_frame
pha
ldx #7
.en_l
lda t_enter,X
sta z_fr,X
dex
bpl en_l
pla
sta z_fr+8
lda vw+v_half
sta z_fr+2                ; command page
ora z_fr+5
sta z_fr+5                ; response area
jsr flags
lda #11
sta z_len
sta z_kn
rts

\\ Leave the session with the served image whole.
.x_leave
lda z_leave
cmp #&FF
beq x_poke
sta z_fr+3                ; LOAD_AND_EXIT: reload the served image
lda #0
ldx #5
ldy #4
jsr frame
jsr send
jsr long_pause
jmp long_pause

\\ Served image unknown: write back the bytes kept earlier.
.x_poke
lda #keep_len-1
sta z_cnt
.x_pl
jsr poke_frame
lda #rbcp_off DIV 256
ora vw+v_half
sta z_fr+4
ldx z_cnt
stx z_fr+3
lda vw+v_save,X
sta z_fr+2
jsr issue
dec z_cnt
lda z_cnt
cmp #8
bcs x_pl
lda z_rc
cmp #rc_ver
beq x_old
lda #0                    ; EXIT_CMD_RESP_RESTORE puts back the header
ldx #6
ldy #11
jsr frame
lda #8
sta z_fr+10
ldx #7
.x_h
lda vw+v_save,X
sta z_fr+2,X
dex
bpl x_h
jsr send
lda vw+v_fast
beq x_lp
\\ Between the many short sessions of a fast run, 1 ms is enough.
ldx #0
.x_sp
dex
bne x_sp
rts
.x_lp
jmp long_pause
\\ Protocol before 0.1.2 cannot restore the 8 header bytes. Just leave.
.x_old
jmp reset_frame

.poke_frame               ; SLOT_POKE to the active RAM slot, in the first 64K
lda #2
ldx #0
ldy #7
jsr frame
sta z_fr+6                ; A = RAM slot
stx z_fr+5
rts

.frame                    ; A = group, X = command, Y = length
sta z_fr
stx z_fr+1
sty z_len
lda z_aram                ; the first argument of most commands
sta z_fr+2
rts

INCLUDE "rbcp.asm"
stub_code_end = rbcp_data ; relocation stops here: data only below
.t_enter
equb 0, 1, 0, 0, rbcp_off MOD 256, rbcp_off DIV 256, 0, 64
.stub_end
stub_len = stub_end - stub

IF NOT(DISC)
COPYBLOCK stub, stub_end, stub_rom
detect_rom = stub_rom + stub_len
ENDIF

\\ ---- Overlay 1: find a One ROM and learn about it -----------
.detect_start
\\ Which part of a 32K or 64K image does the ROM ID show? Commands only get
\\ through in the part a session is opened for, and one opened by mistake for
\\ another part could never be closed. So ask for one too large to be granted.
\\ The refusal shows up here only if the part is right, and nothing is left
\\ open. Plugins before 0.1.2 don't answer that, so then the first part is used,
\\ which is enough to say that the plugin is too old.
.probe
lda vw+v_full
bne po_full
\\ Looking everywhere, and most ROM IDs are empty. First a quick look, for any
\\ change in the header: ask for each part twice, with one wait for them all.
\\ C=1 if there was none.
lda hdr+2
sta z_tok
lda #7
sta z_cnt
.pq_l
lda z_cnt                 ; the likely part first. The answer to one for a part
eor #7                    ; shown elsewhere would stay in the image
and #3
tax
lda vw+v_romid
lsr A
bcc pq_1
txa
adc #4                    ; C=1
tax
.pq_1
lda t_part,X
sta vw+v_half
lda #&FF
jsr en_frame
jsr send
ldx #64                   ; 0.4 ms
.pq_w
lda hdr+2
cmp z_tok
bne pq_got
dex
bne pq_w
dec z_cnt
bpl pq_l
jsr reset_frame
sec
rts
.pq_got
jsr reset_frame
jsr long_pause
.po_full
lda #1                    ; try only twice
sta z_retr
lda vw+v_romid
and #1
beq po_1
lda #5
.po_1
sta z_cnt
.po_l
ldx z_cnt
lda t_part,X
cmp #1
beq po_none
sta vw+v_half
lda #&FF
jsr enter
bcc po_got
lda z_sub
cmp #3
bne po_next
lda hdr                   ; must be an answer to this command
bne po_next
lda hdr+1
cmp #1
beq po_got
.po_next
jsr reset_frame
lda z_sub
cmp #1
beq po_quiet              ; heard nothing: no need to let it settle
jsr long_pause
.po_quiet
inc z_cnt
bne po_l                  ; always
.po_none
lda #0
sta vw+v_half
.po_got
lda #3
sta z_retr
jsr reset_frame
jsr long_pause
clc
rts

IF NOT(DISC)
INCLUDE "all-ids.asm"
ENDIF

.st_detect
lda #0                    ; GET_FLASH_SLOT_COUNT
jsr get
bcc sd_1
jmp st_done
.sd_1
lda hdr+8
sta vw+v_tot
lda #8                    ; GET_BOOT_SLOT_INFO
jsr get
bcs sd_2
lda hdr+8
sta vw+v_boot
.sd_2
lda vw+v_half
beq sd_type
\\ Larger than 16K: is the part below in the other ROM ID of the pair?
lda #1                    ; SLOT_PEEK of 32 bytes at 0, or 32K
ldx #7
ldy #7
jsr frame
sta z_fr+6                ; A = RAM slot
lda #32
sta z_fr+2
lda #0
sta z_fr+3
sta z_fr+5
lda vw+v_half
and #&80
sta z_fr+4
jsr issue
bcs sd_type
ldx #31
.sd_k
lda hdr+8,X
sta vw+v_buf,X
dex
bpl sd_k
lda vw+v_romid
eor #1
jsr pgrom
ldx #31
.sd_c
lda &8000,X
cmp vw+v_buf,X
bne sd_np
dex
bpl sd_c
inc vw+v_pair
.sd_np
lda vw+v_romid
jsr pgrom
.sd_type
lda #4                    ; GET_DEVICE_TYPE, checked by "detect"
jsr get
jmp st_ok

\\ Which ROM IDs show this device? One ROM ID can appear as several: a Model B
\\ decodes only four, and a 16K image shows in both of a 32K socket.
\\ Only the same chip has this session's response header in it.
.aliases
ldx #7
.al_h
lda hdr,X
sta vw+v_hd,X
dex
bpl al_h
ldx #15
.al_b
txa
jsr pgrom
ldy #7
.al_c
lda hdr,Y
cmp vw+v_hd,Y
clc
bne al_n
dey
bpl al_c
sec
.al_n
rol vw+v_al
rol vw+v_al+1
dex
bpl al_b
lda vw+v_romid
jmp pgrom
.detect_code_end
.t_part                   ; order for an even ROM ID, then for an odd one
equb 0, &80, &40, &C0, 1, &40, &C0, 0, &80, 1
.detect_end

\\ ---- Overlay 2: serve another image -------------------------
IF NOT(DISC)
COPYBLOCK detect_start, detect_end, detect_rom
change_rom = detect_rom + detect_end - detect_start
CLEAR stub_end, vw + ws_pages * &100
ORG stub_end
ENDIF
.change_start
\\ Switch or recover, then finish from RAM. Returns only on failure, when
\\ the calling ROM is still in its socket.
.ep_run
sei                       ; stay off if the ROM replaced was in use
jsr st_run
lda z_rc
bne ep_fail
lda vw+v_rst
beq ep_nr
.ep_wait
bne ep_wait               ; always: until BREAK
.ep_nr
cli
pla                       ; drop the return into the replaced ROM
pla
ldx #0
.ep_l
lda vw+v_msg,X
beq ep_d
jsr osasci
inx
bne ep_l
.ep_d
jsr osnewl
jsr zrest
ldx vw+v_own
lda #0
rts
.ep_fail
cli
rts

.st_change
lda z_op
cmp #3
bne sc_load
lda #rc_noboot
ldx vw+v_boot
cpx #&FF
beq sc_fail
stx z_arg
cpx z_served
bne sc_load
inc vw+v_same
.sc_load                  ; LOAD_SLOT into the active RAM slot
lda #2
ldx #2
ldy #4
jsr frame
lda z_arg
sta z_fr+3
jsr issue
bcs sc_no
\\ The image may have passed through the header during the copy, so look
\\ again once it has settled.
jsr settled
beq sc_yes
.sc_no
lda #rc_load
.sc_fail
jmp st_fail
.sc_yes
lda z_arg
sta z_leave
inc vw+v_sw
jmp st_ok

\\ New image: the MOS must not call it until a reset lets it claim workspace,
\\ so clear its ROM type table entries. A Master or Compact only looks for
\\ ROMs again on CTRL-BREAK. If we are to wait for BREAK, put the new type in
\\ instead, so that a Master finds the ROM on a plain BREAK too.
.new_types
lda vw+v_same
beq nt_new
ldx vw+v_cut
lda #0                    ; same image: nothing changed for the MOS
sta vw,X
sta vw+v_rst
rts
.nt_new
ldy #0
.nt_l
lsr vw+v_al+1
ror vw+v_al
bcc nt_n
lda vw+v_rst
beq nt_s                  ; A = 0
tya
jsr rom_type
.nt_s
sta (z_tab),Y
.nt_n
iny
cpy #16
bcc nt_l
rts
INCLUDE "romtype.asm"
.change_end

.ram_end
IF DISC
PRINT "Code ends at", ~code_end, " workspace", ~vw, " RAM code ends at", ~ram_end
ASSERT code_end <= vw
ASSERT ram_end <= &3000
ELSE
COPYBLOCK change_start, change_end, change_rom
ASSERT detect_end <= vw + ws_pages * &100
ASSERT change_end <= vw + ws_pages * &100
\\ The copy stops at the end of a page
ASSERT (stub_code_end EOR (stub_end - 1)) < &100
ASSERT (detect_code_end EOR (detect_end - 1)) < &100
ORG change_rom + change_end - change_start
PRINT "RAM code", stub_len, "+", detect_end - stub_end, change_end - change_start
ENDIF
