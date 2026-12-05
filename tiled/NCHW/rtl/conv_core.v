`timescale 1ns / 1ps

// NCHW uses channel-last unrolling. Within one channel the rows take kernel
// columns (s) in order, then advance the kernel row (r), then the channel (c).
// For a 3x3 kernel with two channels on a 10-row array, the first pass assigns
// rows 0-8 to all nine taps of channel 0. Row 9 takes the first tap of channel 1.
// Each active array column computes one output filter.
//
// The scheduler supplies tile dimensions on start. Output SRAM holds the sums
// between passes. With continue_sum set, the first pass of this job adds to
// the sums left by the previous job. The scheduler reads the finished tile
// while the core is idle.
module conv_core #(
    parameter ARRAY_SIZE = 4,
    parameter BIT_WIDTH = 8,
    parameter ACC_WIDTH = 32,
    parameter INPUT_ADDR_WIDTH = 8,
    parameter OUTPUT_ADDR_WIDTH = 8,
    parameter KERNEL_ADDR_WIDTH = 8,
    parameter CFG_WIDTH = 32,
    parameter ARRAY_ROWS = ARRAY_SIZE, ARRAY_COLS = ARRAY_SIZE
) (
    input cfg_continue_sum, output_read_enable,
    input [OUTPUT_ADDR_WIDTH-1:0] output_read_addr,
    output [ARRAY_COLS-1:0][ACC_WIDTH-1:0] output_read_data,

    input clk,
    input nrst,
    input start,
    output busy,
    output done,
    input [CFG_WIDTH-1:0] cfg_N,
    input [CFG_WIDTH-1:0] cfg_C,
    input [CFG_WIDTH-1:0] cfg_H,
    input [CFG_WIDTH-1:0] cfg_W,
    input [CFG_WIDTH-1:0] cfg_K,
    input [CFG_WIDTH-1:0] cfg_R,
    input [CFG_WIDTH-1:0] cfg_S,
    input [CFG_WIDTH-1:0] cfg_P,
    input [CFG_WIDTH-1:0] cfg_Q,
    input [CFG_WIDTH-1:0] cfg_pad_i,
    input [CFG_WIDTH-1:0] cfg_pad_j,
    input [CFG_WIDTH-1:0] cfg_stride_i,
    input [CFG_WIDTH-1:0] cfg_stride_j,
    input [CFG_WIDTH-1:0] cfg_dilation_i,
    input [CFG_WIDTH-1:0] cfg_dilation_j,

    input [ARRAY_ROWS-1:0] sram_we_ext,
    input [ARRAY_ROWS-1:0][INPUT_ADDR_WIDTH-1:0] sram_waddr_ext,
    input [ARRAY_ROWS-1:0][BIT_WIDTH-1:0] sram_wdata_ext,
    input [ARRAY_COLS-1:0] kernel_we_ext,
    input [ARRAY_COLS-1:0][KERNEL_ADDR_WIDTH-1:0] kernel_waddr_ext,
    input [ARRAY_COLS-1:0][BIT_WIDTH-1:0] kernel_wdata_ext,
    output [ARRAY_COLS-1:0][ACC_WIDTH-1:0] observed_words,
    output [ARRAY_COLS-1:0][ACC_WIDTH-1:0] acc_col_out
);
  // Captured once per job. The full-layer scheduler sets it for later channel/tap
  // reduction jobs contributing to the same resident output tile.
  reg continue_sum;
  assign output_read_data=observed_words;
  always @(posedge clk) begin
    if(!nrst) continue_sum<=0;
    else if(start && !busy) continue_sum<=cfg_continue_sum;
  end


  // Captured descriptor registers: stable throughout a job, even if cfg_* ports change.
  reg [CFG_WIDTH-1:0] N,C,H,W,K,R,S,P,Q,pad_i,pad_j,stride_i,stride_j,dilation_i,dilation_j;
  // group_base is the first flattened CRS term of the active array pass;
  // next_group_base is its prefetched successor; kernel_term selects a SRAM word.
  wire [CFG_WIDTH-1:0] group_base, next_group_base, kernel_term;
  wire clear_pass,prime,initial_load,running,preload_next,restart_weights,accumulate,active_weight_buffer;
  wire load_weights,weight_write_buffer,initial_done,kernel_read_enable,next_ready,pass_done,advance,conflict_retry;
  wire [KERNEL_ADDR_WIDTH-1:0] kernel_raddr;
  wire [ARRAY_COLS-1:0][BIT_WIDTH-1:0] kernel_rdata,weight_row_in;
  wire [ARRAY_ROWS-1:0] input_we = sram_we_ext & {ARRAY_ROWS{nrst && !busy}};
  weight_loader #(.ARRAY_ROWS(ARRAY_ROWS), .ARRAY_COLS(ARRAY_COLS),.BIT_WIDTH(BIT_WIDTH),.ADDR_WIDTH(KERNEL_ADDR_WIDTH),.CFG_WIDTH(CFG_WIDTH)) u_weight_loader (
    .clk(clk),.nrst(nrst),.restart(restart_weights),.prime(prime),.initial_load(initial_load),
    .preload_next(preload_next),.running(running),.active_weight_buffer(active_weight_buffer),
    .group_base(group_base),.next_group_base(next_group_base),.kernel_rdata(kernel_rdata),
    .load_weights(load_weights),.weight_write_buffer(weight_write_buffer),.initial_done(initial_done),
    .kernel_read_enable(kernel_read_enable),.kernel_raddr(kernel_raddr),.kernel_term(kernel_term),
    .weight_row_in(weight_row_in),.next_ready(next_ready));
  genvar k;
  generate for(k=0;k<ARRAY_COLS;k=k+1) begin : g_kernel
    kernel_bank #(.BIT_WIDTH(BIT_WIDTH),.ADDR_WIDTH(KERNEL_ADDR_WIDTH)) u_bank (
      .clk(clk),.we(nrst && !busy && kernel_we_ext[k]),.waddr(kernel_waddr_ext[k]),.wdata(kernel_wdata_ext[k]),
      .read_enable(nrst && kernel_read_enable),.read_active(k<K && kernel_term<C*R*S),
      .raddr(kernel_raddr),.rdata(kernel_rdata[k]));
  end endgenerate
  always @(posedge clk) begin
    if (!nrst) begin
      N <= 1;
      C <= 0;
      H <= 0;
      W <= 0;
      K <= 0;
      R <= 1;
      S <= 1;
      P <= 0;
      Q <= 1;
      pad_i <= 0;
      pad_j <= 0;
      stride_i <= 0;
      stride_j <= 0;
      dilation_i <= 0;
      dilation_j <= 0;
    end else if (start && !busy) begin
      N <= cfg_N;
      C <= cfg_C;
      H <= cfg_H;
      W <= cfg_W;
      K <= cfg_K;
      R <= cfg_R;
      S <= cfg_S;
      P <= cfg_P;
      Q <= cfg_Q;
      pad_i <= cfg_pad_i;
      pad_j <= cfg_pad_j;
      stride_i <= cfg_stride_i;
      stride_j <= cfg_stride_j;
      dilation_i <= cfg_dilation_i;
      dilation_j <= cfg_dilation_j;
    end
  end


  conv_controller #(.ARRAY_SIZE(ARRAY_ROWS),.CFG_WIDTH(CFG_WIDTH)) u_controller (
    .clk(clk),.nrst(nrst),.start(start),.initial_done(initial_done),.pass_done(pass_done),.next_ready(next_ready),
    .C(C),.R(R),.S(S),.busy(busy),.done(done),.clear_pass(clear_pass),.prime(prime),.initial_load(initial_load),
    .running(running),.preload_next(preload_next),.restart_weights(restart_weights),.accumulate(accumulate),
    .active_weight_buffer(active_weight_buffer),.group_base(group_base),.next_group_base(next_group_base));
  conv_datapath #(.ARRAY_ROWS(ARRAY_ROWS), .ARRAY_COLS(ARRAY_COLS),.BIT_WIDTH(BIT_WIDTH),.ACC_WIDTH(ACC_WIDTH),
    .INPUT_ADDR_WIDTH(INPUT_ADDR_WIDTH),.OUTPUT_ADDR_WIDTH(OUTPUT_ADDR_WIDTH),.CFG_WIDTH(CFG_WIDTH)) u_datapath (
    .job_active(busy),
    .cfg_N(N),.cfg_C(C),.cfg_K(K),.cfg_H(H),.cfg_W(W),.cfg_R(R),.cfg_S(S),.cfg_P(P),.cfg_Q(Q),
    .cfg_pad_i(pad_i),.cfg_pad_j(pad_j),.cfg_stride_i(stride_i),.cfg_stride_j(stride_j),
    .cfg_dilation_i(dilation_i),.cfg_dilation_j(dilation_j),.group_base(group_base),
    .clk(clk),.nrst(nrst),.clear_pass(clear_pass),.load_weights(load_weights),
    .weight_write_buffer(weight_write_buffer),.weight_read_buffer(active_weight_buffer),.output_read_enable(output_read_enable && !busy), .output_read_addr(output_read_addr), .accumulate(accumulate || continue_sum),
    .sram_we_ext(input_we),.sram_waddr_ext(sram_waddr_ext),.sram_wdata_ext(sram_wdata_ext),
    .weight_row_in(weight_row_in),.acc_col_out(acc_col_out), .observed_words(observed_words),.pass_done(pass_done),.advance(advance),.conflict_retry(conflict_retry));
endmodule
