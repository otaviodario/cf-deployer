#requires -Version 5.1
param(
    [string]$AppTitle = "",
    [string]$ExePath = ""
)
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms

trap {
    [System.Windows.Forms.MessageBox]::Show(
        $_.Exception.ToString(),
        "Erro - CF Deployer",
        [System.Windows.Forms.MessageBoxButtons]::OK,
        [System.Windows.Forms.MessageBoxIcon]::Error
    ) | Out-Null
    exit 1
}

Add-Type @"
using System;
using System.Runtime.InteropServices;
public class NativeWin {
    [DllImport("dwmapi.dll")]
    public static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int attrValue, int attrSize);
    [DllImport("shell32.dll", SetLastError = true)]
    public static extern int SetCurrentProcessExplicitAppUserModelID([MarshalAs(UnmanagedType.LPWStr)] string AppID);
}
"@

[void][NativeWin]::SetCurrentProcessExplicitAppUserModelID("CFDeployer.App")

$RootDir      = Split-Path -Parent $MyInvocation.MyCommand.Path
$XamlPath     = Join-Path $RootDir "gui\main-window.xaml"
$I18nPath     = Join-Path $RootDir "gui\i18n.json"
$version_path = Join-Path $RootDir "gui\version.json"
$SettingsPath = Join-Path $RootDir "settings.json"
$BridgePath   = Join-Path $RootDir "scripts\cf-bridge.mjs"
$LogoPath     = Join-Path $RootDir "logo.png"

# ---------- Constantes de interface (ASCII only: evita mojibake no PS 5.1 sem BOM) ----------
$GLYPH_LOG_DOWN    = [string][char]0x25BE
$GLYPH_LOG_UP      = [string][char]0x25B4
$GLYPH_PICK_FOLDER = [string][char]0xE8B7
$GLYPH_PICK_FILE   = [string][char]0xE8A5
$LOG_SUCCESS_REGEX = 'Deployment complete'

$PICKER_XAML = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Width="880" Height="600" MinWidth="660" MinHeight="460"
        WindowStartupLocation="CenterOwner" ResizeMode="CanResizeWithGrip"
        Background="#0F1012" Foreground="#F0F1F3" FontFamily="Segoe UI" FontSize="15">
    <Window.Resources>
        <SolidColorBrush x:Key="{x:Static SystemColors.HighlightBrushKey}" Color="#2D1C10"/>
        <SolidColorBrush x:Key="{x:Static SystemColors.InactiveSelectionHighlightBrushKey}" Color="#2D1C10"/>
        <SolidColorBrush x:Key="{x:Static SystemColors.HighlightTextBrushKey}" Color="#FF953E"/>
        <SolidColorBrush x:Key="{x:Static SystemColors.InactiveSelectionHighlightTextBrushKey}" Color="#FF953E"/>
        <Style TargetType="ScrollBar">
            <Setter Property="Width" Value="10"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="ScrollBar">
                        <Track x:Name="PART_Track" IsDirectionReversed="True">
                            <Track.DecreaseRepeatButton>
                                <RepeatButton Command="ScrollBar.PageUpCommand" Opacity="0" Focusable="False"/>
                            </Track.DecreaseRepeatButton>
                            <Track.Thumb>
                                <Thumb>
                                    <Thumb.Template>
                                        <ControlTemplate TargetType="Thumb">
                                            <Border x:Name="thumb" Background="#2E323C" CornerRadius="4" Margin="2,0"/>
                                            <ControlTemplate.Triggers>
                                                <Trigger Property="IsMouseOver" Value="True">
                                                    <Setter TargetName="thumb" Property="Background" Value="#F38020"/>
                                                </Trigger>
                                            </ControlTemplate.Triggers>
                                        </ControlTemplate>
                                    </Thumb.Template>
                                </Thumb>
                            </Track.Thumb>
                            <Track.IncreaseRepeatButton>
                                <RepeatButton Command="ScrollBar.PageDownCommand" Opacity="0" Focusable="False"/>
                            </Track.IncreaseRepeatButton>
                        </Track>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>
    </Window.Resources>

    <Grid Margin="22,20,22,18">
        <Grid.RowDefinitions>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="*"/>
            <RowDefinition Height="Auto"/>
        </Grid.RowDefinitions>

        <Grid Grid.Row="0" Margin="0,0,0,14">
            <Grid.ColumnDefinitions>
                <ColumnDefinition Width="Auto"/>
                <ColumnDefinition Width="*"/>
            </Grid.ColumnDefinitions>
            <TextBlock x:Name="PickLblPath" Text="Caminho" VerticalAlignment="Center" Margin="0,0,12,0" Foreground="#9399A4"/>
            <TextBox x:Name="PickPath" Grid.Column="1" Height="40" Padding="10,8" VerticalContentAlignment="Center"
                     Background="#131519" Foreground="#F0F1F3" BorderBrush="#2D313A" CaretBrush="#F38020"/>
        </Grid>

        <Grid Grid.Row="1">
            <Grid.ColumnDefinitions>
                <ColumnDefinition Width="270"/>
                <ColumnDefinition Width="12"/>
                <ColumnDefinition Width="*"/>
            </Grid.ColumnDefinitions>
            <Border Background="#16181D" BorderBrush="#262A32" BorderThickness="1" CornerRadius="8" Padding="6">
                <TreeView x:Name="PickTree" Background="Transparent" BorderThickness="0" Foreground="#E6E8EC"/>
            </Border>
            <Border Grid.Column="2" Background="#16181D" BorderBrush="#262A32" BorderThickness="1" CornerRadius="8" Padding="6">
                <ListBox x:Name="PickList" Background="Transparent" BorderThickness="0" Foreground="#E6E8EC">
                    <ListBox.ItemTemplate>
                        <DataTemplate>
                            <StackPanel Orientation="Horizontal" Margin="6,7">
                                <TextBlock Text="{Binding Glyph}" FontFamily="Segoe MDL2 Assets" FontSize="16"
                                           Foreground="#F38020" Margin="0,0,12,0" VerticalAlignment="Center"/>
                                <TextBlock Text="{Binding Name}" FontSize="15" VerticalAlignment="Center"/>
                            </StackPanel>
                        </DataTemplate>
                    </ListBox.ItemTemplate>
                </ListBox>
            </Border>
        </Grid>

        <Grid Grid.Row="2" Margin="0,16,0,0">
            <Grid.ColumnDefinitions>
                <ColumnDefinition Width="Auto"/>
                <ColumnDefinition Width="*"/>
                <ColumnDefinition Width="Auto"/>
                <ColumnDefinition Width="Auto"/>
            </Grid.ColumnDefinitions>
            <Button x:Name="PickNewBtn" Grid.Column="0" Background="#1B1D22" Foreground="#E6E8EC"
                    BorderBrush="#2D3139" Padding="16,9" Cursor="Hand"/>
            <Button x:Name="PickCancelBtn" Grid.Column="2" Background="#1B1D22" Foreground="#E6E8EC"
                    BorderBrush="#2D3139" Padding="18,9" Margin="0,0,10,0" Cursor="Hand"/>
            <Button x:Name="PickOkBtn" Grid.Column="3" Background="#F38020" Foreground="#140D08"
                    BorderBrush="#F38020" FontWeight="SemiBold" Padding="24,9" Cursor="Hand"/>
        </Grid>
    </Grid>
</Window>
'@

[string]$xamlText = [System.IO.File]::ReadAllText($XamlPath, [System.Text.Encoding]::UTF8)
$xmlReader = [System.Xml.XmlReader]::Create((New-Object System.IO.StringReader($xamlText)))
$Window    = [Windows.Markup.XamlReader]::Load($xmlReader)

$I18nAll = ([System.IO.File]::ReadAllText($I18nPath, [System.Text.Encoding]::UTF8)) | ConvertFrom-Json

$app_version = "indisponivel"
if (Test-Path $version_path) {
    try {
        $ver_obj = ([System.IO.File]::ReadAllText($version_path, [System.Text.Encoding]::UTF8)) | ConvertFrom-Json
        if (-not [string]::IsNullOrWhiteSpace($ver_obj.version)) { $app_version = [string]$ver_obj.version }
    } catch {}
}

