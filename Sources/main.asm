*******************************************************************
* Project (HCS12)                                               *
* Author: Marc Manalo & James Li
*******************************************************************

 ; export symbols
                  XDEF Entry, _Startup ; export ‘Entry’ symbol
                  ABSENTRY Entry ; for absolute assembly: mark
                           ; this as applicat. entry point
; Include derivative-specific definitions
                  INCLUDE 'derivative.inc'

; equates section
*******************************************************************
CLEAR_HOME        EQU      $01
INTERFACE         EQU      $38
CURSOR_OFF        EQU      $0C
SHIFT_OFF         EQU      $06
LCD_SEC_LINE      EQU      64

LCD_CNTR          EQU      PTJ                  ; LCD control port (PJ6, PJ7)
LCD_DAT           EQU      PORTB                ; LCD data port
LCD_E             EQU      $80                  ; LCD enable pin
LCD_RS            EQU      $40                  ; LCD register select pin

NULL              EQU      00
CR                EQU      $0D
SPACE             EQU      ' '

START             EQU      0
FWD               EQU      1
ALL_STP           EQU      2
LEFT_TRN          EQU      3
RIGHT_TRN         EQU      4
REV_TRN           EQU      5
LEFT_ADJ          EQU      6
RIGHT_ADJ         EQU      7

T_LEFT_TRN        EQU      7                    ; left turn timer value
T_RIGHT_TRN       EQU      7                    ; right turn timer value

; variable section
*******************************************************************
                  ORG      $3800

; guider sensor values
*******************************************************************
SENSOR_LINE       FCB      $01                  ; E/F sensor
SENSOR_BOW        FCB      $23                  ; front sensor A
SENSOR_PORT       FCB      $45                  ; left sensor B
SENSOR_MID        FCB      $67                  ; middle sensor C
SENSOR_STBD       FCB      $89                  ; right sensor D
SENSOR_NUM        RMB      1                    ; current sensor number

; calibrated reference values
LINE_BASE         FCB      $8C                  ; E/F reference value
BOW_BASE          FCB      $C4                  ; front sensor base value
MID_BASE          FCB      $7C                  ; middle sensor base value
PORT_BASE         FCB      $B1                  ; left sensor base value
STBD_BASE         FCB      $6A                  ; right sensor base value

; sensor variance values
LINE_VAR          FCB      $0C                  ; allowed E/F difference
BOW_VAR           FCB      $30
PORT_VAR          FCB      $20
MID_VAR           FCB      $20
STBD_VAR          FCB      $15

TOP_LINE          RMB      20
                  FCB      NULL
BOT_LINE          RMB      20
                  FCB      NULL
BLANK_LINE        FCC      '       '
                  FCB      NULL
TEMP              RMB      1

; system variables
*******************************************************************
                  ORG      $3850

TOF_COUNTER       dc.b     0                    ; The timer, incremented by TOF
CRNT_STATE        dc.b     2                    ; Current state register
T_TRN             ds.b     1                    ; Turn timer value
TEN_THOUS         ds.b     1
THOUSANDS         ds.b     1
HUNDREDS          ds.b     1
TENS              ds.b     1
UNITS             ds.b     1
NO_BLANK          ds.b     1
HEX_TABLE         FCC      '0123456789ABCDEF'
BCD_SPARE         RMB      2

; code section
*******************************************************************
                  ORG      $4000

; main program
Entry:
_Startup:
                  LDS      #$4000               ; Initialize the stack pointer
                  CLI                           ; Enable interrupts

                  BSET     DDRA,%00000011       ; set STAR_DIR and PORT_DIR as outputs
                  BSET     DDRT,%00110000       ; set motor speed pins as outputs

                  JSR      INIT_PORTS           ; Initialize ports
                  JSR      initAD               ; Initialize ATD converter
                  JSR      initLCD              ; Initialize the LCD
                  JSR      CLR_LCD_BUF          ; Clear LCD buffer
                  JSR      ENABLE_TOF           ; Enable timer overflow

