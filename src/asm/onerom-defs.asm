\\ Copyright (C) 2026 UKWEBB and SCROPP. GPL version 3: see README.md.
\\ OneROM Control - definitions shared by the ROM and disc programs.
\\ INCLUDEd first by onerom.asm and the disc programs. Set before including:
\\   DISC   TRUE for the disc programs, FALSE for the ROM
\\   vw     page-aligned address the workspace is assembled for
\\
\\ Workspace: page 0 variables, the rest RAM code ("the stub").
\\ ROM build:  the stub is copied to private workspace and relocated by page.
\\ It starts with a part that stays. After that comes one of two overlays,
\\ copied in when needed: 1 finds a One ROM, and 2 changes the image being
\\ served.
\\ Disc build: all of it is assembled where it runs and never copied.

oswrch = &FFEE
osasci = &FFE3
osnewl = &FFE7
osbyte = &FFF4
osargs = &FFDA
romsel = &F4
romlatch = &FE30          ; ROM select: BBC B, B+, Master, Compact
elklatch = &FE05          ; ROM select: Electron
cmdptr = &F2

ws_pages = 5
rbcp_off = &100           ; response area: offset in the served image
hdr = &8000 + rbcp_off
keep_len = 40             ; bytes of the image a session can change

\\ ---- Workspace page 0 ---------------------------------------
v_buf = &00               ; 32: response data (type, then name)
v_save = &20              ; 40: image bytes under the response area
v_zp = &48                ; 32: caller's &70-&8F
v_msg = &68               ; 41: success message, printed from RAM
v_own = &91               ; ROM number to give back in X
v_ovl = &98               ; overlay in place, 0 = none
v_served = &A9            ; image being served when a fast run started
v_haveid = &92             ; 1 = ROM ID given on the command line
v_brief = &93
v_full = &9E              ; <>0: look hard for One ROMs: ROM ID given, or a
                          ; quick look found none
v_found = &95
v_pair = &94              ; <>0: a 32K image, lower half in the ROM ID below
v_pmaj = &9A              ; protocol version: three bytes together
v_pmin = &9B
v_ppat = &9C
v_boot = &9D              ; &FF = unknown
v_rtype = &A0             ; ROM type being served
v_romid = &A1              ; ROM ID used to reach the device
v_half = &A2              ; high byte of the image address it shows at &8000
v_al = &A3                ; 16 bits: ROM IDs this device answers in
v_seen = &A5              ; 16 bits: ROM IDs of every device found so far
v_sess = &AD               ; <>0: session open. Three flags together
v_sw = &AE                ; <>0: a new image was loaded
v_same = &AF              ; <>0: it was the image already served
v_tot = &A7               ; number of flash images
v_cut = &B0               ; where to cut v_msg if v_same
v_rst = &B1               ; <>0: the ROM to replace is in use: wait for BREAK
v_first = &B2
v_fast = &B3              ; <>0: a short session. Uses what "detect" found, sends
                          ; v_cmd, and puts back the bytes changed
v_home = &B4              ; image to reload when the served one is reported as
                          ; unknown, &FF = none
v_dead = &B5              ; 16 bits: ROM IDs where nothing answered
v_ready = &B7             ; <>0: every One ROM has been reset
v_hd = &B8                ; 8: copy of a response header
v_cmd = &C0               ; 13: length, 0, group, command, arguments
v_brk = &CD               ; 51: BRK block

\\ Stub result codes (z_rc)
rc_ver = 4                ; protocol not 0.1.2 or a later 0.1.x
rc_type = 5               ; not a One ROM
rc_enter = 6              ; nothing answered
rc_info = 7
rc_ram = 8
rc_load = 9
rc_noboot = 14            ; device does not know its boot image

\\ ---- Zero page: &70-&8F is saved first and put back on every exit
z_ws = &70                ; workspace pointer (low byte 0)
z_u = &72                 ; output: 0 screen, else offset in workspace
z_tab = &73               ; MOS ROM type table
z_slot = &75              ; ROM ID number, 0-15, as given or scanned
z_op = &76                ; 0 detect, 1 send v_cmd, 2 switch, 3 recover,
                          ; 4 reset them all
z_arg = &77               ; flash image number
z_rc = &78                ; 0 ok, else see "Stub result codes"
z_sub = &79               ; 1 no reply, 2 never completed, 3 device refused
z_aram = &7A              ; active RAM slot
z_served = &7B            ; flash image being served, &FF = unknown
z_leave = &7C             ; image to reload on exit, &FF = put bytes back
z_comp = &7D              ; "complete" and "OK" values: keep together
z_ok = &7E
z_tok = &7F
z_tries = &80
z_retr = &81
z_cnt = &82
z_len = &83               ; bytes in z_fr
z_kn = &84                ; <>0: knock before each frame
z_fr = &85                ; 11: frame (GROUP, CMD, arguments)
\\ Scratch outside the stub, sharing the frame's bytes. Lost on any stub call.
z_p = &85
z_j = &87
z_y = &89                 ; command line offset
z_v = &8A
z_t = &8B
z_s = &8C

MACRO CHAR                ; for text.asm
 lda (cmdptr),Y
ENDMACRO
MACRO RETRIES             ; for rbcp.asm
 lda z_retr
ENDMACRO
MACRO LDV v               ; variables. Take Y as lost, and flags after STV too
IF DISC
 lda vw+v
ELSE
 ldy #v
 lda (z_ws),Y
ENDIF
ENDMACRO
MACRO STV v
IF DISC
 sta vw+v
ELSE
 ldy #v
 sta (z_ws),Y
ENDIF
ENDMACRO

