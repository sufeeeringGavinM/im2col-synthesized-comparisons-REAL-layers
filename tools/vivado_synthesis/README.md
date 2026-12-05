# Current Vivado synthesis preset

`synth_preset.tcl` and `prepare_run.py` are the exact shared preset v2/preparer used by accepted synthesis. They preserve the direct XDC clock/I/O constraints and report-clock reapplication fix. Preparation freezes sources, constraints, preset and hashes into a new directory; it does not launch Vivado.

From WSL/Bash, for a newly authorized run:

```bash
python3 tools/vivado_synthesis/prepare_run.py \
  --source-dir tiled/NHWC/rtl --top conv_chain \
  --generic ARRAY_SIZE=10 --generic BIT_WIDTH=8 --generic ACC_WIDTH=32 \
  --generic CFG_WIDTH=32 --generic INPUT_ADDR_WIDTH=8 \
  --generic OUTPUT_ADDR_WIDTH=8 --generic KERNEL_ADDR_WIDTH=8 \
  --generic MEM_ADDR_WIDTH=32 --common-period-ns 50 \
  --block 'quantizer=*u_quantizer*/*' --block 'core=*u_core*/*' \
  --out runs/new_nhwc_synthesis --vivado-root 'C:/path/to/Vivado'
```

Use `tiled/NCHW/rtl` for NCHW. Defaults: `xc7a200tsbg484-1`, OOC rebuilt hierarchy, 20 ns synthesis clock, 2 ns I/O delays and eight requested threads. The explicit common period above is 50 ns (20 MHz). Runtime controls remain observable. The converter uses WSL's `wslpath`; the generated launcher targets Windows Vivado.

For an authorized measurement, invoke generated `launch.cmd`, retain native exit code and `SUCCESS`, and inspect constraints/reports. Reuse accepted measurements for unchanged release RTL. This preset performs no placement/routing, bitstream, simulation or power estimation. New workload-power claims require native XSim activity and a matching DCP.

## Recreate rectangular-array synthesis

From the repository root in WSL, with Windows Vivado 2026.1 installed:

```bash
for shape in 10:10 20:5 5:20; do
  python3 tools/vivado_synthesis/prepare_rectangular.py \
    --rows "${shape%:*}" --cols "${shape#*:}" \
    --vivado-root 'C:/path/to/Vivado/2026.1' --out runs/rectangular
done
```

This prepares both NHWC and NCHW under each shape directory. Add
`--mapping NHWC` or `--mapping NCHW` to prepare only that mapping.
The wrapper sets `ARRAY_ROWS` and `ARRAY_COLS` on the address-zero
`conv_program` top and uses the shared Nexys Video synthesis preset, with
additional timing reports at 50, 100 and 1,000 ns. For each desired build,
run its generated `launch.cmd` from Windows and check its exit code and
`SUCCESS` marker. The resulting netlist, checkpoint and reports stay in
the build directory.
