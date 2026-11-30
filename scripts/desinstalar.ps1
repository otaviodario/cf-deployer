#requires -Version 5.1
Add-Type -AssemblyName System.Windows.Forms

$scripts_dir = Split-Path -Parent $MyInvocation.MyCommand.Path
$install_dir = Split-Path -Parent $scripts_dir
$reg_app     = "HKCU:\Software\CFDeployer"
$reg_uninst  = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\CFDeployer"

$app_title = "CF Deployer"
if (Test-Path $reg_app) {
    try {
        $props = Get-ItemProperty -Path $reg_app -ErrorAction SilentlyContinue
        if ($null -ne $props -and -not [string]::IsNullOrWhiteSpace($props.AppTitle)) {
            $app_title = $props.AppTitle
        }
    } catch {}
}

$ans = [System.Windows.Forms.MessageBox]::Show(
    "Deseja desinstalar $app_title e remover seus atalhos?",
    "Desinstalar $app_title",
    [System.Windows.Forms.MessageBoxButtons]::YesNo,
    [System.Windows.Forms.MessageBoxIcon]::Question
)

if ($ans -ne [System.Windows.Forms.DialogResult]::Yes) {
    exit 0
}

$safe_lnk = $app_title -replace '[\\/:*?"<>|]', ''
foreach ($lnk_dir in @([Environment]::GetFolderPath("Desktop"), [Environment]::GetFolderPath("Programs"))) {
    $lnk_file = Join-Path $lnk_dir "$safe_lnk.lnk"
    if (Test-Path $lnk_file) {
        Remove-Item $lnk_file -Force -ErrorAction SilentlyContinue
    }
}

if (Test-Path $reg_app)    { Remove-Item $reg_app -Recurse -Force -ErrorAction SilentlyContinue }
if (Test-Path $reg_uninst) { Remove-Item $reg_uninst -Recurse -Force -ErrorAction SilentlyContinue }

$leaf_name = Split-Path -Path $install_dir -Leaf
if ($leaf_name -ne "Programs" -and (Test-Path (Join-Path $install_dir "app.ps1"))) {
    $cmd_del = "/c timeout /t 2 /nobreak >nul & rd /s /q `"$install_dir`""
    Start-Process -FilePath "cmd.exe" -ArgumentList $cmd_del -WindowStyle Hidden
}

[System.Windows.Forms.MessageBox]::Show(
    "$app_title foi desinstalado com sucesso.",
    "Desinstalacao concluida",
    [System.Windows.Forms.MessageBoxButtons]::OK,
    [System.Windows.Forms.MessageBoxIcon]::Information
) | Out-Null