# Working on the accelerator

Array dimensions use `ARRAY_ROWS` and `ARRAY_COLS`, each defaulting to `ARRAY_SIZE`. Use `--array-rows` and `--array-cols` with the layer or MNIST runner. The NCHW controller, address generator and banked input take the row count through their existing size parameter. Use the [rectangular synthesis instructions](tools/vivado_synthesis/README.md#recreate-rectangular-array-synthesis) to prepare Vivado builds. Keep historical measurements tied to their archived sources.

The current release is **NHWC and two-slot NCHW with memory-resident layer programs, bias, scale multiplication, output quantization and combinational ReLU**. Main sources are `tiled/NHWC` and `tiled/NCHW`. Use `conv_program` as the top for memory-backed sequencing. The default program base is word address 0. Set `USE_PROGRAM_BASE_INPUT=1` for a launch-time address. Use the existing `conv_chain` interface for streamed descriptors. ReLU clamps negative completed writes combinationally when enabled.

- The November 16 quantization-only publication used testbench/software ReLU. The current CNN uses hardware ReLU. Tie `cfg_relu_enable` low for the original raw/writeback behavior.

- Use this pair as the default development parent. Cite [layer-program results](reports/layer_program/README.md) for current measurements. Other tiled designs and earlier chaining-only/October studies are historical. Preserve their reports and source identities; publication does not rewrite previously presented evidence.
- Quantization includes optional per-output-channel INT32 bias, unsigned32 scale numerator, full signed64 product, shift 0–31, rounding and INT8 saturation. Bias remains independently enabled when requantization is bypassed. Partial sums stay wrapped INT32; quantize only completed external writes.
- Keep defaults and capacities: A10, INT8 operands, ACC32/CFG32, local8/external32, base SRAM 15 KiB. Preserve the original scheduler/core and two NCHW activation-vector slots unless explicitly requested.
- Use `tools/mnist/run.py` for hash-checked RTL replay or Python-only inference (`--stage py_sim`). The runner creates a unique output directory when `--out-dir` is omitted. Use each implementation's `run_case.py` for individual layers. Historical `tools/chaining` commands are source-gated to their old release; do not refresh old report hashes to imply new RTL was measured there.
- The default MNIST parameters come from `MNIST_Training_Test_3_CNN.ipynb` and the selected epoch-17 checkpoint. The original dense notebook and parameters are available through `--model dense`. Preserve notebook source and exact export identities. Validate future parameter changes separately.
- Explain cycle/timing differences alongside tables. Give absolute values and percentage changes with named baselines; distinguish advancing computation, startup, transfer, layer setup and descriptor gaps. Do not generalize one network into universal layout superiority.
- Identify simulation, post-synthesis, routed, power-estimation and board evidence separately. Report clock, part, source identity and activity coverage. Estimated Fmax is not a board result. Use native XSim SAIF for new workload power.
- Use `tools/vivado_synthesis` for authorized synthesis, Nexys Video `xc7a200tsbg484-1` by default. Reuse unchanged hash-matched accepted work; do not rerun synthesis for documentation/publication.
- Prefer native scheduled follow-ups for long runs. Keep monitors quiet while healthy, report failures/completion, and disable after the authorized work is finished. Never duplicate a job to monitor it.
- Preserve numbered before/after source and tensor checkpoints for behavioral RTL/testbench/generator/mapping changes, with hashes, provenance and actual validation. Documentation edits need factual/link checks.
- Preserve course/reference attribution and AI disclosures. Keep binaries, large builds, waveforms and private paths out of Git. Commits, pushes and publication require user authorization.

## Long-running job notifications

For future long-running jobs, monitor status locally without starting chat turns while the job is healthy. Send a same-chat follow-up when the worker completes or fails, then stop the monitor once the app accepts the terminal follow-up. If the user explicitly requests interim updates, use their requested cadence. In WSL, use a user systemd timer and the native thread tool with the verified WSL host and chat ID.
