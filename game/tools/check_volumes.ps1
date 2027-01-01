<#
.SYNOPSIS
章节隔离一键门禁（DEVELOPMENT.md §7.1 / §9）。不带 -Scope 时只打印“我该跑哪一档”的对照表和红牌清单。
.DESCRIPTION
Scope 三档：
  -Scope content -Vol volN : 只改了某章私有内容（map / 私有单位 / 剧本段落）
  -Scope all               : 改了 shared 内容（数值 / 台词 / 图标 / 配置）
  -Scope shared            : 改了共享逻辑 / 通用 UI / 剧本运行时（L2/L3）

通过标准：
  content : 本章指纹/digest 更新且有说明；其他章一个字节不变
  all     : 所有引用它的章指纹+digest 同步变化，逐卷列出
  shared  : 各卷 digest 要么不变，要么 diff 被逐卷解释（额外跑 10 局对拍 + 全量）

给 -Vol volN 时，额外执行“新开一章第 6+7 步”的原子检查（manifest / campaign / 关卡 volume /
指纹 / digest / 手测清单 全齐），缺任何一项这一章都不算开好。
#>
param(
    [ValidateSet('content','shared','all')]
    [string]$Scope = '',
    [string]$Vol = '',
    [switch]$DryRun
)
$ErrorActionPreference = 'Continue'
if ([string]::IsNullOrWhiteSpace($Scope)) {
    Write-Host '章节隔离门禁：请选一档（-Scope content|all|shared）'
    Write-Host ''
    Write-Host '| 你改了什么                         | 跑哪一档                          | 通过标准 |'
    Write-Host '|---|---|---|'
    Write-Host '| 只动本章私有内容（map/私有单位/剧本） | -Scope content -Vol volN          | 本章指纹+digest 更新且有说明；其他章一个字节不变 |'
    Write-Host '| shared 内容（数值/台词/图标/配置）  | -Scope all                        | 所有引用它的章指纹+digest 同步变化，逐卷列出 |'
    Write-Host '| 共享逻辑 / 通用 UI / 剧本运行时     | -Scope shared                     | digest 不变或 diff 逐卷解释（+10 局对拍 + 全量） |'
    Write-Host '| 战斗公式 / 平衡数值（L3）           | -Scope shared（含 20 局存档对拍） | 同上 + 存档 parity 全过 |'
    Write-Host ''
    Write-Host '红牌清单（出现即停手）：'
    Write-Host '  1. 共享层出现 if volume / 关卡 id / 章节名'
    Write-Host '  2. 改 shared 内容没跑 -Scope all'
    Write-Host '  3. 复用他章私有 id（含资产，见 data/content/asset_ownership.json）'
    Write-Host '  4. 内容文件缺 volume 字段（= 归属失控，校验器会点名）'
    Write-Host '  5. 直接改基线让测试变绿（commit-msg 钩子会拒绝“基线单独提交”）'
    Write-Host '  6. 把章节差异写进 campaign.json 之外的代码'
    Write-Host ''
    Write-Host '示例：powershell -NoProfile -File game/tools/check_volumes.ps1 -Scope content -Vol vol2'
    exit 0
}
$godot = 'D:\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64_console.exe'
$proj = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$fail = 0
$sw = [System.Diagnostics.Stopwatch]::StartNew()

function Step($name, [string[]]$argsList) {
    if ($DryRun) { Write-Host ('  [DRY-RUN] Step: ' + $name); return }
    Write-Host ('== ' + $name + ' ==')
    $log = Join-Path $env:TEMP ('volume_gate_' + [guid]::NewGuid().ToString('N') + '.log')
    & $godot --headless --path $proj @argsList *> $log
    $code = $LASTEXITCODE
    $lines = @(Get-Content $log -ErrorAction SilentlyContinue)
    $lines | Where-Object { $_ -match 'AUDIT|指纹|digest|检查|OK |OK  |FAIL|PASS|基线|剧本' } | ForEach-Object { Write-Host ('   ' + $_) }
    Remove-Item $log -ErrorAction SilentlyContinue
    if ($code -ne 0) {
        $script:fail++
        Write-Host ('   -> ' + $name + ' FAIL（尾部输出）')
        $lines | Select-Object -Last 20 | ForEach-Object { Write-Host ('     ' + $_) }
    } else { Write-Host ('   -> ' + $name + ' OK') }
}