$Window.Add_SourceInitialized({
    $hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($Window)).Handle
    $dark = 1
    [void][NativeWin]::DwmSetWindowAttribute($hwnd, 20, [ref]$dark, 4)
})

function Get-DefaultLanguage {
    if (Test-Path $SettingsPath) {
        try {
            $cfg = ([System.IO.File]::ReadAllText($SettingsPath, [System.Text.Encoding]::UTF8)) | ConvertFrom-Json
            if ($cfg.language -in @("pt-BR", "en", "es")) { return $cfg.language }
        } catch {}
    }
    $iso = [System.Globalization.CultureInfo]::CurrentUICulture.TwoLetterISOLanguageName
    if ($iso -eq "pt") { return "pt-BR" }
    if ($iso -eq "es") { return "es" }
    return "en"
}

$Script:State = @{
    Language      = Get-DefaultLanguage
    Accounts      = @()
    SelectedAccId = ""
    PagesTarget   = ""
    WorkerTarget  = ""
    PagesCount    = 0
    WorkersCount  = 0
    ConnStatus    = "checking"
    ConnEmail     = ""
    LastDeploy    = $null
    IsBusy        = $false
    BusyKey       = ""
    BusyExtra     = ""
    SyncCombo     = $false
    ActiveTab     = "home"
}
$Script:T = $I18nAll.($Script:State.Language)

function new_pick_node([string]$caminho, [string]$rotulo) {
    $no = New-Object System.Windows.Controls.TreeViewItem
    $no.Header = $rotulo
    $no.Tag    = $caminho
    [void]$no.Items.Add((New-Object System.Windows.Controls.TreeViewItem))
    return $no
}

function load_pick_list([string]$pasta) {
    $Script:pick_current = $pasta
    $itens = New-Object System.Collections.Generic.List[object]
    try {
        foreach ($d in (Get-ChildItem -LiteralPath $pasta -Directory -ErrorAction Stop | Sort-Object Name)) {
            $itens.Add([pscustomobject]@{ Glyph = $GLYPH_PICK_FOLDER; Name = $d.Name; Path = $d.FullName; IsDir = $true })
        }
        if ($Script:picker_mode -eq "file") {
            foreach ($f in (Get-ChildItem -LiteralPath $pasta -File -ErrorAction Stop | Sort-Object Name)) {
                if ($Script:picker_ext -contains $f.Extension.ToLower()) {
                    $itens.Add([pscustomobject]@{ Glyph = $GLYPH_PICK_FILE; Name = $f.Name; Path = $f.FullName; IsDir = $false })
                }
            }
        }
    } catch {}
    $Script:pick_ui.List.ItemsSource = $itens
    $Script:pick_ui.Path.Text = $pasta
}

function show_cf_picker {
    param(
        [ValidateSet("folder", "file")][string]$mode = "folder",
        [string[]]$extensions = @(),
        [string]$title = "",
        [string]$start_dir = ""
    )
    $Script:picker_mode     = $mode
    $Script:picker_ext      = @($extensions | ForEach-Object { $_.ToLower() })
    $Script:picker_selected = $null
    $Script:pick_ui         = @{}

    $Script:pick_ui.Win = [Windows.Markup.XamlReader]::Load(
        [System.Xml.XmlReader]::Create((New-Object System.IO.StringReader($PICKER_XAML)))
    )
    $win = $Script:pick_ui.Win
    $Script:pick_ui.Tree    = $win.FindName("PickTree")
    $Script:pick_ui.List    = $win.FindName("PickList")
    $Script:pick_ui.Path    = $win.FindName("PickPath")
    $Script:pick_ui.LblPath = $win.FindName("PickLblPath")
    $Script:pick_ui.NewBtn  = $win.FindName("PickNewBtn")
    $Script:pick_ui.OkBtn   = $win.FindName("PickOkBtn")
    $Script:pick_ui.Cancel  = $win.FindName("PickCancelBtn")

    $t = $Script:T
    $win.Owner = $Window
    $win.Title = $title
    $Script:pick_ui.LblPath.Text   = $t.picker_path
    $Script:pick_ui.OkBtn.Content  = $t.picker_ok
    $Script:pick_ui.Cancel.Content = $t.picker_cancel
    if ($mode -eq "folder") {
        $Script:pick_ui.NewBtn.Content = $t.picker_new
    } else {
        $Script:pick_ui.NewBtn.Visibility = "Collapsed"
    }

    $tree = $Script:pick_ui.Tree
    $raizes = New-Object System.Collections.Generic.List[object]
    foreach ($p in @([Environment]::GetFolderPath("Desktop"), [Environment]::GetFolderPath("MyDocuments"), (Join-Path $env:USERPROFILE "Downloads"))) {
        if (Test-Path -LiteralPath $p -PathType Container) {
            $raizes.Add(@{ Path = $p; Label = (Split-Path $p -Leaf) })
        }
    }
    foreach ($drv in [System.IO.DriveInfo]::GetDrives()) {
        if ($drv.IsReady) {
            $raizes.Add(@{ Path = $drv.RootDirectory.FullName; Label = "$($drv.Name) $($drv.VolumeLabel)".Trim() })
        }
    }
    foreach ($r in $raizes) { [void]$tree.Items.Add((new_pick_node $r.Path $r.Label)) }

    $tree.AddHandler([System.Windows.Controls.TreeViewItem]::ExpandedEvent, [System.Windows.RoutedEventHandler]({
        param($s, $e)
        $no = $e.OriginalSource
        if ($no -isnot [System.Windows.Controls.TreeViewItem]) { return }
        if ($no.Items.Count -eq 1 -and $null -eq $no.Items[0].Tag) {
            $no.Items.Clear()
            try {
                foreach ($d in (Get-ChildItem -LiteralPath ([string]$no.Tag) -Directory -ErrorAction Stop | Sort-Object Name)) {
                    [void]$no.Items.Add((new_pick_node $d.FullName $d.Name))
                }
            } catch {}
        }
    }))
    $tree.Add_SelectedItemChanged({
        param($s, $e)
        $no = $e.NewValue
        if ($no -is [System.Windows.Controls.TreeViewItem] -and $null -ne $no.Tag) {
            load_pick_list ([string]$no.Tag)
        }
    })

    $Script:pick_accept = {
        $caminho = $Script:pick_ui.Path.Text.Trim().Trim('"')
        if ($Script:picker_mode -eq "folder") {
            if (Test-Path -LiteralPath $caminho -PathType Container) {
                $Script:picker_selected = $caminho
                $Script:pick_ui.Win.Close()
            }
        } elseif ((Test-Path -LiteralPath $caminho -PathType Leaf) -and ($Script:picker_ext -contains [IO.Path]::GetExtension($caminho).ToLower())) {
            $Script:picker_selected = $caminho
            $Script:pick_ui.Win.Close()
        }
    }

    $Script:pick_ui.List.Add_SelectionChanged({
        $sel = $Script:pick_ui.List.SelectedItem
        if ($null -eq $sel) { return }
        if ($Script:picker_mode -eq "folder") {
            if ($sel.IsDir) { $Script:pick_ui.Path.Text = $sel.Path }
        } elseif (-not $sel.IsDir) {
            $Script:pick_ui.Path.Text = $sel.Path
        }
    })
    $Script:pick_ui.List.Add_MouseDoubleClick({
        $sel = $Script:pick_ui.List.SelectedItem
        if ($null -eq $sel) { return }
        if ($sel.IsDir) { load_pick_list $sel.Path } else { & $Script:pick_accept }
    })

    $Script:pick_ui.Path.Add_KeyDown({
        param($s, $e)
        if ($e.Key -eq [System.Windows.Input.Key]::Return) {
            $caminho = $s.Text.Trim().Trim('"')
            if (Test-Path -LiteralPath $caminho -PathType Container) { load_pick_list $caminho }
            else { & $Script:pick_accept }
        }
    })
    $win.Add_KeyDown({
        param($s, $e)
        if ($e.Key -eq [System.Windows.Input.Key]::Escape) { $Script:pick_ui.Win.Close() }
    })

    $Script:pick_ui.OkBtn.Add_Click({ & $Script:pick_accept })
    $Script:pick_ui.Cancel.Add_Click({ $Script:pick_ui.Win.Close() })
    $Script:pick_ui.NewBtn.Add_Click({
        $base = $Script:pick_current
        if ([string]::IsNullOrWhiteSpace($base)) { return }
        $nome = $Script:T.picker_new_name
        $novo = Join-Path $base $nome
        $n = 2
        while (Test-Path -LiteralPath $novo) { $novo = Join-Path $base "$nome ($n)"; $n++ }
        try {
            New-Item -ItemType Directory -LiteralPath $novo -ErrorAction Stop | Out-Null
            load_pick_list $base
            $Script:pick_ui.List.SelectedItem = @($Script:pick_ui.List.Items | Where-Object { $_.Path -eq $novo })[0]
        } catch {}
    })

    $inicio = [Environment]::GetFolderPath("Desktop")
    if (-not [string]::IsNullOrWhiteSpace($start_dir)) {
        if (Test-Path -LiteralPath $start_dir -PathType Container) { $inicio = $start_dir }
        elseif (Test-Path -LiteralPath $start_dir -PathType Leaf) { $inicio = Split-Path -Parent $start_dir }
    }
    load_pick_list $inicio

    [void]$win.ShowDialog()
    return $Script:picker_selected
}

