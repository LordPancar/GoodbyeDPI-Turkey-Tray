#Requires -Version 5.1
# GoodbyeDPI tepsi (tray) kontrolu
# Servisi acar/kapatir ve farkli ayar profilleri arasinda gecis yapar.
# Servis islemleri icin her seferinde UAC (yonetici) onayi ister.

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

$ServiceName = 'GoodbyeDPI'
$ScExe = Join-Path $env:SystemRoot 'System32\sc.exe'

# Uygulama klasorunu bul. .ps1 olarak calisirken $PSScriptRoot doludur;
# ps2exe ile .exe'ye derlenince bos kalir, o yuzden exe'nin bulundugu klasoru kullan.
$ProcPath = [System.Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
$IsCompiled = ($ProcPath -notmatch '(?i)\\(powershell|pwsh|wscript|cscript)\.exe$')
$BaseDir =
    if ($PSScriptRoot) { $PSScriptRoot }
    elseif ($IsCompiled) { Split-Path -Parent $ProcPath }
    elseif ($MyInvocation.MyCommand.Path) { Split-Path -Parent $MyInvocation.MyCommand.Path }
    else { (Get-Location).Path }

# Isletim sistemi mimarisine gore dogru goodbyedpi.exe yolu.
$Arch = if ([Environment]::Is64BitOperatingSystem) { 'x86_64' } else { 'x86' }
$ExePath = Join-Path $BaseDir "$Arch\goodbyedpi.exe"

# --- Ayar profilleri (turkey_dnsredir*.cmd dosyalarindaki argumanlar) ---
$Profiles = @(
    [ordered]@{ Key = 'default'; Name = '1 - Varsayilan (Yandex DNS, -5, ttl 5)';
        Args = '-5 --set-ttl 5 --dns-addr 77.88.8.8 --dns-port 1253 --dnsv6-addr 2a02:6b8::feed:0ff --dnsv6-port 1253' }
    [ordered]@{ Key = 'so1'; Name = '2 - Sadece TTL 3';
        Args = '--set-ttl 3' }
    [ordered]@{ Key = 'so2'; Name = '3 - Basit (-5)';
        Args = '-5' }
    [ordered]@{ Key = 'so3'; Name = '4 - TTL 3 + Yandex DNS';
        Args = '--set-ttl 3 --dns-addr 77.88.8.8 --dns-port 1253 --dnsv6-addr 2a02:6b8::feed:0ff --dnsv6-port 1253' }
    [ordered]@{ Key = 'so4'; Name = '5 - (-5) + Yandex DNS';
        Args = '-5 --dns-addr 77.88.8.8 --dns-port 1253 --dnsv6-addr 2a02:6b8::feed:0ff --dnsv6-port 1253' }
    [ordered]@{ Key = 'so5'; Name = '6 - (-9) + Yandex DNS';
        Args = '-9 --dns-addr 77.88.8.8 --dns-port 1253 --dnsv6-addr 2a02:6b8::feed:0ff --dnsv6-port 1253' }
    [ordered]@{ Key = 'so6'; Name = '7 - Agresif (-9)';
        Args = '-9' }
)

function Get-NormArgs {
    param([string]$s)
    if ($null -eq $s) { return '' }
    return (($s -replace '\s+', ' ').Trim())
}

function Get-DpiState {
    $svc = Get-Service -Name $ServiceName -ErrorAction SilentlyContinue
    if ($null -eq $svc) { return 'Missing' }
    return $svc.Status.ToString()
}

# Servisin su an hangi profil (argumanlar) ile kurulu oldugunu okur.
function Get-ActiveProfileArgs {
    $out = & $ScExe qc $ServiceName 2>$null
    if ($LASTEXITCODE -ne 0) { return $null }
    $line = $out | Where-Object { $_ -match 'BINARY_PATH_NAME' } | Select-Object -First 1
    if (-not $line) { return $null }
    if ($line -match 'goodbyedpi\.exe"?\s*(.*)$') { return (Get-NormArgs $matches[1]) }
    return ''
}

function New-DotIcon {
    param([System.Drawing.Color]$Color)
    $bmp = New-Object System.Drawing.Bitmap 32, 32
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.Clear([System.Drawing.Color]::Transparent)
    $brush = New-Object System.Drawing.SolidBrush $Color
    $g.FillEllipse($brush, 4, 4, 24, 24)
    $pen = New-Object System.Drawing.Pen ([System.Drawing.Color]::FromArgb(160, 255, 255, 255)), 2
    $g.DrawEllipse($pen, 4, 4, 24, 24)
    $g.Dispose(); $brush.Dispose(); $pen.Dispose()
    # GetHicon tanitici sizdirir; ikonlar bir kez uretilip yeniden kullanildigi icin sorun degil.
    $icon = [System.Drawing.Icon]::FromHandle($bmp.GetHicon())
    $bmp.Dispose()
    return $icon
}

$IconOn   = New-DotIcon ([System.Drawing.Color]::FromArgb(46, 204, 113))
$IconOff  = New-DotIcon ([System.Drawing.Color]::FromArgb(231, 76, 60))
$IconWait = New-DotIcon ([System.Drawing.Color]::FromArgb(241, 196, 15))
$IconGone = New-DotIcon ([System.Drawing.Color]::FromArgb(127, 140, 141))

function Invoke-ScAction {
    param([ValidateSet('start', 'stop')][string]$Action)
    try {
        Start-Process -FilePath $ScExe -ArgumentList $Action, $ServiceName `
            -Verb RunAs -WindowStyle Hidden -Wait -ErrorAction Stop
        return $true
    } catch {
        # Kullanici UAC penceresini reddetti veya sc.exe basarisiz oldu.
        return $false
    }
}

# Servisi secilen profil ile yeniden kurar (tek UAC onayi). Kurulu degilse kurar.
function Install-Profile {
    param([hashtable]$P)
    # ping ile gecikme: elevated konsolda 'timeout' bazen girdi hatasi verir.
    $script = @"
@echo off
sc stop "$ServiceName" >nul 2>&1
ping 127.0.0.1 -n 3 >nul
sc delete "$ServiceName" >nul 2>&1
ping 127.0.0.1 -n 2 >nul
sc create "$ServiceName" binPath= "\"$ExePath\" $($P.Args)" start= "auto"
sc description "$ServiceName" "GoodbyeDPI - profil: $($P.Key)"
sc start "$ServiceName"
"@
    $tmp = Join-Path $env:TEMP 'gdpi-setprofile.cmd'
    [System.IO.File]::WriteAllText($tmp, $script, [System.Text.Encoding]::Default)
    try {
        Start-Process -FilePath 'cmd.exe' -ArgumentList '/c', "`"$tmp`"" `
            -Verb RunAs -WindowStyle Hidden -Wait -ErrorAction Stop
        return $true
    } catch {
        return $false
    }
}

# --- Baslangicta calistirma kisayolu ---
$StartupLnk = Join-Path ([Environment]::GetFolderPath('Startup')) 'GoodbyeDPI Tray.lnk'
$LauncherVbs = Join-Path $BaseDir 'GoodbyeDPI Tray.vbs'

function Test-StartupEnabled { Test-Path -LiteralPath $StartupLnk }

function Set-StartupEnabled {
    param([bool]$Enabled)
    if ($Enabled) {
        $shell = New-Object -ComObject WScript.Shell
        $lnk = $shell.CreateShortcut($StartupLnk)
        if ($IsCompiled) {
            # Exe olarak calisiyorsa dogrudan exe'yi baslat.
            $lnk.TargetPath = $ProcPath
            $lnk.Arguments = ''
        } else {
            # .ps1 olarak calisiyorsa konsolsuz baslatan VBS uzerinden.
            $lnk.TargetPath = Join-Path $env:SystemRoot 'System32\wscript.exe'
            $lnk.Arguments = '"' + $LauncherVbs + '"'
        }
        $lnk.WorkingDirectory = $BaseDir
        $lnk.Description = 'GoodbyeDPI tepsi kontrolu'
        $lnk.Save()
    } elseif (Test-Path -LiteralPath $StartupLnk) {
        Remove-Item -LiteralPath $StartupLnk -Force
    }
}

# --- Tepsi menusu ---
$menu = New-Object System.Windows.Forms.ContextMenuStrip

$miStatus = New-Object System.Windows.Forms.ToolStripMenuItem
$miStatus.Enabled = $false
$menu.Items.Add($miStatus) | Out-Null
$menu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator)) | Out-Null

