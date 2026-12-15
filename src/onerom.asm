\\ OneROM M7b 0.7.26 — svc4 early-out: do not touch WS/ZP for non-OR* cmds
\\ (HW: *TYPE README → Bad command+Bad program with 0.7.18 present; without OK)

oswrch = &FFEE
osasci = &FFE3
osnewl = &FFE7
osbyte = &FFF4
romsel = &F4
romlatch = &FE30
pwsp = &0DF0
cmdptr = &F2

\\ Stub + epi layout (MUST keep stub_end ≤ ws_epi):
\\   0.7.12 stub_len &55F → WS &5D1 (fit under epi &600, 7 pages)
\\   0.7.13 stub_len &639 → WS &6AB (OVERLAP epi &600 — bug)
\\   0.7.14: epi at &700, brk &7C0, claim 8 pages (headroom for stub)
ws_pages = 8
ws_pb = &00               ; param/result (32 bytes enough)
ws_name = &20             ; 32-byte name / fail hdr dump
ws_vars = &40             ; command state — MUST NOT overlap stubvec
  wv_own = 0
  wv_cmdy = 1             ; command Y copy (ZP &81 dies across OS/stub)
  wv_slot = 2
  wv_found = 3
  wv_tot = 4
  wv_i = 5
  wv_arg = 6              ; ORSWITCH flash index
  wv_srv = 7              ; served flash at validate time
  wv_haveb = 8            ; 1 if explicit bank argument
  wv_ndev = 9             ; count of OneROMs (0..3 scan)
  wv_rflag = 10           ; 1 if ORSWITCH R (reset/boot-slot path)
  wv_brief = 11           ; 1 if *ORSCAN B (skip image list)
\\ &40-&4F reserved for vars (16 bytes). stubvec was wrongly at &48
\\ in ≤0.7.5 and smashed haveb/ndev on every install_stub.
ws_stubvec = &50          ; 2-byte stub entry
ws_zpsav = &52            ; 32 bytes &52-&71
ws_stub = &72             ; stub code (0.7.13+ ~&639 → ends ~&6AB)
ws_epi = &700             ; post-switch epilogue (page 7 of 8)
ws_brk = &7C0             ; BRK block

\\ Compact pb offsets
pb_slot = 0
pb_rc = 1
pb_pmaj = 2
pb_pmin = 3
pb_ppat = 4
pb_boot = 5
pb_served = 6
pb_aram = 7
pb_leave = 8
pb_savf4 = 9
pb_sess = 10
pb_op = 11
pb_arg = 12
pb_poll = 13
pb_retr = 14
pb_comp = 15
pb_ok = 16
pb_clash = 17
\\ Fail diag (LOAD/SWITCH) — live in pb so stub never touches var_put
\\ (var_put uses z_dst=&78 which is the LOAD A1 arg byte).
pb_sram = 19              ; A0 sent (RAM)
pb_sflash = 20            ; A1 sent (flash)
pb_h02 = 21               ; &8102 after fail
pb_h04 = 22               ; &8104 after fail
pb_h05 = 23               ; &8105 after fail
pb_nram = 24              ; GET_RAM total_count
pb_rtype = 25             ; GET_RAM rom_type (served)
pb_bootr = 26             ; GET_BOOT ram_slot
pb_ftype = 27             ; target flash rom_type (GET_FLASH_SLOT_INFO)
\\ Fail path keeps clash + h02/h04/h05 only (no hdr dump in 0.7.11)

\\ ZP map (ORSCAN / stub):
\\   &70-&7F  stub protocol ONLY while stub runs. Outer may reuse
\\            when stub is idle (install length @&7E/&7F; z_src/z_dst).
\\   &80      z_own_tmp   entry ROM number
\\   &81      z_cmdy_tmp  command Y
\\   &84      outer scratch (var_put value, raise_brk errno)
\\   &85      outer scratch (var_* X copy) — NOT list index
\\   &88      z_wsp       workspace PAGE — must NOT be in &70-&7F
\\   &8A/&8B  z_stub      stub entry vector (live during stub JMP)
\\   &8C/&8D  z_pbp       param block pointer (live during stub)
\\   &8E/&8F  z_namep     name buffer pointer (live during stub)
\\   &A8-&AF  MOS * scratch — save70 uses &AE/&AF briefly only
\\ List tot/index live in WS wv_tot/wv_i (not ZP — var_* used to smash &83).
z_src = &76               ; install + var_*; outer only (rebuilt each use)
z_dst = &78               ; install + var_*; outer only
z_own_tmp = &80
z_cmdy_tmp = &81
z_wsp = &88               ; MUST survive stub — rest70 indexes save by this
z_stub = &8A
z_pbp = &8C
z_namep = &8E

org &8000
.start

equb 0, 0, 0             ; not a language (do not RTS into MOS)
jmp service
equb &82
equb copyright - start
equb 39                  ; binary 0.7.26
equs "OneROM"
equb 0
equs "0.7.26"
equb 0
.copyright
equb 0
equs "(C)2026 OneROM"
equb 0

\\ ------------------------------------------------------------
.service
cmp #2
beq svc_priv
cmp #4
bne s_not4
jmp svc_cmd
.s_not4
cmp #9
bne svc_pass
jmp svc_help
.svc_pass
rts                      ; A X Y preserved

.svc_priv
\\ Claim ws_pages; keep A=2.
pha
tya
sta pwsp,X
clc
adc #ws_pages
tay
pla
rts

\\ ------------------------------------------------------------
.svc_help
pha
txa
pha
tya
pha
jsr help_want
bcc help_done
cmp #1
beq help_det
jsr print_brief
jmp help_done
.help_det
jsr print_detail
.help_done
pla
tay
pla
tax
pla                      ; A=9 — never claim service 9
rts

\\ C=0 pass through. C=1 A=0 bare *HELP (brief). C=1 A=1 *HELP ONEROM.
.help_want
dey
.hw_sp
iny
lda (cmdptr),Y
cmp #32
beq hw_sp
cmp #13
beq hw_brief
ldx #0
.hw_on
lda onerom_topic,X
beq hw_end
sta &82
lda (cmdptr),Y
jsr upcase
cmp &82
bne hw_no
iny
inx
bne hw_on
.hw_end
lda (cmdptr),Y
cmp #32
bne hw_end2
iny
bne hw_end
.hw_end2
cmp #13
bne hw_no
lda #1
sec
rts
.hw_brief
lda #0
sec
rts
.hw_no
clc
rts

.onerom_topic
equs "ONEROM"
equb 0

.upcase
cmp #'a'
bcc up_out
cmp #'z'+1
bcs up_out
and #&DF
.up_out
rts

.print_brief
jsr osnewl
ldx #0
.pbh1
lda help_brief,X
beq pbh2
jsr osasci
inx
bne pbh1
.pbh2
rts

.print_detail
jsr osnewl
ldx #0
.pdh1
lda help_detail,X
beq pdh2
jsr osasci
inx
bne pdh1
.pdh2
rts

.help_brief
equs "OneROM 0.7.26"
equb 13
equs "  ONEROM"
equb 13
equb 0

.help_detail
equs "OneROM 0.7.26"
equb 13
equs "  ORSCAN (<V/B>) (<BANK>)"
equb 13
equs "  ORSWITCH (<BANK>) <n>"
equb 13
equs "  ORRECOVER (<BANK>)"
equb 13
equb 0

\\ ------------------------------------------------------------
\\ Service 4: all our names start with 'O'. Foreign commands
\\ (*TYPE / *LIST / …) must not write private WS or ZP &76-&88
\\ before MMFS (lower slot) sees the same (&F2),Y line.
.svc_cmd
stx z_own_tmp
sty z_cmdy_tmp
dey
.cmd_sksp
iny
lda (cmdptr),Y
cmp #32
beq cmd_sksp
jsr upcase
cmp #'O'
beq cmd_maybe
ldy z_cmdy_tmp
ldx z_own_tmp
lda #4
rts
.cmd_maybe
\\ First char O — only now arm workspace and match full names.
ldx z_own_tmp
lda pwsp,X
beq cmd_nows
bmi cmd_nows
sta z_wsp
lda z_own_tmp
ldx #wv_own
jsr var_put
lda z_cmdy_tmp
ldx #wv_cmdy
jsr var_put
jsr match_orswitch
bcc cmd_notsw
jmp do_orswitch           ; may RTS to MOS (no-op) or via RAM epi
.cmd_notsw
jsr match_orscan
bcc cmd_notsc
jsr do_orscan
ldx #wv_own
jsr var_get
tax
lda #0
rts
.cmd_notsc
jsr match_orrecover
bcc cmd_miss
jmp do_orrecover
.cmd_miss
ldx #wv_cmdy
jsr var_get
tay
ldx #wv_own
jsr var_get
tax
lda #4
rts
\\ No private page: BRK via &0100 (must not use z_wsp/z_stub).
.cmd_nows
lda #0
sta &0100
lda #&A5
sta &0101
ldx #0
.cmd_nw_lp
lda msg_nows,X
sta &0102,X
beq cmd_nw_go
inx
bne cmd_nw_lp
.cmd_nw_go
jmp &0100