function Get-Ctrl($name) { return $Window.FindName($name) }

$SidebarLogoImg      = Get-Ctrl "SidebarLogoImg"
$SidebarLogoFallback = Get-Ctrl "SidebarLogoFallback"
$txt_brand_name      = Get-Ctrl "TxtBrandName"

$resolved_title = if (-not [string]::IsNullOrWhiteSpace($AppTitle)) { $AppTitle } else { "CF Deployer" }
$Window.Title = $resolved_title
if ($null -ne $txt_brand_name) { $txt_brand_name.Text = $resolved_title }

if ([string]::IsNullOrWhiteSpace($ExePath) -or -not (Test-Path $ExePath)) {
    $found_exe = Get-ChildItem -Path $RootDir -Filter "*.exe" -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($null -ne $found_exe) { $ExePath = $found_exe.FullName }
}

if (Test-Path $LogoPath) {
    try {
        $bmpImg = New-Object System.Windows.Media.Imaging.BitmapImage
        $bmpImg.BeginInit()
        $bmpImg.UriSource = New-Object System.Uri($LogoPath, [System.UriKind]::Absolute)
        $bmpImg.CacheOption = [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad
        $bmpImg.EndInit()
        $bmpImg.Freeze()
        $Window.Icon = $bmpImg
        if ($null -ne $SidebarLogoImg) {
            $SidebarLogoImg.Source = $bmpImg
            if ($null -ne $SidebarLogoFallback) { $SidebarLogoFallback.Visibility = "Collapsed" }
        }
    } catch {}
}

$BtnNavHome          = Get-Ctrl "BtnNavHome"
$BtnNavPages         = Get-Ctrl "BtnNavPages"
$BtnNavWorker        = Get-Ctrl "BtnNavWorker"
$BtnNavAbout         = Get-Ctrl "BtnNavAbout"
$ViewHome            = Get-Ctrl "ViewHome"
$ViewPages           = Get-Ctrl "ViewPages"
$ViewWorker          = Get-Ctrl "ViewWorker"
$ViewAbout           = Get-Ctrl "ViewAbout"

$TxtAppTagline       = Get-Ctrl "TxtAppTagline"
$TxtNavSectionPanel  = Get-Ctrl "TxtNavSectionPanel"
$TxtNavSectionDeploy = Get-Ctrl "TxtNavSectionDeploy"
$TxtAboutBtnTitle    = Get-Ctrl "TxtAboutBtnTitle"
$TxtAboutBtnVersion  = Get-Ctrl "TxtAboutBtnVersion"

$SidebarStatusDot    = Get-Ctrl "SidebarStatusDot"
$SidebarAccountStatus= Get-Ctrl "SidebarAccountStatus"
$SidebarAccountEmail = Get-Ctrl "SidebarAccountEmail"

$TxtHomeTitle        = Get-Ctrl "TxtHomeTitle"
$HeroBadgeIcon       = Get-Ctrl "HeroBadgeIcon"
$HeroBadgeText       = Get-Ctrl "HeroBadgeText"
$HeroTitle           = Get-Ctrl "HeroTitle"
$HeroSubtitle        = Get-Ctrl "HeroSubtitle"
$HeroAccountCount    = Get-Ctrl "HeroAccountCount"
$TxtHeroAccountsLabel= Get-Ctrl "TxtHeroAccountsLabel"

$BtnHomeRefresh      = Get-Ctrl "BtnHomeRefresh"
$BtnHomeSwitch       = Get-Ctrl "BtnHomeSwitch"
$BtnHomeLogout       = Get-Ctrl "BtnHomeLogout"
$TxtHomeSectionAccount = Get-Ctrl "TxtHomeSectionAccount"
$TxtCardActiveAccount= Get-Ctrl "TxtCardActiveAccount"
$TxtCardPagesTitle   = Get-Ctrl "TxtCardPagesTitle"
$TxtCardPagesDesc    = Get-Ctrl "TxtCardPagesDesc"
$BtnCardGoPages      = Get-Ctrl "BtnCardGoPages"
$TxtCardWorkersTitle = Get-Ctrl "TxtCardWorkersTitle"
$TxtCardWorkersDesc  = Get-Ctrl "TxtCardWorkersDesc"
$BtnCardGoWorker     = Get-Ctrl "BtnCardGoWorker"
$TxtLastActivitySection = Get-Ctrl "TxtLastActivitySection"

$HomeAccountCombo    = Get-Ctrl "HomeAccountCombo"
$CardAccountId       = Get-Ctrl "CardAccountId"
$CardPagesCount      = Get-Ctrl "CardPagesCount"
$CardWorkersCount    = Get-Ctrl "CardWorkersCount"
$LastDeployTitle     = Get-Ctrl "LastDeployTitle"
$LastDeploySub       = Get-Ctrl "LastDeploySub"
$LastDeployBadge     = Get-Ctrl "LastDeployBadge"

$TxtPagesTitle       = Get-Ctrl "TxtPagesTitle"
$TxtPagesSubtitle    = Get-Ctrl "TxtPagesSubtitle"
$PagesDropZone       = Get-Ctrl "PagesDropZone"
$TxtPagesDropTitle   = Get-Ctrl "TxtPagesDropTitle"
$PagesSelectedPath   = Get-Ctrl "PagesSelectedPath"
$BtnPagesPickFolder  = Get-Ctrl "BtnPagesPickFolder"
$BtnPagesPickZip     = Get-Ctrl "BtnPagesPickZip"
$TxtPagesAccLabel    = Get-Ctrl "TxtPagesAccLabel"
$PagesAccountCombo   = Get-Ctrl "PagesAccountCombo"
$TxtPagesProjLabel   = Get-Ctrl "TxtPagesProjLabel"
$PagesProjectCombo   = Get-Ctrl "PagesProjectCombo"
$TxtPagesManualLabel = Get-Ctrl "TxtPagesManualLabel"
$PagesManualProject  = Get-Ctrl "PagesManualProject"
$BtnDeployPages      = Get-Ctrl "BtnDeployPages"

$TxtWorkerTitle      = Get-Ctrl "TxtWorkerTitle"
$TxtWorkerSubtitle   = Get-Ctrl "TxtWorkerSubtitle"
$WorkerDropZone      = Get-Ctrl "WorkerDropZone"
$TxtWorkerDropTitle  = Get-Ctrl "TxtWorkerDropTitle"
$WorkerSelectedPath  = Get-Ctrl "WorkerSelectedPath"
$BtnWorkerPickFile   = Get-Ctrl "BtnWorkerPickFile"
$TxtWorkerAccLabel   = Get-Ctrl "TxtWorkerAccLabel"
$WorkerAccountCombo  = Get-Ctrl "WorkerAccountCombo"
$TxtWorkerSelectLabel= Get-Ctrl "TxtWorkerSelectLabel"
$WorkerScriptCombo   = Get-Ctrl "WorkerScriptCombo"
$TxtWorkerManualLabel= Get-Ctrl "TxtWorkerManualLabel"
$WorkerManualName    = Get-Ctrl "WorkerManualName"
$TxtWorkerBindingNote= Get-Ctrl "TxtWorkerBindingNote"
$BtnDeployWorker     = Get-Ctrl "BtnDeployWorker"

$TxtAboutTitle       = Get-Ctrl "TxtAboutTitle"
$TxtAboutSubtitle    = Get-Ctrl "TxtAboutSubtitle"
$TxtAboutVerLabel    = Get-Ctrl "TxtAboutVerLabel"
$txt_about_ver_value = Get-Ctrl "TxtAboutVerValue"
$TxtAboutEngineLabel = Get-Ctrl "TxtAboutEngineLabel"
$TxtAboutFolderLabel = Get-Ctrl "TxtAboutFolderLabel"
$TxtAboutFolderVal   = Get-Ctrl "TxtAboutFolderVal"
$TxtLangTitle        = Get-Ctrl "TxtLangTitle"
$TxtLangDesc         = Get-Ctrl "TxtLangDesc"
$BtnLangPt           = Get-Ctrl "BtnLangPt"
$BtnLangEn           = Get-Ctrl "BtnLangEn"
$BtnLangEs           = Get-Ctrl "BtnLangEs"
$TxtLinksTitle       = Get-Ctrl "TxtLinksTitle"
$btn_open_github            = Get-Ctrl "BtnOpenGitHub"
$txt_open_github_title      = Get-Ctrl "TxtOpenGitHubTitle"
$txt_open_github_desc       = Get-Ctrl "TxtOpenGitHubDesc"
$BtnOpenCfDash       = Get-Ctrl "BtnOpenCfDash"
$TxtOpenCfDashTitle  = Get-Ctrl "TxtOpenCfDashTitle"
$TxtOpenCfDashDesc   = Get-Ctrl "TxtOpenCfDashDesc"
$BtnOpenAppDir       = Get-Ctrl "BtnOpenAppDir"
$TxtOpenAppDirTitle  = Get-Ctrl "TxtOpenAppDirTitle"
$TxtOpenAppDirDesc   = Get-Ctrl "TxtOpenAppDirDesc"
$txt_win_integ_title        = Get-Ctrl "TxtWinIntegTitle"
$btn_shortcut_desktop       = Get-Ctrl "BtnShortcutDesktop"
$txt_shortcut_desktop_title = Get-Ctrl "TxtShortcutDesktopTitle"
$txt_shortcut_desktop_desc  = Get-Ctrl "TxtShortcutDesktopDesc"
$btn_shortcut_start         = Get-Ctrl "BtnShortcutStart"
$txt_shortcut_start_title   = Get-Ctrl "TxtShortcutStartTitle"
$txt_shortcut_start_desc    = Get-Ctrl "TxtShortcutStartDesc"

$TxtConsoleTitle     = Get-Ctrl "TxtConsoleTitle"
$LogBox              = Get-Ctrl "LogBox"
$BtnClearLog         = Get-Ctrl "BtnClearLog"
$StatusBusyLabel     = Get-Ctrl "StatusBusyLabel"

$LogPanel             = Get-Ctrl "LogPanel"
$BtnLogMinimize       = Get-Ctrl "BtnLogMinimize"
$BtnLogClose          = Get-Ctrl "BtnLogClose"
$PagesExistingPanel   = Get-Ctrl "PagesExistingPanel"
$PagesNewPanel        = Get-Ctrl "PagesNewPanel"
$PagesModeExisting    = Get-Ctrl "PagesModeExisting"
$PagesModeNew         = Get-Ctrl "PagesModeNew"
$PagesNameStatus      = Get-Ctrl "PagesNameStatus"
$WorkerExistingPanel  = Get-Ctrl "WorkerExistingPanel"
$WorkerNewPanel       = Get-Ctrl "WorkerNewPanel"
$WorkerModeExisting   = Get-Ctrl "WorkerModeExisting"
$WorkerModeNew        = Get-Ctrl "WorkerModeNew"
$WorkerNameStatus     = Get-Ctrl "WorkerNameStatus"
$TxtAboutFolderVal.Text = $RootDir

function Write-Log([string]$text) {
    $bc = [Windows.Media.BrushConverter]::new()
    $para = New-Object System.Windows.Documents.Paragraph
    $run  = New-Object System.Windows.Documents.Run($text)
    if ($text -match $LOG_SUCCESS_REGEX) {
        $run.Foreground = $bc.ConvertFromString("#4ADE80")
        $run.FontWeight = "Bold"
    }
    $para.Inlines.Add($run)
    $LogBox.Document.Blocks.Add($para)
    $LogBox.ScrollToEnd()
}

function Update-ConnectionText {
    $t = $Script:T
    $green  = [Windows.Media.BrushConverter]::new().ConvertFromString("#4ADE80")
    $red    = [Windows.Media.BrushConverter]::new().ConvertFromString("#F87171")
    $orange = [Windows.Media.BrushConverter]::new().ConvertFromString("#F38020")

    switch ($Script:State.ConnStatus) {
        "connected" {
            $HeroBadgeIcon.Foreground  = $green
            $HeroBadgeText.Text        = $t.hero_badge_connected
            $HeroTitle.Text            = $Script:State.ConnEmail
            $HeroSubtitle.Text         = $t.hero_sub_connected
            $SidebarStatusDot.Fill     = $green
            $SidebarAccountStatus.Text = $t.status_connected
            $SidebarAccountEmail.Text  = $Script:State.ConnEmail
        }
        "disconnected" {
            $HeroBadgeIcon.Foreground  = $red
            $HeroBadgeText.Text        = $t.hero_badge_disconnected
            $HeroTitle.Text            = $t.hero_title_disconnected
            $HeroSubtitle.Text         = $t.hero_sub_disconnected
            $SidebarStatusDot.Fill     = $red
            $SidebarAccountStatus.Text = $t.status_disconnected
            $SidebarAccountEmail.Text  = $t.status_click_connect
        }
        "error" {
            $HeroBadgeIcon.Foreground  = $red
            $HeroBadgeText.Text        = $t.hero_badge_disconnected
            $HeroTitle.Text            = $t.hero_title_error
            $HeroSubtitle.Text         = $t.hero_sub_error
            $SidebarStatusDot.Fill     = $red
            $SidebarAccountStatus.Text = $t.status_disconnected
            $SidebarAccountEmail.Text  = $t.status_click_connect
        }
        default {
            $HeroBadgeIcon.Foreground  = $orange
            $HeroBadgeText.Text        = $t.hero_badge_checking
            $HeroTitle.Text            = $t.hero_title_checking
            $HeroSubtitle.Text         = $t.hero_sub_checking
            $SidebarStatusDot.Fill     = $orange
            $SidebarAccountStatus.Text = $t.status_checking
            $SidebarAccountEmail.Text  = $t.status_wait
        }
    }

    $CardPagesCount.Text   = "$($Script:State.PagesCount) $($t.unit_projects)"
    $CardWorkersCount.Text = "$($Script:State.WorkersCount) $($t.unit_workers)"

    if ($null -eq $Script:State.LastDeploy) {
        $LastDeployTitle.Text = $t.last_none_title
        $LastDeploySub.Text   = $t.last_none_sub
        $LastDeployBadge.Text = $t.last_waiting
    } else {
        $ld = $Script:State.LastDeploy
        $LastDeployTitle.Text = "$($ld.Type): $($ld.Name)"
        $LastDeploySub.Text   = "$($t.last_updated_at) $($ld.Time)"
        $LastDeployBadge.Text = if ($ld.Ok) { $t.badge_success } else { $t.badge_failed }
    }
}

function Set-AppLanguage([string]$lang, [bool]$save = $false) {
    if (-not ($lang -in @("pt-BR", "en", "es"))) { $lang = "pt-BR" }
    $Script:State.Language = $lang
    $Script:T = $I18nAll.$lang
    $t = $Script:T

    if ($save) {
        try {
            $json = @{ language = $lang } | ConvertTo-Json
            [System.IO.File]::WriteAllText($SettingsPath, $json, [System.Text.Encoding]::UTF8)
        } catch {}
    }

    $TxtAppTagline.Text          = $t.app_tagline
    $TxtNavSectionPanel.Text     = $t.nav_panel
    $BtnNavHome.Content          = $t.nav_home
    $TxtNavSectionDeploy.Text    = $t.nav_deploy
    $BtnNavPages.Content         = $t.nav_pages
    $BtnNavWorker.Content        = $t.nav_worker
    $TxtAboutBtnTitle.Text       = $t.about_btn_title
    $TxtAboutBtnVersion.Text     = "$($t.about_ver_label) $app_version"

    $TxtHomeTitle.Text           = $t.home_title
    $TxtHeroAccountsLabel.Text   = $t.hero_accounts_label
    $BtnHomeRefresh.Content      = $t.btn_refresh
    $BtnHomeSwitch.Content       = $t.btn_switch
    $BtnHomeLogout.Content       = $t.btn_logout
    $TxtHomeSectionAccount.Text  = $t.home_section_account
    $TxtCardActiveAccount.Text   = $t.card_active_acc
    $TxtCardPagesTitle.Text      = $t.card_pages_title
    $TxtCardPagesDesc.Text       = $t.card_pages_desc
    $BtnCardGoPages.Content      = $t.btn_go_pages
    $TxtCardWorkersTitle.Text    = $t.card_workers_title
    $TxtCardWorkersDesc.Text     = $t.card_workers_desc
    $BtnCardGoWorker.Content     = $t.btn_go_worker
    $TxtLastActivitySection.Text = $t.last_section

    $TxtPagesTitle.Text          = $t.pages_title
    $TxtPagesSubtitle.Text       = $t.pages_sub
    $TxtPagesDropTitle.Text      = $t.pages_drop_title
    if (-not $Script:State.PagesTarget) { $PagesSelectedPath.Text = $t.pages_none_selected }
    $BtnPagesPickFolder.Content  = $t.btn_pick_folder
    $BtnPagesPickZip.Content     = $t.btn_pick_zip
    $TxtPagesAccLabel.Text       = $t.lbl_cf_account
    $TxtPagesProjLabel.Text      = $t.lbl_existing_project
    $TxtPagesManualLabel.Text    = $t.lbl_name_new

    $TxtWorkerTitle.Text         = $t.worker_title
    $TxtWorkerSubtitle.Text      = $t.worker_sub
    $TxtWorkerDropTitle.Text     = $t.worker_drop_title
    if (-not $Script:State.WorkerTarget) { $WorkerSelectedPath.Text = $t.worker_none_selected }
    $BtnWorkerPickFile.Content   = $t.btn_pick_file
    $TxtWorkerAccLabel.Text      = $t.lbl_cf_account
    $TxtWorkerSelectLabel.Text   = $t.lbl_existing_worker
    $TxtWorkerManualLabel.Text   = $t.lbl_name_new_worker
    $TxtWorkerBindingNote.Text   = $t.worker_binding_note

    $TxtAboutTitle.Text          = $t.about_title
    $TxtAboutSubtitle.Text       = $t.about_sub
    $TxtAboutVerLabel.Text       = $t.about_ver_label
    if ($null -ne $txt_about_ver_value) { $txt_about_ver_value.Text = "$app_version ($($t.about_license))" }
    $TxtAboutEngineLabel.Text    = $t.about_engine_label
    $TxtAboutFolderLabel.Text    = $t.about_folder_label
    $TxtLangTitle.Text           = $t.lang_title
    $TxtLangDesc.Text            = $t.lang_desc
    $TxtLinksTitle.Text          = $t.links_title
    $txt_open_github_title.Text  = $t.link_github_title
    $txt_open_github_desc.Text   = $t.link_github_desc
    $TxtOpenCfDashTitle.Text     = $t.link_dash_title
    $TxtOpenCfDashDesc.Text      = $t.link_dash_desc
    $TxtOpenAppDirTitle.Text     = $t.link_folder_title
    $TxtOpenAppDirDesc.Text      = $t.link_folder_desc
    $txt_win_integ_title.Text        = $t.win_integ_title
    $txt_shortcut_desktop_title.Text = $t.shortcut_desktop_title
    $txt_shortcut_desktop_desc.Text  = $t.shortcut_desktop_desc
    $txt_shortcut_start_title.Text   = $t.shortcut_start_title
    $txt_shortcut_start_desc.Text    = $t.shortcut_start_desc

    $TxtConsoleTitle.Text        = $t.console_title
    $BtnClearLog.Content         = $t.btn_clear

    if ($Script:State.IsBusy -and $Script:State.BusyKey) {
        $msg = $t.($Script:State.BusyKey)
        if ($Script:State.BusyExtra) { $msg = "$msg ($($Script:State.BusyExtra))" }
        $StatusBusyLabel.Text = $msg
    }

    $bc = [Windows.Media.BrushConverter]::new()
    $langMap = @{ "pt-BR" = $BtnLangPt; "en" = $BtnLangEn; "es" = $BtnLangEs }
    foreach ($k in $langMap.Keys) {
        $b = $langMap[$k]
        if ($k -eq $lang) {
            $b.Background  = $bc.ConvertFromString("#2C1B0E")
            $b.BorderBrush = $bc.ConvertFromString("#F38020")
            $b.Foreground  = $bc.ConvertFromString("#FFFFFF")
        } else {
            $b.Background  = $bc.ConvertFromString("#14161A")
            $b.BorderBrush = $bc.ConvertFromString("#2A2E36")
            $b.Foreground  = $bc.ConvertFromString("#B4B8C0")
        }
    }

    update_deploy_ui
    Update-ConnectionText
}

function Set-NavActive([string]$tab) {
    $Script:State.ActiveTab = $tab
    $ViewHome.Visibility   = if ($tab -eq "home")   { "Visible" } else { "Collapsed" }
    $ViewPages.Visibility  = if ($tab -eq "pages")  { "Visible" } else { "Collapsed" }
    $ViewWorker.Visibility = if ($tab -eq "worker") { "Visible" } else { "Collapsed" }
    $ViewAbout.Visibility  = if ($tab -eq "about")  { "Visible" } else { "Collapsed" }

    $bc = [Windows.Media.BrushConverter]::new()
    $buttons = @{ home = $BtnNavHome; pages = $BtnNavPages; worker = $BtnNavWorker; about = $BtnNavAbout }
    foreach ($k in $buttons.Keys) {
        $btn = $buttons[$k]
        if ($k -eq $tab) {
            $btn.Background  = $bc.ConvertFromString("#2C1B0E")
            $btn.BorderBrush = $bc.ConvertFromString("#6E3B19")
            if ($k -ne "about") { $btn.Foreground = $bc.ConvertFromString("#FF953E") }
        } else {
            $btn.Background  = [Windows.Media.Brushes]::Transparent
            $btn.BorderBrush = [Windows.Media.Brushes]::Transparent
            if ($k -ne "about") { $btn.Foreground = $bc.ConvertFromString("#9CA1AB") }
        }
    }
}

function Set-Busy([bool]$busy, [string]$busyKey = "", [string]$extra = "") {
    $Script:State.IsBusy    = $busy
    $Script:State.BusyKey   = $busyKey
    $Script:State.BusyExtra = $extra
    if ($busy -and $busyKey) {
        $txt = $Script:T.$busyKey
        if ($extra) { $txt = "$txt ($extra)" }
        $StatusBusyLabel.Text = $txt
    } else {
        $StatusBusyLabel.Text = ""
    }
    $BtnHomeRefresh.IsEnabled = -not $busy
    $BtnHomeSwitch.IsEnabled  = -not $busy
    $BtnHomeLogout.IsEnabled  = -not $busy
    update_deploy_ui
}

# Modo de publicacao (existente ou novo) por tipo de deploy
$Script:modo_deploy = @{ pages = "existente"; worker = "existente" }

function check_project_name([string]$nome, $combo, [string]$modo, [string]$tipo) {
    $t = $Script:T
    $bc = [Windows.Media.BrushConverter]::new()
    $res = @{ valid = $false; message = ""; color = $bc.ConvertFromString("#9CA1AB") }

    if ([string]::IsNullOrWhiteSpace($nome)) {
        $res.message = if ($modo -eq "novo") { $t.name_empty } else { $t.name_select }
        return $res
    }
    if ($modo -ne "novo") {
        $res.valid = $true
        return $res
    }
    if ($nome -cnotmatch '^[a-z0-9]([a-z0-9-]{0,56}[a-z0-9])?$') {
        $sugestao = $nome.ToLower() -replace '[\s_]+', '-' -replace '[^a-z0-9-]', ''
        $res.message = "$($t.name_invalid) $sugestao"
        $res.color = $bc.ConvertFromString("#F87171")
        return $res
    }
    $existe = $false
    foreach ($item in $combo.Items) {
        if ([string]$item -eq $nome) { $existe = $true; break }
    }
    if ($existe) {
        $res.message = if ($tipo -eq "pages") { $t.name_exists_pages } else { $t.name_exists_worker }
        $res.color = $bc.ConvertFromString("#F87171")
        return $res
    }
    $res.valid = $true
    $res.message = $t.name_ok
    $res.color = $bc.ConvertFromString("#4ADE80")
    return $res
}

function update_deploy_ui {
    $t  = $Script:T
    $bc = [Windows.Media.BrushConverter]::new()
    $cor_modo_ativo_fundo   = $bc.ConvertFromString("#F38020")
    $cor_modo_ativo_texto   = $bc.ConvertFromString("#140D08")
    $cor_modo_ativo_borda   = $bc.ConvertFromString("#F38020")
    $cor_modo_inativo_fundo = $bc.ConvertFromString("#14161A")
    $cor_modo_inativo_texto = $bc.ConvertFromString("#9CA1AB")
    $cor_modo_inativo_borda = $bc.ConvertFromString("#2A2E36")
    $cor_publicar       = $bc.ConvertFromString("#F38020")
    $cor_texto_publicar = $bc.ConvertFromString("#140D08")
    $cor_desativado_bg  = $bc.ConvertFromString("#1B1D22")
    $cor_desativado_fg  = $bc.ConvertFromString("#4B5160")

    $configs = @(
        @{ tipo = "pages"; target = $Script:State.PagesTarget; combo = $PagesProjectCombo; manual = $PagesManualProject; status = $PagesNameStatus; painel_ex = $PagesExistingPanel; painel_new = $PagesNewPanel; btn_ex = $PagesModeExisting; btn_new = $PagesModeNew; label = $TxtPagesProjLabel; label_manual = $TxtPagesManualLabel; publish = $BtnDeployPages; tip_pub = $t.tip_pub_pages; lbl_ex = $t.lbl_existing_project; lbl_new = $t.lbl_new_project },
        @{ tipo = "worker"; target = $Script:State.WorkerTarget; combo = $WorkerScriptCombo; manual = $WorkerManualName; status = $WorkerNameStatus; painel_ex = $WorkerExistingPanel; painel_new = $WorkerNewPanel; btn_ex = $WorkerModeExisting; btn_new = $WorkerModeNew; label = $TxtWorkerSelectLabel; label_manual = $TxtWorkerManualLabel; publish = $BtnDeployWorker; tip_pub = $t.tip_pub_worker; lbl_ex = $t.lbl_existing_worker; lbl_new = $t.lbl_new_worker }
    )

    foreach ($c in $configs) {
        $modo = $Script:modo_deploy[$c.tipo]
        $ativo_existente = ($modo -eq "existente")

        $c.painel_ex.Visibility  = if ($ativo_existente) { "Visible" } else { "Collapsed" }
        $c.painel_new.Visibility = if ($ativo_existente) { "Collapsed" } else { "Visible" }

        if ($ativo_existente) {
            $c.btn_ex.Background   = $cor_modo_ativo_fundo
            $c.btn_ex.Foreground   = $cor_modo_ativo_texto
            $c.btn_ex.BorderBrush  = $cor_modo_ativo_borda
            $c.btn_new.Background  = $cor_modo_inativo_fundo
            $c.btn_new.Foreground  = $cor_modo_inativo_texto
            $c.btn_new.BorderBrush = $cor_modo_inativo_borda
        } else {
            $c.btn_ex.Background   = $cor_modo_inativo_fundo
            $c.btn_ex.Foreground   = $cor_modo_inativo_texto
            $c.btn_ex.BorderBrush  = $cor_modo_inativo_borda
            $c.btn_new.Background  = $cor_modo_ativo_fundo
            $c.btn_new.Foreground  = $cor_modo_ativo_texto
            $c.btn_new.BorderBrush = $cor_modo_ativo_borda
        }
        $c.btn_ex.ToolTip  = $t.tip_mode_existing
        $c.btn_new.ToolTip = $t.tip_mode_new

        $c.label.Text        = if ($ativo_existente) { $c.lbl_ex } else { $c.lbl_new }
        $c.label_manual.Text = ""

        $nome = ""
        if ($ativo_existente) {
            if ($null -ne $c.combo.SelectedItem) { $nome = [string]$c.combo.SelectedItem }
        } else {
            $nome = $c.manual.Text.Trim()
        }
        $check = check_project_name $nome $c.combo $modo $c.tipo
        $c.status.Text       = $check.message
        $c.status.Foreground = $check.color

        $tem_arquivo = -not [string]::IsNullOrWhiteSpace($c.target)
        $pode = (-not $Script:State.IsBusy) -and $tem_arquivo -and $check.valid
        $c.publish.IsEnabled  = $pode
        $c.publish.Background = if ($pode) { $cor_publicar } else { $cor_desativado_bg }
        $c.publish.Foreground = if ($pode) { $cor_texto_publicar } else { $cor_desativado_fg }
        $c.publish.ToolTip    = $c.tip_pub
    }
}

function set_deploy_mode([string]$tipo, [string]$modo) {
    if ($modo -notin @("existente", "novo")) { return }
    $Script:modo_deploy[$tipo] = $modo
    update_deploy_ui
}

function show_log_panel {
    $LogPanel.Visibility = "Visible"
    $LogBox.Visibility = "Visible"
    $BtnLogMinimize.Content = $GLYPH_LOG_DOWN
}

$Script:LogQueue   = [System.Collections.Concurrent.ConcurrentQueue[string]]::new()
$Script:ActiveTask = $null
$Script:Timer      = New-Object System.Windows.Threading.DispatcherTimer
$Script:Timer.Interval = [TimeSpan]::FromMilliseconds(100)

$Script:Timer.Add_Tick({
    $line = $null
    while ($Script:LogQueue.TryDequeue([ref]$line)) {
        if ($line.StartsWith("JSON_RESULT:")) {
            $Script:ActiveTask.JsonResult = $line.Substring(12)
        } else {
            Write-Log $line
        }
    }

    if ($null -ne $Script:ActiveTask -and $Script:ActiveTask.Handle.IsCompleted) {
        $Script:Timer.Stop()
        $exitCode = 1
        try {
            $res = $Script:ActiveTask.Ps.EndInvoke($Script:ActiveTask.Handle)
            if ($res.Count -gt 0) { $exitCode = [int]$res[-1] }
        } catch {
            Write-Log "Internal error: $($_.Exception.Message)"
        }
        $cb   = $Script:ActiveTask.OnCompleted
        $json = $Script:ActiveTask.JsonResult
        $Script:ActiveTask.Ps.Dispose()
        $Script:ActiveTask = $null
        Set-Busy $false
        if ($null -ne $cb) { & $cb $exitCode $json }
    }
})

function Invoke-BridgeAsync {
    param(
        [string[]]$BridgeArgs,
        [string]$BusyKey,
        [string]$BusyExtra = "",
        [scriptblock]$OnCompleted
    )
    if ($Script:State.IsBusy) { return }
    Set-Busy $true $BusyKey $BusyExtra

    $quotedArgs = ($BridgeArgs | ForEach-Object { '"' + ($_ -replace '"', '\"') + '"' }) -join ' '
    $fullArgs   = "`"$BridgePath`" $quotedArgs"

    $ps = [PowerShell]::Create()
    [void]$ps.AddScript({
        param($NodeArgs, $WorkDir, $Queue)
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = "node"
        $psi.Arguments = $NodeArgs
        $psi.WorkingDirectory = $WorkDir
        $psi.UseShellExecute = $false
        $psi.CreateNoWindow = $true
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $true
        $psi.StandardOutputEncoding = [System.Text.Encoding]::UTF8
        $psi.StandardErrorEncoding  = [System.Text.Encoding]::UTF8

        $proc = [System.Diagnostics.Process]::Start($psi)
        $errTask = $proc.StandardError.ReadToEndAsync()
        while ($null -ne ($line = $proc.StandardOutput.ReadLine())) {
            $Queue.Enqueue($line)
        }
        $proc.WaitForExit()
        $errText = $errTask.GetAwaiter().GetResult()
        if (-not [string]::IsNullOrWhiteSpace($errText)) {
            foreach ($eLine in ($errText -split "`r?`n")) {
                if ($eLine -ne "") { $Queue.Enqueue($eLine) }
            }
        }
        return $proc.ExitCode
    }).AddArgument($fullArgs).AddArgument($RootDir).AddArgument($Script:LogQueue)

    $handle = $ps.BeginInvoke()
    $Script:ActiveTask = @{
        Ps          = $ps
        Handle      = $handle
        JsonResult  = $null
        OnCompleted = $OnCompleted
    }
    $Script:Timer.Start()
}

function Sync-AccountSelection([string]$accountId) {
    $Script:State.SyncCombo = $true
    $Script:State.SelectedAccId = $accountId
    $CardAccountId.Text = if ($accountId) { "ID: $accountId" } else { "ID: -" }

    foreach ($combo in @($HomeAccountCombo, $PagesAccountCombo, $WorkerAccountCombo)) {
        for ($i = 0; $i -lt $combo.Items.Count; $i++) {
            if ($combo.Items[$i].Tag -eq $accountId) {
                $combo.SelectedIndex = $i
                break
            }
        }
    }
    $Script:State.SyncCombo = $false
}

function Update-AccountResources([string]$accountId) {
    if (-not $accountId) { return }
    Invoke-BridgeAsync -BridgeArgs @("list", $accountId) -BusyKey "busy_loading" -OnCompleted {
        param($code, $json)
        if ($json) {
            $data = $json | ConvertFrom-Json
            $PagesProjectCombo.Items.Clear()
            foreach ($p in $data.pages) { [void]$PagesProjectCombo.Items.Add($p) }
            if ($PagesProjectCombo.Items.Count -gt 0) { $PagesProjectCombo.SelectedIndex = 0 }

            $WorkerScriptCombo.Items.Clear()
            foreach ($w in $data.workers) { [void]$WorkerScriptCombo.Items.Add($w) }
            if ($WorkerScriptCombo.Items.Count -gt 0) { $WorkerScriptCombo.SelectedIndex = 0 }

            $Script:State.PagesCount   = $data.pages.Count
            $Script:State.WorkersCount = $data.workers.Count
            Update-ConnectionText
        }
    }
}

function Update-CloudflareStatus {
    $Script:State.ConnStatus = "checking"
    Update-ConnectionText

    Invoke-BridgeAsync -BridgeArgs @("status") -BusyKey "busy_checking" -OnCompleted {
        param($code, $json)
        if (-not $json) {
            $Script:State.ConnStatus = "error"
            Update-ConnectionText
            return
        }

        $data = $json | ConvertFrom-Json
        $Script:State.Accounts = @($data.accounts)
        $HeroAccountCount.Text = "$($Script:State.Accounts.Count)"

        foreach ($combo in @($HomeAccountCombo, $PagesAccountCombo, $WorkerAccountCombo)) {
            $combo.Items.Clear()
            foreach ($acc in $Script:State.Accounts) {
                $item = New-Object System.Windows.Controls.ComboBoxItem
                $item.Content = $acc.name
                $item.Tag = $acc.id
                [void]$combo.Items.Add($item)
            }
        }

        if ($data.loggedIn -and $Script:State.Accounts.Count -gt 0) {
            $Script:State.ConnStatus = "connected"
            $Script:State.ConnEmail  = $data.email
            Update-ConnectionText

            $firstId = $Script:State.Accounts[0].id
            Sync-AccountSelection $firstId
            Update-AccountResources $firstId
        } else {
            $Script:State.ConnStatus   = "disconnected"
            $Script:State.ConnEmail    = ""
            $Script:State.PagesCount   = 0
            $Script:State.WorkersCount = 0
            $CardAccountId.Text        = "ID: -"
            Update-ConnectionText
        }
    }
}

# Navegacao
$BtnNavHome.Add_Click({ Set-NavActive "home" })
$BtnNavPages.Add_Click({ Set-NavActive "pages" })
$BtnNavWorker.Add_Click({ Set-NavActive "worker" })
$BtnNavAbout.Add_Click({ Set-NavActive "about" })
$BtnCardGoPages.Add_Click({ Set-NavActive "pages" })
$BtnCardGoWorker.Add_Click({ Set-NavActive "worker" })
$BtnClearLog.Add_Click({ $LogBox.Document.Blocks.Clear() })

# Troca de Idioma (Sobre)
$BtnLangPt.Add_Click({ Set-AppLanguage "pt-BR" $true })
$BtnLangEn.Add_Click({ Set-AppLanguage "en" $true })
$BtnLangEs.Add_Click({ Set-AppLanguage "es" $true })

function new_app_shortcut([string]$folder_path) {
    $shortcut_name = if (-not [string]::IsNullOrWhiteSpace($AppTitle)) { $AppTitle } else { "CF Deployer" }
    $safe_name = $shortcut_name -replace '[\\/:*?"<>|]', ''
    $lnk_path  = Join-Path $folder_path "$safe_name.lnk"

    $wsh_shell = New-Object -ComObject WScript.Shell
    $shortcut_obj = $wsh_shell.CreateShortcut($lnk_path)
    if (-not [string]::IsNullOrWhiteSpace($ExePath) -and (Test-Path $ExePath)) {
        $shortcut_obj.TargetPath   = $ExePath
        $shortcut_obj.IconLocation = "$ExePath,0"
    } else {
        $shortcut_obj.TargetPath   = "powershell.exe"
        $shortcut_obj.Arguments    = "-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File `"$RootDir\app.ps1`""
        $shortcut_obj.WindowStyle  = 7
    }
    $shortcut_obj.WorkingDirectory = $RootDir
    $shortcut_obj.Description      = $shortcut_name
    $shortcut_obj.Save()
    Write-Log "$($Script:T.msg_shortcut_ok): $lnk_path"
}