; main loop
*******************************************************************
MAIN              JSR      UPDT_DISPL           ; Update display
                  LDAA     CRNT_STATE           ; Load current state
                  JSR      DISPATCHER           ; Call the state handler
                  JSR      G_LEDS_ON            ; turn on guider LEDs
                  JSR      READ_SENSORS         ; get sensor values
                  JSR      G_LEDS_OFF           ; turn off guider LEDs
                  JSR      DISPLAY_SENSORS      ; display sensor values on LCD
                  BRA      MAIN                 ; Return to MAIN

; subroutine section
*******************************************************************
DISPATCHER        CMPA     #START               ; If it is START state
                  BNE      NOT_START
                  JSR      START_ST             ; call START_ST routine
                  BRA      DISP_EXIT            ; and exit

NOT_START         CMPA     #FWD                 ; see if FWD state
                  BNE      NOT_FWD
                  JSR      FWD_ST               ; call FWD_ST routine
                  BRA      DISP_EXIT

NOT_FWD           CMPA     #ALL_STP             ; see if ALL_STP state
                  BNE      NOT_ALL_STP
                  JSR      ALL_STP_ST           ; call ALL_STP_ST
                  BRA      DISP_EXIT

NOT_ALL_STP       CMPA     #LEFT_TRN            ; see if LEFT_TRN state
                  BNE      NOT_LEFT_TRN
                  JSR      LEFT_TRN_ST          ; call LEFT_TRN_ST
                  BRA      DISP_EXIT

NOT_LEFT_TRN      CMPA     #RIGHT_TRN           ; see if RIGHT_TRN state
                  BNE      NOT_RIGHT_TRN
                  JSR      RIGHT_TRN_ST         ; call RIGHT_TRN_ST
                  BRA      DISP_EXIT

NOT_RIGHT_TRN     CMPA     #REV_TRN             ; see if REV_TRN state
                  BNE      NOT_REV_TRN
                  JSR      REV_TRN_ST           ; call REV_TRN_ST
                  BRA      DISP_EXIT

NOT_REV_TRN       CMPA     #LEFT_ADJ            ; see if LEFT_ADJ state
                  BNE      NOT_LEFT_ADJ
                  JSR      RETURN_FWD           ; go back to FWD
                  BRA      DISP_EXIT

NOT_LEFT_ADJ      CMPA     #RIGHT_ADJ           ; see if RIGHT_ADJ state
                  BNE      NOT_RIGHT_ADJ
                  JSR      RETURN_FWD           ; go back to FWD
                  BRA      DISP_EXIT

NOT_RIGHT_ADJ     SWI                           ; Stop if state is not defined
DISP_EXIT         RTS

*******************************************************************
START_ST          BRCLR    PORTAD0,%00000100,START_EXIT  ; If front bumper is released
                  JSR      INIT_FWD             ; Initialize the FWD state
                  MOVB     #FWD,CRNT_STATE      ; set state to FWD
START_EXIT        RTS

*******************************************************************
FWD_ST            BRSET    PORTAD0,%00000100,NO_FWD_BUMP  ; If FWD_BUMP then

                  MOVB     #REV_TRN,CRNT_STATE  ; set state to REV_TRN
                  JSR      UPDT_DISPL           ; update state on LCD
                  JSR      INIT_REV             ; Reverse away from the wall
                  LDY      #6000                ; set reverse delay
                  JSR      del_50us
                  JSR      INIT_RIGHT_TRN       ; initialize RIGHT_TRN
                  LDY      #5000                ; start the wall turn delay
                  JSR      del_50us
                  LBRA     FWD_EXIT             ; and return

NO_FWD_BUMP       BRSET    PORTAD0,%00001000,NO_REAR_BUMP  ; If REAR_BUMP then stop

                  MOVB     #ALL_STP,CRNT_STATE  ; set state to ALL_STP
                  JSR      INIT_ALL_STP         ; turn off the motors
                  LBRA     FWD_EXIT

