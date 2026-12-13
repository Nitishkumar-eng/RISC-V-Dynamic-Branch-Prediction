.PHONY: all test synth clean
all: test synth

test:
	mkdir -p build
	iverilog -g2012 -Wall -s predictor_tb -o build/unit rtl/predictor.sv tb/predictor_tb.sv
	vvp build/unit
	iverilog -g2012 -Wall -s tb -o build/dynamic rtl/*.sv tb/tb.sv
	iverilog -g2012 -Wall -s tb -Ptb.DYNAMIC=0 -o build/static rtl/*.sv tb/tb.sv
	python3 tb/check.py
	python3 tb/plot.py

YOSYS ?= yosys
synth:
	mkdir -p build
	$(YOSYS) -q -l build/synth.log -p 'read_verilog -sv rtl/*.sv; synth_xilinx -family xc7 -top core -noiopad; check -assert; stat -tech xilinx; write_json build/core.json'

clean:
	rm -rf build
