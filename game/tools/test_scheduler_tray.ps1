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
$idleFile = Join-Path $dataDir 'idle_run.json'
$lastAlertFile = Join-Path $dataDir 'last_alert.json'
$trayLog = Join-Path $dataDir 'tray.log'
$iconPath = Join-Path $toolsDir 'test_dashboard_icon.ico'

function Write-TrayLog([string]$msg) {
    try {
        New-Item -ItemType Directory -Force -Path $dataDir | Out-Null
        Add-Content -Path $trayLog -Value ((Get-Date -Format 'HH:mm:ss') + ' ' + $msg) -Encoding UTF8
    } catch { }
}

function Read-RunFile([string]$filePath) {
    try {
        if (-not (Test-Path -LiteralPath $filePath)) { return $null }
        $raw = Get-Content -LiteralPath $filePath -Raw -Encoding UTF8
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

function Get-BackendInfo {
    foreach ($entry in @(@{ kind = 'active'; file = $activeFile }, @{ kind = 'idle'; file = $idleFile })) {
        $j = Read-RunFile $entry.file
        if ($j -and $j.url) {
            $info = Get-InstanceInfo $j.url
            if ($info -and $info.ok) {
                return [pscustomobject]@{ Kind = $entry.kind; Pid = [int]$j.pid; Url = [string]$j.url; Run = $j; Instance = $info }
            }
        }
    }
    return $null
}

function Open-Dashboard {
    $b = Get-BackendInfo
    if ($b) {
        if (-not $NoBrowser) {
            try { Start-Process $b.Url } catch { Write-TrayLog ('open dashboard failed: ' + $_.Exception.Message) }
        }
        return $true
    }
    return $false
}

function Invoke-StartTest {
    $b = Get-BackendInfo
    if (-not $b) {
        Write-TrayLog 'start test requested but no backend'
        return $false
    }
    try {
        $r = Invoke-WebRequest -Uri ($b.Url.TrimEnd('/') + '/api/start') -Method Post -Body '{}' -ContentType 'application/json' -UseBasicParsing -TimeoutSec 20
        $j = $r.Content | ConvertFrom-Json
        Write-TrayLog ('start test requested ok=' + [string]$j.ok + ' started=' + [string]$j.started + ' already=' + [string]$j.alreadyRunning + ' redirect=' + [string]$j.redirectUrl + ' restarting=' + [string]$j.restarting)
        $openUrl = [string]$b.Url
        if ($j.redirectUrl) { $openUrl = [string]$j.redirectUrl }
        if (-not $NoBrowser) { try { Start-Process $openUrl } catch { } }
        return [bool]$j.ok
    } catch {
        Write-TrayLog ('start test failed: ' + $_.Exception.Message)
        return $false
    }
}

function Stop-Backend {
    $b = Get-BackendInfo
    if (-not $b -and $script:instanceUrl) {
        $info = Get-InstanceInfo $script:instanceUrl
        if ($info -and $info.ok) {
            $b = [pscustomobject]@{ Kind = 'current'; Pid = [int]$info.pid; Url = [string]$script:instanceUrl; Run = $null; Instance = $info }
        }
    }
    if ($b -and $b.Url) {
        try {
            Invoke-WebRequest -Uri ($b.Url.TrimEnd('/') + '/api/shutdown') -Method Post -Body '{}' -ContentType 'application/json' -UseBasicParsing -TimeoutSec 3 | Out-Null
        } catch { }
        Start-Sleep -Milliseconds 350
        $p = Get-Process -Id ([int]$b.Pid) -ErrorAction SilentlyContinue
        if ($p) { & taskkill.exe /PID ([int]$b.Pid) /T /F *> $null }
    }
    if ($script:schedulerProc -and -not $script:schedulerProc.HasExited) {
        Stop-Process -Id $script:schedulerProc.Id -Force -ErrorAction SilentlyContinue
    }
    if (Test-Path -LiteralPath $idleFile) { Remove-Item -Force -LiteralPath $idleFile -ErrorAction SilentlyContinue }
    $script:schedulerProc = $null
}

function Exit-Tray {
    try { if ($script:notify) { $script:notify.Visible = $false; $script:notify.Dispose() } } catch { }
    try { if ($script:trayIcon) { $script:trayIcon.Dispose() } } catch { }
    try { if ($script:trayMutex) { try { $script:trayMutex.ReleaseMutex() } catch { }; $script:trayMutex.Dispose() } } catch { }
    try { [System.Windows.Forms.Application]::Exit() } catch { exit 0 }
}

function Start-Backend([bool]$OpenBrowser, [bool]$AutoRun = $false) {
    $scheduler = Join-Path $toolsDir 'test_scheduler.mjs'
    $list = @($scheduler, '--keep-alive')
    if (-not $AutoRun) { $list += '--idle' }
    if ($env:GMAT_SCHEDULER_DATA_DIR) { $list += @('--data-dir', $env:GMAT_SCHEDULER_DATA_DIR) }
    if ($SchedulerArgs -and $SchedulerArgs.Count -gt 0) { $list += $SchedulerArgs }
    if (Test-Path -LiteralPath $lastAlertFile) { Remove-Item -Force -LiteralPath $lastAlertFile -ErrorAction SilentlyContinue }
    $script:lastAlertSeq = 0
    $script:attachMode = $false
    $script:missingBackendTicks = 0
    $script:schedulerProc = Start-Process -FilePath $node.Source -ArgumentList $list -WorkingDirectory $gameDir -WindowStyle Hidden -PassThru
    Write-TrayLog ('started scheduler pid=' + $script:schedulerProc.Id + ' idle=' + (-not $AutoRun))
    for ($i = 0; $i -lt 80; $i++) {
        Start-Sleep -Milliseconds 250
        $b = Get-BackendInfo
        if ($b) {
            $script:instanceUrl = $b.Url
            if ($OpenBrowser -and -not $NoBrowser) {
                try { Start-Process $b.Url } catch { Write-TrayLog ('open dashboard failed: ' + $_.Exception.Message) }
            }
            return $true
        }
        if ($script:schedulerProc -and $script:schedulerProc.HasExited) { break }
    }
    return $false
}

$script:schedulerProc = $null
$script:lastAlertSeq = 0
$script:startupBalloonShown = $false
$script:notify = $null
$script:trayIcon = $null
$script:instanceUrl = ''
$script:attachMode = $false
$script:missingBackendTicks = 0
$script:trayMutex = $null

$trayMutex = New-Object -TypeName System.Threading.Mutex -ArgumentList @($false, 'Local\GenshinChessTestSchedulerTray')
$script:trayMutex = $trayMutex
$hasTrayLock = $false
try {
    $hasTrayLock = $trayMutex.WaitOne(0)
} catch [System.Threading.AbandonedMutexException] {
    $hasTrayLock = $true
} catch {
    $hasTrayLock = $false
}
if (-not $hasTrayLock) {
    for ($i = 0; $i -lt 8; $i++) {
        $b = Get-BackendInfo
        if ($b) {
            if (-not $NoBrowser) {
                try { Start-Process $b.Url } catch { }
            }
            break
        }
        Start-Sleep -Milliseconds 250
    }
    exit 0
}

$existing = Get-BackendInfo
if ($existing) {
    Write-TrayLog ('attach existing kind=' + $existing.Kind + ' pid=' + $existing.Pid + ' url=' + $existing.Url)
    $script:attachMode = $true
    $script:instanceUrl = $existing.Url
    if (Test-Path -LiteralPath $lastAlertFile) {
        try {
            $la = Get-Content -LiteralPath $lastAlertFile -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($la.seq) { $script:lastAlertSeq = [int]$la.seq }
        } catch { }
    }
    if (-not $NoBrowser) {
        try { Start-Process $existing.Url } catch { Write-TrayLog ('open dashboard failed: ' + $_.Exception.Message) }
    }
} else {
    if (Test-Path -LiteralPath $activeFile) { Remove-Item -Force -LiteralPath $activeFile -ErrorAction SilentlyContinue }
    if (Test-Path -LiteralPath $idleFile) { Remove-Item -Force -LiteralPath $idleFile -ErrorAction SilentlyContinue }
    $node = Get-Command node -ErrorAction SilentlyContinue
    if (-not $node) {
        Write-TrayLog 'node not found'
        [System.Windows.Forms.MessageBox]::Show('未找到 Node.js，无法启动测试调度台。', '测试调度台') | Out-Null
        exit 3
    }
    $ok = Start-Backend $false $false
    if (-not $ok) {
        Write-TrayLog 'backend did not become ready'
        [System.Windows.Forms.MessageBox]::Show('测试调度台后端未能启动，请查看 tray.log 或直接运行 node tools\test_scheduler.mjs。', '测试调度台') | Out-Null
        exit 1
    }
    if (-not $NoBrowser) {
        $b = Get-BackendInfo
        if ($b) {
            try { Start-Process $b.Url } catch { Write-TrayLog ('open dashboard failed: ' + $_.Exception.Message) }
        }
    }
}
Write-TrayLog ('backend ready attach=' + $script:attachMode + ' url=' + $script:instanceUrl)

$script:notify = New-Object System.Windows.Forms.NotifyIcon
$iconSource = 'fallback'
if (Test-Path -LiteralPath $iconPath) {
    try {
        $script:trayIcon = New-Object System.Drawing.Icon($iconPath)
        $script:notify.Icon = $script:trayIcon
        $iconSource = 'test_dashboard_icon.ico'
    } catch {
        Write-TrayLog ('tray icon load failed: ' + $_.Exception.Message)
        $script:notify.Icon = [System.Drawing.SystemIcons]::Application
    }
} else {
    Write-TrayLog 'tray icon file missing; using fallback icon'
    $script:notify.Icon = [System.Drawing.SystemIcons]::Application
}
$script:notify.Text = '测试调度台'
$script:notify.Visible = $true
Write-TrayLog ('tray icon ready source=' + $iconSource + ' url=' + $script:instanceUrl)

$menu = New-Object System.Windows.Forms.ContextMenuStrip
$itemOpen = New-Object System.Windows.Forms.ToolStripMenuItem
$itemOpen.Text = '打开测试看板'
$itemOpen.Add_Click({ if (-not (Open-Dashboard)) { Write-TrayLog 'open dashboard failed' } })
[void]$menu.Items.Add($itemOpen)

$script:itemStart = New-Object System.Windows.Forms.ToolStripMenuItem
$script:itemStart.Text = '开始测试'
$script:itemStart.Add_Click({ [void](Invoke-StartTest) })
[void]$menu.Items.Add($script:itemStart)

$itemRerun = New-Object System.Windows.Forms.ToolStripMenuItem
$itemRerun.Text = '重新运行全部测试'
$itemRerun.Add_Click({
    Write-TrayLog 'rerun requested'
    Stop-Backend
    $ok = Start-Backend $true $true
    if (-not $ok) { Write-TrayLog 'rerun: backend did not become ready' }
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

$menu.Add_Opening({
    try {
        $mb = Get-BackendInfo
        if (-not $mb) {
            $script:itemStart.Text = '开始测试'
            $script:itemStart.Enabled = $false
        } else {
            $mstate = ''
            if ($mb.Run -and $mb.Run.state) { $mstate = [string]$mb.Run.state }
            if ($mb.Kind -eq 'idle' -or ($mb.Instance -and $mb.Instance.state -eq 'idle')) {
                $script:itemStart.Text = '开始测试'
                $script:itemStart.Enabled = $true
            } elseif ($mstate -eq 'running') {
                $script:itemStart.Text = '测试运行中'
                $script:itemStart.Enabled = $false
            } else {
                $script:itemStart.Text = '重新运行测试'
                $script:itemStart.Enabled = $true
            }
        }
    } catch { }
})

$script:notify.ContextMenuStrip = $menu
$script:notify.Add_DoubleClick({ if (-not (Open-Dashboard)) { Write-TrayLog 'open dashboard failed' } })
$script:notify.Add_BalloonTipClicked({ $null = Open-Dashboard })

$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 700
$timer.Add_Tick({
    try {
        if (-not $script:startupBalloonShown) {
            $script:startupBalloonShown = $true
            $script:notify.ShowBalloonTip(4000, '测试调度台', '后台已启动并在系统托盘运行。关闭浏览器不会停止后台，点击或右键托盘图标可打开看板、开始测试或退出后台。若任务栏看不到图标，请点任务栏 ^ 在隐藏图标里固定。', [System.Windows.Forms.ToolTipIcon]::Info)
        }
        $backend = Get-BackendInfo
        if ($script:schedulerProc -and $script:schedulerProc.HasExited) {
            if ($backend) {
                Write-TrayLog ('scheduler process exited, now tracking backend pid=' + $backend.Pid + ' url=' + $backend.Url)
                $script:schedulerProc = $null
                $script:attachMode = $true
                $script:missingBackendTicks = 0
            }
        }
        if ($backend) {
            $script:missingBackendTicks = 0
            $script:instanceUrl = $backend.Url
            $txt = '测试调度台'
            $stateText = ''
            if ($backend.Run -and $backend.Run.state) { $stateText = [string]$backend.Run.state }
            if ($backend.Kind -eq 'idle' -or ($backend.Instance -and $backend.Instance.state -eq 'idle')) {
                $txt += '，等待开始测试'
            } elseif ($stateText -eq 'finished') {
                $txt += '，已完成'
            } elseif ($stateText -eq 'running') {
                $p = $backend.Run.progress
                if ($p -and $p.totalSuites) { $txt += '，运行中 ' + [string]$p.doneSuites + '/' + [string]$p.totalSuites } else { $txt += '，运行中' }
            }
            if ($txt.Length -gt 60) { $txt = $txt.Substring(0, 60) }
            $script:notify.Text = $txt
        } else {
            if ($script:schedulerProc -and -not $script:schedulerProc.HasExited) {
                # own scheduler still starting; keep waiting
            } else {
                $script:missingBackendTicks += 1
                if ($script:missingBackendTicks -ge 8) {
                    Write-TrayLog 'backend ended; tray exiting'
                    if (-not $script:attachMode) {
                        $script:notify.ShowBalloonTip(4000, '测试调度台', '后台调度器已退出。', [System.Windows.Forms.ToolTipIcon]::Warning)
                        [System.Media.SystemSounds]::Exclamation.Play()
                    }
                    $timer.Stop()
                    Exit-Tray
                }
            }
        }
        if (Test-Path -LiteralPath $lastAlertFile) {
            $a = Get-Content -LiteralPath $lastAlertFile -Raw -Encoding UTF8 | ConvertFrom-Json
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
