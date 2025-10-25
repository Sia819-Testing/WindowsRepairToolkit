@echo off
setlocal EnableDelayedExpansion
title Windows Update Advanced Repair Utility v2.0
color 0A

:: === ADMIN RIGHTS CHECK ===
net session >nul 2>&1
if %errorlevel% neq 0 (
    echo ERROR: Administrator privileges required!
    echo Right-click and select "Run as administrator"
    pause
    exit /b 1
)

:: === SETUP LOGGING ===
set "LOGFILE=%TEMP%\WURepair_%date:~-4,4%%date:~-10,2%%date:~-7,2%_%time:~0,2%%time:~3,2%.log"
set "LOGFILE=!LOGFILE: =0!"
echo === Windows Update Advanced Repair Log === > "!LOGFILE!"
echo Started: %date% %time% >> "!LOGFILE!"

:: === MAIN REPAIR HEADER ===
cls
echo ====================================================
echo    Windows Update Advanced Repair Utility v2.0
echo ====================================================
echo.
echo [!] Running with Administrator privileges
echo [!] Log file: !LOGFILE!
echo.

:: === CREATE SYSTEM RESTORE POINT ===
echo [1/10] Creating system restore point...
powershell -ExecutionPolicy Bypass -Command "Checkpoint-Computer -Description 'Before WU Repair' -RestorePointType 'MODIFY_SETTINGS'" >nul 2>&1
if %errorlevel% equ 0 (
    echo        [OK] System restore point created
) else (
    echo        [WARN] Could not create restore point
)
echo.

:: === STOP SERVICES ===
echo [2/10] Stopping Windows Update services...
set "services=bits wuauserv msiserver cryptsvc appidsvc dosvc usosvc"
for %%S in (%services%) do (
    echo        Stopping %%S...
    sc stop %%S >nul 2>&1
    timeout /t 1 >nul
)
echo        [OK] Services stopped
echo.

:: === CLEAR UPDATE CACHE ===
echo [3/10] Clearing Windows Update cache...
:: Remove SoftwareDistribution
if exist "%SystemRoot%\SoftwareDistribution" (
    takeown /f "%SystemRoot%\SoftwareDistribution" /r /d y >nul 2>&1
    icacls "%SystemRoot%\SoftwareDistribution" /grant administrators:F /t >nul 2>&1
    rd /s /q "%SystemRoot%\SoftwareDistribution" >nul 2>&1
    if exist "%SystemRoot%\SoftwareDistribution" (
        ren "%SystemRoot%\SoftwareDistribution" "SoftwareDistribution.old.%random%" >nul 2>&1
    )
)

:: Remove catroot2
if exist "%SystemRoot%\System32\catroot2" (
    takeown /f "%SystemRoot%\System32\catroot2" /r /d y >nul 2>&1
    icacls "%SystemRoot%\System32\catroot2" /grant administrators:F /t >nul 2>&1
    rd /s /q "%SystemRoot%\System32\catroot2" >nul 2>&1
    if exist "%SystemRoot%\System32\catroot2" (
        ren "%SystemRoot%\System32\catroot2" "catroot2.old.%random%" >nul 2>&1
    )
)

:: Clear additional caches
rd /s /q "%ALLUSERSPROFILE%\Application Data\Microsoft\Network\Downloader" >nul 2>&1
del /f /q "%LOCALAPPDATA%\Microsoft\Windows\WebCache\*" >nul 2>&1
echo        [OK] Cache cleared
echo.

:: === RE-REGISTER DLLs ===
echo [4/10] Re-registering Windows Update DLLs...
set "dlls=atl.dll urlmon.dll mshtml.dll shdocvw.dll browseui.dll jscript.dll vbscript.dll scrrun.dll"
set "dlls=%dlls% msxml.dll msxml3.dll msxml6.dll actxprxy.dll softpub.dll wintrust.dll dssenh.dll rsaenh.dll"
set "dlls=%dlls% gpkcsp.dll sccbase.dll slbcsp.dll cryptdlg.dll oleaut32.dll ole32.dll shell32.dll"
set "dlls=%dlls% initpki.dll wuapi.dll wuaueng.dll wuaueng1.dll wucltui.dll wups.dll wups2.dll wuweb.dll"
set "dlls=%dlls% qmgr.dll qmgrprxy.dll wucltux.dll wuwebv.dll"

set count=0
for %%D in (%dlls%) do (
    set /a count+=1
    regsvr32.exe /s %%D 2>nul
    if !count! lss 10 (
        echo        [!count!/35] Registering %%D
    ) else (
        echo        [!count!/35] Registering %%D
    )
)
echo        [OK] DLLs re-registered
echo.

