@echo off
rem Ticket 3 fault injector (Windows). Run in CMD as Administrator.
rem No ticket VMs were provided, so this picks ONE of five network faults at
rem random and does NOT say which. The answer is saved in
rem C:\ProgramData\t3\answer.txt - only check it AFTER the diagnosis is finished.
net session >nul 2>&1 || (echo Run CMD as Administrator. & exit /b 1)
set "IF="
for /f "tokens=3*" %%a in ('netsh interface show interface ^| findstr /c:" Connected"') do if not defined IF set "IF=%%b"
if not defined IF (echo No connected adapter found - stopping. & exit /b 1)

set "B=C:\ProgramData\t3"
if not exist "%B%" mkdir "%B%"
netsh interface ip show config > "%B%\config-before.txt"
copy /y %SystemRoot%\System32\drivers\etc\hosts "%B%\hosts.bak" >nul

set /a N=%RANDOM% %% 5 + 1
goto f%N%

:f1
netsh interface ip set address name="%IF%" static 192.168.50.10 255.255.255.0 192.168.50.1 >nul
goto done
:f2
netsh interface ipv4 set dnsservers name="%IF%" static 10.255.255.1 primary validate=no >nul
goto done
:f3
netsh advfirewall set allprofiles state on >nul
netsh advfirewall set allprofiles firewallpolicy blockinbound,blockoutbound >nul
goto done
:f4
>>%SystemRoot%\System32\drivers\etc\hosts echo 10.10.10.10 google.com
>>%SystemRoot%\System32\drivers\etc\hosts echo 10.10.10.10 www.google.com
ipconfig /flushdns >nul
goto done
:f5
netsh interface set interface name="%IF%" admin=disabled >nul
goto done

:done
>"%B%\answer.txt" echo %N%
attrib +h "%B%"
cls
echo One fault injected. Good luck.
