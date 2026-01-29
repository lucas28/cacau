@echo off
setlocal
set SCRIPT_DIR=%~dp0
set PS_SCRIPT=%SCRIPT_DIR%hosts_youtube_toggle.ps1

:: Verifica se está em contexto elevado (admin)
net session >nul 2>&1
if %errorlevel%==0 (
  powershell -NoProfile -ExecutionPolicy Bypass -File "%PS_SCRIPT%" disable
  pause
  endlocal
  exit /b 0
)

:: Solicita elevação via UAC
powershell -NoProfile -Command ^
  "Start-Process -FilePath '%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe' -Verb RunAs -ArgumentList '-NoProfile','-ExecutionPolicy','Bypass','-File','\"\"%PS_SCRIPT%\"\"','disable' -Wait"

if not %errorlevel%==0 (
  echo Nao foi possivel obter permissao de administrador. Tente clicar com o botao direito e escolher "Executar como administrador".
  pause
  endlocal
  exit /b 1
)

pause

endlocal
exit /b 0