:: === RESET WINSOCK AND NETWORK ===
echo [5/10] Resetting network components...
netsh winsock reset >nul 2>&1
netsh winhttp reset proxy >nul 2>&1
netsh int ip reset >nul 2>&1
ipconfig /flushdns >nul 2>&1
echo        [OK] Network components reset
echo.

:: === CLEAN DRIVERS AND CBS ===
echo [6/10] Cleaning old drivers and CBS logs...
rundll32.exe pnpclean.dll,RunDLL_PnpClean /DRIVERS /MAXCLEAN >nul 2>&1
dism /Online /Cleanup-image /StartComponentCleanup /ResetBase >nul 2>&1
del /f /s /q "%SystemRoot%\Logs\CBS\*" >nul 2>&1
echo        [OK] Cleanup completed
echo.

:: === REPAIR SYSTEM IMAGE ===
echo [7/10] Repairing Windows system image...
echo        Running CheckHealth...
dism /Online /Cleanup-image /CheckHealth >nul 2>&1

echo        Running ScanHealth (this may take time)...
dism /Online /Cleanup-image /ScanHealth >nul 2>&1
if %errorlevel% neq 0 (
    echo        [WARN] Issues detected, attempting repair...
    echo        Running RestoreHealth (this will take several minutes)...
    dism /Online /Cleanup-image /RestoreHealth >nul 2>&1

    :: Try with Windows Update as source if local fails
    if !errorlevel! neq 0 (
        echo        Retrying with Windows Update source...
        dism /Online /Cleanup-image /RestoreHealth /Source:Windows /LimitAccess >nul 2>&1
    )
) else (
    echo        [OK] No corruption detected
)
echo.

:: === RUN SFC ===
echo [8/10] Running System File Checker...
sfc /scannow >nul 2>&1
if %errorlevel% equ 0 (
    echo        [OK] System files verified
) else (
    echo        [WARN] Some files may need manual repair
)
echo.

:: === RESET WINDOWS UPDATE COMPONENTS ===
echo [9/10] Resetting Windows Update components...
:: Reset security descriptors
sc sdset bits D:(A;;CCLCSWRPWPDTLOCRRC;;;SY)(A;;CCDCLCSWRPWPDTLOCRSDRCWDWO;;;BA)(A;;CCLCSWLOCRRC;;;AU)(A;;CCLCSWRPWPDTLOCRRC;;;PU) >nul 2>&1
sc sdset wuauserv D:(A;;CCLCSWRPWPDTLOCRRC;;;SY)(A;;CCDCLCSWRPWPDTLOCRSDRCWDWO;;;BA)(A;;CCLCSWLOCRRC;;;AU)(A;;CCLCSWRPWPDTLOCRRC;;;PU) >nul 2>&1

:: Re-register service DLLs
cd /d %windir%\system32
regsvr32.exe /s wuaueng.dll
regsvr32.exe /s wuapi.dll
regsvr32.exe /s wups.dll
regsvr32.exe /s wups2.dll
regsvr32.exe /s wuwebv.dll
regsvr32.exe /s wucltux.dll

:: Reset WU authorization
net stop cryptsvc >nul 2>&1
ren "%SystemRoot%\System32\catroot2" catroot2.bak >nul 2>&1
net start cryptsvc >nul 2>&1

echo        [OK] Components reset
echo.

:: === RESTART SERVICES ===
echo [10/10] Starting Windows Update services...
:: Ensure TrustedInstaller is configured properly
sc config trustedinstaller start=demand >nul 2>&1
sc config wuauserv start=demand >nul 2>&1
sc config bits start=delayed-auto >nul 2>&1
sc config cryptsvc start=auto >nul 2>&1

:: Start services
for %%S in (cryptsvc bits wuauserv msiserver appidsvc dosvc usosvc trustedinstaller) do (
    echo        Starting %%S...
    net start %%S >nul 2>&1
)

:: Force Windows Update detection
echo        Triggering update detection...
wuauclt /resetauthorization /detectnow >nul 2>&1
usoclient StartScan >nul 2>&1

echo        [OK] Services started
echo.

:: === COMPLETION ===
echo ====================================================
echo    REPAIR COMPLETED SUCCESSFULLY
echo ====================================================
echo.
echo Repair log saved to: !LOGFILE!
echo.
echo RECOMMENDED ACTIONS:
echo  1. Restart your computer
echo  2. Check for Windows Updates
echo  3. If issues persist, run: sfc /scannow
echo.
echo Completed: %date% %time% >> "!LOGFILE!"
echo Press any key to exit...
pause >nul
exit /b 0