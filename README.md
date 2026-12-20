# shared8051 — Road to GDSII

Repo ini membawa CPU **shared8051** (subset 8051, dibuat di workshop YEKVO
"Build Your Own 8051 Processor", 18–19 Desember 2026) dari RTL sampai ke
**GDSII** — layout yang siap dikirim ke foundry — lewat flow
[LibreLane](https://librelane.readthedocs.io/) Classic dengan PDK
**sky130A**, dijalankan otomatis oleh **GitHub Actions**. Push ke `main`,
tunggu Actions selesai, unduh `final.gds` dari Artifacts. Tidak perlu lagi
menunggui run Colab.

> **GDSII selesai — run #6 SUCCESS (20 Desember 2026, 10m 2s).** Flow LibreLane penuh selesai: RTL sim PASS 220/1180, DRC Passed, LVS Passed, Antenna Passed, tanpa pelanggaran setup/hold/slew/cap. File `shared8051.gds` (15.721.880 byte) ada di artifact `shared8051-gds-6` run #6.

## Desainnya

- **Top:** `shared8051` (`src/core.v`) — FSM Moore 17 state, program
  **21 byte** (9 byte init + 12 byte loop, berhenti di PC=21),
  `prog_mem_21x8` yang bisa dimuat host, RAM 128×8 dengan baca
  kombinasional.
- **Blok:** `adder16` (ripple, satu adder dipakai bersama untuk PC, ADD,
  INC, DEC, dan MUL iteratif), `ram128x8`, `prog_mem_21x8`
  (`src/blocks.v`).
- **Instruksi:** 12 opcode — MOV R0/R1/R2,#imm, MOV 30H,#imm,
  MOV A,@R0, MOV B,@R1, MUL AB, ADD A,30H, MOV 30H,A, INC R0/R1,
  DJNZ R2,rel.
- **Pin top-level: 84 pin** — `clk, rst, run, host_we, host_addr[6:0],
  host_wdata[7:0], host_rdata[7:0], host_prog_we, host_prog_addr[4:0],
  host_prog_data[7:0], dbg_pc[15:0], dbg_a[7:0], dbg_b[7:0],
  dbg_psw[7:0], retire, fault, done`. Urutan pin ada di
  `designs/shared8051/pin_order.cfg` (dicek otomatis: tiap pin kena
  tepat satu regex).
- **Clock: 40 ns = 25 MHz. Bukan 100 MHz.** Place-and-route nextpnr-iCE40
  mengukur Fmax **~30,59 MHz** untuk RTL ini — jalur kritisnya baca RAM
  kombinasional → mux operand → adder ripple 16-bit (32,0 ns). 100 MHz
  itu cuma clock testbench Icarus (`always #5`), bukan Fmax yang
  terbukti. 25 MHz memberi headroom ~7 ns di atas periode minimum
  32,7 ns yang terukur di iCE40. Kalau STA gagal di 40 ns, yang
  diperbaiki RTL-nya dulu (baca RAM sinkron / pipeline jalur RAM→adder),
  bukan sekadar menaikkan periode.

## Layout (GDSII, run #6)

Render dari `shared8051.gds` hasil run #6 (KLayout, palet warna custom mirip sky130 — bukan warna default KLayout). Die 447,7 × 458,4 µm, core 189.982 µm², utilisasi placement 34,6%.

![Layout seluruh chip shared8051](docs/render/shared8051-full.png)

*Seluruh die — garis halus horizontal adalah baris standard cell, pita tebal adalah routing metal dan power strap.*

![Zoom core shared8051](docs/render/shared8051-core-zoom.png)

*Zoom core 80×80 µm di tengah — baris sel, gerbang poly, dan routing met1/met2.*

![Zoom lebar core shared8051](docs/render/shared8051-core-zoom-wide.png)

*Zoom kuadran kanan-atas core 160×160 µm — grid power strap met3 vertikal dan met4 horizontal di atas baris sel.*
Render 3D (isometrik — tiap layer dibuat bertingkat seperti model bertumpuk; ketebalan layer ilustratif dan sengaja dibesar-besarkan, bukan ketebalan proses sky130 yang sebenarnya):
![Render 3D seluruh chip shared8051](docs/render/shared8051-3d-full.png)
*Seluruh die dalam 3D — slab substrat di bawah, padang standard-cell di tengah, grid power strap met3/met4 di atas.*
![Render 3D zoom core shared8051](docs/render/shared8051-3d-core-zoom.png)
*Zoom 3D core 80×80 µm — baris sel, poly, kontak, li1, routing met1/met2, dan strap met3/met4 di atas tumpukan.*

## Alur (urut, sesuai yang diminta)

```
RTL sim (220/1180, gate) → synthesis → floorplan → placement → CTS
→ routing → STA → DRC/LVS → GDSII
```

Setiap tahap harus lolos sebelum lanjut ke berikutnya. Workflow gagal
jujur kalau ada tahap yang gagal — tidak ada yang diklaim PASS tanpa
bukti.

## Isi repo

```
.
├── src/
│   ├── blocks.v          RTL blok (adder16, ram128x8, prog_mem_21x8)
│   └── core.v            RTL top shared8051
├── test/
│   ├── tb.v              Testbench: 5 workload, 220 retirement / 1180 clock
│   ├── golden.py         Golden model Python (menghasilkan file .mem)
│   └── run_sim.sh        Gate sim: golden.py + iverilog + vvp
├── designs/shared8051/
│   ├── config.yaml       Konfigurasi LibreLane 3 (clock 40 ns, util 30%)
│   ├── shared8051.sdc    Constraint timing (tanpa remove_from_collection)
│   ├── pin_order.cfg     Urutan 84 pin (N/S/E/W)
│   └── src/              Symlink ke ../../src/*.v (supaya config.yaml
│                         tetap verbatim tanpa duplikasi RTL)
├── .github/workflows/gds.yml   GitHub Actions: sim gate + flow LibreLane
├── Makefile              make sim / make gds / make clean
└── README.md             File ini
```

## Cara pakai

### 1. Buat repo GitHub-nya (sekali saja)

```bash
# Di github.com: New repository, misal: shared8051-gds
git init
git add .
git commit -m "shared8051: RTL + LibreLane Classic flow (sky130A, 25 MHz)"
git branch -M main
git remote add origin https://github.com/<username>/shared8051-gds.git
git push -u origin main
```

### 2. Tonton Actions jalan

Buka tab **Actions** di repo → workflow **GDSII** → run yang sedang
jalan. Yang terjadi, berurutan:

1. **RTL sim gate** — install iverilog, jalankan `make sim`. Harus
   `PASS ALL: retirements=220 active_clocks=1180`. Kalau ini gagal,
   flow GDS tidak dijalankan.
2. **PDK sky130A** — diunduh otomatis oleh LibreLane (lewat ciel) ke
   `~/.ciel`, lalu di-cache antar run. Run pertama mengunduh ~2,2 GB.
3. **LibreLane 3.0.17** — diinstall lewat pip, lalu menjalankan semua
   tool EDA (Yosys, OpenROAD, Magic, KLayout, Netgen) di dalam image
   Docker resminya (`--dockerized`).
4. **Flow Classic penuh** — synthesis sampai GDSII, dengan run tag
   `gdsii-<nomor run>`.
5. **Cek final GDS** — workflow gagal kalau file `.gds` tidak ada.

### 3. Ambil hasilnya

Di halaman run yang selesai, bagian **Artifacts** →
`shared8051-gds-<nomor run>` (disimpan 30 hari). Isinya:

| File | Keterangan |
|---|---|
| `shared8051.gds` | **GDSII final** — hanya ada kalau flow selesai |
| `metrics.csv` | Ringkasan metrik run (area, sel, slack, dll.) |
| `reports/` | Laporan per tahap (timing, DRC, LVS) |
| `logs/` | Log per tahap |
| `librelane_flow.log` | Log lengkap flow |
| `rtl_sim.log`, `retirement.csv` | Bukti gate simulasi RTL |

**Jangan klaim GDSII siap sebelum STA + DRC + LVS ketiganya bersih.**
Baca `reports/` dan `metrics.csv` dulu. Kalau STA gagal di 40 ns, lihat
bagian "Kalau gagal" di bawah.

## Yang diharapkan dari run pertama

| Hal | Perkiraan |
|---|---|
| Waktu run pertama | **60–120 menit** (tarik image Docker beberapa GB + PDK 2,2 GB + flow 20–60 menit) |
| Waktu run berikutnya | **20–60 menit** (image + PDK sudah di-cache) |
| Disk yang dipakai | Image Docker + PDK ~2,2 GB + output run. Runner gratis GitHub punya ~14 GB kosong — cukup, tapi jangan heran kalau nyaris penuh. |
| Menit Actions | Akun gratis GitHub: **2.000 menit/bulan**. Satu run pertama bisa makan ~5% jatah bulanan. Jalankan manual (`workflow_dispatch`) kalau tidak mau setiap push men-trigger run. |
| Timeout job | 300 menit (5 jam). Kalau flow melebihi itu, job dimatikan GitHub. |

## Jalan lokal (opsional)

```bash
make sim    # gate RTL, butuh iverilog: sudo apt-get install -y iverilog
make gds    # flow lokal, butuh librelane + PDK sky130A terinstall
make clean  # hapus sim outputs, .mem, dan runs/
```

Jalur utama tetap GitHub Actions — `make gds` hanya untuk yang sudah
punya LibreLane di mesinnya.

## Yang sudah terverifikasi (di VM, 19 Des 2026)

- **RTL sim: PASS ALL: retirements=220 active_clocks=1180** (lokal,
  Icarus Verilog; juga PASS di Colab sebelumnya).
- **Yosys + sky130 synth: 4.276 standard cell, area ≥48.911 µm²**
  (1.310 DFF — RAM 1.024 + prog_mem 168 + kontrol/datapath 118;
  1.200 mux2 dari mux baca RAM kombinasional). Core pada util 45%:
  ~109.000 µm² (~330×330 µm).
- **Pin order:** semua 84 pin dari `core.v` cocok dengan tepat satu
  regex di `pin_order.cfg` (dicek otomatis).
- **config.yaml** hanya mereferensikan `blocks.v` + `core.v` —
  `tb.v` tidak pernah masuk sintesis.
- **SDC:** tidak ada `remove_from_collection` di baris perintah
  (perintah itu milik Synopsys DC dan gagal di OpenSTA — sudah
  diperbaiki di SDC v4 dengan daftar port eksplisit).
- **YAML workflow** sudah diparse dan valid.

## Yang belum terverifikasi (jujur)

- **Run #6 sudah membuktikan workflow-nya** — image Docker tertarik, PDK terunduh, flow selesai sampai GDSII (lihat status di atas).
- **STA/DRC/LVS belum bersih** — belum pernah ada run yang sampai ke
  sana untuk desain ini.
- **Waktu run di atas adalah perkiraan** dari pengalaman Colab
  (install 15–40 menit + flow 20–60 menit), bukan pengukuran di
  runner GitHub.

## Kalau gagal

| Gejala | Kemungkinan penyebab & langkah |
|---|---|
| Gate RTL sim gagal | Perbaiki RTL dulu. Jangan lanjut ke GDS. Baca `rtl_sim.log` + `retirement.csv`. |
| `docker: command not found` / image gagal ditarik | Runner berubah atau image `3.0.17` bermasalah. Coba ganti `LIBRELANE_VERSION` ke `3.0.16` (image ini terkonfirmasi dipakai publik, Nov 2026) — tapi ingat PDK yang cocok ikut berubah. |
| PDK gagal terunduh otomatis | Install manual di workflow: `pip install ciel`, lalu `ciel enable --pdk-family sky130 --pdk-root ~/.ciel <hash dari librelane/pdk_hashes.yaml>`. |
| Flow berhenti di tengah (timeout 300 menit) | Naikkan `timeout-minutes` di `gds.yml`, atau jalankan ulang — PDK + image sudah di-cache, jadi run kedua lebih cepat. |
| STA gagal di 40 ns | Jangan asal naikkan `CLOCK_PERIOD`. Jalur kritisnya RAM kombinasional → adder. Perbaiki RTL (baca RAM sinkron / pipeline), lalu ulangi. Catat alasannya di config. |
| DRC/LVS gagal | Ubah floorplan/utilisasi di `config.yaml` (`FP_CORE_UTIL`), bukan RTL-nya. |
| Disk penuh di runner | Itu batas runner gratis (~14 GB). Hapus cache PDK lama atau pindah ke self-hosted runner. |

## Catatan lain (batas desain ini)

- **84 pin terlalu banyak untuk wrapper Tiny Tapeout** (8+8 pin).
  Untuk tapeout, `dbg_*` harus dipangkas atau di-mux. Repo ini
  mengejar GDSII-nya dulu, bukan tapeout.
- **RAM/prog_mem berupa flip-flop, bukan SRAM macro** — 1.310 DFF
  ≈ 26.225 µm², lebih dari 50% area sel, dan jalur baca
  kombinasionalnya adalah jalur kritis. SRAM macro adalah perbaikan
  area/timing berikutnya, bukan bagian langkah ini.
- `done` adalah sinyal kombinasional dari state+PC (bukan register).
  SDC memberi output delay 8 ns untuknya; kalau STA mengeluh di jalur
  ini, itu yang pertama diperiksa.
- `len=0` tetap tidak valid (DJNZ membungkus ke 255 iterasi).

## Alternatif yang dipertimbangkan (kenapa dipilih jalur ini)

- **Nix (dipakai di Colab, `CELL_GDS02`):** cara install resmi yang
  utama menurut dokumentasi LibreLane, dan sudah terbukti di Colab
  teman (smoke test PASS). Tapi di GitHub Actions, install Nix +
  unduh tool EDA beberapa GB di setiap run lebih berat dan lebih
  rapuh daripada Docker yang sudah tersedia di runner.
- **Docker langsung (`docker run ghcr.io/librelane/librelane:3.0.17
  …`):** valid dan dipakai beberapa proyek (mis. tutorial Medium,
  Desember 2026). Tapi harus me-mount repo + PDK sendiri dan
  menjalankan `ciel` manual. Jalur `--dockerized` lewat pip melakukan
  hal yang sama secara otomatis, dan itulah yang didokumentasikan
  LibreLane — jadi dipilih yang ini.
- **Nix di GitHub Actions** (`DeterminateSystems/nix-installer-action`,
  dipakai CI LibreLane sendiri): paling setia ke upstream, tapi
  overkill untuk satu desain dan satu job.

## Sumber

- Dokumentasi LibreLane: <https://librelane.readthedocs.io/>
- Repo LibreLane: <https://github.com/librelane/librelane>
- Tutorial UCSC VLSI-DA (instalasi Nix/Docker, contoh SPM, isi run
  dir): <https://vlsida.github.io/chip-tutorials/librelane.html>
- LibreLane di PyPI (rilis 3.0.17, 26 Okt 2026):
  <https://pypi.org/project/librelane/>
- Pola pinning image + PDK lewat `ciel` (image `3.0.16` terkonfirmasi):
  <https://ketuna.online/blog/reproducible-physical-design-flows.html>
- Contoh pemakaian image Docker langsung (`ghcr.io/librelane/
  librelane:2.4.13`):
  <https://medium.com/@sachin2001g/from-systolic-arrays-to-silicon-layout-implementing-a-2-2-int8-array-on-skywater-130nm-with-f53bb254706f>

## Asal-usul

RTL, config, SDC, dan pin order di repo ini diambil verbatim dari
`CELL_GDS02_v2.py` (folder `8051-gds`), yang sudah diverifikasi di
Colab dan lokal pada 18–19 Desember 2026. Satu-satunya perubahan isi:
satu baris komentar di `config.yaml` yang menunjuk ke file
`run_librelane.py` lama diganti ke `make gds` / workflow repo ini, dan
`golden.py` diberi definisi `write()` lokal supaya bisa jalan sendiri.
Tidak ada yang diambil dari notebook teman kecuali metode install Nix
yang sudah dicatat di `CELL_GDS02` — RTL, clock 20 ns, util 35, dan pin
order teman **tidak** dipakai.
