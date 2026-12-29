\\ Copyright (C) 2026 UKWEBB and SCROPP. GPL version 3: see README.md.
\\ Reading the command line and printing. Part of onerom-core.asm,
\\ which defines:
\\   CHAR    macro: A = character Y of the command line
\\   put     prints A, turning 13 into a new line. Keeps X and Y
\\   syntax  gives the syntax error

.skipsp                   ; -> A = next character, Y = its offset
ldy z_y
.ss_l
CHAR
cmp #32
bne ss_d
iny
bne ss_l
.ss_d
sty z_y
rts

.eol                      ; an error unless the line ends here
jsr skipsp
cmp #13
bne nu_syn
rts

.need_num                 ; as num, but there must be one
jsr num
bcs nu_syn
rts

.num                      ; decimal 0-255: C=0, A. C=1 if the next word isn't one
jsr skipsp
jsr digit
bcs nu_x
lda #0
sta z_v
.nu_l
CHAR
jsr digit
bcs nu_e
sta z_t
lda z_v
cmp #26
bcs nu_syn
asl A
asl A
adc z_v
asl A                     ; <= 250, C clear
adc z_t
bcs nu_syn
sta z_v
iny
bne nu_l
.nu_e
CHAR
jsr at_end
bne nu_syn
sty z_y
lda z_v
clc
.nu_x
rts
.nu_syn
jmp syntax

.at_end                   ; Z=1 if A ends a word
cmp #13
beq ae_x
cmp #32
.ae_x
rts

.digit                    ; C=0 and A=0-9 if A is a digit, else C=1
sec
sbc #'0'
cmp #10
rts

.print                    ; string follows the JSR, ends with 0
pla
sta z_p
pla
sta z_p+1
ldy #0
.pr_l
inc z_p
bne pr_1
inc z_p+1
.pr_1
lda (z_p),Y
beq pr_e
jsr put
jmp pr_l
.pr_e
lda z_p+1
pha
lda z_p
pha
rts

.dec                      ; print A in decimal
ldy #0                    ; <>0 once a digit is printed
ldx #100
jsr de_d
ldx #10
jsr de_d
ora #'0'
jmp put
.de_d
stx z_t
ldx #'0'-1
sec
.de_l
inx
sbc z_t
bcs de_l
adc z_t
cpx #'0'
bne de_p
cpy #0
beq de_x
.de_p
pha
txa
jsr put
pla
ldy #1
.de_x
rts

.put_name                 ; print A if it can be, else a dot
cmp #32
bcc pn_dot
cmp #127
bcc pn_put
.pn_dot
lda #'.'
.pn_put
jmp put
