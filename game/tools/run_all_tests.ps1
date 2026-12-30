param(
    [int]$Concurrency = 0,
    [string]$Filter = 'test_*.gd'
)
# 并行跑全部 headless 套件（AGENTS §10：禁止用长 timeout 干等）。
# 并发数：默认 0 = 按 CPU 自动（夹在 [8, 24]；本机 24 核 -> 24 路），也可 -Concurrency N 显式指定。
# 慢套件优先（save 对拍 ~80s、真实点击 ~36s 等先发），让长尾与其余套件重叠，缩短总墙钟。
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
# 并发拉满后单套件会被 CPU 争用拉长约 5-15%，看门狗预算相应放宽（仍远小于卡死判定）：
# 除下面三个重套件外，任何套件超过 45s 都按「卡死/性能问题」处理。
$watchdogSeconds = 45
# 唯一例外（24 路实测）：20 局存档对拍 ~80s、vol3 真实点击 ~36s、betegale 真实点击 ~16s。
$heavyBudget = @{ 'test_save_random_parity.gd' = 120; 'test_betegale_click.gd' = 150; 'test_vol3_click_flow.gd' = 90; 'test_vol5_full_click_flow.gd' = 240 }
# 2026-12-27 提速：把最慢套件按环境变量 GMAT_SHARD=i/n 分片并行（同一套件多进程，断言累计不变）。
$shardPlan = @{ 'test_save_random_parity.gd' = 4 }
$godot = 'D:\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64_console.exe'
$proj = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
if ($Concurrency -le 0) {
    $Concurrency = [Math]::Min([Math]::Max([Environment]::ProcessorCount, 8), 24)
}
$tests = Get-ChildItem (Join-Path $proj 'tests') -Filter $Filter | Select-Object -ExpandProperty Name
# 长尾优先：按实测耗时从长到短把慢套件排到队首（未列出的套件按字母序跟在后面）。
$slowFirst = @(
    'test_vol5_full_click_flow.gd', 'test_save_random_parity.gd', 'test_vol3_click_flow.gd', 'test_story_skip_midcombat.gd',
    'test_pacing_timing.gd', 'test_move_range_bfs.gd', 'test_betegale_click.gd',
    'test_story_ending.gd', 'test_story_skip_orders.gd'
)
$queue = [System.Collections.Generic.Queue[string]]::new()
foreach ($s in $slowFirst) { if ($tests -contains $s) { $queue.Enqueue($s) } }
foreach ($t in $tests) { if ($slowFirst -notcontains $t) { $queue.Enqueue($t) } }
$running = @{}
$stuck = @()
$durations = @{}
$sw = [System.Diagnostics.Stopwatch]::StartNew()
while ($queue.Count -gt 0 -or $running.Count -gt 0) {
    while ($running.Count -lt $Concurrency -and $queue.Count -gt 0) {
        $name = $queue.Dequeue()
        $shardTotal = if ($shardPlan.ContainsKey($name)) { [int]$shardPlan[$name] } else { 1 }
        for ($si = 0; $si -lt $shardTotal; $si++) {
            $key = if ($shardTotal -gt 1) { $name + '#' + $si } else { $name }
            $outFile = Join-Path $runDir ('suite_' + $key + '.log')
            if ($shardTotal -gt 1) { $env:GMAT_SHARD = ('' + $si + '/' + $shardTotal) } elseif (Test-Path Env:GMAT_SHARD) { Remove-Item Env:GMAT_SHARD -ErrorAction SilentlyContinue }
            $p = Start-Process -FilePath $godot -ArgumentList @('--headless', '--path', $proj, '-s', ('res://tests/' + $name)) -NoNewWindow -PassThru -RedirectStandardOutput $outFile -RedirectStandardError ($outFile + '.err')
            if ($shardTotal -gt 1) { Remove-Item Env:GMAT_SHARD -ErrorAction SilentlyContinue }
            $running[$key] = @{ proc = $p; out = $outFile; started = (Get-Date); base = $name }
        }
    }
    Start-Sleep -Milliseconds 100
    foreach ($name in @($running.Keys)) {
        if ($running[$name].proc.HasExited) {
            $durations[$name] = [math]::Round(((Get-Date) - $running[$name].started).TotalSeconds, 1)
            $running.Remove($name)
            continue
        }
        # 看门狗：单套件超时 = 卡住了，杀掉并明确报出来（不要整轮无限等）
        $baseName = $running[$name].base
        $budget = if ($heavyBudget.ContainsKey($baseName)) { $heavyBudget[$baseName] } else { $watchdogSeconds }
        $age = ((Get-Date) - $running[$name].started).TotalSeconds
        if ($age -gt $budget) {
            Write-Output ("WATCHDOG: " + $name + " 超过预算 " + $budget + "s（实测 " + [int]$age + "s），已强杀 —— 卡死或性能问题")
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
    $shardTotal = if ($shardPlan.ContainsKey($t)) { [int]$shardPlan[$t] } else { 1 }
    $bad = @()
    $checksSum = 0
    $summaryOk = $true
    $detailLine = ''
    for ($si = 0; $si -lt $shardTotal; $si++) {
        $key = if ($shardTotal -gt 1) { $t + '#' + $si } else { $t }
        $outFile = Join-Path $runDir ('suite_' + $key + '.log')
        $out = if (Test-Path $outFile) { [System.IO.File]::ReadAllText($outFile) } else { '' }
        $errFile = $outFile + '.err'
        $errText = if (Test-Path $errFile) { [System.IO.File]::ReadAllText($errFile) } else { '' }
        $line = [string](($out -split "`n" | Where-Object { $_ -match '\d+\s+\D+\s+\d+' } | Select-Object -Last 1))
        $summary = $null
        $summary = [regex]::Match($line, '(\d+)\s+\D+\s+(\d+)')
        if ($summary.Success) {
            $c = [int]$summary.Groups[1].Value
            $f = [int]$summary.Groups[2].Value
            $checksSum += $c
            if ($f -ne 0 -or $c -le 0) { $summaryOk = $false }
        } else { $summaryOk = $false }
        $detailLine = $line
        $bad += @($out -split "`n" | Where-Object { $_ -match '\[FAIL\]|Parse Error|SCRIPT ERROR' })
        $loadBad = @($errText -split "`n" | Where-Object { $_ -match 'Parse Error|Failed to load script' })
        if ($loadBad.Count -gt 0) { $bad = @($bad) + @($loadBad) }
    }
    $total += $checksSum
    if ($bad.Count -gt 0) { $fails += ($t + ': ' + ($bad -join ' | ')) }
    if (-not $summaryOk) {
        $detail2 = $detailLine
        if ($checksSum -le 0) { $detail2 = 'NO ASSERTIONS RAN (parse error / not executed): ' + $detailLine }
        $fails += ($t + ': NOT GREEN -> ' + $detail2)
    }
}
if ($stuck.Count -gt 0) { $fails += ('WATCHDOG 被强杀：' + ($stuck -join ', ')) }
# Static architecture guard (node): dependency direction + shared zero out-edges
# + NO chapter/level literals in shared code + every changed logic file must be referenced by tests.
# 2026-12-07: this guard used to live only in tools/tests/test_architecture.mjs and be run by hand,
# so "hardcode vol2 / fairy_village inside shared code" was never blocked by any automatic gate.
# ASCII-only on purpose: this file is UTF-8+BOM; keep the gate block CJK-free so any editor re-encoding
# (which strips the BOM and makes Windows PowerShell decode as ANSI) cannot silently break the gate.
$nodeExe = Get-Command node -ErrorAction SilentlyContinue
if ($nodeExe) {
    $nodePath = $nodeExe.Source
    $archScript = Join-Path $proj 'tools/tests/test_architecture.mjs'
    $archOut = & $nodePath $archScript 2>&1
    $archExit = $LASTEXITCODE
    if ($archExit -eq 0) {
        Write-Output 'ARCH_GUARD=PASS'
    } else {
        Write-Output 'ARCH_GUARD=FAIL'
        $archOut | Where-Object { $_ -match 'FAIL|WARN' } | ForEach-Object { Write-Output ('  ' + $_) }
        $fails += ('test_architecture.mjs: ' + [string]($archOut | Select-Object -Last 1))
    }
} else {
    Write-Output 'ARCH_GUARD=SKIPPED(node not found: shared-layer chapter-literal / dependency guard did NOT run)'
}
# Generated-artifact freshness guard (node): editor_assets.json / unit_roster.json / map_editor.html
# must equal what their generators recompute right now (2026-12-31, REGRESSIONS 43: stale asset_index).
# ASCII-only on purpose: keep this gate block CJK-free (same reason as the ARCH_GUARD block above).
if ($nodeExe) {
    $freshScript = Join-Path $proj 'tools/tests/test_generated_data_fresh.mjs'
    $freshOut = & $nodePath $freshScript 2>&1
    $freshExit = $LASTEXITCODE
    if ($freshExit -eq 0) {
        Write-Output 'FRESH_GUARD=PASS'
    } else {
        Write-Output 'FRESH_GUARD=FAIL'
        $freshOut | Where-Object { $_ -match 'FAIL' } | ForEach-Object { Write-Output ('  ' + $_) }
        $fails += ('test_generated_data_fresh.mjs: ' + [string]($freshOut | Select-Object -Last 1))
    }
} else {
    Write-Output 'FRESH_GUARD=SKIPPED(node not found: generated-artifact freshness guard did NOT run)'
}
# Commit-message guard self-test (DEVELOPMENT.md 10/12): required fields + baseline must never be committed alone.
if ($nodeExe) {
    $commitGuard = Join-Path $proj 'tools/check_commit_msg.mjs'
    $guardOut = & $nodePath $commitGuard --self-test 2>&1
    if ($LASTEXITCODE -eq 0) {
        Write-Output 'COMMIT_GUARD=PASS'
    } else {
        Write-Output 'COMMIT_GUARD=FAIL'
        $guardOut | Where-Object { $_ -match 'FAIL' } | ForEach-Object { Write-Output ('  ' + $_) }
        $fails += 'check_commit_msg self-test FAIL'
    }
} else {
    Write-Output 'COMMIT_GUARD=SKIPPED(node not found)'
}
# 慢套件可视化：任何 >=10s 的套件都列出来，性能问题有数据可看（不静默）
$slowestItems = @()
foreach ($kv in ($durations.GetEnumerator() | Sort-Object Value -Descending | Select-Object -First 5)) {
    $shortName = (($kv.Key -replace '#\d+$', '') -replace '\.gd$', '')
    $slowestItems += ($shortName + ':' + $kv.Value + 's')
}
$slowList = @($durations.GetEnumerator() | Where-Object { $_.Value -ge 10 } | Sort-Object Value -Descending)
"SUITES=$suites TOTAL=$total FAILSUITES=$($fails.Count) WALL=$([math]::Round($sw.Elapsed.TotalSeconds,1))s"
"SLOWEST=" + ($slowestItems -join ',')
"SLOW_OVER_10s=$($slowList.Count)"
foreach ($kv in $slowList) { "  SLOW " + $kv.Key + " " + $kv.Value + "s" }
$fails
$null = & $godot --headless --path $proj --quit-after 60 2>&1
Write-Output "SMOKE_EXIT=$LASTEXITCODE"
Remove-Item $lockFile -ErrorAction SilentlyContinue