$miToggle = New-Object System.Windows.Forms.ToolStripMenuItem
$menu.Items.Add($miToggle) | Out-Null

# Profil alt menusu
$miProfile = New-Object System.Windows.Forms.ToolStripMenuItem
$miProfile.Text = 'Profil (ayar) seç'
$script:ProfileItems = @()
foreach ($p in $Profiles) {
    $item = New-Object System.Windows.Forms.ToolStripMenuItem
    $item.Text = $p.Name
    $item.Tag = $p.Key
    $item.Add_Click({ Set-Profile $this.Tag })
    $miProfile.DropDownItems.Add($item) | Out-Null
    $script:ProfileItems += $item
}
$menu.Items.Add($miProfile) | Out-Null

$miStartup = New-Object System.Windows.Forms.ToolStripMenuItem
$miStartup.Text = 'Windows ile birlikte başlat'
$miStartup.CheckOnClick = $true
$menu.Items.Add($miStartup) | Out-Null

$menu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator)) | Out-Null
$miExit = New-Object System.Windows.Forms.ToolStripMenuItem
$miExit.Text = 'Çıkış'
$menu.Items.Add($miExit) | Out-Null

$tray = New-Object System.Windows.Forms.NotifyIcon
$tray.ContextMenuStrip = $menu
$tray.Icon = $IconWait
$tray.Text = 'GoodbyeDPI'
$tray.Visible = $true

# Islem sirasinda durum yenilemesini bastirmak icin.
$script:Busy = $false