# Atalhos na tela Sobre
$btn_open_github.Add_Click({ Start-Process "https://github.com/otaviodario/cf-deployer" })
$BtnOpenCfDash.Add_Click({ Start-Process "https://dash.cloudflare.com" })
$BtnOpenAppDir.Add_Click({ Start-Process "explorer.exe" $RootDir })
$btn_shortcut_desktop.Add_Click({ new_app_shortcut ([Environment]::GetFolderPath("Desktop")) })
$btn_shortcut_start.Add_Click({ new_app_shortcut ([Environment]::GetFolderPath("Programs")) })

# Conta Cloudflare
$BtnHomeRefresh.Add_Click({ Update-CloudflareStatus })
$BtnHomeSwitch.Add_Click({
    Invoke-BridgeAsync -BridgeArgs @("login") -BusyKey "busy_login" -OnCompleted {
        param($code, $json)
        Update-CloudflareStatus
    }
})
$BtnHomeLogout.Add_Click({
    Invoke-BridgeAsync -BridgeArgs @("logout") -BusyKey "busy_logout" -OnCompleted {
        param($code, $json)
        Update-CloudflareStatus
    }
})

$onAccountChanged = {
    param($ctrl, $ev)
    if ($Script:State.SyncCombo -or $null -eq $ctrl.SelectedItem) { return }
    $id = [string]$ctrl.SelectedItem.Tag
    Sync-AccountSelection $id
    Update-AccountResources $id
}
$HomeAccountCombo.Add_SelectionChanged($onAccountChanged)
$PagesAccountCombo.Add_SelectionChanged($onAccountChanged)
$WorkerAccountCombo.Add_SelectionChanged($onAccountChanged)