.match_orscan
ldx #0
ldy z_cmdy_tmp
dey
.mo_sp
iny
lda (cmdptr),Y
cmp #32
beq mo_sp
.mo_lp
lda orscan_name,X
beq mo_end
sta &82
lda (cmdptr),Y
jsr upcase
cmp &82
bne mo_no
iny
inx
bne mo_lp
.mo_end
lda (cmdptr),Y
cmp #13
beq mo_yes
cmp #32
beq mo_yes
.mo_no
clc
rts
.mo_yes
sty z_cmdy_tmp
sec
rts

.match_orswitch
ldx #0
ldy z_cmdy_tmp
dey
.mw_sp
iny
lda (cmdptr),Y
cmp #32
beq mw_sp
.mw_lp
lda orswitch_name,X
beq mw_end
sta &82
lda (cmdptr),Y
jsr upcase
cmp &82
bne mw_no
iny
inx
bne mw_lp
.mw_end
lda (cmdptr),Y
cmp #13
beq mw_yes
cmp #32
beq mw_yes
.mw_no
clc
rts
.mw_yes
sty z_cmdy_tmp
sec
rts

.orscan_name
equs "ORSCAN"
equb 0
.orswitch_name
equs "ORSWITCH"
equb 0
.orrecover_name
equs "ORRECOVER"
equb 0

.match_orrecover
ldx #0
ldy z_cmdy_tmp
dey
.mr_sp
iny
lda (cmdptr),Y
cmp #32
beq mr_sp
.mr_lp
lda orrecover_name,X
beq mr_end
sta &82
lda (cmdptr),Y
jsr upcase
cmp &82
bne mr_no
iny
inx
bne mr_lp
.mr_end
lda (cmdptr),Y
cmp #13
beq mr_yes
cmp #32
beq mr_yes
.mr_no
clc
rts
.mr_yes
sty z_cmdy_tmp
sec
rts

\\ A=value, X=wv offset — scratch &84/&85 only (never &82/&83)
.var_put
sta &84
stx &85
lda #ws_vars
clc
adc &85
sta z_dst
lda z_wsp
sta z_dst+1
ldy #0
lda &84
sta (z_dst),Y
rts

\\ X=wv offset → A=value
.var_get
stx &85
lda #ws_vars
clc
adc &85
sta z_src
lda z_wsp
sta z_src+1
ldy #0
lda (z_src),Y
rts

.trace
jsr oswrch
rts

\\ ------------------------------------------------------------
\\ Clear per-command WS args (call after z_wsp reloaded).
.clear_cmd_state
lda #0
ldx #wv_haveb
jsr var_put
lda #0
ldx #wv_slot
jsr var_put
lda #0
ldx #wv_arg
jsr var_put
lda #0
ldx #wv_found
jsr var_put
lda #0
ldx #wv_ndev
jsr var_put
lda #0
ldx #wv_srv
jsr var_put
lda #0
ldx #wv_rflag
jsr var_put
lda #0
ldx #wv_brief
jsr var_put
lda z_own_tmp
ldx #wv_own
jsr var_put
rts

\\ Reload workspace page from MOS table (OSBYTE may smash &88).
.reload_wsp
ldx z_own_tmp
lda pwsp,X
bne rl_ok
jmp brk_nows
.rl_ok
sta z_wsp
rts

\\ *ORSCAN ([V|B]) ([BANK]) — V=verbose (default), B=brief (no image list).
\\ Mode first, then optional bank. Bare scans 0..3.
.do_orscan
jsr osnewl
ldx #0
.mk_lp
lda marker_txt,X
beq mk_done
jsr osasci
inx
bne mk_lp
.mk_done
jsr osnewl

jsr reload_wsp
\\ Temps on stack through OSBYTE: brief, haveb, bank
lda #0
sta &82                   ; haveb
sta &83                   ; bank
sta &84                   ; brief (0=V/default, 1=B)
jsr parse_scan_args
bcc sc_args_ok
lda #&A4
ldx #msg_syn MOD 256
ldy #msg_syn DIV 256
jmp raise_brk
.sc_args_ok
lda &84
pha
lda &82
pha
lda &83
pha

jsr osbyte_reset
jsr reload_wsp
jsr clear_cmd_state

pla
sta &83
pla
sta &82
pla
sta &84
lda &84
ldx #wv_brief
jsr var_put
lda &82
beq sc_all
lda &83
ldx #wv_slot
jsr var_put
lda #1
ldx #wv_haveb
jsr var_put

jsr install_stub
ldx #wv_slot
jsr var_get
jsr probe_bank
jsr pb_rc_via
beq sc_onehit
jmp brk_nodev
.sc_onehit
jsr report_bank
rts

.sc_all
jsr install_stub
lda #0
.scan_lp
pha
ldx #wv_slot
jsr var_put
jsr probe_bank
jsr pb_rc_via
bne scan_nx
jsr report_bank
ldx #wv_found
jsr var_get
clc
adc #1
ldx #wv_found
jsr var_put
.scan_nx
pla
cmp #3
beq scan_done
clc
adc #1
jmp scan_lp
.scan_done
ldx #wv_found
jsr var_get
bne scan_ok
jmp brk_nodev
.scan_ok
rts

\\ Parse [V|B] [bank] at z_cmdy_tmp → C=0 ok; &84 brief, &82 haveb, &83 bank.
\\ C=1 syntax error.
.parse_scan_args
ldy z_cmdy_tmp
dey
.psa_sc_sp
iny
lda (cmdptr),Y
cmp #32
beq psa_sc_sp
cmp #13
beq psa_sc_done
jsr upcase
cmp #'V'
beq psa_sc_v
cmp #'B'
beq psa_sc_b
\\ Digit or junk — try bank only (verbose)
jmp psa_sc_bank
.psa_sc_v
lda #0
sta &84
jmp psa_sc_mode
.psa_sc_b
lda #1
sta &84
.psa_sc_mode
iny
lda (cmdptr),Y
cmp #13
beq psa_sc_done
cmp #32
beq psa_sc_msp
\\ Mode must be alone or followed by space (not B2)
sec
rts
.psa_sc_msp
iny
lda (cmdptr),Y
cmp #32
beq psa_sc_msp
cmp #13
beq psa_sc_done
.psa_sc_bank
sty z_cmdy_tmp
lda &84                   ; parse_dec smashes &82/&84
pha
jsr parse_dec
sta &85                   ; bank candidate (C still from parse_dec)
pla
sta &84
lda &85
bcc psa_sc_trail          ; no digits — OK if mode-only or bare
cmp #16
bcc psa_sc_bok
sec
rts
.psa_sc_bok
sta &83
lda #1
sta &82
.psa_sc_trail
ldy z_cmdy_tmp
.psa_sc_tr
lda (cmdptr),Y
cmp #13
beq psa_sc_done
cmp #32
bne psa_sc_bad
iny
bne psa_sc_tr
.psa_sc_done
clc
rts
.psa_sc_bad
sec
rts

.marker_txt
equs "ORSCAN"
equb 0

\\ *ORRECOVER [bank] — bank required if >1 OneROM; reload boot image.
.do_orrecover
jsr reload_wsp
lda z_cmdy_tmp
ldx #wv_cmdy
jsr var_put
\ Optional bank only (no flash index)
lda #0
ldx #wv_haveb
jsr var_put
jsr parse_dec
bcc rec_nobank
cmp #16
bcc rec_bok
lda #&A4
ldx #msg_syn MOD 256
ldy #msg_syn DIV 256
jmp raise_brk
.rec_bok
pha
lda #1
ldx #wv_haveb
jsr var_put
pla
and #3
ldx #wv_slot
jsr var_put
\ trailing junk?
ldy z_cmdy_tmp
.rec_tr
lda (cmdptr),Y
cmp #13
beq rec_parsed
cmp #32
bne rec_syn
iny
bne rec_tr
.rec_syn
lda #&A4
ldx #msg_syn MOD 256
ldy #msg_syn DIV 256
jmp raise_brk
.rec_nobank
\ bare ORRECOVER — must be end of line
ldy z_cmdy_tmp
.rec_tr0
lda (cmdptr),Y
cmp #13
beq rec_parsed
cmp #32
bne rec_syn
iny
bne rec_tr0
.rec_parsed
ldx #wv_haveb
jsr var_get
pha
ldx #wv_slot
jsr var_get
pha

jsr osbyte_reset
jsr reload_wsp
jsr clear_cmd_state
ldx #wv_own
jsr var_get
sta z_own_tmp

jsr install_stub
pla
ldx #wv_slot
jsr var_put
pla
ldx #wv_haveb
jsr var_put

ldx #wv_own
jsr var_get
sta z_own_tmp

