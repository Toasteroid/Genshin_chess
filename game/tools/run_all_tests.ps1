param(
    [int]$Concurrency = 8,
    [string]$Filter = 'test_*.gd'
)
# 并行跑全部 headless 套件（AGENTS §10：禁止用长 timeout 干等）。
# 串行约 90s，8 路并行约 25-30s（实测见 AGENTS §10.1）。
$ErrorActionPreference = 'Continue'
$godot = 'D:\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64_console.exe'
$proj = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$tests = Get-ChildItem (Join-Path $proj 'tests') -Filter $Filter | Select-Object -ExpandProperty Name
$queue = [System.Collections.Generic.Queue[string]]::new()
foreach ($t in $tests) { $queue.Enqueue($t) }
$running = @{}
$sw = [System.Diagnostics.Stopwatch]::StartNew()
while ($queue.Count -gt 0 -or $running.Count -gt 0) {
    while ($running.Count -lt $Concurrency -and $queue.Count -gt 0) {
        $name = $queue.Dequeue()
        $outFile = Join-Path $env:TEMP ('suite_' + $name + '.log')
        $p = Start-Process -FilePath $godot -ArgumentList @('--headless', '--path', $proj, '-s', ('res://tests/' + $name)) -NoNewWindow -PassThru -RedirectStandardOutput $outFile -RedirectStandardError ($outFile + '.err')
        $running[$name] = @{ proc = $p; out = $outFile }
    }
    Start-Sleep -Milliseconds 100
    foreach ($name in @($running.Keys)) {
        if ($running[$name].proc.HasExited) { $running.Remove($name) }
    }
}
$sw.Stop()
$total = 0; $suites = 0; $fails = @()
foreach ($t in $tests) {
    $suites += 1
    $outFile = Join-Path $env:TEMP ('suite_' + $t + '.log')
    $out = if (Test-Path $outFile) { [System.IO.File]::ReadAllText($outFile) } else { '' }
    $line = ($out -split "`n" | Where-Object { $_ -match '^检查' } | Select-Object -Last 1)
    if ($line -match '检查 (\d+) 项') { $total += [int]$Matches[1] }
    $bad = ($out -split "`n" | Where-Object { $_ -match '\[FAIL\]|Parse Error|SCRIPT ERROR' })
    if ($bad) { $fails += ($t + ': ' + ($bad -join ' | ')) }
    if (-not ($line -match '失败 0 项')) { $fails += ($t + ': NOT GREEN -> ' + $line) }
}
"SUITES=$suites TOTAL=$total FAILSUITES=$($fails.Count) WALL=$([math]::Round($sw.Elapsed.TotalSeconds,1))s"
$fails
$null = & $godot --headless --path $proj --quit-after 60 2>&1
Write-Output "SMOKE_EXIT=$LASTEXITCODE"