# Drag & Drop e Seletores - PAGES
$PagesDropZone.Add_PreviewDragOver({
    param($ctrl, $ev)
    if ($ev.Data.GetDataPresent([Windows.DataFormats]::FileDrop)) {
        $ev.Effects = [Windows.DragDropEffects]::Copy
    } else {
        $ev.Effects = [Windows.DragDropEffects]::None
    }
    $ev.Handled = $true
})
$PagesDropZone.Add_Drop({
    param($ctrl, $ev)
    $files = $ev.Data.GetData([Windows.DataFormats]::FileDrop)
    if ($files -and $files.Count -gt 0) {
        $p = $files[0]
        if ((Test-Path $p -PathType Container) -or ([IO.Path]::GetExtension($p).ToLower() -eq ".zip")) {
            $Script:State.PagesTarget = $p
            $PagesSelectedPath.Text = $p
            update_deploy_ui
        } else {
            Write-Log $Script:T.msg_pages_invalid
        }
    }
})
$BtnPagesPickFolder.Add_Click({
    $sel = show_cf_picker -mode folder -title ($Script:T.btn_pick_folder -replace '^[^\p{L}]+', '') -start_dir $Script:State.PagesTarget
    if ($sel) {
        $Script:State.PagesTarget = $sel
        $PagesSelectedPath.Text = $sel
        update_deploy_ui
    }
})
$BtnPagesPickZip.Add_Click({
    $sel = show_cf_picker -mode file -extensions @(".zip") -title ($Script:T.btn_pick_zip -replace '^[^\p{L}]+', '') -start_dir $Script:State.PagesTarget
    if ($sel) {
        $Script:State.PagesTarget = $sel
        $PagesSelectedPath.Text = $sel
        update_deploy_ui
    }
})
$BtnDeployPages.Add_Click({
    $target = $Script:State.PagesTarget
    $accId  = $Script:State.SelectedAccId
    $modo   = $Script:modo_deploy["pages"]
    $proj   = ""
    if ($modo -eq "novo") {
        $proj = $PagesManualProject.Text.Trim().ToLower()
    } elseif ($null -ne $PagesProjectCombo.SelectedItem) {
        $proj = [string]$PagesProjectCombo.SelectedItem
    }
    $check = check_project_name $proj $PagesProjectCombo $modo "pages"
    show_log_panel
    if (-not $target -or -not $accId -or -not $check.valid) {
        if ($check.message) { Write-Log $check.message }
        Write-Log $Script:T.msg_pages_missing
        return
    }
    Invoke-BridgeAsync -BridgeArgs @("deploy-pages", $target, $proj, $accId, $modo) -BusyKey "busy_pages" -BusyExtra $proj -OnCompleted {
        param($code, $json)
        $Script:State.LastDeploy = @{
            Type = "Pages"
            Name = $proj
            Time = (Get-Date -Format "HH:mm:ss")
            Ok   = ($code -eq 0)
        }
        Update-ConnectionText
    }
})

