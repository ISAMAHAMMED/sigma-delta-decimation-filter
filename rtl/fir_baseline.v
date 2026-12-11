`timescale 1ns / 1ps
//////////////////////////////////////////////////////////////////////////////////
// Company: 
// Engineer: 
// 
// Create Date: 14.10.2026 16:30:26
// Design Name: 
// Module Name: fir_baseline
// Project Name: 
// Target Devices: 
// Tool Versions: 
// Description: 
// 
// Dependencies: 
// 
// Revision:
// Revision 0.01 - File Created
// Additional Comments:
// 
//////////////////////////////////////////////////////////////////////////////////


`timescale 1ns / 1ps

module fir_baseline (
    input  wire                    clk,
    input  wire                    reset,
    input  wire                    in_valid,
    input  wire signed [19:0]      in_sample,

    output reg  signed [19:0]      out_sample,
    output reg                     out_valid
);

    // Q3.13 coefficients:
    // [954, -2867, 12018, -2867, 954]
    localparam signed [15:0] C0 =  16'sd954;
    localparam signed [15:0] C1 = -16'sd2867;
    localparam signed [15:0] C2 =  16'sd12018;
    localparam signed [15:0] C3 = -16'sd2867;
    localparam signed [15:0] C4 =  16'sd954;

    // Store the previous four CIC output samples.
    reg signed [19:0] d1;
    reg signed [19:0] d2;
    reg signed [19:0] d3;
    reg signed [19:0] d4;

    // Each multiplication is 20 bits × 16 bits = 36 bits.
    wire signed [35:0] p0 = in_sample * C0;
    wire signed [35:0] p1 = d1        * C1;
    wire signed [35:0] p2 = d2        * C2;
    wire signed [35:0] p3 = d3        * C3;
    wire signed [35:0] p4 = d4        * C4;

    // Wide accumulator prevents overflow while adding five products.
    wire signed [39:0] accumulator =
          {{4{p0[35]}}, p0}
        + {{4{p1[35]}}, p1}
        + {{4{p2[35]}}, p2}
        + {{4{p3[35]}}, p3}
        + {{4{p4[35]}}, p4};
    // Divide by 8192 with rounding-to-nearest,
// matching MATLAB's round(accumulator / 8192).
wire signed [39:0] rounded_result;

assign rounded_result = (accumulator >= 0) ?
                       ((accumulator + 40'sd4096) >>> 13) :
                       -(((-accumulator + 40'sd4096) >>> 13));
    always @(posedge clk) begin
        if (reset) begin
            d1         <= 20'sd0;
            d2         <= 20'sd0;
            d3         <= 20'sd0;
            d4         <= 20'sd0;
            out_sample <= 20'sd0;
            out_valid  <= 1'b0;
        end
        else begin
            out_valid <= 1'b0;

            // Run the FIR only when the CIC supplies a new 2 kHz sample.
            if (in_valid) begin

                // Divide by 2^13, undoing Q3.13 coefficient scaling.
                out_sample <= rounded_result;
                out_valid  <= 1'b1;

                // Shift register: remember this sample for future outputs.
                d4 <= d3;
                d3 <= d2;
                d2 <= d1;
                d1 <= in_sample;
            end
        end
    end

endmodule
