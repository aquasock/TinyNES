## 1 COMMIT Unreleased 2026-10-12T06:30:29-07:00

#### Coming From:

Unreleased e6a0556

#### Purpose:

Establish the first open-flow AE350 hardware gate, in which a minimal AE350 ROM program writes an AHB status word and FPGA fabric reports it on the FPGA UART, and record its first hardware results.

#### Outcome:

Added `fpga/ae350_uart/ae350_uart.sv` with its `.cst` and `.sdc`, the open-flow build script `tools/build_ae350_uart.sh` (Yosys, the GW5AST-138C nextpnr-himbaechel fork and the Apicula fork; no Gowin EDA or generated vendor IP), the one-wire UART probe `tools/check_ae350_uart.py`, the testbench `tests/ae350_uart_tb.sv`, a README describing the gate and its diagnostics, and an MIT `LICENSE`. `TINY_NES_UART_DIAG=1` builds a fabric-only UART diagnostic and `TINY_NES_UART_DIAG=2` builds a CPU-bus trace that reports `ADDR`, `ROM` and `AHB` latches, which observe the reset-vector region on the ROM address bus, a valid ROM AHB transfer, and the expected status write. The available open chip database omits `ROM_HADDR29`, `EXTS_HWDATA3`, `EXTS_HWDATA0` and `EXTS_HADDR31`, so the status write uses mapped data bit 4 and the select; this is an open-toolchain mapping gap, not a silicon limit. All three builds passed, and the normal, diagnostic and trace simulations passed. On hardware in one-wire mode (FT2232 `0403:6010`, UART on `/dev/ttyUSB1`), SRAM loads with `openFPGALoader -b tangmega138k` completed with `DONE`. The normal image was silent on two loads. The fabric-only diagnostic printed `UART DIAGNOSTIC!` on two separate occasions, proving the 50 MHz input, PLL, reset release, UART logic, U15 pin and serial path, but not the AE350 core clock. Earlier trace images with `TRST_IN` at 0 and then 1 both reported `ROM=0 AHB=0`, so deasserting JTAG test reset did not help. The final trace image with `ADDR` observation, SHA-256 `89fc136ef7fbcb0b69919193a207a9aaca1f8d6bbc896765adf3be96a91c3fd1` and 184.16 MHz reported bus Fmax, was loaded after a cold boot at the user's direction; the first load produced no UART bytes while the control diagnostic passed immediately afterward, and a reload of the same trace image then reported `ADDR=0 ROM=0 AHB=0` on every line. The AE350 therefore never presents its reset-vector region on the ROM address bus, which directs attention to its clock, reset or output-port mapping in the open flow rather than to ROM contents. The probe matches `--expect` only as a complete CRLF-terminated line, so partial patterns report failure. The milestone `TinyNES AE350 OK` was not observed. The core-syntax audit passed.

#### Next Steps:

Compare the AE350 clock, reset and output-port connections in `fpga/ae350_uart/ae350_uart.sv` against Tang-Phosphor's working Gowin-flow AE350 smoke design and the Apicula AE350 port map, covering every reset and power-on-reset input, any clock enable or gate, and which PLL output drives the core clock, then propose a corrected trace image with a core-clock activity indicator for hardware testing.

#### Files Modified:

- .gitignore
- LICENSE
- README.md
- fpga/ae350_uart/ae350_uart.sv
- fpga/ae350_uart/ae350_uart.cst
- fpga/ae350_uart/ae350_uart.sdc
- tests/ae350_uart_tb.sv
- tools/build_ae350_uart.sh
- tools/check_ae350_uart.py

#### Status:

- Build: PASS
- Deployment: PASS
- User Test: FAIL

---

## 2 COMMIT Unreleased 2026-10-12T08:02:35-07:00

#### Coming From:

Unreleased 0a4437d

#### Purpose:

Isolate why the open-flow AE350 trace image reported `ADDR=0 ROM=0 AHB=0` while the same RTL built by Gowin EDA passed, and correct the open toolchain so the AE350 fetches and writes over AHB.

#### Outcome:

The AE350 core clock in `fpga/ae350_uart/ae350_uart.sv` was lowered to 75 MHz (`ODIV1_SEL` 10) for bring-up. A Gowin IDE 1.9.11.03 build of the same RTL, used only as an out-of-product control, passed with `ADDR=1 ROM=1 AHB=1`, which ruled out the RTL and silicon. Three toolchain diagnostics did not change the open-flow result: a 75 MHz core clock, the PLL attribute 211 value 2 measured from the vendor bitstream (B), and routing `PLL_R[0]` `CLKOUT0` onto the global network through `TRPLL0CLK0` (C). A Gowin vehicle that pinned all 495 `AE350_SOC` outputs and all 415 inputs to registers showed that the Apicula output map agreed with the vendor on only 2 of 495 bits while the input map and every constant tie matched, so the measured output map (E) was committed to the Apicula fork as `d8eb183` on `aquasock` `epic/gw5ast138c`. Bit-level repacks of the open-flow design, changing only the centre clock-spine mux, the core-clock hop bits, the vendor clock-routing bits and the vendor bitstream header, all still failed, while our packer writing the vendor's tile image passed with or without our extra PLL and spine-enable bits and without the vendor's unused-IO defaults, which placed the fault in clock routing or placed logic rather than in the bitstream writer. In the build with B, C and E, the AE350 bus-clock taps were fed from row-0 `GB10` through `GBO0` at column 165, but no row-10 bits programmed that column's `GT00` from a spine, whereas the vendor feeds column 162 `GT00` from `SPINE27` at row 10. With B and C reverted, the chipdb regenerated and nextpnr rebuilt, all three images built, the normal and diagnostic simulations passed, and the trace image, SHA-256 `fa79e598f9005b486f0b71a7be56d91d9347f615e32908350ad051f6e3918539` at 184.16 MHz reported bus Fmax, loaded with `DONE` and reported `ADDR=1 ROM=1 AHB=1` on two separate loads, the first open-flow proof that the AE350 fetches its reset vector and completes the status write. That image routes `AHB_CLK`, `APB_CLK`, `DDR_CLK` and `RTC_CLK` through general fabric wires rather than the global clock network, so the pass depends on placement: the normal image, SHA-256 `65ed28074be6ae72918b2980ecabc85a7af6997470f9bb24172936bb6f3d55eb`, received a different fabric clock route, loaded with `DONE` and stayed silent for 20 seconds with the probe already listening. These hardware results came from agent-run probes in one-wire mode, and the milestone `TinyNES AE350 OK` was not observed. The core-syntax audit passed.

#### Next Steps:

Route the AE350 bus clocks over the global clock network into the row-0 `AE350_SOC` clock taps the way the vendor does, by fixing nextpnr's global router or the Apicula row-0 branch and row-10 tap description so a `GBO0` branch used by row 0 is always fed from a spine, then rebuild the normal image and have the user confirm `TinyNES AE350 OK` on hardware. Because the output map is now complete, the status write can then decode the full `EXTS_HADDR` and `EXTS_HWDATA` instead of the bit-4 and select workaround.

#### Files Modified:

- fpga/ae350_uart/ae350_uart.sv

#### Status:

- Build: PASS
- Deployment: PASS
- User Test: FAIL

---

## 3 COMMIT Unreleased 2026-10-12T08:38:26-07:00

#### Coming From:

Unreleased ce92755

#### Purpose:

Raise the AE350 A25 core clock to 750 MHz and measure the rate it actually runs at on hardware before fixing the bus-clock routing.

#### Outcome:

`fpga/ae350_uart/ae350_uart.sv` now divides the 750 MHz VCO by 1 on `PLL_R[0]` `CLKOUT1` for `CORE_CLK` and keeps the 75 MHz bus on `CLKOUT0`. After the status write, the ROM program loops storing `mcycle` to `0xe8000004`, and fabric pairs each stored value with a Gray-coded count of the 50 MHz board oscillator taken in the same bus cycle, so the measured rate does not depend on the PLL configuration. The trace line now ends with `CYC` and `REF` hex fields, `tools/check_ae350_uart.py --clock N` derives the core clock from consecutive pairs and matches only complete lines that begin with the expected text, the testbench checks the pairing and both fields, `tools/build_ae350_uart.sh` accepts `TINY_NES_SEED` for the nextpnr placement seed, and the README describes the measurement. The normal, diagnostic and trace simulations passed. The normal and diagnostic images built; the default-seed trace build failed nextpnr's hold check on seven `bus_clk` paths with up to 2.14 ns of clock skew, a consequence of the fabric-routed bus clock recorded in entry 2, and a seed sweep gave hold-clean results for seeds 2, 3, 5, 6 and 7 but not 4. The seed-2 trace image, SHA-256 `0fc643d5ff77307993a3e8d40693e9f9be9bb2fb4025950cadbb19ddb4f15ee7` at 138.12 MHz reported bus Fmax with the dedicated core-clock hop present, was first silent, as was a rebuilt diagnostic from `ce92755`, until the user power-cycled the board, which re-enumerated the FT2232 bridge. After that, three separate loads of the trace image each reported `ADDR=1 ROM=1 AHB=1` with an advancing cycle pair, and every 0.899 s interval measured 750.0000 MHz, so the A25 runs at full rate under the open flow. The normal image, SHA-256 `c854bec0964fb19c5acc58d3fc1013f9d2526ebd1be2cccd7a9187ed7d94922f`, loaded with `DONE` and stayed silent with the probe already listening, consistent with its different fabric bus-clock route. Reference record DEV-008 records the clock source, the measured rate and Gowin's 200 MHz bus limit. The user accepted the measurement as a pass. The core-syntax audit passed.

#### Next Steps:

Route the AE350 bus clocks over the global clock network into the row-0 `AE350_SOC` clock taps the way the vendor does, by fixing nextpnr's global router or the Apicula row-0 branch and row-10 tap description so a `GBO0` branch used by row 0 is always fed from a spine, then rebuild the normal image without a seed and have the user confirm `TinyNES AE350 OK` on hardware before replacing the bit-4 and select status check with a full `EXTS_HADDR` and `EXTS_HWDATA` decode.

#### Files Modified:

- README.md
- fpga/ae350_uart/ae350_uart.sv
- tests/ae350_uart_tb.sv
- tools/build_ae350_uart.sh
- tools/check_ae350_uart.py

#### Status:

- Build: PASS
- Deployment: PASS
- User Test: PASS

---

## 4 COMMIT Unreleased 2026-10-12T08:49:40-07:00

#### Coming From:

Unreleased c3567bc

#### Purpose:

Add a general parallel build-sweep tool that compares design variants across nextpnr seeds for timing, resource use and clock routing without loading the board.

#### Outcome:

Added `tools/sweep.py` and the design description `tools/designs/ae350_uart.json`, and documented them in the README. The tool synthesises each variant once, places and routes every variant and seed in a parallel pool, optionally packs the results in a smaller pool, and writes `results.csv`, `results.json` and `summary.txt` with each run's nextpnr status and first error, Fmax per clock, hold violations, used resources, placement wirelength, dedicated clock-routing misses per net, clock route length in pips, run time and peak memory. Measured per run, synthesis took 0.6 s, nextpnr about 3 s and 120 MB, and an Apicula pack about 7 s and 1.7 GB, so 16 parallel place-and-route jobs fit this 28-thread, 15 GB machine while packing defaults to four at a time. A three-seed trace check reproduced the seed-2 trace image byte for byte as SHA-256 `0fc643d5ff77307993a3e8d40693e9f9be9bb2fb4025950cadbb19ddb4f15ee7` and the two seed-4 hold violations, so place and route is deterministic per seed. The sweep of normal and trace over seeds 1 to 16 with 16 jobs and clean packing finished place and route 7.6 s after synthesis and packed 27 images by 57.8 s. All 16 normal runs were hold-clean, with `bus_clk` Fmax from 144.53 to 186.25 MHz, while 11 of 16 trace runs were clean and seeds 4, 11, 13, 14 and 16 failed with 2, 1, 8, 4 and 8 hold violations, with clean `bus_clk` Fmax from 131.53 to 179.34 MHz. In every run, `bus_clk` missed dedicated clock routing on every sink, 70 in normal and 297 in trace, so the whole bus clock, including all fabric registers and not only the four `AE350_SOC` taps, is carried on general routing with a seed-dependent route of 127 to 210 pips in normal and 370 to 638 in trace; only `sys_clk` used a global buffer, and `core_clk` always took its one-pip dedicated hop. Hold failures therefore grow with the number of bus-clock registers, and the routing fix has to bring `PLL_R[0]` `CLKOUT0` onto the global network for all of its sinks. No image from this cycle was loaded, and the user did not test hardware. The core-syntax audit passed.

#### Next Steps:

Make nextpnr route `PLL_R[0]` `CLKOUT0` onto the global clock network for every `bus_clk` sink, including the row-0 `AE350_SOC` taps fed from a row-10 spine the way the vendor does, then use the sweep to confirm that dedicated-routing misses drop to zero and hold failures disappear across seeds before the user checks `TinyNES AE350 OK` on hardware.

#### Files Modified:

- README.md
- tools/designs/ae350_uart.json
- tools/sweep.py

#### Status:

- Build: PASS
- Deployment: N/A
- User Test: N/A

---

## 5 COMMIT Unreleased 2026-10-12T10:05:09-07:00

#### Coming From:

Unreleased 4f93827

#### Purpose:

Route the AE350 bus clock from `PLL_R[0]` `CLKOUT0` over the global clock network for every sink so that the normal image runs on hardware and hold failures stop depending on the placement seed.

#### Outcome:

The aquasock forks on `epic/gw5ast138c` carry the fix: Apicula `f20633a` links `PLL_R[0]` `CLKOUT0` to the clock-plane wire `TRPLL0CLK0` (change C) and drops the centre-mux entries from top-edge PLL wires into the BOTTOM-half spines, and nextpnr `5796d407` lets the global router take a PLL output through such a wire as its first hop. With C alone, the sweep was clean but every image was silent on hardware, including with PLL attribute 211 set to 2 (B), because nextpnr took `bus_clk` in at `(54,88) SPINE16` and out through `CBRIDGEOUT_BOTTOM0`. A PLL-to-UART test design built with both flows printed `PLL OK` from the open flow's `(54,93) SPINE8` entry and went silent with that bridge mux cleared. Repacking the silent AE350 trace image with only the entry and the `(27,96)` and `(81,87)` bridge muxes moved to `(54,93) SPINE10` and `CBRIDGEOUT_TOP2` made it report `ADDR=1 ROM=1 AHB=1` on two loads while the unpatched image stayed silent, which reference record DEV-009 records. With the restricted chipdb regenerated and nextpnr rebuilt, `tools/sweep.py` over normal and trace with seeds 1 to 16 was 32 of 32 clean with no hold violations and one dedicated-routing miss per run, `bus_clk` Fmax was 162.39 to 193.84 MHz in normal and 127.16 to 174.16 MHz in trace, and every seed entered at `(54,93)`. Trace seeds 1 and 2 reported `ADDR=1 ROM=1 AHB=1` at 750 MHz and normal seeds 1 and 2 printed `TinyNES AE350 OK`, the first open-flow pass of the milestone. B was then reverted, and the seed-2 repacks without it passed again: trace SHA-256 `d77e89e74a10047c9e3f72f3c135f9d804e135f10d00780c44e423e4e6af8fe5` and normal SHA-256 `f32a72cd0a4bcd19abe84017af0304cbc0e554acfb5bacb884ff91b6a3c0ee55`. These were agent-run SRAM loads in one-wire mode with the user's board, and the user approved the revised plan and the results. The core-syntax audit passed.

#### Next Steps:

Replace the bit-4 and select status check in the AE350 gate with a full `EXTS_HADDR` and `EXTS_HWDATA` decode, and confirm `TinyNES AE350 OK` on hardware from an unseeded normal build.

#### Files Modified:

None.

#### Status:

- Build: PASS
- Deployment: PASS
- User Test: PASS

---

## 6 COMMIT Unreleased 2026-10-12T10:15:49-07:00

#### Coming From:

Unreleased 6534144

#### Purpose:

Replace the AE350 gate's bit-4 and select status check with a full `EXTS_HADDR` and `EXTS_HWDATA` decode so that `TinyNES AE350 OK` proves every address and data bit of the measured AE350 output map on hardware.

#### Outcome:

The ROM in `fpga/ae350_uart/ae350_uart.sv` is now sixteen RV32I words, encoded by hand and checked with the capstone disassembler, that store `0xa5a5a5a5`, `0x5a5a5a5a`, `0xffffffff`, `0` and a walking one to `0xe8000000`, 36 writes in all, before the `mcycle` loop to `0xe8000004`. Unused ROM addresses now return a self-jump. The gate compares all 32 bits of `EXTS_HADDR` with those two addresses and each status write's data with the expected pattern. `TinyNES AE350 OK` is sent only after all 36 match. The first write to any other address, any data mismatch, or an extra pattern write instead sends `BAD N=nn A=aaaaaaaa D=dddddddd` with the pattern index, address and received data, and the trace field shows `AHB=E`. `tests/ae350_uart_tb.sv` drives the writes back to back with overlapping address and data phases and gains a `FAULT` parameter. The normal, diagnostic and trace simulations passed, as did a flipped data bit, which reported `BAD N=05 A=e8000000 D=00000003`, and a cleared address bit 31, which reported `BAD N=09 A=68000000 D=00000020`. `tools/check_ae350_uart.py` now fails at once on a `BAD` or `AHB=E` line and prints it, and the README describes the decode. Unseeded builds passed with bus Fmax 113.33 MHz for normal and 103.22 MHz for trace. `tools/sweep.py` over normal and trace with seeds 1 to 16 was 32 of 32 clean with no hold violations. `bus_clk` Fmax was 99.44 to 118.26 MHz in normal and 97.49 to 108.67 MHz in trace, down from entry 5 because of the comparators but above the 75 MHz target. In one-wire mode the unseeded normal image, SHA-256 `ae9babe6643fc360b227b46e1d74bc715d2391c9d3fb4db0c2f498f8b3327e5f`, printed `TinyNES AE350 OK` on two loads. The unseeded trace image, SHA-256 `d12c2c1911fe82182e162b93cdab400b93888fd28790760dba60a7f2f2ba3421`, reported `ADDR=1 ROM=1 AHB=1` with the core clock measured at 750.0000 MHz over four intervals. The measured Apicula output map is therefore exact for every `EXTS_HADDR` and `EXTS_HWDATA` bit, including `EXTS_HADDR31`, `EXTS_HWDATA0` and `EXTS_HWDATA3`, which entry 1 recorded as missing. These were agent-run SRAM loads on the user's board, and the user accepted the result. The core-syntax audit passed.

#### Next Steps:

The AE350 UART gate is complete, so the next cycle should propose the next TinyNES milestone for user approval. The README paragraph that says the AE350 bus clocks reach the core through general fabric routing has been out of date since entry 5 and should be corrected in that cycle.

#### Files Modified:

- README.md
- fpga/ae350_uart/ae350_uart.sv
- tests/ae350_uart_tb.sv
- tools/check_ae350_uart.py

#### Status:

- Build: PASS
- Deployment: PASS
- User Test: PASS

---

## 7 COMMIT Unreleased 2026-10-12T12:02:53-07:00

#### Coming From:

Unreleased 9efedb5

#### Purpose:

Give the AE350 a boot ROM, RAM and fabric registers so that C firmware built with an installed RISC-V toolchain runs on the A25 and tests its RAM with the caches off and on, as the first step from the UART gate toward running Nestopia.

#### Outcome:

xPack GNU RISC-V Embedded GCC 15.2.0-1 is installed in `~/tools` and recorded as TOOL-018. `firmware/boot/` builds a 32 KiB boot image with `-nostdlib` and libgcc alone. `fpga/ae350_soc/` puts it in a block-RAM boot ROM on the ROM port at `0x80000000`, a 64 KiB block RAM on the RAM port at `0x40000000`, and UART, ID and scratch registers in the EXTS window. The firmware checks the registers, tests the RAM with the caches off and then on, and prints `TinyNES AE350 C OK UNC=<cycles> CAC=<cycles>`. If the CPU writes nothing, the fabric prints a `NOBOOT` report of the port counts instead. The testbench `tests/ae350_soc_tb.sv` and gate-level checks of the boot ROM and RAM against the Gowin primitive models passed. `tools/build_ae350_soc.sh` builds the image, and `tools/sweep.py` gained a `prebuild` step and `tools/designs/ae350_soc.json`. The first image was silent on hardware. A `CPU_HOLD` diagnostic (`TINY_NES_SOC_DIAG=1`) showed the fabric and UART working. A `CPU_TX_DROP` diagnostic (`TINY_NES_SOC_DIAG=2`) showed the firmware passing every uncached test and then stopping straight after it set `mcache_ctl` to 3 and ran `fence.i`. The `NOBOOT` report gained the last RAM address, a port state word, and the first and last addresses of RAM-port transfers outside the RAM window. Varying only the cache bits showed that the A25 makes instruction fetches to address 0 on the RAM port, which it does not execute: single reads with the caches off and 32-byte WRAP4 line fills with the I-cache on. They got ERROR without trapping when one cache or neither was on, but with both caches on the core stopped for good after one at `0x18`. `ahb_ram.sv` now answers an instruction fetch outside its window with zero and OKAY and keeps ERROR for data accesses there, which reference record DEV-010 records. The cause of the fetches themselves is unknown. With the fix, the default-seed image, SHA-256 `e74ab2eec341b01dcf06de060c395e9fa697670cb796b33e1cf9b369a4cbecd9` with bus Fmax 201.65 MHz, printed `TinyNES AE350 C OK UNC=03bc52c0 CAC=001e33e1`, so the cached test ran about 32 times faster, and `tools/check_ae350_uart.py` passed. The drop diagnostic of the fixed design showed four such fetches answered with the CPU running on. `tools/sweep.py` over seeds 1 to 16 was 16 of 16 clean with no hold violations, with bus Fmax 144.8 to 218.53 MHz, median 199.07 MHz. The README describes the system, the stray-fetch rule, the extended `NOBOOT` report and both diagnostic builds, and corrects the bus clock paragraph that entry 6 flagged. Reference records TOOL-017 and BRD-008 were revised. These were agent-run SRAM loads in one-wire mode on the user's board, and the user accepted the result. The core-syntax audit passed.

#### Next Steps:

The next cycle should propose the next step toward running Nestopia for user approval, most likely a larger RAM behind the RAM port and a C runtime able to host the emulator core, and any new RAM-port slave must answer stray instruction fetches as DEV-010 requires.

#### Files Modified:

- README.md
- firmware/boot/Makefile
- firmware/boot/crt0.S
- firmware/boot/link.ld
- firmware/boot/main.c
- firmware/boot/tinynes.h
- fpga/ae350_soc/ae350_soc.cst
- fpga/ae350_soc/ae350_soc.sdc
- fpga/ae350_soc/ae350_soc.sv
- fpga/ae350_soc/ahb_boot_rom.sv
- fpga/ae350_soc/ahb_ram.sv
- fpga/ae350_soc/exts_uart.sv
- tests/ae350_soc_tb.sv
- tools/build_ae350_soc.sh
- tools/check_ae350_uart.py
- tools/designs/ae350_soc.json
- tools/sweep.py

#### Status:

- Build: PASS
- Deployment: PASS
- User Test: PASS

---

## 8 COMMIT Unreleased 2026-10-12T12:49:40-07:00

#### Coming From:

Unreleased 9c4935b

#### Purpose:

Put the dock's SDRAM module behind the AE350 RAM port as 32 MiB of cacheable main memory, tested from the A25, as the memory the Nestopia port will run in.

#### Outcome:

`fpga/ae350_soc/ahb_sdram.sv` is a new SDRAM controller on the 75 MHz bus clock at CAS latency 3, with the SDRAM clock an inverted copy of the bus clock from an `ODDR`, read capture on the falling edge, a one-line 32-byte read buffer filled critical word first, posted writes merged into that buffer, a row opened and closed per access, and periodic refresh. `ahb_ram.sv` moved the 64 KiB block RAM to `0x60000000`, sends `0x40000000` to `0x41ffffff` to the controller, and keeps the DEV-010 rule outside both windows; `ae350_soc.sv` and `ae350_soc.cst` add the 38 J9 pins, and the firmware's `link.ld` follows the block RAM. The pins and the module, two W9825G6KH-6 on J9 driven as one 32 MiB device on its single chip select with J10 empty, are recorded as BRD-010, and the RAM port's decode and caching of both windows as DEV-011; DEV-010, BRD-008 and PSX-005 were revised. `tests/sdram_model.sv` is a new W9825G6KH-6 model that checks command order, timing, refresh interval and bank state and aliases rows so that address faults read X, and `tests/ae350_soc_tb.sv` runs the controller against it at 75 MHz; deliberate controller faults in capture timing, tRCD, tRC, tWR, refresh rate, row and column address bits, write merging and DQM were each caught, and both testbench modes passed. The firmware tests the SDRAM's byte and halfword lanes with the caches off and on, walks every address line, runs a pattern and its inverse over all 32 MiB with the caches on, and measures the SDRAM. The first FPGA build failed in Yosys because the controller's wait counter had an initial value different from its asynchronous reset value; matching them fixed it. The default-seed image, SHA-256 `8be6c686f2d14986873cb5ceeb82940c0313a5c2b88e8f66eac70520d0e76812` with bus Fmax 175.59 MHz, was loaded by the agent to SRAM in one-wire mode and printed `TinyNES AE350 C OK UNC=03f15308 CAC=001e33f4` and `TinyNES SDRAM OK 32M MISS=370 RD=61607 WR=34072 FULL=3044`, so an SDRAM cache-line miss costs 370 core cycles, cached reads run at 61,607 KB/s and writes at 34,072 KB/s, and the full 32 MiB test took 3,044 ms; `tools/check_ae350_uart.py` passed on the SDRAM line. `tools/sweep.py` over seeds 1 to 16 was 16 of 16 clean with no hold violations, with bus Fmax 152.72 to 184.81 MHz, median 166.835 MHz. The README documents the memory map, the controller and the new report line. The user accepted the result. The core-syntax audit passed.

#### Next Steps:

The next cycle should propose a C and C++ runtime and program loader for the AE350, with the heap and large data in SDRAM, as the next step toward a headless Nestopia benchmark, for user approval; the module's second chip stays unused until the pin that selects it is found.

#### Files Modified:

- README.md
- firmware/boot/link.ld
- firmware/boot/main.c
- firmware/boot/tinynes.h
- fpga/ae350_soc/ae350_soc.cst
- fpga/ae350_soc/ae350_soc.sv
- fpga/ae350_soc/ahb_ram.sv
- fpga/ae350_soc/ahb_sdram.sv
- tests/ae350_soc_tb.sv
- tests/sdram_model.sv
- tools/build_ae350_soc.sh
- tools/designs/ae350_soc.json

#### Status:

- Build: PASS
- Deployment: PASS
- User Test: PASS

---

## 9 COMMIT Unreleased 2026-10-12T13:41:29-07:00

#### Coming From:

Unreleased 86e3207

#### Purpose:

Give the AE350 a way to receive programs over the UART and a C and C++ runtime to run them from the SDRAM, as the base the headless Nestopia benchmark will be built on.

#### Outcome:

