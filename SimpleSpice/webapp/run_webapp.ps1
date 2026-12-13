param([int]$Port = 8765)
$ErrorActionPreference = 'Stop'
if (!(Test-Path (Join-Path $PSScriptRoot '../software/simple_spice_riscvtest.txt'))) {
    & (Join-Path $PSScriptRoot '../software/build_simple_spice.ps1')
}
& python -B (Join-Path $PSScriptRoot 'server.py') --port $Port
exit $LASTEXITCODE
