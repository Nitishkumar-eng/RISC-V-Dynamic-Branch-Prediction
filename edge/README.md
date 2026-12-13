# Edge AI SoC

[Run a trained Iris classifier](trained/README.md) or follow the two-model synthetic test below.

[System RTL](edge_soc.sv) · [DMA adapter](model_dma.sv) · [Firmware](firmware.S) · [Reference model](sim/generate.py) · [System test](sim/system_tb.sv) · [Captured output](output.txt)

The processor runs real RV32I firmware from an external combinational ROM. Firmware stages two different models in SRAM, starts Pravaha, polls completion and launches eight feature vectors per model. Each inference produces four signed byte scores. Firmware writes the packed scores to APB RAM, reads them back and publishes the result on GPIO. It also starts the timer and clears its pending interrupt before EBREAK.

```mermaid
flowchart TD
    ROM[Instruction ROM] --> CPU[RV32I tournament core]
    CPU -->|18 model words| SRAM[128 B staging RAM]
    CPU -->|Start| DMA[Pravaha channel 0]
    SRAM -->|AXI4 reads| DMA
    DMA -->|16 + 2 beat writes| NN[INT8 network]
    CPU -->|Packed features| NN
    NN -->|Scores and status| CPU
    CPU -->|Blocking AXI4-Lite| APB[APB4 bridge]
    APB --> RAM[Scratch RAM]
    APB --> GPIO[GPIO result]
    APB --> Timer[Timer IRQ]
```

## Reproduce

From the repository root with GNU Make, Python 3, Icarus Verilog, RISC-V bare-metal binutils and Yosys installed, run the following commands.

```sh
make edge
make edge-check
make edge-synth
gtkwave build/edge.vcd
```

The generator creates model literals and test inputs, assembles and links firmware at PC zero and emits the ROM image. Python independently computes signed matrix products, bias, rounded shifts, hidden ReLU and saturation. Only the testbench reads the expected score file. The DUT accepts instructions through the instruction port.

![First DMA load, inference and APB round trip](inference.svg)

The first transfer starts at cycle 71. CFG_VALID spans 16 then 2 accepted words. OUT_VALID marks the packed network result. READY matters only during a CPU request. Low READY during APB accesses freezes the pipeline while independent AW, W and AR acknowledgments prevent duplicate bus requests.

## Software interface

Use aligned 32-bit accesses for local control registers. Byte addresses are hexadecimal.

| Address | Function |
|---|---|
| 0001_0000–0001_007F | Model staging SRAM. Write the first 18 words before starting DMA. Writes during DMA set the sticky error bit. |
| 0002_0000–0002_0047 | DMA-only network configuration aperture. Each layer takes four packed weight columns, four signed 32-bit biases and one shift. |
| 0003_0000 | Write 1 to upload. Read bit 0 busy, bit 1 loaded, bit 2 processing, bit 3 result valid, bit 4 sticky bus error. |
| 0003_0004 | Write four packed signed features while loaded and idle. Lane zero is the low byte. |
| 0003_0008 | Read the last four scores while valid. The next launch or upload clears valid. |
| 4000_0000 / 4000_1000 / 4000_2000 | GPIO, timer and scratch RAM through the AXI4-Lite to APB4 subsystem. |

The adapter supports one Pravaha channel, fixed 72-byte uploads and aligned incrementing full-word bursts. The CPU polls status. IRQ is exposed at the top level. The implementation uses a single clock and shared reset. A bus error is sticky until reset. Recover from a partial model upload by resetting before retrying. The design has no general-purpose AXI crossbar, external DRAM controller or privileged interrupt handler.

## Evidence and limits

The main simulation checked **36 model words, 4 write bursts, 16 network results and 16 GPIO writes**. It observed 276 stalled cycles and reached the halt check at cycle 1,017. Each model includes zero and signed-limit inputs. The [error regression](sim/errors_tb.sv) checks an early inference, a read-only APB write, an unmapped access and reset recovery. The workloads use deterministic synthetic weights, so these tests establish arithmetic and integration behavior without claiming trained-model accuracy.

[Xilinx 7-series synthesis](xc7.txt) estimated 5,177 logic cells and four DSP48E1 blocks with Yosys 0.52. The estimate excludes ROM and I/O pads. No physical timing or board validation has been performed.

## Source snapshots

The [ip directory](ip) contains the RTL used by the regression. Pinning these versions keeps the build independent of permissions on the source repositories.

- [Pravaha DMA](https://github.com/Nitishkumar-eng/AXI4-Based-Multi-Channel-DMA-Controller/tree/c6efa974d3121f37a36ffef4c46b13a42e9c3adb/rtl)
- [AXI4-Lite to APB4 subsystem](https://github.com/Nitishkumar-eng/AXI4-Lite-to-APB4-SoC-Subsystem/tree/f7cc349c651097756fc77975a8981c9b9ab86b8e/rtl)
- [INT8 accelerator](https://github.com/Nitishkumar-eng/Energy-Efficient-INT8-Neural-Network-Accelerator/tree/72bcde1ca084405b75b69bcec7c1125811a56ef9/rtl)
