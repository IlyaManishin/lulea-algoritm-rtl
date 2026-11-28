`timescale 1ns / 1ps
`include "lulea_cache.svh"

module pipeline
  import lulea_types::*;
(
    input logic  ref_clk,
    input logic  rst,
    input logic  en,
    input ipv4_t ip,

    output logic  valid,
    output ipv4_t ip_out,
    output port_t payload,

    lulea_cache_if.lookup cache
);
    ipv4_parts_t ip_parts;
    assign ip_parts = ipv4_parts_t'(ip);

    // =========================================================================
    //  L1
    // =========================================================================

    logic          l1_valid;
    ipv4_parts_t   l1_ip;
    l2_word_addr_t l1_ptr;
    logic          l1_port_valid;
    port_t         l1_port;

    l1 u_l1 (
        .clk(ref_clk),
        .rst(rst),

        .valid_in(en),
        .ip(ip_parts),
        .valid(l1_valid),
        .ip_out(l1_ip),
        .ptr_out(l1_ptr),
        .port_valid(l1_port_valid),
        .port_out(l1_port),

        .cache_req(cache.l1_req),
        .cache_rsp(cache.l1_rsp)
    );

    // =========================================================================
    //  L1 TO L2
    // =========================================================================

    logic          l1_valid_r;
    ipv4_parts_t   l1_ip_r;
    l2_word_addr_t l1_ptr_r;

    always_ff @(posedge ref_clk) begin
        l1_valid_r <= !rst && l1_valid;
        l1_ip_r    <= l1_ip;
        l1_ptr_r   <= l1_ptr;
    end

    // =========================================================================
    //  L2
    // =========================================================================

    logic        l2_valid;
    ipv4_parts_t l2_ip;
    l3_pc_idx_t  l2_ptr;
    logic        l2_port_valid;
    port_t       l2_port;

    l2 u_l2 (
        .clk(ref_clk),
        .rst(rst),

        .valid_in(l1_valid_r),
        .ip(l1_ip_r),
        .ptr(l1_ptr_r),
        .valid(l2_valid),
        .ip_out(l2_ip),
        .ptr_out(l2_ptr),
        .port_valid(l2_port_valid),
        .port_out(l2_port),

        .cache_req(cache.l2_req),
        .cache_rsp(cache.l2_rsp)
    );

    // =========================================================================
    //  L2 TO L3
    // =========================================================================

    logic        l2_valid_r;
    ipv4_parts_t l2_ip_r;
    l3_pc_idx_t  l2_ptr_r;

    always_ff @(posedge ref_clk) begin
        l2_valid_r <= !rst && l2_valid;
        l2_ip_r    <= l2_ip;
        l2_ptr_r   <= l2_ptr;
    end

    // =========================================================================
    //  L3
    // =========================================================================

    ipv4_parts_t l3_ip;
    logic        l3_valid;
    port_t       l3_payload;

    l3 u_l3 (
        .clk(ref_clk),
        .rst(rst),

        .valid_in(l2_valid_r),
        .ip(l2_ip_r),
        .ptr(l2_ptr_r),
        .valid(l3_valid),
        .ip_out(l3_ip),
        .payload(l3_payload),

        .cache_req(cache.l3_req),
        .cache_rsp(cache.l3_rsp)
    );

    // =========================================================================
    //  RESULT PORT PIPELINE
    // =========================================================================

    typedef struct packed {
        logic        valid;
        ipv4_parts_t ip;
        port_t       payload;
    } result_t;

    result_t l2_bypass_st1, l2_bypass_st2, l2_bypass_st3, l2_bypass_st4, l2_bypass_st5;
    result_t l3_bypass_st1, l3_bypass_st2, l3_bypass_st3, l3_bypass_st4, l3_bypass_st5;

    // Keep each IP and port pair aligned with lookups that visit all levels.
    // Each bypass covers one inter-level register and the next level's four stages.
    // It will be replaced by common fifo for levels
    always_ff @(posedge ref_clk) begin
        if (rst) begin
            l2_bypass_st1.valid <= 1'b0;
            l2_bypass_st2.valid <= 1'b0;
            l2_bypass_st3.valid <= 1'b0;
            l2_bypass_st4.valid <= 1'b0;
            l2_bypass_st5.valid <= 1'b0;
            l3_bypass_st1.valid <= 1'b0;
            l3_bypass_st2.valid <= 1'b0;
            l3_bypass_st3.valid <= 1'b0;
            l3_bypass_st4.valid <= 1'b0;
            l3_bypass_st5.valid <= 1'b0;
        end else begin
            l2_bypass_st1 <= '{
                valid: l1_port_valid,
                ip: l1_ip,
                payload: l1_port
            };
            l2_bypass_st2 <= l2_bypass_st1;
            l2_bypass_st3 <= l2_bypass_st2;
            l2_bypass_st4 <= l2_bypass_st3;
            l2_bypass_st5 <= l2_bypass_st4;

            l3_bypass_st1 <= l2_bypass_st5.valid ? l2_bypass_st5 : '{
                valid: l2_port_valid,
                ip: l2_ip,
                payload: l2_port
            };
            l3_bypass_st2 <= l3_bypass_st1;
            l3_bypass_st3 <= l3_bypass_st2;
            l3_bypass_st4 <= l3_bypass_st3;
            l3_bypass_st5 <= l3_bypass_st4;
        end
    end

    // =========================================================================
    //  OUTPUT
    // =========================================================================

    assign valid = l3_bypass_st5.valid || l3_valid;
    assign ip_out = ipv4_t'(l3_bypass_st5.valid ? l3_bypass_st5.ip : l3_ip);
    assign payload = l3_bypass_st5.valid ? l3_bypass_st5.payload : l3_payload;

endmodule
