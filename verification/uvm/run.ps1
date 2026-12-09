param(
    [ValidateSet('supported','integer','float','division','all','divider')][string]$Suite = 'supported',
    [ValidatePattern('^[A-Za-z]+(\.[Ss])?$')][string]$Instruction,
    [string]$RtlDir,
    [switch]$Wave,
    [int]$Seed = 20261204
)
$ErrorActionPreference = 'Stop'
if ($Instruction -and $PSBoundParameters.ContainsKey('Suite')) { throw 'Choose -Instruction or -Suite.' }
$selection = if ($Instruction) { $Instruction.ToUpperInvariant() } else { $Suite }
$root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '../..')).Path
$rtl = if ($RtlDir) { (Resolve-Path -LiteralPath $RtlDir).Path } else { Join-Path $root 'RISCV_CPU.srcs/sources_1/new' }
$defines = @('-d','UVM_NO_DPI')
if (Test-Path -LiteralPath (Join-Path $rtl 'fp_addsub.v')) {
    $defines += @('-d','PROJECT_FLOAT')
} elseif ($selection -in 'all','supported') {
    $selection = 'integer'
} elseif ($selection -eq 'float' -or $selection -like '*.S') {
    throw "The selected RTL directory has no floating-point unit: $rtl"
}
$vivadoBin = Split-Path (Get-Command xvlog.bat -ErrorAction Stop).Source
$uvm = Join-Path (Split-Path $vivadoBin) 'data/system_verilog/uvm_1.2'
$runId = (Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + [guid]::NewGuid().ToString('N').Substring(0,6)
$out = Join-Path $root "RISCV_CPU.sim/uvm/$selection-$runId"
New-Item -ItemType Directory -Path $out -Force | Out-Null
Write-Host "Run directory: $out"
Push-Location -LiteralPath $out
try {
    if ($Suite -ne 'divider') {
        & python -B (Join-Path $PSScriptRoot 'vectors.py') $selection 'vectors.txt' --seed $Seed
        if ($LASTEXITCODE) { throw 'Vector generation failed.' }
    }
    Copy-Item -LiteralPath (Join-Path $rtl 'riscvtest.txt') -Destination .
    $files = @(Get-ChildItem -LiteralPath $rtl -Filter '*.v' | ForEach-Object FullName)
    $files | ForEach-Object {
        '{0}  {1}' -f (Get-FileHash -LiteralPath $_ -Algorithm SHA256).Hash, (Split-Path $_ -Leaf)
    } | Set-Content -LiteralPath rtl-sha256.txt -Encoding ascii
    & (Join-Path $vivadoBin 'xvlog.bat') --relax @files
    if ($LASTEXITCODE) { throw 'RTL compilation failed.' }
    & (Join-Path $vivadoBin 'xvlog.bat') -sv @defines -i $uvm -i $PSScriptRoot (Join-Path $PSScriptRoot 'tb_uvm.sv')
    if ($LASTEXITCODE) { throw 'UVM compilation failed.' }
    & (Join-Path $vivadoBin 'xelab.bat') --relax tb_uvm -debug typical -s cpu_uvm
    if ($LASTEXITCODE) { throw 'Elaboration failed.' }
    $options = @()
    if ($Suite -eq 'divider') { $options = @('-testplusarg','DIVIDER_UNIT') }
    if ($Wave) {
        Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'wave.tcl') -Destination .
        $options += @('-tclbatch','wave.tcl','-wdb','cpu.wdb')
    } else {
        $options += '-runall'
    }
    & (Join-Path $vivadoBin 'xsim.bat') cpu_uvm @options -log results.log
    if ($LASTEXITCODE) { throw 'Simulation failed.' }
    $log = Get-Content -LiteralPath results.log
    if (!($log -match '\[RESULT\].* failed=0\s*$') -or
        !($log -match '^\s*UVM_ERROR\s*:\s*0\s*$') -or !($log -match '^\s*UVM_FATAL\s*:\s*0\s*$')) {
        throw "UVM checks failed or run incomplete. See $out/results.log"
    }
} finally {
    Pop-Location
}