`fpga/ae350_soc/exts_uart.sv` gained a receiver on V14 with the pull-up on, and the UART now runs at 2,000,000 baud 8N1 both ways: each bit lasts 37 or 38 bus clocks in turn, the receiver samples at bit centres and drops a start bit that is gone by then, and received bytes go into a 512-byte block RAM buffer read from a new register at `0xe8000010`, with the status register now reporting a waiting byte and sticky overrun and missing-stop-bit flags that a write clears. `tests/ae350_soc_tb.sv` gained a receiver test covering byte order, senders 3 and 5 percent fast and slow, reads while bytes arrive, a glitch, a missing stop bit, a 513-byte overrun and the buffer pointers wrapping; every deliberate receiver fault was caught except one that cannot change behaviour, and both testbench modes passed. The firmware was split: `firmware/include/tinynes.h` holds the register map and the load protocol, `firmware/common/` the memory tests and UART output shared by the ROM and loaded programs, and `firmware/boot/` the boot ROM, which now runs only quick memory tests, the full SDRAM test having moved to a loaded program, and then waits for a program, which `firmware/boot/load.c` receives in 8 KiB blocks with CRC-32 checks, NAK reasons and timeouts, checks again after reading the whole image back from the SDRAM, and starts with `fence.i` and both caches on. `firmware/rt/` is the runtime for loaded programs, with newlib and libstdc++, exceptions and RTTI, a heap over the rest of the SDRAM and the stack in the block RAM; on exit or a trap it reports and restarts the boot ROM. `firmware/apps/rt_test/` checks the runtime and carries the full SDRAM test and its speed measurements. `tools/load_ae350.py` sends an ELF file's segments, resends NAKed blocks and follows the program's output to its exit, and `tools/check_ae350_uart.py` gained `--baud`. `tests/test_loader_host.py` runs the ROM's real `load.c` on the PC against `load_ae350.py` through a pseudo-terminal, with lost, corrupted and overflowed bytes, bad headers, addresses outside the SDRAM, a bad read-back and a sender that stops; all six tests passed, and four bugs planted in `load.c` one at a time were each caught. The default-seed image, SHA-256 `4daa055507ed2a32e79801c8bf941fef252a02651500fbe88c2afd947dc5b899`, has bus Fmax 146.09 MHz, and `tools/sweep.py` over seeds 1 to 16 was 16 of 16 clean with no hold violations, bus Fmax 120.45 to 153.28 MHz, median 136.845 MHz, lower than entry 8's but still above 75 MHz. The agent's first SRAM load used openFPGALoader v0.13.1 from `/usr/bin`, which had not finished after more than three minutes and was stopped; oss-cad-suite's v1.1.1 then loaded the image in one-wire mode. The ROM printed `TinyNES AE350 C OK UNC=0491d418 CAC=001f696a`, `TinyNES SDRAM OK 32M` and `TinyNES LOAD` once a second, and `check_ae350_uart.py --baud 2000000` passed on the last. `load_ae350.py` loaded the 138,072-byte `rt_test` image in 0.76 s, 182.2 KB/s, with no block resent, and it printed `TinyNES RT OK MISA=4094312d HEAP=32576K` and `TinyNES SDRAM OK 32576K MISS=370 RD=61604 WR=34071 FULL=2989` and exited with 0; a second load straight after gave the same lines, so the restart back to the ROM works. The misa value is recorded as DEV-012, showing a double-precision FPU the soft-float firmware does not use; PSX-003 is now verified, as the system runs on V22 and moved every byte over V14 and U15; TOOL-018 records the runtime's libraries; DEV-011 follows the moved files. The README documents the receiver, the boot ROM's new report, the load protocol and tool, the runtime, `rt_test` and the host test, and `.gitignore` now ignores Python caches. The user accepted the result. The core-syntax audit passed.

#### Next Steps:

The next cycle should propose a headless Nestopia benchmark for user approval: Nestopia's libretro core fetched as a separate dependency under its GPL-2.0-or-later terms rather than copied into this repository, built with the runtime, fed a test ROM and timed per frame on the A25, with whether to use the FPU decided in that plan.

#### Files Modified:

- .ai/core-reference.md
- .gitignore
- README.md
- firmware/apps/rt_test/Makefile
- firmware/apps/rt_test/main.cpp
- firmware/boot/Makefile
- firmware/boot/load.c
- firmware/boot/load.h
- firmware/boot/main.c
- firmware/boot/tinynes.h
- firmware/common/memtest.c
- firmware/common/memtest.h
- firmware/common/uart.c
- firmware/common/uart.h
- firmware/include/tinynes.h
- firmware/rt/crt0.S
- firmware/rt/link.ld
- firmware/rt/rt.mk
- firmware/rt/syscalls.c
- fpga/ae350_soc/ae350_soc.cst
- fpga/ae350_soc/ae350_soc.sv
- fpga/ae350_soc/exts_uart.sv
- tests/ae350_soc_tb.sv
- tests/host_loader.c
- tests/test_loader_host.py
- tools/check_ae350_uart.py
- tools/load_ae350.py

#### Status:

- Build: PASS
- Deployment: PASS
- User Test: PASS

---

## 10 COMMIT Unreleased 2026-10-12T14:02:31-07:00

#### Coming From:

Unreleased 179559c

#### Purpose:

Measure how fast the libretro Nestopia core runs a real game headless on the A25, and whether its output matches a PC build, to show how far the AE350 is from full-speed NES emulation.

#### Outcome:

`tools/fetch_nestopia.sh` clones libretro/nestopia at commit `135dfa6dfda5e7603d61e751b9ddd0cc42546bc3`, the head of master on 2026-10-11, into `third_party/nestopia/`, which `.gitignore` now excludes, and fails if the checkout is at another commit or has local changes, so the GPL-2.0-or-later core is never part of this repository. `firmware/rt/rt.mk` gained `LIB_SOURCES`, third-party sources built with the runtime's architecture, optimisation and include flags plus their own `LIB_CPPFLAGS`, `LIB_CFLAGS` and `LIB_CXXFLAGS` but without this project's warnings and `-Werror`, and `EXTRA_OBJECTS`, and its include path now starts with `firmware/rt/include/`. The board build first failed because newlib's `<sys/dirent.h>` is an `#error` and libretro-common's file layer includes `<dirent.h>`; `firmware/rt/include/sys/dirent.h` now defines the directory types, and `firmware/rt/syscalls.c` gained `opendir`, `readdir` and `closedir`, which always fail, as files already did. `firmware/apps/nes_bench/` is a libretro front end with no video, audio or input device: it links the core's own source list from upstream's `Makefile.common` with upstream's GCC flags, except `-std=gnu++11` where upstream has `-std=c++98`, builds in the cartridge image named by `ROM=`, plays 1,800 frames with a scripted controller, times each `retro_run`, and prints CRC-32s of the picture every 60th frame and of all the sound, with a `host` target that builds the same harness for the PC. The user supplied Castlevania (USA) (Rev A), 131,088 bytes; the PC build ran at about 361 microseconds a frame with identical checksums on two runs, and frame dumps showed the script starting the game and walking Simon through the first stage into the castle hall. The board build linked with no undefined symbols, 2,553,553 bytes of code and 1,032,548 of data, and the agent loaded it in one-wire mode with oss-cad-suite's openFPGALoader and the ae350_soc image of entry 9, after `check_ae350_uart.py` passed. `load_ae350.py` sent 3,586,108 bytes in 19.44 s, 184.5 KB/s; the program printed `START=780965` microseconds for `retro_init` and `retro_load_game`, `CACHE MICM=00439ada MDCM=00439ada I=32768/4/32 D=32768/4/32`, and `FRAMES=1800 AVG=23164 MIN=14360 MAX=25279 OVER=1717 SPEED=71.8%` against the core's 16,639-microsecond frame, and exited with 0; all 15 interval lines and the final line of checksums matched the PC build exactly. A build with upstream's `-std=c++98` also compiled and was not run. The README documents the fetch script, the runtime's directory stand-in and third-party sources, and the benchmark with its results and licensing, and replaces the references section's licensing note with Nestopia's attribution. DEV-013 records the cache geometry, DEV-014 the cache prefetch bits found in U-Boot's Andes header and not yet tried, PROV-006 Nestopia's terms and pinned commit, TOOL-019 the dirent fix and third-party build, and EMU-001, in a new EMU topic, the measured result. The user accepted the result. The core-syntax audit passed.

#### Next Steps:

The next cycle should discuss with the user whether FCEUX, which the user suggested might be a better choice, should be measured with the same harness against Nestopia, and which speed-ups to try: the cache prefetch bits, compiler options, the FPU and placing hot code or data in the block RAM.

#### Files Modified:

- .ai/core-reference.md
- .gitignore
- README.md
- firmware/apps/nes_bench/Makefile
- firmware/apps/nes_bench/main.cpp
- firmware/apps/nes_bench/rom.S
- firmware/rt/include/sys/dirent.h
- firmware/rt/rt.mk
- firmware/rt/syscalls.c
- tools/fetch_nestopia.sh

#### Status:

- Build: PASS
- Deployment: PASS
- User Test: PASS

---

## 11 COMMIT Unreleased 2026-10-12T14:15:04-07:00

#### Coming From:

Unreleased cf3d25e

#### Purpose:

Measure the libretro FCEUmm core with the same harness, game and script as Nestopia, to decide which core TinyNES should carry forward.

#### Outcome:

`tools/fetch_fceumm.sh` clones libretro/libretro-fceumm at commit `ac0d00a7fc01166f84c7bac01d1084ebfd2b865e`, the head of master on 2026-10-11, into the git-ignored `third_party/fceumm/` with the same checks as the Nestopia script; its `Copying` is GPL version 2, most of its files allow any later version, and a few carry a BSD notice or none. `firmware/apps/nes_bench/Makefile` gained `CORE=nestopia`, the default, or `CORE=fceumm`, each built in its own directory under `build/firmware/apps/nes_bench/`; FCEUmm is built from its own `Makefile.common` with upstream's unix defines and `-O2 -DNDEBUG`, without the NTSC filter and HD texture packs, and compiled with no warnings at GCC 15's default language standard. The harness now prints the core's name, answers `fceumm_ramstate` with `fill $00` to match Nestopia's power-on RAM, and answers `RETRO_ENVIRONMENT_GET_GAME_INFO_EXT` with the built-in image, because FCEUmm's first PC run failed opening `rom.nes` as a file; Nestopia does not ask for it, and its PC checksums were unchanged. The board link then stopped on newlib's `_stat_r` needing `_stat`, which `firmware/rt/syscalls.c` now provides, failing with `ENOENT` like its other file calls. On the PC FCEUmm averaged 197 microseconds a frame against Nestopia's 362, started in 0.8 milliseconds, gave identical checksums on two runs, and its frame dumps showed the same script reaching the castle hall. The board program had 801,172 bytes of code and 864,624 of data against Nestopia's 2,553,691 and 1,032,588. The agent loaded the ae350_soc image of entry 9 in one-wire mode; a UART check run without `--expect "TinyNES LOAD"` reported FAIL, and the same check with it passed after the run. `load_ae350.py` sent 1,665,796 bytes in 9.07 s, and the program printed `START=102431`, `FRAMES=1800 AVG=19070 MIN=12344 MAX=20123 OVER=1715 SPEED=87.2%` and exited with 0, with all 16 checksum lines matching the PC build. FCEUmm is therefore 1.21 times as fast as Nestopia on the A25 against 1.84 times on the PC, and needs about 1.15 times more for full speed. The README's benchmark section now covers both cores, with a results table and FCEUmm's attribution and terms. PROV-007 records FCEUmm's terms and pinned commit, EMU-002 its result, and TOOL-019 the new `_stat`. The user accepted the result. The core-syntax audit passed.

#### Next Steps:

The next cycle should ask the user whether to drop Nestopia now that FCEUmm is the faster core, and then propose the speed-ups for FCEUmm in an order the user approves: the cache prefetch bits, compiler options, the FPU, and placing hot code or data in the block RAM, measuring each with the same harness.

#### Files Modified:

- .ai/core-reference.md
- README.md
- firmware/apps/nes_bench/Makefile
- firmware/apps/nes_bench/main.cpp
- firmware/rt/syscalls.c
- tools/fetch_fceumm.sh

#### Status:

- Build: PASS
- Deployment: PASS
- User Test: PASS

---

## 12 COMMIT Unreleased 2026-10-12T14:36:54-07:00

#### Coming From:

Unreleased a9c21fa

#### Purpose:

Keep FCEUmm as the only core, as the user decided, and try a first round of speed-ups on it, measuring where its frame time goes on the A25.

#### Outcome:

The user asked whether one run could settle the choice of core; the figures of entries 10 and 11 already favoured FCEUmm on frame time, start, load time and program size, and the user chose it without another run. `tools/fetch_nestopia.sh` and `nes_bench`'s `CORE=` option are removed; the Nestopia build remains in git at `a9c21fa`. `firmware/rt/rt.mk` gained an `OPT` setting, `-O2` by default, for all code it builds. The harness now times `BLIT`, the span from FCEUmm's request for a frontend framebuffer, which it refuses, to its video callback, which is the core's per-pixel palette conversion; `MCACHE=<mask>` builds set those `mcache_ctl` bits for the run and every AE350 run prints `mcache_ctl` back as `MCTL=`. The first PC run showed `BLIT=0` because the environment switch strips `RETRO_ENVIRONMENT_EXPERIMENTAL` from the command while the labels kept it, which had also left `GET_INPUT_BITMASKS` unanswered since entry 10; both labels now strip it, and the checksums were unchanged. The agent loaded the ae350_soc image of entry 9 in one-wire mode for four XRGB8888 runs of the 1,800-frame Castlevania script: `-O2` averaged 19,143 microseconds with `BLIT=8231` (86.9 percent), the prefetch bits `0x600` 19,091 (87.1 percent), the write-around bit `0x2000` 19,203 (86.6 percent) and `-O3` 19,404 (85.7 percent), with `BLIT` unchanged in each; both cache-bit builds printed `MCTL=00000003`, so those bits do not exist on this A25. Converting the frame was 43 percent of the A25's frame time against 8 percent on the PC. On the user's approval the core is now built with `WANT_32BPP=0`, so it asks for RGB565 and writes half as many bytes; the harness accepts either format and checksums and dumps it. On the PC two runs gave the same checksums and the dumped frames showed correct colours. On the board the RGB565 program averaged 15,851 microseconds with `BLIT=5013`, minimum 9,092, maximum 17,055 and 607 frames over: `SPEED=104.9%`, with all 16 checksum lines matching the PC build; the walk right from frame 720 averages about 16.6 milliseconds, at the limit. The user asked whether the test includes sound: the core emulates and mixes it at 32 kHz inside the timed call, and only playback is absent. The README's benchmark section now describes FCEUmm alone, with the new options, report fields and a results table that keeps the Nestopia row. DEV-014 is now verified as a negative result, EMU-003 records this round, and EMU-001, EMU-002, PROV-006 and TOOL-019 are revised. `.ai/core.md` still describes TinyNES as a port of Nestopia; it was not edited, and the user was told. The user accepted the result. The core-syntax audit passed.

#### Next Steps:

The next cycle should propose to the user how to remove the remaining 5 milliseconds of frame conversion, which keeps the walk right at the frame limit: the measured route is a display path in which FPGA logic reads FCEUmm's 8-bit picture and applies the palette, and smaller levers to measure first are the FPU, block-RAM placement of hot code or data, and the profile of the emulation itself.

#### Files Modified:

- .ai/core-reference.md
- README.md
- firmware/apps/nes_bench/Makefile
- firmware/apps/nes_bench/main.cpp
- firmware/rt/rt.mk
- tools/fetch_nestopia.sh (removed)

#### Status:

- Build: PASS
- Deployment: PASS
- User Test: PASS

---

## 13 COMMIT Unreleased 2026-10-12T18:16:06-07:00

#### Coming From:

Unreleased a331d15

#### Purpose:

Give the A25 an HDMI picture, as the user approved: a 1280x720 60 Hz output showing a 256x240 indexed frame buffer at three times its size, with FCEUmm's palette and colour emphasis applied in FPGA logic.

#### Outcome:

`fpga/ae350_soc/video.sv` adds the video unit on the EXTS window at `0xe8010000`: control, status, frame count and ID registers, a 768-entry palette, per-line emphasis and two frame buffers, with CEA-861 720p timing, fabric colour bars until a program turns the buffers on, and TinyTang's MIT TMDS encoder; `ae350_soc.sv` adds the two HDMI PLLs, the `CLKDIV`, the serialisers and the EXTS mux, `firmware/include/tinynes.h` names the registers, `firmware/apps/video_test/` draws a test picture with a moving square, `tests/video_tb.sv` decodes whole frames from the TMDS words against a model, and `tests/ae350_soc_tb.sv` checks video transfers beside the UART registers; both testbenches passed throughout. On the board the first images showed the colour bars but the A25 never printed its boot lines, and after each such load the debug bridge's UART stayed silent for every image until a power cycle (BRD-012). Bisection with fabric-only beacons, an off-bus variant and a powered supply ruled out power, the HDMI PLLs and the video logic; at the user's choice the A25's bus ports were given a timing model measured from Gowin's timing analyser, committed as aquasock/apicula `860ada4` and aquasock/nextpnr `67293958` (DEV-015), which did not cure it. The cause was the clock branch: when the pixel clock was added nextpnr fed the AE350's bus clock taps from global branch GB20 instead of GB10, and only the GB10 images boot (DEV-016); a temporary nextpnr knob, `NPNR_GOWIN_CLK_FIRST` in aquasock/nextpnr `7d1b131c`, routes `bus_clk` first, and `tools/build_ae350_soc.sh` now sets it and fails if nextpnr did not apply it. The GB10 image ran `video_test` but the picture was black; a gate-level simulation of the netlist was correct, and the new `TINY_NES_SOC_DIAG=3` build, which colours pixels by palette index (`DEBUG_INDEX`), showed the emphasis RAM working and every frame-buffer pixel zero. Apicula's 1-bit two-clock block RAM, which Yosys chose for the frame buffers, reads zero on this chip, though a decode of Gowin and Apicula builds of the same test RAMs found matching attributes and routing (TOOL-020); the user asked whether decrypting Gowin's encrypted netlists would go against the project's spirit, was told it would and is not done, and agreed. At the user's choice of a shortcut over a hardware fuse hunt, the frame buffers are now built as 4Kx4 arrays that map to 4-bit block RAM. That build, `build/ae350_soc/ae350_soc.fs` with SHA-256 `3937428fe63aa77e5c7e1f5ff3358ae1aac1475d048fc3766ff4dae46175db23`, bus Fmax 125.60 MHz and pixel Fmax 83.03 MHz, is reproduced byte for byte by the script with the committed forks; the agent loaded it in one-wire mode and `video_test` printed `TinyNES VIDEO OK FRAMES=600 PERIOD=16666 COPY=2253 FB=27270 VBL=600` and exited 0. The user saw the moving square but a distorted picture, which they will show later, and closed the cycle without accepting it; the cause of the distortion is not investigated. `tools/designs/ae350_soc.json` gained `video.sv` so sweeps build again, the README documents the video unit, its tests and the toolchain knob, and DEV-015, DEV-016, BRD-011, BRD-012 and TOOL-020 are new. In the Apicula fork `tests/test_ae350_tap_directions.py` expects 453 decided output taps and now finds 495 with none wrong, a stale count from its earlier port-map commit `d8eb183` that was left unchanged. The core-syntax audit passed.

#### Next Steps:

The next cycle should start from the user's photograph of the distorted picture and locate the fault, using the `TINY_NES_SOC_DIAG=3` build to tell the palette from the frame buffers and pixel pipeline, and get the user's acceptance of the `video_test` picture before FCEUmm's frames are sent to it; the GB20 fault (DEV-016), the 1-bit block RAM fault (TOOL-020) and the stale Apicula test count remain open in the toolchain forks.

#### Files Modified:

- README.md
- firmware/apps/video_test/Makefile
- firmware/apps/video_test/main.c
- firmware/include/tinynes.h
- fpga/ae350_soc/ae350_soc.cst
- fpga/ae350_soc/ae350_soc.sdc
- fpga/ae350_soc/ae350_soc.sv
- fpga/ae350_soc/exts_uart.sv
- fpga/ae350_soc/video.sv
- tests/ae350_soc_tb.sv
- tests/video_tb.sv
- tools/build_ae350_soc.sh
- tools/designs/ae350_soc.json

#### Status:

- Build: PASS
- Deployment: PASS
- User Test: FAIL

---

## 14 COMMIT Unreleased 2026-10-12T21:53:08-07:00

#### Coming From:

Unreleased f7b8385

#### Purpose:

Find and fix the distorted HDMI picture of entry 13 so that `video_test` shows the whole test picture on the board, as the user approved, moving the frame buffers into the SDRAM when block RAM proved unusable.

#### Outcome:

The user's capture card recorded the entry-13 image and the captured frames, decoded per pixel, showed each 4Kx4 frame-buffer block either readable, reading zero or missing bits 1 and 3, and the palette black from entry 256 up; 2Kx9 DPX9B frame buffers then read zero on all eight placement seeds while a 512x9 emphasis store on the same two clocks read correctly. At the user's choice the frame buffers moved to the top 128 KiB of the SDRAM: `fpga/ae350_soc/ahb_sdram.sv` gained a video channel that reads a 256-byte line in one row ahead of A25 transfers and behind refresh, `fpga/ae350_soc/video.sv` fetches each line into two flip-flop line buffers and keeps the palette and emphasis in block RAM on the pixel clock only, with bus writes handed across, a LATE count of lines shown before their fetch ended, and diagnostic PIXELS, BITS and line-buffer readback registers, and a pipeline stage before the TMDS encoders keeps the pixel clock above 74.25 MHz. `firmware/rt/link.ld` stops the heap below the buffers, `firmware/include/tinynes.h` names them and the new registers, and `video_test` writes the buffers through the D-cache, writes it back with MCCTL command 6, reads them back from the SDRAM and fails on LATE or on PIXELS differing from the picture. The line buffers read back correctly over the bus, yet seeds showed pixel bits stuck at 0, and BITS with the routed netlists sorted every `pixel1` flip-flop by the spine feeding its clock branch: SPINE17 and SPINE18, reached through `(27,94) CBRIDGEOUT_BOTTOM0` and `BOTTOM2`, never clocked, SPINE26 through `(27,96)` and `(81,96) BOTTOM2` always did. Raising the pixel clock constraint to 150 MHz gave byte-identical bitstreams, so nextpnr's placement is not timing-driven here and the timing explanation was dropped. A first fork change sending the CLKDIV into the TOP entry, as DEV-009 does for the PLL, left the pixel clock dead on all eight seeds and the user's monitor without signal, and was reverted. A Gowin IDE 1.9.11.03 build of the same clock chain, run headless (TOOL-021) and decoded with gowin_unpack, entered at `(54,88) SPINE19` through `BOTTOM3`. The aquasock Apicula fork at `cd3893f` now drops the three dead bridge pips and lets the CLKDIV wires enter only at `(54,88) SPINE18`, with `tests/test_clock_bridge_138c.py`; its existing `test_ae350_tap_directions.py` still expects the stale 453 of entry 13. `tools/build_ae350_soc.sh` now fails unless the pixel clock reaches the spines only through `SPINE26 <= CBRIDGEOUT_BOTTOM2` and every video block RAM has one clock. With the fork, all eight seeds passed the check and, loaded by the agent in one-wire mode while the user watched the monitor, printed `PIXELS=468378 WANT=468378 BITS=ffff` and `VIDEO OK FRAMES=600 PERIOD=16666 VBL=600 LATE=0`; the unseeded image, SHA-256 `1b9ad22e5b3a5ad55fe661664e2c61c69f7399917a9915824bf34c3c9161ac3c` with bus Fmax 82.80 MHz and pixel Fmax 88.64 MHz, did the same, and `rt_test` on it printed `HEAP=32448K` and `SDRAM OK 32448K MISS=379`, the video fetches of the held picture costing about 2.5 percent of SDRAM throughput. Both `ae350_soc_tb` modes, including a new line fetch through the SDRAM model beside a RAM-port read, passed, as did `tests/video_tb.sv` with its new fetch, LATE, PIXELS, BITS and line-buffer readback checks. The user watched every seed and accepted the result. DEV-017 and TOOL-021 are new, TOOL-020 is rewritten, and DEV-009, DEV-011 and BRD-011 are revised. The core-syntax audit passed.

#### Next Steps:

The next cycle should propose sending FCEUmm's 8-bit frames and palette to the video unit, drawing into the SDRAM frame buffers in place of the RGB565 conversion that entry 12 measured, for user approval; any new clock source on this chip needs its clock-plane entry measured as DEV-017 describes, and the NPNR_GOWIN_CLK_FIRST workaround of DEV-016 and the stale Apicula test count remain open.

#### Files Modified:

- README.md
- firmware/apps/video_test/main.c
- firmware/include/tinynes.h
- firmware/rt/link.ld
- fpga/ae350_soc/ae350_soc.sv
- fpga/ae350_soc/ahb_sdram.sv
- fpga/ae350_soc/video.sv
- tests/ae350_soc_tb.sv
- tests/video_tb.sv
- tools/build_ae350_soc.sh

#### Status:

- Build: PASS
- Deployment: PASS
- User Test: PASS

---

## 15 COMMIT Unreleased 2026-10-12T22:42:08-07:00

#### Coming From:

Unreleased 5d14d74

#### Purpose:

Show FCEUmm's own 8-bit frames on HDMI by having its core draw straight into the SDRAM frame buffers, as the user approved, removing the RGB565 conversion that kept the NES benchmark at the frame limit.

#### Outcome:

FCEUmm's core needs only four FCEUD callbacks, GetKeyboard and nine timing globals from its driver, and its PPU writes lines 0 to 240 of `XBuf`, each at most 272 bytes from its start, with each line's emphasis in `XDBuf` and its palette set as entries 0 to 767 in the video unit's layout, so `firmware/apps/nes_bench/main.cpp` now replaces FCEUmm's `libretro.c` with its own driver: it sets the power-on RAM fill, sound rate and volume of the libretro driver's defaults, loads the built-in image, points `XBuf` at the SDRAM frame buffer not shown before each `FCEUI_Emulate`, sends palette writes to the video unit, writes the D-cache back and any changed line emphasis after each frame, asks for the buffer at the next vertical blank and starts the next frame once it is shown, reporting `SHOW`, `LATE` and `MISSED` where `BLIT` was, and the Makefile builds the core without `libretro.c` and `libretro_dipswitch.c`. The libretro driver had never been answered on its sound-rate hint and ran at 48 kHz, which the new driver keeps, and the README's earlier 32 kHz is corrected. The PC build gave the same checksums on two runs and its dumped frames show the title, gate, courtyard and castle hall in correct colours. On the board, with the image of entry 14 (`1b9ad22e`) loaded by the agent in one-wire mode, the 753,044-byte program started in 64,194 us and played 1,800 frames of the Castlevania script at an average of 10,824 us (3,992 to 12,016) against 16,639 us, `OVER=0 SPEED=153.7% LATE=0 MISSED=0` with `SHOW` 615 us, and all 16 checksum lines matched the PC build; the user watched the game on HDMI, said it looked perfect and accepted the result. EMU-004 is new, EMU-003 is revised and the README's benchmark section describes the new driver and output. The core-syntax audit passed.

#### Next Steps:

The next cycle should propose making the benchmark a playable NES for user approval: sound output, which the core already mixes at 48 kHz, a real controller in place of the script, and a run that does not stop after 1,800 frames.

#### Files Modified:

- README.md
- firmware/apps/nes_bench/Makefile
- firmware/apps/nes_bench/main.cpp

#### Status:

- Build: PASS
- Deployment: PASS
- User Test: PASS

---

## 16 COMMIT Unreleased 2026-10-13T00:04:20-07:00

#### Coming From:

Unreleased b9c2900

#### Purpose:

Read four Wii Classic Controller extension buses on PMOD0 so the AE350 can use real controller inputs.

#### Outcome:

`wii_pads.sv` adds four independent open-drain I2C masters with unencrypted wake-up, Classic identity checks, six-byte polling, clock stretching, retry and memory-mapped status and input registers at `0xe8040000`; `ae350_soc.sv`, its constraints and build manifest connect them to PMOD0, while `tinynes.h` and `pad_test` expose decoded controls over UART. The two-controller simulation, both SoC test modes and the firmware build passed. The seed-3 FPGA image `4d1b27e8d8e4969ebe66bd132ae3374cc327fafd63e1506a0e6bd97e09810d5d` passed bus timing at 77.64 MHz and pixel timing at 80.85 MHz and loaded to SRAM through the FTDI one-wire debugger. On PMOD0 pins 1, 7, 5 and 6, the user's color-verified Classic Controller Pro returned ID `01 00 A4 20 01 01` at the default about-100-kHz rate; PAD1 reported thousands of successful samples with zero I2C failures, and changing face, D-pad, shoulder, system, stick and trigger values. The user confirmed that the reported values matched their actions. The program's final exit line was not captured because the host test was interrupted for a pause after the live pass; the other three buses were simulated but not populated with controllers. The README and PMOD-007 and WII-001 record the wiring and measured behavior. The core-syntax audit passed.

#### Next Steps:

Make FCEUmm playable by feeding the pad registers into its input callbacks and running the emulator continuously, then add sound playback. The user requested two-wire mode for future firmware updates because the FTDI one-wire path is slow; the current AE350 upload tool only uses the one-wire UART, so a two-wire transport is still needed before that preference can be used for TinyNES program uploads. The three unused controller buses and other extension variants remain available for later hardware checks.

#### Files Modified:

