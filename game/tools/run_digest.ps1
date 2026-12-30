param(
    [string]$Baseline = 'res://tests/fixtures/volume_digest.json',
    [string[]]$Volumes = @()
)
# Parallel per-(volume, level, seed) digest comparison (AGENTS 10: optimize long tests, do not just raise timeouts).
# Measured: split into "vol/level@seed" 24 processes = ~130s wall; critical path = vol5/winter_palace_01 one seed = 97s alone
# (2791 steps), 129.5s under 24-way contention. Lightest shard vol5/vol5_open@0 = 8.5s.
# Usage: powershell -NoProfile -File game/tools/run_digest.ps1                (all volumes = gate)
#        powershell -NoProfile -File game/tools/run_digest.ps1 -Volumes vol5 (only the volume you touched)
# NOTE: keep this file ASCII-only - Windows PowerShell 5.1 reads BOM-less .ps1 as ANSI and CJK literals break parsing.
$ErrorActionPreference = 'Continue'
$godot = 'D:\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64_console.exe'
$proj = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$digest = Join-Path $proj 'tools/godot_tools/volume_digest.gd'
$seeds = 3
$m = Select-String -Path $digest -Pattern 'const SEEDS: int = (\d+)' | Select-Object -First 1
if ($m) { $seeds = [int]$m.Matches[0].Groups[1].Value }
if ($Volumes.Count -eq 0) {
    $manifest = Get-Content (Join-Path $proj 'data/content_manifest.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    $Volumes = @($manifest.volumes.PSObject.Properties.Name | Where-Object { $_ -ne 'shared' })
}
$manifest = Get-Content (Join-Path $proj 'data/content_manifest.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$targets = @()
foreach ($v in $Volumes) {
    $entry = $manifest.volumes.PSObject.Properties[$v].Value
    $levels = @($entry.levels)
    foreach ($l in $levels) {
        for ($i = 0; $i -lt $seeds; $i++) {
            $targets += "$v/$l@$i"
        }
    }
}
$sw = [Diagnostics.Stopwatch]::StartNew()
$jobs = @()
foreach ($t in $targets) {
    $jobs += Start-Job -Name $t -ScriptBlock {
        param($g, $p, $b, $tag)
        $out = & $g --headless --path $p -s res://tools/godot_tools/volume_digest.gd -- compare $b $tag 2>&1 | Out-String
        [pscustomobject]@{ Code = $LASTEXITCODE; Output = $out }
    } -ArgumentList $godot, $proj, $Baseline, $t
}
$bad = 0
foreach ($j in $jobs) {
    $r = Receive-Job -Job $j -Wait -AutoRemoveJob
    $fails = @(($r.Output -split [char]10) | Where-Object { $_ -match '^\s*FAIL' } | ForEach-Object { $_.Trim() })
    $oks = (($r.Output -split [char]10) | Where-Object { $_ -match '^\s*OK\s' }).Count
    if ($r.Code -ne 0 -or $fails.Count -gt 0) { $bad++ }
    $extra = ''
    if ($fails.Count -gt 0) { $extra = ' << ' + ($fails -join ' | ') }
    Write-Output ("[{0}] exit={1} ok={2}{3}" -f $j.Name, $r.Code, $oks, $extra)
}
$verdict = 'PASS'
if ($bad -gt 0) { $verdict = 'FAIL' }
Write-Output ("DIGEST_PARALLEL={0} JOBS={1} FAILED={2} WALL={3:N1}s" -f $verdict, $jobs.Count, $bad, $sw.Elapsed.TotalSeconds)
if ($bad -gt 0) { exit 1 } else { exit 0 }
