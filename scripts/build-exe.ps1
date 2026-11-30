#requires -Version 5.1
param(
    [string]$ExeSlug = "",
    [string]$AppTitle = "",
    [string]$TargetDir = "",
    [switch]$NoPrompt
)
Add-Type -AssemblyName System.Drawing

$ScriptsDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RootDir    = if ([string]::IsNullOrWhiteSpace($TargetDir)) { Split-Path -Parent $ScriptsDir } else { $TargetDir }
$LogoPath   = Join-Path $RootDir "logo.png"

$csc = @(
    "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe",
    "$env:WINDIR\Microsoft.NET\Framework\v4.0.30319\csc.exe"
) | Where-Object { Test-Path $_ } | Select-Object -First 1

if (-not $csc) {
    Write-Host "Erro: csc.exe (.NET Framework 4.x) nao encontrado neste Windows." -ForegroundColor Red
    exit 1
}

if (-not $NoPrompt) {
    Clear-Host
    Write-Host "======================================================" -ForegroundColor DarkYellow
    Write-Host "      Gerador de Executavel (.exe) - CF Deployer      " -ForegroundColor DarkYellow
    Write-Host "======================================================" -ForegroundColor DarkYellow
    Write-Host ""
}

if ([string]::IsNullOrWhiteSpace($ExeSlug)) {
    $rawExe = Read-Host "Nome do arquivo .exe (ENTER para 'cf-deployer')"
    if ([string]::IsNullOrWhiteSpace($rawExe)) { $rawExe = "cf-deployer" }
} else {
    $rawExe = $ExeSlug
}
$rawExe = $rawExe -replace '\.exe$', ''
$exeSlug = ($rawExe -replace '[\\/:*?"<>|]', '' -replace '\s+', '-').ToLower()
if ([string]::IsNullOrWhiteSpace($exeSlug)) { $exeSlug = "cf-deployer" }

if ([string]::IsNullOrWhiteSpace($AppTitle)) {
    if ($NoPrompt) {
        $appTitle = "CF Deployer"
    } else {
        $appTitle = Read-Host "Nome exibido na janela (ENTER para 'CF Deployer')"
        if ([string]::IsNullOrWhiteSpace($appTitle)) { $appTitle = "CF Deployer" }
    }
} else {
    $appTitle = $AppTitle
}

$outExe  = Join-Path $RootDir "$exeSlug.exe"
$tempIco = Join-Path $env:TEMP "cf_app_icon.ico"
$tempCs  = Join-Path $env:TEMP "cf_app_launcher.cs"

