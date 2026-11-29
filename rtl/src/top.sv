`timescale 1ns/1ps
`include "lulea_cache.svh"

module top
    import lulea_types::*;
(
    input  logic  ref_clk,
    input  logic  rst,
    input  logic  en,
    input  ipv4_t ip1,
    input  ipv4_t ip2,

    output logic  valid,
    output logic [7:0] ip_out,
    output port_t payload
);
    lulea_cache_if cache1();
    lulea_cache_if cache2();

    logic  valid1, valid2;
    ipv4_t ip_out1, ip_out2, ip_out_xor;
    port_t payload1, payload2;

    assign valid = valid1 | valid2;
    assign ip_out_xor = ip_out1 ^ ip_out2;
    assign ip_out = ip_out_xor[31:24] ^ ip_out_xor[23:16] ^ ip_out_xor[15:8] ^ ip_out_xor[7:0];
    assign payload = payload1 ^ payload2;

    assign cache1.en = !rst;
    assign cache2.en = !rst;

    lulea_cache u_cache (
        .clk(ref_clk),
        .cache1(cache1.memory),
        .cache2(cache2.memory)
    );

    pipeline u_pipeline (
        .ref_clk(ref_clk),
        .rst(rst),
        .en(en),
        .ip(ip1),
        .valid(valid1),
        .ip_out(ip_out1),
        .payload(payload1),
        .cache(cache1.lookup)
    );

    pipeline u_pipeline2 (
        .ref_clk(ref_clk),
        .rst(rst),
        .en(en),
        .ip(ip2),
        .valid(valid2),
        .ip_out(ip_out2),
        .payload(payload2),
        .cache(cache2.lookup)
    );
endmodule
