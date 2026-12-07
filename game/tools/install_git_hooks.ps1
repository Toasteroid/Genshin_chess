<#
.SYNOPSIS
安装仓库级 git 钩子：提交前强制跑“提交守则”（字段齐全 + 基线不许单独提交）。
.DESCRIPTION
只写 .git/hooks/commit-msg（不改用户全局 git 配置）。钩子调用：
  node game/tools/check_commit_msg.mjs <msgfile>
想临时跳过（例如 rebase 生成的提交）：git commit --no-verify
#>
$ErrorActionPreference = 'Stop'
$repo = (git rev-parse --show-toplevel).Trim()
$hookDir = Join-Path $repo '.git/hooks'
New-Item -ItemType Directory -Path $hookDir -Force | Out-Null
$hookPath = Join-Path $hookDir 'commit-msg'
$lines = @(
  '#!/bin/sh',
  '# 提交守则（DEVELOPMENT.md §12 / §10）：字段齐全 + 基线不许单独提交',
  'repo_root=$(git rev-parse --show-toplevel)',
  'node "$repo_root/game/tools/check_commit_msg.mjs" "$1"',
  'exit $?'
)
$content = ($lines -join [char]10) + [char]10
[System.IO.File]::WriteAllText($hookPath, $content, (New-Object System.Text.UTF8Encoding($false)))
Write-Host ('已安装：' + $hookPath)
Write-Host '验证：node game/tools/check_commit_msg.mjs --self-test'