ldx #wv_haveb
jsr var_get
bne rec_gotbank
jsr count_devices
cmp #1
beq rec_one
bcc rec_nodev
lda #&A8
ldx #msg_needb MOD 256
ldy #msg_needb DIV 256
jmp raise_brk
.rec_nodev
jmp brk_nodev
.rec_one
jsr find_device
bcs rec_found
jmp brk_nodev
.rec_gotbank
\\ Explicit bank: do NOT probe first (M5 recover is one session).
\\ A prior detect+LOAD_AND_EXIT left the bus dirty for the next ENTER.
ldx #wv_slot
jsr var_get
cmp #4
bcc rec_found
lda #&A4
ldx #msg_syn MOD 256
ldy #msg_syn DIV 256
jmp raise_brk
.rec_found
\\ Op 3 recover via call_stub (double reset before ENTER in stub)
lda #8
sta &82
lda #3
sta &83
jsr pb_init_common
\\ Clear leave/aram so frcidle cannot reuse switch leftovers if identify
\\ aborts early — st_recover sets both before success.
lda #0
ldy #pb_leave
sta (z_pbp),Y
ldy #pb_aram
sta (z_pbp),Y
jsr call_stub
jsr set_ptrs
ldy #pb_rc
lda (z_pbp),Y
beq rec_ok
\\ Recover failed s=<step> rc=<rc>  (step in pb_clash)
ldx #0
.rec_fe
lda msg_recfail,X
beq rec_fe_d
jsr oswrch
inx
bne rec_fe
.rec_fe_d
lda #' '
jsr oswrch
lda #'s'
jsr oswrch
lda #'='
jsr oswrch
ldy #pb_clash
lda (z_pbp),Y
jsr print_dec
lda #' '
jsr oswrch
lda #'r'
jsr oswrch
lda #'c'
jsr oswrch
lda #'='
jsr oswrch
ldy #pb_rc
lda (z_pbp),Y
jsr print_dec
jsr osnewl
ldx #wv_own
jsr var_get
tax
lda #0
rts
.rec_ok
ldx #0
.rec_pr
lda msg_recok,X
beq rec_prd
jsr oswrch
inx
bne rec_pr
.rec_prd
jsr osnewl
ldx #wv_own
jsr var_get
tax
lda #0
rts

.msg_recok
equs "Recovered"
equb 0
.msg_recfail
equs "Recover failed"
equb 0

\\ *ORSWITCH [R] [bank] <n> — optional R; bank first; Need bank if >1.
.do_orswitch
jsr reload_wsp
\\ match_orswitch left z_cmdy_tmp after the name — keep in WS
lda z_cmdy_tmp
ldx #wv_cmdy
jsr var_put
jsr parse_sw_args
bcs sw_parsed
lda #&A4
ldx #msg_syn MOD 256
ldy #msg_syn DIV 256
jmp raise_brk
.sw_parsed
\\ Stack haveb, slot, arg — nothing live in ZP across OSBYTE/stub
ldx #wv_haveb
jsr var_get
pha
ldx #wv_slot
jsr var_get
pha
ldx #wv_arg
jsr var_get
pha
ldx #wv_rflag
jsr var_get
pha

jsr osbyte_reset
jsr reload_wsp
jsr clear_cmd_state
ldx #wv_own
jsr var_get
sta z_own_tmp

jsr install_stub
\\ Restore args AFTER install_stub (≤0.7.5 stubvec overlapped haveb)
pla
ldx #wv_rflag
jsr var_put
pla
ldx #wv_arg
jsr var_put
pla
ldx #wv_slot
jsr var_put
pla
ldx #wv_haveb
jsr var_put

ldx #wv_own
jsr var_get
sta z_own_tmp

ldx #wv_haveb
jsr var_get
bne sw_gotbank

\\ Always recount on 0..3 this call — never trust a prior scan
jsr count_devices
cmp #1
beq sw_one
bcc sw_nodev2
lda #&A8
ldx #msg_needb MOD 256
ldy #msg_needb DIV 256
jmp raise_brk
.sw_nodev2
jmp brk_nodev
.sw_one
jsr find_device
bcs sw_found
jmp brk_nodev
.sw_gotbank
\\ Slot already lowest-alias (bank AND 3) from parse
ldx #wv_slot
jsr var_get
cmp #4
bcc sw_bokr
lda #&A4
ldx #msg_syn MOD 256
ldy #msg_syn DIV 256
jmp raise_brk
.sw_bokr
jsr probe_bank
jsr pb_rc_via
beq sw_found
jmp brk_nodev
.sw_found

\\ Detect: same pb preamble as ORSCAN probe (op 0, retr 8)
\\ leave kept from probe_bank's session / prior leave
lda #8
sta &82
lda #0
sta &83
jsr pb_init_common
jsr call_stub
jsr set_ptrs
ldy #pb_rc
lda (z_pbp),Y
beq sw_detok
jmp brk_nodev
.sw_detok

ldy #18
lda (z_pbp),Y
ldx #wv_tot
jsr var_put
ldy #pb_served
lda (z_pbp),Y
ldx #wv_srv
jsr var_put

\\ Range: need arg < tot
ldx #wv_arg
jsr var_get
sta &84
ldx #wv_tot
jsr var_get
cmp &84
beq sw_rg
bcc sw_rg
jmp sw_inrange
.sw_rg
lda #&A7
ldx #msg_range MOD 256
ldy #msg_range DIV 256
jmp raise_brk
.sw_inrange

\\ Fetch target flash rom_type (op 1); compare to served rtype.
lda #8
sta &82
lda #1
sta &83
jsr pb_init_common
ldx #wv_arg
jsr var_get
ldy #pb_arg
sta (z_pbp),Y
jsr call_stub
jsr set_ptrs
ldy #pb_rc
lda (z_pbp),Y
bne sw_type_skip
ldy #pb_rtype
lda (z_pbp),Y
cmp #&FF
beq sw_type_skip
sta &84
ldy #pb_ftype
lda (z_pbp),Y
cmp #&FF
beq sw_type_skip
cmp &84
beq sw_type_ok
\\ Mismatch: R → no RBCP boot-slot; else refuse without LOAD
ldx #wv_rflag
jsr var_get
bne sw_r_miss
jmp print_incomp_pre
.sw_r_miss
jmp print_no_rbcp_boot
.sw_type_ok
.sw_type_skip

\\ No-op if already served
ldx #wv_arg
jsr var_get
sta &84
ldx #wv_srv
jsr var_get
cmp #&FF
beq sw_do
cmp &84
bne sw_do
jmp sw_noop
.sw_do
\\ Warn only when switching the command ROM's own socket
ldx #wv_slot
jsr var_get
and #3
sta &84
ldx #wv_own
jsr var_get
and #3
cmp &84
bne sw_nowarn
jsr set_ptrs
lda #msg_leave MOD 256
sta z_src
lda #msg_leave DIV 256
sta z_src+1
jsr copy_str_ram
jsr print_name_ram
.sw_nowarn

\\ Prefill success text in name buf (used if own-bank switch leaves ROM)
jsr set_ptrs
lda #msg_swok MOD 256
sta z_src
lda #msg_swok DIV 256
sta z_src+1
jsr copy_str_ram
ldy #0
.sw_mslen
lda (z_namep),Y
beq sw_msd
iny
bne sw_mslen
.sw_msd
sty &82
ldx #wv_arg
jsr var_get
jsr put_dec_name
lda #0
ldy &82
sta (z_namep),Y