- README.md
- firmware/apps/pad_test/Makefile
- firmware/apps/pad_test/main.c
- firmware/include/tinynes.h
- fpga/ae350_soc/ae350_soc.cst
- fpga/ae350_soc/ae350_soc.sv
- fpga/ae350_soc/wii_pads.sv
- tests/ae350_soc_tb.sv
- tests/wii_pads_tb.sv
- tools/build_ae350_soc.sh
- tools/designs/ae350_soc.json

#### Status:

- Build: PASS
- Deployment: PASS
- User Test: PASS

---

## 17 COMMIT Unreleased 2026-10-13T00:37:19-07:00

#### Coming From:

Unreleased ba2a269

#### Purpose:

Make FCEUmm playable with the Wii Classic Controllers and move deployment to two-wire mode, as the user directed, by loading the FPGA image with TinyTang's tangload and the AE350 programs through a new TinyTang pass-through.

#### Outcome:

At the user's direction `tools/build_ae350_soc.sh` now also writes `ae350_soc.bin`, packed by `tools/fs_to_bin.py`, which is TinyTang's MIT converter copied with credit; the rebuild reproduced the cycle-16 seed-3 `ae350_soc.fs` byte for byte as `4d1b27e8` and gave a 4,666,860-byte `.bin`, SHA-256 `ec3f0593f16be1748742510c9bb2c8b820ffd2edfc399b55e87af5d0c71e4bab`, exactly one eighth of its bits. The user declined a speed comparison with one-wire. TinyTang `9061ead`, its entry 46, adds the shell command `fpgapipe`, which passes the USB console through to the FPGA UART until the host drops DTR, and the BL616 was reflashed with it over two-wire and power-cycled. `tools/deploy_tinytang.sh` puts the `.bin` on the card with TinyTang's `tinytang_put.py`, turns the desk layer off so its frames do not reach the AE350's UART, and runs `tangload`, 17 s in all; `tools/load_ae350.py --tinytang` raises DTR, checks the console is at a prompt with the status probe, runs `fpgapipe` and then the unchanged load protocol, `--run-timeout 0` follows a program until it exits, and Ctrl-C closes cleanly. `nes_bench` built with `PLAY=1` into `build/firmware/apps/nes_play/` reads PMOD0 buses 1 and 2 as players 1 and 2 and runs until HOME and `-` are held; after the first run the user chose the Classic's B as the NES's A and Y as its B with A and X unused. The default benchmark's PC checksums were unchanged at `VIDEO=f2160661 AUDIO=b2bc0018`. On the board `rt_test` loaded through `fpgapipe` at 185.9 KB/s and passed, the shell answered at its prompt afterwards, and three play runs loaded at 186.5 KB/s and averaged 11.34 to 11.53 ms a frame, maximum 12.50 ms, with no frame over the period, `LATE=0`, `MISSED=0` and exit 0. The user played Castlevania on HDMI, called it perfect and confirmed every button. TOOL-022 and EMU-005 are new, and the README documents the two-wire flow, the `.bin` and the play build. The core-syntax audit passed.

#### Next Steps:

The next cycle should propose sound output for user approval: FCEUmm already mixes 48 kHz samples inside the frame, about 4 ms of each frame is spare, and the output path, HDMI audio in `video.sv` or an I2S module on PMOD1 since PMOD0 now carries the controllers, needs its source recorded first. The second controller bus is untested on hardware, and the DEV-016 workaround and the stale Apicula test count remain open.

#### Files Modified:

- README.md
- firmware/apps/nes_bench/Makefile
- firmware/apps/nes_bench/main.cpp
- tools/build_ae350_soc.sh
- tools/deploy_tinytang.sh
- tools/fs_to_bin.py
- tools/load_ae350.py

#### Status:

- Build: PASS
- Deployment: PASS
- User Test: PASS

---

## 18 COMMIT Unreleased 2026-10-13T01:42:39-07:00

#### Coming From:

Unreleased a575c7b

#### Purpose:

Play FCEUmm's sound through a Digilent Pmod I2S2 on PMOD1, as the user approved, and follow the SD card's new layout under `/root` in the two-wire deploy.

#### Outcome:

`fpga/ae350_soc/i2s_out.sv` is a new EXTS unit at `0xe8050000` that counts MCLK (12.5 MHz), SCLK and LRCK from the 75 MHz bus clock, so it adds no clock to the clock network, sends 48,828.125 Hz I2S to the CS4344 within DS613F2's 256x limit of 50 kHz, and feeds it from a 2,048-pair block-RAM FIFO with level, underrun, frame and drop counters; `ae350_soc.sv` and `ae350_soc.cst` put it on PMOD1 pins W19, F19, E22 and E21, and `firmware/include/tinynes.h` names its registers. `tests/i2s_out_tb.sv` decodes SDIN as the DAC does and caught seven planted faults, and the SoC testbench's pipelined master found a STATUS read in a DATA write's data phase missing the write, which `level_next` fixed and the unit test now checks; both SoC testbench modes passed. The first seed-3 build failed pixel-clock hold, and a 16-seed sweep then ran without `NPNR_GOWIN_CLK_FIRST` applied because Yosys had named the bus clock net `audio.clk` after the new instance; the build script's check caught it at seed 13, the instance was renamed `sound`, `tools/sweep.py` now fails such runs, and the repeated sweep was 12 of 16 clean. The seed-12 image, now the default, is `ae350_soc.fs` SHA-256 `7cc7acb95af25665e3bb9de945c8a60efce0863e1bf799a4d02fcea3c821c44b` and `ae350_soc.bin` `2cbcc063005e96c79aa4a3b302f86ea2f52daf5890b7f79c40ef6998b9d0f7c9`, bus Fmax 84.84 MHz and pixel Fmax 85.73 MHz. The user moved the card's folders under `/root`, so `tools/deploy_tinytang.sh` now writes `/root/cores/console138k/tinynes.bin` with TinyTang `f590643` (its entry 47) on the board. In two-wire mode `firmware/apps/audio_test/` measured 48,827.968 Hz, played five seconds with no underrun or drop, and the user heard 1 kHz left and 2 kHz right. The game was silent: nes_bench's own driver had never set FCEUmm's APU channel volumes, which `FCEUI_Initialize` leaves at 0, so every sample since entry 15 was zero; `firmware/apps/nes_bench/fceu_settings.c` now sets them to 256 as the libretro driver does. The benchmark then ran at 153.5 percent with its checksums matching the PC build, now `VIDEO=f2160661 AUDIO=4512be2f`, and the `PLAY=1` build, which runs FCEUmm at 48,909 Hz so a frame makes one HDMI frame's samples and steers the FIFO level by one sample a frame, played 5,866 frames at 147.9 percent with no underrun or drop and reports the pairs sent and played and the frames shown; the user said it looked and sounded perfect and closed the cycle. Two things seen this cycle are unexplained: one earlier play run overflowed the FIFO (437 drops in 1,582 frames) while two others did not, and with this image the monitor twice failed to wake or flickered, recovering after the USB cable was unplugged or the board power-cycled, while `video_test` read the picture correct inside the FPGA. AUD-001, PMOD-008 and EMU-006 are new, EMU-004, EMU-005 and DEV-016 are revised, and BLE-012, DEV-006, TCTL-006, TDESK-011, TOOL-017 and TOOL-022 follow the card's new paths. The README documents the unit, its test, the play build's sound and the corrected benchmark. The core-syntax audit passed.

#### Next Steps:

If the HDMI loss returns, the next cycle should first run the board with the I2S2 removed and then with another clean seed to tell the I2S clocks beside the HDMI port from the placement, and should watch the play build's PUSHED, PLAYED and VBL figures for a repeat of the FIFO overflow; otherwise the next cycle should propose the next step for user approval, such as loading cartridges from `/root/data/nes` instead of building one into the program, or player 2.

#### Files Modified:

- README.md
- firmware/apps/audio_test/Makefile
- firmware/apps/audio_test/main.c
- firmware/apps/nes_bench/Makefile
- firmware/apps/nes_bench/fceu_settings.c
- firmware/apps/nes_bench/main.cpp
- firmware/include/tinynes.h
- fpga/ae350_soc/ae350_soc.cst
- fpga/ae350_soc/ae350_soc.sv
- fpga/ae350_soc/i2s_out.sv
- tests/ae350_soc_tb.sv
- tests/i2s_out_tb.sv
- tools/build_ae350_soc.sh
- tools/deploy_tinytang.sh
- tools/designs/ae350_soc.json
- tools/sweep.py

#### Status:

- Build: PASS
- Deployment: PASS
- User Test: PASS

---

## 19 COMMIT Unreleased 2026-10-13T02:06:43-07:00

#### Coming From:

Unreleased 710d52e

#### Purpose:

Make a `.nes` file opened on TinyTang's desktop play on TinyNES and return to the desktop, as the user approved, with the play build taking its cartridge from the card instead of having one built in.

#### Outcome:

`firmware/apps/nes_bench/main.cpp` built with `PLAY=1` no longer links a cartridge: it allocates a 2 MiB buffer, prints `TinyNES WANT <address> <bytes>` and receives one more image in the load protocol through the boot ROM's own `firmware/boot/load.c`, compiled into the program unchanged, holding `TNR1`, the length and the `.nes` file, and fails with `TinyNES NES BAD CART` if none arrives in 30 s. `tools/load_ae350.py --file` answers that request, and from the PC it sent Castlevania (USA) (Rev A) in 0.71 s and the game started with good video and audio. TinyTang `121d334` (its entry 48) adds `ae350run`, which does the same from the card, and a TinyDesk rule that runs `/root/scripts/open/<ext>.tdsh` with `FILE` set for an opened file. `scripts/open/nes.tdsh` loads the core, runs `ae350run /root/ae350/tinynes-play.elf "$FILE"` and reloads the desktop core, and `tools/deploy_tinytang.sh` now installs the player stripped of debug sections, 840,516 bytes with SHA-256 `414aa0530c2d440e595ae57cc5405f7016b028579a259463bec64e371876e303`, and the script beside the unchanged seed-12 image `2cbcc063`, and no longer turns the desk layer off, which had left the screen blank after the first test's return until the user typed. Started from the shell, the launcher loaded the 625,292-byte player and Castlevania (USA) (Rev 1) from `/root/data/nes`, CRC `12a6cb14`, which ran 2,400 frames at 156.8 percent with `LATE=0`, `MISSED=0`, no underrun or drop, exited 0 and returned to the desktop core; the user then double-clicked a `.nes` file on the desktop, played, returned to the desktop and passed the cycle. The default benchmark and PC builds are unchanged. During the cycle the user saw the picture and sound turn glitchy, with a repeating pattern, after a PC-driven run whose tool had closed the port while the game kept running; the cause is not investigated and it is recorded with the HDMI fault of entry 18. TOOL-022 and EMU-005 are revised and the README describes the cartridge request, `--file` and playing from the desktop. The core-syntax audit passed.

#### Next Steps:

The next cycle should be proposed to the user; open items are the patterned glitch and the HDMI loss of entry 18, which should first be tried with the I2S2 removed and with another seed, battery saves to the card, player 2, and the 30-second cartridge wait and 300-second silence limit if a slow card or a quiet program ever trips them.

#### Files Modified:

- README.md
- firmware/apps/nes_bench/Makefile
- firmware/apps/nes_bench/main.cpp
- scripts/open/nes.tdsh
- tools/deploy_tinytang.sh
- tools/load_ae350.py

#### Status:

- Build: PASS
- Deployment: PASS
- User Test: PASS

---

## 20 COMMIT Unreleased 2026-10-13T02:16:00-07:00

#### Coming From:

Unreleased 97dcd60

#### Purpose:

Record, for an agent handoff, the investigation and the design for swapping between TinyDesk and a running NES game with a tap of HOME or F12, which the user asked for as the next cycle.

#### Outcome:

The user asked that one tap of HOME on the Wii controller or F12 swap the picture between TinyDesk and the NES game. TinyTang draws TinyDesk inside the FPGA core with its desk-layer frames, which the TinyNES core does not carry, so two options were put to the user: giving the TinyNES core its own desk layer (A) or swapping cores with an FCEUmm save state, 10 to 15 s a swap (B). The user chose A, confirmed it is how TinyTang's patched nestang core works, and asked that the game keep running behind the desktop as nestang's does. Reading TinyTang `121d334` showed that its F12 handling flips the overlay, that its desk task also flips it on a rising edge of LB (`0x400`) in a core's `0x03` joypad report and drives the desktop pointer from the same word, so a TinyNES core that reports the Wii pad that way with a HOME tap as LB needs no TinyTang change for either toggle; the cell format and frames are recorded as PROT-010. TinyTang's desk-layer HDL and nestang's font are GPL-3.0-only, so TinyNES must write its own. The resulting design, a loader and link mode for UART1 so program images never reach the frame parser, a frame parser answering core ID `0x4E`, a joypad and framed-text sender, an 80x45 layer and public-domain font held on the pixel clock, the player setting link mode after its cartridge and gating its input while the overlay is up, and `ae350run` handing over the UART on `TinyNES LINK`, is in `docs/desk-layer-plan.md`. It was presented to the user, who asked for this handoff before confirming it; nothing was built or deployed. The core-syntax audit passed.

#### Next Steps:

Present the design in `docs/desk-layer-plan.md` to the user for approval and, if approved, implement it as one cycle across TinyNES and TinyTang with its simulations, a seed sweep with `NPNR_GOWIN_CLK_FIRST` enforced, and the board tests the document lists; the HDMI loss and patterned glitch of entries 18 and 19 remain open.

#### Files Modified:

- docs/desk-layer-plan.md

#### Status:

- Build: N/A
- Deployment: N/A
- User Test: N/A

---

## 21 COMMIT Unreleased 2026-10-13T08:47:19-07:00

#### Coming From:

Unreleased 2146d46

#### Purpose:

Swap the HDMI picture between a running NES game and TinyDesk with one tap of HOME on the Wii controller or F12, the game running on behind the desktop, as the design in `docs/desk-layer-plan.md` that the user approved describes.

#### Outcome:

`fpga/ae350_soc/exts_uart.sv` gained a link mode, set by a new mode register at `0xe8000014` whose write completes only once everything before it has been sent: in it received bytes go to the new `fpga/ae350_soc/desk_link.sv` instead of the receive buffer, and CPU bytes become text frames. `desk_link.sv` parses TinyTang's 0xAA frames, answering core ID 0x01 with 0x4e and taking 0x08, 0x13, 0x14 and 0x15, and sends whole frames: the ID, the `0x03` joypad report from Wii pad 1 (new `pad0_held` output of `wii_pads.sv`) every 20 ms on change and every 500 ms, with LB held 260 ms after a HOME tap, and the CPU's text as type 0x20 frames cut at a line feed, 128 bytes or 2 ms of quiet; its status is at `0xe8000018`. `video.sv` draws the 80x45 layer of 16x16 cells over the whole picture from the next vertical blank, its cell store and font on the pixel clock only; the font is the public-domain font8x8, fetched at `8e279d2` by `tools/fetch_font8x8.sh` and written as `fpga/ae350_soc/desk_font.hex` by `tools/gen_desk_font.py` (PROV-008). Yosys first mapped the cell store to 4Kx4 DPB blocks, a mode never shown to work in the video unit, so it is now five 9-bit slices in DPX9B mode and `tools/build_ae350_soc.sh` fails on a video block RAM width that is not a multiple of 9. The boot ROM writes loader mode first, `nes_bench`'s `PLAY=1` player prints `TinyNES LINK` and sets link mode after its cartridge and gives the game no input while the layer is shown, and `tools/load_ae350.py` unwraps the text frames after that line; TinyTang `ccbf8a7` (its entry 49) makes `ae350run` hand the link back to the desk layer at `TinyNES LINK`. The new `tests/desk_link_tb.sv` passed its eight checks, and planted faults in the length byte, the receive routing, the mode write's wait, the busy status, the tap, the cell packing, the cursor, the length check, the refresh and the quiet flush each failed it, while removing the redundant loader-mode guards or the sender's one-clock gap did not; it crashed both installed vvp versions until its tasks were made static. `tests/video_tb.sv`, extended with the layer over the bars and over the picture, the picture after it and a rewritten cell, passed with no mismatch, as did both `ae350_soc_tb` modes and `tests/test_loader_host.py`. A 16-seed sweep with `NPNR_GOWIN_CLK_FIRST` enforced was 6 of 16 clean against 12 of 16 in entry 18, every failure pixel-clock hold on block RAM inputs; seed 5, now the default, built with every check passing at bus Fmax 80.85 MHz and pixel Fmax 86.17 MHz, `ae350_soc.fs` SHA-256 `998fb9ba66ce8155d309fe4615f4bd8cc489e697cc662f81f58e4f835a1efa41` and `ae350_soc.bin` `a9cd9a781c28fa024cd2ce30af9dd3a25e1a1817ce463cc4ecc289cf11ac9db6`, using 9.9 percent of the LUTs and 66 of 340 block RAMs. It was deployed in two-wire mode with `tools/deploy_tinytang.sh` beside the 840,580-byte stripped player `b7f70131`, and `video_test` on it printed `PIXELS=468378 WANT=468378 BITS=ffff` and `LATE=0` over 600 frames. The user double-clicked a `.nes` file, tapped HOME to bring TinyDesk over the running game and back, and reported that all tests passed. PROT-010 is now VERIFIED, PROV-008 is new, and TOOL-020, TOOL-022 and EMU-005 are revised; the README documents link mode, the frames, the layer and the tests. The core-syntax audit passed.

#### Next Steps:

The next cycle should be proposed to the user; open items are the halved clean-seed rate from pixel-clock hold, which a register stage or placement constraint on the cell store's write path might restore, the HDMI loss and patterned glitch of entries 18 and 19, the DEV-016 workaround and the stale Apicula test count, battery saves, player 2, and the lead in TinyTang's PROT-010 that a core-ID probe during a linked game could drain the exit line.

#### Files Modified:

- README.md
- docs/desk-layer-plan.md
- firmware/apps/nes_bench/main.cpp
- firmware/boot/main.c
- firmware/include/tinynes.h
- fpga/ae350_soc/ae350_soc.sv
- fpga/ae350_soc/desk_font.hex
- fpga/ae350_soc/desk_link.sv
- fpga/ae350_soc/exts_uart.sv
- fpga/ae350_soc/video.sv
- fpga/ae350_soc/wii_pads.sv
- scripts/open/nes.tdsh
- tests/desk_link_tb.sv
- tests/video_tb.sv
- tools/build_ae350_soc.sh
- tools/designs/ae350_soc.json
- tools/fetch_font8x8.sh
- tools/gen_desk_font.py
- tools/load_ae350.py

#### Status:

- Build: PASS
- Deployment: PASS
- User Test: PASS

---

## 22 COMMIT Unreleased 2026-10-13T09:32:40-07:00

#### Coming From:

Unreleased 838f2ed

#### Purpose:

Find where in the video path the intermittent HDMI lines and signal loss that the user sees only on TinyNES arise, as the user approved, with a diagnostic player and no change to the FPGA image.

#### Outcome:

`firmware/apps/nes_bench/main.cpp` built with `PLAY=1 DIAG=1` (new in its Makefile, into `build/firmware/apps/nes_diag/`) plays as the normal player and, since the A25's cycle counter and the pixel clock both come from the 50 MHz oscillator, timestamps every vertical blank it sees while waiting and checks each period against 12,500,000 core cycles, compares the video unit's `PIXELS` and `BITS` with its own count of each frame it handed over, and prints a summary each second and a line at once for each press of X or Start on a controller; the normal player is unchanged, 562,248 bytes of code as before. The user reported that TinyTang's open-flow `desktop.bin`, nestang and Tang-Phosphor never show the fault on the same monitor and cable, that it happens with only a power cable as well as with the PC attached, perhaps 10 to 20 percent more with the PC, and that sound stays clean. On the seed-5 image of entry 21, loaded by the agent in two-wire mode with Castlevania (USA) (Rev 1), a 559 s session of 33,841 frames ran with the user marking lines with X at 88 to 117 s and reporting flicker and instability on a paused frame at about 143 s that cleared during the pause, and through it every period was 12,500,000 cycles within plus or minus 100, all 33,825 checked frames matched `PIXELS` and `BITS`, and `LATE`, `MISSED`, underruns and drops were 0; the program exited 0 at 141.5 percent speed. So the SDRAM, the line buffers, the pixel counters and the pixel clock's frequency and lock as seen per frame are ruled out, and the fault lies after the pixel stage. The routed design shows the 371.25 MHz serial clock crossing the die from `hdmi_pll` at PLL_L[3] on 23 E8 hops of general routing into the right side's HCLK, the serialisers' PCLK on global branch GB20, and the clock lane driven straight from `pix_clk`; a cooling test was not conclusive. The user asked whether the board has a temperature sensor: none is on record, and the FPGA's on-die ADCs, which have a temperature mode, cannot yet be configured by the open flow (DEV-019). DEV-018 records the defect and what is ruled out, and the README describes the diagnostic build. The core-syntax audit passed.

#### Next Steps:

The user will run a heating and cooling test with a contact sensor on the FPGA under the diagnostic player; then the proposed fix cycle compares the routed HDMI clocks of TinyTang's fault-free open-flow desktop core with TinyNES's, changes TinyNES's serialiser clocking to match or to the vendor's arrangement, and checks each candidate in long sessions with the diagnostic player while the user watches.

#### Files Modified:

- README.md
- firmware/apps/nes_bench/Makefile
- firmware/apps/nes_bench/main.cpp

#### Status:

- Build: PASS
- Deployment: PASS
- User Test: PASS

---

## 23 COMMIT Unreleased 2026-10-13T09:50:48-07:00

#### Coming From:

Unreleased b247c13

#### Purpose:

Test whether the HDMI fault of DEV-018 depends on temperature, as the user proposed, and compare TinyNES's HDMI clocking with TinyTang's fault-free open-flow desktop core, before choosing a fix.

#### Outcome:

With the seed-5 image of entry 21 and the `DIAG=1` player of entry 22 loaded by the agent in two-wire mode, the user heated the FPGA's surface with a hair dryer from 32.8 C to 41.1 C, read with a contact sensor, and the picture glitched badly within one to two minutes, too fast to mark with X; cooled with air to 28 C and then 25.1 C it stayed clean for the rest of the 298 s session, which exited 0, and every internal check (frame period within 100 core cycles of 12,500,000, `PIXELS` and `BITS` of every frame, `LATE`, `MISSED`, underruns and drops) stayed clean throughout, as in the first session. Entry 22 overstated what `PIXELS` and `BITS` show: they catch a pixel turning zero or non-zero and a bit stuck within a frame, not one non-zero value changed for another, which DEV-018 now says. The seed-5 netlist feeds six pixel-clock pins, those of five `pixel1` bits and two `nx` bits, over general routing instead of the global network. A rebuild of TinyTang's desktop core at seed 2 with the current forks failed one hold check, so it is not the card's `desktop.bin`, but its routed netlist clocks the OSER10s exactly as TinyNES does, the HDMI PLL at X1Y81 with the 371.25 MHz clock over 22 E8 hops, PCLK on GB20 through `SPINE26 <= CBRIDGEOUT_BOTTOM2`, the clock lane straight from the pixel clock, and 17 pixel-clock pins off the global network, so neither the serialiser clocking nor off-network pixel flip-flops alone explains why only TinyNES shows the fault, and the lead is that TinyNES's busy A25 and SDRAM run the die hotter, to a margin the shared open-flow clocking has. The user did not want to change the plan now and asked that the test be logged for later. The user asked whether the board has a temperature sensor during the cycle; DEV-019 of entry 22 holds the answer. DEV-018 is revised. The core-syntax audit passed.

#### Next Steps:

The user has set the HDMI fault aside for other work. When it is taken up, the agreed first step is three tests with no build: `desktop.bin` and nestang heated to 45 to 50 C while the user watches, and the idle surface temperature of each core; if the open-flow desktop core also fails when hot and nestang does not, the fix cycle moves TinyNES's HDMI clocking to the vendor's arrangement (the serial clock on dedicated wiring from a nearby PLL, the clock lane through an OSER10), and if neither fails it looks at TinyNES's own pixel path, each candidate heat-tested with the `DIAG=1` player.

#### Files Modified:

None.

#### Status:

- Build: N/A
- Deployment: PASS
- User Test: PASS

---

## 24 COMMIT Unreleased 2026-10-13T10:29:16-07:00

#### Coming From:

Unreleased e48fa9e

#### Purpose:

Measure what the open-flow build and Gowin's analysis say about the HDMI output stage's timing at the ends of the temperature range, as the user approved as Phase A of the HDMI fix cycle, and record the board and toolchain facts the user asked about.

#### Outcome:

The aquasock Apicula fork times GW5AST-138C cells at C1/I0, derived as 1.25 x the `.tm`'s C2/I1 table per DS1239E and not yet checked against Gowin's analysis, with family-generic routing delays and no IO, IOLOGIC or PLL timing, so nextpnr times nothing into or out of an OSER10 (TOOL-023). nextpnr's Gowin back end could not reload a routed design (an `array2d` assertion), so the seed-5 place and route was repeated with `--sdf` and routed all 33,687 nets as the board image did; the new `tools/hdmi_timing.py` read its delays and gave the encoder-to-OSER10 paths at least 10.52 ns of setup and 0.46 ns of hold slack at C1/I0, 0.32 ns of hold on the fork's fastest table, with the OSER10's own requirements unmodelled, the 371.25 MHz clock 9.86 ns from `hdmi_pll` to the OSER10s over general routing with no duty-cycle distortion modelled, PCLK 0.644 ns behind FCLK plus the CLKDIV's unmodelled delay, and six pixel-clock pins off the global network. The new `tools/gowin_hdmi_timing.sh` built the same RTL and constraints with Gowin EDA 1.9.11.03 headless, as a measurement only, in about a minute; in Gowin's placement, setup analysed at Slow 0.855 V 0 C and hold at Fast 0.945 V 85 C, the pixel clock reached 85.88 MHz with no violation, the encoder-to-OSER10 paths had 7.9 to 8.3 ns of setup and over 0.56 ns of hold slack, the OSER10 reset from `pix_reset_sync` failed recovery against the serial clock by up to 5.80 ns, a one-time release at power-up, no FCLK-to-PCLK check was made, and the bus clock failed at 61.65 MHz. Every timed data path into the OSER10s thus has margin at both ends in both flows, leaving the serial clock's waveform after 9.86 ns of general routing and the OSER10s' own requirements as the lead for DEV-018. The user asked whether the board has a temperature sensor: BRD-013 records that Sipeed lists none, a fixed 5 V fan connector and two ADC inputs, beside DEV-019. TOOL-023 and BRD-013 are new, DEV-018 is revised, and the README describes both tools. No image was built for the board. The core-syntax audit passed.

#### Next Steps:

Phase B, approved by the user: decode how Gowin's build routes the serial clock, move the HDMI PLLs beside the HDMI bank if the fork can route that, send the TMDS clock lane through a fourth OSER10, release the OSER10s' reset in the serial clock's domain, then sweep, build, report the open-flow numbers of `tools/hdmi_timing.py` to the user, and accept only if the `DIAG=1` player stays clean with the package surface heated to 55 to 60 C.

#### Files Modified:

- README.md
- tools/gowin_hdmi_timing.sh
- tools/hdmi_timing.py

#### Status:

- Build: N/A
- Deployment: N/A
- User Test: N/A

---

## 25 COMMIT Unreleased 2026-10-13T11:00:47-07:00

#### Coming From:

Unreleased cf55509

#### Purpose:

Cure the heat-dependent HDMI fault of DEV-018 by shortening the serial clock's route and serialising the clock lane, as Phase B of the cycle the user approved, and show the user the open-flow timing of the new output stage.

#### Outcome:

