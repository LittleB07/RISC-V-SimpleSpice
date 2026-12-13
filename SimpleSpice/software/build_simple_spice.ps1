param([string]$ToolBin = $env:RISCV_TOOL_BIN)
$ErrorActionPreference = 'Stop'
if (!$ToolBin) {
    $found = Get-Command riscv-none-elf-gcc.exe -ErrorAction SilentlyContinue
    $default = 'D:/riscv_tools/xpack-riscv-none-elf-gcc-15.2.0-1-win32-x64/xpack-riscv-none-elf-gcc-15.2.0-1/bin'
    $local = Join-Path $PSScriptRoot '../../../.tools/simple-spice/xpack-riscv-none-elf-gcc-15.2.0-1/bin'
    $ToolBin = if ($found) { Split-Path $found.Source } elseif (Test-Path $default) { $default } else { $local }
}
function Run-Tool($Name, $Arguments) {
    & (Join-Path $ToolBin "riscv-none-elf-$Name.exe") @Arguments
    if ($LASTEXITCODE) { throw "$Name failed ($LASTEXITCODE)" }
}
Push-Location $PSScriptRoot
try {
    Run-Tool gcc @('-march=rv32im','-mabi=ilp32','-Os','-ffreestanding','-fno-builtin','-nostdlib',
        '-msmall-data-limit=0','-fno-pic','-fno-stack-protector','-Wl,--no-relax,--build-id=none',
        '-Tsimple_spice.ld','startup.S','simple_spice.c','-o','simple_spice.elf')
    $symbols = Run-Tool nm @('simple_spice.elf')
    if ($symbols -match '\s__[A-Za-z0-9_]+$') { throw "Unexpected runtime symbol: $symbols" }
    Run-Tool objdump @('-d','-M','no-aliases,numeric','simple_spice.elf') |
        Set-Content -Encoding ascii simple_spice.dis
    Run-Tool objcopy @('-O','binary','simple_spice.elf','simple_spice.bin')
    & python -B audit_spice.py simple_spice.bin simple_spice_riscvtest.txt
    if ($LASTEXITCODE) { throw 'Machine code audit failed' }
} finally { Pop-Location }
