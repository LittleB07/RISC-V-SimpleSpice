##=======================================================================
##  Project     : RISC-V FPU CPU (datapath)
##  FileName    : 0_setup.tcl
##  Function    : Design Compiler environment & SMIC 65nm library setup
##=======================================================================

# Directory Structure (run from cpu_dc/run)
set LIB_HOME        "../lib"
set SOURCE_DIR      "../source"
set UNMAPPED_DIR    "../unmapped"
set MAPPED_DIR      "../mapped"
set SCRIPT_DIR      "../script"
set REPORT_DIR      "../report"

# Design & Library Selection
# Switch between tt (typical) and ss (worst-case) as needed:
#   scc65nll_hs_rvt_tt_v1p2_25c_basic.db
#   scc65nll_hs_rvt_ss_v0p9_125c_basic.db
set TOP_DESIGN      "datapath"
set LIBRARY_NAME    "scc65nll_hs_rvt_tt_v1p2_25c_basic"
set SYN_LIB_DIR     "/apps/EDAs/synopsys/2017/syn/N-2017.09-SP4/libraries/syn"

set search_path     [list "." $SYN_LIB_DIR $LIB_HOME $SOURCE_DIR]

# Library Definition
set target_library      "$LIB_HOME/${LIBRARY_NAME}.db"
set synthetic_library   [list "$SYN_LIB_DIR/dw_foundation.sldb" \
                              "$SYN_LIB_DIR/standard.sldb"]
set link_library        [concat "*" $target_library $synthetic_library]
set symbol_library      "$LIB_HOME/SCC65NLL_HS_RVT_V2p0.sdb"

# Synthesis Options
set verilogout_no_tri               true
set auto_wire_load_selection        false
set sh_enable_line_editing          true
set hdlin_auto_save_templates       true
set hdlin_check_no_latch            true
set verilogout_show_unconnected_pins true

# Cache & Work Library
set cache_write "../cache"
set cache_read  $cache_write

file mkdir analyzed
define_design_lib DEFAULT -path analyzed

alias rc "report_constraint -all_violators"
alias h  "history"

set command_log_file "./command.log"