$iconArg = ""
if (Test-Path $LogoPath) {
    Write-Host ""
    Write-Host "Convertendo logo.png para icone Windows (.ico)..." -ForegroundColor Cyan
    Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @"
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.IO;

public static class IcoBuilder {
    public static void BuildFromPng(string pngPath, string icoPath) {
        int[] sizes = new int[] { 16, 32, 48, 64, 128 };
        List<byte[]> entries = new List<byte[]>();

        using (Image src = Image.FromFile(pngPath)) {
            foreach (int size in sizes) {
                using (Bitmap bmp = new Bitmap(size, size, PixelFormat.Format32bppArgb)) {
                    using (Graphics g = Graphics.FromImage(bmp)) {
                        g.Clear(Color.Transparent);
                        g.InterpolationMode = InterpolationMode.HighQualityBicubic;
                        g.SmoothingMode = SmoothingMode.HighQuality;
                        g.PixelOffsetMode = PixelOffsetMode.HighQuality;
                        g.DrawImage(src, 0, 0, size, size);
                    }
                    entries.Add(BuildBmpEntry(bmp, size));
                }
            }
        }

        using (FileStream fs = new FileStream(icoPath, FileMode.Create, FileAccess.Write))
        using (BinaryWriter bw = new BinaryWriter(fs)) {
            bw.Write((ushort)0);
            bw.Write((ushort)1);
            bw.Write((ushort)sizes.Length);

            int offset = 6 + (16 * sizes.Length);
            for (int i = 0; i < sizes.Length; i++) {
                int sz = sizes[i];
                byte[] data = entries[i];
                bw.Write((byte)sz);
                bw.Write((byte)sz);
                bw.Write((byte)0);
                bw.Write((byte)0);
                bw.Write((ushort)1);
                bw.Write((ushort)32);
                bw.Write((uint)data.Length);
                bw.Write((uint)offset);
                offset += data.Length;
            }
            foreach (byte[] data in entries) {
                bw.Write(data);
            }
        }
    }

    private static byte[] BuildBmpEntry(Bitmap bmp, int size) {
        int andStride = ((size + 31) / 32) * 4;
        int xorSize = size * size * 4;
        int andSize = size * andStride;

        using (MemoryStream ms = new MemoryStream())
        using (BinaryWriter bw = new BinaryWriter(ms)) {
            bw.Write((uint)40);
            bw.Write((int)size);
            bw.Write((int)(size * 2));
            bw.Write((ushort)1);
            bw.Write((ushort)32);
            bw.Write((uint)0);
            bw.Write((uint)(xorSize + andSize));
            bw.Write((int)0);
            bw.Write((int)0);
            bw.Write((uint)0);
            bw.Write((uint)0);

            for (int y = size - 1; y >= 0; y--) {
                for (int x = 0; x < size; x++) {
                    Color c = bmp.GetPixel(x, y);
                    bw.Write(c.B);
                    bw.Write(c.G);
                    bw.Write(c.R);
                    bw.Write(c.A);
                }
            }
            bw.Write(new byte[andSize]);
            return ms.ToArray();
        }
    }
}
"@
    [IcoBuilder]::BuildFromPng($LogoPath, $tempIco)
    $iconArg = "/win32icon:`"$tempIco`""
}

$safeTitle = $appTitle.Replace('\', '\\').Replace('"', '\"')
$csCode = @"
using System;
using System.Diagnostics;
using System.IO;
using System.Reflection;

internal static class Program {
    [STAThread]
    static void Main() {
        string baseDir = Path.GetDirectoryName(Assembly.GetExecutingAssembly().Location);
        string psScript = Path.Combine(baseDir, "app.ps1");
        if (!File.Exists(psScript)) return;

        string exe_path = Assembly.GetExecutingAssembly().Location;
        ProcessStartInfo psi = new ProcessStartInfo();
        psi.FileName = "powershell.exe";
        psi.Arguments = "-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File \"" + psScript + "\" -AppTitle \"$safeTitle\" -ExePath \"" + exe_path + "\"";
        psi.WorkingDirectory = baseDir;
        psi.UseShellExecute = false;
        psi.CreateNoWindow = true;
        psi.WindowStyle = ProcessWindowStyle.Hidden;
        Process.Start(psi);
    }
}
"@

[System.IO.File]::WriteAllText($tempCs, $csCode, [System.Text.Encoding]::UTF8)

Write-Host "Compilando $exeSlug.exe..." -ForegroundColor Cyan
$cscArgs = "/nologo /target:winexe /optimize+ $iconArg /out:`"$outExe`" `"$tempCs`""
$proc = Start-Process -FilePath $csc -ArgumentList $cscArgs -NoNewWindow -Wait -PassThru

Remove-Item $tempCs -Force -ErrorAction SilentlyContinue
Remove-Item $tempIco -Force -ErrorAction SilentlyContinue

if ($proc.ExitCode -eq 0 -and (Test-Path $outExe)) {
    Write-Host ""
    Write-Host "Sucesso! Arquivo criado: $outExe" -ForegroundColor Green
    if (-not $NoPrompt) {
        $openNow = Read-Host "Deseja abrir o $exeSlug.exe agora? (S/N)"
        if ($openNow -match '^[sSyY]') {
            Start-Process $outExe
        }
    }
} else {
    Write-Host "Falha ao compilar o executavel." -ForegroundColor Red
    exit 1
}