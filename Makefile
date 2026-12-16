SHELL := /bin/bash
.PHONY: all quick env orig route unit sim lint synth plots manifest zip clean model
all: ; bash scripts/run_all.sh
quick: ; bash scripts/run_all.sh quick
env: ; bash scripts/inspect_environment.sh
model: ; python3 scripts/model_route_audit.py | tee logs/model_route_audit.log     # Python PORT audit (not RTL execution)
lint: ; verilator --lint-only -Wall -I rtl/common --top-module muqarnas_noc16 rtl/common/mq_fifo.sv rtl/common/mq_rr_arb.sv rtl/router/mq_switch.sv rtl/router/mq_tile.sv rtl/endpoint/mq_pe_endpoint.sv rtl/top/muqarnas_noc16.sv
synth: ; yosys -l synthesis/yosys.log synthesis/synth_generic.ys
plots: ; python3 scripts/summarize_metrics.py && python3 scripts/plot_results.py
manifest: ; find . -type f ! -name MANIFEST.sha256 ! -path './build/*' ! -path './orig_*' | sort | xargs sha256sum > MANIFEST.sha256
clean: ; rm -rf build/* logs/*_sim.log logs/*_compile*.log
