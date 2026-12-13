# RISC-V processor with dynamic branch prediction and differential verification

A three-stage SystemVerilog core executes RV32I integer programs. The same binary runs on two RTL configurations and an independent Unicorn RV32 emulator. The checker compares each retired instruction and measures the cost of incorrect predictions.

![Pipeline, prediction feedback and reference model](docs/architecture.svg)

[Core RTL](rtl/core.sv) · [Predictor](rtl/predictor.sv) · [Differential checker](tb/check.py) · [All results](docs/results.md) · [XC7 mapping](docs/xc7.txt)

## What the predictor changes

Both configurations use direct JAL targets and predict fall-through for JALR. Only conditional branch direction differs. Each program starts with a fresh reset.

| Workload | Conditional branches | Dynamic misses | Always-not-taken misses | Dynamic cycles | Baseline cycles |
|---|---:|---:|---:|---:|---:|
| [Sum from 100 to 1](programs/loop.S) | 100 | 2 | 99 | 311 | 505 |
| [Alternating condition](programs/alternating.S) | 200 | 102 | 149 | 659 | 753 |
| [Aliasing stress](programs/alias.S) | 120 | 82 | 79 | 369 | 363 |
| **All 17 programs** | **1,046** | **509** | **640** | **7,238** | **7,500** |

The sum loop returns 5,050. Its backward branch misses on the first iteration and on exit. Across the full synthetic suite, dynamic direction accuracy was **51.3%** versus **38.8%** for the baseline. The measured cycle reduction was **3.49%**. These figures depend on the workload. Two opposite branches 256 bytes apart share a counter in the alias test and cost six extra cycles.

## Pipeline behavior

- **Fetch** uses PC bits 7 through 2 to index 64 two-bit saturating counters. Each starts at 01 (weakly not taken). The high bit selects the branch target. Simultaneous training and fetch of one entry reads its old value.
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
make synth
gtkwave build/loop-dynamic.vcd  # optional, requires GTKWave
```

The CI artifact contains generated assembly, ELF images, traces, VCD files, cycle diagrams, the results table, synthesis log and JSON netlist. Regenerate the checked-in plots and results with `make test` followed by `cp build/{loop.svg,hazards.svg,results.md} docs/` in Bash.

## Verification scope

The regression compares **6,167 retired instructions per configuration**. Four directed programs cover branches, dependencies, control transfers and lane accesses. Eight reproducible seeds mix signed and unsigned arithmetic, shifts, branches and memory operations. Five terminal tests check unsupported encoding, ECALL and misaligned load, store and jump handling. The [predictor testbench](tb/predictor_tb.sv) checks every entry, both saturation limits, aliasing and reset.

The checker single-steps Unicorn from PC zero and compares instruction, current and next PC, destination and value, plus memory event address, byte lanes and stored bytes. It models predictor updates with fetch timing and checks cycle counts including two fill cycles and the final stop cycle. The terminating instruction is checked separately and excluded from retirement. Test branches avoid a +4 offset so direction is observable from the next PC.

## Integration and limits

Use a synchronous active-high reset. Instruction and data reads are combinational. Stores commit on the rising edge with little-endian byte enables. The testbench places 16 KiB of code at zero and 4 KiB of RAM at 0x10000. There are no memory stalls or bus adapters.

The core implements RV32I arithmetic, logical, control-flow, load/store and FENCE operations. ECALL, EBREAK, illegal instructions and misalignment raise a terminal fault until reset. There is no privileged trap handler, CSR file, interrupt controller or M/C extension. The tests do not establish ISA certification.

Yosys 0.71 estimated **2,253 logic cells** for the dynamic core targeting Xilinx 7-series primitives without I/O pads or external memories. Mapping varies by version. Placement, routing, timing closure and board operation remain unverified.