`fpga/ae350_soc/ae350_soc.cst` moves `hdmi_pll` from PLL_L[3] to PLL_R[3], row 81 beside the CLKDIV's HCLK block, and `hdmi_pll27` from PLL_L[1] to PLL_R[1], and `fpga/ae350_soc/ae350_soc.sv` sends the TMDS clock lane through a fourth OSER10 with `1111100000` per pixel instead of driving it from the pixel clock; both SoC testbench modes passed. The planned release of the OSER10 reset in the serial clock's domain was left out, because it would need fabric flip-flops on the 371.25 MHz clock and the release happens once at power-up. A 16-seed sweep with `NPNR_GOWIN_CLK_FIRST` enforced was 8 of 16 clean against 6 before, all failures pixel-clock hold, with the serial clock's route 15 to 20 pips instead of 35 to 40, and seed 10, now the default, built with every check passing at bus Fmax 83.14 MHz and pixel Fmax 86.93 MHz, `ae350_soc.fs` SHA-256 `6b0c433a5c7e0783d6a06e557f9878ffb9cfac4d432072f2acf8b5dbb62640a8` and `ae350_soc.bin` `bafc2cf2ea79fc9e36a948b948afda62df07b9c5698da738d46eaaeb516ddfcf`. A `--sdf` re-run routed all 33,748 nets identically, and `tools/hdmi_timing.py` gave the serial clock 2.12 ns from the PLL to the OSER10s against 9.86 ns, encoder-to-OSER10 hold slack 0.756 ns against 0.46 (0.521 against 0.317 on the fork's fastest table), setup slack 10.45 ns, and three pixel-clock pins off the global network against six; the agent showed the user these figures. The image was deployed in two-wire mode with `tools/deploy_tinytang.sh` and `video_test` printed `PIXELS=468378 WANT=468378 BITS=ffff` and `LATE=0`. At the user's request both Pmods were unplugged, and the `DIAG=1` player of entry 22 ran Castlevania's title screen for 308 s while the user heated the package with a hair dryer to 57 C and then 62 C, where the old image had failed at about 41 C, and the picture stayed perfect with every internal check clean; the user then let it cool, and the session ended when the board's USB disconnected. In the session's first second the sound FIFO dropped 344 samples, with none after, like the overflow entry 18 left unexplained. DEV-018, BRD-011 and TOOL-023 are revised, and the README describes the HDMI clocking. The core-syntax audit passed.

#### Next Steps:

Repeat the heat test to 55 to 60 C with the Wii controller on PMOD0 and the I2S2 on PMOD1, which would settle that the PLL move and not the missing Pmod load cured the fault and let DEV-018 be closed; then the next cycle should be proposed to the user, with the startup sound FIFO overflow, the OSER10 reset's recovery against the serial clock, the halved clean-seed rate and the other items of entry 21 open.

#### Files Modified:

- README.md
- fpga/ae350_soc/ae350_soc.cst
- fpga/ae350_soc/ae350_soc.sv
- tools/build_ae350_soc.sh

#### Status:

- Build: PASS
- Deployment: PASS
- User Test: PASS

---

## 26 COMMIT Unreleased 2026-10-13T11:52:41-07:00

#### Coming From:

Unreleased 046c2f0

#### Purpose:

Correct the project-control records that read this project's HDMI fault as peculiar to TinyNES, after the user saw TinyTang's open-flow desktop image glitch while the board was hot, and re-check the source cited behind the HDMI pin record.

#### Outcome:

TinyTang's core-log entry 50 records that the user saw the card's open-flow desktop image glitch while the Tang was hot and recover on cooling, and TinyTang commit a6db9eb applies this project's temperature fix to that core as an unproven candidate, so `DEV-018` was revised in place: its statement no longer says the user's other cores never show the fault and instead names the desktop core's hot-board glitch, with nestang and Tang-Phosphor untested hot; its consequence moves the lead from TinyNES running its die hotter to the shared open-flow HDMI clocking margin itself, records that the desktop core now carries the same unbuilt fix, and keeps the Pmod heat test and the OSER10 reset's recovery failure against the serial clock open; a source citing TinyTang's `.ai/core-log.md` entry 50 and `fpga/desktop/desktop.cst` at `a6db9eb` was added, and the revision was noted in verification. `BRD-011`'s source citation to TinyTang's `fpga/desktop/desktop.cst` was re-read at `a6db9eb` and its TMDS pins are unchanged, which its verification now says. `TOOL-017` claimed nothing about the clock network needs changing for HDMI; that claim is now scoped to the dark-HDMI fault it was found for, since the later thermal fault required the HDMI PLL move and the CLKDIV's pinned site, and TinyTang's `a6db9eb` applies the same arrangement to the desktop core. The risk note in `docs/desk-layer-plan.md` said the HDMI loss was unexplained; it now names the serial clock's long general route and `DEV-018` as the cause cured in entry 25, leaving only the patterned glitch of entry 19 open. No build, deployment or hardware test applies to this cycle. The core-syntax audit re-read `.ai/core.md` and `.ai/core-syntax.md`, inspected the complete `.ai/` diff, confirmed `.ai/core.md` was not changed and no settled log entry was rewritten, and validated this entry's six sections, sequential number, prose, Status values and the log's 100-entry limit.

#### Next Steps:

Resume when the user requests it; the open work is unchanged. The heat test of the seed-10 image with the Wii controller on PMOD0 and the I2S2 on PMOD1 would close `DEV-018`, beside the OSER10 reset's recovery against the serial clock, the halved clean-seed rate, the startup sound FIFO overflow, the DEV-016 workaround and the stale Apicula test count. On the TinyTang side the desktop core's thermal fix is an unproven candidate, so a route that keeps its main `clk` on fabric with the pixel and serial clocks on valid HCLK resources has to be found before the card's desktop image is replaced.

#### Files Modified:

- docs/desk-layer-plan.md

#### Status:

- Build: N/A
- Deployment: N/A
- User Test: N/A

---

## 27 COMMIT Unreleased 2026-10-13T14:58:05-07:00

#### Coming From:

Unreleased e39380f

#### Purpose:

Repeat the cycle-25 heat test with the Wii controller on PMOD0 and the I2S2 on PMOD1, the acceptance condition of entry 24, to settle that the serial-clock PLL move and not the absent Pmod load cured the HDMI fault and to close DEV-018.

#### Outcome:

The seed-10 image (`ae350_soc.bin` bafc2cf2) and the `PLAY=1 DIAG=1` player were deployed in two-wire mode with `tools/deploy_tinytang.sh`, and Castlevania (USA) (Rev 1), CRC-32 `12a6cb14`, was played through `tools/load_ae350.py --tinytang` with both PMOD sockets loaded: the Wii Classic Controller on PMOD0, which the player reported as `PAD1=classic`, and the Pmod I2S2 on PMOD1, whose sound the user heard throughout. The package idled at 30.9 C, the game started at 31.9 C, the user heated it to a peak of 69.8 C and then let it fall to 35.4 C, and across 552 one-second samples of frames every frame's `PIXELS` and `BITS` matched the player's own count and `LATE`, `MISSED`, audio underruns and FIFO drops were all zero; four samples' vertical-blank periods read 104 core cycles against the 12,500,000-cycle frame, 4 cycles or 8 ppm outside the +-100 polling window, which is the instrument's noise floor. No `MARK` line was written, the user saw no glitch at any temperature and accepted the result, and the log is `build/diag/session4.log` (not committed). The same image had reached only 62 C in entry 25 with both Pmods unplugged, so the absent Pmod load is ruled out as the reason the earlier image failed. A cold test was attempted with canned air, which could not take the package below about 32 C, at or above its own 30.9 C idle, so the sub-ambient corner is recorded as unmeasured rather than passed. DEV-018 now carries the accepted result, drops its pending Pmod run, and moves from INFERRED to VERIFIED, the mechanism remaining a lead. The core-syntax audit re-read `.ai/core.md` and `.ai/core-syntax.md`, inspected the complete `.ai/` diff, confirmed `.ai/core.md` was not changed and no settled log entry was rewritten, and validated this entry's six sections, sequential number, prose, Status values and the log's 100-entry limit.

#### Next Steps:

DEV-018 is closed, so the next cycle should be proposed to the user from what remains: the OSER10 reset's recovery against the serial clock, which TOOL-023 records as failing Gowin's check by up to 5.80 ns, the halved clean-seed rate of 8 of 16 whose failures are all pixel-clock hold, the startup sound FIFO overflow, the patterned glitch of entry 19, the DEV-016 workaround and the stale Apicula test count. The sub-ambient corner needs a cold source the user does not have, so it stays recorded as unmeasured rather than as a pass.

#### Files Modified:

- README.md

#### Status:

- Build: N/A
- Deployment: PASS
- User Test: PASS

---

## 28 COMMIT Unreleased 2026-10-13T15:53:20-07:00

#### Coming From:

Unreleased 75afcf5

#### Purpose:

Carry TinyTang core-log entry 52 into this project's records: the desktop core's thermal fix is validated with its main PLL on the measured-good clock-plane wire, and the shared build recipe is recorded as not reproducing the card's image.

#### Outcome:

TinyTang's core-log entry 52 records that the card's desktop image came up distorted on a hot boot at about 55 C, that moving its main PLL from PLL_L[0] to PLL_R[0] puts `clk` onto the measured-good clock-plane wire TRPLL0CLK0 instead of the dead TLPLL0CLK0, and that the user then held the desktop picture clean to 60.4 C. Three records here were revised from it. `DEV-018` recorded the desktop core as carrying the same fix unproven; it now records the fix as proven on that board, naming TinyTang commit 9f3ddfb and the two temperatures. `DEV-009` gained the other half of its rule, in consequence and as a revision: a left-side PLL's plane wire is entered by the router and leaves the core dead, while the right side's TRPLL0CLK0 runs the same core. `TOOL-017`, this project's carried copy of the desktop core's record, now states the validated fix and adds that its own build recipe does not reproduce the card's image, because apycula's chipdb is an untracked build product and nothing on this machine regenerates the 2026-10-11 database; the evidence is that an era-matched rebuild, the fork at 93761f4 with that era's own nextpnr, gives `keyboard_link.clk` at 119.29 MHz against the recorded 145.69 and routes `clk` on global resources. That finding is what this project's entries 26 and 27 turned on, and it is now recorded where the desktop core's build is described. No build, deployment or hardware test applies to this cycle. The core-syntax audit re-read `.ai/core.md` and `.ai/core-syntax.md`, inspected the complete `.ai/` diff, confirmed `.ai/core.md` was not changed and no settled log entry was rewritten, and validated this entry's six sections, sequential number, prose, Status values and the log's 100-entry limit.

#### Next Steps:

Nothing is outstanding here; the desktop core's remaining work is TinyTang's, chiefly promoting the tested image to the card's desktop.bin and pinning or vendoring the chipdb so a build of record can be rebuilt. This project's own open work is unchanged: the OSER10 reset's recovery against the serial clock, the halved clean-seed rate, the startup sound FIFO overflow, the patterned glitch of entry 19, the DEV-016 workaround and the stale Apicula test count.

#### Files Modified:

None.

#### Status:

- Build: N/A
- Deployment: N/A
- User Test: N/A

---

## 29 COMMIT Unreleased 2026-10-13T23:52:01-07:00

#### Coming From:

Unreleased fa557f4

#### Purpose:

Record a handoff so the next agent starts from the project's records rather than reconstructing this session: where the release stands, what is committed and where, and what remains before it is published.

#### Outcome:

The release card was validated on hardware end to end and the defects that validation found are fixed, committed and pushed. The card's assembly is `release_SD`, zipped as `release_SD-0.1.0-draft-20261013.zip`, and the run covered boot, the USB console, pairing a keyboard and mouse over Bluetooth, the desktop, Phosphor and TinyNES, with the user accepting the desktop, the oscilloscope, the I2S2 audio, unwrapped `help` output, working function keys and the corrected boot narration. Three firmware defects were fixed in TinyTang as core-log entry 57 and pushed at commit `26e2b97`: the `help` list wrapped because a line costs two columns of indent, a ten-column name field and one space before the help text, leaving 67 characters at 80 columns, so seven of 116 commands were shortened and `tools/check_help_width.py` now gates the budget; F1-F11 were mapping to nothing because `ports/bl616/tang_key.c` translates HID usages into the ANSI bytes the desktop parses, so a `fkey_sequences` table now emits `ESC [ 11~` through `ESC [ 23~` while F12 stays `TANG_KEY_USAGE_TOGGLE` for the desktop/core swap; and the boot narration could not name the core where it had been placed, because the board has no raster until `tangload` programs a core and `osd desk on` mirrors the console from that point forward rather than replaying it, so the name moved into the post-load line. The firmware built from that commit is 611520 bytes, sha256 `238cee62ce93fbf70d5332e03ea10e61776f1330afa059d99c0f60df1dc90c59`, identity `dba104c-dirty.17f81b2`, and the user flashed it and confirmed it; its identity keeps a `-dirty` suffix because `third_party/tinydesk` carries two patches the build applies on every configure, which TinyTang's `BUILDING.md` now records by digest as its entry 58. The larger fault was the card's AE350 player: `ef1502ed` is a `bench_stream=1` build that waits for the host to stream a file while the firmware only answers the file-request mailbox, so each side waited for the other and every track ended in `the AE350 did not start playing`; the card now carries the `bench_stream=2` player `c7a89035`, and a FLAC plays to 441000 samples at 44.1 kHz with zero underruns, the count Tang-Phosphor's record treats as its qualification. The PMOD arrangement is settled and written down: the Pmod I2S2 belongs on PMOD1, beside the HDMI port, declared as `0xc0 = 0x500`, and the Wii Classic Controllers are on PMOD0, beside the two USB-A ports, read from fixed pins per the NES core's own `ae350_soc.cst`, so a socket declared as I2S2 takes those pins away from the pads; declaring a socket with the module seated in the other silences the Line Out while the clock probe at `0xf8` and `0xfc` still reads normally, because that counter measures the clock and not the lanes. Tang-Phosphor's own bring-up document and play script stated the PMOD0 seating as the rule, which is where this session's detour came from, and both were corrected and pushed there as its entry 84 at commit `c261fcb`. Durable facts from the session are in TinyTang's reference as `TOOL-018`, `TOOL-019` and `TOOL-020`, and the release tree's README hash block was regenerated and verifies ten of ten. The core-syntax audit re-read `.ai/core.md` and `.ai/core-syntax.md`, inspected the complete `.ai/` diff, confirmed `.ai/core.md` was not changed and no settled log entry was rewritten, and validated this entry's six sections, sequential number, prose, Status values and the log's 100-entry limit; TinyTang's `tools/check_core_log.py` was run against this log and reported every entry conforming.

#### Next Steps:

The next single action is to strip the sixteen commercial ROMs from `root/data/nes/` and re-zip the tree, because the card cannot be published with them. Then set the card's `tang.ini` to the tree's copy: the card still declares `pmod0 = i2s2` from an earlier edit and only played because a live `0xc0 = 0x500` poke was applied, which a reboot discards, so the PMOD will be silent again until the file is replaced, and the README's `tang.ini` hash line should be refreshed afterwards and `sha256sum -c` re-run. Publish with a `v0.1.0` tag on TinyTang, which per the syntax is a `VERSION` entry rather than a `COMMIT` one; TinyTang's `.ai/core.md` Releasing section is still empty, so the release notes are a decision before they are a task, and a final pass on a card built from the finished tree should confirm boot, pairing, the desktop, Phosphor and a cartridge. Two known defects are parked by the user's instruction rather than fixed: the release README's paragraph calling the AE350 player qualified states the opposite of what the hardware showed and belongs to the next build cycle, and `boot.tdsh`'s header comment still offers `nestang-menu.bin` for a rollback this release no longer ships. One loose end in project control: Tang-Phosphor's active log numbers its entries 67 to 83 while its own `core-syntax.md` says an active log begins at entry 1, so its numbering or its archive is out of step and TinyTang's checker cannot gate that repository until it is settled.

#### Files Modified:

None.

#### Status:

- Build: N/A
- Deployment: N/A
- User Test: N/A

---

## 30 COMMIT Unreleased 2026-10-14T01:18:14-07:00

#### Coming From:

Unreleased c28b0cc

#### Purpose:

Carry the release card's wording of `scripts/open/nes.tdsh` back into this repository, at the user's direction, so the script's example names a cartridge the release ships rather than a commercial one.

#### Outcome:

The release card's `root/scripts/open/nes.tdsh` differed from this repository's only in its usage comment, where the user had changed the example from `Castlevania (USA) (Rev 1).nes` to `nova.nes`, the GPL-3.0 Nova the Squirrel v1.0.6a cartridge the card carries in `root/data/nes/`. The card's file was copied over the repository's, the diff is that one comment line, and the repository copy is now byte-identical to the card's, SHA-256 `77be22ea29c98c413bc179cdeb46d4d8d5b2a8189dbd76ffbaf8efd043d144b0`. The script's behaviour is unchanged, so nothing was built, deployed or tested. TinyTang's `deps.conf` still pins this repository at `fa557f4`, which the user chose to leave until the `v0.1.0` tag. The core-syntax audit re-read `.ai/core.md` and `.ai/core-syntax.md`, inspected the complete `.ai/` diff, confirmed `.ai/core.md` was not changed and no settled log entry was rewritten, and validated this entry's six sections, sequential number, prose, Status values and the log's 100-entry limit.

#### Next Steps:

None for TinyNES beyond the release itself: TinyTang re-pins this repository when it is tagged.

#### Files Modified:

- scripts/open/nes.tdsh

#### Status:

- Build: N/A
- Deployment: N/A
- User Test: N/A

---

## 31 COMMIT Unreleased 2026-10-14T13:46:31-07:00

#### Coming From:

Unreleased 9e1c027

#### Purpose:

Make NES battery saves work end to end on this board: settle the card's content layout, carry a cartridge's save RAM from the AE350 player to the card and back into the emulator, and repair the desktop's open handler, which had stopped launching a cartridge at all.

#### Outcome:

At the user's direction the card's content moved under `media/` (`nes`, `music`) with machine state under `saves/` and `states/`, checked by a 141-file manifest with no size or mtime drift and all 17 cartridges byte-identical, and the card's `tang.ini` reads `pmod0 = none`, `pmod1 = i2s2`. `firmware/apps/nes_bench/main.cpp` now asks the host for a battery-backed cartridge's save once the game is loaded (`TinyNES NVRAM WANT`) and receives it into the core's own `SaveGame[0]` through the boot ROM's load protocol, then emits it at exit as hex, with `TinyNES NVRAM SAVE` and `DONE` carrying its length and CRC-32, because in link mode the FPGA turns the CPU's bytes into TinyDesk text frames and that receiver drops carriage returns and ends lines on a line feed; `TinyNES LINK` moved after that request, since once link mode is on the host reads frames rather than lines, and `fceu_settings.c` gained `nes_bench_battery()`, exposing FCEUmm's `SaveGame[0]` and `SaveGameLen[0]` from the file that already carries the core's include path. The link loses a chunk at the start of a burst, so three throwaway lines precede the header and each 64-character line is followed by a wait for the link to be idle and a 4 ms pause; that is what made an 8192-byte save arrive whole. The save goes without the `TNR1` payload header the cartridge carries, because it is received straight into the core's save buffer, where a header occupies the first eight bytes and shifts every other byte by eight: the first attempt left `TNR1` and 8192 at the front of the save RAM, and because that shifted data was written back to the card and shifted again on the next load, every round trip made it worse, which is why the game showed an empty slot even after a fresh save. The desktop fault was separate: `scripts/open/nes.tdsh` never ran, which the new `/root/nes-open.log` line proved, and the board's `tang` command then reported one allocation refused since boot, 53 bytes for task `tdsh_script`, so the desktop path had run out of heap, in part because the save was held in a permanent 8 KiB static buffer; the save is now written out as it arrives with an incremental CRC, which returned 8192 bytes to the heap and restored the desktop. In TinyTang, `ae350run` serves and captures the save, `tools/tinytang_put.py` now quotes the remote path, which had been splitting a name with spaces down to its first word, and the Phosphor app reads `/root/media/music`. Against the result: the board resets on an `ebreak` assert in the Bluetooth controller task, crash record `mcause 0x30000003` with `btbleco` in its trail, the class BLE-018 records, which also explains USB dropouts earlier taken for cabling. The user loaded their save and played it. The core-syntax audit passed.

#### Next Steps:

Take up the Bluetooth assert first, since a reset during a save or a core load makes every hardware test unreliable. Then TinyTang's own cycle needs its log entry and commit for the `ae350run` save path, the receive-ring and frame-queue change, the Phosphor media path and the tool fix, none of which is committed there, and the save is still written at exit only, so a power-off mid-game loses it. The card also carries commercial ROMs and cannot be published as it stands, and the release still needs its `v0.1.0` tag.

#### Files Modified:

- README.md
- firmware/apps/nes_bench/fceu_settings.c
- firmware/apps/nes_bench/main.cpp
- scripts/open/nes.tdsh

#### Status:

- Build: PASS
- Deployment: PASS
- User Test: PASS

---

## 32 COMMIT Unreleased 2026-10-14T16:00:57-07:00

#### Coming From:

Unreleased 9915766

#### Purpose:

Give TinyNES a settings file and a desktop app for it, and make the AE350's controller mapping come from that file rather than from the code.

#### Outcome:

The design is in `docs/tinynes-controls-plan.md`: an app in the approved four-tab layout (Input, Video, Audio, Saves) reading `/nes.ini` at the card root, the same shape as `/tang.ini` with an absent file or key meaning the current behaviour, global rather than per-game and usable with or without a game running, the user swapping between it and the game with F12 the way a MiSTer OSD works. `firmware/apps/nes_bench/main.cpp` now takes the mapping from a `pad_map` array indexed into a `PAD_BIT` table of the controller buttons it can tell apart, and asks the host for it with `TinyNES SETTINGS WANT <addr> <len>`, receiving it headerless into its own array exactly as a save is; the compiled-in default is the mapping this program has always had, so an absent answer changes nothing, and the analogue stick still steers the D-pad whatever the D-pad itself is mapped to. In TinyTang a new `ports/bl616/tinynes_app.cpp` registers "TinyNES Controls" with an NES icon, its four tab headers are buttons whose pages are shown and hidden with `td_widget_set_visible`, and `ports/bl616/tang_nes_ini.c` reads the file and is exercised without GUI code by the `tang` command, which reports how many keys it understood; `ae350run` answers the settings request with a sixteen-byte blob and prints the mapping it sent. The user's tests passed for the tabs, the file loop, the app over a running game with F12, the window lifecycle and the save regression, and a mapping of `p1_a = y` written into `/nes.ini` and carried to the AE350 changed the game's A button while player 2 was left alone, which is the first time a file on the card has changed how a game responds. Against that, two of my own errors cost this cycle time and are recorded rather than smoothed over: the parser read only one `key = value` per line while the file I shipped put four on a line, so all sixteen input keys were silently dropped and the count read nine, and I reported a `25 key(s)` figure that was never board output but an illustration I had written, when the count line is the instrument that catches exactly this and I had bypassed it by not running it. The button set was also wrong: the file offered sixteen controller names and only nine bits of the Classic's word have ever been identified on this board (entry 16), so it now offers the eight the player can honour while HOME stays reserved for the swap to TinyDesk. The heap total is back to 121,304 bytes with 62,324 free, the 8 KiB returned when the save buffer stopped being a permanent array, and `BRD-008` was revised for the free 40-pin header's missing 3.3 V rail. The core-syntax audit passed.

#### Next Steps:

Wire the Input tab to what is now proved: Remap and Restore defaults are inert and Player 1/2 changes state with nothing visible, and the app reads `/nes.ini` once per boot rather than when it opens. A host test for `tang_nes_ini.c` belongs in TinyTang's `tools/tests/` beside the `tang.ini` and Phosphor catalogue tests, since the one-key-per-line fault is what it would have caught. Then the Video and Audio tabs, whose settings still reach nothing, and the Bluetooth assert, which resets the board and can spoil any hardware test.

#### Files Modified:

- docs/tinynes-controls-plan.md
- firmware/apps/nes_bench/main.cpp

#### Status:

- Build: PASS
- Deployment: PASS
- User Test: PASS

---

## 33 COMMIT Unreleased 2026-10-14T17:15:50-07:00

#### Coming From:

Unreleased 994de28

#### Purpose:

Move the settings app's design document to the app's new name and change the name it carries.

#### Outcome:

This repository's half of the rename is the design document, which became `docs/tinynes-control-deck-plan.md`, with its title and the ASCII mock's title bar changed to match; the frame still lines up at 69 columns with four dashes fewer, so the drawing a reader trusts is unchanged in shape. Nothing else here names the app, and the document's only citation is entry 32, which is left exactly as written because it names the path that was true when it was recorded. The app rename itself, and the checks that nothing looks the app up by name or copies its name into a fixed buffer, are TinyTang entry 75. No file in this repository is compiled, so there is no build of its own to report, and the rename the user confirmed on the board is the one TinyTang built and flashed. The core-syntax audit passed.

#### Next Steps:

The Video tab is the next cycle: the three aspect ratios, which are constants in `fpga/ae350_soc/video.sv` today, and palette selection, which the core can carry from FCEUmm's own tables, both applied at launch the way the controls already are. Scale, scanlines and overscan were dropped by the user's decision, with the `/nes.ini` keys kept, and the shipped file's `aspect = 8:7` default becomes true only when that ratio is implemented.

#### Files Modified:

- docs/tinynes-control-deck-plan.md

#### Status:

- Build: N/A
- Deployment: N/A
- User Test: PASS

---

## 34 COMMIT Unreleased 2026-10-14T18:33:05-07:00

#### Coming From:

Unreleased 9db3495

#### Purpose:

Give the video unit the pixel-aspect register the settings file has always carried, so 8:7, 1:1 and 4:3 reach the picture, and give the fabric's frame test the three geometries it has to tell apart.

#### Outcome:

`fpga/ae350_soc/video.sv` gained ASPECT as the unit's eighth register at `0x001c`, read and write, reset 1:1 and taken at the vertical blank like the buffer and the enable. The picture's geometry stopped being constants: the old `X0` localparam and the divide-by-three sub-counter became an accumulator that adds 256 for each output column and steps the source pixel when it reaches the picture's width, so the line buffer's 256 pixels fill 768 columns at 1:1, 878 at the NES's authentic 8:7 or 960 stretched to 4:3, with the left edge that centres them derived the same way and the height untouched. `firmware/include/tinynes.h` names the register and its three values, and `firmware/apps/nes_bench/main.cpp`'s settings blob became a struct -- the two eight-byte mappings then the aspect -- so the length the core asks the host for is its own `sizeof`, and the core writes the register after receiving settings and before the first frame; a host that answers with only the first sixteen bytes leaves the compiled-in 8:7, which is `/nes.ini`'s own default, so the two repos can be deployed in either order. The core builds under `-Werror -Wall -Wextra` with no warning. Two testbenches turned out not to run at all and both are repaired: `tests/video_tb.sv` has been unable to elaborate since the desk layer (cycle 21) because `expected()` reads variables declared below it, and `fpga/ae350_soc/wii_pads.sv` has had the same break since the Wii-pads commit, hiding `tests/ae350_soc_tb.sv` with it; both were declaration-order faults, neither was a design fault. The video testbench's baseline then passed in 14 minutes, and with its model extended to work the geometry out the way the unit does -- the source pixel of a column is `floor(256 * c / w)` -- and a checked frame added at each aspect, the full run passed with no mismatch in any of the twelve frames it compares and exit 0, while both `ae350_soc_tb` modes passed unchanged, including the EXTS video register check and the SDRAM line fetches beside a RAM port read. Placement had to be redone: the added logic moved the placement and left the committed seed 10 with four pixel-clock hold violations on the font RAM's clock net, so a 16-seed sweep was run, 8 of 16 were clean, and seed 11 was taken by the rule used before -- 85.03 MHz on the bus and 85.24 MHz on the pixel clock against 75 and 74.25, with the fewest pixel-clock pins off the global network, 2, and the shortest pixel-clock route of any seed; `tools/build_ae350_soc.sh` defaults to it and the README's stale claim of seed 3 is replaced. The bitstream built with every check passing, `build/ae350_soc/ae350_soc.fs` with SHA-256 `8fe76d6f5381c101845aff5dc55da1b8dff98c063df1287e7659aee2d45fb07a`, the deployed image `build/ae350_soc/ae350_soc.bin` with `5d4f88cd4853bfed382eaa7d9e9a9434eaa5f380c132156173d24f6ef8ed6808` and the stripped player `f1ed44542c043088d7b95154e4c6d164673592f850c31a286ed85fa49f42588a` at 842940 bytes; the host tests passed (30 parser checks and 16 for the rename), and the user set each ratio from the app and reports all three working on the board, with the file's 8:7 widening the picture before anything was changed. The TinyTang half is entry 76. The core-syntax audit passed.

#### Next Steps:

Palette selection is the Video tab's next setting and travels the same way: the core already writes the unit's palette store and FCEUmm's own tables are in the tree, so a fifth byte in the settings blob picks one and the app's row sets it. The Audio tab's volume, mute and channels follow, since the file carries them and nothing reads them yet. The optical S/PDIF transmitter the user asked about would need a biphase-mark encoder beside `i2s_out.sv` and one spare pin -- the empty SDRAM header supplies 5 V and the module's TTL input takes a 3.3 V drive, so no PMOD socket is needed -- and that is recorded here rather than in the reference so it waits for the audio work.

