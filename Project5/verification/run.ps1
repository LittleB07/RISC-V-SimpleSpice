[CmdletBinding()]
param([ValidateSet('all','word','byte','half','addsub','logic','shift','compare','upper','branch','jump','mul','div','fadd','fsub','fmul','fdiv')][string]$Family='all',
      [string]$OutDir, [string]$VivadoBin='C:\Xilinx\Vivado\2019.1\bin')
$ErrorActionPreference='Stop'
$repo=(Resolve-Path (Join-Path $PSScriptRoot '..')).Path
if(!$OutDir){$OutDir=Join-Path $repo ("Project5.sim/checks/"+$Family+"-"+[guid]::NewGuid().ToString('N').Substring(0,8))}
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
Push-Location -LiteralPath $OutDir
try {
 $rtl=Join-Path $repo 'Project5.srcs/sources_1/new'
 $top=if($Family -eq 'all'){'tb_classroom'}else{"tb_$Family"}
 & python -B (Join-Path $PSScriptRoot 'reference.py') class_expected.mem
 if($LASTEXITCODE){throw 'Reference generation failed'}
 Copy-Item -LiteralPath (Join-Path $rtl 'riscvtest.txt') -Destination .
 $bench=Join-Path $repo 'Project5.srcs/sim_1/new'
 $files=@(Get-ChildItem -LiteralPath $rtl -Filter '*.v' | ForEach-Object FullName)+@(Get-ChildItem -LiteralPath $bench -Filter '*.v' | ForEach-Object FullName)
 & (Join-Path $VivadoBin 'xvlog.bat') --relax @files
 if($LASTEXITCODE){throw 'Compilation failed'}
 & (Join-Path $VivadoBin 'xelab.bat') --relax --debug typical $top -s classroom
 if($LASTEXITCODE){throw 'Elaboration failed'}
 $names=@('word','byte','half','addsub','logic','shift','compare','upper','branch','jump','mul','div','fadd','fsub','fmul','fdiv')
 $cores=if($Family -eq 'all'){@($names | ForEach-Object {"/tb_classroom/$($_)_test/c"})}else{@("/$top/c")}
 $tcl=@(('foreach scope {'+($cores -join ' ')+'} {'),'  log_wave [get_objects $scope/*]','}','run all','quit')
 [IO.File]::WriteAllText((Join-Path (Get-Location) 'record.tcl'),($tcl -join [Environment]::NewLine),[Text.Encoding]::ASCII)
 & (Join-Path $VivadoBin 'xsim.bat') classroom -wdb course.wdb -tclbatch record.tcl -log course.log
 if($LASTEXITCODE){throw 'Simulation failed'}
 if((Select-String -Path course.log -Pattern '^END ').Count -ne $cores.Count){throw 'Incomplete simulation'}
 & python -B (Join-Path $PSScriptRoot 'check_trace.py') course.log $Family
 if($LASTEXITCODE){throw 'Trace check failed'}
 & python -B (Join-Path $PSScriptRoot 'write_wave_views.py') $Family
 if($LASTEXITCODE){throw 'Wave configuration generation failed'}
 Write-Host "Verified $Family in $((Get-Location).Path)"
}finally{Pop-Location}
