@echo off
pushd "%~dp0" || (pause & exit /b 1)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File ".\update-xmeye.ps1"
set "result=%errorlevel%"
popd
if not "%result%"=="0" echo No se pudo actualizar. Revisa el mensaje anterior.
pause
exit /b %result%