\\ Op 2 via call_stub (M5b ENTER path).
ldx #wv_arg
jsr var_get
pha
lda #8
sta &82                   ; retries (same family as detect)
lda #2
sta &83                   ; op = switch
jsr pb_init_common
pla
ldy #pb_arg
sta (z_pbp),Y
\\ Own socket: after success the command image is gone — print from RAM.
ldx #wv_slot
jsr var_get
and #3
sta &84
ldx #wv_own
jsr var_get
and #3
cmp &84
bne sw_other
jsr install_epi
jsr call_stub
jsr set_ptrs
ldy #pb_rc
lda (z_pbp),Y
beq sw_own_ok
jmp print_fail_rbcp       ; fail restores leave=served; ROM still us
.sw_own_ok
\\ Jump to epi_pr in WS (skip epi's stub JSR — already done)
lda #ws_epi MOD 256
clc
adc #(epi_pr - epi_src)
sta &86
lda z_wsp
adc #ws_epi DIV 256
sta &87
jmp (&86)
.sw_other
jsr call_stub
jsr set_ptrs
ldy #pb_rc
lda (z_pbp),Y
beq sw_ok_print
jmp print_fail_rbcp
.sw_ok_print
jsr print_name_ram
ldx #wv_own
jsr var_get
tax
lda #0
rts

.sw_noop
jsr set_ptrs
lda #msg_noop MOD 256
sta z_src
lda #msg_noop DIV 256
sta z_src+1
jsr copy_str_ram
\\ append index then print
ldy #0
.sw_nolen
lda (z_namep),Y
beq sw_nod
iny
bne sw_nolen
.sw_nod
sty &82
ldx #wv_arg
jsr var_get
jsr put_dec_name
lda #0
ldy &82
sta (z_namep),Y
jsr print_name_ram
ldx z_own_tmp
lda #0
rts

.msg_syn
equs "Syntax"
equb 0
.msg_range
equs "Out of range"
equb 0
.msg_needb
equs "Need bank"
equb 0
.msg_leave
equs "Leaving command image"
equb 0
.msg_noop
equs "Already "
equb 0
.msg_swok
equs "Switched "
equb 0

\\ Copy NUL-string from (z_src) ROM into (z_namep) under SEI.
.copy_str_ram
sei
ldy #0
.csr_lp
lda (z_src),Y
sta (z_namep),Y
beq csr_d
iny
cpy #31
bne csr_lp
lda #0
sta (z_namep),Y
.csr_d
cli
rts

\\ Print (z_namep) from RAM + newline
.print_name_ram
ldy #0
.pnr_lp
lda (z_namep),Y
beq pnr_d
jsr osasci
iny
cpy #32
bne pnr_lp
.pnr_d
jsr osnewl
rts

\\ Parse unsigned decimal at z_cmdy_tmp → A, C=1 if ≥1 digit.
\\ Accepts end-of-line CR or trailing spaces only.
.parse_dec
ldy z_cmdy_tmp
lda #0
sta &82                   ; digit count
sta &84                   ; value
.pd_sp
lda (cmdptr),Y
cmp #32
bne pd_st
iny
bne pd_sp
.pd_st
cmp #13
beq pd_eol
cmp #'0'
bcc pd_bad
cmp #'9'+1
bcs pd_bad
.pd_lp
lda (cmdptr),Y
cmp #'0'
bcc pd_end
cmp #'9'+1
bcs pd_end
and #15
sta &85
lda &84
cmp #26
bcs pd_bad
asl A
sta &83
asl A
asl A
clc
adc &83
clc
adc &85
bcs pd_bad
sta &84
inc &82
iny
bne pd_lp
.pd_end
\\ Stop after digits — do NOT require EOL (allows "bank n").
lda &82
beq pd_bad
.pd_ok
sty z_cmdy_tmp
lda &84
sec
rts
.pd_eol
lda &82
beq pd_bad
bne pd_ok
.pd_bad
clc
lda #0
rts

\\ ORSWITCH: one number → n; two → bank then n (whitespace between).
\\ Bank 0..15 accepted; stored as lowest alias (bank AND 3).
\\ var_put destroys Y and &84 — park first value + Y in WS (wv_found/wv_i)
\\ across puts (those vars are free during parse).
.parse_sw_args
lda #0
ldx #wv_haveb
jsr var_put
lda #0
ldx #wv_rflag
jsr var_put
ldy z_cmdy_tmp
.psa_sk
lda (cmdptr),Y
cmp #32
bne psa_rlook
iny
bne psa_sk
.psa_rlook
lda (cmdptr),Y
jsr upcase
cmp #'R'
bne psa_go
iny
lda (cmdptr),Y
cmp #32
beq psa_rsp
cmp #13
beq psa_badj
cmp #'0'
bcc psa_badj
cmp #'9'+1
bcs psa_badj
jmp psa_rdig
.psa_badj
jmp psa_bad
.psa_rsp
iny
lda (cmdptr),Y
cmp #32
beq psa_rsp
.psa_rdig
sty z_cmdy_tmp            ; park cursor; var_put zeros Y
lda #1
ldx #wv_rflag
jsr var_put
.psa_go
jsr parse_dec
bcc psa_badj
\\ first value → wv_found; Y cursor → wv_cmdy / z_cmdy_tmp after peek
ldx #wv_found
jsr var_put
ldy z_cmdy_tmp
.psa_sp
lda (cmdptr),Y
cmp #32
bne psa_peek
iny
bne psa_sp
.psa_peek
cmp #13
beq psa_one
cmp #'0'
bcc psa_badj
cmp #'9'+1
bcs psa_badj
\\ Two args: save Y first (var_put zeros Y — 0.7.5 Syntax root cause)
sty z_cmdy_tmp
tya
ldx #wv_cmdy
jsr var_put
ldx #wv_found
jsr var_get
cmp #16
bcs psa_badj
and #3
ldx #wv_slot
jsr var_put
lda #1
ldx #wv_haveb
jsr var_put
ldx #wv_cmdy
jsr var_get
sta z_cmdy_tmp
jsr parse_dec
bcc psa_badj
ldx #wv_arg
jsr var_put
\\ parse_dec advanced z_cmdy_tmp past n. var_put zeros Y — reload.
lda z_cmdy_tmp
ldx #wv_cmdy
jsr var_put
ldy z_cmdy_tmp
.psa_tr
lda (cmdptr),Y
cmp #13
beq psa_ok2
cmp #32
bne psa_badj
iny
bne psa_tr
.psa_ok2
sec
rts
.psa_bad
clc
rts
.psa_badj2
jmp psa_bad
.psa_one
\\ Single arg = n. Y at CR/spaces; first value in wv_found.
.psa_tr1
lda (cmdptr),Y
cmp #13
beq psa_oneok
cmp #32
bne psa_badj2
iny
bne psa_tr1
.psa_oneok
ldx #wv_found
jsr var_get
ldx #wv_arg
jsr var_put
sec
rts

\\ Find first OneROM in banks 0..3 → A=bank, C=1; wv_slot set
.find_device
lda #0
.fd_lp
pha
ldx #wv_slot
jsr var_put
jsr probe_bank
jsr pb_rc_via
beq fd_hit
pla
cmp #3
beq fd_miss
clc
adc #1
jmp fd_lp
.fd_hit
pla
sec
rts
.fd_miss
clc
rts

\\ Count OneROMs on banks 0..3 every call → A=count.
\\ Count lives in wv_ndev — var_put smashes &84.
.count_devices
lda #0
ldx #wv_ndev
jsr var_put
lda #0
.cd_lp
pha
ldx #wv_slot
jsr var_put
jsr probe_bank
jsr pb_rc_via
bne cd_nx
ldx #wv_ndev
jsr var_get
clc
adc #1
ldx #wv_ndev
jsr var_put
.cd_nx
jsr reload_wsp            ; stub clobbered &70-&8F; rest70 should have
                          ; restored z_wsp — re-verify from pwsp anyway
pla
cmp #3
beq cd_done
clc
adc #1
jmp cd_lp
.cd_done
ldx #wv_ndev
jsr var_get
rts

\\ Copy RAM epilogue and patch the JSR to the in-epi trampoline.
.install_epi
lda #ws_epi MOD 256
sta z_dst
lda z_wsp
clc
adc #ws_epi DIV 256
sta z_dst+1
lda #epi_src MOD 256
sta z_src
lda #epi_src DIV 256
sta z_src+1
ldy #0
.ie_lp
lda (z_src),Y
sta (z_dst),Y
iny
cpy #epi_len
bne ie_lp
\\ Patch JSR at epi_jsr → trampoline in WS
lda #ws_epi MOD 256
clc
adc #(epi_tramp - epi_src)
ldy #(epi_jsr - epi_src + 1)
sta (z_dst),Y
iny
lda z_wsp
adc #ws_epi DIV 256
sta (z_dst),Y
rts

\\ Append decimal A to (z_namep) at index &82
.put_dec_name
sta &84
cmp #10
bcc pdn1
ldx #0
lda &84
.pdnt
cmp #10
bcc pdntd
sbc #10
inx
bne pdnt
.pdntd
sta &84
txa
ora #'0'
ldy &82
sta (z_namep),Y
iny
sty &82
.pdn1
lda &84
ora #'0'
ldy &82
sta (z_namep),Y
iny
sty &82
rts

\\ RAM epilogue: MOS + ZP + prefilled name. Relative branches only.
.epi_src
.epi_jsr
jsr &0000                 ; patched → epi_tramp in WS
ldy #pb_rc
lda (z_pbp),Y
bne epi_fail
ldy #0
.epi_pr
lda (z_namep),Y
beq epi_prd
jsr osasci
iny
cpy #32
bne epi_pr
.epi_prd
jsr osnewl
.epi_exit
ldx z_own_tmp
lda #0
rts                       ; → MOS
.epi_fail
\\ Immediate chars only — may run with command ROM paged out.
lda #'F'
jsr oswrch
lda #'a'
jsr oswrch
lda #'i'
jsr oswrch
lda #'l'
jsr oswrch
lda #' '
jsr oswrch
ldy #pb_rc
lda (z_pbp),Y
cmp #6
beq epi_fe
cmp #9
beq epi_fl
cmp #10
beq epi_fs
ora #'0'
jsr oswrch
clc
bcc epi_fb
.epi_fe
lda #'E'
jsr oswrch
lda #'N'
jsr oswrch
lda #'T'
jsr oswrch
lda #'E'
jsr oswrch
lda #'R'
jsr oswrch
clc
bcc epi_fb
.epi_fl
lda #'L'
jsr oswrch
lda #'O'
jsr oswrch
lda #'A'
jsr oswrch
lda #'D'
jsr oswrch
clc
bcc epi_fb
.epi_fs
lda #'S'
jsr oswrch
lda #'W'
jsr oswrch
.epi_fb
lda #' '
jsr oswrch
lda #'b'
jsr oswrch
lda #ws_vars + wv_slot
sta &76
lda z_wsp
sta &77
ldy #0
lda (&76),Y
ora #'0'
jsr oswrch
lda #' '
jsr oswrch
lda #'r'
jsr oswrch
lda #'c'
jsr oswrch
lda #'='
jsr oswrch
ldy #pb_clash
lda (z_pbp),Y
ora #'0'
jsr oswrch
jsr osnewl
lda #ws_vars + wv_own
sta &76
lda z_wsp
sta &77
ldy #0
lda (&76),Y
tax
lda #0
rts
.epi_tramp
jmp (z_stub)
.epi_end
epi_len = epi_end - epi_src

\\ Fail after call_stub. LOAD type mismatch -> Incompatible image.
\\ Else Fail ENTER/LOAD/SW bN rc=n [s=ram,flash].
.print_fail_rbcp
jsr set_ptrs
ldy #pb_rc
lda (z_pbp),Y
cmp #9
bne pf_std
ldy #pb_clash
lda (z_pbp),Y
cmp #3
bne pf_std
ldy #pb_rtype
lda (z_pbp),Y
cmp #&FF
beq pf_std
sta &84
ldy #pb_ftype
lda (z_pbp),Y
cmp #&FF
beq pf_std
cmp &84
beq pf_std
ldx #0
.pf_im
lda m_incomp,X
beq pf_im_d
jsr oswrch
inx
bne pf_im
.pf_im_d
lda #' '
jsr oswrch
lda #'b'
jsr oswrch
ldx #wv_slot
jsr var_get
jsr print_dec
lda #' '
jsr oswrch
lda #'('
jsr oswrch
ldy #pb_rtype
lda (z_pbp),Y
jsr print_hex2
lda #'/'
jsr oswrch
ldy #pb_ftype
lda (z_pbp),Y
jsr print_hex2
lda #')'
jsr oswrch
jmp pf_done
.pf_std
lda #'F'
jsr oswrch
lda #'a'
jsr oswrch
lda #'i'
jsr oswrch
lda #'l'
jsr oswrch
lda #' '
jsr oswrch
ldy #pb_rc
lda (z_pbp),Y
cmp #6
beq pf_fe
cmp #9
beq pf_fl
cmp #10
beq pf_fs
jsr print_dec
jmp pf_fb
.pf_fe
lda #'E'
jsr oswrch
lda #'N'
jsr oswrch
lda #'T'
jsr oswrch
lda #'E'
jsr oswrch
lda #'R'
jsr oswrch
jmp pf_fb
.pf_fl
lda #'L'
jsr oswrch
lda #'O'
jsr oswrch
lda #'A'
jsr oswrch
lda #'D'
jsr oswrch
jmp pf_fb
.pf_fs
lda #'S'
jsr oswrch
lda #'W'
jsr oswrch
.pf_fb
lda #' '
jsr oswrch
lda #'b'
jsr oswrch
ldx #wv_slot
jsr var_get
jsr print_dec
lda #' '
jsr oswrch
lda #'r'
jsr oswrch
lda #'c'
jsr oswrch
lda #'='
jsr oswrch
ldy #pb_clash
lda (z_pbp),Y
jsr print_dec
ldy #pb_rc
lda (z_pbp),Y
cmp #9
beq pf_sf
cmp #10
beq pf_sf
jmp pf_done
.pf_sf
lda #' '
jsr oswrch
lda #'s'
jsr oswrch
lda #'='
jsr oswrch
ldy #pb_sram
lda (z_pbp),Y
jsr print_dec
lda #','
jsr oswrch
ldy #pb_sflash
lda (z_pbp),Y
jsr print_dec
.pf_done
jsr osnewl
ldx #wv_own
jsr var_get
tax
lda #0
rts

.m_incomp
equs "Incompatible image"
equb 0

\ A = byte -> two hex digits (clobbers A)
.print_hex2
pha
lsr A
lsr A
lsr A
lsr A
jsr ph_nib
pla
and #&0F
.ph_nib
cmp #10
bcc ph_d
clc
adc #('A'-10)
jmp oswrch
.ph_d
ora #'0'
jmp oswrch

.pb_rc_via
jsr set_ptrs
ldy #pb_rc
lda (z_pbp),Y
rts

\\ Pre-check refuse (no device LOAD). Incompatible image bN (RT/FT)
.print_incomp_pre
ldx #0
.pip_m
lda m_incomp,X
beq pip_md
jsr oswrch
inx
bne pip_m
.pip_md
lda #' '
jsr oswrch
lda #'b'
jsr oswrch
ldx #wv_slot
jsr var_get
jsr print_dec
lda #' '
jsr oswrch
lda #'('
jsr oswrch
jsr set_ptrs
ldy #pb_rtype
lda (z_pbp),Y
jsr print_hex2
lda #'/'
jsr oswrch
ldy #pb_ftype
lda (z_pbp),Y
jsr print_hex2
lda #')'
jsr oswrch
jsr osnewl
ldx #wv_own
jsr var_get
tax
lda #0
rts

\\ ORSWITCH R: boot-slot persist not in RBCP — USB only.
.print_no_rbcp_boot
ldx #0
.pnrb
lda m_norbcp,X
beq pnrb_d
jsr oswrch
inx
bne pnrb
.pnrb_d
jsr osnewl
ldx #wv_own
jsr var_get
tax
lda #0
rts

.m_norbcp
equs "No RBCP boot"
equb 0


\\ Light tidy only — avoid heavy OSBYTE that confuses the VDU path.
.osbyte_reset
lda #15
ldx #1
ldy #0
jsr osbyte
rts

.install_stub
lda #ws_stub
sta z_dst
lda z_wsp
sta z_dst+1
lda #stub_src MOD 256
sta z_src
lda #stub_src DIV 256
sta z_src+1
lda #stub_len MOD 256
sta &7E
lda #stub_len DIV 256
sta &7F
.ic_lp
lda &7E
ora &7F
beq ic_reloc
ldy #0
lda (z_src),Y
sta (z_dst),Y
inc z_src
bne ic_s
inc z_src+1
.ic_s
inc z_dst
bne ic_d
inc z_dst+1
.ic_d
lda &7E
bne ic_l
dec &7F
.ic_l
dec &7E
jmp ic_lp

.ic_reloc
lda #ws_stub
sta z_dst
lda z_wsp
sta z_dst+1
\\ store stub entry vector in WS (not inside zpsav)
lda #ws_stubvec
sta z_pbp
lda z_wsp
sta z_pbp+1
ldy #0
lda #ws_stub
sta (z_pbp),Y
iny
lda z_wsp
sta (z_pbp),Y

lda #stub_len MOD 256
sta &7E
lda #stub_len DIV 256
sta &7F
.rl_lp
lda &7E
ora &7F
bne rl_go
jmp rl_done
.rl_go
lda &7E
cmp #3
lda &7F
sbc #0
bcs rl_go2
jmp rl_done
.rl_go2
ldy #0
lda (z_dst),Y
cmp #&20
beq rl_try
cmp #&4C
beq rl_try
cmp #&AD
beq rl_try
cmp #&8D
beq rl_try
cmp #&BD
beq rl_try
cmp #&9D
beq rl_try
.rl_next
jsr rl_bump
jmp rl_lp
.rl_try
iny
lda (z_dst),Y
sta &82                   ; not &80 — that is z_own_tmp
iny
lda (z_dst),Y
sta &83                   ; not &81 — that is z_cmdy_tmp
lda &83
cmp #stub_src DIV 256
bcc rl_adv3
bne rl_endchk
lda &82
cmp #stub_src MOD 256
bcc rl_adv3
.rl_endchk
lda &83
cmp #stub_end DIV 256
bcc rl_apply
bne rl_adv3
lda &82
cmp #stub_end MOD 256
bcs rl_adv3
.rl_apply
sec
lda &82
sbc #stub_src MOD 256
sta &82
lda &83
sbc #stub_src DIV 256
sta &83
clc
lda &82
adc #ws_stub
sta &82
lda &83
adc z_wsp
sta &83
ldy #1
lda &82
sta (z_dst),Y
iny
lda &83
sta (z_dst),Y
.rl_adv3
jsr rl_bump
jsr rl_bump
jsr rl_bump
jmp rl_lp
.rl_done
rts

.rl_bump
inc z_dst
bne rb1
inc z_dst+1
.rb1
lda &7E
bne rb2
dec &7F
.rb2
dec &7E
rts

\\ Rebuild pb/name/stub pointers from z_wsp (ZP &8A-&8F).
.set_ptrs
lda #ws_pb
sta z_pbp
lda z_wsp
sta z_pbp+1
lda #ws_name
sta z_namep
lda z_wsp
sta z_namep+1
lda #ws_stubvec
sta z_src
lda z_wsp
sta z_src+1
ldy #0
lda (z_src),Y
sta z_stub
iny
lda (z_src),Y
sta z_stub+1
rts

\\ Save/restore &70-&8F; pointer in &AE/&AF (outside that range).
.save70
lda #ws_zpsav
sta &AE
lda z_wsp
sta &AF
ldx #0
.sv1
lda &70,X
ldy #0
sta (&AE),Y
inc &AE
bne sv2
inc &AF
.sv2
inx
cpx #32
bne sv1
rts

.rest70
lda #ws_zpsav
sta &AE
lda z_wsp
sta &AF
ldx #0
.rs1
ldy #0
lda (&AE),Y
sta &70,X
inc &AE
bne rs2
inc &AF
.rs2
inx
cpx #32
bne rs1
rts

.call_stub
jsr set_ptrs
jsr save70
jsr set_ptrs              ; live pbp/namep/stub for the call
\\ z_wsp (&88) indexes rest70 — must survive stub even if &70-&8F trashed.
\\ Keep page + own on the CPU stack across the call.
lda z_wsp
pha
lda z_own_tmp
pha
jsr do_stub
pla
sta z_own_tmp
pla
sta z_wsp
jsr rest70
jsr set_ptrs
rts

.do_stub
jmp (z_stub)

\\ ------------------------------------------------------------
\\ Shared RBCP pb preamble (ORSCAN probe and ORSWITCH must match).
\\ A=op, &82=retr (3 probe / 8 switch). Slot/arg already in WS.
\\ Does not alter pb_leave (switch keeps served from detect).
.pb_init_common
jsr set_ptrs
ldy #pb_rc
lda #&FF
sta (z_pbp),Y
ldy #pb_slot
ldx #wv_slot
jsr var_get
sta (z_pbp),Y
ldy #pb_op
lda &83                   ; op passed in &83
sta (z_pbp),Y
ldy #pb_poll
lda #&C0
sta (z_pbp),Y
ldy #pb_retr
lda &82                   ; retries
sta (z_pbp),Y
ldy #pb_comp
lda #&BB
sta (z_pbp),Y
ldy #pb_ok
lda #&CC
sta (z_pbp),Y
ldy #pb_clash
lda #0
sta (z_pbp),Y
rts

\\ Probe one bank: op 0 → proto/type/boot/served/aram in pb
\\ Ends with LOAD_AND_EXIT of served (else boot) so the command
\\ image is restored when the probed bank is our own OneROM.
.probe_bank
jsr set_ptrs
ldy #pb_leave
lda #&FF
sta (z_pbp),Y
lda #3
sta &82                   ; retries
lda #0
sta &83                   ; op = detect
jsr pb_init_common
jmp call_stub

.report_bank
jsr set_ptrs
jsr osnewl
ldx #0
.rb_m1
lda m_bank,X
beq rb_m1d
jsr osasci
inx
bne rb_m1
.rb_m1d
ldx #wv_slot
jsr var_get
jsr print_dec
ldx #0
.rb_m2
lda m_proto,X
beq rb_m2d
jsr osasci
inx
bne rb_m2
.rb_m2d
ldy #pb_pmaj
lda (z_pbp),Y
jsr print_dec
lda #'.'
jsr oswrch
ldy #pb_pmin
lda (z_pbp),Y
jsr print_dec
lda #'.'
jsr oswrch
ldy #pb_ppat
lda (z_pbp),Y
jsr print_dec
jsr osnewl
\\ Verbose: image list before Boot line. Brief (wv_brief=1): skip list.
ldx #wv_brief
jsr var_get
bne rb_status
jsr list_names
.rb_status
ldx #0
.rb_m3
lda m_boot,X
beq rb_m3d
jsr osasci
inx
bne rb_m3
.rb_m3d
ldy #pb_boot
lda (z_pbp),Y
cmp #&FF
bne rb_bv
lda #0
.rb_bv
jsr print_dec
ldx #0
.rb_m4
lda m_cur,X
beq rb_m4d
jsr osasci
inx
bne rb_m4
.rb_m4d
jsr cur_slot
jsr print_dec
ldx #0
.rb_m5
lda m_ram,X
beq rb_m5d
jsr osasci
inx
bne rb_m5
.rb_m5d
ldy #pb_aram
lda (z_pbp),Y
cmp #&FF
bne rb_rv
lda #0
.rb_rv
jsr print_dec
jsr osnewl
rts

.cur_slot
ldy #pb_ppat
lda (z_pbp),Y
cmp #5
bcc cs_boot
ldy #pb_served
lda (z_pbp),Y
cmp #&FF
beq cs_boot
rts
.cs_boot
ldy #pb_boot
lda (z_pbp),Y
cmp #&FF
bne cs_out
lda #0
.cs_out
rts

.m_bank
equs "Bank "
equb 0
.m_proto
equs " proto "
equb 0
.m_boot
equs "Boot "
equb 0
.m_cur
equs " current "
equb 0
.m_ram
equs " ram "
equb 0

\\ After detect, pb has info. Use GET_FLASH_SLOT_INFO_ALL whole_count
\\ from a fresh op0 which left data? Op0 copies total into pb via ram path.
\\ Simpler: op0 stores total_count at pb+18 and we fetch each name with op1.
\\ For 0.6.4: op0 also writes total to pb_arg area — see stub.
\\ List: for i=0..total-1 print name from op1

\\ List flash names. Index/count in WS (wv_i/wv_tot) so var_get cannot
\\ smash them. Hard cap 16 regardless of device total_count.
.list_names
jsr set_ptrs
ldy #18                  ; pb+18 = total_count from stub
lda (z_pbp),Y
bne ln_have
jmp ln_done
.ln_have
cmp #17
bcc ln_tot
lda #16
.ln_tot
ldx #wv_tot
jsr var_put
lda #0
ldx #wv_i
jsr var_put
.ln_lp
ldx #wv_i
jsr var_get
sta &84
ldx #wv_tot
jsr var_get
cmp &84
beq ln_done
bcc ln_done
\\ hard cap: stop if index >= 16
lda &84
cmp #16
bcc ln_go
jmp ln_done
.ln_go
jsr set_ptrs
ldy #pb_slot
ldx #wv_slot
jsr var_get
sta (z_pbp),Y
ldy #pb_op
lda #1
sta (z_pbp),Y
ldy #pb_arg
lda &84                  ; current index
sta (z_pbp),Y
ldy #pb_poll
lda #&C0
sta (z_pbp),Y
ldy #pb_retr
lda #3
sta (z_pbp),Y
jsr call_stub
jsr set_ptrs
ldy #pb_rc
lda (z_pbp),Y
beq ln_ok
jmp ln_done
.ln_ok
lda #' '
jsr oswrch
ldx #wv_i
jsr var_get
jsr print_dec
lda #' '
jsr oswrch
ldy #pb_ftype
lda (z_pbp),Y
jsr print_hex2
lda #' '
jsr oswrch
ldy #0
.ln_nm
lda (z_namep),Y
beq ln_nmd
jsr osasci
iny
cpy #30
bne ln_nm
.ln_nmd
jsr osnewl
ldx #wv_i
jsr var_get
clc
adc #1
ldx #wv_i
jsr var_put
jmp ln_lp
.ln_done
rts

.print_dec
sta &80                  ; scratch (z_own_tmp idle during list)
cmp #10
bcc pd1
cmp #100
bcc pd2
ldx #0
.pdh
cmp #100
bcc pdhd
sbc #100
inx
bne pdh
.pdhd
sta &80
txa
ora #'0'
jsr oswrch
lda &80
.pd2
ldx #0
.pdt
cmp #10
bcc pdtd
sbc #10
inx
bne pdt
.pdtd
sta &80
txa
ora #'0'
jsr oswrch
lda &80
.pd1
ora #'0'
jsr oswrch
rts

.brk_nodev
lda #&A0
ldx #msg_nodev MOD 256
ldy #msg_nodev DIV 256
jmp raise_brk
.brk_nows
lda #&A5
ldx #msg_nows MOD 256
ldy #msg_nows DIV 256
jmp raise_brk

.msg_nodev
equs "No One ROM"
equb 0
.msg_nows
equs "No workspace"
equb 0

\\ Copy BRK+errno+text+0 into WS RAM, then JMP there.
\\ MOS BRK handler pages the LANGUAGE ROM before printing — text must
\\ not live in our sideways ROM.
.raise_brk
sta &84
stx z_src
sty z_src+1
lda #ws_brk MOD 256
sta z_dst
lda z_wsp
clc
adc #ws_brk DIV 256
sta z_dst+1
sei
ldy #0
lda #0                  ; BRK opcode
sta (z_dst),Y
iny
lda &84                 ; errno
sta (z_dst),Y
iny
.rbk
sty &85
ldy #0
lda (z_src),Y           ; from our ROM while SEI (F4 still us)
ldy &85
sta (z_dst),Y
beq rbk_go
inc z_src
bne rbk1
inc z_src+1
.rbk1
iny
cpy #40
bcc rbk
lda #0
sta (z_dst),Y
.rbk_go
cli
lda z_dst
sta z_stub
lda z_dst+1
sta z_stub+1
jmp (z_stub)

\\ ============================================================
\\ RAM stub — must fit in WS from ws_stub to end of 2 pages
\\ (&60..&1FF = &1A0 = 416 bytes). Keep lean.
\\ ============================================================
.stub_src

.stub_entry
sei
ldy #pb_savf4
lda romsel
sta (z_pbp),Y
ldy #pb_slot
lda (z_pbp),Y
jsr pgrom
lda #0
ldy #pb_sess
sta (z_pbp),Y
lda #&FF
ldy #pb_rc
sta (z_pbp),Y
jsr rbcp_reset
ldy #pb_op
lda (z_pbp),Y
cmp #3
bne st_skipd
jsr long_pause
jsr rbcp_reset
.st_skipd
jsr chksent
jsr do_enter
bcc st_ok
\\ X = ENTER subcode. Recover: clash=step1, h02=subcode, rc=11.
txa
ldy #pb_h02
sta (z_pbp),Y
ldy #pb_op
lda (z_pbp),Y
cmp #3
bne st_ent6
lda #1                   ; step = ENTER
ldy #pb_clash
sta (z_pbp),Y
lda #11
bne st_entrc
.st_ent6
ldy #pb_h02
lda (z_pbp),Y            ; subcode back into clash (switch Fail text)
ldy #pb_clash
sta (z_pbp),Y
lda #6
.st_entrc
ldy #pb_rc
sta (z_pbp),Y
jmp stub_done
.st_ok
lda #1
ldy #pb_sess
sta (z_pbp),Y
ldy #pb_op
lda (z_pbp),Y
beq st_detect
cmp #1
beq st_one_j
cmp #2
beq st_sw_j
cmp #3
beq st_rec_j
lda #3
ldy #pb_rc
sta (z_pbp),Y
jmp stub_done
.st_one_j
jmp st_one
.st_sw_j
jmp st_switch
.st_rec_j
jmp st_recover

.st_detect
\\ GET_PROTOCOL_VERSION
lda #1
sta &70
lda #6
sta &71
lda #0
jsr issue_cmd
bcc sd_p
.sd_failx
txa
ldy #pb_rc
sta (z_pbp),Y
jmp stub_done
.sd_p
lda &8108
ldy #pb_pmaj
sta (z_pbp),Y
lda &8109
ldy #pb_pmin
sta (z_pbp),Y
lda &810A
ldy #pb_ppat
sta (z_pbp),Y
ldy #pb_pmaj
lda (z_pbp),Y
bne sd_badp
ldy #pb_pmin
lda (z_pbp),Y
cmp #1
bne sd_badp
jmp sd_type
.sd_badp
lda #4
ldy #pb_rc
sta (z_pbp),Y
jmp stub_done
.sd_type
lda #1
sta &70
lda #4
sta &71
lda #0
jsr issue_cmd
bcs sd_failx
lda &8108
cmp #'O'
bne sd_badt
lda &8109
cmp #'n'
bne sd_badt
lda &810A
cmp #'e'
bne sd_badt
lda &810B
cmp #' '
bne sd_badt
lda &810C
cmp #'R'
bne sd_badt
lda &810D
cmp #'O'
bne sd_badt
lda &810E
cmp #'M'
bne sd_badt
lda &810F
bne sd_badt
jmp sd_flash
.sd_badt
lda #5
ldy #pb_rc
sta (z_pbp),Y
jmp stub_done
.sd_flash
\\ GET_FLASH_SLOT_INFO_ALL — keep total_count only at pb+18
lda #1
sta &70
lda #2
sta &71
lda #0
jsr issue_cmd
bcc sd_flok
lda #7
ldy #pb_rc
sta (z_pbp),Y
jmp stub_done
.sd_flok
lda &8108
ldy #18
sta (z_pbp),Y
\\ GET_RAM_SLOT_INFO_ALL
lda #1
sta &70
lda #3
sta &71
lda #0
jsr issue_cmd
bcc sd_ram
lda #8
ldy #pb_rc
sta (z_pbp),Y
jmp stub_done
.sd_ram
lda &8108
ldy #pb_nram
sta (z_pbp),Y
lda &8109
ldy #pb_aram
sta (z_pbp),Y
lda &810A
ldy #pb_rtype
sta (z_pbp),Y
\\ GET_BOOT_SLOT_INFO
lda #1
sta &70
lda #8
sta &71
lda #0
jsr issue_cmd
bcc sd_boot
jmp sd_afterb
.sd_boot
lda &8108
ldy #pb_boot
sta (z_pbp),Y
lda &8109
ldy #pb_bootr
sta (z_pbp),Y
.sd_afterb
lda #&FF
ldy #pb_served
sta (z_pbp),Y
ldy #pb_ppat
lda (z_pbp),Y
cmp #5
bcc sd_leave
lda #1
sta &70
lda #9
sta &71
lda #0
jsr issue_cmd
bcs sd_leave
lda &8108
ldy #pb_served
sta (z_pbp),Y
.sd_leave
ldy #pb_served
lda (z_pbp),Y
cmp #&FF
beq sd_lb
ldy #pb_leave
sta (z_pbp),Y
jmp sd_ok
.sd_lb
ldy #pb_boot
lda (z_pbp),Y
ldy #pb_leave
sta (z_pbp),Y
.sd_ok
lda #0
ldy #pb_rc
sta (z_pbp),Y
jmp stub_done

.st_one
\\ GET_FLASH_SLOT_INFO for pb_arg → name at z_namep
ldy #pb_arg
lda (z_pbp),Y
sta &77
lda #1
sta &70
sta &71
lda #1
jsr issue_cmd
bcc so_ok
lda #7
ldy #pb_rc
sta (z_pbp),Y
jmp stub_done
.so_ok
lda &8108
ldy #pb_ftype
sta (z_pbp),Y
\\ copy name from &8109 (skip type) 30 chars
ldy #0
.so_cp
lda &8109,Y
sta (z_namep),Y
beq so_done
iny
cpy #30
bne so_cp
.so_done
\\ Keep leave = served command image (set by detect). Do not force
\\ boot — that would switch the OneROM away from the command ROM.
ldy #pb_leave
lda (z_pbp),Y
cmp #&FF
bne so_rc
ldy #pb_served
lda (z_pbp),Y
cmp #&FF
beq so_boot
ldy #pb_leave
sta (z_pbp),Y
jmp so_rc
.so_boot
ldy #pb_boot
lda (z_pbp),Y
ldy #pb_leave
sta (z_pbp),Y
.so_rc
lda #0
ldy #pb_rc
sta (z_pbp),Y
jmp stub_done

\\ op 2: LOAD_SLOT + SWITCH_SLOT — M5b do_switch (active RAM only).
\\ Frame: group 2 cmd 2, A0=aram A1=flash. Before LOAD: refresh GET_RAM,
\\ GET_SERVED (if proto≥5), GET_FLASH_SLOT_INFO for target (ftype).
\\ Do NOT call var_put here (&78 = A1).
.st_switch
\\ GET_RAM_SLOT_INFO_ALL — nram / aram / rtype
lda #1
sta &70
lda #3
sta &71
lda #0
jsr issue_cmd
bcs stw_ramf
lda &8108
ldy #pb_nram
sta (z_pbp),Y
lda &8109
ldy #pb_aram
sta (z_pbp),Y
lda &810A
ldy #pb_rtype
sta (z_pbp),Y
.stw_ramf
\\ GET_SERVED_SLOT_INFO when protocol patch ≥ 5
ldy #pb_ppat
lda (z_pbp),Y
cmp #5
bcc stw_nosrv
lda #1
sta &70
lda #9
sta &71
lda #0
jsr issue_cmd
bcs stw_nosrv
lda &8108
ldy #pb_served
sta (z_pbp),Y
lda &8109
cmp #&FF
beq stw_nosrv
ldy #pb_aram
sta (z_pbp),Y
.stw_nosrv
\\ GET_FLASH_SLOT_INFO for target flash → ftype at &8108
ldy #pb_arg
lda (z_pbp),Y
sta &77
lda #1
sta &70
sta &71
lda #1
jsr issue_cmd
bcs stw_nof
lda &8108
ldy #pb_ftype
sta (z_pbp),Y
jmp stw_load
.stw_nof
lda #&FF
ldy #pb_ftype
sta (z_pbp),Y
.stw_load
\\ M5b: A0 = active RAM, A1 = flash pick
ldy #pb_aram
lda (z_pbp),Y
cmp #&FF
bne stw_r
lda #0
.stw_r
sta &77
ldy #pb_sram
sta (z_pbp),Y
ldy #pb_arg
lda (z_pbp),Y
sta &78
ldy #pb_sflash
sta (z_pbp),Y
lda #2
sta &70
sta &71
lda #2
jsr issue_load
bcc stw_ld
jsr capture_fail_diag
lda #9
ldy #pb_rc
sta (z_pbp),Y
jmp stub_done
.stw_ld
ldy #pb_arg
lda (z_pbp),Y
ldy #pb_leave
sta (z_pbp),Y
ldy #pb_aram
lda (z_pbp),Y
cmp #&FF
bne stw_r2
lda #0
.stw_r2
sta &77
lda #2
sta &70
lda #1
sta &71
lda #1
jsr issue_cmd
bcc stw_ok
jsr capture_fail_diag
lda #10
ldy #pb_rc
sta (z_pbp),Y
jmp stub_done
.stw_ok
lda #0
ldy #pb_rc
sta (z_pbp),Y
jmp stub_done

\\ op 3: recover — session already ENTER'd (stub_entry did desync
\\ double-reset). Do NOT rbcp_reset here: on host-control 0.1.8 /
\\ RBCP that ends the session and the next issue_cmd fails (rc=12).
\\ M5 leave = boot flash, aram = 0 (active); frcidle LOAD_AND_EXIT.
\\ clash = step: 2=proto 3=type 4=ready; rc 12/13 on fail.
.st_recover
lda #1
sta &70
lda #6
sta &71
lda #0
jsr issue_cmd
bcc sr_pok
lda #2
ldy #pb_clash
sta (z_pbp),Y
lda #12
bne sr_fail
.sr_pok
lda &8108
ldy #pb_pmaj
sta (z_pbp),Y
lda &8109
ldy #pb_pmin
sta (z_pbp),Y
lda &810A
ldy #pb_ppat
sta (z_pbp),Y
ldy #pb_pmaj
lda (z_pbp),Y
bne sr_pbad
ldy #pb_pmin
lda (z_pbp),Y
cmp #1
bne sr_pbad
jmp sr_pfine
.sr_pbad
lda #2
ldy #pb_clash
sta (z_pbp),Y
lda #12
.sr_fail
ldy #pb_rc
sta (z_pbp),Y
jmp stub_done
.sr_pfine
lda #1
sta &70
lda #4
sta &71
lda #0
jsr issue_cmd
bcc sr_tok
lda #3
ldy #pb_clash
sta (z_pbp),Y
lda #13
bne sr_fail
.sr_tok
lda &8108
cmp #'O'
bne sr_tbad
lda &8109
cmp #'n'
bne sr_tbad
lda &810A
cmp #'e'
bne sr_tbad
jmp sr_tok2
.sr_tbad
lda #3
ldy #pb_clash
sta (z_pbp),Y
lda #13
bne sr_fail
.sr_tok2
\\ M5: aram=0, leave=0 then boot flash from GET_BOOT
lda #0
ldy #pb_aram
sta (z_pbp),Y
ldy #pb_leave
sta (z_pbp),Y
lda #1
sta &70
lda #8
sta &71
lda #0
jsr issue_cmd
bcc sr_boot
jmp sr_rdy
.sr_boot
lda &8108
ldy #pb_boot
sta (z_pbp),Y
ldy #pb_leave
sta (z_pbp),Y
lda &8109
ldy #pb_bootr
sta (z_pbp),Y
\\ Do NOT copy bootr into aram — LOAD_AND_EXIT needs the *active*
\\ RAM slot (M5 hardcodes 0), not the boot-time RAM index.
.sr_rdy
lda #4
ldy #pb_clash
sta (z_pbp),Y
lda #0
ldy #pb_rc
sta (z_pbp),Y
jmp stub_done