function Start-Step($name, [string[]]$argsList) {
    if ($DryRun) { Write-Host ('  [DRY-RUN] Step: ' + $name); return @{ dry = $true; name = $name } }
    $log = Join-Path $env:TEMP ('volume_gate_' + [guid]::NewGuid().ToString('N') + '.log')
    $argLine = @('--headless', '--path', $proj) + $argsList
    $p = Start-Process -FilePath $godot -ArgumentList $argLine -NoNewWindow -PassThru -RedirectStandardOutput $log -RedirectStandardError ($log + '.err')
    $null = $p.Handle
    return @{ proc = $p; log = $log; name = $name; started = (Get-Date) }
}
function Finish-Step($item) {
    if ($item.dry) { return }
    $item.proc.WaitForExit()
    $code = $item.proc.ExitCode
    if ($null -eq $code) { $code = 0 }
    $lines = @(Get-Content $item.log -Encoding UTF8 -ErrorAction SilentlyContinue)
    if (Test-Path ($item.log + '.err')) { $lines += @(Get-Content ($item.log + '.err') -Encoding UTF8 -ErrorAction SilentlyContinue) }
    $shown = @($lines | Where-Object { $_ -match 'AUDIT|指纹|digest|检查|FAIL' } | Select-Object -Last 10)
    if ($code -ne 0) {
        $script:fail++
        $shown += @($lines | Select-Object -Last 12)
        Write-Host ('== ' + $item.name + ' == FAIL')
    } else {
        Write-Host ('== ' + $item.name + ' == OK')
    }
    if ($shown.Count -gt 0) { Write-Host (('   ' + ($shown -join [Environment]::NewLine + '   '))) }
    Remove-Item $item.log -ErrorAction SilentlyContinue
    Remove-Item ($item.log + '.err') -ErrorAction SilentlyContinue
}

function Check-Baseline([string]$vol) {
    Write-Host '== 新开一章：第 6+7 步原子检查 =='
    if ($DryRun) { Write-Host ('  [DRY-RUN] baseline-check: ' + $vol); return }
    $node = Get-Command node -ErrorAction SilentlyContinue
    if ($node) {
        $baselineChecker = Join-Path $repo 'game/tools/check_volume_baseline.mjs'
        & $node.Source $baselineChecker $vol
        if ($LASTEXITCODE -ne 0) { $script:fail++; Write-Host ('   -> ' + $vol + ' 基线/登记不齐 FAIL') }
        else { Write-Host ('   -> ' + $vol + ' 原子检查 OK') }
    } else {
        Write-Host '   -> node 不可用：跳过开章原子检查（等于这一步没做）'
        $script:fail++
    }
}

$volLabel = if ($Vol) { $Vol } else { '(全部)' }
Write-Host ('章节隔离门禁：Scope=' + $Scope + ' Vol=' + $volLabel)
if ($Scope -eq 'shared') {
    # 2026-12-27 提速：审计/指纹/digest/10 局对拍/大地图 parity 全部后台并行，与全量套件同时起跑；
    # 存档 20 局对拍由全量套件 test_save_random_parity.gd 的 4 个并行分片覆盖，不再重复起进程。
    $bgSteps = @()
    $bgSteps += (Start-Step '章节隔离审计' @('-s', 'res://tools/godot_tools/volume_audit_cli.gd'))
    $bgSteps += (Start-Step '内容指纹' @('-s', 'res://tools/godot_tools/volume_fingerprint.gd', '--', 'compare', 'res://tests/fixtures/volume_fingerprints.json'))
    $bgSteps += (Start-Step '战斗+剧本 digest' @('-s', 'res://tools/godot_tools/volume_digest.gd', '--', 'compare', 'res://tests/fixtures/volume_digest.json'))
    $bgSteps += (Start-Step '战斗核心对拍(10 局)' @('-s', 'res://tools/godot_tools/flow_snapshot.gd', '--', 'compare', 'res://tests/fixtures/battle_flow_10.json'))
    $bgSteps += (Start-Step '大地图 parity' @('-s', 'res://tests/test_bigmap_combat_parity.gd'))
    Write-Host '== 全量套件（共享层改动必须跑；与上面 5 项后台对拍并行） =='
    if ($DryRun) {
        Write-Host '  [DRY-RUN] Step: 全量套件'
    } else {
        & powershell -NoProfile -File (Join-Path $PSScriptRoot 'run_all_tests.ps1')
        if ($LASTEXITCODE -ne 0) { $fail++; Write-Host '   -> 全量套件 FAIL' }
    }
    foreach ($item in $bgSteps) { Finish-Step $item }
} else {
    # 2026-01-01 修复（假绿）：2026-12-26 性能提交误删了 content/all 的 Step 调用与 -Vol 原子检查，
    # 这两档此前 0 步即 exit 0 PASS。content/all 必须真的跑审计 + 指纹 + digest；-Vol 再跑开章原子检查。
    Step '章节隔离审计' @('-s', 'res://tools/godot_tools/volume_audit_cli.gd')
    Step '内容指纹' @('-s', 'res://tools/godot_tools/volume_fingerprint.gd', '--', 'compare', 'res://tests/fixtures/volume_fingerprints.json')
    Step '战斗+剧本 digest' @('-s', 'res://tools/godot_tools/volume_digest.gd', '--', 'compare', 'res://tests/fixtures/volume_digest.json')
}
if ($Vol) { Check-Baseline $Vol }

$sw.Stop()
Write-Host ''
if ($fail -eq 0) {
    Write-Host ('章节隔离门禁：PASS（' + [int]$sw.Elapsed.TotalSeconds + 's）')
    if ($Scope -ne 'shared') { Write-Host '  提示：改过共享代码/公式请用 -Scope shared（会额外跑对拍、parity 与全量）' }
    exit 0
}
Write-Host ('章节隔离门禁：FAIL（' + $fail + ' 项，' + [int]$sw.Elapsed.TotalSeconds + 's）')
exit 1
