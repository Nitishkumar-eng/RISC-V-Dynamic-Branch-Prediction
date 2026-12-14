.PHONY: all test synth clean
all: test synth

test:
	mkdir -p build
	iverilog -g2012 -Wall -s predictor_tb -o build/unit rtl/predictor.sv tb/predictor_tb.sv
	vvp build/unit
	iverilog -g2012 -Wall -s tb -Ptb.DYNAMIC=2 -o build/hybrid rtl/*.sv tb/tb.sv
	iverilog -g2012 -Wall -s tb -o build/dynamic rtl/*.sv tb/tb.sv
	iverilog -g2012 -Wall -s tb -Ptb.DYNAMIC=0 -o build/static rtl/*.sv tb/tb.sv
	python3 tb/check.py
	python3 tb/workloads.py
	python3 tb/plot.py

YOSYS ?= yosys
synth:
	mkdir -p build
	$(YOSYS) -q -l build/synth.log -p 'read_verilog -sv rtl/*.sv; synth_xilinx -family xc7 -top core -noiopad; check -assert; stat -tech xilinx; write_json build/core.json'

clean:
	rm -rf build

.PHONY: edge edge-check
edge:
	mkdir -p build
	python3 edge/sim/generate.py
	iverilog -g2012 -s system_tb -o build/system rtl/*.sv edge/ip/*.sv edge/*.sv edge/sim/system_tb.sv
	vvp build/system >build/system.log || { cat build/system.log; exit 1; }
	cat build/system.log
	grep -q '^PASS Edge SoC' build/system.log
	python3 edge/sim/wave.py
	iverilog -g2012 -s errors_tb -o build/errors rtl/*.sv edge/ip/*.sv edge/*.sv edge/sim/errors_tb.sv
	vvp build/errors

edge-check:
	mkdir -p build
	$(YOSYS) -ql build/edge-check.log -p 'read_verilog -sv rtl/*.sv edge/ip/*.sv edge/*.sv; hierarchy -check -top edge_soc; proc; opt; check -assert; stat'

.PHONY: benchmark-area edge-synth
benchmark-area: synth
	for mode in 0 1; do \
		$(YOSYS) -ql build/mode-$$mode.log -p "read_verilog -sv rtl/*.sv; chparam -set DYNAMIC $$mode core; synth_xilinx -family xc7 -top core -noiopad; check -assert; stat -tech xilinx" || exit 1; \
	done

edge-synth:
	mkdir -p build
	$(YOSYS) -ql build/edge-synth.log -p 'read_verilog -sv rtl/*.sv edge/ip/*.sv edge/*.sv; synth_xilinx -family xc7 -top edge_soc -noiopad; check -assert; stat -tech xilinx; write_json build/edge.json'

.PHONY: trained
trained: edge
	python3 edge/trained/export.py
	iverilog -g2012 -s demo_tb -o build/demo rtl/*.sv edge/ip/*.sv edge/*.sv edge/trained/*.sv
	vvp build/demo >build/iris.log || { cat build/iris.log; exit 1; }
	tail -3 build/iris.log

.PHONY: demo-synth
demo-synth: trained
	$(YOSYS) -ql build/demo-synth.log -p 'read_verilog -sv rtl/*.sv edge/ip/*.sv edge/*.sv edge/trained/board.sv; synth_xilinx -family xc7 -top edge_demo -noiopad; check -assert; stat -tech xilinx; write_json build/demo.json'

.PHONY: cache-test cache-edge cache-synth cache-uvm
cache-test:
	python3 cache/tb/matrix.py

cache-edge:
	mkdir -p build/cache
	python3 cache/tb/integrate.py
	iverilog -g2012 -DEDGE_L1 -Icache/tb -s system_tb -o build/cache/edge rtl/*.sv edge/ip/*.sv edge/*.sv cache/rtl/*.sv cache/tb/ram.sv edge/sim/system_tb.sv
	vvp build/cache/edge > build/cache/edge.log || { cat build/cache/edge.log; exit 1; }
	grep '^PASS L1' build/cache/edge.log
	grep '^PASS Edge SoC' build/cache/edge.log
	yosys -ql build/cache/edge-check.log -p 'read_verilog -sv -DEDGE_L1 rtl/*.sv edge/ip/*.sv edge/*.sv cache/rtl/*.sv; hierarchy -check -top edge_soc; proc; opt; check -assert; stat'

cache-synth:
	bash cache/physical/map.sh

cache-uvm:
	bash cache/tb/uvm.sh

.PHONY: cache-place
cache-place: cache-synth
	bash cache/physical/place.sh