NO_REAR_BUMP

                  LDAA     SENSOR_BOW           ; check front sensor A
                  ADDA     BOW_VAR
                  CMPA     BOW_BASE
                  BPL      LINE_OK              ; If sensor finds the line, skip correction

                  LDAA     SENSOR_MID           ; get middle sensor reading
                  ADDA     MID_VAR
                  CMPA     MID_BASE
                  BPL      LINE_OK              ; If sensor finds the line, skip correction
                  LDAA     SENSOR_LINE          ; get E/F sensor reading
                  ADDA     LINE_VAR
                  CMPA     LINE_BASE
                  BPL      ADJ_RIGHT

                  LDAA     SENSOR_LINE          ; get E/F sensor reading
                  SUBA     LINE_VAR
                  CMPA     LINE_BASE
                  BMI      ADJ_LEFT

LINE_OK
                  LDAA     SENSOR_PORT          ; check left sensor B
                  ADDA     PORT_VAR
                  CMPA     PORT_BASE
                  BPL      START_LEFT_TRN       ; If left path detected, turn left
                  BMI      NO_LEFT_LINE

NO_LEFT_LINE      LDAA     SENSOR_BOW           ; check if front sensor sees the line
                  ADDA     BOW_VAR
                  CMPA     BOW_BASE
                  BPL      FWD_EXIT             ; continue forward if line is ahead
                  BMI      NO_FRONT_LINE

NO_FRONT_LINE
                  LDAA     SENSOR_STBD          ; check right sensor D
                  ADDA     STBD_VAR
                  CMPA     STBD_BASE
                  BPL      START_RIGHT_TRN      ; If right path detected, turn right
                  BMI      FWD_EXIT

START_LEFT_TRN
                  LDY      #6000                ; move forward before turning
                  JSR      del_50us
                  JSR      INIT_LEFT_TRN        ; initialize the left turn
                  MOVB     #LEFT_TRN,CRNT_STATE  ; set state to LEFT_TRN
                  LDY      #6000                ; move forward before turning
                  JSR      del_50us
                  BRA      FWD_EXIT             ; and return

START_RIGHT_TRN
                  LDY      #6000                ; move forward before turning
                  JSR      del_50us
                  JSR      INIT_RIGHT_TRN       ; initialize the right turn
                  MOVB     #RIGHT_TRN,CRNT_STATE  ; set state to RIGHT_TRN
                  LDY      #6000                ; move forward before turning
                  JSR      del_50us
                  BRA      FWD_EXIT             ; and return

ADJ_LEFT
                  JSR      INIT_LEFT_TRN        ; turn left to realign
                  MOVB     #LEFT_ADJ,CRNT_STATE  ; set state to LEFT_ADJ
                  BRA      FWD_EXIT

ADJ_RIGHT
                  JSR      INIT_RIGHT_TRN       ; turn right to realign
                  MOVB     #RIGHT_ADJ,CRNT_STATE  ; set state to RIGHT_ADJ
                  BRA      FWD_EXIT

FWD_EXIT          RTS

*******************************************************************
LEFT_TRN_ST       LDAA     SENSOR_BOW           ; check if the front sensor sees the tape
                  ADDA     BOW_VAR
                  CMPA     BOW_BASE
                  BPL      RETURN_FWD           ; If tape is found, go FWD
                  BMI      FWD_EXIT

RETURN_FWD
                  MOVB     #FWD,CRNT_STATE      ; set state to FWD
                  JSR      INIT_FWD             ; initialize FWD movement
                  BRA      FWD_EXIT

*******************************************************************
RIGHT_TRN_ST      LDAA     SENSOR_BOW           ; check if the front sensor sees the tape
                  ADDA     BOW_VAR
                  CMPA     BOW_BASE
                  BPL      RETURN_FWD           ; If tape is found, go FWD
                  BMI      FWD_EXIT

*******************************************************************
REV_TRN_ST        LDAA     SENSOR_BOW           ; check front sensor during the wall turn
                  ADDA     BOW_VAR
                  CMPA     BOW_BASE
                  BMI      FWD_EXIT             ; keep turning until the line is found
                  JSR      INIT_LEFT_TRN
                  MOVB     #FWD,CRNT_STATE
                  JSR      INIT_FWD             ; initialize FWD after turning
                  BRA      FWD_EXIT

*******************************************************************
ALL_STP_ST        BRSET    PORTAD0,%00000100,STP_EXIT  ; check bumper to leave ALL_STP
                  MOVB     #START,CRNT_STATE    ; set state to START
STP_EXIT          RTS

