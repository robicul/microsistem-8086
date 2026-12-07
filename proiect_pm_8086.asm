; ============================================================
; proiect proiectarea cu microprocesoare
; microsistem cu 8086 - rutinele de control
; autor: stanciu robert-vasile, subgrupa ti 3.2
; an universitar 2026-2027
; ============================================================
; codul se scrie in eprom de la adresa f0000h (cs = 0f000h)
; eprom-ul ocupa e0000h - fffffh

; ---------- pozitia microcomutatoarelor ----------
; s1 = 1 (off) -> 8251 la 0bf0h, s1 = 0 (on) -> 0af0h
; s2 = 1 (off) -> 8255 la 0d70h, s2 = 0 (on) -> 0c70h
S1POS       EQU 1
S2POS       EQU 1

IF S1POS
P8251_D     EQU 0BF0H       ; registru date 8251
P8251_C     EQU 0BF2H       ; registru control/stare 8251
ELSE
P8251_D     EQU 0AF0H
P8251_C     EQU 0AF2H
ENDIF

IF S2POS
P8255_A     EQU 0D70H       ; port a - date imprimanta
P8255_B     EQU 0D72H       ; port b - nefolosit
P8255_C     EQU 0D74H       ; port c - stb, busy, ack
P8255_CT    EQU 0D76H       ; registru control 8255
ELSE
P8255_A     EQU 0C70H
P8255_B     EQU 0C72H
P8255_C     EQU 0C74H
P8255_CT    EQU 0C76H
ENDIF

; ---------- porturile perifericelor ----------
P_LED       EQU 0E00H       ; latch led-uri (scriere)
P_SEG       EQU 0E02H       ; latch segmente (scriere)
P_RANG      EQU 0E04H       ; latch ranguri (scriere)
P_COL       EQU 0E06H       ; latch coloane tastatura (scriere)
P_RAND      EQU 0E08H       ; buffer randuri tastatura (citire)

; ---------- segment de date (ram) ----------
DATE SEGMENT AT 0040H        ; imediat dupa tabela de intreruperi
LED_STARE   DB ?            ; copie a starii led-urilor (latch-ul nu se poate citi)
DATE ENDS

; ---------- segment de cod (eprom) ----------
COD SEGMENT
    ASSUME CS:COD, DS:DATE

; ------------------------------------------------------------
; program principal - initializari si exemplu de folosire
; dupa reset se ajunge aici prin saltul de la ffff0h (sfarsitul fisierului)
; ------------------------------------------------------------
START:
    CLI
    MOV AX, 0F00H           ; stiva la sfarsitul ram-ului
    MOV SS, AX
    MOV SP, 1000H
    MOV AX, DATE
    MOV DS, AX

    MOV LED_STARE, 0
    MOV DX, P_LED           ; toate led-urile stinse
    XOR AL, AL
    OUT DX, AL
    MOV DX, P_RANG          ; afisaj stins
    OUT DX, AL

    CALL INIT_8251
    CALL INIT_8255

BUCLA:
    CALL SCAN_TAST          ; al = cod tasta sau 0ffh
    CMP AL, 0FFH
    JE BUCLA
    MOV AH, 0               ; afisez codul tastei pe rangul 0
    CALL AFIS_HEXA
    ADD AL, '0'             ; il trimit si pe seriala
    CALL TX_SERIAL
    JMP BUCLA

; ------------------------------------------------------------
; init_8251 - programarea interfetei seriale
; intrari: -
; iesiri: -
; mod: asincron, 8 biti, fara paritate, 1 bit stop, factor x16
; ------------------------------------------------------------
INIT_8251 PROC NEAR
    PUSH AX
    PUSH DX
    MOV DX, P8251_C
    XOR AL, AL              ; secventa de aducere in stare cunoscuta
    OUT DX, AL
    CALL DELAY_SCURT
    OUT DX, AL
    CALL DELAY_SCURT
    OUT DX, AL
    CALL DELAY_SCURT
    MOV AL, 40H             ; reset intern
    OUT DX, AL
    CALL DELAY_SCURT
    MOV AL, 4EH             ; cuvant de mod: 01 00 11 10
    OUT DX, AL
    CALL DELAY_SCURT
    MOV AL, 37H             ; cuvant de comanda: rts, er, rxe, dtr, txen
    OUT DX, AL
    POP DX
    POP AX
    RET
