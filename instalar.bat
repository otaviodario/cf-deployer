@echo off
set "BASE_DIR=%~dp0"
set "INST_PS=%BASE_DIR%scripts\instalar.ps1"
set "INST_XAML=%BASE_DIR%gui\installer-window.xaml"
set "INST_I18N=%BASE_DIR%gui\i18n.json"

if not exist "%INST_PS%" (
    echo [ERRO] Arquivo nao encontrado: "%INST_PS%"
    pause
    exit /b 1
)
if not exist "%INST_XAML%" (
    echo [ERRO] Arquivo nao encontrado: "%INST_XAML%"
    pause
    exit /b 1
)
if not exist "%INST_I18N%" (
    echo [ERRO] Arquivo nao encontrado: "%INST_I18N%"
    pause
    exit /b 1
)

set "INST_VBS=%TEMP%\cf_deployer_inst.vbs"
> "%INST_VBS%" echo CreateObject("WScript.Shell").Run "powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -File """ ^& WScript.Arguments(0) ^& """", 0, False
start "" wscript.exe //nologo "%INST_VBS%" "%INST_PS%"
exit /b