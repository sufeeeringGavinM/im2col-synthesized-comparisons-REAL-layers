#!/usr/bin/env python3
"""Prepare address-zero conv_program synthesis for independent array dimensions."""

import argparse
from pathlib import Path
import subprocess
import sys


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--out', type=Path, required=True,
                        help='Output root for the shape and mapping directories')
    parser.add_argument('--rows', type=int, required=True)
    parser.add_argument('--cols', type=int, required=True)
    parser.add_argument('--mapping', choices=['NHWC', 'NCHW', 'both'], default='both')
    parser.add_argument('--vivado-root', required=True, help='Windows Vivado installation directory')
    args = parser.parse_args()
    if min(args.rows, args.cols) < 1:
        parser.error('Array dimensions must be positive.')

    here = Path(__file__).resolve().parent
    repo = here.parents[1]
    mappings = ('NHWC', 'NCHW') if args.mapping == 'both' else (args.mapping,)
    shape_dir = args.out / f'{args.rows}x{args.cols}'
    for mapping in mappings:
        if (shape_dir / mapping).exists():
            parser.error(f'Run directory already exists: {shape_dir / mapping}')

    for mapping in mappings:
        subprocess.run([
            sys.executable, str(here / 'prepare_run.py'),
            '--out', str(shape_dir / mapping),
            '--source-dir', str(repo / 'tiled' / mapping / 'rtl'),
            '--vivado-root', args.vivado_root,
            '--top', 'conv_program', '--part', 'xc7a200tsbg484-1',
            '--period-ns', '20', '--input-delay-ns', '2', '--output-delay-ns', '2',
            '--max-threads', '8',
            '--common-period-ns', '50', '--common-period-ns', '100',
            '--common-period-ns', '1000',
            '--generic', 'ARRAY_SIZE=10',
            '--generic', 'BIT_WIDTH=8', '--generic', 'ACC_WIDTH=32',
            '--generic', 'CFG_WIDTH=32', '--generic', 'INPUT_ADDR_WIDTH=8',
            '--generic', 'OUTPUT_ADDR_WIDTH=8', '--generic', 'KERNEL_ADDR_WIDTH=8',
            '--generic', 'MEM_ADDR_WIDTH=32', '--generic', 'USE_PROGRAM_BASE_INPUT=0',
            '--generic', f'ARRAY_ROWS={args.rows}', '--generic', f'ARRAY_COLS={args.cols}',
            '--block', 'quantizer=*u_quantizer*/*', '--block', 'core=*u_core*/*',
            '--block', 'bias=*output_bias*', '--block', 'relu=*relu_enable*',
        ], check=True)


if __name__ == '__main__':
    main()