*******************************************************************
INIT_RIGHT_TRN    BSET     PORTA,%00000010      ; set REV direction for right motor
                  BCLR     PORTA,%00000001      ; keep left motor in FWD
                  LDAA     TOF_COUNTER          ; get current timer value
                  ADDA     #T_RIGHT_TRN
                  STAA     T_TRN                ; save right turn time
                  RTS

*******************************************************************
INIT_LEFT_TRN     BSET     PORTA,%00000001      ; set REV direction for left motor
                  BCLR     PORTA,%00000010      ; keep right motor in FWD
                  LDAA     TOF_COUNTER          ; get current timer value
                  ADDA     #T_LEFT_TRN
                  STAA     T_TRN                ; save left turn time
                  RTS

*******************************************************************
INIT_FWD          BCLR     PORTA,%00000011      ; set both motors to FWD
                  BSET     PTT,%00110000        ; turn on drive motors
                  RTS

*******************************************************************
INIT_REV          BSET     PORTA,%00000011      ; set both motors to REV
                  BSET     PTT,%00110000        ; turn on drive motors
                  LDAA     TOF_COUNTER
                  ADDA     #T_LEFT_TRN
                  STAA     T_TRN
                  RTS

*******************************************************************
INIT_ALL_STP      BCLR     PTT,%00110000        ; turn off drive motors
                  RTS

; port setup
*******************************************************************
INIT_PORTS        BCLR     DDRAD,$FF            ; set bumper pins as inputs
                  BSET     DDRA,$FF             ; configure PORTA as outputs
                  BSET     DDRB,$FF             ; configure PORTB as outputs
                  BSET     DDRJ,$C0             ; configure LCD pins on PTJ
                  RTS

*******************************************************************
initAD            MOVB     #$C0,ATDCTL2         ; power up ATD converter
                  JSR      del_50us
                  MOVB     #$00,ATDCTL3         ; set up 8 conversions
                  MOVB     #$85,ATDCTL4         ; set 8-bit conversion
                  BSET     ATDDIEN,$0C          ; enable digital inputs
                  RTS

; utility subroutines
*******************************************************************
initLCD           LDY      #2000                ; wait for LCD to be ready
                  JSR      del_50us
                  LDAA     #$28                 ; set LCD to 4-bit, 2-line mode
                  JSR      cmd2LCD
                  LDAA     #$0C                 ; turn on display, cursor off
                  JSR      cmd2LCD
                  LDAA     #$06                 ; move cursor right after each character
                  JSR      cmd2LCD
                  RTS

*******************************************************************
clrLCD            LDAA     #$01                 ; clear display and home cursor
                  JSR      cmd2LCD
                  LDY      #40                  ; wait for LCD command to finish
                  JSR      del_50us
                  RTS

*******************************************************************
cmd2LCD           BCLR     LCD_CNTR,LCD_RS      ; Select the LCD instruction register
                  JSR      dataMov
                  RTS

*******************************************************************
putsLCD           LDAA     1,X+                 ; get next character in string
                  BEQ      donePS
                  JSR      putcLCD
                  BRA      putsLCD
donePS            RTS

*******************************************************************
putcLCD           BSET     LCD_CNTR,LCD_RS      ; Select the LCD data register
                  JSR      dataMov
                  RTS

*******************************************************************
dataMov           BSET     LCD_CNTR,LCD_E       ; pull LCD enable high
                  STAA     LCD_DAT              ; send data to LCD
                  BCLR     LCD_CNTR,LCD_E       ; pull LCD enable low
                  LSLA
                  LSLA
                  LSLA
                  LSLA
                  BSET     LCD_CNTR,LCD_E       ; pull LCD enable high
                  STAA     LCD_DAT              ; send data to LCD
                  BCLR     LCD_CNTR,LCD_E       ; pull LCD enable low
                  LDY      #1
                  JSR      del_50us
                  RTS

LCD_POS_CRSR      ORAA     #%10000000           ; set LCD cursor address
                  JSR      cmd2LCD
                  RTS

CLR_LCD_BUF       LDX      #BLANK_LINE          ; load blank spaces
                  LDY      #TOP_LINE
                  JSR      STRCPY
                  LDX      #BLANK_LINE          ; load blank spaces
                  LDY      #BOT_LINE
                  JSR      STRCPY
                  RTS