# Drag & Drop e Seletores - WORKER
$WorkerDropZone.Add_PreviewDragOver({
    param($ctrl, $ev)
    if ($ev.Data.GetDataPresent([Windows.DataFormats]::FileDrop)) {
        $ev.Effects = [Windows.DragDropEffects]::Copy
    } else {
        $ev.Effects = [Windows.DragDropEffects]::None
    }
    $ev.Handled = $true
})
$WorkerDropZone.Add_Drop({
    param($ctrl, $ev)
    $files = $ev.Data.GetData([Windows.DataFormats]::FileDrop)
    if ($files -and $files.Count -gt 0) {
        $p = $files[0]
        $ext = [IO.Path]::GetExtension($p).ToLower()
        if ((Test-Path $p -PathType Leaf) -and ($ext -in @(".js", ".ts", ".txt"))) {
            $Script:State.WorkerTarget = $p
            $WorkerSelectedPath.Text = $p
            update_deploy_ui
        } else {
            Write-Log $Script:T.msg_worker_invalid
        }
    }
})
$BtnWorkerPickFile.Add_Click({
    $sel = show_cf_picker -mode file -extensions @(".js", ".ts", ".txt") -title ($Script:T.btn_pick_file -replace '^[^\p{L}]+', '') -start_dir $Script:State.WorkerTarget
    if ($sel) {
        $Script:State.WorkerTarget = $sel
        $WorkerSelectedPath.Text = $sel
        update_deploy_ui
    }
})
$BtnDeployWorker.Add_Click({
    $target = $Script:State.WorkerTarget
    $accId  = $Script:State.SelectedAccId
    $modo   = $Script:modo_deploy["worker"]
    $wName  = ""
    if ($modo -eq "novo") {
        $wName = $WorkerManualName.Text.Trim().ToLower()
    } elseif ($null -ne $WorkerScriptCombo.SelectedItem) {
        $wName = [string]$WorkerScriptCombo.SelectedItem
    }
    $check = check_project_name $wName $WorkerScriptCombo $modo "worker"
    show_log_panel
    if (-not $target -or -not $accId -or -not $check.valid) {
        if ($check.message) { Write-Log $check.message }
        Write-Log $Script:T.msg_worker_missing
        return
    }
    Invoke-BridgeAsync -BridgeArgs @("deploy-worker", $target, $wName, $accId, $modo) -BusyKey "busy_worker" -BusyExtra $wName -OnCompleted {
        param($code, $json)
        $Script:State.LastDeploy = @{
            Type = "Worker"
            Name = $wName
            Time = (Get-Date -Format "HH:mm:ss")
            Ok   = ($code -eq 0)
        }
        Update-ConnectionText
    }
})

