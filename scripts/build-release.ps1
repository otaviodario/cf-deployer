#requires -Version 5.1
Add-Type -AssemblyName System.Drawing, System.IO.Compression.FileSystem

$scripts_dir = Split-Path -Parent $MyInvocation.MyCommand.Path
$root_dir    = Split-Path -Parent $scripts_dir
$logo_path   = Join-Path $root_dir "logo.png"
$release_dir = Join-Path $root_dir "release"
$out_exe     = Join-Path $release_dir "cf-deployer-setup.exe"

$csc_path = @(
    "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe",
    "$env:WINDIR\Microsoft.NET\Framework\v4.0.30319\csc.exe"
) | Where-Object { Test-Path $_ } | Select-Object -First 1

if (-not $csc_path) {
    Write-Host "Erro: csc.exe (.NET Framework 4.x) nao encontrado." -ForegroundColor Red
    exit 1
}

Clear-Host
Write-Host "======================================================" -ForegroundColor DarkYellow
Write-Host "     Gerador de Release Isolado - CF Deployer         " -ForegroundColor DarkYellow
Write-Host "======================================================" -ForegroundColor DarkYellow
Write-Host ""

$stage_dir = Join-Path $env:TEMP ("cf_release_stage_" + [Guid]::NewGuid().ToString("N"))
$temp_zip  = Join-Path $env:TEMP ("cf_release_payload_" + [Guid]::NewGuid().ToString("N") + ".zip")
$temp_ico  = Join-Path $env:TEMP ("cf_release_icon_" + [Guid]::NewGuid().ToString("N") + ".ico")
$temp_cs   = Join-Path $env:TEMP ("cf_release_stub_" + [Guid]::NewGuid().ToString("N") + ".cs")

function copy_release_stage([string]$src_dir, [string]$dst_dir) {
    New-Item -ItemType Directory -Path (Join-Path $dst_dir "gui") -Force | Out-Null
    New-Item -ItemType Directory -Path (Join-Path $dst_dir "scripts") -Force | Out-Null

    $required_files = @(
        "app.ps1",
        "gui\main-window.xaml",
        "gui\installer-window.xaml",
        "gui\i18n.json",
        "gui\version.json",
        "scripts\build-exe.ps1",
        "scripts\cf-bridge.mjs",
        "scripts\instalar.ps1",
        "scripts\desinstalar.ps1"
    )

    foreach ($rel_file in $required_files) {
        $src_item = Join-Path $src_dir $rel_file
        if (-not (Test-Path $src_item)) {
            throw "Arquivo obrigatorio ausente: $src_item"
        }
        Copy-Item $src_item (Join-Path $dst_dir $rel_file) -Force
    }

    if (Test-Path (Join-Path $src_dir "logo.png")) {
        Copy-Item (Join-Path $src_dir "logo.png") (Join-Path $dst_dir "logo.png") -Force
    }
}