\\ After issue_* fail: X=subcode; save clash + &8102/04/05.
.capture_fail_diag
txa
ldy #pb_clash
sta (z_pbp),Y
lda &8102
ldy #pb_h02
sta (z_pbp),Y
lda &8104
ldy #pb_h04
sta (z_pbp),Y
lda &8105
ldy #pb_h05
sta (z_pbp),Y
rts

.stub_done
jsr frcidle
ldy #pb_savf4
lda (z_pbp),Y
jsr pgrom
cli
rts

.frcidle
ldy #pb_sess
lda (z_pbp),Y
beq fi_out
ldy #pb_aram
lda (z_pbp),Y
cmp #&FF
bne fi_r
lda #0
.fi_r
sta &77
ldy #pb_leave
lda (z_pbp),Y
cmp #&FF
bne fi_f
lda #0
.fi_f
sta &78
lda #0
sta &70
lda #5
sta &71
lda #2
jsr sndonly
jsr long_pause
jsr long_pause
lda #0
ldy #pb_sess
sta (z_pbp),Y
.fi_out
rts

.pgrom
sta romsel
sta romlatch
rts

.send_byte
sta sm+1
.sm
lda &8000
rts

.sndonly
sta &74
lda &70
jsr send_byte
lda &71
jsr send_byte
lda &74
beq sn_d
tax
ldy #0
.sn_a
lda &77,Y
jsr send_byte
iny
dex
bne sn_a
.sn_d
rts

