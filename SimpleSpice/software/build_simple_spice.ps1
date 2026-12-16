param([string]$ToolBin = $env:RISCV_TOOL_BIN)
$ErrorActionPreference = 'Stop'
$previous = $env:RISCV_TOOL_BIN
if ($ToolBin) { $env:RISCV_TOOL_BIN = (Resolve-Path -LiteralPath $ToolBin).Path }
Push-Location (Split-Path -Parent $PSScriptRoot)
try {
    # Only this explicit offline build updates the default Vivado IMEM image.
    @'
import sys
sys.path[:0] = ['webapp', 'verification']
from regression import BASE
from engine import pack_inputs, IMAGE
from compiler import compile_for_params

result = compile_for_params(*pack_inputs(BASE))
IMAGE.write_bytes(result['image_bytes'])
print(IMAGE, len(result['words']), 'words', result['sha256'])
'@ | python -B -
    if ($LASTEXITCODE) { throw "Plan B compilation failed ($LASTEXITCODE)" }
} finally {
    Pop-Location
    $env:RISCV_TOOL_BIN = $previous
}