#### Files Modified:

- README.md
- firmware/apps/nes_bench/main.cpp
- firmware/include/tinynes.h
- fpga/ae350_soc/video.sv
- fpga/ae350_soc/wii_pads.sv
- tests/video_tb.sv
- tools/build_ae350_soc.sh

#### Status:

- Build: PASS
- Deployment: PASS
- User Test: PASS

---

## 35 COMMIT Unreleased 2026-10-14T19:10:30-07:00

#### Coming From:

Unreleased bf2b587

#### Purpose:

Let `/nes.ini` choose the palette a game is shown in, from FCEUmm's own and the 23 presets of FCEUmm's libretro driver, carried to the player in the settings blob the way the aspect is, and bring DEV-018's fast-index line in line with its record.

#### Outcome:

The presets live in FCEUmm's `src/drivers/libretro/libretro.c`, which the player does not build, so the new `tools/gen_fceumm_palettes.py` reads its `palettes[]` table from the fetched tree into `fceumm_palettes.h` in the program's build directory at build time, and no GPL table is committed; the script holds the 24 names in index order, 0 being `fceumm`, FCEUmm's built-in palette, and 1 to 23 upstream's preset option values, and fails if upstream's names or order differ, because that index is the byte TinyTang sends. Its first run stopped on `wavebeam`, whose table writes `0X` rather than `0x`, which the parser now accepts, and its output matched a C program compiling upstream's own table on all 23 x 64 colours. `firmware/apps/nes_bench/Makefile` generates the header and takes `PALETTE=<n>` for the benchmark, `fceu_settings.c` gained `nes_bench_palette()`, which calls the core's `FCEUI_SetPaletteArray` with 64 colours so the core builds its emphasis variants and writes all 768 entries to the video unit as before, except for a Vs. System game, which keeps its PPU's palette as the libretro driver leaves it, and `main.cpp`'s `HostSettings` gained a `palette` byte after `aspect`, 18 bytes in all, applied after the settings arrive and reported as `TinyNES NES PALETTE=<name>`; an index of 0 or one the build does not know leaves the core's own palette untouched, and a host sending 17 bytes leaves the default. The PC build with the default gave `VIDEO=f2160661 AUDIO=4512be2f`, unchanged since entry 18; with `PALETTE=11` (`smooth-fbx`) the checksums were the same, as `VIDEO` covers palette indices and not colours, while all 30 dumped frames were in smooth-fbx's colours with no index mapped to two colours. The play, diagnostic and benchmark AE350 builds compiled without warnings. TinyTang entry 77 is the host half: the parser reads `palette = <name>`, `ae350run` sends the byte and names it, and the Control Deck's Video tab gained a Palette row; its firmware `7cb1639-dirty.0ff2f60` was flashed over the console and the board power-cycled, and `tools/deploy_tinytang.sh` reloaded the unchanged `ae350_soc.bin` `5d4f88cd` and installed the stripped player `f151e7f001ac232f395d5b15d8df7cb9e5f13ae62c8ea2d658253044961ba2b8` at 848188 bytes; the board's `tang` command read 25 keys from `/nes.ini`. The user stepped the palette in the app, saw `wii-vc`, the preset furthest from FCEUmm's own by mean colour distance, show the game darker, and passed the cycle. The README now describes the settings request, which it had never covered, and the palette. In `.ai/core-reference.md` DEV-018's index line, which still called the Pmod-seated heat run pending, now matches its record, closed at 69.8 C; PROV-007 records that the palette tables come from a file with no notice of its own under FCEUmm's `Copying` and stay in `build/`; and LORA-001, in a new LORA topic, records the REYAX RYLR998 LoRa module the user asked about, from its datasheet, as SOURCED, since none is fitted. The core-syntax audit re-read `.ai/core.md` and `.ai/core-syntax.md`, inspected the complete `.ai/` diff, confirmed `.ai/core.md` was not changed and no settled log entry was rewritten, checked that the reference's records and fast index list the same ids in the same order, and validated this entry's six sections, sequential number, prose, Status values and the log's 100-entry limit.

#### Next Steps:

The Audio tab's volume, mute and channels are next, carried in the same blob, since `/nes.ini` holds them and nothing reads them yet. The shell's `tang` command reports the video settings without the palette, a TinyTang one-liner left for that cycle. A LoRa link between two boards, which the user asked about, would begin as line-based chat with acknowledgements; a remote shell over it would need authentication, line mode and a command allowlist, and its attachment point, an FPGA core bridge or spare BL616 pins, is not yet settled; that waits for the user's approval of a plan.

#### Files Modified:

- README.md
- firmware/apps/nes_bench/Makefile
- firmware/apps/nes_bench/fceu_settings.c
- firmware/apps/nes_bench/main.cpp
- tools/gen_fceumm_palettes.py

#### Status:

- Build: PASS
- Deployment: PASS
- User Test: PASS

---

## 36 COMMIT Unreleased 2026-10-14T19:50:10-07:00

#### Coming From:

Unreleased a286f67

#### Purpose:

Drop the Control Deck's Audio tab and `/nes.ini`'s `volume`, `mute` and `channels` keys, as the user decided, instead of wiring them to the player.

#### Outcome:

The user asked what the Audio tab was for: the Pmod I2S2's CS4344 drives a fixed-level Line Out with no volume control of its own, so a volume setting could only scale FCEUmm's 16-bit mix in software and lose resolution, the player sends FCEUmm's single mono sample to both channels (`firmware/apps/nes_bench/main.cpp`, the `TN_AUDIO_DATA` writes), so `channels` had nothing to switch, and muting a line output is the amplifier's job; the user chose to remove all three and the tab rather than keep a desktop-only mute or add FCEUmm's per-channel volumes. This repository's half is `docs/tinynes-control-deck-plan.md`, which now carries a dated note of the decision and no longer shows the `[audio]` section, the tab in its mock, `td_progress` for volume or an audio destination; one line of the mock that had been 68 columns since entry 33, which said the frame lines up at 69, was padded to 69. The player never read these keys, so nothing here was built or deployed. TinyTang entry 78 is the firmware half, flashed and power-cycled as `0947b57-dirty.aafcfe8`, whose `tang` command read 22 keys from the card's `/nes.ini`, the earlier 25 less the three now ignored, and named the palette; the user found three tabs with Saves opening, Input and Video editing and saving, and games launching with their aspect and palette, and passed the cycle. During the cycle the user also asked what an authentic USA NES still lacks, and was given Reset and Power, a hardware check of player 2, the Four Score, a mouse-aimed Zapper with the Arkanoid paddle, and turbo buttons, without choosing among them; and AccuracyCoin, the user's test cartridge, was run on the PC build of the player: its run-all hangs in page 19's Misaligned OAM Behavior test, which waits for a sprite-zero hit FCEUmm's evaluation never produces, and with page 19 skipped it scores 84 of 146 with 10 skipped. The core-syntax audit re-read `.ai/core.md` and `.ai/core-syntax.md`, inspected the complete `.ai/` diff, confirmed `.ai/core.md` was not changed and no settled log entry was rewritten, and validated this entry's six sections, sequential number, prose, Status values and the log's 100-entry limit.

#### Next Steps:

The user approved the next cycle: a deterministic AccuracyCoin harness under `tools/` that runs the cartridge on the PC build and reports each test's result, and a series of FCEUmm patches carried in this repository and applied by the fetch script, using the author's MIT-licensed TriCNES as the reference; the first patches are the small ones (SHA, SHX, SHY and SHS target addresses, palette reads with open-bus top bits, PPU open-bus decay, sprite zero under the left mask, OAM DMA from the current OAM address, and controller strobe and ninth-read behaviour), each checked against Castlevania's checksums and frame time, while cycle-exact DMC DMA and PPU timing are larger work. Licensing of the carried patches, which are GPL-2.0 like the core they change, has to be recorded with PROV-007.

#### Files Modified:

- docs/tinynes-control-deck-plan.md

#### Status:

- Build: N/A
- Deployment: N/A
- User Test: PASS

---

## 37 COMMIT Unreleased 2026-10-14T20:21:40-07:00

#### Coming From:

Unreleased c35863f

#### Purpose:

Measure FCEUmm with 100th Coin's AccuracyCoin through a deterministic harness and start carrying FCEUmm fixes as a patch series in this repository, using the author's MIT TriCNES as the reference, as the user approved.

#### Outcome:

`tools/fetch_accuracycoin.sh` fetches the cartridge and its source at `6bee919` into the git-ignored `third_party/accuracycoin/`, byte-identical to the user's copy, and `tools/accuracycoin.py` builds the PC `nes_bench` with a controller script that marks tests to skip and presses Start on the page index, has it write the NES's RAM at exit through the new host-only `NES_RAM_DUMP`, and decodes each result byte at `$0400`-`$04FF` from the source's own suite tables; its first run parsed nothing because `TestPages:` also appears in a comment, and the unofficial-opcode pages use `tblf1` and `tblf2` lines, both fixed. The script exposed two harness faults in `nes_bench`, a 32-press limit on the controller script, now 64, and `main.cpp` not rebuilding when only `INPUT`, `FRAMES` or `PALETTE` changed, which had left a stale script compiled in; the Makefile now keeps those defines in a file rewritten only when they change, on which both builds of `main.cpp` depend. With page 19 skipped the harness reproduced the cartridge's own screen, 84 of 146; the run hangs in page 19's Misaligned OAM Behavior, which waits for a sprite-zero hit FCEUmm never produces, so the default skips only that test and scores 83, because the rest of page 19 leaves t Register Quirks and Attributes As Tiles failing their sprite-zero precondition. `tools/fetch_fceumm.sh` now applies `patches/fceumm/*.patch` in order and accepts the checkout only as the pinned commit or that commit with exactly the series, refusing anything else rather than overwrite unsaved work, and `tools/fceumm_patch.sh` saves changes as the next patch; a fresh checkout came out identical to the working one, and `patches/fceumm/README.md` records that the patches are GPL-2.0-or-later. Seven patches followed, each measured with `--expect` against the run before: 0001 the SH* opcodes' address on a page cross, which clears code 1 but stops at code 7, the RDY case; 0002 palette reads' open-bus bits, passing Palette RAM Quirks; 0003 the PPU open bus's per-bit decay after TriCNES's 20 frames, passing PPU Register Open Bus; 0004 sprite zero under the left mask, clearing codes 8 and 9 and stopping at code E, the exact dot; 0005 OAM writes and OAM DMA at the OAM address in place of FCEUmm's redirection of the first bytes, passing Misaligned OAM DMA; 0006 the dummy-read address on a page cross, which FCEUmm formed by flipping bit 8, passing Dummy read cycles and JSR Edge Cases; and 0007 writes driving the data bus, `$4015` reads leaving it and its bit 5, and the controller ports' bits 5 to 7 as open bus, passing Open Bus. `main.cpp` also calls `FCEUI_DisableFourScore(1)`, as FCEUmm's libretro driver does by default, because the core's Four Score answered controller reads 9 to 24, which passes Controller Clocking with success code 2 and moves Controller Strobing to code 4. The default run went from 83 to 90 of 146 with no test regressed, saved as `tests/accuracycoin_expected.txt`. Castlevania, Zelda and Chip 'n Dale gave the same checksums over 3,600 PC frames with and without the series, from an unpatched copy in `build/fceumm-clean` because the Makefile's object paths need the core inside the repository. Loaded by the agent in two-wire mode, `tools/deploy_tinytang.sh` reloaded `ae350_soc.bin` `5d4f88cd` and installed the patched player `31bffb1bbef7883a047b379e994fbe09c856a8841e785d39122504a9f39a42bb` at 860084 bytes, 11,896 more than before because the `$4015` check is inlined into every read, and the Castlevania benchmark averaged 11,083 us a frame (max 12,345) against 10,930 (12,214) unpatched, 150.1 against 152.2 percent, all 16 checksum lines equal to each other and to the PC's `VIDEO=f2160661 AUDIO=4512be2f`. The user played on HDMI, ran AccuracyCoin on the board with the patched player, saw 90, and passed the cycle; the user also found TinyDesk slow to open a large NES folder and then fast, and the agent noted from `third_party/tinydesk/apps/files.c` that the Files app lists at most 64 entries a folder. The README documents the harness and the series, PROV-007 now records the carried patches, and PROV-009 and EMU-007 are new. The core-syntax audit re-read `.ai/core.md` and `.ai/core-syntax.md`, inspected the complete `.ai/` diff, confirmed `.ai/core.md` was not changed and no settled log entry was rewritten, checked that the reference's records and fast index list the same ids in the same order, and validated this entry's six sections, sequential number, prose, Status values and the log's 100-entry limit.

#### Next Steps:

The remaining failures are three larger pieces, each its own cycle for the user to choose among: the DMC DMA's cycle stealing and its effect on the data bus, about twenty tests across pages 13, 14, 15 and 20 and the RDY case of the SH* opcodes; the CPU's get and put cycle parity, behind Controller Strobing and Frame Counter IRQ; and PPU dot timing, behind page 18, the sprite-zero dot and pages 21 and 22, which with misaligned OAM evaluation would also end the page-19 hang. Each costs the A25 time and is to be measured as this cycle measured its patches. The Files app's 64-entry limit is TinyDesk's, in TinyTang's dependency, and the user has not asked for it to change; the authentic-NES list of entry 36 also waits for the user's choice.

#### Files Modified:

- README.md
- firmware/apps/nes_bench/Makefile
- firmware/apps/nes_bench/main.cpp
- patches/fceumm/0001-sh-page-cross.patch
- patches/fceumm/0002-palette-open-bus.patch
- patches/fceumm/0003-ppu-bus-decay.patch
- patches/fceumm/0004-sprite0-left-mask.patch
- patches/fceumm/0005-oam-address-writes.patch
- patches/fceumm/0006-dummy-read-address.patch
- patches/fceumm/0007-cpu-open-bus.patch
- patches/fceumm/README.md
- tests/accuracycoin_expected.txt
- tools/accuracycoin.py
- tools/fceumm_patch.sh
- tools/fetch_accuracycoin.sh
- tools/fetch_fceumm.sh

#### Status:

- Build: PASS
- Deployment: PASS
- User Test: PASS

---

## 38 COMMIT Unreleased 2026-10-14T20:53:20-07:00

#### Coming From:

Unreleased 3bea324

#### Purpose:

Find and remove what made the user's Zelda II intro play slowly with distorted sound on the Tang while the rest of the game was fine, as the user approved.

#### Outcome:

The user first found the Redux hack of Zelda II refused on the desktop and the original's intro slow with broken sound. The hack's name, 51 characters, does not fit the 48-byte name field of TinyDesk's Files app (`third_party/tinydesk/apps/files.c`, `NAME_MAX_`), so it is stored without `.nes` and TinyTang's open rule finds no handler; renaming it to 47 characters or fewer works around it, and the limit is TinyDesk's. Both images booted on the PC build through to the file-select screen. No report of the slowdown was found online or in FCEUmm's issue tracker. The user's image, 262,160 bytes with CRC-32 `861c3fe6`, built into the benchmark and run by the agent on the board in two-wire mode, averaged 17,450 us a frame through the intro (max 17,600), 1,690 of 1,800 frames over the 16,639 us period at `SPEED=98.0%`, and about 11 ms after Start, with checksums equal to the PC build's. `perf` is barred on this machine (`perf_event_paranoid` 4), so the PC build was profiled with gprof: the intro reads `$2002` about 1,875 times a frame waiting for a sprite-zero hit, each read renders the line so far through `FCEUPPU_LineUpdate`, and `RefreshLine` was 72 percent of the time because it rebuilt FCEUmm's 256-entry background palette pair table on every call. Patch 0008 keeps the 16 palette bytes the table was built from and rebuilds it only when they change, which builds the same table: the intro fell from 327 to about 148 us a frame on the PC, `tools/accuracycoin.py --expect tests/accuracycoin_expected.txt` showed no change at 90 of 146, and Castlevania, Zelda and Chip 'n Dale matched the unpatched core. The first deploy attempt found the console busy and a second lost `/dev/ttyACM0` mid-run, the board coming back as a new USB device, and nothing had been sent either time; the third reloaded `ae350_soc.bin` `5d4f88cd` and installed the player `0e24b868f26a8fbad072fa0e93bdf3b9363ce937d2013492b0d07493fc591b31` at 860344 bytes. On the A25 the intro then averaged 9,951 us (max 10,026) with no frame over at `SPEED=168.9%`, and the Castlevania benchmark 9,034 us (max 9,658) at 184.1 percent against 11,083 before, both with every checksum line equal to the earlier board runs. The user watched the intro on HDMI and passed the cycle, and asked whether zipped `.nes` files are easy to support: all 794 zips in the user's local copy are single-entry deflate archives holding one `.nes`, and libretro-common's MIT inflater is already in the fetched tree. The README describes patch 0008 and EMU-008 is new. The core-syntax audit re-read `.ai/core.md` and `.ai/core-syntax.md`, inspected the complete `.ai/` diff, confirmed `.ai/core.md` was not changed and no settled log entry was rewritten, checked that the reference's records and fast index list the same ids in the same order, and validated this entry's six sections, sequential number, prose, Status values and the log's 100-entry limit.

#### Next Steps:

The next cycle, chosen by the user, is zipped cartridges: the player recognising a zip by its signature, inflating its single `.nes` entry into the cartridge buffer with libretro-common's inflater and checking the CRC-32 the zip stores, with `ae350run`'s handling of the file and its save name checked in TinyTang. The user requires that double-clicking a `.zip` in TinyDesk must not launch TinyNES, only `.nes` files, so no `zip.tdsh` handler is added and how a zipped game is started is settled in that cycle. The user is still trying other cartridges, and the boot test of all 794 is on hold; the larger AccuracyCoin work of entry 37 and TinyDesk's 48-byte name and 64-entry folder limits remain open.

#### Files Modified:

- README.md
- patches/fceumm/0008-bg-lut-cache.patch

#### Status:

- Build: PASS
- Deployment: PASS
- User Test: PASS

---

## 39 COMMIT Unreleased 2026-10-14T21:25:00-07:00

#### Coming From:

Unreleased e369dd9

#### Purpose:

Let the NES player take a cartridge sent as a `.zip` holding one `.nes`, started from the shell, with double-clicking a `.zip` in TinyDesk left unable to start TinyNES, as the user decided.

#### Outcome:

