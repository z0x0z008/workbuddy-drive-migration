@echo off
setlocal EnableExtensions
title WorkBuddy Switch Data Directory

rem ==== CONFIGURE THESE FOUR LINES BEFORE RUNNING ====
set "WBSRC=C:\Users\<user>\.workbuddy"
set "WBDST=D:\WorkBuddyData\.workbuddy"
set "WBEXE=D:\...\WorkBuddy.exe"
set "WBENV=WORKBUDDY_CONFIG_DIR"
rem ==================================================

echo.
echo ============================================================
echo   WorkBuddy - Switch Data Directory
echo.
echo   1. Close all WorkBuddy processes
echo   2. Final incremental sync SRC -^> DST
echo   3. Write pointer PERMANENTLY to user env var
echo   4. Ask whether to restart
echo.
echo   Run from Explorer by double-click, NOT from inside the app.
echo   (Step 1 kills the app - it would kill its own host.)
echo ============================================================
echo.

if not exist "%WBDST%" (
  echo [ERROR] Destination not found: %WBDST%
  pause
  exit /b 1
)
if not exist "%WBEXE%" (
  echo [ERROR] App executable not found: %WBEXE%
  pause
  exit /b 1
)

echo [1/4] Closing all WorkBuddy processes...
taskkill /F /T /IM "WorkBuddy-app.exe"             >nul 2>&1
taskkill /F /T /IM "workbuddy-cu.exe"              >nul 2>&1
taskkill /F /T /IM "workbuddy-cua.exe"             >nul 2>&1
taskkill /F /T /IM "Workbuddy Remote Service.exe"  >nul 2>&1

set /a "WAITCNT=0"
:CHECK_PROC
tasklist /FI "IMAGENAME eq WorkBuddy-app.exe" 2>nul | find /I "WorkBuddy-app.exe" >nul
if errorlevel 1 goto PROC_DONE
set /a "WAITCNT+=1"
if %WAITCNT% GEQ 15 goto PROC_TIMEOUT
timeout /t 1 /nobreak >nul
goto CHECK_PROC
:PROC_TIMEOUT
echo       [WARN] Timeout; some processes may still run, sync may skip locked files.
goto SYNC
:PROC_DONE
echo       All processes exited.

:SYNC
echo [2/4] Final incremental sync SRC -^> DST...
robocopy "%WBSRC%" "%WBDST%" /E /COPY:DAT /DCOPY:DAT /R:0 /W:0 /NFL /NDL /NP /NJH /NJS >nul
set "RC=%ERRORLEVEL%"
if %RC% GEQ 16 (
  echo       [ERROR] Sync failed with code %RC%. Pointer NOT changed.
  pause
  exit /b 1
)
echo       Sync done. robocopy code %RC% - 0-15 is normal.

echo [3/4] Writing permanent pointer...
setx %WBENV% "%WBDST%" >nul
if errorlevel 1 (
  echo       [ERROR] setx failed. Pointer NOT changed. Check permissions.
  pause
  exit /b 1
)
set "%WBENV%=%WBDST%"
echo       Written: %WBENV% = %WBDST%

echo.
echo ============================================================
echo   Rollback to source drive:
echo     1. reg delete "HKCU\Environment" /v %WBENV% /f
echo     2. Restart the app - it will use the default source dir.
echo   Keep the source folder until the new drive is confirmed stable.
echo ============================================================
echo.

set "DOSTART=N"
set /p "DOSTART=Start WorkBuddy now? (Y/N, default N): "
if /i "%DOSTART%"=="Y" (
  echo Starting WorkBuddy...
  start "" "%WBEXE%"
  echo Started. Run verify-location.ps1 to confirm the new drive.
) else (
  echo Not started. Any launch method will now use the new drive.
)
echo.
timeout /t 8
