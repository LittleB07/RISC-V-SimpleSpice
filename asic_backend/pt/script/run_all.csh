#!/bin/csh
source /apps/EDAs/cshrc/cshrc_syn
mkdir -p ../report
echo ">>> Running PrimeTime STA: TT (1.2V, 25C) ..."
pt_shell -f ../script/run_tt.tcl | tee pt_tt.log
echo ">>> Running PrimeTime STA: SS (0.9V, 125C) - Worst Setup Corner ..."
pt_shell -f ../script/run_ss.tcl | tee pt_ss.log
echo ">>> Running PrimeTime STA: FF (1.32V, 0C) - Worst Hold Corner ..."
pt_shell -f ../script/run_ff.tcl | tee pt_ff.log
echo ">>> All 3 corners finished!"
