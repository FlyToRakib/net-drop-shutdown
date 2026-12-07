@echo off
setlocal EnableExtensions EnableDelayedExpansion

:: ==========================================================
::                        SETTINGS
:: ==========================================================
:: Shutdown countdown in seconds (120 = 2 minutes)
set "SHUTDOWN_DELAY=120"
:: Seconds between checks while the internet is fine
set "CHECK_INTERVAL=15"
:: Seconds between re-checks after a failed check
set "RETRY_INTERVAL=5"
:: Consecutive failed checks needed before shutdown is triggered
:: (4 fails x ~5 sec apart = about 30+ seconds of real outage)
set "FAIL_LIMIT=4"
:: Servers to test. Internet counts as UP if ANY one of them replies.
set "HOSTS=8.8.8.8 1.1.1.1 9.9.9.9"
:: Ping timeout per host in milliseconds
set "PING_WAIT=1500"
:: ==========================================================

if /i "%~1"=="alert"  goto alert_screen
if /i "%~1"=="resume" goto wait_for_online

:monitor_start
title Internet Monitor
color 07
echo [!time!] Monitoring internet connection... Keep this window minimized.
set "FAILS=0"

:loop
call :check_internet
if !NET_OK! equ 1 (
    if !FAILS! gtr 0 echo [!time!] Connection is back. Short drop ignored.
    set "FAILS=0"
    timeout /t %CHECK_INTERVAL% /nobreak >nul
    goto loop
)

set /a FAILS+=1
echo [!time!] Check failed - !FAILS! of %FAIL_LIMIT%
if !FAILS! lss %FAIL_LIMIT% (
    timeout /t %RETRY_INTERVAL% /nobreak >nul
    goto loop
)

:: ---- Confirmed outage: every host failed FAIL_LIMIT times in a row ----
echo [!time!] Internet confirmed down. Starting %SHUTDOWN_DELAY% second shutdown timer.
shutdown /s /t %SHUTDOWN_DELAY% /c "Internet connection lost. Windows will shut down in 2 minutes."
start "WARNING: SHUTDOWN" cmd /c ""%~f0" alert"
exit


:: ==========================================================
::   CHECK INTERNET  -> sets NET_OK=1 if any host replies
:: ==========================================================
:check_internet
set "NET_OK=0"
for %%H in (%HOSTS%) do (
    if !NET_OK! equ 0 (
        ping -n 1 -w %PING_WAIT% %%H | find "TTL=" >nul && set "NET_OK=1"
    )
)
exit /b


:: ==========================================================
::   PAUSED MODE (after a manual cancel)
::   Waits until the internet is back before re-arming,
::   so it will not instantly trigger again while you're offline.
:: ==========================================================
:wait_for_online
title Internet Monitor - paused until internet returns
echo [!time!] Paused. Monitoring will re-arm once the internet is back.
:wait_loop
call :check_internet
if !NET_OK! equ 1 goto monitor_start
timeout /t %CHECK_INTERVAL% /nobreak >nul
goto wait_loop


:: ==========================================================
::                  EMERGENCY ALERT SCREEN
:: ==========================================================
:alert_screen
title WARNING: SHUTDOWN
mode con: cols=62 lines=15
color 4F
set /a "REMAIN=%SHUTDOWN_DELAY%"
set "TICK=0"
set "PING_WAIT=1000"

:timer_loop
cls
set /a "MIN=REMAIN/60, SEC=REMAIN%%60"
if !SEC! lss 10 set "SEC=0!SEC!"
echo ==============================================================
echo                    INTERNET DISCONNECTED
echo ==============================================================
echo.
echo       Windows will shut down in:  !MIN!:!SEC!
echo.
echo       [C] - CANCEL the shutdown
echo       [I] - IGNORE and shut down right now
echo.
echo       Shutdown cancels automatically if the internet returns.
echo ==============================================================

:: Wait 1 second for a key. Default N = no key pressed.
choice /c CIN /t 1 /d N /n >nul
if errorlevel 3 goto tick
if errorlevel 2 goto force_shutdown
goto cancel_shutdown

:tick
set /a "REMAIN-=1, TICK+=1"
set /a "CHK=TICK %% 10"
if !CHK! equ 0 (
    call :check_internet
    if !NET_OK! equ 1 goto auto_cancel
    rem Failed pings take ~3 sec, subtract it so the display stays in sync
    set /a "REMAIN-=3"
)
if !REMAIN! gtr 0 goto timer_loop

cls
echo.
echo       Shutting down now...
timeout /t 30 /nobreak >nul
exit

:auto_cancel
shutdown /a >nul 2>&1
cls
color 2F
echo ==============================================================
echo              INTERNET RESTORED - SHUTDOWN CANCELLED
echo ==============================================================
echo.
echo   Monitoring resumes automatically. This window will close.
timeout /t 5 /nobreak >nul
start "Internet Monitor" /min cmd /c ""%~f0""
exit

:force_shutdown
:: Abort the pending timer first, otherwise Windows refuses a new shutdown (error 1190)
shutdown /a >nul 2>&1
shutdown /s /t 0
exit

:cancel_shutdown
shutdown /a >nul 2>&1
cls
color 2F
echo ==============================================================
echo                      SHUTDOWN CANCELLED
echo ==============================================================
echo.
echo   You are safe. Monitoring will re-arm once the internet
echo   is back. Press any key to close this window.
start "Internet Monitor" /min cmd /c ""%~f0" resume"
pause >nul
exit
