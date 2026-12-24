; ===========================================================================
; BREAKOUT fuer den ZX Spectrum 128K - Stufe 11
; Geruest: ULAplus (blind), Doppelpuffer, HUD, Waende, 14x8 Steine (16x8 px)
; Stufe 1: Schlaeger (32 px, pixelgenau) mit Joystick 1 (Sinclair IF2: 6=links, 7=rechts)
; Stufe 2: Ball 4x4 (1-Pixel-Bewegung, 8.8-Festkomma), klebt am Schlaeger, Feuer (0) startet,
;          Abprall an Waenden und Decke, unten raus = zurueck auf den Schlaeger
; Stufe 3: Schlaegerabprall, 8 Zonen (je 4 px) bestimmen Winkel, Mindest-Vertikaltempo 1,0
; Stufe 5: Spielablauf: 3 Leben, Rekord (je Sitzung), Level geschafft -> Steine neu, Spielende
;          (Feuer = neues Spiel), Pause (P), Ballbeschleunigung (4./12. Treffer, rote/orange Reihe)
; Stufe 11b: zu zweit wird nur der Joystick des gerade aktiven Spielers abgefragt (Spieler 1 = Joy 1, Spieler 2 = Joy 2)
; Stufe 11: Zwei Spieler abwechselnd (Hot-Seat): Menuezeile SPIELER 1/2, je Spieler eigenes Brett/Level/Punkte/Leben,
;           Wechsel nach jedem verlorenen Leben, Joystick 2 (Tasten 1/2/5) zusaetzlich, Sieger am Ende
; Stufe 10: Verlustblitz (Waende = grauer Rahmen kurz rot, per Attribut), Abspann nach dem letzten Level (GRATULATION)
; Stufe 9: Kapseln aus zerstoerten Steinen (B breit, S langsam, L Leben, M Mehrfachball), mit dem Schlaeger fangen
; Stufe 8: 12 Level aus levels/*.level (tools/gen_levels.py): Formen, Luecken, Stein mit 2 Treffern, Metall
;          (unzerstoerbar); Levelname beim Start; Level geschafft -> naechstes Level, nach dem letzten wieder Level 1
; Stufe 7: AY-Sound (3 Kanaele, Sequenzen aus sound.inc): Steine je Reihe, Wand, Schlaeger, Verlust, Level,
;          Spielende, Titelmusik; Lautstaerke 0..5 (Menue/Taste T), kein Beeper
; Stufe 6: Titelbild mit Demo (Ball spielt von allein), Menue per Joystick: Tempo, Ton; Tasten T/P/C
; Stufe 4: Steine zerstoeren (Achsen getrennt: erst X, dann Y; Treffer macht den Schritt rueckgaengig
;          und kehrt diese Achse um), Punkte je Reihe 7/7/5/5/3/3/1/1, HUD-Punktestand
; Assembler: pasmo --tapbas
; ===========================================================================
        org 0x8000

STACK       equ 0xBFF0
VARS        equ 0xB400
ISR_VEC     equ 0xFDFD

BRICK_ROW0  equ 5           ; erste Steinreihe (Zellzeile)
BRICK_COL0  equ 2           ; erste Steinspalte (Zelle)
BRICK_ROWS  equ 8
BRICK_COLS  equ 14

; ---- Variablen (ungebremstes RAM, zur Laufzeit initialisiert) ----
frame       equ VARS+0
pagebits    equ VARS+1
mode_plus   equ VARS+2
keyprev     equ VARS+3
dbase       equ VARS+4
abase       equ VARS+5
pattr       equ VARS+6
v_row       equ VARS+7
v_col       equ VARS+8
v_n         equ VARS+9
v_m         equ VARS+10
padx        equ VARS+11     ; Schlaeger links, Pixel 16..208
hold        equ VARS+12     ; Frames gleiche Richtung gehalten
hdir        equ VARS+13
oldx0       equ VARS+14     ; alte Position im Puffer Bank 5
oldx1       equ VARS+15     ; alte Position im Puffer Bank 7
at_cur      equ VARS+16     ; 14 Bytes: bg, hud, wand, 8x stein, schlaeger, metall, 2-Treffer-Stein
brickmap    equ VARS+32     ; 8x14 Bytes (1 = Stein da)
p_flag      equ VARS+0x90   ; 1 = zeichnen, 0 = loeschen
p_k         equ VARS+0x91
p_mask      equ VARS+0x92

bx_l        equ VARS+0x94   ; Ball-Position 8.8 (Pixel in *_h)
bx_h        equ VARS+0x95
by_l        equ VARS+0x96
by_h        equ VARS+0x97
vx_l        equ VARS+0x98   ; Geschwindigkeit 8.8, vorzeichenbehaftet
vx_h        equ VARS+0x99
vy_l        equ VARS+0x9A
vy_h        equ VARS+0x9B
bstate      equ VARS+0x9C   ; 0 = klebt am Schlaeger, 1 = fliegt
firprev     equ VARS+0x9D
launchdir   equ VARS+0x9E   ; Startrichtung wechselt je Start
obx0        equ VARS+0x9F   ; alte Ballposition im Puffer Bank 5 (y=0xFF: keine)
oby0        equ VARS+0xA0
obx1        equ VARS+0xA1   ; ... im Puffer Bank 7
oby1        equ VARS+0xA2
autocnt     equ VARS+0xA3   ; nur Testbau
hitcnt      equ VARS+0xA4   ; nur Testbau: Anzahl Schlaegertreffer
scorel      equ VARS+0xA5   ; Punkte BCD (niederwertig)
scoreh      equ VARS+0xA6   ; Punkte BCD (hoeherwertig)
bricks_left equ VARS+0xA7
sv_bx       equ VARS+0xA8   ; Ball vor dem Schritt (Wort)
sv_by       equ VARS+0xAA
bh_any      equ VARS+0xAC
bh_c0       equ VARS+0xAD
bh_c1       equ VARS+0xAE
bh_r1       equ VARS+0xAF
bh_r        equ VARS+0xB0
bh_c        equ VARS+0xB1
numbuf      equ VARS+0xB2   ; 5 Bytes
bm_ptr      equ VARS+0xB8   ; Wort
lives       equ VARS+0xBA
hil         equ VARS+0xBB   ; Rekord BCD (niederwertig, dann hoeherwertig)
hih         equ VARS+0xBC
gstate      equ VARS+0xBD   ; 0 = Spiel, 1 = Spielende, 2 = Pause
evt         equ VARS+0xBE   ; Ereignis fuer die Hauptschleife
spd         equ VARS+0xC0   ; Tempostufe 0..3
balhits     equ VARS+0xC1   ; Schlaegertreffer mit diesem Ball (bis 12)
pprev       equ VARS+0xC3   ; Taste P vorher
hidirty     equ VARS+0xC5   ; Rekord neu zeichnen
s_ch        equ VARS+0x120  ; 3 Kanalsaetze je 8 Bytes: Zeiger, Anfang, Zaehler, Nennlautstaerke
bh_hit      equ VARS+0xCF   ; irgendein Stein beruehrt (Abprall)
bd_v        equ VARS+0xD0   ; Steinzeichnen: Wert, Attribut
bd_attr     equ VARS+0xD1
lvlmsg      equ VARS+0xD2   ; Levelname anzeigen (bis zum Start des Balls)
level       equ VARS+0xD3   ; aktuelles Level 0..NLEVELS-1
tempo       equ VARS+0xC6   ; 0 Langsam, 1 Normal, 2 Schnell
vol         equ VARS+0xC7   ; Ton 0..5 (0 = aus)
svol        equ VARS+0xC8   ; letzte Lautstaerke > 0 (fuer Taste T)
msel        equ VARS+0xC9   ; Menuezeile 0 = Tempo, 1 = Ton
mprev       equ VARS+0xCA   ; Joystick vorher (Menue)
tprev       equ VARS+0xCB   ; Taste T vorher
dcnt        equ VARS+0xCC   ; Demo: Bilder bis zum Start
dhit        equ VARS+0xCD   ; Demo: Schlaegertreffer (wechselt die Zielstelle)
pbattr      equ VARS+0xCE   ; Attribut fuer Grossschrift
pw          equ VARS+0xD4   ; Schlaegerbreite 32 / 48
padmax      equ VARS+0xD5   ; groesste Schlaeger-x
slowcnt     equ VARS+0xD6   ; Schlaegertreffer mit langsamem Ball
cap_on      equ VARS+0xD7   ; Kapsel faellt
cap_col     equ VARS+0xD8   ; Zelle links
cap_y       equ VARS+0xD9   ; Pixelzeile oben
cap_type    equ VARS+0xDA   ; 0 B, 1 S, 2 L, 3 M
rnd         equ VARS+0xDB
b2on        equ VARS+0xDC   ; zweiter Ball im Spiel
b2ctx       equ VARS+0xDD   ; 1 = gerade wird der zweite Ball bewegt
p_last      equ VARS+0xDE
capc0       equ VARS+0xE2   ; gezeichnete Kapsel (Zelle, Zeile) im Puffer Bank 5 / 7; Zeile 0xFF = keine
capy0       equ VARS+0xE3
capc1       equ VARS+0xE4
capy1       equ VARS+0xE5
b2x0        equ VARS+0xE6   ; gezeichneter zweiter Ball je Puffer
b2y0        equ VARS+0xE7
b2x1        equ VARS+0xE8
b2y1        equ VARS+0xE9
b2data      equ VARS+0xEA   ; 9 Bytes: Zustand des zweiten Balls (wie bx_l .. bstate)
nplay       equ VARS+0xF4   ; 1 oder 2 Spieler
cur         equ VARS+0xF5   ; aktiver Spieler 0/1
flashc      equ VARS+0xF3   ; Verlustblitz: Restbilder
bigbuf      equ VARS+0x100  ; 4 Kacheln fuer Grossschrift (32 Bytes)

BRICK_Y0    equ 40          ; BRICK_ROW0 * 8
BRICK_Y1    equ 103         ; letzte Pixelzeile der Steine

AUTOPLAY    equ 0           ; 1 = Testbau: Schlaeger folgt dem Ball, Auto-Start
NOBRICKS    equ 0           ; 1 = Testbau: Ball fliegt durch die Steine
SPEEDUP     equ 1           ; 0 = Testbau: Balltempo bleibt konstant
LEVELS      equ 1           ; 0 = Testbau: immer Level 1, keine Levelmeldung
OUTRO       equ 1           ; 0 = Testbau: nach dem letzten Level wieder Level 1
POWERUPS    equ 1           ; 0 = Testbau: keine Kapseln
TITLE       equ 1           ; 0 = Testbau: direkt ins Spiel (ohne Titelbild)
LIVES_START equ 3
EVT_LEVEL   equ 1
EVT_OVER    equ 2
EVT_SWITCH  equ 3

BALL_XMIN   equ 16
BALL_XMAX   equ 236         ; 240 - 4
BALL_YMIN   equ 16
BALL_LOST   equ 189         ; ab hier unten raus
BALL_Y0     equ 173         ; Ball sitzt auf dem Schlaeger
BALL_VX     equ 0x0100      ; 1,0 Pixel/Bild
BALL_VY     equ 0x0200      ; 2,0 Pixel/Bild

PAD_ROW     equ 22
PAD_MIN     equ 16
PAD_MAX     equ 208
PAD_START   equ 112
PW_WIDE     equ 48
PAD_SPD1    equ 2           ; Schlaegertempo (Pixel/Bild) - Anfang
PAD_SPD2    equ 3           ; nach PAD_T2 Bildern
PAD_SPD3    equ 4           ; nach PAD_T3 Bildern
PAD_T2      equ 8
PAD_T3      equ 24

start:
        di
        ld sp,STACK
        ld bc,0x7FFD
        ld a,0x17               ; ROM1, Bank 7 bei 0xC000, Bild Bank 5
        out (c),a
        ld (pagebits),a
        ; --- IM2: Tabelle 0xFE00..0xFF00 = 0xFD, Sprung bei 0xFDFD ---
        ld hl,0xFE00
        ld de,0xFE01
        ld bc,0x0100
        ld (hl),0xFD
        ldir
        ld a,0xC3
        ld (ISR_VEC),a
        ld hl,isr
        ld (ISR_VEC+1),hl
        ld a,0xFE
        ld i,a
        im 2
        xor a
        ld (frame),a
        ld (keyprev),a
        ld (hold),a
        ld (hdir),a
        ld (bstate),a
        ld (firprev),a
        ld (launchdir),a
        inc a
        ld (mode_plus),a        ; Standard: erweiterte Farben (ULAplus)
        xor a
        ld (level),a
        ld (lvlmsg),a
        ld (cur),a
        inc a
        ld (nplay),a
        call pu_reset
        call refill_bricks
        if AUTOPLAY
        xor a
        ld (autocnt),a
        ld (hitcnt),a
        endif
        ld a,PAD_START
        ld (padx),a
        xor a
        ld (scorel),a
        ld (scoreh),a
        ld (hil),a
        ld (hih),a
        ld (gstate),a
        ld (evt),a
        ld (spd),a
        ld (balhits),a
        ld (pprev),a
        ld (hidirty),a
        ld (msel),a
        ld (tprev),a
        ld (dcnt),a
        ld (dhit),a
        ld a,1
        ld (tempo),a            ; Normal
        ld a,3
        ld (vol),a
        ld (svol),a
        ld a,0x1F
        ld (mprev),a
        if TITLE
        ld a,3                  ; Titelbild mit Demo
        ld (gstate),a
        endif
        if LEVELS
        ld a,(gstate)
        or a
        jr nz,st_nomsg
        inc a
        ld (lvlmsg),a           ; Spielstart ohne Titelbild: Levelname zeigen
st_nomsg:
        endif
        call snd_init
        ld a,(gstate)
        cp 3
        call z,fx_music
        ld a,LIVES_START
        ld (lives),a
        call apply_mode
        call draw_all
        ei
main:
        ld a,(frame)
        ld b,a
mwait:  halt
        ld a,(frame)
        cp b
        jr z,mwait
        sub b                   ; vergangene Bilder (normal 1) - Klang laeuft im Bildtakt weiter
        ld b,a
mw_snd: push bc
        call snd_update
        pop bc
        djnz mw_snd
        call fl_flash
        ld a,(gstate)
        or a
        jr z,m_play
        cp 3
        jr z,m_title
        call keys               ; Pause / Spielende: Bild bleibt stehen (kein Umschalten)
        call frozen_logic
        jr main
m_title:                        ; Titelbild: Demo laeuft, Joystick bedient das Menue
        call flip
        call keys
        call menu_input
        ld a,(gstate)
        cp 3
        jr nz,main              ; Spiel gestartet
        call frame_logic
        call events
        jr main
m_play:
        call flip
        call keys
        ld a,(gstate)
        or a
        jr nz,main              ; gerade pausiert
        call frame_logic
        call events
        jr main

; ---- Interrupt: nur Bildzaehler ----
isr:
        push af
        ld a,(frame)
        inc a
        ld (frame),a
        pop af
        ei
        reti

; ---- Anzeigepuffer umschalten (Bank 5 <-> Bank 7) ----
flip:
        ld a,(pagebits)
        xor 0x08
        ld (pagebits),a
        ld bc,0x7FFD
        out (c),a
        ret

; ---- Tasten: C = Farbraum, P = Pause ----
keys:
        call key_c
        call key_t
        jp key_p

; Taste T: Ton aus/an (merkt sich die letzte Lautstaerke)
key_t:
        ld a,0xFB
        in a,(0xFE)
        cpl
        and 0x10
        ld b,a
        ld a,(tprev)
        ld c,a
        ld a,b
        ld (tprev),a
        or a
        ret z
        ld a,c
        or a
        ret nz
        ld a,(vol)
        or a
        jr z,kt_on
        ld (svol),a
        xor a
        ld (vol),a
        jr kt_done
kt_on:  ld a,(svol)
        ld (vol),a
kt_done:
        ld a,(gstate)
        cp 3
        ret nz
        jp menu_refresh

key_c:
        ld a,0xFE
        in a,(0xFE)
        cpl
        and 0x08
        ld b,a
        ld a,(keyprev)
        ld c,a
        ld a,b
        ld (keyprev),a
        or a
        ret z
        ld a,c
        or a
        ret nz
        ld a,(mode_plus)
        xor 1
        ld (mode_plus),a
        call apply_mode
        jp draw_all


key_p:
        ld a,0xDF
        in a,(0xFE)
        cpl
        and 1
        ld b,a
        ld a,(pprev)
        ld c,a
        ld a,b
        ld (pprev),a
        or a
        ret z
        ld a,c
        or a
        ret nz
        ld a,(gstate)
        or a
        jr z,kp_pause
        cp 2
        ret nz                  ; Spielende: P ohne Wirkung
        xor a                   ; Pause beenden: alles neu zeichnen (loescht den Text)
        ld (gstate),a
        jp draw_all
kp_pause:
        ld a,2
        ld (gstate),a
        call snd_stop
        ld hl,s_pause
        ld b,14
        ld c,13
        jp text_both

; ---- Farbraum anwenden: Attributtabelle, Palette/Modus blind schreiben ----
apply_mode:
        ld a,(mode_plus)
        or a
        jr z,am_classic
        ld hl,at_plus
        ld de,at_cur
        ld bc,14
        ldir
        call set_palette
        ld bc,0xBF3B
        ld a,0x40
        out (c),a
        ld bc,0xFF3B
        ld a,1
        out (c),a
        ret
am_classic:
        ld hl,at_cls
        ld de,at_cur
        ld bc,14
        ldir
        ld bc,0xBF3B
        ld a,0x40
        out (c),a
        ld bc,0xFF3B
        xor a
        out (c),a
        ret

set_palette:
        ld hl,pal_plus
        ld e,0
sp_loop:
        ld bc,0xBF3B
        ld a,e
        out (c),a
        ld bc,0xFF3B
        ld a,(hl)
        out (c),a
        inc hl
        inc e
        ld a,e
        cp 64
        jr nz,sp_loop
        ret

; ---- statische Grafik in beide Puffer ----
draw_all:
        ld a,0xFF
        ld (oby0),a
        ld (oby1),a
        ld (capy0),a
        ld (capy1),a
        ld (b2y0),a
        ld (b2y1),a
        ld a,(pagebits)
        and 8
        jr z,da_7first          ; Bank 5 angezeigt -> zuerst Bank 7 (verdeckt)
        call da_5
        call flip
        jp da_7
da_7first:
        call da_7
        call flip
        jp da_5
da_5:   ld a,0x40
        ld (dbase),a
        ld a,0x58
        ld (abase),a
        call draw_screen
        ld hl,oldx0
        jr pad_draw_cur
da_7:   ld a,0xC0
        ld (dbase),a
        ld a,0xD8
        ld (abase),a
        call draw_screen
        ld hl,oldx1
pad_draw_cur:
        push hl
        ld a,1
        ld (p_flag),a
        ld a,(padx)
        call put_pad
        pop hl
        ld a,(padx)
        ld (hl),a
        ret

draw_screen:
        ld a,(dbase)
        ld h,a
        ld l,0
        ld bc,0x1800
        xor a
        call fill
        ld a,(abase)
        ld h,a
        ld l,0
        ld bc,0x0300
        ld a,(at_cur)
        call fill
        ld a,(gstate)
        cp 3
        jr z,ds_hudt            ; Titelbild: nur Rekord im Kopf
        ld a,(nplay)
        cp 2
        jr nz,ds_h1
        call hud2_draw          ; zu zweit: beide Spieler im Kopf
        jr ds_fill22
ds_h1:  ld hl,s_punkte
        ld b,0
        ld c,0
        ld a,(at_cur+1)
        call print_str
        ld hl,s_leben
        ld b,0
        ld c,12
        ld a,(at_cur+1)
        call print_str
ds_hudt:
        ld hl,s_rekord
        ld b,0
        ld c,20
        ld a,(at_cur+1)
        call print_str
ds_fill22:
        ld a,(abase)
        add a,2
        ld h,a
        ld l,0xC2               ; Zeile 22, Spalte 2
        ld bc,28
        ld a,(at_cur+11)
        call fill
        ld a,(gstate)
        cp 3
        jr z,ds_noscore
        ld a,(nplay)
        cp 2
        jr z,ds_walls
        call print_score
        call print_lives
ds_noscore:
        call print_hi
ds_walls:
        call draw_walls
        call draw_bricks
        ld a,(gstate)
        cp 3
        jp z,title_overlay
        if LEVELS
        ld a,(lvlmsg)
        or a
        jp nz,lvl_msg
        endif
        ret

; HL = Ziel, BC = Laenge, A = Wert
fill:
        ld (hl),a
        ld d,h
        ld e,l
        inc de
        dec bc
        ldir
        ret

; B=Zeile, C=Spalte -> HL = Pixeladresse (Zeile 0 der Zelle), Puffer aus dbase
cell_pix:
        ld a,b
        and 0x18
        ld h,a
        ld a,(dbase)
        or h
        ld h,a
        ld a,b
        and 7
        rrca
        rrca
        rrca
        or c
        ld l,a
        ret

; B=Zeile, C=Spalte -> HL = Attributadresse, Puffer aus abase
cell_attr:
        ld a,b
        rrca
        rrca
        rrca
        and 3
        ld h,a
        ld a,(abase)
        add a,h
        ld h,a
        ld a,b
        and 7
        rrca
        rrca
        rrca
        or c
        ld l,a
        ret

; B=Zeile, C=Spalte, DE=Kachel (8 Bytes), A=Attribut; erhaelt B, C
put_tile:
        push af
        push de
        call cell_pix
        pop de
        push bc
        ld b,8
pt_l:   ld a,(de)
        ld (hl),a
        inc de
        inc h
        djnz pt_l
        pop bc
        call cell_attr
        pop af
        ld (hl),a
        ret

; HL = Text (0-terminiert), B=Zeile, C=Spalte, A=Attribut
print_str:
        ld (pattr),a
ps_loop:
        ld a,(hl)
        or a
        ret z
        inc hl
        push hl
        sub 32
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,font
        add hl,de
        ex de,hl
        ld a,(pattr)
        call put_tile
        pop hl
        inc c
        jr ps_loop

draw_walls:
        ld a,1
        ld (v_row),a
        xor a
        ld (v_col),a
dw_top:
        ld a,(v_row)
        ld b,a
        ld a,(v_col)
        ld c,a
        call dw_cell
        ld a,(v_col)
        inc a
        ld (v_col),a
        cp 32
        jr nz,dw_top
        ld a,2
        ld (v_row),a
dw_side:
        ld a,(v_row)
        ld b,a
        ld c,0
        call dw_cell
        ld c,1
        call dw_cell
        ld c,30
        call dw_cell
        ld c,31
        call dw_cell
        ld a,(v_row)
        inc a
        ld (v_row),a
        cp 24
        jr nz,dw_side
        ret
dw_cell:
        ld de,tile_solid
        ld a,(at_cur+2)
        jp put_tile

draw_bricks:
        ld hl,brickmap
        ld (bm_ptr),hl
        ld ix,at_cur+3
        ld a,BRICK_ROW0
        ld (v_row),a
        ld a,BRICK_ROWS
        ld (v_n),a
db_row:
        ld a,BRICK_COL0
        ld (v_col),a
        ld a,BRICK_COLS
        ld (v_m),a
db_col:
        ld hl,(bm_ptr)
        ld a,(hl)
        inc hl
        ld (bm_ptr),hl
        or a
        jr z,db_skip
        ld a,(v_row)
        ld b,a
        ld a,(v_col)
        ld c,a
        ld hl,(bm_ptr)
        dec hl
        ld a,(hl)
        call brick_draw
db_skip:
        ld a,(v_col)
        add a,2
        ld (v_col),a
        ld a,(v_m)
        dec a
        ld (v_m),a
        jr nz,db_col
        inc ix
        ld a,(v_row)
        inc a
        ld (v_row),a
        ld a,(v_n)
        dec a
        ld (v_n),a
        jr nz,db_row
        ret

; Stein zeichnen: A = Wert (1 Stein, 2 Stein 2 Treffer, 3 Metall), B = Zeile, C = linke Spalte; Puffer aus dbase/abase
brick_draw:
        ld (bd_v),a
        ld hl,at_cur+13
        cp 2
        jr z,bd_a
        ld hl,at_cur+12
        cp 3
        jr z,bd_a
        ld a,b                  ; Reihenfarbe
        sub BRICK_ROW0
        ld e,a
        ld d,0
        ld hl,at_cur+3
        add hl,de
bd_a:   ld a,(hl)
        ld (bd_attr),a
        ld de,tile_bl
        ld a,(bd_v)
        cp 3
        jr nz,bd_l
        ld de,tile_ml
bd_l:   ld a,(bd_attr)
        call put_tile
        inc c
        ld de,tile_br
        ld a,(bd_v)
        cp 3
        jr nz,bd_r
        ld de,tile_mr
bd_r:   ld a,(bd_attr)
        jp put_tile

; ===========================================================================
; Stufe 1: Schlaeger
; ===========================================================================
; Joystick 1 lesen, Position mit Beschleunigung aendern, in den verdeckten
; Puffer zeichnen (alte Position dieses Puffers loeschen)
frame_logic:
        ld a,(gstate)
        cp 3
        jr z,fl_demo
        call read_input
        jr fl_inp
fl_demo:
        call demo_pad
fl_inp:
        if AUTOPLAY
        call autoplay
        endif
        call ball_update
        if POWERUPS
        call pu_logic
        endif
        ld a,(pagebits)
        and 8
        ld hl,oldx0
        ld ix,obx0
        ld b,0x40               ; Bild zeigt Bank 7 -> zeichnen in Bank 5
        jr nz,fl_have
        ld hl,oldx1
        ld ix,obx1
        ld b,0xC0
fl_have:
        ld a,b
        ld (dbase),a
        push hl
        ld a,(ix+1)             ; alten Ball per XOR entfernen
        cp 0xFF
        jr z,fl_noball
        ld b,a
        ld a,(ix+0)
        call ball_xor
fl_noball:
        if POWERUPS
        call pu_erase
        endif
        xor a
        ld (p_flag),a
        pop hl
        push hl
        ld a,(hl)
        call put_pad
        ld a,1
        ld (p_flag),a
        ld a,(padx)
        call put_pad
        pop hl
        ld a,(padx)
        ld (hl),a
        ld a,(bx_h)             ; neuen Ball per XOR zeichnen
        ld (ix+0),a
        ld a,(by_h)
        ld (ix+1),a
        ld b,a
        ld a,(bx_h)
        if POWERUPS
        call ball_xor
        jp pu_draw
        else
        jp ball_xor
        endif

; Sinclair IF2 Joystick 1: Taste 6 = links (Bit 4), 7 = rechts (Bit 3) an Port 0xEFFE
read_input:
        jp ri_new               ; Joystick-Abfrage nach Spieler (siehe ri_new am Codeende)
        ds 28                   ; Rest der alten Abfrage (Platzhalter, damit die Adressen gleich bleiben)
ri_j1:
        bit 4,b
        jr z,ri_noleft
        ld c,0xFF
        jr ri_dir
ri_noleft:
        bit 3,b
        jr z,ri_none
        ld c,1
        jr ri_dir
ri_none:
        xor a
        ld (hold),a
        ld (hdir),a
        ret
ri_dir:
        ld a,(hdir)
        cp c
        jr z,ri_same
        ld a,c
        ld (hdir),a
        xor a
        ld (hold),a
        jr ri_speed
ri_same:
        ld a,(hold)
        cp 255
        jr z,ri_speed
        inc a
        ld (hold),a
ri_speed:
        ld a,(hold)
        ld b,PAD_SPD1
        cp PAD_T2
        jr c,ri_move
        ld b,PAD_SPD2
        cp PAD_T3
        jr c,ri_move
        ld b,PAD_SPD3
ri_move:
        ld a,(padx)
        bit 7,c
        jr nz,ri_left
        add a,b
        ld hl,padmax
        cp (hl)
        jr c,ri_store
        jr z,ri_store
        ld a,(hl)
        jr ri_store
ri_left:
        sub b
        jr c,ri_min
        cp PAD_MIN
        jr nc,ri_store
ri_min:
        ld a,PAD_MIN
ri_store:
        ld (padx),a
        ret

; A = x (Pixel), p_flag: 1 = Schlaeger zeichnen, 0 = loeschen; Puffer aus dbase
; Schlaeger 32 px breit, Zeilen 1..6 der Zellzeile PAD_ROW
put_pad:
        ld c,a
        and 7
        ld e,a                  ; E = Verschiebung
        ld a,c
        rrca
        rrca
        rrca
        and 0x1F
        ld c,a                  ; C = erste Spalte
        ld a,(p_flag)
        or a
        ld a,(pw)
        jr nz,pp_w
        ld a,PW_WIDE            ; loeschen: immer die groesste Breite
pp_w:   rrca
        rrca
        rrca
        and 0x1F
        ld d,a                  ; D = Zellen ohne Verschiebung
        ld a,0xFF
        ld (p_last),a
        ld a,e
        or a
        jr z,pp_sh0
        inc d
        ld a,d
        dec a
        ld (p_last),a           ; letzte Zelle bekommt die rechte Maske
pp_sh0: ld a,30
        sub c
        cp d
        jr nc,pp_go
        ld d,a                  ; nicht in die rechte Wand
pp_go:
        xor a
        ld (p_k),a
pp_cell:
        ld a,(p_flag)
        or a
        jr z,pp_have            ; loeschen: Maske 0
        ld a,(p_k)
        or a
        jr z,pp_first
        ld hl,p_last
        cp (hl)
        ld a,0xFF
        jr nz,pp_have
        ld hl,mask_right
        jr pp_idx
pp_first:
        ld hl,mask_left
pp_idx:
        ld a,e
        add a,l
        ld l,a
        ld a,0
        adc a,h
        ld h,a
        ld a,(hl)
pp_have:
        ld (p_mask),a
        ld b,PAD_ROW
        call cell_pix
        ld a,(p_mask)
        inc h
        ld b,6
pp_l:   ld (hl),a
        inc h
        djnz pp_l
        ld a,(p_k)
        inc a
        ld (p_k),a
        inc c
        dec d
        jr nz,pp_cell
        ret

mask_left:  db 0xFF,0x7F,0x3F,0x1F,0x0F,0x07,0x03,0x01
mask_right: db 0x00,0x80,0xC0,0xE0,0xF0,0xF8,0xFC,0xFE

; ===========================================================================
; Stufe 2: Ball
; ===========================================================================
ball_update:
        ld a,(bstate)
        or a
        jp nz,bu_fly
        call bu_follow
        ld a,(gstate)
        cp 3
        jr nz,bu_real
        ld hl,dcnt              ; Demo: nach 40 Bildern von allein starten
        inc (hl)
        ld a,(hl)
        cp 40
        ret c
        ld (hl),0
        jr bu_launch
bu_real:
        if AUTOPLAY
        ld a,(autocnt)
        inc a
        ld (autocnt),a
        cp 10
        ret c
        xor a
        ld (autocnt),a
        jr bu_launch
        endif
        call get_fire           ; Feuer = Taste 0 (Bit 0), Flanke
        ld b,a
        ld a,(firprev)
        ld c,a
        ld a,b
        ld (firprev),a
        or a
        ret z
        ld a,c
        or a
        ret nz
bu_launch:
        ld a,1                  ; Start
        ld (bstate),a
        if LEVELS
        call lvl_clear
        endif
        ld a,(launchdir)
        xor 1
        ld (launchdir),a
        ld e,5*4                ; Zone 5: nach rechts oben
        jr nz,bu_lz
        ld e,2*4                ; Zone 2: nach links oben
bu_lz:  ld a,(tempo)
        add a,a
        add a,a                 ; Stufe 0 des gewaehlten Tempos
        call tier_ptr
        jp load_vec

; A = Stufe (0..11), E = Byteversatz -> HL = Eintrag in zone_tab
tier_ptr:
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld d,0
        add hl,de
        ld de,zone_tab
        add hl,de
        ret

; HL -> vx, vy (je 8.8)
load_vec:
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld (vx_l),de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld (vy_l),de
        ret

bu_follow:
        ld a,(pw)
        srl a
        sub 2
        ld hl,padx
        add a,(hl)
        ld (bx_h),a
        ld a,BALL_Y0
        ld (by_h),a
        xor a
        ld (bx_l),a
        ld (by_l),a
        ret

bu_fly:
        call get_fire
        ld (firprev),a
        ; --- X-Schritt ---
        ld hl,(bx_l)
        ld (sv_bx),hl
        ld de,(vx_l)
        add hl,de
        ld (bx_l),hl
        ld a,(bx_h)
        cp BALL_XMIN
        jr nc,bu_xr
        ld a,BALL_XMIN
        ld (bx_h),a
        xor a
        ld (bx_l),a
        call fx_wall
        call neg_vx
        jr bu_xb
bu_xr:  cp BALL_XMAX+1
        jr c,bu_xb
        ld a,BALL_XMAX
        ld (bx_h),a
        xor a
        ld (bx_l),a
        call fx_wall
        call neg_vx
bu_xb:  call brick_hit
        or a
        jr z,bu_ystep
        ld hl,(sv_bx)           ; Stein getroffen: X-Schritt zurueck, X umkehren
        ld (bx_l),hl
        call neg_vx
        ; --- Y-Schritt ---
bu_ystep:
        ld hl,(by_l)
        ld (sv_by),hl
        ld de,(vy_l)
        add hl,de
        ld (by_l),hl
        ld a,(by_h)
        cp BALL_YMIN
        jr nc,bu_ynb
        ld a,BALL_YMIN
        ld (by_h),a
        xor a
        ld (by_l),a
        call fx_wall
        jp neg_vy
bu_ynb: call brick_hit
        or a
        jr z,bu_ypad
        ld hl,(sv_by)           ; Stein getroffen: Y-Schritt zurueck, Y umkehren
        ld (by_l),hl
        jp neg_vy
bu_ypad:
        ld a,(by_h)
bu_yb:  ld b,a                  ; B = by_h
        ld a,(vy_h)
        bit 7,a
        jp nz,bu_nopad          ; Ball steigt
        ld a,b
        cp BALL_Y0              ; Ballunterkante erreicht Schlaegeroberkante
        jp c,bu_nopad
        cp BALL_Y0+6            ; tiefer als die Schlaegerdicke: vorbei
        jp nc,bu_nopad
        ld a,(padx)
        ld c,a
        ld a,(bx_h)
        add a,4
        cp c
        jp c,bu_nopad           ; Ball rechts von ... links vom Schlaeger
        jp z,bu_nopad
        ld a,(pw)
        add a,c
        ld c,a
        ld a,(bx_h)
        cp c
        jp nc,bu_nopad          ; Ball rechts vom Schlaeger
        ld a,(bx_h)             ; Treffer: Zone = (Ballmitte - Schlaeger links) / 4
        add a,2
        ld hl,padx
        sub (hl)
        jr c,bu_z0
        ld c,a
        ld a,(pw)
        cp 32
        ld a,c
        jr nz,bu_zw
        cp 32
        jr c,bu_zn
        ld a,31
bu_zn:  srl a
        srl a
        jr bu_zok
bu_zw:  cp 48                   ; breit: Zone = Versatz / 6
        jr c,bu_zw1
        ld a,47
bu_zw1: ld c,0
bu_zw2: sub 6
        jr c,bu_zw3
        inc c
        jr bu_zw2
bu_zw3: ld a,c
        jr bu_zok
bu_z0:  xor a
bu_zok: add a,a
        add a,a                 ; * 4 Bytes je Zone
        ld b,a
        if SPEEDUP
        ld a,(balhits)          ; 4. und 12. Treffer: schneller
        cp 12
        jr nc,bu_spdn
        inc a
        ld (balhits),a
        ld c,1
        cp 4
        jr z,bu_spd
        ld c,2
        cp 12
        jr nz,bu_spdn
bu_spd: ld a,(spd)
        cp c
        jr nc,bu_spdn
        ld a,c
        ld (spd),a
        endif
bu_spdn:
        ld a,(tempo)            ; Stufe = Tempo*4 + Tempostufe
        add a,a
        add a,a
        if SPEEDUP
        ld hl,spd
        add a,(hl)
        ld hl,slowcnt           ; langsamer Ball: zwei Stufen tiefer
        ld c,(hl)
        inc c
        dec c
        jr z,bu_nsl
        dec (hl)
        sub 2
        jr nc,bu_nsl
        xor a
bu_nsl:
        endif
        ld e,b
        call tier_ptr
        call load_vec
        call fx_pad
        ld hl,dhit
        inc (hl)                ; Demo: Zielstelle wechselt
        ld a,BALL_Y0            ; Ball auf den Schlaeger setzen
        ld (by_h),a
        xor a
        ld (by_l),a
        if AUTOPLAY
        ld a,(hitcnt)
        inc a
        ld (hitcnt),a
        endif
        ret
bu_nopad:
        ld a,(by_h)
        cp BALL_LOST
        ret c
        if POWERUPS
        ld a,(b2ctx)
        or a
        jr z,bu_m1
        xor a                   ; zweiter Ball unten raus: einfach weg
        ld (b2on),a
        ret
bu_m1:  ld a,(b2on)
        or a
        jr z,bu_m2
        xor a                   ; Hauptball weg, zweiter Ball wird zum Hauptball
        ld (b2on),a
        ld hl,b2data
        ld de,bx_l
        ld bc,9
        ldir
        ld hl,obx0              ; Zeichenplaetze tauschen (die alten Bilder muessen noch weg)
        ld de,b2x0
        ld b,4
bu_sw:  ld a,(de)
        ld c,(hl)
        ld (hl),a
        ld a,c
        ld (de),a
        inc hl
        inc de
        djnz bu_sw
        ret
bu_m2:
        endif
        xor a                   ; unten raus: Leben verloren, Ball zurueck auf den Schlaeger
        ld (bstate),a
        call lose_life
        jp bu_follow

neg_vx:
        ld hl,(vx_l)
        xor a
        sub l
        ld l,a
        ld a,0
        sbc a,h
        ld h,a
        ld (vx_l),hl
        ret
neg_vy:
        ld hl,(vy_l)
        xor a
        sub l
        ld l,a
        ld a,0
        sbc a,h
        ld h,a
        ld (vy_l),hl
        ret

; Ball per XOR zeichnen/loeschen: A = x, B = y (Pixel), Puffer aus dbase
ball_xor:
        ld c,a
        and 7
        add a,a
        add a,a
        add a,a                 ; Verschiebung * 8
        ld e,a
        ld d,0
        ld hl,ball_spr
        add hl,de
        ex de,hl                ; DE = Sprite
        ld a,c
        rrca
        rrca
        rrca
        and 0x1F
        ld c,a                  ; C = Spalte
        ld a,4
        ld (p_k),a
bxo_loop: ld a,b
        and 0xC0
        rrca
        rrca
        rrca
        ld h,a
        ld a,b
        and 7
        or h
        ld h,a
        ld a,(dbase)
        or h
        ld h,a
        ld a,b
        and 0x38
        add a,a
        add a,a
        or c
        ld l,a
        ld a,(de)
        xor (hl)
        ld (hl),a
        inc de
        inc hl
        ld a,(de)
        xor (hl)
        ld (hl),a
        inc de
        inc b
        ld a,(p_k)
        dec a
        ld (p_k),a
        jr nz,bxo_loop
        ret


; Testbau: Schlaeger folgt dem fliegenden Ball, Trefferstelle wandert ueber alle Zonen
        if AUTOPLAY
autoplay:
        ld a,(bstate)
        or a
        ret z
        ld a,(hitcnt)
        ld b,a
        add a,a
        add a,a
        add a,b                 ; *5
        add a,3
        and 31
        ld b,a                  ; gewuenschte Trefferstelle
        ld a,(bx_h)
        ld hl,vx_h
        add a,(hl)              ; Vorhalt: Ball bewegt sich noch um vx
        add a,2
        sub b
        jr c,ap_min
        cp PAD_MIN
        jr nc,ap_1
ap_min: ld a,PAD_MIN
ap_1:   ld hl,padmax
        cp (hl)
        jr c,ap_2
        jr z,ap_2
        ld a,(hl)
ap_2:   ld (padx),a
        ret
        endif

; vx, vy je Zone (8.8, vorzeichenbehaftet): flach an den Raendern, steil in der Mitte; 4 Tempostufen
zone_tab:
        include "zones.inc"

ball_spr:
        include "ball.inc"

; ===========================================================================
; Stufe 4: Steine
; ===========================================================================
; Ball-Box (bx_h, by_h, 4x4) gegen das Steinraster. A=0: kein Stein, A=1: Steine
; entfernt (Karte, beide Puffer, Punkte, HUD)
brick_hit:
        if NOBRICKS
        xor a
        ret
        endif
        xor a
        ld (bh_any),a
        ld (bh_hit),a
        ld a,(by_h)
        cp BRICK_Y1+1
        jp nc,bh_none           ; Oberkante unterhalb der Steine
        add a,3                 ; Unterkante
        cp BRICK_Y0
        jp c,bh_none            ; Unterkante oberhalb der Steine
        sub BRICK_Y0
        srl a
        srl a
        srl a
        cp BRICK_ROWS
        jr c,bh_r1ok
        ld a,BRICK_ROWS-1
bh_r1ok:
        ld (bh_r1),a
        ld a,(by_h)
        sub BRICK_Y0
        jr nc,bh_r0ok
        xor a
        jr bh_r0st
bh_r0ok:
        srl a
        srl a
        srl a
bh_r0st:
        ld (bh_r),a
        ld a,(bx_h)
        sub 16
        srl a
        srl a
        srl a
        srl a
        ld (bh_c0),a
        ld a,(bx_h)
        add a,3
        sub 16
        srl a
        srl a
        srl a
        srl a
        ld (bh_c1),a
bh_row:
        ld a,(bh_c0)
        ld (bh_c),a
bh_col:
        ld a,(bh_r)             ; Index = Reihe*14 + Spalte
        ld e,a
        add a,a
        add a,a
        add a,a
        sub e
        add a,a
        ld b,a
        ld a,(bh_c)
        add a,b
        ld e,a
        ld d,0
        ld hl,brickmap
        add hl,de
        ld a,(hl)
        or a
        jr z,bh_next
        ld c,a
        ld a,1
        ld (bh_hit),a
        ld a,c
        cp 3
        jr z,bh_metal
        cp 2
        jr nz,bh_kill
        dec (hl)                ; Stein mit 2 Treffern: erst normal faerben, noch nicht weg
        ld a,(bh_r)
        call fx_brick
        call redraw_brick
        jr bh_next
bh_metal:
        call fx_metal           ; Metall: nur Abprall und Klang
        jr bh_next
bh_kill:
        ld (hl),0
        ld a,(bh_r)
        call fx_brick
        ld a,(bh_r)
        ld e,a
        ld d,0
        ld hl,pts_row
        add hl,de
        ld a,(hl)
        call add_score
        ld hl,bricks_left
        dec (hl)
        if SPEEDUP
        ld a,(bh_r)             ; oberste zwei Reihen: hoechstes Tempo
        cp 2
        jr nc,bh_nospd
        ld a,3
        ld (spd),a
bh_nospd:
        endif
        ld a,1
        ld (bh_any),a
        call erase_brick
        if POWERUPS
        call pu_spawn
        endif
bh_next:
        ld a,(bh_c1)
        ld b,a
        ld a,(bh_c)
        cp b
        jr nc,bh_nextrow
        inc a
        ld (bh_c),a
        jr bh_col
bh_nextrow:
        ld a,(bh_r1)
        ld b,a
        ld a,(bh_r)
        cp b
        jr nc,bh_done
        inc a
        ld (bh_r),a
        jp bh_row
bh_done:
        ld a,(bh_hit)
        or a
        ret z
        ld a,(bh_any)
        or a
        jr z,bh_ret1
        call score_both
        ld a,(bricks_left)
        or a
        jr nz,bh_ret1
        ld a,EVT_LEVEL
        ld (evt),a
bh_ret1:
        ld a,1
        ret
bh_none:
        xor a
        ret

; Stein (bh_r, bh_c) als normalen Reihenstein neu zeichnen (beide Puffer)
redraw_brick:
        call cap_toggle
        call redraw_brick_r
        jp cap_toggle
redraw_brick_r:
        ld a,0x40
        ld (dbase),a
        ld a,0x58
        ld (abase),a
        call rb_one
        ld a,0xC0
        ld (dbase),a
        ld a,0xD8
        ld (abase),a
rb_one: ld a,(bh_r)
        add a,BRICK_ROW0
        ld b,a
        ld a,(bh_c)
        add a,a
        add a,BRICK_COL0
        ld c,a
        ld a,1
        jp brick_draw

; Stein (bh_r, bh_c) aus beiden Puffern loeschen (Bitmap leer, Attribut = Hintergrund)
erase_brick:
        call cap_toggle
        call erase_brick_r
        jp cap_toggle
erase_brick_r:
        ld a,0x40
        ld (dbase),a
        ld a,0x58
        ld (abase),a
        call eb_one
        ld a,0xC0
        ld (dbase),a
        ld a,0xD8
        ld (abase),a
eb_one:
        ld a,(bh_r)
        add a,BRICK_ROW0
        ld b,a
        ld a,(bh_c)
        add a,a
        add a,BRICK_COL0
        ld c,a
        ld de,tile_blank
        ld a,(at_cur)
        call put_tile
        inc c
        ld de,tile_blank
        ld a,(at_cur)
        jp put_tile

; A = Punkte (BCD) addieren
add_score:
        ld b,a
        ld a,(gstate)
        cp 3
        ret z                   ; Demo zaehlt nicht
        ld a,(scorel)
        add a,b
        daa
        ld (scorel),a
        ld a,(scoreh)
        adc a,0
        daa
        ld (scoreh),a
        ld b,a                  ; neuer Rekord?
        ld a,(hih)
        cp b
        jr c,as_new
        ret nz
        ld a,(scorel)
        ld b,a
        ld a,(hil)
        cp b
        ret nc
as_new: ld a,(scorel)
        ld (hil),a
        ld a,(scoreh)
        ld (hih),a
        ld a,1
        ld (hidirty),a
        ret

; Punktestand (und neuer Rekord) in beide Puffer zeichnen
score_both:
        ld a,(gstate)
        cp 3
        ret z                   ; Titelbild: kein Punktestand im Kopf
        ld a,(nplay)
        cp 2
        jp z,hud2_both
        ld a,0x40
        ld (dbase),a
        ld a,0x58
        ld (abase),a
        call sb_one
        ld a,0xC0
        ld (dbase),a
        ld a,0xD8
        ld (abase),a
        call sb_one
        xor a
        ld (hidirty),a
        ret
sb_one: call print_score
        ld a,(hidirty)
        or a
        ret z
        jp print_hi

; HL = Adresse des niederwertigen BCD-Bytes (hoeherwertiges folgt), BC = Zeile/Spalte;
; 4 Ziffern in den Puffer aus dbase/abase
print_bcd:
        push bc
        ld e,(hl)
        inc hl
        ld d,(hl)
        ld a,d
        rrca
        rrca
        rrca
        rrca
        and 15
        add a,'0'
        ld (numbuf),a
        ld a,d
        and 15
        add a,'0'
        ld (numbuf+1),a
        ld a,e
        rrca
        rrca
        rrca
        rrca
        and 15
        add a,'0'
        ld (numbuf+2),a
        ld a,e
        and 15
        add a,'0'
        ld (numbuf+3),a
        xor a
        ld (numbuf+4),a
        pop bc
        ld hl,numbuf
        ld a,(at_cur+1)
        jp print_str

print_score:
        ld hl,scorel
        ld bc,7                 ; Zeile 0, Spalte 7
        jp print_bcd
print_hi:
        ld hl,hil
        ld bc,27
        jp print_bcd
print_lives:
        ld a,(lives)
        add a,'0'
        ld (numbuf),a
        xor a
        ld (numbuf+1),a
        ld hl,numbuf
        ld bc,18
        ld a,(at_cur+1)
        jp print_str

; Leben in beide Puffer zeichnen
lives_both:
        ld a,(nplay)
        cp 2
        jp z,hud2_both
        ld a,0x40
        ld (dbase),a
        ld a,0x58
        ld (abase),a
        call print_lives
        ld a,0xC0
        ld (dbase),a
        ld a,0xD8
        ld (abase),a
        jp print_lives

; Text HL bei B/C in beide Puffer
text_both:
        push hl
        push bc
        ld a,0x40
        ld (dbase),a
        ld a,0x58
        ld (abase),a
        ld a,(at_cur+1)
        call print_str
        pop bc
        pop hl
        ld a,0xC0
        ld (dbase),a
        ld a,0xD8
        ld (abase),a
        ld a,(at_cur+1)
        jp print_str

; ===========================================================================
; Stufe 5: Spielablauf
; ===========================================================================
; Ball unten raus: ein Leben weniger, Tempo zuruecksetzen
lose_life:
        ld a,(gstate)
        cp 3
        ret z                   ; Demo: kein Leben verloren
        ld a,(lives)
        dec a
        ld (lives),a
        xor a
        ld (spd),a
        ld (balhits),a
        call pu_reset
        ld a,FLASH_N
        ld (flashc),a
        call lives_both
        ld a,(nplay)
        cp 2
        jr nz,ll_1p
        ld a,(p_ctx+115)        ; Leben des anderen Spielers
        ld b,a
        ld a,(lives)
        or a
        jr nz,ll_alive
        ld a,b
        or a
        jr nz,ll_sw             ; ich bin raus, der andere lebt -> Wechsel
        jr ll_end               ; beide raus
ll_alive:
        ld a,b
        or a
        jp z,fx_lost            ; der andere ist raus: weiterspielen
ll_sw:  ld a,EVT_SWITCH
        ld (evt),a
        jp fx_lost
ll_1p:  ld a,(lives)
        or a
        jp nz,fx_lost
ll_end: ld a,EVT_OVER
        ld (evt),a
        ret

; Ereignisse nach dem Bild
events:
        ld a,(evt)
        or a
        ret z
        ld b,a
        xor a
        ld (evt),a
        ld a,b
        cp EVT_LEVEL
        jr z,ev_level
        cp EVT_SWITCH
        jp z,ev_switch
        ld a,1                  ; Spielende
        ld (gstate),a
        call fx_over
        ld hl,s_over
        ld b,14
        ld c,11
        call text_both
        call winner_text
        ld hl,s_again
        ld b,16
        ld c,5
        call text_both
        ld hl,s_menu
        ld b,18
        ld c,11
        jp text_both
ev_level:                       ; alle Steine weg: neues Brett, Ball wieder auf den Schlaeger
        call fx_clear
        call pu_reset
        if LEVELS
        ld a,(level)
        inc a
        cp NLEVELS
        jr c,ev_lv
        if OUTRO
        ld a,(gstate)
        or a
        jp z,outro
        endif
        xor a
ev_lv:  ld (level),a
        ld a,(gstate)
        or a
        jr nz,ev_nomsg
        ld a,1
        ld (lvlmsg),a
ev_nomsg:
        endif
        call refill_bricks
        xor a
        ld (bstate),a
        ld (spd),a
        ld (balhits),a
        jp draw_all

; Level (level) in die Steinkarte laden, zerstoerbare Steine zaehlen
refill_bricks:
        ld a,(level)
        ld e,a
        ld d,0
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        or a
        sbc hl,de               ; * 7
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl               ; * 112
        ld de,lvl_data
        add hl,de
        ld de,brickmap
        ld bc,BRICK_ROWS*BRICK_COLS
        ldir
        ld hl,brickmap
        ld b,BRICK_ROWS*BRICK_COLS
        ld c,0
rf_cnt: ld a,(hl)
        inc hl
        dec a
        cp 2
        jr nc,rf_no             ; nur Wert 1 und 2 zaehlen
        inc c
rf_no:  djnz rf_cnt
        ld a,c
        ld (bricks_left),a
        ret

; Pause: nur P (in keys). Spielende: Feuer (Flanke) startet ein neues Spiel
frozen_logic:
        ld a,(gstate)
        cp 2
        ret z
        ld a,0x7F               ; Taste M (Bit 2): zurueck zum Titelbild
        in a,(0xFE)
        cpl
        and 4
        jr z,fz_fire
        ld a,0x1F
        ld (mprev),a            ; gehaltene Tasten starten nichts
        jr to_title
fz_fire:
        ld a,0xEF
        in a,(0xFE)
        cpl
        and 1
        ld b,a
        ld a,(firprev)
        ld c,a
        ld a,b
        ld (firprev),a
        or a
        ret z
        ld a,c
        or a
        ret nz
        jr new_game
to_title:
        ld a,3
        ld (gstate),a
        call fx_music
        xor a
        ld (level),a
        ld (lvlmsg),a
        ld (bstate),a
        ld (spd),a
        ld (balhits),a
        ld (evt),a
        ld (dcnt),a
        call pu_reset
        call refill_bricks
        jp draw_all

new_game:
        call snd_stop
        call fx_start
        ld a,LIVES_START
        ld (lives),a
        xor a
        ld (scorel),a
        ld (scoreh),a
        ld (bstate),a
        ld (spd),a
        ld (balhits),a
        ld (gstate),a
        ld (evt),a
        ld (level),a
        call pu_reset
        ld a,1
        ld (lvlmsg),a
        ld (firprev),a          ; das Feuer dieses Drucks startet den Ball nicht
        call refill_bricks
        xor a
        ld (cur),a
        ld a,(nplay)
        cp 2
        jr nz,ng_go
        call swap_ctx           ; Spieler 1 sichern, Spieler 2 frisch aufbauen, Spieler 1 zurueckholen
        call ng_init
        call swap_ctx
ng_go:  jp draw_all

ng_init:
        ld a,LIVES_START
        ld (lives),a
        xor a
        ld (scorel),a
        ld (scoreh),a
        ld (level),a
        jp refill_bricks


; ===========================================================================
; Stufe 6: Titelbild, Demo, Menue
; ===========================================================================
; Demo-Schlaeger: folgt dem Ball (mit Vorhalt), wechselnde Trefferstelle, max. 4 px/Bild
demo_pad:
        ld a,(bstate)
        or a
        ret z
        ld a,(dhit)
        ld b,a
        add a,a
        add a,a
        add a,b                 ; * 5
        add a,3
        and 31
        ld b,a                  ; gewuenschte Trefferstelle
        ld a,(bx_h)
        ld hl,vx_h
        add a,(hl)
        add a,2
        sub b
        jr c,dp_min
        cp PAD_MIN
        jr nc,dp_1
dp_min: ld a,PAD_MIN
dp_1:   ld hl,padmax
        cp (hl)
        jr c,dp_2
        jr z,dp_2
        ld a,(hl)
dp_2:   ld b,a                  ; Ziel
        ld a,(padx)
        cp b
        ret z
        jr c,dp_right
        sub 4
        jr c,dp_t
        cp b
        jr nc,dp_st
dp_t:   ld a,b
        jr dp_st
dp_right:
        add a,4
        cp b
        jr c,dp_st
        ld a,b
dp_st:  ld (padx),a
        ret

; Menue per Joystick 1: hoch/runter (9/8) waehlt, links/rechts (6/7) aendert, Feuer (0) startet
menu_input:
        ld a,0xEF
        in a,(0xFE)
        cpl
        and 0x1F
        ld b,a
        ld a,(mprev)
        cpl
        and b
        ld c,a                  ; C = neue Flanken
        ld a,b
        ld (mprev),a
        bit 0,c
        jp nz,mn_start
        ld a,c
        and 6                   ; hoch oder runter
        jr z,mn_lr
        ld a,(msel)
        bit 1,c                 ; hoch (9)
        jr nz,mn_up
        inc a                   ; runter (8)
        cp 3
        jr c,mn_sm
        xor a
        jr mn_sm
mn_up:  or a
        jr nz,mn_u1
        ld a,3
mn_u1:  dec a
mn_sm:  ld (msel),a
        jp menu_refresh
mn_lr:  bit 4,c                 ; links
        jr nz,mn_dec
        bit 3,c                 ; rechts
        ret z
        ld a,(msel)
        cp 2
        jr nz,mn_r1
        ld a,2                  ; Zeile Spieler: rechts = 2
        ld (nplay),a
        jp menu_refresh
mn_r1:  or a
        ld a,(tempo)
        jr nz,mn_vinc
        cp 2
        ret nc
        inc a
        ld (tempo),a
        jp menu_refresh
mn_vinc:
        ld a,(vol)
        cp 5
        ret nc
        inc a
        jr mn_setvol
mn_dec: ld a,(msel)
        cp 2
        jr nz,mn_d1
        ld a,1                  ; Zeile Spieler: links = 1
        ld (nplay),a
        jp menu_refresh
mn_d1:  or a
        ld a,(tempo)
        jr nz,mn_vdec
        or a
        ret z
        dec a
        ld (tempo),a
        jp menu_refresh
mn_vdec:
        ld a,(vol)
        or a
        ret z
        dec a
mn_setvol:
        ld (vol),a
        or a
        jr z,mn_vdone
        ld (svol),a
mn_vdone:
        jp menu_refresh
mn_start:
        jp new_game

; Menue neu zeichnen ohne alles neu aufzubauen: Ball aus beiden Puffern nehmen
; (XOR mit der alten Position), Menuezellen schreiben, Ballplaetze leeren
menu_refresh:
        call fx_blip
        ld a,0x40
        ld (dbase),a
        ld a,(oby0)
        cp 0xFF
        jr z,mr_1
        ld b,a
        ld a,(obx0)
        call ball_xor
        ld a,0xFF
        ld (oby0),a
mr_1:   ld a,0xC0
        ld (dbase),a
        ld a,(oby1)
        cp 0xFF
        jr z,mr_2
        ld b,a
        ld a,(obx1)
        call ball_xor
        ld a,0xFF
        ld (oby1),a
mr_2:   ld a,0x40
        ld (dbase),a
        ld a,0x58
        ld (abase),a
        call menu_cells
        ld a,0xC0
        ld (dbase),a
        ld a,0xD8
        ld (abase),a
        jp menu_cells

; Titel (Grossschrift) und Menue ueber das Spielfeld (Puffer aus dbase/abase)
title_overlay:
        ld hl,s_title
        ld b,2
        ld c,8
        call print_big
menu_cells:
        ld hl,s_nomark
        ld a,(msel)
        or a
        jr nz,to_m1
        ld hl,s_mark
to_m1:  ld b,14
        ld c,7
        ld a,(at_cur+1)
        call print_str
        ld a,(msel)
        cp 1
        ld hl,s_mark
        jr z,to_m2
        ld hl,s_nomark
to_m2:  ld b,16
        ld c,7
        ld a,(at_cur+1)
        call print_str
        ld hl,s_tempo
        ld b,14
        ld c,9
        ld a,(at_cur+1)
        call print_str
        ld hl,s_ton
        ld b,16
        ld c,9
        ld a,(at_cur+1)
        call print_str
        ld a,(tempo)            ; Tempo-Name (8 Bytes je Eintrag)
        add a,a
        add a,a
        add a,a
        ld e,a
        ld d,0
        ld hl,s_tn
        add hl,de
        ld b,14
        ld c,17
        ld a,(at_cur+1)
        call print_str
        ld a,(vol)
        or a
        ld hl,s_aus
        jr z,to_v
        add a,'0'
        ld (numbuf),a
        ld a,' '
        ld (numbuf+1),a
        ld (numbuf+2),a
        xor a
        ld (numbuf+3),a
        ld hl,numbuf
to_v:   ld b,16
        ld c,17
        ld a,(at_cur+1)
        call print_str
        ld a,(msel)
        cp 2
        ld hl,s_mark
        jr z,to_m3
        ld hl,s_nomark
to_m3:  ld b,18
        ld c,7
        ld a,(at_cur+1)
        call print_str
        ld hl,s_spieler
        ld b,18
        ld c,9
        ld a,(at_cur+1)
        call print_str
        ld a,(nplay)
        add a,'0'
        ld (numbuf),a
        xor a
        ld (numbuf+1),a
        ld hl,numbuf
        ld b,18
        ld c,17
        ld a,(at_cur+1)
        call print_str
        ld hl,s_start
        ld b,20
        ld c,9
        ld a,(at_cur+1)
        jp print_str

; Grossschrift 16x16: HL = Text, B = Zeile (obere), C = Spalte; Regenbogen nach Spalte
print_big:
        ld a,(hl)
        or a
        ret z
        inc hl
        push hl
        push bc
        sub 32
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,font
        add hl,de               ; HL = Schriftkachel
        ld ix,bigbuf
        ld b,8
pb_ln:  ld a,(hl)
        inc hl
        push hl
        ld c,a
        rrca
        rrca
        rrca
        rrca
        and 15
        ld e,a
        ld d,0
        ld hl,dbl_tab
        add hl,de
        ld a,(hl)
        ld (ix+0),a
        ld (ix+1),a
        ld a,c
        and 15
        ld e,a
        ld hl,dbl_tab
        add hl,de
        ld a,(hl)
        ld (ix+8),a
        ld (ix+9),a
        inc ix
        inc ix
        pop hl
        ld a,b
        cp 5                    ; nach vier Zeilen: untere Kachelhaelfte
        jr nz,pb_nx
        ld de,8
        add ix,de
pb_nx:  djnz pb_ln
        pop bc
        push bc
        ld a,c                  ; Farbe: (Spalte/2) mod 8 -> Reihenfarbe
        rrca
        and 7
        ld e,a
        ld d,0
        ld hl,at_cur+3
        add hl,de
        ld a,(hl)
        ld (pbattr),a
        ld de,bigbuf
        call put_tile
        inc c
        ld de,bigbuf+8
        ld a,(pbattr)
        call put_tile
        dec c
        inc b
        ld de,bigbuf+16
        ld a,(pbattr)
        call put_tile
        inc c
        ld de,bigbuf+24
        ld a,(pbattr)
        call put_tile
        pop bc
        pop hl
        inc c
        inc c
        jp print_big

; Halbbyte -> 8 Bit mit verdoppelten Bits
dbl_tab:
        db 0x00,0x03,0x0C,0x0F,0x30,0x33,0x3C,0x3F,0xC0,0xC3,0xCC,0xCF,0xF0,0xF3,0xFC,0xFF

; ===========================================================================
; Stufe 7: AY-Sound
; ===========================================================================
; Kanalsatz (8 Bytes): +0 Zeiger, +2 Anfang (Schleife), +4 Zaehler, +5 Nennlautstaerke
; Schritt in der Sequenz: db Dauer, Lautstaerke; dw Periode (Dauer 0 = Ende, 255 = Schleife)
snd_init:
        ld hl,s_ch
        ld de,s_ch+1
        ld bc,23
        ld (hl),0
        ldir
        ld a,7                  ; Mischer: drei Toene an, Rauschen aus
        ld e,0x38
        call ay_set_e
        jp snd_update           ; Lautstaerken auf 0

; alle Kanaele stumm
snd_stop:
        push af
        push bc
        push de
        push hl
        push ix
        ld hl,s_ch
        ld de,s_ch+1
        ld bc,23
        ld (hl),0
        ldir
        call snd_update
        pop ix
        pop hl
        pop de
        pop bc
        pop af
        ret

; einmal je Bild
snd_update:
        ld ix,s_ch
        ld b,0
su_loop:
        ld a,(ix+0)
        or (ix+1)
        jr z,su_vol
        ld a,(ix+4)
        or a
        jr z,su_fetch
        dec (ix+4)
        jr su_vol
su_fetch:
        ld l,(ix+0)
        ld h,(ix+1)
        ld a,(hl)
        or a
        jr z,su_end
        cp 255
        jr nz,su_play
        ld a,(ix+2)             ; Schleife: Zeiger zurueck zum Anfang
        ld (ix+0),a
        ld a,(ix+3)
        ld (ix+1),a
        jr su_fetch
su_play:
        dec a
        ld (ix+4),a
        inc hl
        ld a,(hl)
        ld (ix+5),a
        inc hl
        ld e,(hl)
        inc hl
        ld d,(hl)
        inc hl
        ld (ix+0),l
        ld (ix+1),h
        ld a,b
        add a,a
        call ay_set_e           ; Periode niederwertig (Register 0/2/4)
        ld a,b
        add a,a
        inc a
        ld e,d
        call ay_set_e           ; Periode hoeherwertig
        jr su_vol
su_end:
        xor a
        ld (ix+0),a
        ld (ix+1),a
        ld (ix+5),a
su_vol:
        ld a,(vol)
        add a,a
        add a,a
        add a,a
        add a,a
        add a,(ix+5)
        ld e,a
        ld d,0
        ld hl,vol_tab
        add hl,de
        ld e,(hl)
        ld a,b
        add a,8
        call ay_set_e
        ld de,8
        add ix,de
        inc b
        ld a,b
        cp 3
        jr nz,su_loop
        ret

; AY-Register A = Wert E (BC bleibt erhalten)
ay_set_e:
        push bc
        ld bc,0xFFFD
        out (c),a
        ld a,e
        ld b,0xBF
        out (c),a
        pop bc
        ret

; HL = Sequenz, A = Kanal 0..2 starten (Anfang im naechsten Bild)
snd_play:
        push hl
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        ld de,s_ch
        add hl,de
        pop de
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld (hl),e
        inc hl
        ld (hl),d
        inc hl
        ld (hl),0
        ret

; Effekte (alle Register bleiben erhalten); im Titelbild nur Musik und Menueklaenge
fx_play:
        push af
        ld a,(gstate)
        cp 3
        jr nz,fp_go
        pop af
        ret
fp_go:  pop af
        jp snd_play

fx_brick:                       ; A = Reihe
        push af
        push bc
        push de
        push hl
        add a,a
        ld e,a
        ld d,0
        ld hl,sq_brick_tab
        add hl,de
        ld e,(hl)
        inc hl
        ld d,(hl)
        ex de,hl
        xor a
        call fx_play
        jp fx_end
fx_wall:
        push af
        push bc
        push de
        push hl
        ld hl,sq_wall
        ld a,1
        call fx_play
        jp fx_end
fx_metal:
        push af
        push bc
        push de
        push hl
        ld hl,sq_metal
        ld a,1
        call fx_play
        jp fx_end
fx_pad:
        push af
        push bc
        push de
        push hl
        ld hl,sq_pad
        ld a,1
        call fx_play
        jp fx_end
fx_lost:
        push af
        push bc
        push de
        push hl
        ld hl,sq_lost_a
        xor a
        call fx_play
        ld hl,sq_lost_b
        ld a,1
        call fx_play
        jp fx_end
fx_clear:
        push af
        push bc
        push de
        push hl
        ld hl,sq_clear_a
        xor a
        call fx_play
        ld hl,sq_clear_b
        ld a,1
        call fx_play
        jp fx_end
fx_over:
        push af
        push bc
        push de
        push hl
        ld hl,sq_over_a
        xor a
        call snd_play
        ld hl,sq_over_b
        ld a,1
        call snd_play
        jp fx_end
fx_pu:
        push af
        push bc
        push de
        push hl
        ld hl,sq_pu
        ld a,2
        call fx_play
        jp fx_end
fx_blip:
        push af
        push bc
        push de
        push hl
        ld hl,sq_blip
        ld a,2
        call snd_play
        jp fx_end
fx_start:
        push af
        push bc
        push de
        push hl
        ld hl,sq_start
        ld a,2
        call snd_play
        jp fx_end
fx_music:
        push af
        push bc
        push de
        push hl
        ld hl,sq_mus_a
        xor a
        call snd_play
        ld hl,sq_mus_b
        ld a,1
        call snd_play
fx_end: pop hl
        pop de
        pop bc
        pop af
        ret

        include "sound.inc"

; ===========================================================================
; Stufe 8: Levelmeldung (Reihe 14: LEVEL n, Reihe 15: Name) bis der Ball startet
; ===========================================================================
lvl_msg:
        ld a,(nplay)
        cp 2
        jr nz,lm_no2
        ld hl,s_spieler         ; "SPIELER n" ueber der Levelmeldung
        ld de,hudbuf
lm_c:   ld a,(hl)
        or a
        jr z,lm_d
        ld (de),a
        inc hl
        inc de
        jr lm_c
lm_d:   ld a,(cur)
        add a,'1'
        ld (de),a
        inc de
        xor a
        ld (de),a
        ld hl,hudbuf
        ld b,13
        ld c,11
        ld a,(at_cur+1)
        call print_str
lm_no2: ld hl,s_level
        ld b,14
        ld c,12
        ld a,(at_cur+1)
        call print_str
        ld a,(level)
        inc a
        ld hl,numbuf
        cp 10
        jr c,lm_one
        ld (hl),'1'
        inc hl
        sub 10
lm_one: add a,'0'
        ld (hl),a
        inc hl
        ld (hl),0
        ld hl,numbuf
        ld b,14
        ld c,18
        ld a,(at_cur+1)
        call print_str
        ld a,(level)            ; Name: 17 Bytes je Level
        ld l,a
        ld h,0
        add hl,hl
        add hl,hl
        add hl,hl
        add hl,hl
        ld e,a
        ld d,0
        add hl,de
        ld de,lvl_names
        add hl,de
        ld b,15
        ld c,8
        ld a,(at_cur+1)
        jp print_str

; Meldung in beiden Puffern loeschen (beim Start des Balls)
lvl_clear:
        ld a,(lvlmsg)
        or a
        ret z
        xor a
        ld (lvlmsg),a
        push bc
        push de
        push hl
        ld a,0x40
        ld (dbase),a
        ld a,0x58
        ld (abase),a
        call lc_one
        ld a,0xC0
        ld (dbase),a
        ld a,0xD8
        ld (abase),a
        call lc_one
        pop hl
        pop de
        pop bc
        ret
lc_one: ld b,13
lc_row: ld c,8
lc_col: ld de,tile_blank
        ld a,(at_cur)
        call put_tile
        inc c
        ld a,c
        cp 24
        jr nz,lc_col
        inc b
        ld a,b
        cp 16
        jr nz,lc_row
        ret

        include "levels.inc"

; ---- Daten ----
s_punkte:   db "PUNKTE 0000",0
s_leben:    db "LEBEN ",0
s_rekord:   db "REKORD ",0
s_pause:    db "PAUSE",0
s_over:     db "SPIELENDE",0
s_again:    db "FEUER FUER NEUES SPIEL",0
s_menu:     db "M = MENUE",0
s_level:    db "LEVEL ",0
s_title:    db "BREAKOUT",0
s_tempo:    db "TEMPO",0
s_ton:      db "TON",0
s_tn:       db "LANGSAM",0,"NORMAL ",0,"SCHNELL",0
s_aus:      db "AUS",0
s_start:    db "FEUER = START",0
s_spieler:  db "SPIELER ",0
s_win_1:    db "SPIELER 1 GEWINNT",0
s_win_2:    db "SPIELER 2 GEWINNT",0
s_tie:      db "UNENTSCHIEDEN",0
s_mark:     db ">",0
s_nomark:   db " ",0

tile_solid: db 255,255,255,255,255,255,255,255
tile_blank: db 0,0,0,0,0,0,0,0
pts_row:    db 7,7,5,5,3,3,1,1      ; Punkte je Steinreihe (BCD, oben nach unten)
tile_bl:    db 255,255,255,255,255,255,255,0
tile_br:    db 254,254,254,254,254,254,254,0
tile_ml:    db 255,255,255,0xDB,0xDB,255,255,0
tile_mr:    db 254,254,254,0xB6,0xB6,254,254,0

; bg, hud, wand, 8 Steinreihen, Schlaeger, Metall, Stein 2 Treffer
at_plus:    db 0x07,0x07,0x80, 0x40,0x41,0x42,0x43,0x44,0x45,0x46,0x47, 0x07, 0x80,0x07
at_cls:     db 0x47,0x47,0x47, 0x42,0x02,0x46,0x06,0x44,0x45,0x41,0x43, 0x47, 0x07,0x47

; ULAplus-Palette GGGRRRBB: CLUT0 Standard, CLUT1 Regenbogen, CLUT2 Wand
pal_plus:
        db 0x00,0x03,0x1C,0x1F,0xE0,0xE3,0xFC,0xFF
        db 0x00,0x03,0x1C,0x1F,0xE0,0xE3,0xFC,0xFF
        db 0x1C,0x7C,0xDC,0xE0,0xE3,0x4B,0x37,0x1F
        db 0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        db 0x92,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        db 0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        db 0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
        db 0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00

font:
        include "font.inc"

; ===========================================================================
; Stufe 9: Kapseln und Power-ups
; ===========================================================================
; Alles zuruecksetzen (neues Spiel / Level / Leben verloren)
pu_reset:
        ld a,PW_WIDE-16
        ld (pw),a
        ld a,PAD_MAX
        ld (padmax),a
        xor a
        ld (slowcnt),a
        ld (cap_on),a
        ld (b2on),a
        ld (b2ctx),a
        ret

rand:   ld a,(rnd)
        ld b,a
        add a,a
        add a,a
        add a,b
        ld b,a
        ld a,(frame)
        add a,b
        inc a
        ld (rnd),a
        ret

; nach einem zerstoerten Stein (bh_r, bh_c): vielleicht faellt eine Kapsel
pu_spawn:
        ld a,(gstate)
        or a
        ret nz
        ld a,(cap_on)
        or a
        ret nz
        ld a,(capy0)
        ld b,a
        ld a,(capy1)
        and b
        inc a
        ret nz                  ; alte Bilder noch nicht entfernt
        call rand
        srl a
        srl a
        srl a
        cp 6                    ; etwa jeder fuenfte Stein
        ret nc
        call rand
        and 7
        ld e,a
        ld d,0
        ld hl,cap_tab
        add hl,de
        ld a,(hl)
        ld (cap_type),a
        ld a,(bh_c)
        add a,a
        add a,BRICK_COL0
        ld (cap_col),a
        ld a,(bh_r)
        add a,a
        add a,a
        add a,a
        add a,BRICK_Y0
        ld (cap_y),a
        ld a,1
        ld (cap_on),a
        ret
cap_tab: db 0,0,0,1,1,3,3,2

; Kapsel B = A (Pixelzeile), C = Zelle, Puffer aus dbase: per XOR zeichnen/loeschen
cap_xor:
        ld a,(cap_type)
        add a,a
        add a,a
        add a,a
        add a,a
        ld e,a
        ld d,0
        ld hl,cap_spr
        add hl,de
        ex de,hl
        ld a,8
        ld (p_k),a
        jp bxo_loop

; Kapselbilder in beiden Puffern wechseln (vor/nach dem Zeichnen von Steinen)
cap_toggle:
        ld a,0x40
        ld (dbase),a
        ld a,(capy0)
        cp 0xFF
        jr z,ct_1
        ld b,a
        ld a,(capc0)
        ld c,a
        call cap_xor
ct_1:   ld a,0xC0
        ld (dbase),a
        ld a,(capy1)
        cp 0xFF
        ret z
        ld b,a
        ld a,(capc1)
        ld c,a
        jp cap_xor

; alte Bilder (zweiter Ball, Kapsel) im Zeichenpuffer entfernen; IX = Platz dieses Puffers
pu_erase:
        ld a,(ix+0x48)
        cp 0xFF
        jr z,pe_c
        ld b,a
        ld a,(ix+0x47)
        call ball_xor
        ld (ix+0x48),0xFF
pe_c:   ld a,(ix+0x44)
        cp 0xFF
        ret z
        ld b,a
        ld c,(ix+0x43)
        call cap_xor
        ld (ix+0x44),0xFF
        ret

; neue Bilder zeichnen
pu_draw:
        ld a,(b2on)
        or a
        jr z,pd_cap
        ld a,(b2data+1)
        ld (ix+0x47),a
        ld a,(b2data+3)
        ld (ix+0x48),a
        ld b,a
        ld a,(b2data+1)
        call ball_xor
pd_cap: ld a,(cap_on)
        or a
        ret z
        ld a,(cap_col)
        ld (ix+0x43),a
        ld c,a
        ld a,(cap_y)
        ld (ix+0x44),a
        ld b,a
        jp cap_xor

; zweiter Ball und Kapsel bewegen
pu_logic:
        ld a,(gstate)
        or a
        ret nz
        ld a,(b2on)
        or a
        jr z,pl_cap
        call b2_swap
        ld a,1
        ld (b2ctx),a
        call ball_update
        xor a
        ld (b2ctx),a
        call b2_swap
pl_cap: ld a,(cap_on)
        or a
        ret z
        ld hl,cap_y
        inc (hl)
        ld a,(hl)
        add a,8
        cp 176                  ; Schlaegerzeile erreicht
        ret c
        xor a
        ld (cap_on),a
        ld a,(cap_col)
        add a,a
        add a,a
        add a,a
        ld c,a                  ; x der Kapsel
        ld a,(padx)
        ld b,a
        ld a,c
        add a,16
        cp b
        ret c
        ret z                   ; links vom Schlaeger
        ld a,(pw)
        add a,b
        ld b,a
        ld a,c
        cp b
        ret nc                  ; rechts vom Schlaeger
        jp pu_catch

b2_swap:
        ld hl,bx_l
        ld de,b2data
        ld b,9
b2s_l:  ld a,(de)
        ld c,(hl)
        ld (hl),a
        ld a,c
        ld (de),a
        inc hl
        inc de
        djnz b2s_l
        ret

; Kapsel gefangen
pu_catch:
        ld a,(cap_type)
        or a
        jr z,pc_wide
        dec a
        jr z,pc_slow
        dec a
        jr z,pc_life
        ld a,(bstate)           ; Mehrfachball: nur wenn der Ball fliegt und noch keiner da ist
        or a
        jr z,pc_end
        ld a,(b2on)
        or a
        jr nz,pc_end
        ld hl,bx_l
        ld de,b2data
        ld bc,9
        ldir
        ld hl,(b2data+4)        ; zweiter Ball fliegt in die Gegenrichtung
        ld a,h
        or l
        jr nz,pc_neg
        ld hl,BALL_VX
        jr pc_set
pc_neg: xor a
        sub l
        ld l,a
        ld a,0
        sbc a,h
        ld h,a
pc_set: ld (b2data+4),hl
        ld a,1
        ld (b2on),a
        jr pc_end
pc_wide:
        ld a,PW_WIDE
        ld (pw),a
        ld a,PAD_MAX-16
        ld (padmax),a
        ld a,(padx)
        cp PAD_MAX-15
        jr c,pc_end
        ld a,PAD_MAX-16
        ld (padx),a
        jr pc_end
pc_slow:
        ld a,6
        ld (slowcnt),a
        jr pc_end
pc_life:
        ld a,(lives)
        cp 9
        jr nc,pc_end
        inc a
        ld (lives),a
        call lives_both
pc_end: jp fx_pu


; ===========================================================================
; Stufe 10: Verlustblitz, Abspann
; ===========================================================================
FLASH_N     equ 7

; Verlustblitz ueber die Attribute: Waende (grauer Rahmen) in beiden Puffern kurz rot (Brick-Reihe 1), dann zurueck
; (Palette- und Randblitz hinterliessen auf dem Geraet Flecken bzw. waren unsichtbar)
fl_flash:
        ld a,(flashc)
        or a
        ret z
        dec a
        ld (flashc),a
        jr z,ff_off
        cp FLASH_N-1
        ret nz
        ld a,(at_cur+3)         ; rot
        jr wall_attr
ff_off: ld a,(at_cur+2)         ; Wandfarbe
; A = Attribut fuer Kopfwand (Zeile 1) und Seitenwaende (Zeilen 2..23) in beiden Puffern
wall_attr:
        ld c,a
        ld hl,0x5800+32
        ld de,0xD800+32
        ld b,32
wa_top: ld (hl),c
        ld a,c
        ld (de),a
        inc hl
        inc de
        djnz wa_top
        ld b,22
wa_row: ld (hl),c               ; Spalte 0
        ld a,c
        ld (de),a
        inc hl
        inc de
        ld (hl),c               ; Spalte 1
        ld (de),a
        inc hl
        inc de
        ld a,l
        add a,28
        ld l,a
        ld a,e
        add a,28
        ld e,a
        ld a,c                  ; Spalte 30 und 31 (HL steht auf Spalte 2, +28 = Spalte 30)
        ld (hl),c
        ld (de),a
        inc hl
        inc de
        ld (hl),c
        ld (de),a
        inc hl
        inc de
        djnz wa_row
        ret

; Abspann: alle Level geschafft
outro:
        xor a
        ld (bstate),a
        ld (spd),a
        ld (balhits),a
        ld (level),a
        ld (lvlmsg),a           ; keine Levelmeldung
        ld hl,brickmap          ; auch Metallsteine weg
        ld de,brickmap+1
        ld bc,BRICK_ROWS*BRICK_COLS-1
        ld (hl),a
        ldir
        call draw_all           ; leeres Spielfeld
        ld a,1
        ld (gstate),a
        ld hl,s_win1
        ld b,11
        ld c,10
        call text_both
        ld hl,s_win2
        ld b,13
        ld c,6
        call text_both
        ld hl,s_again
        ld b,16
        ld c,5
        call text_both
        ld hl,s_menu
        ld b,18
        ld c,11
        jp text_both
s_win1:     db "GRATULATION!",0
s_win2:     db "ALLE LEVEL GESCHAFFT",0

; ===========================================================================
; Stufe 11: Zwei Spieler abwechselnd
; ===========================================================================
; Fuer den ruhenden Spieler liegt der Spielstand in p_ctx:
; Steinkarte 112, bricks_left 1, Punkte 2 (BCD lo/hi), Leben 1, Level 1 = 117 Bytes
swap_ctx:
        ld de,p_ctx
        ld hl,brickmap
        ld b,112
        call xs
        ld hl,bricks_left
        ld b,1
        call xs
        ld hl,scorel
        ld b,2
        call xs
        ld hl,lives
        ld b,1
        call xs
        ld hl,level
        ld b,1
xs:     ld a,(de)
        ld c,(hl)
        ld (hl),a
        ld a,c
        ld (de),a
        inc hl
        inc de
        djnz xs
        ret

; nach dem Verlust: anderer Spieler ist dran
ev_switch:
        call swap_ctx
        ld a,(cur)
        xor 1
        ld (cur),a
        xor a
        ld (bstate),a
        ld (spd),a
        ld (balhits),a
        ld a,1
        ld (lvlmsg),a
        jp draw_all

; Feuer: siehe gf_new am Codeende (nur der Joystick des aktiven Spielers)
get_fire:
        jp gf_new
        ds 24

; Kopfzeile zu zweit: ">P1 0000 L3     P2 0000 L3" (aktiver Spieler mit >)
hud2_build:
        push ix
        ld hl,hudbuf
        ld de,hudbuf+1
        ld bc,31
        ld (hl),' '
        ldir
        xor a
        ld (hudbuf+32),a
        ld ix,hudbuf
        xor a
        call hb_pl
        ld ix,hudbuf+16
        ld a,1
        call hb_pl
        pop ix
        ret
hb_pl:  ld c,a
        ld a,(cur)
        cp c
        ld a,' '
        jr nz,hb_nm
        ld a,'>'
hb_nm:  ld (ix+0),a
        ld (ix+1),'P'
        ld a,c
        add a,'1'
        ld (ix+2),a
        ld a,(cur)
        cp c
        jr z,hb_live
        ld hl,(p_ctx+113)
        ld a,(p_ctx+115)
        jr hb_go
hb_live:
        ld hl,(scorel)
        ld a,(lives)
hb_go:  ld b,a
        ld a,h
        rrca
        rrca
        rrca
        rrca
        and 15
        add a,'0'
        ld (ix+4),a
        ld a,h
        and 15
        add a,'0'
        ld (ix+5),a
        ld a,l
        rrca
        rrca
        rrca
        rrca
        and 15
        add a,'0'
        ld (ix+6),a
        ld a,l
        and 15
        add a,'0'
        ld (ix+7),a
        ld (ix+9),'L'
        ld a,b
        add a,'0'
        ld (ix+10),a
        ret
hud2_draw:
        call hud2_build
hud2_print:
        ld hl,hudbuf
        ld bc,0
        ld a,(at_cur+1)
        jp print_str
hud2_both:
        call hud2_build
        ld a,0x40
        ld (dbase),a
        ld a,0x58
        ld (abase),a
        call hud2_print
        ld a,0xC0
        ld (dbase),a
        ld a,0xD8
        ld (abase),a
        call hud2_print
        xor a
        ld (hidirty),a
        ret

; Sieger am Spielende (nur zu zweit)
winner_text:
        ld a,(nplay)
        cp 2
        ret nz
        ld hl,(p_ctx+113)       ; Punkte des anderen
        ld de,(scorel)          ; Punkte des aktiven
        or a
        sbc hl,de
        jr z,wt_tie
        ld a,(cur)
        jr c,wt_p               ; anderer hat weniger: aktiver gewinnt
        xor 1
wt_p:   or a
        ld hl,s_win_1
        jr z,wt_pr
        ld hl,s_win_2
wt_pr:  ld b,13
        ld c,7
        jp text_both
wt_tie: ld hl,s_tie
        ld b,13
        ld c,9
        jp text_both

p_ctx:  ds 117
hudbuf: ds 34

        include "caps.inc"

; --- Stufe 11b: Joystick nach aktivem Spieler ------------------------------
; Spieler 1 (oder Einzelspieler): Joystick 1 (Taste 6 links, 7 rechts, 0 Feuer)
; Spieler 2 (nur zu zweit):       Joystick 2 (Taste 1 links, 2 rechts, 5 Feuer)
ri_new: ld a,(nplay)
        cp 2
        jr nz,ri_n1
        ld a,(cur)
        or a
        jr z,ri_n1
        ld a,0xF7
        in a,(0xFE)
        cpl
        ld c,a
        ld b,0
        bit 0,c
        jr z,ri_n2
        set 4,b
ri_n2:  bit 1,c
        jr z,ri_n3
        set 3,b
ri_n3:  jp ri_j1
ri_n1:  ld a,0xEF
        in a,(0xFE)
        cpl
        ld b,a
        jp ri_j1
gf_new: ld a,(nplay)
        cp 2
        jr nz,gf_1
        ld a,(cur)
        or a
        jr z,gf_1
        ld a,0xF7
        in a,(0xFE)
        cpl
        and 0x10
        ret z
        ld a,1
        ret
gf_1:   ld a,0xEF
        in a,(0xFE)
        cpl
        and 1
        ret

code_end:
        end start
