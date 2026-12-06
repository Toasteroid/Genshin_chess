param(
    [int]$Concurrency = 8,
    [string]$Filter = 'test_*.gd'
)
# 并行跑全部 headless 套件（AGENTS §10：禁止用长 timeout 干等）。
# 串行约 90s，8 路并行约 25-30s（实测见 AGENTS §10.1）。
$ErrorActionPreference = 'Continue'
# 单实例锁（2026-12-06 复盘：两个全量并行跑会把机器压到 3 分钟以上，且日志互相覆盖）
$lockFile = Join-Path $env:TEMP 'genshin_run_all.lock'
if (Test-Path $lockFile) {
    $holder = (Get-Content $lockFile -ErrorAction SilentlyContinue | Select-Object -First 1)
    if ($holder -and (Get-Process -Id ([int]$holder) -ErrorAction SilentlyContinue)) {
        Write-Output "ALREADY_RUNNING pid=$holder（不并发跑全量；等它结束或先结束它）"
        exit 2
    }
}
Set-Content -Path $lockFile -Value $PID -Encoding ASCII
# 每次运行独立日志目录：旧日志绝不参与本次统计
$runDir = Join-Path $env:TEMP ('genshin_suite_' + $PID)
Remove-Item $runDir -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Path $runDir -Force | Out-Null
$watchdogSeconds = 240
$godot = 'D:\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64_console.exe'
$proj = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$tests = Get-ChildItem (Join-Path $proj 'tests') -Filter $Filter | Select-Object -ExpandProperty Name
$queue = [System.Collections.Generic.Queue[string]]::new()
foreach ($t in $tests) { $queue.Enqueue($t) }
$running = @{}
$stuck = @()
$sw = [System.Diagnostics.Stopwatch]::StartNew()
while ($queue.Count -gt 0 -or $running.Count -gt 0) {
    while ($running.Count -lt $Concurrency -and $queue.Count -gt 0) {
        $name = $queue.Dequeue()
        $outFile = Join-Path $runDir ('suite_' + $name + '.log')
        $p = Start-Process -FilePath $godot -ArgumentList @('--headless', '--path', $proj, '-s', ('res://tests/' + $name)) -NoNewWindow -PassThru -RedirectStandardOutput $outFile -RedirectStandardError ($outFile + '.err')
        $running[$name] = @{ proc = $p; out = $outFile; started = (Get-Date) }
    }
    Start-Sleep -Milliseconds 100
    foreach ($name in @($running.Keys)) {
        if ($running[$name].proc.HasExited) { $running.Remove($name); continue }
        # 看门狗：单套件超时 = 卡住了，杀掉并明确报出来（不要整轮无限等）
        $age = ((Get-Date) - $running[$name].started).TotalSeconds
        if ($age -gt $watchdogSeconds) {
            Write-Output ("WATCHDOG: " + $name + " 超过 " + $watchdogSeconds + "s，已强杀")
            try { $running[$name].proc.Kill() } catch { }
            $stuck += $name
            $running.Remove($name)
        }
    }
}
$sw.Stop()
$total = 0; $suites = 0; $fails = @()
foreach ($t in $tests) {
    $suites += 1
    $outFile = Join-Path $runDir ('suite_' + $t + '.log')
    $out = if (Test-Path $outFile) { [System.IO.File]::ReadAllText($outFile) } else { '' }
    # 不依赖中文源码编码：取最后一行「数字 ... 数字」汇总，再解析两项
    $line = ($out -split "`n" | Where-Object { $_ -match '\d+\s+\D+\s+\d+' } | Select-Object -Last 1)
    $summary = [regex]::Match([string]$line, '(\d+)\s+\D+\s+(\d+)')
    if ($summary.Success) { $total += [int]$summary.Groups[1].Value }
    $bad = ($out -split "`n" | Where-Object { $_ -match '\[FAIL\]|Parse Error|SCRIPT ERROR' })
    if ($bad) { $fails += ($t + ': ' + ($bad -join ' | ')) }
    if (-not ($summary.Success -and [int]$summary.Groups[2].Value -eq 0)) {
        $fails += ($t + ': NOT GREEN -> ' + $line)
    }
}
if ($stuck.Count -gt 0) { $fails += ('WATCHDOG 卡死：' + ($stuck -join ', ')) }
"SUITES=$suites TOTAL=$total FAILSUITES=$($fails.Count) WALL=$([math]::Round($sw.Elapsed.TotalSeconds,1))s"
$fails
$null = & $godot --headless --path $proj --quit-after 60 2>&1
Write-Output "SMOKE_EXIT=$LASTEXITCODE"
Remove-Item $lockFile -ErrorAction SilentlyContinue