function Update-Ui {
    if ($script:Busy) { return }
    $state = Get-DpiState
    switch ($state) {
        'Running' {
            $tray.Icon = $IconOn
            $tray.Text = 'GoodbyeDPI: Açık'
            $miStatus.Text = 'Durum: Açık'
            $miToggle.Text = 'Kapat'
            $miToggle.Enabled = $true
        }
        'Stopped' {
            $tray.Icon = $IconOff
            $tray.Text = 'GoodbyeDPI: Kapalı'
            $miStatus.Text = 'Durum: Kapalı'
            $miToggle.Text = 'Aç'
            $miToggle.Enabled = $true
        }
        'Missing' {
            $tray.Icon = $IconGone
            $tray.Text = 'GoodbyeDPI: Servis kurulu değil'
            $miStatus.Text = 'Durum: Servis kurulu değil (profil seçerek kurabilirsiniz)'
            $miToggle.Text = 'Aç'
            $miToggle.Enabled = $false
        }
        default {
            # StartPending, StopPending, Paused...
            $tray.Icon = $IconWait
            $tray.Text = "GoodbyeDPI: $state"
            $miStatus.Text = "Durum: $state"
            $miToggle.Enabled = $false
        }
    }

    # Aktif profili isaretle.
    $active = Get-NormArgs (Get-ActiveProfileArgs)
    for ($i = 0; $i -lt $Profiles.Count; $i++) {
        $script:ProfileItems[$i].Checked = ($active -eq (Get-NormArgs $Profiles[$i].Args))
    }
}

function Invoke-Toggle {
    $state = Get-DpiState
    if ($state -eq 'Missing') { return }
    $action = if ($state -eq 'Running') { 'stop' } else { 'start' }

    $script:Busy = $true
    $tray.Icon = $IconWait
    $miToggle.Enabled = $false
    $ok = Invoke-ScAction -Action $action
    $script:Busy = $false

    if (-not $ok) {
        $tray.BalloonTipIcon = [System.Windows.Forms.ToolTipIcon]::Warning
        $tray.BalloonTipTitle = 'GoodbyeDPI'
        $tray.BalloonTipText = 'İşlem yapılamadı (yönetici onayı verilmedi).'
        $tray.ShowBalloonTip(3000)
        Update-Ui
        return
    }

    # sc.exe hemen doner; servisin gercekten gecis yapmasini bekle.
    $target = if ($action -eq 'start') { 'Running' } else { 'Stopped' }
    for ($i = 0; $i -lt 20; $i++) {
        if ((Get-DpiState) -eq $target) { break }
        Start-Sleep -Milliseconds 250
    }
    Update-Ui

    $tray.BalloonTipIcon = [System.Windows.Forms.ToolTipIcon]::Info
    $tray.BalloonTipTitle = 'GoodbyeDPI'
    $tray.BalloonTipText = if ((Get-DpiState) -eq 'Running') { 'Açıldı.' } else { 'Kapatıldı.' }
    $tray.ShowBalloonTip(2000)
}

function Set-Profile {
    param([string]$Key)
    $p = $Profiles | Where-Object { $_.Key -eq $Key } | Select-Object -First 1
    if ($null -eq $p) { return }

    $script:Busy = $true
    $tray.Icon = $IconWait
    $tray.Text = 'GoodbyeDPI: profil değiştiriliyor...'
    $ok = Install-Profile -P $p
    $script:Busy = $false

    if (-not $ok) {
        $tray.BalloonTipIcon = [System.Windows.Forms.ToolTipIcon]::Warning
        $tray.BalloonTipTitle = 'GoodbyeDPI'
        $tray.BalloonTipText = 'Profil değiştirilemedi (yönetici onayı verilmedi).'
        $tray.ShowBalloonTip(3000)
        Update-Ui
        return
    }

    # Yeniden kurulum + baslatma birkac saniye surebilir.
    for ($i = 0; $i -lt 40; $i++) {
        if ((Get-DpiState) -eq 'Running') { break }
        Start-Sleep -Milliseconds 250
    }
    Update-Ui

    $tray.BalloonTipIcon = [System.Windows.Forms.ToolTipIcon]::Info
    $tray.BalloonTipTitle = 'GoodbyeDPI'
    $tray.BalloonTipText = "Profil uygulandı: $($p.Name)"
    $tray.ShowBalloonTip(2500)
}

$miToggle.Add_Click({ Invoke-Toggle })
$tray.Add_MouseDoubleClick({
    if ($_.Button -eq [System.Windows.Forms.MouseButtons]::Left) { Invoke-Toggle }
})
$miStartup.Add_CheckedChanged({ Set-StartupEnabled -Enabled $miStartup.Checked })

$miExit.Add_Click({
    $tray.Visible = $false
    [System.Windows.Forms.Application]::Exit()
})

# Servis durumu disaridan da degisebilir (baska bir script, reboot, cokme).
$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 3000
$timer.Add_Tick({ Update-Ui })
$timer.Start()

$miStartup.Checked = Test-StartupEnabled
Update-Ui

[System.Windows.Forms.Application]::Run()

$tray.Dispose()
