# Trained INT8 classifier on the Edge AI SoC

[Training code](train.py) · [Frozen integer model](iris.json) · [Firmware export](export.py) · [Simulation results](results.txt) · [XC7 synthesis](xc7.txt)

The classifier uses the four measurements of the [Iris dataset](https://archive.ics.uci.edu/dataset/53/iris) from scikit-learn. The stratified split uses seed 42, 120 training rows and 30 held-out rows. Only training samples determine the standardization parameters. A four-unit ReLU hidden layer feeds three logits. A zero-padded fourth output maps the classifier onto the existing four-lane tile. Argmax considers only the first three signed bytes.

Run `make trained` from the repository root. The exported integer model includes test indices, standardized INT8 inputs, labels, weights and bias words. No fitting occurs in CI. To recreate it, install NumPy 2.3.5 and scikit-learn 1.8.0 in an isolated Python environment and run `python3 edge/trained/train.py`. Training uses L-BFGS and seed 17. Numerical libraries can affect the fitted weights.

## Quantization and checks

The input scale is 16 codes per standard deviation. Each layer uses the largest power-of-two weight scale that fits its maximum magnitude into 127. Biases use the product of input and weight scales. The tile shifts rounded magnitudes with ties away from zero and saturates signed bytes. The hidden scale is 8 and logit scale is 4. Reported logits are integer scores, not probabilities.

On this one holdout split, both float and quantized models classified 30/30 correctly. The RTL matched the independent Python integer scores on all 30 samples after DMA upload, two-layer inference, scratch RAM and GPIO. The firmware consumes quantized features. Labels and expected scores are used only by the external checker. This small dataset does not measure generalization to other tasks.

## FPGA bring-up

`make demo-synth` synthesizes edge_demo with its instruction ROM and checker for Xilinx 7-series logic. It uses an external clock, synchronous active-high reset and outputs pass, fail, halted, received and correct. A successful run ends with halted and pass high, fail low and both counters at 30. Pass indicates bit-exact output. Correct counts classification hits separately.

To build for a specific board, generate the three hex files with `make trained`. Run Vivado from the repository root with `vivado -mode batch -source edge/trained/build.tcl -tclargs PART BOARD.xdc`. The constraints must map the actual device clock, synchronized reset, all outputs and I/O standards. The script exports timing and utilization, and rejects failing timing before writing a bitstream. No board-specific bitstream or hardware validation is claimed.