.pause
txa
pha
ldx #20
.ps
dex
bne ps
pla
tax
rts

.long_pause
tya
pha
ldy #20
.lp_o
ldx #0
.lp_i
dex
bne lp_i
dey
bne lp_o
pla
tay
rts

.rbcp_reset
ldy #5
.rr1
lda #&AA
sta &70
sta &71
lda #0
jsr sndonly
dey
bne rr1
jsr long_pause
jsr long_pause
lda #&AA
sta &70
sta &71
lda #0
jsr sndonly
jsr long_pause
jsr knock
lda #&AA
sta &70
sta &71
lda #0
jsr sndonly
jmp long_pause

.knock
lda #&21
jsr send_byte
lda #&52
jsr send_byte
lda #&42
jsr send_byte
lda #&43
jsr send_byte
lda #&50
jsr send_byte
lda #&21
jsr send_byte
rts

.chksent
lda #&BB
ldy #pb_comp
sta (z_pbp),Y
lda #&CC
ldy #pb_ok
sta (z_pbp),Y
lda #0
ldy #pb_clash
sta (z_pbp),Y
lda &8104
jsr clash
bcs calt
lda &8105
jsr clash
bcs calt
rts
.calt
lda #&B5
ldy #pb_comp
sta (z_pbp),Y
lda #&C3
ldy #pb_ok
sta (z_pbp),Y
rts

