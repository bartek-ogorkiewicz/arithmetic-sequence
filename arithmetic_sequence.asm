; Projekt 2:
;       arithmetic_sequence - oblicza k-ty wyraz ciągu arytmetycznego
;       autor: Bartosz Ogórkiewicz
;
; Ak = A0 + k * (A1 - A0)
;
; Argumenty:
;       rdi = A0 - wskaźnik na n słów ciągu (uint64_t const *)
;       rsi = A1 - wskaźnik na n słów ciągu (uint64_t const *)
;       rdx = Ak - wskaźnik na n słów do zapisania (uint64_t *)
;       rcx = n - liczba słów tablic A0, A1, Ak (n > 0)
;       r8 = k - skalar (int64_t)
;
; Program zwraca:
;       rax = słowo o indeksie n pełnego wyniku
;       rdx = słowo o indeksie n + 1 pełnego wyniku
;       Słowa 0 ... n - 1 zapisane do tablicy Ak
;       Pełny wynik ma 64n + 128 bitów w U2
;
; Program nie używa stosu i nie modyfikuje rejestrów callee-saved

section .text
        global arithmetic_sequence

arithmetic_sequence:

; Faza 1:
; Liczymy D = A1 - A0 na n słowach.
; Młodsze n słów różnicy zapisujemy tymczasowo w buforze Ak.
;
; Flaga CF przenosi pożyczkę między kolejnymi słowami.
; xor r10, r10 zeruje indeks i czyści CF, więc pierwsze sbb
; zaczyna odejmowanie bez pożyczki.

        mov     r9, rcx                         ; r9 = n, bo loop zmienia rcx
        xor     r10, r10                        ; r10 = 0, CF = 0

.sub_loop:
        mov     rax, [rsi + 8 * r10]            ; rax = A1[i]
        sbb     rax, [rdi + 8 * r10]            ; rax = A1[i] - A0[i] - CF
        mov     [rdx + 8 * r10], rax            ; Ak[i] = młodsze słowo D
        inc     r10                             ; inc r10 nie zmienia CF
        loop    .sub_loop                       ; loop nie zmienia CF

; Faza 2:
; Liczymy słowo o indeksie n D (rozszerzenie znaku w sensie U2).
; Jest to pierwsze słowo poza tablicą n młodszych słów.
; D może nie zmieścić się w n słowach (np. A1=MIN, A0=MAX)
; Wzór: r11 = -CF + znak_A1 - znak_A0
; Dla wszystkich kombinacji A0, A1 wychodzi 0 lub -1, czyli maska:
; r11 =  0  =>  D >= 0
; r11 = -1  =>  D <  0

        sbb     r11, r11                        ; r11 = 0 jeśli brak pożyczki,
                                                ; r11 = -1 jeśli była pożyczka
        mov     rax, [rsi + 8 * r9 - 8]         ; rax = A1[n-1]
        sar     rax, 63                         ; rax = znak_A1
        mov     r10, [rdi + 8 * r9 - 8]         ; r10 = A0[n-1]
        sar     r10, 63                         ; r10 = znak_A0
        sub     rax, r10                        ; rax = znak_A1 - znak_A0
        add     r11, rax                        ; r11 = -CF + znak_A1 - znak_A0

; Faza 3:
; Jeżeli D < 0, zamieniamy zapisane w Ak młodsze n słów D na |D|.
; Negacja w U2: ~D + 1
; r11 nadal przechowuje znak pierwotnego D.

        test    r11, r11                        ; czy D jest ujemne?
        jz      .skip_negate                    ; jeśli nie, Ak zawiera |D|

        mov     rcx, r9                         ; rcx = n, licznik pętli
        xor     r10, r10                        ; r10 = 0, indeks pętli
        stc                                     ; CF = 1

.negate_loop:
        not     qword [rdx + 8 * r10]           ; Ak[i] = ~Ak[i]
        adc     qword [rdx + 8 * r10], 0        ; Ak[i] += CF (propagacja)
        inc     r10                             ; inc r10 nie zmienia CF
        loop    .negate_loop                    ; loop nie zmienia CF

.skip_negate:

