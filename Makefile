# shared8051 — road to GDSII (YEKVO 8051, Farid Al Ayubi)
#
#   make sim    Gate simulasi RTL: golden model Python + Icarus Verilog.
#               Harus PASS 220 retirement / 1180 clocks sebelum flow GDS.
#   make gds    Jalankan flow LibreLane Classic secara lokal.
#               Butuh: librelane terinstall + PDK sky130A (lihat README).
#               Jalur utama tetap GitHub Actions: push ke main, lalu
#               unduh final.gds dari Artifacts.
#   make clean  Hapus semua output yang dihasilkan (sim, .mem, runs/).

.PHONY: sim gds clean

sim:
	bash test/run_sim.sh

gds:
	python3 -m librelane --flow Classic \
		--pdk sky130A --pdk-root "$$HOME/.ciel" \
		--run-tag gdsii-local \
		designs/shared8051/config.yaml

clean:
	rm -rf test/sim test/*.mem artifacts librelane_flow.log
	rm -rf designs/shared8051/runs
