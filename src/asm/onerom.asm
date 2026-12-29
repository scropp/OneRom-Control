\\ Copyright (C) 2026 UKWEBB and SCROPP. GPL version 3: see README.md.
\\ OneROM Control - sideways ROM.
\\ Build from this folder:  beebasm -i onerom.asm
\\ Writes ../../release/BBC/onerom.rom

DISC = FALSE
vw = &4000                ; assembled here, relocated when copied

INCLUDE "version.asm"
INCLUDE "onerom-defs.asm"

pwsp = &0DF0
\\ Until a command is known to be ours, only the MOS star-command scratch at
\\ &A8-&AF is used, so other ROMs' commands and the user's zero page are never
\\ disturbed.
mt_p = &A8                ; place in the command table
mt_own = &AA
mt_cmdy = &AB             ; offset of the command in the line, then of the rest
mt_y = &AC
mt_chr = &AD

org &8000
.start
equb 0, 0, 0              ; not a language
jmp service
equb &82
equb copyright - start
equb VERSION_BINARY
equs "OneROM"
equb 0
equs VERSION$
.copyright
equb 0
equs "(C)2026 UKWEBB and SCROPP"
equb 0

.service
cmp #4
bne svc_n4
jmp svc_cmd
.svc_n4
cmp #9
beq svc_help
cmp #2
bne svc_out
\\ Claim private workspace
pha
tya
sta pwsp,X
clc
adc #ws_pages
tay
pla
.svc_out
rts

\\ ---- *HELP --------------------------------------------------
\\ *HELP names the ROM. *HELP ONEROM lists the commands from the table below.
.svc_help
pha
txa
pha
tya
pha
dey
.hw_sp
iny
lda (cmdptr),Y
cmp #32
beq hw_sp
ldx #0
cmp #13
beq hw_print
.hw_on
jsr upcase
cmp onerom_topic,X
bne help_done
iny
inx
lda (cmdptr),Y
cpx #6
bne hw_on
.hw_end
iny
cmp #13
beq hw_print              ; X = 6: list the commands too
cmp #32
bne help_done
lda (cmdptr),Y
bne hw_end                ; always
.hw_print
stx mt_chr
jsr osnewl
ldx #0
.hw_pl
lda help_text,X
jsr osasci
inx
cpx #help_end - help_text
bne hw_pl
lda mt_chr
beq hw_topic
jsr osnewl
jsr mt_first
.hw_cmd
ldy #0
lda (mt_p),Y
bmi help_done
jsr hw_indent
jsr hw_str                ; its name
jsr mt_next
jsr mt_next               ; past the address
lda #32
jsr oswrch
jsr hw_str                ; and what follows it
jsr osnewl
jmp hw_cmd
.hw_topic
jsr osnewl
jsr hw_indent
ldx #0
.hw_tl
lda onerom_topic,X
jsr osasci
inx
cpx #6
bne hw_tl
jsr osnewl
.help_done
pla
tay
pla
tax
pla
rts

\\ A session writes its replies over these bytes. They are put back, but
\\ keeping code out of them means a plugin too old to restore them all does
\\ this ROM no harm.
SKIPTO &8100
SKIP 40

.hw_indent
lda #32
jsr oswrch
jmp oswrch
.hw_s1
jsr osasci
.hw_str                   ; print from the table up to a 0
jsr mt_next
bne hw_s1
rts

.onerom_topic
equs "ONEROM"
.help_text
equs "OneROM ", VERSION$
.help_end

\\ The commands. After the name: address - 1, for RTS. Then the help.
MACRO COMMAND name$, address
equs name$, 0
equw address
ENDMACRO
.names
COMMAND "ORSCAN", do_scan - 1
equs "(<V/B>) (<ROM ID>)", 0
COMMAND "ORSWITCH", do_switch - 1
equs "<ROM ID> <n>", 0
COMMAND "ORRECOVER", do_recover - 1
equs "<ROM ID>", 0
equb &FF

.mt_first                 ; point mt_p at the table
lda #names MOD 256
sta mt_p
lda #names DIV 256
sta mt_p+1
rts

.mt_next                  ; next byte of the table, and Z to match. Keeps X
ldy #0
lda (mt_p),Y
inc mt_p
bne mn_1
inc mt_p+1
.mn_1
tay
rts

