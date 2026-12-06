param(
    [ValidateSet('content','shared','all')]
    [string]$Scope = 'all',
    [string]$Vol = ''
)
# 章节隔离一键门禁（DEVELOPMENT.md §7.1 / §9）：
#   -Scope content -Vol volN  → 只改某章私有内容时跑（审计 + 指纹 + digest）
#   -Scope all                → 改了 shared 内容（同上，逐卷看 diff）
#   -Scope shared             → 改了共享代码/公式（再加 battle_flow_10 + 全量套件）
$ErrorActionPreference = 'Continue'
$godot = 'D:\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64_console.exe'
$proj = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$fail = 0
$sw = [System.Diagnostics.Stopwatch]::StartNew()

function Step($name, [string[]]$argsList) {
    Write-Host ('== ' + $name + ' ==')
    $log = Join-Path $env:TEMP ('volume_gate_' + [guid]::NewGuid().ToString('N') + '.log')
    & $godot --headless --path $proj @argsList *> $log
    $code = $LASTEXITCODE
    $lines = @(Get-Content $log -ErrorAction SilentlyContinue)
    $lines | Where-Object { $_ -match 'AUDIT|指纹|digest|检查|OK |OK  |FAIL|PASS|基线' } | ForEach-Object { Write-Host ('   ' + $_) }
    Remove-Item $log -ErrorAction SilentlyContinue
    if ($code -ne 0) {
        $script:fail++
        Write-Host ('   -> ' + $name + ' FAIL（尾部输出）')
        $lines | Select-Object -Last 20 | ForEach-Object { Write-Host ('     ' + $_) }
    } else { Write-Host ('   -> ' + $name + ' OK') }
}

$volLabel = if ($Vol) { $Vol } else { '(全部)' }
Write-Host ('章节隔离门禁：Scope=' + $Scope + ' Vol=' + $volLabel)
Step '章节隔离审计' @('-s', 'res://tools/godot_tools/volume_audit_cli.gd')
Step '内容指纹'     @('-s', 'res://tools/godot_tools/volume_fingerprint.gd', '--', 'compare', 'res://tests/fixtures/volume_fingerprints.json')
Step '战斗 digest'  @('-s', 'res://tools/godot_tools/volume_digest.gd', '--', 'compare', 'res://tests/fixtures/volume_digest.json')

if ($Scope -eq 'shared') {
    Step '战斗核心对拍(10 局)' @('-s', 'res://tools/godot_tools/flow_snapshot.gd', '--', 'compare', 'res://tests/fixtures/battle_flow_10.json')
    Write-Host '== 全量套件（共享层改动必须跑） =='
    & powershell -NoProfile -File (Join-Path $PSScriptRoot 'run_all_tests.ps1')
    if ($LASTEXITCODE -ne 0) { $fail++; Write-Host '   -> 全量套件 FAIL' }
}

$sw.Stop()
Write-Host ''
if ($fail -eq 0) {
    Write-Host ('章节隔离门禁：PASS（' + [int]$sw.Elapsed.TotalSeconds + 's）')
    if ($Scope -ne 'shared') { Write-Host '  提示：改过共享代码/公式请用 -Scope shared（会额外跑对拍与全量）' }
    exit 0
}
Write-Host ('章节隔离门禁：FAIL（' + $fail + ' 项，' + [int]$sw.Elapsed.TotalSeconds + 's）')
exit 1