.clash
cmp #&BB
beq cy
cmp #&44
beq cy
cmp #&CC
beq cy
cmp #&33
beq cy
clc
rts
.cy
sec
rts

.do_enter
lda #0
sta &70
lda #1
sta &71
lda #0
sta &77
sta &78
sta &79
lda #1
sta &7A
lda #0
sta &7B
sta &7C
lda #2
sta &7D
ldy #pb_comp
lda (z_pbp),Y
sta &7E
ldy #pb_ok
lda (z_pbp),Y
sta &7F
ldy #pb_retr
lda (z_pbp),Y
sta &76
.de_try
lda &8102
sta &72
jsr knock
lda #9
jsr sndonly
jsr polltok
bcc de_tok
dec &76
bpl de_try
ldx #1
sec
rts
.de_tok
jsr poll_progress
bcc de_ok
ldx #2
sec
rts
.de_ok
lda &8105
ldy #pb_ok
cmp (z_pbp),Y
beq de_rts
ldx #3
sec
rts
.de_rts
clc
rts

.issue_cmd
sta &74
ldy #pb_retr
lda (z_pbp),Y
sta &76
.is_try
lda &8102
sta &72
lda &74
jsr sndonly
jsr polltok
bcc is_tok
dec &76
bpl is_try
ldx #1
sec
rts
.is_tok
jsr poll_progress
bcc is_ok
ldx #2
sec
rts
.is_ok
lda &8105
ldy #pb_ok
cmp (z_pbp),Y
beq is_rts
ldx #3
sec
rts
.is_rts
ldx #0
clc
rts