; BCD to ASCII conversion
*******************************************************************
BCD2ASC

                  LDAA     #0                   ; clear leading zero flag
                  STAA     NO_BLANK             ; update the blanking flag
C_TTHOU           LDAA     TEN_THOUS
                  ORAA     NO_BLANK
                  BNE      NOT_BLANK1

ISBLANK1          LDAA     #' '
                  STAA     TEN_THOUS
                  BRA      C_THOU

NOT_BLANK1        LDAA     TEN_THOUS
                  ORAA     #$30
                  STAA     TEN_THOUS
                  LDAA     #$1
                  STAA     NO_BLANK             ; update the blanking flag

C_THOU            LDAA     THOUSANDS
                  ORAA     NO_BLANK
                  BNE      NOT_BLANK2

ISBLANK2          LDAA     #' '
                  STAA     THOUSANDS
                  BRA      C_HUNS

NOT_BLANK2        LDAA     THOUSANDS
                  ORAA     #$30
                  STAA     THOUSANDS
                  LDAA     #$1
                  STAA     NO_BLANK             ; update the blanking flag

C_HUNS            LDAA     HUNDREDS
                  ORAA     NO_BLANK
                  BNE      NOT_BLANK3

ISBLANK3          LDAA     #' '
                  STAA     HUNDREDS
                  BRA      C_TENS

NOT_BLANK3        LDAA     HUNDREDS
                  ORAA     #$30
                  STAA     HUNDREDS
                  LDAA     #$1
                  STAA     NO_BLANK             ; update the blanking flag

C_TENS            LDAA     TENS
                  ORAA     NO_BLANK
                  BNE      NOT_BLANK4

ISBLANK4          LDAA     #' '
                  STAA     TENS
                  BRA      C_UNITS

NOT_BLANK4        LDAA     TENS
                  ORAA     #$30
                  STAA     TENS

C_UNITS           LDAA     UNITS
                  ORAA     #$30
                  STAA     UNITS

                  RTS

; guider sensor routines
*******************************************************************
G_LEDS_ON         BSET     PORTA,%00100000      ; turn on sensor LEDs
                  RTS

G_LEDS_OFF        BCLR     PORTA,%00100000      ; turn off sensor LEDs
                  RTS

READ_SENSORS      CLR      SENSOR_NUM           ; start at sensor E/F
                  LDX      #SENSOR_LINE         ; store readings in sensor registers
SENSOR_LOOP       LDAA     SENSOR_NUM           ; get sensor number
                  JSR      SELECT_SENSOR        ; select sensor to read
                  LDY      #400
                  JSR      del_50us
                  LDAA     #%10000001
                  STAA     ATDCTL5
                  BRCLR    ATDSTAT0,$80,*
                  LDAA     ATDDR0L              ; get the new sensor value
                  STAA     0,X                  ; store the reading
                  CPX      #SENSOR_STBD         ; check if sensor D is done
                  BEQ      SENSOR_EXIT
                  INC      SENSOR_NUM           ; move to next sensor
                  INX
                  BRA      SENSOR_LOOP
SENSOR_EXIT       RTS                           ; return to MAIN
SELECT_SENSOR     PSHA                          ; save accumulator A
                  LDAA     PORTA
                  ANDA     #%11100011
                  STAA     TEMP
                  PULA                          ; restore A register
                  ASLA
                  ASLA
                  ANDA     #%00011100
                  ORAA     TEMP
                  STAA     PORTA
                  RTS

; lcd sensor positions
*******************************************************************
LCD_BOW           EQU      TOP_LINE+3
LCD_PORT          EQU      BOT_LINE+0
LCD_MID           EQU      BOT_LINE+3
LCD_STBD          EQU      BOT_LINE+6
LCD_LINE          EQU      BOT_LINE+9