try {
    Write-Host "1/3 Coletando arquivos do projeto..." -ForegroundColor Cyan
    copy_release_stage $root_dir $stage_dir

    [System.IO.Compression.ZipFile]::CreateFromDirectory(
        $stage_dir,
        $temp_zip,
        [System.IO.Compression.CompressionLevel]::Optimal,
        $false
    )

    $icon_arg = ""
    if (Test-Path $logo_path) {
        Write-Host "2/3 Gerando icone do setup a partir de logo.png..." -ForegroundColor Cyan
        Add-Type -ReferencedAssemblies System.Drawing -TypeDefinition @"
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Drawing.Imaging;
using System.IO;

public static class ReleaseIcoBuilder {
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
        [ReleaseIcoBuilder]::BuildFromPng($logo_path, $temp_ico)
        $icon_arg = "/win32icon:`"$temp_ico`""
    }

    $stub_cs = @"
using System;
using System.Diagnostics;
using System.IO;
using System.IO.Compression;
using System.Reflection;
using System.Windows.Forms;

internal static class Program {
    [STAThread]
    static void Main() {
        string tempDir = Path.Combine(Path.GetTempPath(), "cf_deployer_setup_" + Guid.NewGuid().ToString("N"));
        try {
            Directory.CreateDirectory(tempDir);
            string fullRoot = Path.GetFullPath(tempDir);

            using (Stream resStream = Assembly.GetExecutingAssembly().GetManifestResourceStream("CFDeployer.payload.zip")) {
                if (resStream == null) {
                    MessageBox.Show("Embedded payload not found.", "CF Deployer Setup", MessageBoxButtons.OK, MessageBoxIcon.Error);
                    return;
                }
                using (ZipArchive archive = new ZipArchive(resStream, ZipArchiveMode.Read)) {
                    foreach (ZipArchiveEntry entry in archive.Entries) {
                        if (string.IsNullOrEmpty(entry.Name)) continue;
                        string relPath = entry.FullName.Replace('/', Path.DirectorySeparatorChar);
                        string destPath = Path.GetFullPath(Path.Combine(tempDir, relPath));
                        if (!destPath.StartsWith(fullRoot, StringComparison.OrdinalIgnoreCase)) continue;
                        Directory.CreateDirectory(Path.GetDirectoryName(destPath));
                        entry.ExtractToFile(destPath, true);
                    }
                }
            }

            string installerPs = Path.Combine(tempDir, "scripts", "instalar.ps1");
            if (!File.Exists(installerPs)) {
                MessageBox.Show("scripts\\instalar.ps1 not found inside payload.", "CF Deployer Setup", MessageBoxButtons.OK, MessageBoxIcon.Error);
                return;
            }

            ProcessStartInfo psi = new ProcessStartInfo();
            psi.FileName = "powershell.exe";
            psi.Arguments = "-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File \"" + installerPs + "\"";
            psi.WorkingDirectory = tempDir;
            psi.UseShellExecute = false;
            psi.CreateNoWindow = true;
            psi.WindowStyle = ProcessWindowStyle.Hidden;

            using (Process p = Process.Start(psi)) {
                if (p != null) p.WaitForExit();
            }
        } catch (Exception ex) {
            MessageBox.Show(ex.Message, "CF Deployer Setup", MessageBoxButtons.OK, MessageBoxIcon.Error);
        } finally {
            try {
                if (Directory.Exists(tempDir)) Directory.Delete(tempDir, true);
            } catch {}
        }
    }
}
"@

    [System.IO.File]::WriteAllText($temp_cs, $stub_cs, [System.Text.Encoding]::UTF8)

    if (-not (Test-Path $release_dir)) {
        New-Item -ItemType Directory -Path $release_dir -Force | Out-Null
    }

    Write-Host "3/3 Compilando arquivo isolado release\cf-deployer-setup.exe..." -ForegroundColor Cyan
    $csc_args = "/nologo /target:winexe /optimize+ $icon_arg /resource:`"$temp_zip`",CFDeployer.payload.zip /r:System.IO.Compression.dll /r:System.IO.Compression.FileSystem.dll /r:System.Windows.Forms.dll /out:`"$out_exe`" `"$temp_cs`""
    $proc = Start-Process -FilePath $csc_path -ArgumentList $csc_args -NoNewWindow -Wait -PassThru

    if ($proc.ExitCode -eq 0 -and (Test-Path $out_exe)) {
        $size_kb = [Math]::Round((Get-Item $out_exe).Length / 1KB, 1)
        Write-Host ""
        Write-Host "Release gerado com sucesso ($size_kb KB): $out_exe" -ForegroundColor Green
        Write-Host "Voce ja pode subir esse arquivo unico na aba Releases do GitHub!" -ForegroundColor DarkGray
    } else {
        Write-Host "Erro ao compilar release\cf-deployer-setup.exe." -ForegroundColor Red
        exit 1
    }
} finally {
    if (Test-Path $stage_dir) { Remove-Item $stage_dir -Recurse -Force -ErrorAction SilentlyContinue }
    if (Test-Path $temp_zip)  { Remove-Item $temp_zip -Force -ErrorAction SilentlyContinue }
    if (Test-Path $temp_ico)  { Remove-Item $temp_ico -Force -ErrorAction SilentlyContinue }
    if (Test-Path $temp_cs)   { Remove-Item $temp_cs -Force -ErrorAction SilentlyContinue }
}