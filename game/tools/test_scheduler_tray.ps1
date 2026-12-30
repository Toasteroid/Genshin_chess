param(
    [string[]]$SchedulerArgs = @(),
    [switch]$NoBrowser
)
$ErrorActionPreference = 'SilentlyContinue'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

$toolsDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$gameDir = Split-Path -Parent $toolsDir
$dataDir = if ($env:GMAT_SCHEDULER_DATA_DIR) { $env:GMAT_SCHEDULER_DATA_DIR } elseif ($env:LOCALAPPDATA) { Join-Path $env:LOCALAPPDATA 'GenshinChess\test_scheduler' } else { Join-Path $HOME '.genshin_chess_test_scheduler' }
$activeFile = Join-Path $dataDir 'active_run.json'
$lastAlertFile = Join-Path $dataDir 'last_alert.json'
$trayLog = Join-Path $dataDir 'tray.log'

function Write-TrayLog([string]$msg) {
    try {
        New-Item -ItemType Directory -Force -Path $dataDir | Out-Null
        Add-Content -Path $trayLog -Value ((Get-Date -Format 'HH:mm:ss') + ' ' + $msg) -Encoding UTF8
    } catch { }
}

function Get-ActiveRun {
    try {
        if (-not (Test-Path $activeFile)) { return $null }
        $raw = Get-Content -Path $activeFile -Raw -Encoding UTF8
        if (-not $raw) { return $null }
        $j = $raw | ConvertFrom-Json
        if (-not $j.pid -or -not $j.url) { return $null }
        $p = Get-Process -Id ([int]$j.pid) -ErrorAction SilentlyContinue
        if (-not $p) { return $null }
        return $j
    } catch { return $null }
}

function Get-InstanceInfo([string]$url) {
    try {
        $r = Invoke-WebRequest -Uri ($url.TrimEnd('/') + '/api/instance') -UseBasicParsing -TimeoutSec 2
        if ($r.StatusCode -eq 200) { return ($r.Content | ConvertFrom-Json) }
    } catch { }
    return $null
}

function Open-Dashboard {
    $ar = Get-ActiveRun
    if ($ar -and $ar.url) {
        $info = Get-InstanceInfo $ar.url
        if ($info -and $info.ok) {
            if (-not $NoBrowser) { Start-Process $ar.url }
            return $true
        }
    }
    return $false
}

function Stop-Backend {
    $ar = Get-ActiveRun
    if ($ar -and $ar.url) {
        try {
            Invoke-WebRequest -Uri ($ar.url.TrimEnd('/') + '/api/shutdown') -Method Post -Body '{}' -ContentType 'application/json' -UseBasicParsing -TimeoutSec 3 | Out-Null
        } catch { }
        Start-Sleep -Milliseconds 350
        $p = Get-Process -Id ([int]$ar.pid) -ErrorAction SilentlyContinue
        if ($p) { & taskkill.exe /PID ([int]$ar.pid) /T /F *> $null }
    }
    if ($script:schedulerProc -and -not $script:schedulerProc.HasExited) {
        Stop-Process -Id $script:schedulerProc.Id -Force -ErrorAction SilentlyContinue
    }
}

function Exit-Tray {
    try { if ($script:notify) { $script:notify.Visible = $false; $script:notify.Dispose() } } catch { }
    try { [System.Windows.Forms.Application]::Exit() } catch { exit 0 }
}

# 1) 已有活动后端：直接挂接看板，不再开第二个
$existing = Get-ActiveRun
if ($existing) {
    $info = Get-InstanceInfo $existing.url
    if ($info -and $info.ok) {
        Write-TrayLog ('attach existing pid=' + $existing.pid + ' url=' + $existing.url)
        if (-not $NoBrowser) { Start-Process $existing.url }
        exit 0
    }
}
if (Test-Path $activeFile) { Remove-Item -Force $activeFile -ErrorAction SilentlyContinue }

$node = Get-Command node -ErrorAction SilentlyContinue
if (-not $node) {
    Write-TrayLog 'node not found'
    [System.Windows.Forms.MessageBox]::Show('未找到 Node.js，无法启动测试调度台。', '测试调度台') | Out-Null
    exit 3
}

$script:schedulerProc = $null
$script:lastAlertSeq = 0
$script:notify = $null
$script:instanceUrl = ''