DISPLAY_SENSORS
                  LDAA     SENSOR_BOW           ; show front sensor A
                  JSR      BIN2ASC              ; Convert reading to ASCII
                  LDX      #LCD_BOW
                  STD      0,X

                  LDAA     SENSOR_PORT          ; get left sensor reading
                  JSR      BIN2ASC              ; Convert reading to ASCII
                  LDX      #LCD_PORT
                  STD      0,X

                  LDAA     SENSOR_MID           ; get middle sensor reading
                  JSR      BIN2ASC              ; Convert reading to ASCII
                  LDX      #LCD_MID
                  STD      0,X

                  LDAA     SENSOR_STBD          ; get right sensor reading
                  JSR      BIN2ASC              ; Convert reading to ASCII
                  LDX      #LCD_STBD
                  STD      0,X
                  LDAA     SENSOR_LINE          ; get E/F sensor reading
                  JSR      BIN2ASC              ; Convert reading to ASCII
                  LDX      #LCD_LINE
                  STD      0,X

                  LDAA     #CLEAR_HOME          ; clear display before updating values
                  JSR      cmd2LCD
                  LDY      #40                  ; wait for LCD command to finish
                  JSR      del_50us

                  LDX      #TOP_LINE            ; display top row
                  JSR      putsLCD              ; display text on LCD
                  LDAA     #LCD_SEC_LINE        ; move to 2nd LCD row
                  JSR      LCD_POS_CRSR
                  LDX      #BOT_LINE            ; display bottom row
                  JSR      putsLCD              ; display text on LCD
                  RTS

; update display
*******************************************************************
UPDT_DISPL        MOVB     #$90,ATDCTL5         ; Start ATD conversion
                  BRCLR    ATDSTAT0,$80,*
                  LDAA     #$C9
                  JSR      cmd2LCD
                  LDAB     CRNT_STATE           ; get robot state to show on LCD
                  LSLB
                  LSLB
                  LSLB
                  LDX      #tab                 ; get state name from table
                  ABX
                  JSR      putsLCD              ; display text on LCD
                  RTS

; utility routines
*******************************************************************
del_50us          PSHX                          ; save the X register
eloop             LDX      #300                 ; set inner loop counter
iloop             NOP
                  DBNE     X,iloop              ; loop until inner counter is 0
                  DBNE     Y,eloop              ; loop until delay is done
                  PULX                          ; restore X register
                  RTS

; copy string
*******************************************************************
STRCPY            PSHX                          ; save X register
                  PSHY                          ; save Y register
                  PSHA                          ; save A register
STRCPY_LOOP       LDAA     0,X
                  STAA     0,Y
                  BEQ      STRCPY_EXIT
                  INX
                  INY
                  BRA      STRCPY_LOOP
STRCPY_EXIT       PULA                          ; restore A register
                  PULY                          ; restore Y register
                  PULX                          ; restore X register
                  RTS

; hex conversion
*******************************************************************
BIN2ASC           PSHA                          ; save A register
                  TAB
                  ANDB     #%00001111
                  CLRA
                  ADDD     #HEX_TABLE
                  XGDX
                  LDAA     0,X
                  PULB
                  PSHA                          ; save A register
                  RORB
                  RORB
                  RORB
                  RORB
                  ANDB     #%00001111
                  CLRA
                  ADDD     #HEX_TABLE
                  XGDX
                  LDAA     0,X
                  PULB
                  RTS

; timer routines
*******************************************************************
ENABLE_TOF        LDAA     #%10000000
                  STAA     TSCR1                ; start timer counter
                  STAA     TFLG2                ; clear TOF flag
                  LDAA     #%10000100
                  STAA     TSCR2                ; enable TOF interrupt
                  RTS

TOF_ISR           INC      TOF_COUNTER          ; Increment count on every TOF
                  LDAA     #%10000000
                  STAA     TFLG2                ; clear TOF flag
                  RTI

; data section
*******************************************************************
tab               dc.b     "START ",0
                  dc.b     "FWD ",0
                  dc.b     "ALL_STP",0
                  dc.b     "LTURN ",0
                  dc.b     "RTURN ",0
                  dc.b     "REVTRN ",0
                  dc.b     "LADJUST",0
                  dc.b     "RADJUST",0































; interrupt vectors
*******************************************************************
                  ORG      $FFFE
                  DC.W     Entry                ; Reset Vector
                  ORG      $FFDE
                  DC.W     TOF_ISR              ; Timer Overflow Interrupt Vector