\\ ---- Star commands ------------------------------------------
.svc_cmd
stx mt_own
sty mt_cmdy
jsr mt_first
.mt_cmd
ldy #0
lda (mt_p),Y
bmi mt_none
ldy mt_cmdy
dey
.mt_sp
iny
lda (cmdptr),Y
cmp #32
beq mt_sp
sty mt_y
.mt_l
ldy mt_y
lda (cmdptr),Y
jsr upcase
sta mt_chr
jsr mt_next
beq mt_all
cmp mt_chr
bne mt_rest
inc mt_y
bne mt_l                  ; always
.mt_rest
jsr mt_next
bne mt_rest
beq mt_no                 ; always
.mt_all
lda mt_chr
jsr at_end
beq mt_yes
.mt_no
jsr mt_next               ; past the address and the help
jsr mt_next
.mt_skip
jsr mt_next
bne mt_skip
beq mt_cmd
.mt_none
ldx mt_own
ldy mt_cmdy
lda #4
rts
.mt_yes
lda mt_y
sta mt_cmdy               ; where the arguments start
jsr mt_next
tax
jsr mt_next
pha
txa
pha
\\ Ours: take the workspace, then zero page.
ldx mt_own
lda pwsp,X
bne mt_w1
.mt_nows
jmp no_ws
.mt_w1
bmi mt_nows
sta mt_chr
lda z_ws
pha
lda z_ws+1
pha
lda mt_chr
sta z_ws+1
ldy #0
sty z_ws
\\ z_ws itself is saved from the stack
pla
ldy #v_zp+1
sta (z_ws),Y
pla
dey
sta (z_ws),Y
ldx #2
ldy #v_zp+2
.mt_zs
lda &70,X
sta (z_ws),Y
iny
inx
cpx #32
bne mt_zs
lda mt_own
STV v_own
lda mt_cmdy
sta z_y
ldx #0
jmp install               ; its RTS starts the command

\\ No private page (BREAK not pressed since fitting): error from &0100.
.no_ws
ldx #0
stx &0100
.nw_l
lda nw_text,X
sta &0101,X
inx
cmp #0                    ; the error number is never 0
bne nw_l
jmp &0100
.nw_text
equb &A5
equs "No workspace: press BREAK", 0

\\ Put part X of the RAM code in the workspace, up to the end of it: 0 is the
\\ part that stays, 1 and 2 are the overlays. Then move its addresses to where
\\ it is. That walks whole instructions, so an operand is never mistaken for
\\ an opcode.
.overlay                  ; not if it is there already
txa
ldy #v_ovl
cmp (z_ws),Y
beq ol_x
.install
txa
STV v_ovl
lda in_from,X
sta z_p
lda in_from+3,X
sta z_p+1
jsr in_dest
ldy #0
.in_c
lda (z_p),Y
sta (z_j),Y
inc z_p
bne in_c1
inc z_p+1
.in_c1
inc z_j
bne in_c
inc z_j+1
lda z_j+1
sec
sbc z_ws+1
cmp in_end+3,X
bcc in_c
beq in_c
LDV v_ovl
tax
jsr in_dest
.in_l
lda z_j+1
sec
sbc z_ws+1
cmp in_end+3,X
bcc in_go
lda z_j
cmp in_end,X
bcs ol_x
.in_go
ldy #0
lda (z_j),Y
stx z_s
jsr op_len
stx z_t
cpx #3
bne in_nx
ldy #2
lda (z_j),Y
sec
sbc #vw DIV 256
cmp #ws_pages
bcs in_nx
adc z_ws+1                ; C clear
sta (z_j),Y
.in_nx
ldx z_s
lda z_j
clc
adc z_t
sta z_j
bcc in_l
inc z_j+1
bcs in_l                  ; always
.ol_x
rts
.in_dest                  ; z_j = where part X goes
lda in_to,X
sta z_j
lda in_to+3,X
clc
adc z_ws+1
sta z_j+1
rts
\\ Low bytes, then high bytes
.in_from
equb stub_rom MOD 256, detect_rom MOD 256, change_rom MOD 256
equb stub_rom DIV 256, detect_rom DIV 256, change_rom DIV 256
.in_to
equb 0, stub_len MOD 256, stub_len MOD 256
equb 1, stub_len DIV 256 + 1, stub_len DIV 256 + 1
.in_end
equb stub_code_end MOD 256, detect_code_end MOD 256, change_end MOD 256
equb (stub_code_end - vw) DIV 256, (detect_code_end - vw) DIV 256
equb (change_end - vw) DIV 256

.op_len                   ; A = 6502 opcode -> X = its length
ldx #3
cmp #&20
beq ol_d
tay
and #&0F
cmp #&0C
bcs ol_d                  ; xC-xF absolute
cmp #&09
beq ol_9
cmp #&08
beq ol_1
cmp #&0A
beq ol_1
ldx #2
cmp #0
bne ol_d
tya                       ; x0: branches and immediates 2, rest 1
and #&9F
bne ol_d
.ol_1
ldx #1
.ol_d
rts
.ol_9
tya
and #&10
bne ol_d
ldx #2
rts

INCLUDE "rom-id.asm"
INCLUDE "switch-code.asm"
INCLUDE "change-core.asm"
INCLUDE "onerom-core.asm"
.rom_used
PRINT "ROM code ends at", ~rom_used
ORG &C000
.end
SAVE "../../release/BBC/onerom.rom", start, end
