#Requires -Version 5.1
# GoodbyeDPI tepsi (tray) kontrolu
# Servisi acar/kapatir. Servis islemleri icin her seferinde UAC onayi ister.

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

$ServiceName = 'GoodbyeDPI'
$ScExe = Join-Path $env:SystemRoot 'System32\sc.exe'

function Get-DpiState {
    $svc = Get-Service -Name $ServiceName -ErrorAction SilentlyContinue
    if ($null -eq $svc) { return 'Missing' }
    return $svc.Status.ToString()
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

# --- Baslangicta calistirma kisayolu ---
$StartupLnk = Join-Path ([Environment]::GetFolderPath('Startup')) 'GoodbyeDPI Tray.lnk'
$LauncherVbs = Join-Path $PSScriptRoot 'GoodbyeDPI Tray.vbs'

function Test-StartupEnabled { Test-Path -LiteralPath $StartupLnk }

function Set-StartupEnabled {
    param([bool]$Enabled)
    if ($Enabled) {
        $shell = New-Object -ComObject WScript.Shell
        $lnk = $shell.CreateShortcut($StartupLnk)
        $lnk.TargetPath = Join-Path $env:SystemRoot 'System32\wscript.exe'
        $lnk.Arguments = '"' + $LauncherVbs + '"'
        $lnk.WorkingDirectory = $PSScriptRoot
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
            $miStatus.Text = 'Durum: Servis kurulu değil'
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
