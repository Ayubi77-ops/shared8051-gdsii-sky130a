

`timescale 1ns/1ps
// A single ripple adder, with carry taps for 8051 flags.
module adder16(
    input wire [15:0] x, y,
    output wire [15:0] z,
    output wire c4, c8, c16
);
    wire [16:0] c;
    assign c[0] = 1'b0;
    genvar i;
    generate for(i=0;i<16;i=i+1) begin: bit_slice
        wire p;
        assign p = x[i] ^ y[i];
        assign z[i] = p ^ c[i];
        assign c[i+1] = (x[i] & y[i]) | (p & c[i]);
    end endgenerate
    assign c4=c[4]; assign c8=c[8]; assign c16=c[16];
endmodule

// One asynchronous read / synchronous write port; no RAM reset.
// Host initializes all 128 bytes before running each program.
module ram128x8(
    input wire clk, we,
    input wire [6:0] addr,
    input wire [7:0] din,
    output wire [7:0] dout
);
    reg [7:0] mem[0:127];
    assign dout=mem[addr];
    always @(posedge clk) if(we) mem[addr] <= din;
endmodule

// Host-loadable program memory, 21 bytes (our 21-byte program).
// Host writes it when run=0; the CPU reads it combinationally by PC.
// It is host-loadable (not a fixed case ROM) because byte 5 of the
// program (MOV R2,#len) is assembled per workload by Python.
module prog_mem_21x8(
    input wire clk, we,
    input wire [4:0] addr,
    input wire [7:0] din,
    output wire [7:0] dout
);
    reg [7:0] mem[0:20];
    assign dout=mem[addr];
    always @(posedge clk) if(we) mem[addr] <= din;
endmodule
