#requires -Version 5.1
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms

try {
    Add-Type @"
using System;
using System.Runtime.InteropServices;
public class InstallerNativeWin {
    [DllImport("dwmapi.dll")]
    public static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int attrValue, int attrSize);
    [DllImport("shell32.dll", SetLastError = true)]
    public static extern int SetCurrentProcessExplicitAppUserModelID([MarshalAs(UnmanagedType.LPWStr)] string AppID);
}
"@
    [void][InstallerNativeWin]::SetCurrentProcessExplicitAppUserModelID("CFDeployer.Installer.App")

    $REG_INSTALL_PATH   = "HKCU:\Software\CFDeployer"
    $REG_UNINSTALL_PATH = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\CFDeployer"

    $temp_vbs = Join-Path $env:TEMP "cf_deployer_inst.vbs"
    if (Test-Path $temp_vbs) { Remove-Item $temp_vbs -Force -ErrorAction SilentlyContinue }

    $scripts_dir  = Split-Path -Parent $MyInvocation.MyCommand.Path
    $source_root  = Split-Path -Parent $scripts_dir
    $xaml_path    = Join-Path $source_root "gui\installer-window.xaml"
    $i18n_path    = Join-Path $source_root "gui\i18n.json"
    $version_path = Join-Path $source_root "gui\version.json"
    $logo_path    = Join-Path $source_root "logo.png"

    [string]$xaml_text = [System.IO.File]::ReadAllText($xaml_path, [System.Text.Encoding]::UTF8)
    $xml_reader  = [System.Xml.XmlReader]::Create((New-Object System.IO.StringReader($xaml_text)))
    $inst_window = [Windows.Markup.XamlReader]::Load($xml_reader)

    $i18n_all = ([System.IO.File]::ReadAllText($i18n_path, [System.Text.Encoding]::UTF8)) | ConvertFrom-Json

    $app_version = ""
    if (Test-Path $version_path) {
        try {
            $ver_obj = ([System.IO.File]::ReadAllText($version_path, [System.Text.Encoding]::UTF8)) | ConvertFrom-Json
            if (-not [string]::IsNullOrWhiteSpace($ver_obj.version)) { $app_version = [string]$ver_obj.version }
        } catch {}
    }
    if ([string]::IsNullOrWhiteSpace($app_version)) {
        throw "gui\version.json ausente ou invalido. Versao nao definida."
    }

    $inst_window.Add_SourceInitialized({
        $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($inst_window)).Handle
        $dark = 1
        [void][InstallerNativeWin]::DwmSetWindowAttribute($hwnd, 20, [ref]$dark, 4)
    })

    function get_inst_default_lang {
        $iso = [System.Globalization.CultureInfo]::CurrentUICulture.TwoLetterISOLanguageName
        if ($iso -eq "pt") { return "pt-BR" }
        if ($iso -eq "es") { return "es" }
        return "en"
    }

    function get_inst_ctrl([string]$ctrl_name) {
        return $inst_window.FindName($ctrl_name)
    }

    function detect_existing_install {
        $found_dir   = ""
        $found_title = "CF Deployer"
        $has_desktop = $true
        $has_start   = $true

        if (Test-Path $REG_INSTALL_PATH) {
            try {
                $reg_props = Get-ItemProperty -Path $REG_INSTALL_PATH -ErrorAction SilentlyContinue
                if ($null -ne $reg_props -and -not [string]::IsNullOrWhiteSpace($reg_props.InstallDir)) {
                    if (Test-Path (Join-Path $reg_props.InstallDir "app.ps1")) {
                        $found_dir = $reg_props.InstallDir
                        if (-not [string]::IsNullOrWhiteSpace($reg_props.AppTitle)) { $found_title = $reg_props.AppTitle }
                    }
                }
            } catch {}
        }

        if ([string]::IsNullOrWhiteSpace($found_dir)) {
            $default_candidate = Join-Path ([Environment]::GetFolderPath("LocalApplicationData")) "Programs\cf-deployer"
            if (Test-Path (Join-Path $default_candidate "app.ps1")) {
                $found_dir = $default_candidate
            }
        }

        if ([string]::IsNullOrWhiteSpace($found_dir)) {
            $wsh_probe = New-Object -ComObject WScript.Shell
            foreach ($lnk_folder in @([Environment]::GetFolderPath("Desktop"), [Environment]::GetFolderPath("Programs"))) {
                $lnk_candidate = Join-Path $lnk_folder "CF Deployer.lnk"
                if (Test-Path $lnk_candidate) {
                    try {
                        $sc_probe = $wsh_probe.CreateShortcut($lnk_candidate)
                        if (-not [string]::IsNullOrWhiteSpace($sc_probe.WorkingDirectory) -and (Test-Path (Join-Path $sc_probe.WorkingDirectory "app.ps1"))) {
                            $found_dir = $sc_probe.WorkingDirectory
                            break
                        }
                    } catch {}
                }
            }
        }

        if (-not [string]::IsNullOrWhiteSpace($found_dir)) {
            $safe_name = $found_title -replace '[\\/:*?"<>|]', ''
            $has_desktop = Test-Path (Join-Path ([Environment]::GetFolderPath("Desktop")) "$safe_name.lnk")
            $has_start   = Test-Path (Join-Path ([Environment]::GetFolderPath("Programs")) "$safe_name.lnk")
            return @{
                is_update   = $true
                install_dir = $found_dir
                app_title   = $found_title
                has_desktop = $has_desktop
                has_start   = $has_start
            }
        }

        return @{
            is_update   = $false
            install_dir = ""
            app_title   = "CF Deployer"
            has_desktop = $true
            has_start   = $true
        }
    }

    $img_inst_logo          = get_inst_ctrl "ImgInstLogo"
    $logo_fallback          = get_inst_ctrl "LogoFallback"
    $txt_inst_badge         = get_inst_ctrl "TxtInstOpenSourceBadge"
    $txt_inst_subtitle      = get_inst_ctrl "TxtInstSubtitle"
    $btn_inst_github        = get_inst_ctrl "BtnInstGithub"
    $txt_inst_github_link   = get_inst_ctrl "TxtInstGithubLink"
    $btn_inst_lang_pt       = get_inst_ctrl "BtnInstLangPt"
    $btn_inst_lang_en       = get_inst_ctrl "BtnInstLangEn"
    $btn_inst_lang_es       = get_inst_ctrl "BtnInstLangEs"
    $txt_inst_name_label    = get_inst_ctrl "TxtInstNameLabel"
    $txt_inst_app_name      = get_inst_ctrl "TxtInstAppName"
    $txt_inst_exe_preview   = get_inst_ctrl "TxtInstExePreview"
    $txt_inst_dir_label     = get_inst_ctrl "TxtInstDirLabel"
    $txt_inst_dir           = get_inst_ctrl "TxtInstDir"
    $btn_inst_browse        = get_inst_ctrl "BtnInstBrowse"
    $txt_inst_shortcuts_lbl = get_inst_ctrl "TxtInstShortcutsLabel"
    $chk_shortcut_desktop   = get_inst_ctrl "ChkShortcutDesktop"
    $chk_shortcut_start     = get_inst_ctrl "ChkShortcutStart"
    $inst_progress_bar      = get_inst_ctrl "InstProgressBar"
    $txt_inst_status        = get_inst_ctrl "TxtInstStatus"
    $btn_inst_close         = get_inst_ctrl "BtnInstClose"
    $btn_inst_run           = get_inst_ctrl "BtnInstRun"
    $btn_inst_launch        = get_inst_ctrl "BtnInstLaunch"

    if (Test-Path $logo_path) {
        try {
            $bmp_img = New-Object System.Windows.Media.Imaging.BitmapImage
            $bmp_img.BeginInit()
            $bmp_img.UriSource = New-Object System.Uri($logo_path, [System.UriKind]::Absolute)
            $bmp_img.CacheOption = [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad
            $bmp_img.EndInit()
            $bmp_img.Freeze()
            $inst_window.Icon = $bmp_img
            if ($null -ne $img_inst_logo) {
                $img_inst_logo.Source = $bmp_img
                if ($null -ne $logo_fallback) { $logo_fallback.Visibility = "Collapsed" }
            }
        } catch {}
    }

    $existing_info = detect_existing_install

    $inst_state = @{
        language      = get_inst_default_lang
        t             = $null
        is_busy       = $false
        is_update     = [bool]$existing_info.is_update
        dir_edited    = [bool]$existing_info.is_update
        installed_exe = ""
        active_job    = $null
    }

    if ($existing_info.is_update) {
        $txt_inst_app_name.Text        = $existing_info.app_title
        $txt_inst_dir.Text             = $existing_info.install_dir
        $chk_shortcut_desktop.IsChecked = $existing_info.has_desktop
        $chk_shortcut_start.IsChecked   = $existing_info.has_start
    }

    function get_exe_slug([string]$raw_val) {
        if ([string]::IsNullOrWhiteSpace($raw_val)) { return "cf-deployer" }
        $clean = ($raw_val -replace '\.exe$', '' -replace '[\\/:*?"<>|]', '' -replace '\s+', '-').ToLower().Trim('-')
        if ([string]::IsNullOrWhiteSpace($clean)) { return "cf-deployer" }
        return $clean
    }

    function update_exe_preview {
        $slug = get_exe_slug $txt_inst_app_name.Text
        $prefix = if ($null -ne $inst_state.t) { $inst_state.t.inst_exe_preview } else { "Sera gerado:" }
        $txt_inst_exe_preview.Text = "$prefix $slug.exe"
        if (-not $inst_state.dir_edited) {
            $txt_inst_dir.Text = Join-Path ([Environment]::GetFolderPath("LocalApplicationData")) "Programs\$slug"
        }
    }

    function set_inst_language([string]$lang_code) {
        if (-not ($lang_code -in @("pt-BR", "en", "es"))) { $lang_code = "pt-BR" }
        $inst_state.language = $lang_code
        $t = $i18n_all.$lang_code
        $inst_state.t = $t

        $inst_window.Title             = $t.inst_win_title
        $txt_inst_badge.Text           = $t.inst_badge
        $txt_inst_subtitle.Text        = $t.inst_subtitle
        if ($null -ne $txt_inst_github_link) { $txt_inst_github_link.Text = $t.inst_github_btn }
        $txt_inst_name_label.Text      = $t.inst_name_label
        $txt_inst_dir_label.Text       = $t.inst_dir_label
        $btn_inst_browse.Content       = $t.inst_browse
        $txt_inst_shortcuts_lbl.Text   = $t.inst_shortcuts_label
        $chk_shortcut_desktop.Content  = $t.inst_chk_desktop
        $chk_shortcut_start.Content    = $t.inst_chk_start
        $btn_inst_run.Content          = if ($inst_state.is_update) { $t.inst_btn_update } else { $t.inst_btn_install }
        $btn_inst_launch.Content       = $t.inst_btn_launch
        $btn_inst_close.Content        = $t.inst_btn_close

        if (-not $inst_state.is_busy -and [string]::IsNullOrWhiteSpace($inst_state.installed_exe)) {
            if ($inst_state.is_update) {
                $txt_inst_status.Foreground = [Windows.Media.BrushConverter]::new().ConvertFromString("#4ADE80")
                $txt_inst_status.Text = $t.inst_status_update_found
            } else {
                $txt_inst_status.Foreground = [Windows.Media.BrushConverter]::new().ConvertFromString("#9CA1AB")
                $txt_inst_status.Text = $t.inst_status_ready
            }
        }

        $bc = [Windows.Media.BrushConverter]::new()
        $lang_map = @{ "pt-BR" = $btn_inst_lang_pt; "en" = $btn_inst_lang_en; "es" = $btn_inst_lang_es }
        foreach ($k in $lang_map.Keys) {
            $b = $lang_map[$k]
            if ($k -eq $lang_code) {
                $b.Background  = $bc.ConvertFromString("#2C1B0E")
                $b.BorderBrush = $bc.ConvertFromString("#F38020")
                $b.Foreground  = $bc.ConvertFromString("#FFFFFF")
            } else {
                $b.Background  = $bc.ConvertFromString("#14161A")
                $b.BorderBrush = $bc.ConvertFromString("#2A2E36")
                $b.Foreground  = $bc.ConvertFromString("#B4B8C0")
            }
        }

        update_exe_preview
    }

    function set_inst_ui_busy([bool]$busy) {
        $inst_state.is_busy             = $busy
        $txt_inst_app_name.IsEnabled    = -not $busy
        $txt_inst_dir.IsEnabled         = -not $busy
        $btn_inst_browse.IsEnabled      = -not $busy
        $chk_shortcut_desktop.IsEnabled = -not $busy
        $chk_shortcut_start.IsEnabled   = -not $busy
        $btn_inst_run.IsEnabled         = -not $busy
        $btn_inst_close.IsEnabled       = -not $busy
        $inst_progress_bar.IsIndeterminate = $busy
    }

    $inst_timer = New-Object System.Windows.Threading.DispatcherTimer
    $inst_timer.Interval = [TimeSpan]::FromMilliseconds(120)

    $inst_timer.Add_Tick({
        if ($null -ne $inst_state.active_job -and $inst_state.active_job.handle.IsCompleted) {
            $inst_timer.Stop()
            $job = $inst_state.active_job
            $inst_state.active_job = $null
            set_inst_ui_busy $false

            $result = $null
            try {
                $out = $job.ps.EndInvoke($job.handle)
                if ($out.Count -gt 0) { $result = $out[-1] }
            } catch {
                $result = @{ ok = $false; exe_path = ""; err = $_.Exception.Message }
            } finally {
                $job.ps.Dispose()
            }

            $t = $inst_state.t
            $green = [Windows.Media.BrushConverter]::new().ConvertFromString("#4ADE80")
            $red   = [Windows.Media.BrushConverter]::new().ConvertFromString("#F87171")

            if ($null -ne $result -and $result.ok) {
                $inst_progress_bar.Value = 100
                $txt_inst_status.Foreground = $green
                $txt_inst_status.Text = $t.inst_status_done
                $inst_state.installed_exe = $result.exe_path
                $btn_inst_run.Visibility = "Collapsed"
                $btn_inst_launch.Visibility = "Visible"
            } else {
                $inst_progress_bar.Value = 0
                $txt_inst_status.Foreground = $red
                $err_msg = if ($null -ne $result -and $result.err) { $result.err } else { "Unknown error" }
                $txt_inst_status.Text = "$($t.inst_status_error) $err_msg"
            }
        }
    })

    $txt_inst_app_name.Add_TextChanged({ update_exe_preview })
    $txt_inst_dir.Add_GotFocus({ $inst_state.dir_edited = $true })
    $btn_inst_lang_pt.Add_Click({ set_inst_language "pt-BR" })
    $btn_inst_lang_en.Add_Click({ set_inst_language "en" })
    $btn_inst_lang_es.Add_Click({ set_inst_language "es" })
    $btn_inst_github.Add_Click({ Start-Process "https://github.com/otaviodario/cf-deployer" })
    $btn_inst_close.Add_Click({ $inst_window.Close() })

    $btn_inst_browse.Add_Click({
        $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
        $dlg.SelectedPath = $txt_inst_dir.Text
        if ($dlg.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
            $inst_state.dir_edited = $true
            $picked_dir = $dlg.SelectedPath.TrimEnd('\')
            $slug = get_exe_slug $txt_inst_app_name.Text
            $leaf = Split-Path -Path $picked_dir -Leaf
            if ($leaf -ne $slug -and -not (Test-Path (Join-Path $picked_dir "app.ps1"))) {
                $txt_inst_dir.Text = Join-Path $picked_dir $slug
            } else {
                $txt_inst_dir.Text = $picked_dir
            }
        }
    })

    $btn_inst_launch.Add_Click({
        if (-not [string]::IsNullOrWhiteSpace($inst_state.installed_exe) -and (Test-Path $inst_state.installed_exe)) {
            Start-Process $inst_state.installed_exe
            $inst_window.Close()
        }
    })

    $btn_inst_run.Add_Click({
        if ($inst_state.is_busy) { return }
        $app_title = $txt_inst_app_name.Text.Trim()
        if ([string]::IsNullOrWhiteSpace($app_title)) { $app_title = "CF Deployer" }
        $exe_slug = get_exe_slug $app_title
        $install_dir = $txt_inst_dir.Text.Trim().Trim('"')
        if ([string]::IsNullOrWhiteSpace($install_dir)) {
            $install_dir = Join-Path ([Environment]::GetFolderPath("LocalApplicationData")) "Programs\$exe_slug"
            $txt_inst_dir.Text = $install_dir
        }

        $create_desktop = [bool]($chk_shortcut_desktop.IsChecked -eq $true)
        $create_start   = [bool]($chk_shortcut_start.IsChecked -eq $true)
        $chosen_lang    = $inst_state.language

        set_inst_ui_busy $true
        $txt_inst_status.Foreground = [Windows.Media.BrushConverter]::new().ConvertFromString("#FF953E")
        $txt_inst_status.Text = $inst_state.t.inst_status_running

        $ps = [PowerShell]::Create()
        [void]$ps.AddScript({
            param($src_root, $dst_dir, $slug, $title, $mk_desktop, $mk_start, $lang_pref, $reg_path, $uninst_reg_path, $ver_str)
            try {
                $norm_src = [IO.Path]::GetFullPath($src_root).TrimEnd('\')
                $norm_dst = [IO.Path]::GetFullPath($dst_dir).TrimEnd('\')

                if ($norm_src -ne $norm_dst) {
                    New-Item -ItemType Directory -Path (Join-Path $dst_dir "gui") -Force | Out-Null
                    New-Item -ItemType Directory -Path (Join-Path $dst_dir "scripts") -Force | Out-Null

                    Copy-Item (Join-Path $src_root "app.ps1") $dst_dir -Force
                    if (Test-Path (Join-Path $src_root "logo.png")) {
                        Copy-Item (Join-Path $src_root "logo.png") $dst_dir -Force
                    }
                    Copy-Item (Join-Path $src_root "gui\*") (Join-Path $dst_dir "gui") -Force
                    Copy-Item (Join-Path $src_root "scripts\*") (Join-Path $dst_dir "scripts") -Force
                }

                $settings_file = Join-Path $dst_dir "settings.json"
                if (-not (Test-Path $settings_file)) {
                    $cfg_json = @{ language = $lang_pref } | ConvertTo-Json
                    [System.IO.File]::WriteAllText($settings_file, $cfg_json, [System.Text.Encoding]::UTF8)
                }

                $build_script = Join-Path $dst_dir "scripts\build-exe.ps1"
                & $build_script -ExeSlug $slug -AppTitle $title -TargetDir $dst_dir -NoPrompt

                $exe_out = Join-Path $dst_dir "$slug.exe"
                if (-not (Test-Path $exe_out)) {
                    return @{ ok = $false; exe_path = ""; err = "build-exe.ps1 failed to generate $slug.exe" }
                }

                $safe_lnk = $title -replace '[\\/:*?"<>|]', ''
                $wsh = New-Object -ComObject WScript.Shell

                if ($mk_desktop) {
                    $lnk_d = Join-Path ([Environment]::GetFolderPath("Desktop")) "$safe_lnk.lnk"
                    $sc_d = $wsh.CreateShortcut($lnk_d)
                    $sc_d.TargetPath       = $exe_out
                    $sc_d.WorkingDirectory = $dst_dir
                    $sc_d.IconLocation     = "$exe_out,0"
                    $sc_d.Description      = $title
                    $sc_d.Save()
                }

                if ($mk_start) {
                    $lnk_s = Join-Path ([Environment]::GetFolderPath("Programs")) "$safe_lnk.lnk"
                    $sc_s = $wsh.CreateShortcut($lnk_s)
                    $sc_s.TargetPath       = $exe_out
                    $sc_s.WorkingDirectory = $dst_dir
                    $sc_s.IconLocation     = "$exe_out,0"
                    $sc_s.Description      = $title
                    $sc_s.Save()
                }

                if (-not (Test-Path $reg_path)) {
                    New-Item -Path $reg_path -Force | Out-Null
                }
                Set-ItemProperty -Path $reg_path -Name "InstallDir" -Value $dst_dir
                Set-ItemProperty -Path $reg_path -Name "ExeSlug" -Value $slug
                Set-ItemProperty -Path $reg_path -Name "AppTitle" -Value $title
                Set-ItemProperty -Path $reg_path -Name "Version" -Value $ver_str

                if (-not (Test-Path $uninst_reg_path)) {
                    New-Item -Path $uninst_reg_path -Force | Out-Null
                }
                $uninst_script = Join-Path $dst_dir "scripts\desinstalar.ps1"
                $uninst_cmd = "powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File `"$uninst_script`""
                $dir_kb = 0
                try {
                    $sum_bytes = (Get-ChildItem -Path $dst_dir -Recurse -File -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum).Sum
                    $dir_kb = [int][Math]::Ceiling($sum_bytes / 1KB)
                } catch {}

                Set-ItemProperty -Path $uninst_reg_path -Name "DisplayName" -Value $title
                Set-ItemProperty -Path $uninst_reg_path -Name "DisplayVersion" -Value $ver_str
                Set-ItemProperty -Path $uninst_reg_path -Name "Publisher" -Value "Dario Dev Labs"
                Set-ItemProperty -Path $uninst_reg_path -Name "URLInfoAbout" -Value "https://github.com/otaviodario/cf-deployer"
                Set-ItemProperty -Path $uninst_reg_path -Name "DisplayIcon" -Value "$exe_out,0"
                Set-ItemProperty -Path $uninst_reg_path -Name "InstallLocation" -Value $dst_dir
                Set-ItemProperty -Path $uninst_reg_path -Name "UninstallString" -Value $uninst_cmd
                Set-ItemProperty -Path $uninst_reg_path -Name "NoModify" -Value 1 -Type DWord
                Set-ItemProperty -Path $uninst_reg_path -Name "NoRepair" -Value 1 -Type DWord
                if ($dir_kb -gt 0) {
                    Set-ItemProperty -Path $uninst_reg_path -Name "EstimatedSize" -Value $dir_kb -Type DWord
                }

                return @{ ok = $true; exe_path = $exe_out; err = "" }
            } catch {
                return @{ ok = $false; exe_path = ""; err = $_.Exception.Message }
            }
        }).AddArgument($source_root).AddArgument($install_dir).AddArgument($exe_slug).AddArgument($app_title).AddArgument($create_desktop).AddArgument($create_start).AddArgument($chosen_lang).AddArgument($REG_INSTALL_PATH).AddArgument($REG_UNINSTALL_PATH).AddArgument($app_version)

        $handle = $ps.BeginInvoke()
        $inst_state.active_job = @{ ps = $ps; handle = $handle }
        $inst_timer.Start()
    })

    $inst_window.Add_Loaded({
        set_inst_language $inst_state.language
    })

    [void]$inst_window.ShowDialog()
} catch {
    [System.Windows.Forms.MessageBox]::Show(
        $_.Exception.ToString(),
        "Erro - Instalador CF Deployer",
        [System.Windows.Forms.MessageBoxButtons]::OK,
        [System.Windows.Forms.MessageBoxIcon]::Error
    ) | Out-Null
}