INIT_8251 ENDP

; ------------------------------------------------------------
; init_8255 - programarea interfetei paralele
; intrari: -
; iesiri: -
; mod 0: port a iesire, port b iesire, c sus intrare, c jos iesire
; ------------------------------------------------------------
INIT_8255 PROC NEAR
    PUSH AX
    PUSH DX
    MOV DX, P8255_CT
    MOV AL, 88H             ; 1 00 0 1 0 0 0
    OUT DX, AL
    MOV AL, 01H             ; pc0 = 1, stb inactiv
    OUT DX, AL
    POP DX
    POP AX
    RET
INIT_8255 ENDP

; ------------------------------------------------------------
; tx_serial - emisie caracter pe interfata seriala
; intrari: al = caracterul de transmis
; iesiri: -
; ------------------------------------------------------------
TX_SERIAL PROC NEAR
    PUSH AX
    PUSH DX
    MOV AH, AL              ; salvez caracterul
    MOV DX, P8251_C
ASTEAPTA_TX:
    IN AL, DX               ; citesc starea
    TEST AL, 01H            ; txrdy = 1 ?
    JZ ASTEAPTA_TX
    MOV AL, AH
    MOV DX, P8251_D
    OUT DX, AL
    POP DX
    POP AX
    RET
TX_SERIAL ENDP

; ------------------------------------------------------------
; rx_serial - receptie caracter de pe interfata seriala
; intrari: -
; iesiri: al = caracterul receptionat
; ------------------------------------------------------------
RX_SERIAL PROC NEAR
    PUSH DX
    MOV DX, P8251_C
ASTEAPTA_RX:
    IN AL, DX
    TEST AL, 02H            ; rxrdy = 1 ?
    JZ ASTEAPTA_RX
    MOV DX, P8251_D
    IN AL, DX
    POP DX
    RET
RX_SERIAL ENDP

; ------------------------------------------------------------
; tx_paralel - emisie caracter pe interfata paralela
; intrari: al = caracterul de transmis
; iesiri: -
; protocol: astept busy = 0, pun datele, impuls 0 pe stb
; ------------------------------------------------------------
TX_PARALEL PROC NEAR
    PUSH AX
    PUSH DX
    MOV AH, AL
    MOV DX, P8255_C
ASTEAPTA_BUSY:
    IN AL, DX
    TEST AL, 10H            ; pc4 = busy
    JNZ ASTEAPTA_BUSY
    MOV AL, AH
    MOV DX, P8255_A         ; datele pe port a
    OUT DX, AL
    MOV DX, P8255_CT
    MOV AL, 00H             ; pc0 = 0, stb activ
    OUT DX, AL
    CALL DELAY_SCURT
    MOV AL, 01H             ; pc0 = 1, stb inactiv
    OUT DX, AL
    POP DX
    POP AX
    RET
TX_PARALEL ENDP

; ------------------------------------------------------------
; scan_tast - scanarea minitastaturii (matrice 3 col x 4 randuri)
; intrari: -
; iesiri: al = codul tastei (0..11) sau 0ffh daca nu e apasata nimic
; cod = coloana * 4 + rand
; ------------------------------------------------------------
SCAN_TAST PROC NEAR
    PUSH BX
    PUSH CX
    PUSH DX
    MOV BL, 0FEH            ; incep cu col0 = 0
    XOR BH, BH              ; bh = numarul coloanei
URM_COL:
    MOV DX, P_COL
    MOV AL, BL
    OUT DX, AL              ; activez o coloana
    CALL DELAY_SCURT
    MOV DX, P_RAND
    IN AL, DX
    AND AL, 0FH             ; doar row0..row3
    CMP AL, 0FH
    JNE GASIT               ; un rand e pe 0 -> tasta apasata
    ROL BL, 1               ; trec la coloana urmatoare
    INC BH
    CMP BH, 3
    JB URM_COL
    MOV AL, 0FFH            ; nicio tasta
    JMP GATA_SCAN