\\ LOAD: after token, require pending then complete (drops stale &BB from
\\ the previous command). On response=&33 (failed), pause once and re-read
\\ — mid-copy through the active slot can flash image bytes at &8104/&8105.
.issue_load
sta &74
ldy #pb_retr
lda (z_pbp),Y
sta &76
.il_try
lda &8102
sta &72
lda &74
jsr sndonly
jsr polltok
bcc il_tok
dec &76
bpl il_try
ldx #1
sec
rts
.il_tok
jsr poll_pending
jsr poll_progress_long
bcc il_ok
ldx #2
sec
rts
.il_ok
lda &8105
ldy #pb_ok
cmp (z_pbp),Y
beq il_rts
\\ Retry once: mid-copy may show ~OK as &33 then settle to OK
jsr long_pause
lda &8104
ldy #pb_comp
cmp (z_pbp),Y
bne il_fail
lda &8105
ldy #pb_ok
cmp (z_pbp),Y
beq il_rts
.il_fail
ldx #3
sec
rts
.il_rts
ldx #0
clc
rts

\\ Wait until progress == pending (~complete). Short poll; ignore timeout
\\ (instant LOAD may already be complete).
.poll_pending
ldy #pb_comp
lda (z_pbp),Y
eor #&FF
sta &75
ldy #pb_poll
lda (z_pbp),Y
tax
.ppend
lda &8104
cmp &75
beq ppend_ok
jsr pause
dex
bne ppend
.ppend_ok
rts

.polltok
ldy #pb_poll
lda (z_pbp),Y
tax
.pt
lda &8102
cmp &72
bne pt_ok
dex
bne pt
sec
rts
.pt_ok
clc
rts

.poll_progress
ldy #pb_poll
lda (z_pbp),Y
tax
.pp
lda &8104
ldy #pb_comp
cmp (z_pbp),Y
beq pp_ok
jsr pause
dex
bne pp
sec
rts
.pp_ok
clc
rts

\\ M5b poll_progress_long: TYA/PHA; &40×256; CMP &8104 vs progress token;
\\ PLA/TAY. Token in &75 (M5b uses absolute pb%+48).
.poll_progress_long
tya
pha
ldy #pb_comp
lda (z_pbp),Y
sta &75
ldy #&40
.ppl_y
ldx #0
.ppl_x
lda &8104
cmp &75
beq ppl_ok
dex
bne ppl_x
dey
bne ppl_y
pla
tay
sec
rts
.ppl_ok
pla
tay
clc
rts

.stub_end
stub_len = stub_end - stub_src

org &C000
.end

save "onerom-m7-0.7.26.rom", start, end
