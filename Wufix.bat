@echo off
title Windows Update Repair Utility
echo === Windows Update & System Repair Script ===
echo Running as Administrator...
echo.

:: Ensure TrustedInstaller auto start
sc config trustedinstaller start=auto
net start trustedinstaller

:: Stop update-related services
for %%S in (bits wuauserv msiserver cryptsvc appidsvc) do (
    net stop %%S /y 2>nul
)
timeout /t 2 >nul

:: Rename update cache folders
Ren %SystemRoot%\SoftwareDistribution SoftwareDistribution.old 2>nul
Ren %SystemRoot%\System32\catroot2 catroot2.old 2>nul

:: Re-register critical DLLs
for %%D in (atl.dll urlmon.dll mshtml.dll wuapi.dll wuaueng.dll wucltux.dll wups.dll) do (
    regsvr32.exe /s %%D
)

:: Reset Winsock and proxy
netsh winsock reset
netsh winhttp reset proxy

:: Clean old drivers
rundll32.exe pnpclean.dll,RunDLL_PnpClean /DRIVERS /MAXCLEAN || echo Skipped PnpClean (no admin rights)

:: Repair system image
dism /Online /Cleanup-image /CheckHealth
dism /Online /Cleanup-image /ScanHealth
dism /Online /Cleanup-image /RestoreHealth
dism /Online /Cleanup-image /StartComponentCleanup

:: Verify system files
sfc /scannow

:: Restart stopped services
for %%S in (bits wuauserv msiserver cryptsvc appidsvc trustedinstaller) do (
    net start %%S 2>nul
)

echo.
echo === System repair complete. Please reboot your PC. ===
pause