$PagesModeExisting.Add_Click({ set_deploy_mode "pages" "existente" })
$PagesModeNew.Add_Click({ set_deploy_mode "pages" "novo" })
$WorkerModeExisting.Add_Click({ set_deploy_mode "worker" "existente" })
$WorkerModeNew.Add_Click({ set_deploy_mode "worker" "novo" })

# Os caminhos anexados sao TextBlock (sem evento TextChanged).
# A atualizacao do botao e feita pelos handlers de anexo abaixo.
$PagesManualProject.Add_TextChanged({ update_deploy_ui })
$WorkerManualName.Add_TextChanged({ update_deploy_ui })
$PagesProjectCombo.Add_SelectionChanged({ update_deploy_ui })
$WorkerScriptCombo.Add_SelectionChanged({ update_deploy_ui })

$BtnLogMinimize.Add_Click({
    if ($LogBox.Visibility -eq "Visible") {
        $LogBox.Visibility = "Collapsed"
        $BtnLogMinimize.Content = $GLYPH_LOG_UP
    } else {
        $LogBox.Visibility = "Visible"
        $BtnLogMinimize.Content = $GLYPH_LOG_DOWN
    }
})
$BtnLogClose.Add_Click({
    if (-not $Script:State.IsBusy) { $LogPanel.Visibility = "Collapsed" }
})

$Window.Add_Loaded({
    try {
        Set-AppLanguage $Script:State.Language $false
        Set-NavActive "home"
        Update-CloudflareStatus
    } catch {
        [System.Windows.Forms.MessageBox]::Show(
            $_.Exception.ToString(),
            "Erro ao inicializar interface - CF Deployer",
            [System.Windows.Forms.MessageBoxButtons]::OK,
            [System.Windows.Forms.MessageBoxIcon]::Error
        ) | Out-Null
    }
})

[void]$Window.ShowDialog()