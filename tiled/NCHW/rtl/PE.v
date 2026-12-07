`timescale 1ns / 1ps

// Signed PE with two stationary weights: compute from one while loading the other.
// ONE PROCESSING ELEMENT: signed multiply-add with two stored weight values.
// weight_read_buffer chooses the compute weight; weight_write_buffer chooses
// which stationary register load_weights updates. weight_out forwards a loading
// weight down its column; data_out forwards an activation rightward.
// The finite ACC_WIDTH result wraps; there is no saturation or activation.
module PE #(
    parameter BIT_WIDTH = 8,
    parameter ACC_WIDTH = 32
) (
    input clk,
    input nrst,
    input clear_acc,
    input advance,
    input load_weights,
    input weight_write_buffer,
    input weight_read_buffer,
    input signed [ACC_WIDTH-1:0] acc_in,
    input signed [BIT_WIDTH-1:0] data_in,
    input signed [BIT_WIDTH-1:0] weight_in,
    output reg signed [ACC_WIDTH-1:0] acc_out,
    output reg signed [BIT_WIDTH-1:0] data_out,
    output reg signed [BIT_WIDTH-1:0] weight_out
);
  // Two stationary weights per PE: one can compute while the other is loaded.
  reg signed [BIT_WIDTH-1:0] stored_weight_0;
  reg signed [BIT_WIDTH-1:0] stored_weight_1;
  wire signed [BIT_WIDTH-1:0] active_weight =
      weight_read_buffer ? stored_weight_1 : stored_weight_0;
  // Combinational signed product. The result register adds acc_in on a compute edge.
  wire signed [ACC_WIDTH-1:0] product =
      $signed(data_in) * $signed(active_weight);

  always @(posedge clk) begin
    // An entire weight bank is shifted in before the controller consumes it.
    if (load_weights) begin
      if (weight_write_buffer)
        stored_weight_1 <= weight_in;
      else
        stored_weight_0 <= weight_in;
      weight_out <= weight_in;
    end
    // The controller asserts clear_acc during reset and between passes.
    if (clear_acc) begin
      acc_out <= 0;
      data_out <= 0;
    end else if (advance) begin
      data_out <= data_in;
      acc_out <= acc_in + product;
    end
  end
endmodule
