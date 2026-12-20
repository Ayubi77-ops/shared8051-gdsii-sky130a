#!/usr/bin/env bash
# Gate simulasi RTL shared8051: golden model Python + Icarus Verilog.
# Dijalankan dari direktori test/ (atau lewat `make sim` dari root repo).
# Harus berakhir dengan: PASS ALL: retirements=220 active_clocks=1180
# Kalau gagal, jangan jalankan flow GDS — perbaiki RTL dulu.
set -euo pipefail
cd "$(dirname "$0")"

if ! command -v iverilog >/dev/null 2>&1; then
    echo "ERROR: iverilog tidak ditemukan. Install dulu:" >&2
    echo "  Ubuntu/Debian: sudo apt-get install -y iverilog" >&2
    exit 1
fi

python3 golden.py
mkdir -p sim
iverilog -g2012 -s tb -o sim/rtl.vvp ../src/blocks.v ../src/core.v tb.v
vvp sim/rtl.vvp +vcd=sim/sim.vcd +trace=sim/retirement.csv 2>&1 | tee sim/rtl_sim.log
grep -q "PASS ALL: retirements=220 active_clocks=1180" sim/rtl_sim.log
echo "RTL SIM GATE: PASS (220 retirement / 1180 clocks)"