function Start-Backend([bool]$OpenBrowser) {
    $scheduler = Join-Path $toolsDir 'test_scheduler.mjs'
    $list = @($scheduler, '--keep-alive')
    if ($OpenBrowser) { $list += '--open' }
    if ($env:GMAT_SCHEDULER_DATA_DIR) { $list += @('--data-dir', $env:GMAT_SCHEDULER_DATA_DIR) }
    if ($SchedulerArgs -and $SchedulerArgs.Count -gt 0) { $list += $SchedulerArgs }
    if (Test-Path $lastAlertFile) { Remove-Item -Force $lastAlertFile -ErrorAction SilentlyContinue }
    $script:lastAlertSeq = 0
    $script:schedulerProc = Start-Process -FilePath $node.Source -ArgumentList $list -WorkingDirectory $gameDir -WindowStyle Hidden -PassThru
    Write-TrayLog ('started scheduler pid=' + $script:schedulerProc.Id)
    for ($i = 0; $i -lt 60; $i++) {
        Start-Sleep -Milliseconds 250
        $ar = Get-ActiveRun
        if ($ar -and $ar.url) {
            $info = Get-InstanceInfo $ar.url
            if ($info -and $info.ok) {
                $script:instanceUrl = $ar.url
                return $true
            }
        }
        if ($script:schedulerProc -and $script:schedulerProc.HasExited) { break }
    }
    return $false
}

$ok = Start-Backend (-not $NoBrowser)
if (-not $ok) {
    Write-TrayLog 'backend did not become ready'
    [System.Windows.Forms.MessageBox]::Show('测试调度台后端未能启动，请查看 tray.log 或直接运行 node tools\test_scheduler.mjs。', '测试调度台') | Out-Null
    exit 1
}
if ($NoBrowser) { Write-TrayLog ('backend ready (no browser) url=' + $script:instanceUrl) }

$script:notify = New-Object System.Windows.Forms.NotifyIcon
$script:notify.Icon = [System.Drawing.SystemIcons]::Application
$script:notify.Text = '测试调度台'
$script:notify.Visible = $true

$menu = New-Object System.Windows.Forms.ContextMenuStrip
$itemOpen = New-Object System.Windows.Forms.ToolStripMenuItem
$itemOpen.Text = '打开测试看板'
$itemOpen.Add_Click({ if (-not (Open-Dashboard)) { Write-TrayLog 'open dashboard failed' } })
[void]$menu.Items.Add($itemOpen)

$itemRerun = New-Object System.Windows.Forms.ToolStripMenuItem
$itemRerun.Text = '重新运行全部测试'
$itemRerun.Add_Click({
    Write-TrayLog 'rerun requested'
    Stop-Backend
    $null = Start-Backend $true
})
[void]$menu.Items.Add($itemRerun)

[void]$menu.Items.Add((New-Object System.Windows.Forms.ToolStripSeparator))

$itemExit = New-Object System.Windows.Forms.ToolStripMenuItem
$itemExit.Text = '退出后台'
$itemExit.Add_Click({
    Write-TrayLog 'exit requested'
    Stop-Backend
    Exit-Tray
})
[void]$menu.Items.Add($itemExit)

$script:notify.ContextMenuStrip = $menu
$script:notify.Add_DoubleClick({ if (-not (Open-Dashboard)) { Write-TrayLog 'open dashboard failed' } })
$script:notify.Add_BalloonTipClicked({ if (-not (Open-Dashboard)) { } })

$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 700
$timer.Add_Tick({
    try {
        if ($script:schedulerProc -and $script:schedulerProc.HasExited) {
            $ar = Get-ActiveRun
            if (-not $ar) {
                Write-TrayLog 'scheduler exited'
                $script:notify.ShowBalloonTip(4000, '测试调度台', '后台调度器已退出。', [System.Windows.Forms.ToolTipIcon]::Warning)
                [System.Media.SystemSounds]::Exclamation.Play()
                $timer.Stop()
                Exit-Tray
            }
        }
        $ar = Get-ActiveRun
        if ($ar) {
            $txt = '测试调度台'
            if ($ar.state -eq 'running') {
                $p = $ar.progress
                if ($p -and $p.totalSuites) { $txt += '，运行中 ' + [string]$p.doneSuites + '/' + [string]$p.totalSuites } else { $txt += '，运行中' }
            } elseif ($ar.state -eq 'finished') {
                $txt += '，已完成'
            }
            if ($txt.Length -gt 60) { $txt = $txt.Substring(0, 60) }
            $script:notify.Text = $txt
        }
        if (Test-Path $lastAlertFile) {
            $a = Get-Content -Path $lastAlertFile -Raw -Encoding UTF8 | ConvertFrom-Json
            $seq = [int]$a.seq
            if ($seq -gt $script:lastAlertSeq) {
                $script:lastAlertSeq = $seq
                Write-TrayLog ('alert seq=' + $seq + ' ' + [string]$a.level + ' ' + [string]$a.kind + ' ' + [string]$a.message)
                $title = if ($a.title) { [string]$a.title } else { '测试调度台警报' }
                $msg = if ($a.message) { [string]$a.message } else { [string]$a.kind }
                if ($msg.Length -gt 240) { $msg = $msg.Substring(0, 240) }
                $icon = if ($a.level -eq 'warning') { [System.Windows.Forms.ToolTipIcon]::Warning } else { [System.Windows.Forms.ToolTipIcon]::Error }
                $script:notify.ShowBalloonTip(5000, $title, $msg, $icon)
                [System.Media.SystemSounds]::Exclamation.Play()
            }
        }
    } catch { }
})
$timer.Start()

[System.Windows.Forms.Application]::Run()
