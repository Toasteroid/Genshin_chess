param(
    [int]$Concurrency = 0,
    [string]$Filter = 'test_*.gd',
    [int]$CpuCap = 0
)
# Thin wrapper: the single test scheduler implementation lives in test_scheduler.mjs.
# Keeps the legacy arguments (-Concurrency / -Filter), stdout contract lines and exit codes.
$ErrorActionPreference = 'Stop'
$node = Get-Command node -ErrorAction SilentlyContinue
if (-not $node) {
    Write-Output 'NODE_NOT_FOUND: test scheduler requires node.js (run_all_tests.ps1 wrapper)'
    exit 3
}
$scheduler = Join-Path $PSScriptRoot 'test_scheduler.mjs'
$argList = @($scheduler, '--filter', $Filter)
if ($Concurrency -gt 0) {
    $argList += @('--workers', [string]$Concurrency)
}
if ($CpuCap -gt 0) {
    $argList += @('--cpu-cap', [string]$CpuCap)
}
& $node.Source @argList
exit $LASTEXITCODE
