$ErrorActionPreference = 'Stop'
$reportRoot = $PSScriptRoot
$compiler = (Get-Command xelatex -ErrorAction Stop).Source
$buildPath = Join-Path $reportRoot '.build'
New-Item -ItemType Directory -Path $buildPath -Force | Out-Null
Push-Location -LiteralPath $reportRoot
try {
    for ($pass = 0; $pass -lt 2; $pass++) {
        & $compiler -interaction=nonstopmode -halt-on-error '-output-directory=.build' 'main.tex'
        if ($LASTEXITCODE -ne 0) { throw "XeLaTeX failed with exit code $LASTEXITCODE" }
    }
    Copy-Item -LiteralPath (Join-Path $buildPath 'main.pdf') -Destination (Join-Path $reportRoot '实验报告.pdf')
    Write-Output (Join-Path $reportRoot '实验报告.pdf')
} finally {
    Pop-Location
}
