# ![RISC-V processor with dynamic branch prediction and differential verification · 59,471 instructions per variant](docs/overview.svg)

[![CI status](https://github.com/Nitishkumar-eng/RISC-V-Dynamic-Branch-Prediction/actions/workflows/verify.yml/badge.svg?branch=main)](https://github.com/Nitishkumar-eng/RISC-V-Dynamic-Branch-Prediction/actions/workflows/verify.yml) [![MIT](https://img.shields.io/badge/license-MIT-087f70)](LICENSE)

**[Compare the predictors against the same instruction stream](docs/results.md)**  
[Pipeline](#pipeline-behavior) · [Run locally](#run-locally) · [Engineering portfolio](https://github.com/Nitishkumar-eng)

A three-stage SystemVerilog core executes RV32I integer programs. The same binary runs on three RTL configurations and an independent Unicorn RV32 emulator. The checker compares each retired instruction and measures the cost of incorrect predictions.

**[Edge AI SoC](edge/README.md)** integrates this core, Pravaha DMA, AXI4-Lite to APB4 peripherals and a two-layer INT8 network. [System waveform](edge/inference.svg) · [Simulation output](edge/output.txt)

**[Configurable L1 data cache](cache/)** adds a private AXI4 RAM window to the Edge AI SoC. All 48 capacity, associativity and write-policy configurations passed the Python reference comparison. [Standalone cache repository](https://github.com/Nitishkumar-eng/RISC-V-L1-Cache-Controller-AXI4) · [Dirty eviction waveform](cache/reports/dirty.svg) · [UVM and placement CI](https://github.com/Nitishkumar-eng/RISC-V-Dynamic-Branch-Prediction/actions/runs/49240068508)

![Pipeline, prediction feedback and reference model](docs/architecture.svg)

[Core RTL](rtl/core.sv) · [Tournament predictor](rtl/tournament.sv) · [Bimodal table](rtl/predictor.sv) · [Differential checker](tb/check.py) · [All results](docs/results.md) · [XC7 mapping](docs/xc7.txt)

[Edge AI SoC](edge/) · [Workload results](docs/workloads.md) · [Trained model](edge/trained/) · [Releases](https://github.com/Nitishkumar-eng/RISC-V-Dynamic-Branch-Prediction/releases)

| Verification | Details |
|---|---|
| [Run locally](#run-locally) | `make test` after setup |
| Regression | 59,471 instructions per predictor across 20 programs against Unicorn. |
| Scope | The three-stage core runs a bare-metal RV32I subset. The SoC demo uses RTL simulation and FPGA synthesis. |

## Trained inference and application workloads

[INT8 Iris demo](edge/trained/README.md) · [Application benchmarks](docs/workloads.md) · [Assembly sources](workloads)

The [self-test top](edge/trained/board.sv) runs firmware that uploads a quantized classifier and processes 30 held-out samples. The simulation compares packed GPIO scores against an integer model. The testbench reports 30/30 exact vectors and 30/30 correct classifications on this split.

CRC-32, a moving-average filter and insertion sort add 53,304 instructions and 15,696 conditional branches per mode. Final memory contents are checked against Python in addition to per-instruction differential comparison. The hybrid predictor uses 58,509 cycles versus 59,563 for bimodal and 75,045 for static prediction. The filter saves 1,002 cycles versus bimodal. Sorting costs two extra cycles. The three application kernels are reported separately to keep the original benchmark comparable.

## What the predictor changes

All three configurations predict the direct JAL target and use fall-through for JALR. The comparison changes only conditional branch prediction. Each of the 17 programs starts from reset and executes the same binary in all three configurations.

| DYNAMIC | Direction predictor | Misses / 1,046 | Accuracy | Cycles | XC7 logic cells |
|---|---|---:|---:|---:|---:|
| 0 | Always not taken | 640 | 38.81% | 7,500 | [2,174](docs/static.txt) |
| 1 | Original bimodal | 509 | 51.34% | 7,238 | [2,342](docs/bimodal.txt) |
| 2 | Tournament (default) | 339 | 67.59% | 6,898 | [3,280](docs/xc7.txt) |

Relative to bimodal, the tournament design cuts misses by **33.4%** and simulated cycles by **4.70%**, at **40.1% more estimated logic cells** for the core. The new design has 776 predictor state bits versus 128. This compares complete designs with different storage budgets. Cycle counts include two fill cycles and the terminal stop per program. Clock frequency was not measured.

The improvement is concentrated in [aliasing](programs/alias.S) (82 → 7 misses) and [alternation](programs/alternating.S) (102 → 7). The [sum loop](programs/loop.S) still misses twice. Across eight random seeds, the net miss count is unchanged. See [all program results](docs/results.md).

## Pipeline behavior

- **Fetch** reads a 64-entry bimodal table indexed by PC[7:2] and a 256-entry gshare table indexed by PC[9:2] XOR the last eight retired conditional outcomes. A 64-entry PC-indexed chooser selects the vote. All counters start at 01, favoring fall-through and bimodal. Fetch sees the old state during a simultaneous update.
- **Prediction metadata** carries both votes and the original gshare index through the pipeline. At retirement, both direction counters train and history shifts once. Only disagreements train the chooser toward the correct vote. Wrong-path instructions never train.
- **Decode** reads both operands and bypasses a matching nonzero destination from execute, including load results. Register x0 stays zero.
- **Execute** resolves the next PC and updates the table only for retiring conditional branches. An incorrect next PC invalidates both younger instructions. The two empty retirement slots are included in the reported cycles.

## Simulation waveforms

These cycle views sample the VCD just before rising edges. PC, XPC, destination and byte mask are hexadecimal. A dash marks an invalid execute slot. Interpret XGUESS and TAKEN when BRANCH is high.

![Branch training and recovery](docs/loop.svg)

Cycle 7 resolves the first taken branch at address 0x10. Cycles 8 and 9 are bubbles. At cycles 12 and 15 the trained predictor fetches the correct path.

![Forwarding and wrong-path store suppression](docs/hazards.svg)

In the [hazard program](programs/hazards.S), cycle 13 stores one byte. The BEQ at cycle 14 squashes a store and an illegal instruction. The JALR at cycle 20 consumes a forwarded link register, clears address bit zero and redirects without allowing the younger store to commit.

## Run locally

On Ubuntu with Python 3.12, GNU Make and a virtual environment available, run from the repository root.

```sh
sudo apt-get install iverilog yosys binutils-riscv64-unknown-elf python3-venv make
python3 -m venv .venv
. .venv/bin/activate
python -m pip install -r requirements.txt
make test
make benchmark-area
make trained edge-check edge-synth demo-synth
gtkwave build/loop-hybrid.vcd  # optional, requires GTKWave
```

The CI artifact contains generated assembly, ELF images, traces, VCD files, cycle diagrams, the results table, synthesis log and JSON netlist. Regenerate the checked-in plots and results with `make test` followed by `cp build/{loop.svg,hazards.svg,results.md} docs/` in Bash.

## Verification scope

The regression compares **6,167 retired instructions per configuration**. Four directed programs cover branches, dependencies, control transfers and lane accesses. Eight reproducible seeds mix signed and unsigned arithmetic, shifts, branches and memory operations. Five terminal tests check unsupported encoding, ECALL and misaligned load, store and jump handling. The [predictor testbench](tb/predictor_tb.sv) checks every bimodal entry, both saturation limits, aliasing and reset.

The checker single-steps Unicorn from PC zero and compares instruction, current and next PC, destination and value, plus memory event address, byte lanes and stored bytes. It models predictor updates with fetch timing and checks cycle counts including two fill cycles and the final stop cycle. The terminating instruction is checked separately and excluded from retirement. Test branches avoid a +4 offset so direction is observable from the next PC.

## Integration and limits

Use a synchronous active-high reset. Instruction and data reads are combinational. Stores commit on the rising edge with little-endian byte enables. The testbench places 16 KiB of code at zero and 4 KiB of RAM at 0x10000. Standalone tests use STALLABLE=0. Set STALLABLE=1 for a blocking data interface. Hold mem_ready low to freeze the pipeline. Use mem_req, mem_write and request_mask to start a transfer. The load and wmask outputs indicate retirement only.

The core implements RV32I arithmetic, logical, control-flow, load/store and FENCE operations. ECALL, EBREAK, illegal instructions and misalignment raise a terminal fault until reset. There is no privileged trap handler, CSR file, interrupt controller or M/C extension. The tests do not establish ISA certification.

The mapping reports use Yosys 0.52 targeting Xilinx 7-series primitives without I/O pads or external memories. All three modes use the same local flow. Mapping varies by tool version. Placement, routing, timing closure and board operation remain unverified.