GASIT:
    CALL DELAY_DEB          ; antirebound
    MOV DX, P_RAND
    IN AL, DX
    AND AL, 0FH
    CMP AL, 0FH
    JE URM_COL              ; a fost un rebound, continui
    XOR CL, CL              ; cl = numarul randului
CAUT_RAND:
    SHR AL, 1
    JNC AM_RAND             ; primul bit 0 = randul apasat
    INC CL
    JMP CAUT_RAND
AM_RAND:
    MOV AL, BH
    SHL AL, 1
    SHL AL, 1               ; coloana * 4
    ADD AL, CL              ; + rand
GATA_SCAN:
    PUSH AX
    MOV DX, P_COL
    MOV AL, 0FFH            ; dezactivez toate coloanele
    OUT DX, AL
    POP AX
    POP DX
    POP CX
    POP BX
    RET
SCAN_TAST ENDP

; ------------------------------------------------------------
; led_on_off - aprinderea / stingerea unui led
; intrari: al = numarul led-ului (0..5)
;          ah = 1 aprinde, 0 stinge
; iesiri: -
; ------------------------------------------------------------
LED_ON_OFF PROC NEAR
    PUSH AX
    PUSH CX
    PUSH DX
    MOV CL, AL
    MOV AL, 01H
    SHL AL, CL              ; masca led-ului
    CMP AH, 0
    JE STINGE
    OR LED_STARE, AL
    JMP SCRIE_LED
STINGE:
    NOT AL
    AND LED_STARE, AL
SCRIE_LED:
    MOV AL, LED_STARE
    MOV DX, P_LED
    OUT DX, AL
    POP DX
    POP CX
    POP AX
    RET
LED_ON_OFF ENDP

; ------------------------------------------------------------
; afis_hexa - afisarea unui caracter hexa pe un rang
; intrari: al = cifra hexa (0..0fh)
;          ah = rangul (0..5)
; iesiri: -
; segmente: bit0 = a ... bit6 = g, bit7 = dp, activ pe 1 (catod comun)
; ------------------------------------------------------------
AFIS_HEXA PROC NEAR
    PUSH AX
    PUSH BX
    PUSH CX
    PUSH DX
    MOV CH, AL              ; salvez cifra
    MOV CL, AH              ; salvez rangul
    MOV DX, P_RANG
    XOR AL, AL              ; sting toate rangurile ca sa nu apara umbre
    OUT DX, AL
    MOV AL, CH
    AND AL, 0FH
    MOV BL, AL
    XOR BH, BH
    MOV AL, CS:TAB7SEG[BX]  ; cod 7 segmente
    MOV DX, P_SEG
    OUT DX, AL
    MOV AL, 01H
    SHL AL, CL              ; aprind doar rangul cerut
    MOV DX, P_RANG
    OUT DX, AL
    POP DX
    POP CX
    POP BX
    POP AX
    RET
AFIS_HEXA ENDP

; tabela de conversie hexa -> 7 segmente (gfedcba)
TAB7SEG DB 3FH, 06H, 5BH, 4FH       ; 0 1 2 3
        DB 66H, 6DH, 7DH, 07H       ; 4 5 6 7
        DB 7FH, 6FH, 77H, 7CH       ; 8 9 a b
        DB 39H, 5EH, 79H, 71H       ; c d e f

; ------------------------------------------------------------
; rutine de intarziere
; ------------------------------------------------------------
DELAY_SCURT PROC NEAR
    PUSH CX
    MOV CX, 10
D1: LOOP D1
    POP CX
    RET
DELAY_SCURT ENDP

DELAY_DEB PROC NEAR             ; cam 20 ms la 5 mhz
    PUSH CX
    MOV CX, 6000
D2: LOOP D2
    POP CX
    RET
DELAY_DEB ENDP

; ------------------------------------------------------------
; vectorul de reset
; la reset cs = 0ffffh, ip = 0, deci prima instructiune e la ffff0h
; ffff0h = f000:fff0, adica offsetul 0fff0h in segmentul de cod
; ------------------------------------------------------------
    ORG 0FFF0H
    DB 0EAH                 ; cod jmp far
    DW OFFSET START         ; offsetul lui start
    DW 0F000H               ; segmentul de cod din eprom

COD ENDS
    END START