; Faza 4:
; Wyznaczamy znak iloczynu D * k i liczymy |k|.
; Następnie mnożymy |D| przez |k|.
;
; Instrukcja mul mnoży bez znaku, więc wcześniej bierzemy wartości
; bezwzględne.
;
; maska_wyniku = maska_D XOR maska_k
; abs(k) liczymy bezgałęziowo: xor + sub z maską znaku k.
; Dla k = INT64_MIN dostajemy 2^63, traktowane jako uint64_t.
; Po pętli r10 ma słowo o indeksie n iloczynu.

        mov     rsi, rdx                        ; rsi = Ak

        mov     rax, r8                         ; rax = k
        sar     rax, 63                         ; rax = maska_k
        xor     r11, rax                        ; r11 = maska znaku D * k

        xor     r8, rax                         ; bezgałęziowy abs(k):
        sub     r8, rax                         ; dla k < 0 robi ~k + 1

        mov     rcx, r9                         ; licznik pętli
        xor     r9, r9                          ; indeks pętli
        xor     r10, r10                        ; carry mnożenia

.mul_loop:
        mov     rax, [rsi + 8 * r9]             ; rax = |D|[i]
        mul     r8                              ; rdx:rax = |D|[i] * |k|
        add     rax, r10                        ; +carry
        adc     rdx, 0                          ; propagacja carry do rdx
        mov     [rsi + 8 * r9], rax             ; bufor[i] = dolne słowo
        mov     r10, rdx                        ; carry do następnej iteracji
        inc     r9                              ; zwiększ indeks
        loop    .mul_loop

; Faza 5:
; Warunkowa negacja wyniku mnożenia.
; Negujemy gdy maska_wyniku = -1 (znaki D i k różne).
; Negujemy n + 1 słów: Ak[0 ... n-1] oraz słowo w r10.

        test    r11, r11                        ; czy jest ujemny?
        jz      .skip_negate2                   ; jeśli nie, pomijamy

        mov     rcx, r9                         ; rcx = n (po mul_loop r9 = n)
        xor     r9, r9                          ; r9 = 0 (indeks)
        stc                                     ; CF = 1, dodawane do słowa 0

.negate_result:
        not     qword [rsi + 8 * r9]            ; Ak[i] = ~Ak[i]
        adc     qword [rsi + 8 * r9], 0         ; Ak[i] += CF (propagacja)
        inc     r9                              ; inc nie zmienia CF
        loop    .negate_result                  ; loop nie zmienia CF

        not     r10                             ; negacja słowa o indeksie n
        adc     r10, 0                          ; propagacja CF z pętli

.skip_negate2:

; Faza 6:
; Dodanie A0 do wyniku mnożenia z rozszerzeniem znaku.
; Wynik dotąd:
; Ak[0..n-1] zawiera młodsze n słów iloczynu,
; r10 zawiera słowo o indeksie n.
;
; Ustawiamy r11 jako słowo o indeksie n + 1, czyli znakowe
; przedłużenie r10.
;
; Dodajemy A0 rozszerzone znakiem do n + 2 słów.

        mov     r11, r10                        ; r11 = kopia słowa o indeksie n
        sar     r11, 63                         ; r11 = słowo o indeksie n + 1

        mov     rax, [rdi + 8 * r9 - 8]         ; rax = A0[n-1]
        sar     rax, 63                         ; rax = znak_A0

        mov     rcx, r9                         ; licznik pętli
        xor     r9, r9                          ; r9 = 0, CF = 0

.add_loop:
        mov     rdx, [rdi + 8 * r9]             ; rdx = A0[i]
        adc     [rsi + 8 * r9], rdx             ; Ak[i] += A0[i] + CF
        inc     r9                              ; inc nie zmienia CF
        loop    .add_loop                       ; loop nie zmienia CF

        adc     r10, rax                        ; słowo o indeksie n:
                                                ; r10 += znak_A0 + CF
        adc     r11, rax                        ; słowo o indeksie n + 1:
                                                ; r11 += znak_A0 + CF

        mov     rax, r10                        ; rax = słowo o indeksie n
        mov     rdx, r11                        ; rdx = słowo o indeksie n + 1
        ret