`ae350run` already sends any file as `TNR1`, its length and its bytes and names the save after the file with its extension replaced, so TinyTang needed no change and `Game.zip` and `Game.nes` share `Game.sav`; the user chose shell launch only, so there is no `zip.tdsh`. The new `firmware/apps/nes_bench/cart_zip.c` finds the one `.nes` entry through the zip's central directory, which also covers zips written with a data descriptor, takes stored or deflated data, inflates with libretro-common's raw DEFLATE decoder from the fetched FCEUmm tree, MIT-licensed and now added to the play build's sources because upstream builds it only with the HD packs, and checks the CRC-32 the zip stores; `receive_cart` in `main.cpp` unpacks a cartridge that begins with a zip header, frees the zip, and prints `TinyNES NES ZIP <name> <bytes>` or `TinyNES NES BAD ZIP <why>`. `tests/test_cart_zip.sh` builds the same file on the PC under the address and undefined-behaviour sanitizers: all 794 zips in the user's local library unpacked byte-identical to their `.nes`, truncated, corrupted, wrong-CRC, no-`.nes`, two-`.nes` and non-zip inputs were each refused with the right reason, and a stored zip and one with a readme beside an upper-case `.NES` loaded. At the user's request the agent reorganised that library, `/run/media/vash/HDD/nes/`, outside this repository: every zip moved into a folder by its title's first letter or digit, every bracketed tag `(Hack)` included removed from the names, the 32 names still over 47 bytes shortened by the agent's judgement within their folder letter with Tetris's Bulletproof release kept distinct, and B and S split into `Ba`, `Be-Bz`, `Sa-Sp` and `Sq-Sz`, leaving 31 folders of at most 61 files whose names are all at most 47 bytes, which TinyDesk's Files app needs (TDESK-017), with undo lists kept in the session's scratchpad; the user copied the tree to the card's `/root/media/nes/`. The player built without warnings, and `tools/deploy_tinytang.sh`, run by the agent in two-wire mode, reloaded `ae350_soc.bin` `5d4f88cd` and installed `961d8ecfa5b348d1e08c585150e41e40d904d71529a315a82b9795ba6a963e00` at 868224 bytes. The user started Super Mario Bros. (40 KB), Kirby's Adventure (490 KB unpacking to the set's largest, 768 KB) and The Legend of Zelda from their zips with `nes.tdsh` from the shell, registered a name in Zelda and found it again after quitting and relaunching, found that double-clicking a `.zip` in the Files app did not start TinyNES, and passed the cycle. The user does not need the three saves left under the old `.nes` names. The README documents zipped cartridges, their shell launch and the licence of the decoder, PROV-007 records it, and TDESK-017 is new. The core-syntax audit re-read `.ai/core.md` and `.ai/core-syntax.md`, inspected the complete `.ai/` diff, confirmed `.ai/core.md` was not changed and no settled log entry was rewritten, checked that the reference's records and fast index list the same ids in the same order, and validated this entry's six sections, sequential number, prose, Status values and the log's 100-entry limit.

#### Next Steps:

The next cycle should be proposed to the user. Open items are a way to start a zipped game from the desktop that the user accepts, since double-clicking is ruled out; the boot test of every cartridge, now on the card as zips, which entry 37 held; the larger AccuracyCoin work of entry 37; the authentic-NES list of entry 36; and TinyDesk's 47-byte name and 63-file folder limits, which the reorganised library now works within.

#### Files Modified:

- README.md
- firmware/apps/nes_bench/Makefile
- firmware/apps/nes_bench/cart_zip.c
- firmware/apps/nes_bench/cart_zip.h
- firmware/apps/nes_bench/main.cpp
- tests/cart_zip_host.c
- tests/test_cart_zip.sh

#### Status:

- Build: PASS
- Deployment: PASS
- User Test: PASS

---

## 40 COMMIT Unreleased 2026-10-16T02:58:45-07:00

#### Coming From:

Unreleased f5011dd

#### Purpose:

Record the desktop path to a zipped cartridge that entry 39 left open, now provided by TinyTang's TinyNES Launcher, and say so in the README's desktop section.

#### Outcome:

TinyTang entry 81's half of this is the code: a TinyDesk window, TinyNES Launcher, that browses `/root/media/nes`, its letter folders and the cartridges in them, and starts the one chosen by running this repository's own `scripts/open/nes.tdsh` with `FILE` set, which is what gives a `.zip` the desktop path it did not have. No engineering file of this repository had to change for that -- the script already took `FILE` and already handles both -- so this cycle is the README alone: the desktop section now names the window, says that picking a game in it is the shell line the section already showed typed for the user, and says that a `.zip` is listed beside the `.nes` files. The older sentence stays true and was kept: by the user's decision a `.zip` opened on the desktop starts nothing, so there is still no `zip.tdsh`, and the launcher reaches a zipped cartridge without one. No build or deployment applies here; the firmware is TinyTang's, and entry 81 records its artifact, its power cycle and the user's acceptance of the window on the board. The core-syntax audit re-read `.ai/core.md` and `.ai/core-syntax.md`, inspected the complete `.ai/` diff, confirmed `.ai/core.md` unchanged, and validated this entry's six sections, sequential number, prose, Status values and the log's 100-entry limit.

#### Next Steps:

Entry 37's boot test of every cartridge, now on the card as zips, is still held and is the natural use of the window, since it makes each folder and its files reachable one at a time. The larger AccuracyCoin work of entry 37, the authentic-NES list of entry 36, and TinyDesk's 47-byte name and 63-file folder limits remain open. No further change is owed here for the launcher.

#### Files Modified:

- README.md

#### Status:

- Build: N/A
- Deployment: N/A
- User Test: N/A

---

## 41 COMMIT Unreleased 2026-10-21T11:58:24-07:00

#### Coming From:

Unreleased 50cd89e

#### Purpose:

Replace the hand-written DVI encoder with hdl-util's HDMI transmitter so the picture can carry audio, and prove the picture still works before any sound is wired up.

#### Outcome:

`fpga/hdmi/` now holds hdl-util's transmitter whole -- `hdmi.sv`, the packet assembler and picker, the audio sample, clock-regeneration and info-frame modules, the serializer and the TMDS channel -- MIT licensed with its notice at `fpga/hdmi/LICENSE-MIT`, since this repository ignores `third_party/` and a notice placed there would never be committed. `fpga/hdmi/hdmi_silent.sv` is the door this project opens it by: the transmitter takes its samples as an unpacked array port, which Yosys's classic front end cannot build, so the wrapper is read by `read_slang` and the top level sees only scalars. `video.sv` stopped owning the raster and the wire: it takes the transmitter's `cx`/`cy`, delays them by its four-stage pipeline depth so its colour lands on the pixel being shown, and outputs 24-bit RGB; the DVI `tmds_encoder` and its three instances are gone. The top instantiates the wrapper, deletes the four `OSER10`s and the five-bit clock lane, keeps the differential buffers and the 371.25 to 74.25 `CLKDIV`, and runs the transmitter with zeroed sample words at a 48 kHz `clk_audio` counted from the pixel clock, so the image sends silence. The build reads the project's own sources with `read_verilog -sv` and only hdl-util with `read_slang`, because moving `video.sv` to slang changed synthesis: `screen.cells4`, which holds one bit of the 37-bit desk-layer cell, came out as a 1-bit DPB instead of 9-bit DPX9B and the 9-bit gate refused it. `tools/sweep.py` gained a `slang_sources` list for the design description, and `tools/designs/ae350_soc.json` lists the eleven files. An eight-seed sweep with the pixel clock routed first produced 7 of 8 timing-clean placements with `bus_clk` 76.04 to 81.00 MHz and `pix_clk` 85.42 to 92.63 MHz and no hold violations; with `bus_clk` routed first instead, the pixel clock went to SPINE19+SPINE26 and SPINE27 on five seeds, which reference record DEV-017 lists as unmeasured or dead. Seed 7 of the pixel-clock-first sweep (`design.bin` SHA-256 `54ac4e82ac7f04659b205ef6c22d8200ea59b46d1a50b9bec281925a9703f24a`, `bus_clk` 81.00 MHz, `pix_clk` 91.47 MHz, AE350 dedicated hop present, pixel clock on SPINE16+SPINE25) was put on the card as `/root/cores/console138k/tinynes_hdmi_test.bin` and loaded with `tangload`; the user saw the colour bars, then loaded Castlevania and reported it plays exactly as before. The build's bridge gate now accepts SPINE26 alone or SPINE16+SPINE25 together and still refuses every other set, `NPNR_GOWIN_CLK_FIRST` defaults to `pix_clk`, and a rebuild at seed 7 reproduced the deployed `.bin` byte for byte. `.ai/core-reference.md`'s DEV-017 gained the measurement, and the README describes the vendored transmitter, its licence and the gate. Audio is silent and the sink was not yet checked for an audio stream. The core-syntax audit re-read `.ai/core.md` and `.ai/core-syntax.md`, inspected the complete `.ai/` diff, confirmed `.ai/core.md` was not changed and no settled entry was rewritten, and validated this entry as number 41 of 100 with exactly six sections and allowed Status values.

#### Next Steps:

Ask the sink what it makes of the silent stream: if the television or receiver reports PCM at 48 kHz instead of no audio, the sample and clock-regeneration packets are being received, and the rest is wiring. Then feed real samples into the packetiser from `i2s_out`'s FIFO, which already runs at 75 MHz / 1536 = 48,828.125 Hz: either compute the ACR N/CTS for that rate or give the I2S unit a 12.288 MHz master clock so it runs at exactly 48 kHz, which means a further PLL. The pixel clock's two-spine route is measured but the individual spines are not: only the pair has been shown to work, so a future design that lands on SPINE16 alone or SPINE25 alone still needs its own test.

#### Files Modified:

- README.md
- fpga/ae350_soc/ae350_soc.sv
- fpga/ae350_soc/video.sv
- fpga/hdmi/LICENSE-MIT
- fpga/hdmi/audio_clock_regeneration_packet.sv
- fpga/hdmi/audio_info_frame.sv
- fpga/hdmi/audio_sample_packet.sv
- fpga/hdmi/auxiliary_video_information_info_frame.sv
- fpga/hdmi/hdmi.sv
- fpga/hdmi/hdmi_silent.sv
- fpga/hdmi/packet_assembler.sv
- fpga/hdmi/packet_picker.sv
- fpga/hdmi/serializer.sv
- fpga/hdmi/source_product_description_info_frame.sv
- fpga/hdmi/tmds_channel.sv
- tools/build_ae350_soc.sh
- tools/designs/ae350_soc.json
- tools/sweep.py

#### Status:

- Build: PASS
- Deployment: PASS
- User Test: PASS

---

## 42 COMMIT Unreleased 2026-10-21T14:12:00-07:00

#### Coming From:

Unreleased 00abf96

#### Purpose:

Carry real audio to the HDMI transmitter, so a game is audible on the television as well as on the Pmod I2S2.

#### Outcome:

`i2s_out` now exports its stream to the fabric's HDMI path: a toggle that flips once per frame, and the shifter's own `frame` register mirrored continuously, because the alternative, `next_frame`, only carries a value on the cycle it is popped and handed the transmitter zeros at every frame boundary. The pixel side synchronises the toggle in two stages, latches the pair when the synchronised value changes, and raises the transmitter's `clk_audio` for one pixel clock, which is how hdl-util's audio logic is clocked: `packet_picker` samples that clock in the pixel domain, and `audio_clock_regeneration_packet` measures CTS over N/128 edges of it against the pixel clock, so the packet declares the true I2S frame rate of 75 MHz / 1536 = 48,828.125 Hz with no table for it and no new PLL. Two earlier shapes carried no audio and are recorded in the reference: a free-running 48,828.125 Hz clock divided from `bus_clk`, and the same handshake sampling the FIFO's pop-cycle value. The fault was located with a 1.1 kHz tone generated from the pixel counter, which was audible on HDMI and proved the data islands, ACR packets and synchronisers before any sample was wired; gating that tone on the I2S pair being non-zero then fell silent, which put the fault in the handoff rather than the packets. A third round of confusion came from the test method rather than the design: `scripts/open/nes.tdsh`, which the desktop launcher runs, loads `/root/cores/console138k/tinynes.bin` every time it starts a game, so each launcher test was reloading the old DVI core over the image under test; the audio builds only ever ran in the moments between a `tangload` and the next launch. The final image removes the diagnostic tone, and an eight-seed sweep of the cleaned design gave 7 of 8 timing-clean placements with `pix_clk` 81.74 to 92.15 MHz and `bus_clk` 76.68 to 80.46 MHz; seed 8 was deployed as `tinynes.bin`, 4,746,220 bytes, SHA-256 `188d6a961d75e47ccf537b731746d669c5a96e80f7d3857efd53bb7843475723`, with the pixel clock on the measured SPINE16+SPINE25 pair and the AE350 dedicated hop present. The user launched Castlevania from the desktop launcher and reported perfect audio on the Pmod I2S2 and on HDMI together. The README and `.ai/core-reference.md`'s new DEV-020 record describe the handoff, the rate and the failed shapes. The core-syntax audit re-read `.ai/core.md` and `.ai/core-syntax.md`, inspected the complete `.ai/` diff, confirmed `.ai/core.md` was not changed and no settled entry was rewritten, and validated this entry as number 42 of 100 with exactly six sections and allowed Status values.

#### Next Steps:

Audio is now on both outputs from the same samples, so the next work is whatever the emulator needs: the boot test of every cartridge that entry 37 still holds, the AccuracyCoin work, and the authentic-NES list of entry 36. The card's `tinynes.bin` is now this HDMI build, and the DVI image it replaced is reproducible from `00abf96^`; if the DVI path is ever wanted back, that is the commit. Two limits worth remembering: the ACR declares 48,828.125 Hz rather than a nominal 48 kHz, which this television accepted but a stricter sink might not, and the pixel clock's two-spine route is measured only as a pair.

#### Files Modified:

- README.md
- fpga/ae350_soc/ae350_soc.sv
- fpga/ae350_soc/i2s_out.sv

#### Status:

- Build: PASS
- Deployment: PASS
- User Test: PASS

---

## 43 COMMIT Unreleased 2026-10-21T15:26:00-07:00

#### Coming From:

Unreleased 1e485ac

#### Purpose:

Record that the desktop's cartridge browser and settings are now one window, after TinyTang folded them together.

#### Outcome:

TinyTang entry 10 merged its TinyNES Launcher and TinyNES Control Deck into a single app whose first tab is Library, and deleted the launcher's source, registration and build entry; the user accepted the merged window on the board. This repository's README is the one that documents that window to a TinyNES reader, so its desktop section now names "TinyNES" with a Library tab rather than a separate launcher, and says the Input, Video and Saves tabs hold what the second window used to. No engineering file here changed: the apps live in TinyTang, and this cycle is the documentation that follows them. No build, deployment or hardware test applied. The core-syntax audit re-read `.ai/core.md` and `.ai/core-syntax.md`, inspected the complete `.ai/` diff, confirmed `.ai/core.md` was not changed and no settled entry was rewritten, and validated this entry as number 43 of 100 with exactly six sections and allowed Status values.

#### Next Steps:

Nothing is owed here for the merge. The open TinyNES work is unchanged: the boot test of every cartridge that entry 37 holds, the AccuracyCoin run of entry 37, the authentic-NES list of entry 36, and TinyDesk's 47-byte name and 63-file folder limits.

#### Files Modified:

- README.md

#### Status:

- Build: N/A
- Deployment: N/A
- User Test: N/A

---

## 44 COMMIT Unreleased 2026-10-22T06:33:44-07:00

#### Coming From:

Unreleased 7ad18d8

#### Purpose:

Correct the README where it said the TinyNES window's Library tab starts a game through `scripts/open/nes.tdsh`, after TinyTang moved that launch in-process.

#### Outcome:

TinyTang's entry 14 moved the Library's launch off the shell: picking a cartridge there now loads the core, runs the player and reloads the desktop core in a task of its own, through `tang_ae350_run()` in place of `tdsh run /root/scripts/open/nes.tdsh`, because a script started from the open desktop could be refused its worker task or its line table and printed `not enough memory to load the script` instead of starting a game. Two paragraphs of the README described the old path. The desktop section said the tab "starts the one chosen through this same script, so picking a game in the app is the shell line above typed for you"; it now says the Library does not use the script, names the reason, and records that this is TinyTang `d399c9b` and later, an earlier firmware still starting the chosen game with the script as the Files app and the desktop icon still do. The two-wire deploy paragraph said `tools/deploy_tinytang.sh` installs "the NES player and its launcher"; the script it uploads is the open handler rather than a launcher, and there has been no separate launcher window since entry 43, so the sentence now names the handler and what it serves. `scripts/open/nes.tdsh` itself is unchanged and still installs: it remains the path a double-clicked `.nes` takes, which this cycle does not change. No engineering file changed, so there was no build, deployment or hardware test to run. The core-syntax audit re-read `.ai/core.md` and `.ai/core-syntax.md`, inspected the complete `.ai/` diff, confirmed `.ai/core.md` was not changed and no settled entry was rewritten, and validated this entry as number 44 of 100 with exactly six sections and allowed Status values.

#### Next Steps:

A `.tdsh` started from the desktop's open handler still goes through `tdsh run`, so the Files app and the desktop icon remain exposed to the refusal this cycle documented around rather than fixed; moving them in-process as the Library was is the work that would close it, and it is TinyTang's. The stack margin of the Library's launch task was never measured, so a board session should read the `nes: done (0), N bytes of stack left` line. The rest is unchanged: the boot test of every cartridge that entry 37 holds, the AccuracyCoin work of entry 37, the authentic-NES list of entry 36, and TinyDesk's 47-byte name and 63-file folder limits.

#### Files Modified:

- README.md

#### Status:

- Build: N/A
- Deployment: N/A
- User Test: N/A

---

## 45 COMMIT Unreleased 2026-10-22T06:46:12-07:00

#### Coming From:

Unreleased a9e4db6

#### Purpose:

Take the .nes launcher out of TinyDesk's Files app and the desktop, at the user's direction, so a cartridge starts only from the TinyNES window's Library tab.

#### Outcome:

`scripts/open/nes.tdsh` is deleted, the only handler script this project shipped, and `tools/deploy_tinytang.sh` no longer installs it or creates `/root/scripts/open`; the deploy now puts the core image and the player and nothing else. The capability itself is TinyTang's, and its entry 15 records the part that mattered: deleting the script alone would have sent a double-clicked cartridge to TinyDesk's Editor, because the generic open-handler rule falls through to it, so the rule was removed and a smaller patch makes the Editor refuse a `.nes` with a message naming the Library. The board was deployed and the user reported PASS: a cartridge double-clicked in Files is refused rather than opened, and a game still starts from the Library. The card's `/root/scripts/open/nes.tdsh` was removed with `rm -r`, so a card that was deployed before this cycle no longer carries a script nothing reads. Two deploy facts are recorded because they are easy to get wrong again. `tools/deploy_tinytang.sh` defaults to `build/ae350_soc/ae350_soc.bin`, which is the build script's seed-11 default and has never been on hardware, while the card has carried seed 8 of entry 42's sweep since 2026-10-21, so this cycle passed `build/e44_audio_final/normal/seed8/design.bin` (SHA-256 `188d6a961d75e47ccf537b731746d669c5a96e80f7d3857efd53bb7843475723`, 4,746,220 bytes) explicitly rather than letting an unswept placement replace it. The player was rebuilt from the sources with `PLAY=1`, because `main.cpp` was newer than the last build, and its stripped image came out at 868,224 bytes with SHA-256 `961d8ecfa5b348d1e08c585150e41e40d904d71529a315a82b9795ba6a963e00`, identical to the player qualified in entry 39. TinyTang's firmware `d399c9b-dirty.a6c8ba4` was installed and its `platform` confirmed after the power cycle, the deploy loaded the core with `tangload`, and the board's heap read 50,528 bytes free of 101,192 with no refused allocation since boot. `README.md` no longer describes a double-clicked cartridge playing or a shell line that starts one, and the two-wire paragraph no longer says a handler is installed. `.ai/core-reference.md` revised TDESK-017, whose statement still named the open-handler patch, and TOOL-022, which still said the deploy installs a launcher; both gained the dated revision note and moved their verified dates. The core-syntax audit re-read `.ai/core.md` and `.ai/core-syntax.md`, inspected the complete `.ai/` diff, confirmed `.ai/core.md` was not changed and no settled entry was rewritten, and validated this entry as number 45 of 100 with exactly six sections and allowed Status values.

#### Next Steps:

The seed mismatch is a live hazard rather than a one-off: a plain `tools/deploy_tinytang.sh` puts an unswept placement on the card, so either the build script's default should become a swept seed or the deploy should refuse an image that is not one, and that is the next cycle this repository owes. The launch task's stack margin is still unread, though the run completed on 8 KiB. A `.zip` opened in Files still goes to the Editor, which the user has not asked to change. The rest is unchanged: the boot test of every cartridge that entry 37 holds, the AccuracyCoin work of entry 37, the authentic-NES list of entry 36, and TinyDesk's 47-byte name and 63-file folder limits.

#### Files Modified:

- README.md
- scripts/open/nes.tdsh (removed)
- tools/deploy_tinytang.sh

#### Status:

- Build: PASS
- Deployment: PASS
- User Test: PASS

---

## 46 COMMIT Unreleased 2026-10-22T17:51:09-07:00

#### Coming From:

Unreleased f059fd8

#### Purpose:

Make the SoC build's default seed the placement the board was tested on, so a plain `tools/deploy_tinytang.sh` can no longer put an untested image on the card, as entry 45 asked and the user approved as step 1 of the proposed plan.

#### Outcome:

`tools/build_ae350_soc.sh` now defaults `TINY_NES_SEED` to 8 instead of 11, and its comment and the README's build paragraph give the reason: seed 8 of entry 42's eight-seed sweep, 7 of 8 clean with the pixel clock routed first, at 79.38 MHz on `bus_clk` and 92.15 MHz on `pix_clk` with the pixel clock on SPINE16+SPINE25, is the image the board runs, and the default must stay the tested seed because the deploy takes this build's image unless given another. The seed-11 default had been chosen in entry 34, before the HDMI transmitter of entry 41 moved the placement, and the local `build/ae350_soc/ae350_soc.bin` it produced, SHA-256 `69195778a66d006eda79432051d0ef8d523c7985eeb4077b4a7c61105111e1f4`, was never on hardware. A plain `tools/build_ae350_soc.sh` at the new default passed every check and reproduced entry 42's sweep output byte for byte, `ae350_soc.bin` SHA-256 `188d6a961d75e47ccf537b731746d669c5a96e80f7d3857efd53bb7843475723` and `ae350_soc.fs` `24c8892497f8c5c28111cfc14c4c7a006db21397ea56ec3ca1ccca0acc700aa3`, with the AE350 dedicated clock hop present and 13 video block RAMs each on one clock. `tools/deploy_tinytang.sh`, run by the agent in two-wire mode with no argument, which before this cycle would have installed the seed-11 image, put that image on the card as `/root/cores/console138k/tinynes.bin` beside the unchanged stripped player `961d8ecfa5b348d1e08c585150e41e40d904d71529a315a82b9795ba6a963e00` at 868,224 bytes, and `tangload` loaded it without error, so the card's contents are what they were. The user started a game from the TinyNES window's Library tab and reported that it plays fine. The second half of entry 45's remedy, a deploy that refuses an image not on a list of board-tested digests, was proposed and not taken, by the user's choice of step 1 alone. The core-syntax audit re-read `.ai/core.md` and `.ai/core-syntax.md`, inspected the complete `.ai/` diff, confirmed `.ai/core.md` was not changed and no settled entry was rewritten, and validated this entry as number 46 of 100 with exactly six sections and allowed Status values.

#### Next Steps:

Any future change to the SoC image must move the build's default seed to the newly tested placement in the same cycle, since the deploy has no guard of its own and trusts that default. The remaining open work is unchanged from entry 45: the Library launch task's stack margin, a `.zip` opened in Files still going to the Editor, the boot test of every cartridge that entry 37 holds, the AccuracyCoin work of entry 37, the authentic-NES list of entry 36, and TinyDesk's 47-byte name and 63-file folder limits.

#### Files Modified:

- README.md
- tools/build_ae350_soc.sh

#### Status:

- Build: PASS
- Deployment: PASS
- User Test: PASS

---

## 47 COMMIT Unreleased 2026-10-22T18:31:17-07:00

#### Coming From:

Unreleased 37158e4

#### Purpose:

Move player 1's Wii Classic Controller from PMOD0 to the USB-A port the way TinyGBC does, as the user approved, keeping the button mapping exactly as it was on PMOD0.

#### Outcome:

TinyGBC's entries 13 and 14 put its pad's first I2C bus on USB-A port 2, the dock's only populated port, through Adafruit's Wii adapter fed from VBUS, and that change was ported here unchanged in shape: `fpga/ae350_soc/ae350_soc.sv` gained `usb_sda` and `usb_scl`, with `wii_pads` bus 0 on two open-drain `IOBUF`s on D+ (H13, SDA) and D- (G13, SCL) and buses 1 to 3 left on PMOD0's second to fourth pairs, so PMOD0's first pair is no longer read; `fpga/ae350_soc/ae350_soc.cst` places the pair as LVCMOS33 with pull-ups; and `fpga/ae350_soc/wii_pads.sv` gained LINES at offset 0x008, every bus's SDA and SCL pin levels, with its address in the access-valid term, whose absence had trapped TinyGBC's first build. `firmware/include/tinynes.h` names `TN_PAD_LINES` and `firmware/apps/pad_test/main.c` prints it at the start and with each status line. The player was not changed: bus 0 remains player 1 and `desk_link`'s HOME tap reads bus 0, so both follow the controller to USB-A, and at the user's direction the mapping is exactly the PMOD0 one, B as the NES's A, Y as its B, minus and plus as Select and Start, the D-pad and stick as directions. `tests/wii_pads_tb.sv` gained a bus with no pull-ups, which LINES must read as 0 and then follow back up, and passed; a build without `is_lines` in the access-valid term and one with LINES hard-wired to 0xff each failed it. `tests/ae350_soc_tb.sv` gained the two ports and a LINES read but could not be run: it has not elaborated since entry 41, first because the README's recipe omits `fpga/hdmi/` and then because its video-fetch test assigns to `screen.hcnt` and `screen.vcnt`, which entry 41 made wires, a fault present at `37158e4` before this cycle. An eight-seed sweep with `pix_clk` routed first (`build/e47_usb_pad/`) was 8 of 8 clean, every seed with the pixel clock on SPINE16+SPINE25, the AE350 hop and 13 single-clock 9-bit video block RAMs; seed 1, with the best margin on both clocks together at 87.17 MHz on `bus_clk` and 85.46 MHz on `pix_clk`, is now the build default, and `tools/build_ae350_soc.sh` reproduced its `.fs` byte for byte as SHA-256 `5960e0b319d12a768abfc28213f911bc6440517918135ab9b3230dac45c35a93`, `ae350_soc.bin` `50dc3754da996a41e0aa2b46cb9bb356b099232b4b1e84856b06e84fd60419ff`, 4,682,732 bytes. A plain `tools/deploy_tinytang.sh` put it on the card beside the unchanged player `961d8ecfa5b348d1e08c585150e41e40d904d71529a315a82b9795ba6a963e00`. `pad_test` through `fpgapipe` found the controller on bus 0 as a Classic with identity `00 00 A4 20 01 01` and no failed transfer over about 750,000 reads, LINES `ff` at idle, and the user's presses of every button in a stated order each reported that button alone, the layout WiiBrew publishes, which TinyGBC's record had said this controller does not follow; at about 110 s into that run the FPGA dropped the loaded image and came back running the factory core of its own flash (core 0, DEV-006) while the BL616 stayed up, which the user chose not to pursue, and an earlier run had ended in a reboot by the user. The user then started Castlevania (USA) (Rev 1) from the TinyNES window's Library: `PAD1=classic`, 4,558 frames at 180.8 percent, `LATE=0`, `MISSED=0`, no audio underrun or drop, exit 0 by HOME and minus, and the launch task printed `nes: done (0), 5400 bytes of stack left`, the margin entries 44 and 45 left unread, so about 2.8 KiB of its 8 KiB was used; after the desktop core reloaded TinyTang printed `tang.ini: the core did not take the socket declaration`. The user reported every button and the HOME toggle working and passed the cycle. In `.ai/core-reference.md` BRD-003 now records the populated port, its pull-downs and SW4, and its use here, WII-002 and WII-003 are carried from TinyGBC with WII-003 corrected to match WiiBrew, and PMOD-007 and EMU-005 follow the moved bus; the README describes the wiring, LINES and the seed. The core-syntax audit re-read `.ai/core.md` and `.ai/core-syntax.md`, inspected the complete `.ai/` diff, confirmed `.ai/core.md` was not changed and no settled entry was rewritten, checked that the reference's records and fast index list the same 172 ids, with DEV-020's index line out of record order as it already was at `37158e4`, and validated this entry as number 47 of 100 with exactly six sections and allowed Status values.

#### Next Steps:

The SoC testbench needs repairing before it can check anything again: its recipe should read `fpga/hdmi/` and its video-fetch test should drive the transmitter's `cx` and `cy` instead of assigning the counters entry 41 made wires. The FPGA's fall back to its flash image during `pad_test` is unexplained and was set aside by the user; if it recurs, the first question is whether it follows controller activity on the USB-A pair. TinyGBC's WII-003 should be corrected in that repository, and the desktop core's refused `tang.ini` socket declaration is TinyTang's to look at. The rest is unchanged: a `.zip` opened in Files still goes to the Editor, the boot test of every cartridge that entry 37 holds, the AccuracyCoin work of entry 37, the authentic-NES list of entry 36, and TinyDesk's 47-byte name and 63-file folder limits.

#### Files Modified:

- README.md
- firmware/apps/pad_test/main.c
- firmware/include/tinynes.h
- fpga/ae350_soc/ae350_soc.cst
- fpga/ae350_soc/ae350_soc.sv
- fpga/ae350_soc/wii_pads.sv
- tests/ae350_soc_tb.sv
- tests/wii_pads_tb.sv
- tools/build_ae350_soc.sh

#### Status:

- Build: PASS
- Deployment: PASS
- User Test: PASS

---

## 48 COMMIT Unreleased 2026-10-22T19:17:44-07:00

#### Coming From:

Unreleased f1891b1

#### Purpose:

Give the NES player save states, as the user approved: prove FCEUmm's state round-trips exactly on the PC and the A25, then save and load one quick slot from the controller, with a loaded state's battery RAM winning over the battery save.

#### Outcome:

FCEUmm already serialises the whole machine through `FCEUSS_Save_Mem` and `FCEUSS_Load_Mem` in `src/state.c`, which libretro's `retro_serialize` only wraps, so `firmware/apps/nes_bench/main.cpp` calls them directly: a slot is measured once by saving into a 1 MiB probe, as the libretro driver does, and allocated at the state's length. The benchmark gained `STATE=<n>` (Makefile), which saves before frame `n`, loads the state when the run ends and plays the frames after it again with the same script, reporting `TinyNES NES STATE AT=... BYTES=... SAVE=... LOAD=... VIDEO=<run>/<replay> AUDIO=<run>/<replay> MATCH` and failing otherwise. On the PC, Castlevania (USA) (Rev A) and The Legend of Zelda (USA) (Rev 1) matched from frames 300, 900 and 1500, while Kirby's Adventure (USA) (Rev 1) matched its picture but not its sound from 300 and 1500; a temporary per-frame comparison, since removed, showed the sound wrong for 36 and 26 frames after the load, from the eighth sample of the first frame with every sample count right, and `src/sound.c`'s state list turned out to omit `DMCDMABuf`, `sweepReload[2]` and the envelopes' `reloaddec`. Patch `patches/fceumm/0009-state-apu-latches.patch` saves them, after which all nine runs match, the states being 22,015, 22,043 and 13,876 bytes; the benchmark's own checksums stay `VIDEO=f2160661 AUDIO=4512be2f`, `tools/accuracycoin.py --expect` is unchanged at 90 of 146, and `tools/fetch_fceumm.sh` accepts the checkout as the pinned commit plus nine patches. The plain benchmark first failed to build because the new helpers were unused under `-Werror`; they are now compiled only into the builds that use them. On the board in two-wire mode, with `ae350_soc.bin` `50dc3754` unchanged, the A25 benchmark at `STATE=900` ran at 183.2 percent and matched with the PC's checksums, a save taking 974 us and a load 1,096 us. The `PLAY=1` player keeps one slot in the SDRAM: HOME with R saves and HOME with L loads, once a press and only while TinyDesk is not shown, neither being a tap of HOME in `desk_link.sv`, and it reports `TinyNES NES STATE SLOT=<bytes>` and each `SAVE OK`, `LOAD OK` or `LOAD EMPTY` with the frame and the time. The battery RAM is part of the state, so a loaded state's RAM is what the existing exit path writes back, which is the user's choice that the state wins, with no further code. `tools/deploy_tinytang.sh` installed the stripped player `4570463dc86c9b82377e8f7b72801265914b4a7403a2b29d34cb3346adac836b`, 874,036 bytes; in Castlevania (USA) (Rev 1) from the Library the user pressed HOME and L before saving, which logged `LOAD EMPTY`, saved once at frame 2538 in 926 us and loaded four times in about 1,070 us each, and the session ran 4,210 frames at 180.3 percent with `LATE=0`, `MISSED=0`, no audio underrun or drop and exit 0, the launch task again leaving 5,400 bytes of stack. The user reported that saves and loads work and passed the cycle; a later comment-only change to `main.cpp` leaves the stripped player byte-identical. The README gained a *Save states* section and describes patch 0009, `patches/fceumm/README.md` no longer says every patch is an accuracy fix, and `.ai/core-reference.md` gained EMU-009. The core-syntax audit re-read `.ai/core.md` and `.ai/core-syntax.md`, inspected the complete `.ai/` diff, confirmed `.ai/core.md` was not changed and no settled entry was rewritten, checked that the reference's records and fast index list the same 173 ids, and validated this entry as number 48 of 100 with exactly six sections and allowed Status values.

#### Next Steps:

Part 3 of the approved plan is next, across TinyNES and TinyTang: the player sends its slot to TinyTang at exit, as the battery save goes, and TinyTang keeps it as `/root/states/<game>` and offers to resume from it in the Library, sending it back after the cartridge for the player to load before the first frame, with the TinyNES window's Saves page listing and deleting states. The state should then carry a small header of its own, the core's commit and patch series and the cartridge's CRC, so a state from another build or game is refused rather than loaded. The paced hex path that carries the battery save would take several seconds for a 22 KB state, which is acceptable at exit, and a binary path is the improvement after that. The SoC testbench repair of entry 47 and the older items stand.

#### Files Modified:

- README.md
- firmware/apps/nes_bench/Makefile
- firmware/apps/nes_bench/main.cpp
- patches/fceumm/0009-state-apu-latches.patch
- patches/fceumm/README.md

#### Status:

- Build: PASS
- Deployment: PASS
- User Test: PASS

---

## 49 COMMIT Unreleased 2026-10-22T19:42:14-07:00

#### Coming From:

Unreleased c1e00b8

#### Purpose:

Make save states work the way the user set out after entry 48: one state per cartridge as on the NES Classic, L to save and R to load, kept on the card when saved and taken back at launch without loading, nothing at exit, and the TinyNES window's Saves page showing the selected cartridge's state.

#### Outcome:

The user replaced entry 48's next steps, which proposed several states, saving at exit and resuming at start, with this behaviour, and chose that L also write the card and that there be one state per cartridge. In `firmware/apps/nes_bench/main.cpp` a slot is now a state file: a 32-byte header, `TNS1`, the CRC-32 of the `.nes`, the first 32 bits of FCEUmm's commit and a checksum of the patch series (`NES_FCEUMM_COMMIT` and `NES_PATCH_SUM`, which the Makefile derives from `tools/fetch_fceumm.sh` and `patches/fceumm/`), the frame, the length and the state's CRC-32, then FCEUmm's state. HOME with L saves and HOME with R loads, the reverse of entry 48, and R refuses a state whose header names another cartridge or whose CRC does not match, while a different core is reported and loaded. A save is copied to a send buffer and goes out in the background through TinyTang's existing binary receive path, two `TinyNES STATE BEGIN` lines to wake the link, `TinyNES STATE DATA <bytes> <crc32>`, then the file as bytes through `tn_put_char`, because `_write` adds a carriage return to every newline, 256 bytes a frame, about 1.5 s for 22 KB; nothing else is printed while it goes, a line that comes due waits, a save made meanwhile follows it, and a send still going at exit is finished first so the host never counts the summary as payload. At launch the player asks with `TinyNES STATE WANT <address> <bytes>` after the battery save and takes the file into the slot without loading it, waiting about a second when the card has none. The DIAG build saves and loads but does not send, since its once-a-second lines would land in the payload. The benchmark's `STATE=<n>` replay now loads only through the header check and first proves it refuses another cartridge's state and one with a byte changed; Castlevania, Zelda and Kirby's Adventure matched from frames 300 and 900 on the PC, the benchmark's checksums stayed `VIDEO=f2160661 AUDIO=4512be2f` and AccuracyCoin stayed at 90 of 146. TinyTang's half is its entry 19: `tang_ae350_run` answers `STATE WANT` from `/root/states/nes/<cartridge>.state` and writes `STATE DATA` there through the battery save's verified `.part` replace, and the Saves page shows the selected cartridge's file, size, CRC-32, game CRC-32, frame and core. `tools/deploy_tinytang.sh` installed the player `a865a41d497f93a4e1b410bbdcaad7313318766fd8088071477dcce4f4b51ad4`, 876,064 bytes, beside the unchanged `ae350_soc.bin` `50dc3754`, and TinyTang `42ea867-dirty.f1b9751` was flashed; the user power-cycled, tested and reported that everything works perfectly, and afterwards `platform` read `tinytang 42ea867-dirty.f1b9751` and the card held `/root/states/nes/Castlevania.state` at 22,047 bytes, Castlevania's 22,015-byte state and its header. The player's own lines from that session were not captured, because the user tested before a listener was started. The README's *Save states* section and EMU-009 now describe this behaviour. The core-syntax audit re-read `.ai/core.md` and `.ai/core-syntax.md`, inspected the complete `.ai/` diff, confirmed `.ai/core.md` was not changed and no settled entry was rewritten, and validated this entry as number 49 of 100 with exactly six sections and allowed Status values.

#### Next Steps:

The state has no creation time while the board has no clock; the Saves page can show the file's time once TinyTang's RTC work turns FatFS timestamps on. A state that loses a frame on the way to the card leaves the previous file in place, reported only on TinyTang's console, so a lost send is invisible during play; a later cycle could show that on the desk layer if it proves to happen. The SoC testbench repair of entry 47 and the older items stand.

#### Files Modified:

- README.md
- firmware/apps/nes_bench/Makefile
- firmware/apps/nes_bench/main.cpp

#### Status:

- Build: PASS
- Deployment: PASS
- User Test: PASS

---

## 50 COMMIT Unreleased 2026-10-22T21:34:13-07:00

#### Coming From:

Unreleased 80e5403

#### Purpose:

Give TinyNES one master volume and a mute for HDMI and the I2S2 together, set from a new Audio tab in TinyTang's TinyNES window and applied by the player, as the user approved for TinyNES and TinyGBC alike.

#### Outcome:

The user first asked for a volume each for HDMI and the I2S2 and then settled on one master volume for both, which keeps the work out of the fabric: `i2s_out` hands the HDMI transmitter the same pair it shifts to the DAC, so a gain in the player covers both outputs, and the core, its seed and `ae350_soc.bin` `50dc3754` are unchanged. `firmware/include/tinynes.h` gained `tn_volume_gain(percent, mute)`, a gain out of `TN_VOLUME_UNITY` (256) that is the square of the percentage's fraction, so 50 percent is 64, about -12 dB, and every 5 percent step is louder than the last, with 100 percent exactly 256 and the mute 0, and `tn_volume_apply`, which scales a sample by it. `firmware/apps/nes_bench/main.cpp`'s `HostSettings` grew a volume and a mute after the palette, defaulting to 100 and 0, so a host that sends the old eighteen bytes leaves unity gain; the PLAY build computes `audio_gain` from them after `receive_settings`, prints `TinyNES NES VOLUME=<percent> GAIN=<n>`, and `send_audio` scales every sample, the level top-up repeating the scaled pair. `tests/test_volume.sh` builds `tests/volume_host.c` against the header with the address and undefined-behaviour sanitizers and passed nine checks, among them that 100 percent leaves all 65,536 sample values unchanged, that the mute and 0 percent are silent, that the twenty steps rise monotonically and that no step leaves the 16-bit range; the benchmark builds are untouched because the gain is compiled only into the PLAY build. TinyTang's half is its entry 20: `[audio] volume` and `mute` in `/nes.ini`, sent as bytes 19 and 20 of the settings blob, and the Audio tab with a slider in 5 percent steps, a percentage, a mute and Save. The PLAY and DIAG builds compiled clean, and the stripped player `0435d849bbc2fa450205856c9d0cb68ef06f3b2faf9080cf0bdb0e4c13667408`, 876,284 bytes, was put at `/root/ae350/tinynes-play.elf` with `tinytang_put.py`; the core was not redeployed. Before the test the card's `/nes.ini` was found to still hold the `[audio]` section TinyTang entry 78 stopped reading, with `volume = 75`, so the window opened at 75 percent and the user set it back to 100 and saved as part of the test; the user then reported PASS for the volume and mute on HDMI and the Line Out. The board was off USB when this entry was written, so the player's `VOLUME` line and the saved file were not read back. README describes the two bytes and the gain beside the settings request in its *Save states* section, and the tab in *Playing from the desktop*. The core-syntax audit re-read `.ai/core.md` and `.ai/core-syntax.md`, inspected the complete `.ai/` diff, confirmed `.ai/core.md` was not changed and no settled entry was rewritten, and validated this entry as number 50 of 100 with exactly six sections, prose in Purpose, Outcome and Next Steps, allowed Status values and only eligible paths in Files Modified.

#### Next Steps:

The volume is taken when a game starts, so a change made over a running game waits for the next one; hearing it at once needs the BL616 to reach the player during play, which the link has no path for, so that would be a fabric change in `desk_link.sv` and a seed sweep, to be proposed only if the user wants it. The older items stand: the state's creation time waits on TinyTang's RTC, a lost state send is visible only on TinyTang's console, and the SoC testbench repair of entry 47.

#### Files Modified:

- README.md
- firmware/apps/nes_bench/main.cpp
- firmware/include/tinynes.h
- tests/test_volume.sh
- tests/volume_host.c

#### Status:

- Build: PASS
- Deployment: PASS
- User Test: PASS

---

## 51 COMMIT Unreleased 2026-10-22T22:39:29-07:00

#### Coming From:

Unreleased 0a1ba9e

#### Purpose:

Fix the wrap the user found at the left edge of the picture once a game core is loaded, about seven pixels of the line's far end shown at its start, seen on the colour bars and on the desktop drawn over a game, in TinyNES and TinyGBC alike.

#### Outcome:

The cause is the video unit's alignment with hdl-util's transmitter. `hdmi.sv` takes the colour for `cx` one clock after it presents `cx`, the contract PROT-009 records, and entry 41 instead had `video.sv` delay `cx`/`cy` by four clocks before its four-stage colour pipeline, so every pixel arrived seven clocks late: the user's colour-bar screenshot had the white bar starting at column 7 with the black bar's last seven columns at 0 to 6, and on the desktop the left strip matched window pixels about fifteen lines lower near column 370, which is what the layer's cell address gives for a raster position in horizontal blanking, wrapped past the row's eightieth cell. TinyTang's `desktop.bin` does not have it: its `textdisp_wide.sv` already addresses four pixels ahead (`LAT = 4`), the fix PROT-009 came from. `fpga/ae350_soc/video.sv` now replaces the delay line with one register holding (`cx`, `cy`) advanced by four, wrapping at 1650 into the next line and at 750 into the next frame, so the colour lands one clock after its `cx`; the game picture was also seven pixels right of centre and is now centred. `tests/video_tb.sv`, which still decoded the TMDS outputs the unit lost in entry 41 and no longer compiled, now drives a free-running 1650x750 raster as the transmitter does and checks every RGB against the pixel `cx` named one clock earlier; with the fix it passes every frame (bars, both buffers, palette and emphasis, the desk layer, the rewritten cell and the three aspects), and against the old unit it fails throughout, 40,320 mismatches on the bars alone, seven pixels at each of the eight bar edges on 720 lines. TinyGBC carries the same fix as its entry 21. An eight-seed sweep with the pixel clock routed first (`build/e51_lead`) was clean on all eight with no hold violation, `bus_clk` 78.05 to 91.06 MHz and `pix_clk` 81.58 to 91.69; seed 6, 91.06 MHz on both, is the new default in `tools/build_ae350_soc.sh`, and `TINY_NES_SEED=6` rebuilt it through every gate (the AE350 hop present, 13 video block RAMs each on one clock, the pixel clock on SPINE16+SPINE25) to `ae350_soc.fs` `fc087974e23ee70f55774f372ae2027ffa0f59b5f78844d0c4336aab4ecaa9c6`, the sweep's seed-6 image byte for byte, and `ae350_soc.bin` `d6bc2a6d359d30a4ba656690e79a123dc9e2742bb1cf2ffa6733e6611f8fa8ef`. `tools/deploy_tinytang.sh` put it at `/root/cores/console138k/tinynes.bin` with the unchanged player `0435d849` and loaded it; the desktop core was loaded again afterwards. The user looked at the colour bars and thought them right but deferred the test with a game to a later session, so this entry is a handoff with the board test not run. README's seed paragraph and PROT-009's verification were revised. The core-syntax audit re-read `.ai/core.md` and `.ai/core-syntax.md`, inspected the complete `.ai/` diff, confirmed `.ai/core.md` was not changed and no settled entry was rewritten, and validated this entry as number 51 of 100 with exactly six sections, prose in Purpose, Outcome and Next Steps, allowed Status values and only eligible paths in Files Modified.

#### Next Steps:

The user test is outstanding, on both cores: the colour bars starting at column 0 with the black bar whole, the desktop over a running game with a clean left edge and no second cursor when the mouse is at the left, the game picture centred, and play, sound, volume and save states as before. If it passes, seed 6 stands as the tested default; if not, the sweep's other clean seeds are in `build/e51_lead`. The older items stand: the SoC testbench repair of entry 47, the state's creation time waiting on TinyTang's RTC, and a lost state send visible only on TinyTang's console.

#### Files Modified:

- README.md
- fpga/ae350_soc/video.sv
- tests/video_tb.sv
- tools/build_ae350_soc.sh

#### Status:

- Build: PASS
- Deployment: PASS
- User Test: NOT RUN

---

## 52 COMMIT Unreleased 2026-10-23T14:26:27-07:00

#### Coming From:

Unreleased b5e1899

#### Purpose:

Make controller 1 work through 8BitDo's Retro Receiver for the NES/SNES Classic as well as with a Classic Controller plugged straight into Adafruit's adapter, as the user approved.

#### Outcome:

The receiver was read from TinyTang's console with `tangi2c` on its desktop core, the bus TinyNES uses (USB-A H13/G13 through the adapter): with a Wii Remote and Classic Controller paired to it, it identified as `00 00 a4 20 01 01`, accepted by the existing Classic check, but sent data format 3, eight bytes with the buttons in bytes 6 and 7, whatever `0xfe` said, reading `84 86 86 86 00 00 ff ff` at rest, `ff ef` with A held and `fb fe` with Start and Up held; a six-byte read would have taken its triggers, `00 00`, as every button held. The genuine Classic Controller read `0xfe` as `01`, switched to format 3 when `0x03` was written, reporting `03` in identity byte 4, and sent `80 83 7f 85 1a 11 ff ff`, `ff ef` with A held, the positions of its format-1 report `a0 1f 10 62 ff ff` at higher resolution. An Xbox Series controller cannot be used, the receiver's manual excluding it and BL616 Bluetooth having failed with it in TinyTang's records, and the user's Joy-Cons were flat. `fpga/ae350_soc/wii_pads.sv` now writes `0xfe = 0x03` after the wake-up and waits 20 ms, reads the six-byte identity from the top of a widened 64-bit read register, and polls eight bytes, packing each report into format 1's six bytes so DATA, DATA2, `pad0_held` and the AE350 software keep their layout; the genuine controller's rest report packs to exactly its format-1 bytes. The bench exposed a second fault: a clock-divider write's restart cut a transfer short and left a controller mid-byte holding SDA, which six-byte reads had only escaped by timing, so a restart now resets the sequencer and lets the transfer in flight finish with its STOP. `tests/wii_pads_tb.sv` models a Classic Controller that sends format 1 until told format 3 and the receiver, checks both packed reports and identities (pad 0 DATA `0x62101fa0`, DATA2 `0x0103fbff`; pad 1 `0x001021a1`, `0x0101fbff`), waits the wake-up's added 20 ms after the divider write, and passed; it failed on each of four planted faults, no `0xfe` write, a six-byte data read, buttons from the trigger bytes and the old cutting restart. An eight-seed sweep (`build/e52_fmt3`) was clean on all eight with no hold violation, `bus_clk` 76.14 to 87.03 MHz and `pix_clk` 86.78 to 93.25 MHz, and the default seed 6, 83.10 and 92.09 MHz, rebuilt through every gate (the AE350 hop present, 13 video block RAMs each on one clock, the pixel clock on SPINE16+SPINE25) to `ae350_soc.fs` `2a356060084bad434a19002e2187a00683fe44594f35809dabdf364eebdf9e99`, the sweep's seed-6 image byte for byte, and `ae350_soc.bin` `5cd4ab004f7af3c91d9cb34f6f5b5d44149c3bb3a12e1bf1922b958a8bf720f8`, 4,777,964 bytes, put at `/root/cores/console138k/tinynes.bin` with TinyTang's `tinytang_put.py` beside the unchanged player `0435d849`. The user started Castlevania from the TinyNES window with the Classic Controller in the adapter and with the Wii Remote and Classic Controller through the receiver, and passed both. Earlier that day the user had also played Castlevania on entry 51's image, started from the shell, with controls, play and F12 working and the exit freezing, which TinyTang's entry 23 records. The README describes the format-3 read, the packing and the restart. `.ai/core-reference.md` gains WII-004 and revises WII-001. The core-syntax audit re-read `.ai/core.md` and `.ai/core-syntax.md`, inspected the complete `.ai/` diff, confirmed `.ai/core.md` was not changed and no settled entry was rewritten, found the reference's six YAML blocks parse with records and index in the same order but the index naming DEV-020, which has had no record since before this cycle, and validated this entry as number 52 of 100 with exactly six sections, prose in Purpose, Outcome and Next Steps, allowed Status values and only eligible paths in Files Modified.

#### Next Steps:

TinyGBC carries its own copy of `wii_pads.sv` and needs the same format-3 read and restart change in a cycle of its own before the receiver works there. Entry 51's checks that were not repeated remain open: the colour bars starting at column 0 and the desktop's left edge over a running game. DEV-020 needs its record written from entry 42's findings, or its index line removed. The older items stand: the SoC testbench repair of entry 47, the state's creation time waiting on TinyTang's RTC, now running on its desktop core, and a lost state send visible only on TinyTang's console.

#### Files Modified:

- README.md
- fpga/ae350_soc/wii_pads.sv
- tests/wii_pads_tb.sv

#### Status:

- Build: PASS
- Deployment: PASS
- User Test: PASS

---

## 53 COMMIT Unreleased 2026-10-27T23:40:06-07:00

#### Coming From:

Unreleased a684731

#### Purpose:

Record why the cartridge launches from the TinyNES and TinyGBC desktop windows returned to the desktop after the colour bars, and the supply the board now runs on.

#### Outcome:

The launches were supply brown-outs, not a firmware fault. The board was running from a bench supply at 4.2 V on the battery connector J5, and at that input the system rail sits about 3.9 V after the input Schottky and falls further across the harness, so the load of configuring a core or reading a cartridge, whose transient exceeds 0.5 A, takes the 3.3 V rail through its dropout and the session returns to the desktop; the same launches ran at 4.5 V, and every launch the agent ran from the shell in this session succeeded because the board was then on the PC's 5 V OTG supply. The colour bars were the freshly configured core's own picture, not a player failure. The agent also established that a window launch is not silent, which corrects the note in TinyMaps' handoff: `tdsh_bl616_output` falls back to the USB console when there is no shell session, so a host holding the port open with DTR asserted sees the whole sequence, `TinyNES WANT`, the zip's name and inflated size, the CORE line, the state and settings requests and `TinyNES LINK`, and one such capture also recorded 2,003 frames at 188.1 percent and `TinyNES EXIT 0` from a console run. Ruled out by test: the link rate, which answered at 2,000,000 baud on every check; the desk layer, because a console launch with `osd desk on` played and exited cleanly; and the cores, player, card and cartridges, all of which played from the shell. The user has set the configuration going forward: the board runs at 4.5 V on the battery connector unless noted, and the OTG port at 5 V is the other supply, with no cell fitted. README gained a Power section, and `.ai/core-reference.md` gained BRD-014 and revised BRD-005. No engineering file changed, so no build or deployment applied, and the user's own test at 4.5 V is the acceptance. The core-syntax audit re-read `.ai/core.md` and `.ai/core-syntax.md`, inspected the complete `.ai/` diff, confirmed `.ai/core.md` was not changed and no settled entry was rewritten, and validated this entry's number, its six sections, its prose and its Status values.

#### Next Steps:

Repair or replace the failed part on the dedicated power input so the board has an in-spec 5 V supply; until then the 4.5 V bench arrangement stands, and any launch that returns to the desktop should be checked against the supply first, with a min-hold meter on `+BATT` at the board during the load. Whether a charged 1S cell can carry the heavy load was not tested. TinyGBC's and TinyTang's logs carry the same launch symptom and need the same correction, and TinyMaps' workaround of powering J5 at 4.2 V or below needs this caveat. The older items stand: the SoC testbench repair of entry 47, the state's creation time waiting on TinyTang's RTC, and a lost state send visible only on TinyTang's console.

#### Files Modified:

- README.md

#### Status:

- Build: N/A
- Deployment: N/A
- User Test: PASS

---

## 54 COMMIT Unreleased 2026-11-04T21:09:55-07:00

#### Coming From:

Unreleased f4e542e

#### Purpose:

Repair `tests/ae350_soc_tb.sv`, the whole-SoC regression test that has not elaborated since the HDMI transmitter replaced the DVI encoder in entry 41, so that both of its modes run again.

#### Outcome:

The testbench had three faults, not the two entry 47 recorded. The recipe's source list omitted `fpga/hdmi/`, and `test_video_fetch` assigned `screen.hcnt` and `screen.vcnt`, which entry 41 made wires derived from the transmitter's `cx`/`cy` and entry 51 turned into the lead register. Beneath both lay the obstacle that stopped every attempt: iverilog cannot elaborate hdl-util's transmitter at all, and fails with 16 elaboration errors, among them the array slice in `packet_picker.sv`, a part select on an array parity in `packet_assembler.sv` and constant selects inside `always_*` processes in `audio_sample_packet.sv`, so adding `fpga/hdmi/` to the recipe only moved the failure later. `tests/ae350_soc_tb.sv` now carries its own `hdmi` with `fpga/hdmi/hdmi.sv`'s parameters and ports and a free-running 1650x750 raster on `clk_pixel`, presents `cx`/`cy` the way the transmitter presents them and ties `tmds` low, which keeps this project's own `hdmi_silent` wrapper as the module under test; a generate-time `$fatal` refuses any `VIDEO_ID_CODE` but 4, the only frame the video unit can be honest against. The dead `OSER10` stub is gone, since nothing has instantiated it since entry 41, and the comment that claimed the video testbench checks the TMDS words is corrected. `test_video_fetch` moves the picture by assigning the stub's `cx`/`cy` through a new `set_raster` task, `hcnt` 1640 being `cx` 1636 because the unit leads the presented position by four. Both modes now elaborate with no error and pass: `TEST=0` prints 11 `PASS` lines including the SDRAM video line fetches beside a RAM port read, `TEST=1` prints its one, and both `vvp` runs exit 0. The test still bites, checked by planting faults one at a time and reverting each: `vaddr <= {FB_BASE, fr_buf, fr_line + 1'b1}` in `video.sv` made it report `line 0 fetched from 1ff01`, and adding one to the SDRAM window compare in `ahb_ram.sv` made it report `write 0 at 40000000 got an ERROR response`, so the repaired raster hook drives the fetch path rather than passing vacuously. The other four testbenches were re-run in this session and passed, as did the loader and volume host tests, though `tests/test_cart_zip.sh` was run with no cartridge folder and so compared no files, proving only that it builds. The README's recipe now lists `fpga/hdmi/hdmi_silent.sv` explicitly and a new paragraph says why, and the sentence claiming `tests/video_tb.sv` decodes frames from the TMDS words is corrected, that unit having checked RGB since entry 51. No engineering design file changed and no bitstream was rebuilt, so there was nothing to deploy and no hardware test applies. The board was found running TinyTang `7c44fb3-dirty.1491160`, newer than any firmware this log records, with the card holding `tinynes.bin` at 4,777,964 bytes and the player at 876,284 bytes, both matching entry 52. The core-syntax audit re-read `.ai/core.md` and `.ai/core-syntax.md`, inspected the complete `.ai/` diff, confirmed `.ai/core.md` was not changed and no settled entry was rewritten, and validated this entry as number 54 of 100 with exactly six sections, prose in Purpose, Outcome and Next Steps, allowed Status values and only eligible paths in Files Modified.

#### Next Steps:

The SoC testbench now works, so the next opportunity it creates is that the video unit has no whole-SoC check of the desk layer or of a shown frame end to end, which entry 47's `LINES` read only touches. Entry 51's hardware checks remain unrun and are the oldest open item: the colour bars starting at column 0, a clean left edge on the desktop over a running game, the game picture centred, and play, sound, volume and save states as before, with seed 6 standing as the tested default only if they pass. The README paragraph that describes all four TMDS lanes leaving through `OSER10`s with `1111100000` per pixel is stale since entry 41 replaced the serialisers and needs correcting. The board's TinyTang `7c44fb3-dirty.1491160` is ahead of this log and should be recorded. The older items stand: the state's creation time waiting on TinyTang's RTC, a lost state send visible only on TinyTang's console, TinyGBC needing entry 52's format-3 read and restart, and the power-input part that measures about 0.9 ohm across VBUS and ground.

#### Files Modified:

- README.md
- tests/ae350_soc_tb.sv

#### Status:

- Build: PASS
- Deployment: N/A
- User Test: N/A

---

## 55 COMMIT Unreleased 2026-11-04T22:39:13-07:00

#### Coming From:

Unreleased 2c591bf

#### Purpose:

Requalify the image the board was tested on before it is published as release 0.1.0, and establish the build chain that reproduces it, since a clean rebuild at the default seed produced different digests.

#### Outcome:

The tested image is reproducible, and only on an older toolchain. A clean rebuild at the default seed gave `93980905` for `ae350_soc.bin` and `3d5df7bd` for `ae350_soc.fs` against the tested `5cd4ab00` and `2a356060` recorded in entries 52 and 53, with no engineering file changed between the tested commit and `HEAD`. Three chains were then built over identical sources: today's apicula `495661a` with today's nextpnr `16237b0f` gave the first pair; apicula `7a82e4a` with nextpnr `7a77226c` gave `bb9832f8` and `1f1e1eb8`; and apicula `1d43011` of 2026-10-22 with nextpnr `15d96a16` of 2026-10-23 gave `2a356060` and `5cd4ab00`, byte for byte the tested image. Two runs of the current chain were identical to each other, so the build is deterministic per chain and the difference is the chain. The difference was localised before the chain was blamed: unpacked with `gowin_unpack`, the tested and current images carry identical LUT4, MUX2, IO, OSER10, DFF and block RAM placement, the same 83.10 MHz on `bus_clk` and 92.09 MHz on `pix_clk`, and differ at 104 flip-flop sites while sharing 19,278 differing configuration lines; re-packing the October-routed design with the October `gowin_pack` gave today's digest, which exonerated the packer; and that left nextpnr's generated gowin architecture, built at compile time from an apicula chipdb that the fork does not track. Reference record TOOL-024 records the pin, that the database for the tested image is `4b257561` against today's `e74b77e4`, and that apicula's PLL output-enable and PLL-to-plane commits of 2026-10-31 are what moved it. The release artifacts were then assembled and every gate re-run against this tree. The SoC testbench passed both modes, 11 `PASS` lines and one, exit 0 in each; `desk_link_tb` 8 checks, `video_tb`, `wii_pads_tb` and `i2s_out_tb` all pass; `test_loader_host.py` 6 of 6, `test_volume.sh` 9 checks, and `test_cart_zip.sh` now passes on a real archive, 1 unpacked, 1 compared, 0 bad, which closes the vacuous run noted in entry 54. The player reproduces byte-identically at `0435d849` and 876,284 bytes, with the strip convention measured rather than assumed: `strip -g` gives 876,284, while `--strip-all` and `--strip-unneeded` give 662,912 and would have shipped the wrong artifact. The gitignored `build/firmware/apps/nes_play/nes_bench.elf` was a stale 2026-10-22 build that `make` judged current, so the qualified player came from a clean `BUILD=` directory. A card-shaped bundle was staged under `build/release_0.1.0/`: `tinynes.bin` `5cd4ab00` 4,777,964 bytes, `tinynes.fs.gz` `71fe2590` which gunzips back to `2a356060`, `tinynes-play.elf` `0435d849`, and `AccuracyCoin.nes` `8ac8904a` with a `tang.ini` declaring the I2S2 on PMOD1 and leaving PMOD0 free for the controllers. Nothing was deployed and no bitstream was loaded, at the user's instruction, so no hardware result exists in this cycle and none is claimed; the qualification is that the artifacts are bit-identical to the image the user passed in entries 52 and 53 and that every simulation and host gate passes against the same tree. Two findings belong to the release rather than to this cycle's work and are carried forward as open: the bitstream is licence-clean, since the design is this project's MIT RTL, hdl-util's MIT transmitter already noticed at `fpga/hdmi/LICENSE-MIT`, TinyTang's MIT encoder and public-domain font8x8, and carries no FCEUmm at all, while `tinynes-play.elf` links FCEUmm and is therefore GPL-2.0, which the `TinyNES` README already says is not distributed and which publishing now overrides under GPL-2.0's source-availability terms, so PROV-007's "local use only" wording needs revising; and TinyTang's own released firmware `dba104c` is a strict ancestor of `42ea867`, the commit this project's save states require, so a bundled firmware would ship a card whose save states do nothing and the notes must state a minimum TinyTang commit instead. The core-syntax audit re-read `.ai/core.md` and `.ai/core-syntax.md`, inspected the complete `.ai/` diff, confirmed `.ai/core.md` was not changed and no settled entry was rewritten, checked that the reference's records and fast index list the same 176 ids with DEV-020's index line out of record order as it has been since entry 42 and TOOL-024 correctly placed beside TOOL-023, and validated this entry as number 55 of 100 with exactly six sections, prose in Purpose, Outcome and Next Steps, allowed Status values and no engineering file in Files Modified.

#### Next Steps:

The release is ready to assemble but not to publish. The immediate handoff is that the build script does not pin the chain, so `tools/build_ae350_soc.sh` should take the apicula commit, the nextpnr commit and the chipdb digest as declared inputs and refuse to build on a different chain, because a plain run today silently produces an image that was never on hardware; until that gate exists, no image may be called qualified because it came out of the tree. Next, the release itself follows TinyTang's `v0.1.0` model: one gzipped tar of the card's contents with a card `README.md` at its top level and `root/` beneath it, release notes with fixed sections, and a SHA-256 table for every file inside, and it needs the user's version text, a card README in TinyTang's voice, and the decision on the player that PROV-007 must then record. The bundle staged here lacks the card README and the notes and has not been tarred. The board is running TinyTang `7c44fb3-dirty.1491160` from 2026-11-04, newer than any TinyTang release, so the minimum-commit statement must name it or the commit that qualifies save states. Entry 51's visual checks were confirmed by the user in this cycle, so seed 6 stands as the tested default. Open and unchanged: the README paragraph claiming all four TMDS lanes leave through `OSER10`s, stale since entry 41; DEV-020's misplaced record; the power-input part measuring about 0.9 ohm across VBUS and ground; the state's creation time waiting on TinyTang's RTC; and TinyGBC needing entry 52's format-3 read and restart.

#### Files Modified:

None.

#### Status:

- Build: PASS
- Deployment: N/A
- User Test: N/A

---

## 56 COMMIT Unreleased 2026-11-07T09:22:16-07:00

#### Coming From:

Unreleased 07bcf2f

#### Purpose:

Move TinyNES from MIT to GPL-3.0-only, so the core carries the same licence as the rest of this family.

#### Outcome:

The repository is now GPL-3.0-only: `LICENSE` holds the FSF GPL-3 text verbatim, byte-identical to the copies TinyTang's `fpga/desktop/`, TinyCreature, TinyNode, TinyPhosphor and Tang-Phosphor ship (SHA-256 `3972dc9744f6499f0f9b2dbf76696f2ae7ad8af9b23dde66d6af86c9dfb36986`), and 69 of the 70 files that carried `SPDX-License-Identifier: MIT` now say `GPL-3.0-only`. The licence was available rather than forced, and that is worth recording precisely because it decides whether this was a legal necessity or a choice: the only emulator linked into a TinyNES program is FCEUmm, and all 491 of its files that carry a GPL notice grant "or any later version", with not one version-2-only straggler among them, so version 3 is permitted on every one of them and MIT was equally permitted before. The reason to move is consistency with the family rather than compatibility. `tools/fs_to_bin.py` deliberately keeps MIT: it is TinyTang's converter copied verbatim with its own notice, TinyTang remains MIT, and relabelling a copy would make a true provenance note false for no gain, MIT being compatible with GPL-3.0; the same call was made for the same file in TinySNES in its entry 24. Three further sets of files were examined and left with their own terms rather than swept. Sameer Puri's HDMI transmitter under `fpga/hdmi/` is ten MIT files vendored whole beside `fpga/hdmi/LICENSE-MIT`, nine of which name him and one of which, `serializer.sv`, is covered by that file; rewording their headers would strip an attribution MIT requires them to carry, so they were left untouched rather than given a header asserting an authorship they do not have. `hdmi_silent.sv` in the same directory did move, because its own header calls it this project's wrapper around that transmitter and its job is to adapt the array port to the Yosys front end. And the FCEUmm patches in `patches/fceumm/` remain GPL-2.0-or-later in their own headers, which is what the code they change says. `README.md`'s "References and licensing" section was rewritten rather than edited in place, because four of its statements became false: that the RTL here is "original MIT-licensed code", that `video.sv`'s TMDS encoder is "also MIT", that `tools/fs_to_bin.py` is "likewise TinyTang's MIT converter" as if the copy shared the source's licence, and that "the `nes_bench` harness is MIT-licensed" — the harness is this project's own and now GPL-3.0-only. The section now states the licence, gives the FCEUmm "or later" reasoning that makes it permissible, and keeps each third-party component's real terms: libretro-common's DEFLATE decoder, AccuracyCoin and TriCNES stay MIT, the FCEUmm patches stay GPL-2.0-or-later, the HDMI transmitter stays MIT, and font8x8 stays public domain. Verification is proportionate to a comment-and-prose change: `git diff -U0` over every source file contains no changed line other than an `SPDX-License-Identifier` line, so no expression, port, parameter or command moved; both test scripts pass, `tests/test_cart_zip.sh` and `tests/test_volume.sh`, the second of which compiles and runs `volume_host.c` and so exercises a changed file rather than only reading it; and the eighteen changed shell and Python files pass `bash -n` and `py_compile`. No bitstream was built and nothing was deployed, because a licence header cannot alter a netlist. The core-syntax audit re-read `.ai/core.md` and `.ai/core-syntax.md`, inspected the complete `.ai/` diff and confirmed it adds this entry and nothing else, that `.ai/core.md` was not changed and that entries 1 to 55 were not rewritten, and validated this entry as entry 56 with six sections in order, a one-sentence Purpose, prose Outcome and Next Steps, eligible Files Modified paths, permitted Status values, no self-referencing hash and a count of fifty-six against the 100-entry limit.

#### Next Steps:

TinyGBC is the remaining core in this pass and it does not copy TinyNES's reasoning: gambatte, the emulator its player links, is GPL-2.0-only — 64 of its files carry the licence and 189 occurrences of "version 2" come with no "any later version" anywhere, and `tools/fetch_gambatte.sh` calls it GPL-2.0 — so GPL-3 is not available to TinyGBC and it takes GPL-2.0-only, which is still an improvement because it currently has no licence file at all. The same audit is worth running over the other unlicensed cores when they are taken up, since TinyGBA, TinyMaps, TinyVCMI, TinyPetz and TinyControl have no licence file either and default copyright is stricter than any of the options being chosen here. Nothing else in this repository needs attention: the low-frequency artifact, the GSU work and the SDRAM path are as entry 55 left them, and no build or deployment was involved.

#### Files Modified:

- LICENSE
- README.md
- firmware/apps/audio_test/Makefile
- firmware/apps/audio_test/main.c
- firmware/apps/nes_bench/Makefile
- firmware/apps/nes_bench/cart_zip.c
- firmware/apps/nes_bench/cart_zip.h
- firmware/apps/nes_bench/fceu_settings.c
- firmware/apps/nes_bench/main.cpp
- firmware/apps/nes_bench/rom.S
- firmware/apps/pad_test/Makefile
- firmware/apps/pad_test/main.c
- firmware/apps/rt_test/Makefile
- firmware/apps/rt_test/main.cpp
- firmware/apps/video_test/Makefile
- firmware/apps/video_test/main.c
- firmware/boot/Makefile
- firmware/boot/crt0.S
- firmware/boot/link.ld
- firmware/boot/load.c
- firmware/boot/load.h
- firmware/boot/main.c
- firmware/common/memtest.c
- firmware/common/memtest.h
- firmware/common/uart.c
- firmware/common/uart.h
- firmware/include/tinynes.h
- firmware/rt/crt0.S
- firmware/rt/include/sys/dirent.h
- firmware/rt/link.ld
- firmware/rt/rt.mk
- firmware/rt/syscalls.c
- fpga/ae350_soc/ae350_soc.sv
- fpga/ae350_soc/ahb_boot_rom.sv
- fpga/ae350_soc/ahb_ram.sv
- fpga/ae350_soc/ahb_sdram.sv
- fpga/ae350_soc/desk_link.sv
- fpga/ae350_soc/exts_uart.sv
- fpga/ae350_soc/i2s_out.sv
- fpga/ae350_soc/video.sv
- fpga/ae350_soc/wii_pads.sv
- fpga/ae350_uart/ae350_uart.sv
- fpga/hdmi/hdmi_silent.sv
- tests/ae350_soc_tb.sv
- tests/ae350_uart_tb.sv
- tests/cart_zip_host.c
- tests/desk_link_tb.sv
- tests/host_loader.c
- tests/i2s_out_tb.sv
- tests/sdram_model.sv
- tests/test_cart_zip.sh
- tests/test_loader_host.py
- tests/test_volume.sh
- tests/video_tb.sv
- tests/volume_host.c
- tests/wii_pads_tb.sv
- tools/accuracycoin.py
- tools/build_ae350_soc.sh
- tools/build_ae350_uart.sh
- tools/check_ae350_uart.py
- tools/deploy_tinytang.sh
- tools/fceumm_patch.sh
- tools/fetch_accuracycoin.sh
- tools/fetch_fceumm.sh
- tools/fetch_font8x8.sh
- tools/gen_desk_font.py
- tools/gen_fceumm_palettes.py
- tools/gowin_hdmi_timing.sh
- tools/hdmi_timing.py
- tools/load_ae350.py
- tools/sweep.py

#### Status:

- Build: N/A
- Deployment: N/A
- User Test: N/A

---

## 57 COMMIT Unreleased 2026-11-21T11:11:35-07:00

#### Coming From:

Unreleased 7013393

#### Purpose:

Let TinyTang's Classic Bluetooth pads play TinyNES beside the wired Classic Controllers, by taking the 0x09 frame TinyTang now sends.

#### Outcome:

The operator played TinyNES with the wired Classic and an 8BitDo over Bluetooth and found only HOME working on the 8BitDo, because the pad ends at TinyTang's BL616, which kept its buttons to itself, while this core reads its pads in its own fabric and `desk_link.sv` skipped every frame type but 0x01, 0x08 and 0x13 to 0x15. TinyTang's entry 66 sends the pads as PROT-002's 0x09, two big-endian words in its pad order with HOME in bit 12, and this cycle receives them. `desk_link.sv` keeps a four-byte 0x09 frame as `pads`, `{h2, h1}`, lets it go `HOLD_CLOCKS` (250 ms) after the last frame and when link mode ends, so a button cannot stay held when TinyTang stops sending, and ignores a shorter frame; `exts_uart.sv` reads it at `0xe800001c` as the PADS register, its register select widened from three bits to four, and `ae350_soc.sv` wires the two. `firmware/include/tinynes.h` gains `TN_LINK_PADS` and its bits, and the player's `read_pad()` in `firmware/apps/nes_bench/main.cpp` now takes TinyTang's pad n as player n through `link_held()`, each button by position to the Classic's own bit, ORed with Wii controller n before the mapping, so the user's face-button choice, HOME with L or R and the HOME and SELECT quit apply to it unchanged, and an absent wired pad no longer hides the Bluetooth one; `WII_A` and `WII_X` are now defined beside the other Classic bits, `WII_X` having lived in the DIAG block only. The operator chose that Bluetooth pad 1 is player 1 and pad 2 player 2. `tests/desk_link_tb.sv` gained a PADS section covering a frame, its hold while frames keep coming, its release after `HOLD_CLOCKS` and after a release frame, a short frame, a refused write and the clear on leaving link mode, and passes with nine PASS lines; four planted faults, no expiry, swapped words, no clear on leaving link mode and a latch on the second byte, were each caught. The whole-SoC testbench gave its baseline of eleven PASS lines in mode 0 and one in mode 1. The player was rebuilt from a fresh `build/firmware/apps/nes_play`, the stale 2026-10-22 directory entry 55 warned of being moved aside rather than trusted, and strips to 876,356 bytes, SHA-256 `6d8e8e54af1f9d92dde73e513be49e7370f342de31a9e9d85aa8955c2955122d`. `tools/build_ae350_soc.sh` at the default seed 6, with apicula `495661a` and nextpnr `16237b0f`, which is the current chain of TOOL-024 rather than the 0.1.0 release chain, gave `tinynes.bin` of 4,635,116 bytes, SHA-256 `2a52b436fb8403f02a4106d21c63dc68fa59645ff49c2ab737b8d462c428693f`, with no hold violation, 84.69 MHz on `bus_clk` and 93.24 MHz on `pix_clk` against 75 and 74.25, and the pixel clock on SPINE16 and SPINE25. `tools/deploy_tinytang.sh` put both on the card and tangloaded the core, with TinyTang firmware `e674376-dirty.d7be480`, and the operator reported every control of the 8BitDo working in a game. `README.md` documents the frame, the register and the player's use of it. The core-syntax audit was run: `.ai/core.md` and `.ai/core-syntax.md` were re-read, `.ai/core.md` was confirmed unchanged, the complete `.ai/` diff was inspected and holds this entry, dated revisions to PROT-010 and EMU-005 with PROT-010's fast-lookup line and one new routing row, the six YAML blocks parse, entries 1 to 56 were not rewritten, and this entry was validated as number 57 of 100 with six canonical sections in order, a one-sentence Purpose, prose in Outcome and Next Steps, only eligible paths in Files Modified and allowed Status values.

#### Next Steps:

Nothing in this core is left from the cycle. The card now holds this image and player in place of the 0.1.0 release artifacts, which remain reproducible from entry 55's chain and staged under `build/release_0.1.0/`; whether the next release carries the 0x09 receiver is the operator's call, and a release build of it would need its own seed check on the release chain. TinyGBC is the next core that skips the frame.

#### Files Modified:

- README.md
- firmware/apps/nes_bench/main.cpp
- firmware/include/tinynes.h
- fpga/ae350_soc/ae350_soc.sv
- fpga/ae350_soc/desk_link.sv
- fpga/ae350_soc/exts_uart.sv
- tests/desk_link_tb.sv

#### Status:

- Build: PASS
- Deployment: PASS
- User Test: PASS

---

## 58 COMMIT Unreleased 2026-11-21T11:59:23-07:00

#### Coming From:

Unreleased d84d43c

#### Purpose:

Send Wii controller 1's full report up the link so TinyTang can drive TinyDesk over a running game with the wired Classic as it does with the 8BitDo Bluetooth pad.

#### Outcome:

The operator found that over a running game the wired Classic did not drive TinyDesk the way the 8BitDo does, because TinyTang reads a Classic only on the desktop core's I2C bus, which this core replaces, and so saw only the 0x03 pad word, whose d-pad moved its old pad-word pointer, with no sticks and none of its keys. This core already reads the whole format-3 report, so it now sends it. In `fpga/ae350_soc/wii_pads.sv` each bus master keeps the last report's four stick bytes as `axes` beside the format-1 packing its registers keep, and the module gives `desk_link` controller 0's report as `pad0_report`, format-3 bytes 0 to 3 and 6 and 7, with `pad0_valid`, which is set only once the controller has reported since it was last found, by a change in its read count rather than a nonzero one since that count wraps, so a report from before an unplug is never offered. `desk_link.sv` sends it as response 0x21, six bytes, at every 20 ms report tick while it is valid, in link mode only, after the ID and the pad report and before text; its byte selection was restructured by frame kind, with the length now computed from the last byte for every kind, and `ae350_soc.sv` wires the two. The TinyTang half is that repository's entry 67, which reads 0x21 as the Classic on its own bus and takes only LB from the 0x03 word meanwhile. `tests/desk_link_tb.sv` gained a section checking the report's bytes, one per tick, a change, none without a controller and none in loader mode, beside the joypad report, with `next_frame` skipping 0x21 frames unless wanted and a take-any mode for draining, and passes with ten PASS lines; `tests/wii_pads_tb.sv` now checks `pad0_report` against the model's format-3 bytes and `pad0_valid` across an unplug and a replug, and passes. Of eight mutations, five were caught at once, all three in `wii_pads.sv` and two of five in `desk_link.sv`; two of the misses were two redundant validity checks covering for each other, so the second, at the moment of sending, was removed, after which sending without a valid report is caught; the last, not clearing a pending report when link mode ends, is equivalent, because leaving link mode is a mode write that waits for the link to fall idle. The whole-SoC testbench gave its baseline of eleven PASS lines in mode 0 and one in mode 1. A first bitstream build was stopped because it had started before that removal, and the rebuild at the default seed 6 with apicula `495661a` and nextpnr `16237b0f` gave `tinynes.bin` of 4,777,964 bytes, SHA-256 `856ffce19a89627da93c15f60ede83dff0bb9d697c09fc01630c23bd4bb29406`, with no hold violation, 84.96 MHz on `bus_clk` and 83.68 MHz on `pix_clk` against 75 and 74.25, and the pixel clock on SPINE16 and SPINE25. The player is unchanged from entry 57 and was redeployed byte for byte at `6d8e8e54af1f9d92dde73e513be49e7370f342de31a9e9d85aa8955c2955122d`. `tools/deploy_tinytang.sh` put both on the card and tangloaded the core with TinyTang firmware `606b98c-dirty.1f2522c`; the operator asked for this handoff before testing, so the wired Classic over a running game has not been tried. `README.md` documents the frame. The core-syntax audit was run: `.ai/core.md` and `.ai/core-syntax.md` were re-read, `.ai/core.md` was confirmed unchanged, the complete `.ai/` diff was inspected and holds this entry and dated revisions to PROT-010 and WII-001 with PROT-010's fast-lookup line, the six YAML blocks parse, entries 1 to 57 were not rewritten, and this entry was validated as number 58 of 100 with six canonical sections in order, a one-sentence Purpose, prose in Outcome and Next Steps, only eligible paths in Files Modified and allowed Status values.

#### Next Steps:

The card already holds this core, so the next step is the operator's test recorded in TinyTang's entry 67: over a running game, TinyDesk driven by the wired Classic with the 8BitDo's map, the d-pad as arrows without the old pointer, a Home tap swapping back, the HOME chords still the game's, and play unchanged. Entry 57's release note stands: the card carries this image in place of the 0.1.0 artifacts, which remain reproducible from entry 55's chain.

#### Files Modified:

- README.md
- fpga/ae350_soc/ae350_soc.sv
- fpga/ae350_soc/desk_link.sv
- fpga/ae350_soc/wii_pads.sv
- tests/desk_link_tb.sv
- tests/wii_pads_tb.sv

#### Status:

- Build: PASS
- Deployment: PASS
- User Test: NOT RUN

---

## 59 COMMIT Unreleased 2026-11-22T10:29:23-07:00

#### Coming From:

Unreleased 94b3e83

#### Purpose:

Make the README's opening describe TinyNES as it is now, integrated and shipping, rather than as a planned emulator, at the operator's request during a documentation pass across the TinyTang ecosystem.

#### Outcome:

The opening said the emulator was planned and that FPGA logic will handle board I/O, both written before the player existed. It now says the emulator runs on the AE350 and the fabric handles the board's I/O, the SDRAM, HDMI video, I2S audio, the Wii Classic Controller buses and the TinyDesk layer, that TinyNES is played from TinyTang's TinyNES window and ships on TinyTang's release card from v0.2.0, as that repository's `docs/releases/v0.2.0.md` records, and that the project began with libretro Nestopia and dropped it as the slower core on the A25, as the operator asked it to say. The repository's GitHub description was changed the same day from "Nestopia libretro core ported to the AE350" to name FCEUmm and the Nestopia start. Nothing else in the README was changed: its technical sections already describe the 0x09 and 0x21 frames of entries 57 and 58. Nothing was built or deployed. The core-syntax audit was run: `.ai/core.md` and `.ai/core-syntax.md` were re-read, `.ai/core.md` was confirmed unchanged, the complete `.ai/` diff was inspected and holds only this entry, and this entry was validated as number 59 of 100 with six canonical sections in order, a one-sentence Purpose, prose in Outcome and Next Steps, only eligible paths in Files Modified and allowed Status values.

#### Next Steps:

Entry 58's next steps stand.

#### Files Modified:

- README.md

#### Status:

- Build: N/A
- Deployment: N/A
- User Test: N/A

---

## 60 COMMIT Unreleased 2026-11-30T17:15:36-07:00

#### Coming From:

Unreleased f0f8501

#### Purpose:

Repoint this project's toolchain references from `/home/vash`, which no longer holds them, into the shared `Tang-Build/toolchain` tree the sibling projects now use.

#### Outcome:

TinyNES builds again now that the toolchains it names live in the synced tree, which was demonstrated rather than assumed: `firmware/boot` builds from a stripped environment (`env -i`, nothing inherited) after the change, where before it failed on a missing `riscv-none-elf-gcc`. The cross compiler default moved from `$(HOME)/tools/xpack-riscv-none-elf-gcc-15.2.0-1/bin` to `$(TANG_TOOLS)/xpack-riscv-none-elf-gcc-15.2.0-1/bin` in both `firmware/boot/Makefile` and `firmware/rt/rt.mk`, with `TANG_TOOLS ?= $(abspath $(ROOT)/../Tang-Build/toolchain)` so a moved checkout still resolves. Four scripts — `tools/build_ae350_soc.sh`, `tools/build_ae350_uart.sh`, `tools/deploy_tinytang.sh` and `tools/gowin_hdmi_timing.sh` — gained one preamble that derives `tang_tools` from the repository root through `git rev-parse --show-toplevel`, defines `OSS_CAD_SUITE`, `NEXTPNR_HIMBAECHEL`, `GOWINHOME` and `PYDEPS` from it with each variable keeping its own override, and replaces every `$HOME` default with the variable; all four parse and each was proved by tracing a real invocation to the resolved paths. Two faults of this cycle's own making were found and fixed before committing, both silent rather than loud: the first version of the preamble was skipped for files whose defaults were written `${VAR:-…}`, because the test looked for `$VAR` and `$` there is followed by `{`, so the variables would have been empty; and a stray `export` of two unset toolchain variables was emitted into scripts that never used them. `.ai/core.md` was not changed. The core-syntax audit re-read `.ai/core.md` and `.ai/core-syntax.md`, inspected the complete `.ai/` diff, confirmed `.ai/core.md` unchanged and that no settled log entry was altered, checked this entry's six sections and their canonical order, prose in Outcome and Next Steps, allowed Status values, and that the active log holds 60 of the 100 entries the ring buffer allows.

#### Next Steps:

No reference to `/home/vash` remains in this repository's scripts, makefiles or Python tools. The engineering work this log carries is otherwise unchanged: the open-flow AE350 system, the HDMI transmitter and the clock findings all stand as recorded, and the next cycle continues from wherever entry 59 left the desktop core.

#### Files Modified:

- firmware/boot/Makefile
- firmware/rt/rt.mk
- tools/build_ae350_soc.sh
- tools/build_ae350_uart.sh
- tools/deploy_tinytang.sh
- tools/gowin_hdmi_timing.sh

#### Status:

- Build: PASS
- Deployment: N/A
- User Test: N/A

---

## 61 COMMIT Unreleased 2026-11-30T17:21:45-07:00

#### Coming From:

Unreleased 531c819

#### Purpose:

Correct a silent path fault in entry 60's preamble, which left `XPK_BIN` undefined in `tools/deploy_tinytang.sh`.

#### Outcome:

`tools/deploy_tinytang.sh` used `XPK_BIN` for its cross prefix — `$XPK_BIN/bin/riscv-none-elf-strip` — but entry 60's preamble defined that variable only in files where it was already written that way, which this one was not, so after entry 60 the prefix would have resolved to `/bin/riscv-none-elf-strip` and failed at the point of stripping rather than at a missing toolchain. The preamble now defines `XPK_BIN` from `tang_tools` and exports it, the script parses, and the resolved binary was confirmed present by evaluating the preamble at the script's real depth with nothing inherited. The same fault was found and fixed in TinyPhosphor's `tools/open/ae350_player.sh` in the same pass, where it is recorded in that repository's own entry. Nothing else in this repository was affected: no other file here uses either derived variable, and the remaining scripts' `$HOME` defaults name variables the preamble does define. `.ai/core.md` was not changed. The core-syntax audit re-read `.ai/core.md` and `.ai/core-syntax.md`, inspected the complete `.ai/` diff, confirmed `.ai/core.md` unchanged and that no settled log entry was altered, checked this entry's six sections and their canonical order, prose in Outcome and Next Steps, allowed Status values, and that the active log holds 61 of the 100 entries the ring buffer allows.

#### Next Steps:

No reference to `/home/vash` remains in this repository's build files and every preamble it now carries defines each variable its scripts use. The engineering work this log carries is unchanged, and the next cycle continues from wherever entry 59 left the desktop core. Entry 60's claim that `firmware/boot` builds from a stripped environment stands and was re-tested.

#### Files Modified:

- tools/deploy_tinytang.sh

#### Status:

- Build: PASS
- Deployment: N/A
- User Test: N/A

---

## 62 COMMIT Unreleased 2026-12-26T19:57:59-07:00

#### Coming From:

Unreleased ec0545b

#### Purpose:

Let the host map any button of the controller but HOME to an NES button, as the user wanted L for the NES's A.

#### Outcome:

`PAD_BIT` in `firmware/apps/nes_bench/main.cpp`, which the host's button settings index, had eight buttons, and A, X, L, R, ZL and ZR are now added at its end, so settings made for the eight keep their meaning; entry 16's reason for leaving them out, that they had not been identified on this board, ended with WII-003. HOME stays out for the chords, and an L or R that is mapped presses its NES button as well when it is held with HOME. The D-pad used to steer whatever it was mapped to and now does only what it is mapped to, while the left stick always steers; the defaults play as before. The new `tests/test_pad.sh` compiles `main.cpp`'s own `read_pad` on the PC and passed its 7 checks, which put every button on every NES button for both players and a Bluetooth pad's twelve over the link. `make -C firmware/apps/nes_bench PLAY=1` built the player, stripped as `tinynes-play.elf` 9a591aece0abdaf3f705985768ee65dd03a420040094588c0bdbbda913a43fc2; the FPGA core was neither built nor changed. It was installed on EspressoTang's card as `tinynes.play` 7f02ce4f9fa2d4c7bb5839a7f1799bf585658ea6ef43dd0746b458feb4d522b3, whose log 52 has the menu that sends the mapping, and the user played with it and reported that everything works. It was not installed on or tried with TinyTang, whose card has its own copy of the player and whose Input tab offers the first eight buttons. EMU-005 was revised. The core-syntax audit re-read `.ai/core.md` and `.ai/core-syntax.md`, inspected the complete `.ai/` diff, confirmed `.ai/core.md` unchanged and no settled log entry altered, and checked this entry's six sections, their order, its prose, the Status values and the log's 62 of 100 entries.

#### Next Steps:

No work remains for EspressoTang; TinyTang's Input tab could offer the six new buttons by adding their names at the end of its list, once this player is deployed there with `tools/deploy_tinytang.sh`.

#### Files Modified:

- README.md
- firmware/apps/nes_bench/main.cpp
- tests/pad_host.cpp
- tests/test_pad.sh

#### Status:

- Build: PASS
- Deployment: PASS
- User Test: PASS

---

## 63 COMMIT Unreleased 2026-12-26T22:01:09-07:00

#### Coming From:

Unreleased 3a4982b

#### Purpose:

Play the sound on a speaker at the dock's own amplifier as well, and on a Pmod I2S2 in PMOD0, the socket the user wants it in.

#### Outcome:

`i2s_out`'s clocks and data now go to the dock's MAX98357A too (Y17, AB17, AA16), as TinyPhosphor proved, and its enable (Y14) is high only while playback is on, from the unit's new `playing` output. The Pmod I2S2 moved from PMOD1 to PMOD0 (V18, G21, F18, C22), and at the user's direction the pad buses 1 to 3 lost their pins there and read as absent, so a second player needs a Bluetooth pad; controller 1 on USB-A is unchanged and PMOD1 is free. A sweep with the I2S2 still on PMOD1 was stopped for that change, and one before it had not begun, because the shared nextpnr looks for `libpython3.11` in `/home/vash/oss-cad-suite/lib`, which is gone; a wrapper outside this repository that sets `LD_LIBRARY_PATH` to the suite in Tang-Build served, and the build script fails without one. `tests/i2s_out_tb.sv` with checks of `playing`, and `tests/ae350_soc_tb.sv` with one of the speaker's pins, passed; the latter needs Icarus Verilog 12, as the suite's version 14 refuses names used before they are declared, in the previous commit too. Of 8 seeds 6 met timing, and seed 8, 85.31 MHz on the bus and 87.63 on the pixel clock, passed the build script's gates and is its default now; `ae350_soc.fs` is ddf7545fab14473b001c262b626757df35a2da56f399d076dda7d42f936434f5 from both the sweep and the script. It is on EspressoTang's card as `tinynes.core` bc95da32d69381e81c46548cca35734b2745b36456068973b3947a3277b40ad8, and the user played with it and reported that HDMI, the speaker and the I2S2 all work. It was not tried with TinyTang, whose layouts have the I2S2 in PMOD1. BRD-015 was added, and PMOD-007, PMOD-008 and EMU-005 were revised. The core-syntax audit re-read `.ai/core.md` and `.ai/core-syntax.md`, inspected the complete `.ai/` diff, confirmed `.ai/core.md` unchanged and no settled log entry altered, and checked this entry's six sections, their order, its prose, the Status values and the log's 63 of 100 entries.

#### Next Steps:

Before this core goes to TinyTang, its documentation and `/tang.ini` layouts need the I2S2's new socket. The shared nextpnr should be linked against the suite where it is now. A level for the speaker alone is open, if the user finds it too loud beside the other outputs.

#### Files Modified:

- README.md
- firmware/include/tinynes.h
- fpga/ae350_soc/ae350_soc.cst
- fpga/ae350_soc/ae350_soc.sv
- fpga/ae350_soc/i2s_out.sv
- tests/ae350_soc_tb.sv
- tests/i2s_out_tb.sv
- tools/build_ae350_soc.sh

#### Status:

- Build: PASS
- Deployment: PASS
- User Test: PASS

---

## 64 COMMIT Unreleased 2026-12-27T08:10:13-07:00

#### Coming From:

Unreleased 96f2c62

#### Purpose:

Tell the player on the screen that a state was saved or loaded, as the user asked.

#### Outcome:

The player writes "State Saved" after HOME and L and "State Loaded" after HOME and R in the picture's bottom left corner for 60 frames, white with a black outline in the desk layer's font, and writes nothing if the save or load failed or there is no state. The new `firmware/apps/nes_bench/notice.h` draws it on the finished frame before it is shown, only in the `PLAY=1` build, and `tools/gen_notice_font.py` makes its font from `fpga/ae350_soc/desk_font.hex` during the build. "State Saved" means that the player has the state in its slot; the host puts it on the card later. The side bars cannot have text without a change to the FPGA core, which was neither built nor changed. The new `tests/test_notice.sh` passed its 7 checks, which compare every pixel of a frame, count the frames and put one notice in place of another; `tests/test_pad.sh` and `tests/test_volume.sh` passed, the `DIAG=1` build compiles, and the PC benchmark on AccuracyCoin gave the same 32 checksums as the commit before. That commit's player built again was the one on EspressoTang's card, bit for bit. The new one, stripped as `tinynes-play.elf` 3585903ef4031fc822f9f3a77a1b2418ddd6904d1ed7ca34cd2c772008ae083f, is there as `tinynes.play` 785e6f9963137f4e884d2e220c9562bfeb79a4532629e9f5371b231d4bfd182a, with the one before beside it as `tinynes-old.play`. An HDMI capture showed a game resumed from its state but missed the notice, as the capture device had to be opened again after the signal was gone; the user then played and reported that both notices show up. It was not installed on or tried with TinyTang. EMU-009 was revised. The core-syntax audit re-read `.ai/core.md` and `.ai/core-syntax.md`, inspected the complete `.ai/` diff, confirmed `.ai/core.md` unchanged and no settled log entry altered, and checked this entry's six sections, their order, its prose, the Status values and the log's 64 of 100 entries.

#### Next Steps:

No work remains for the notices; TinyTang gets them once this player is deployed there with `tools/deploy_tinytang.sh`, which sends the FPGA core as well, so entry 63's note on the I2S2's socket has to be settled first.

#### Files Modified:

- README.md
- firmware/apps/nes_bench/Makefile
- firmware/apps/nes_bench/main.cpp
- firmware/apps/nes_bench/notice.h
- tests/notice_host.cpp
- tests/test_notice.sh
- tools/gen_notice_font.py

#### Status:

- Build: PASS
- Deployment: PASS
- User Test: PASS

---
