// Copyright © 2019-2023
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
// http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

`include "VX_define.vh"

module VX_local_mem import VX_gpu_pkg::*; #(
    parameter `STRING  INSTANCE_ID = "",

    // Size of cache in bytes
    parameter SIZE              = (1024*16*8),

    // Number of Word requests per cycle
    parameter NUM_REQS          = 4,
    // Number of banks
    parameter NUM_BANKS         = 4,

    // Address width
    parameter ADDR_WIDTH        = `CLOG2(SIZE),
    // Size of a word in bytes
    parameter WORD_SIZE         = `XLEN/8,

    // Request tag size
    parameter TAG_WIDTH         = 16,

    // Bank mapping policy
    parameter BANK_MODE         = 0,

    // Read broadcast enable
    parameter READ_BCAST_ENABLE = 0,

    // Response buffer
    parameter OUT_BUF           = 0
 ) (
    input wire clk,
    input wire reset,

    // PERF
`ifdef PERF_ENABLE
    output lmem_perf_t lmem_perf,
`endif

    VX_mem_bus_if.slave mem_bus_if [NUM_REQS]
);
    `UNUSED_SPARAM (INSTANCE_ID)

    localparam REQ_SEL_BITS    = `CLOG2(NUM_REQS);
    localparam REQ_SEL_WIDTH   = `UP(REQ_SEL_BITS);
    localparam WORD_WIDTH      = WORD_SIZE * 8;
    localparam NUM_WORDS       = SIZE / WORD_SIZE;
    localparam WORDS_PER_BANK  = NUM_WORDS / NUM_BANKS;
    localparam BANK_ADDR_WIDTH = `CLOG2(WORDS_PER_BANK);
    localparam BANK_SEL_BITS   = `CLOG2(NUM_BANKS);
    localparam BANK_SEL_WIDTH  = `UP(BANK_SEL_BITS);
    localparam DUP_MASK_WIDTH  = NUM_REQS;
    localparam DUP_TAGS_WIDTH  = NUM_REQS * TAG_WIDTH;
    localparam REQ_METAW       = DUP_MASK_WIDTH + DUP_TAGS_WIDTH;
    localparam REQ_DATAW       = 1 + BANK_ADDR_WIDTH + WORD_SIZE + WORD_WIDTH + TAG_WIDTH + REQ_METAW;
    localparam RSP_DATAW       = WORD_WIDTH + TAG_WIDTH;
    localparam BANK_MODE_XOR    = 1;
    localparam BANK_HASH_BITS   = (BANK_SEL_BITS > 0) ? BANK_SEL_BITS : 1;

    `STATIC_ASSERT(ADDR_WIDTH == (BANK_ADDR_WIDTH + `CLOG2(NUM_BANKS)), ("invalid parameter"))

    function automatic [BANK_SEL_WIDTH-1:0] lmem_bank_hash(
        input [BANK_SEL_WIDTH-1:0] bank_idx,
        input [BANK_ADDR_WIDTH-1:0] bank_addr
    );
        reg [BANK_SEL_WIDTH-1:0] hash_bits;
        integer h;
    begin
        hash_bits = '0;
        if ((NUM_BANKS > 1) && (BANK_SEL_BITS > 0) && (BANK_MODE == BANK_MODE_XOR)) begin
            for (h = 0; h < BANK_ADDR_WIDTH; ++h) begin
                hash_bits[h % BANK_HASH_BITS] = hash_bits[h % BANK_HASH_BITS] ^ bank_addr[h];
            end
        end
        lmem_bank_hash = bank_idx ^ hash_bits;
    end
    endfunction

    // bank selection

    wire [NUM_REQS-1:0][BANK_SEL_WIDTH-1:0] req_bank_idx_linear;
    wire [NUM_REQS-1:0][BANK_SEL_WIDTH-1:0] req_bank_idx;
    wire [NUM_REQS-1:0] req_core_valid;
    wire [NUM_REQS-1:0] req_core_rw;
    wire [NUM_REQS-1:0][TAG_WIDTH-1:0] req_core_tag;

    // bank addressing

    wire [NUM_REQS-1:0][BANK_ADDR_WIDTH-1:0] req_bank_addr;
    for (genvar i = 0; i < NUM_REQS; ++i) begin : g_req_bank_addr
        assign req_core_valid[i] = mem_bus_if[i].req_valid;
        assign req_core_rw[i] = mem_bus_if[i].req_data.rw;
        assign req_core_tag[i] = mem_bus_if[i].req_data.tag;
        assign req_bank_addr[i] = mem_bus_if[i].req_data.addr[BANK_SEL_BITS +: BANK_ADDR_WIDTH];
        if (NUM_BANKS > 1) begin : g_req_bank_idxs
            assign req_bank_idx_linear[i] = BANK_SEL_WIDTH'(mem_bus_if[i].req_data.addr[0 +: BANK_SEL_BITS]);
            assign req_bank_idx[i] = lmem_bank_hash(req_bank_idx_linear[i], req_bank_addr[i]);
        end else begin : g_req_bank_idx_0
            assign req_bank_idx_linear[i] = '0;
            assign req_bank_idx[i] = '0;
        end
        `UNUSED_VAR (mem_bus_if[i].req_data.flags)
    end

    // bank requests dispatch

    wire [NUM_BANKS-1:0]                    per_bank_req_valid;
    wire [NUM_BANKS-1:0]                    per_bank_req_rw;
    wire [NUM_BANKS-1:0][BANK_ADDR_WIDTH-1:0] per_bank_req_addr;
    wire [NUM_BANKS-1:0][WORD_SIZE-1:0]     per_bank_req_byteen;
    wire [NUM_BANKS-1:0][WORD_WIDTH-1:0]    per_bank_req_data;
    wire [NUM_BANKS-1:0][TAG_WIDTH-1:0]     per_bank_req_tag;
    wire [NUM_BANKS-1:0][REQ_METAW-1:0]     per_bank_req_meta;
    wire [NUM_BANKS-1:0][REQ_SEL_WIDTH-1:0] per_bank_req_idx;
    wire [NUM_BANKS-1:0]                    per_bank_req_ready;

    wire [NUM_BANKS-1:0][REQ_DATAW-1:0]     per_bank_req_data_aos;

    wire [NUM_REQS-1:0]                 req_valid_in;
    wire [NUM_REQS-1:0][REQ_DATAW-1:0]  req_data_in;
    wire [NUM_REQS-1:0]                 req_ready_in;
    reg  [NUM_REQS-1:0]                 req_is_dup_r;
    reg  [NUM_REQS-1:0][REQ_SEL_WIDTH-1:0] req_primary_idx_r;
    reg  [NUM_REQS-1:0][REQ_METAW-1:0]  req_dup_meta_r;

`ifdef PERF_ENABLE
    wire [PERF_CTR_BITS-1:0] perf_collisions;
`endif

    always @(*) begin
        req_is_dup_r = '0;
        req_primary_idx_r = '0;
        req_dup_meta_r = '0;

        for (integer i = 0; i < NUM_REQS; ++i) begin
            req_primary_idx_r[i] = REQ_SEL_WIDTH'(i);
        end

        if (READ_BCAST_ENABLE != 0) begin
            for (integer i = 0; i < NUM_REQS; ++i) begin
                if (req_core_valid[i] && ~req_core_rw[i]) begin
                    begin : g_find_primary
                        for (integer j = 0; j < i; ++j) begin
                            if (req_core_valid[j]
                             && ~req_core_rw[j]
                             && (req_bank_idx[j] == req_bank_idx[i])
                             && (req_bank_addr[j] == req_bank_addr[i])) begin
                                req_is_dup_r[i] = 1'b1;
                                req_primary_idx_r[i] = req_primary_idx_r[j];
                                disable g_find_primary;
                            end
                        end
                    end
                end
            end

            for (integer i = 0; i < NUM_REQS; ++i) begin
                if (req_is_dup_r[i]) begin
                    for (integer j = 0; j < NUM_REQS; ++j) begin
                        if (req_primary_idx_r[i] == REQ_SEL_WIDTH'(j)) begin
                            req_dup_meta_r[j][i] = 1'b1;
                            req_dup_meta_r[j][DUP_MASK_WIDTH + i * TAG_WIDTH +: TAG_WIDTH] = req_core_tag[i];
                        end
                    end
                end
            end
        end
    end

    for (genvar i = 0; i < NUM_REQS; ++i) begin : g_req_data_in
        assign req_valid_in[i] = mem_bus_if[i].req_valid && ~req_is_dup_r[i];
        assign req_data_in[i] = {
            mem_bus_if[i].req_data.rw,
            req_bank_addr[i],
            mem_bus_if[i].req_data.data,
            mem_bus_if[i].req_data.byteen,
            mem_bus_if[i].req_data.tag,
            req_dup_meta_r[i]
        };
        if (READ_BCAST_ENABLE != 0) begin : g_req_ready_bcast
            wire [NUM_REQS-1:0] req_dup_primary_fire;
            for (genvar j = 0; j < NUM_REQS; ++j) begin : g_req_dup_primary_fire
                assign req_dup_primary_fire[j] = req_is_dup_r[i]
                                              && (req_primary_idx_r[i] == REQ_SEL_WIDTH'(j))
                                              && req_valid_in[j]
                                              && req_ready_in[j];
            end
            assign mem_bus_if[i].req_ready = req_is_dup_r[i] ? (| req_dup_primary_fire) : req_ready_in[i];
        end else begin : g_req_ready_linear
            assign mem_bus_if[i].req_ready = req_ready_in[i];
        end
    end

    VX_stream_xbar #(
        .NUM_INPUTS  (NUM_REQS),
        .NUM_OUTPUTS (NUM_BANKS),
        .DATAW       (REQ_DATAW),
        .PERF_CTR_BITS (PERF_CTR_BITS),
        .ARBITER     ("P"),
        .OUT_BUF     (3) // output should be registered for the data_store addressing
    ) req_xbar (
        .clk       (clk),
        .reset     (reset),
    `ifdef PERF_ENABLE
        .collisions (perf_collisions),
    `else
        `UNUSED_PIN (collisions),
    `endif
        .valid_in  (req_valid_in),
        .data_in   (req_data_in),
        .sel_in    (req_bank_idx),
        .ready_in  (req_ready_in),
        .valid_out (per_bank_req_valid),
        .data_out  (per_bank_req_data_aos),
        .sel_out   (per_bank_req_idx),
        .ready_out (per_bank_req_ready)
    );

    for (genvar i = 0; i < NUM_BANKS; ++i) begin : g_per_bank_req_data_soa
        assign {
            per_bank_req_rw[i],
            per_bank_req_addr[i],
            per_bank_req_data[i],
            per_bank_req_byteen[i],
            per_bank_req_tag[i],
            per_bank_req_meta[i]
        } = per_bank_req_data_aos[i];
    end

    // banks access

    wire [NUM_BANKS-1:0]                per_bank_rsp_valid;
    wire [NUM_BANKS-1:0][WORD_WIDTH-1:0] per_bank_rsp_data;
    wire [NUM_BANKS-1:0][REQ_SEL_WIDTH-1:0] per_bank_rsp_idx;
    wire [NUM_BANKS-1:0][TAG_WIDTH-1:0] per_bank_rsp_tag;
    wire [NUM_BANKS-1:0][REQ_METAW-1:0] per_bank_rsp_meta;
    wire [NUM_BANKS-1:0]                per_bank_rsp_ready;

    for (genvar i = 0; i < NUM_BANKS; ++i) begin : g_data_store
        wire bank_rsp_valid, bank_rsp_ready;

        VX_sp_ram #(
            .DATAW (WORD_WIDTH),
            .SIZE  (WORDS_PER_BANK),
            .WRENW (WORD_SIZE),
            .OUT_REG (1),
            .RDW_MODE ("R")
        ) lmem_store (
            .clk   (clk),
            .reset (reset),
            .read  (per_bank_req_valid[i] && per_bank_req_ready[i] && ~per_bank_req_rw[i]),
            .write (per_bank_req_valid[i] && per_bank_req_ready[i] && per_bank_req_rw[i]),
            .wren  (per_bank_req_byteen[i]),
            .addr  (per_bank_req_addr[i]),
            .wdata (per_bank_req_data[i]),
            .rdata (per_bank_rsp_data[i])
        );

        // read-during-write hazard detection
        reg [BANK_ADDR_WIDTH-1:0] last_wr_addr;
        reg last_wr_valid;
        always @(posedge clk) begin
            if (reset) begin
                last_wr_valid <= 0;
            end else begin
                last_wr_valid <= per_bank_req_valid[i] && per_bank_req_ready[i] && per_bank_req_rw[i];
            end
            last_wr_addr <= per_bank_req_addr[i];
        end
        wire is_rdw_hazard = last_wr_valid && ~per_bank_req_rw[i] && (per_bank_req_addr[i] == last_wr_addr);

        // drop write response
        assign bank_rsp_valid = per_bank_req_valid[i] && ~per_bank_req_rw[i] && ~is_rdw_hazard;
        assign per_bank_req_ready[i] = (bank_rsp_ready || per_bank_req_rw[i]) && ~is_rdw_hazard;

        // register BRAM output
        VX_pipe_buffer #(
            .DATAW (REQ_SEL_WIDTH + TAG_WIDTH + REQ_METAW)
        ) bram_buf (
            .clk       (clk),
            .reset     (reset),
            .valid_in  (bank_rsp_valid),
            .ready_in  (bank_rsp_ready),
            .data_in   ({per_bank_req_idx[i], per_bank_req_tag[i], per_bank_req_meta[i]}),
            .data_out  ({per_bank_rsp_idx[i], per_bank_rsp_tag[i], per_bank_rsp_meta[i]}),
            .valid_out (per_bank_rsp_valid[i]),
            .ready_out (per_bank_rsp_ready[i])
        );
    end

    // bank responses gather

    wire [NUM_REQS-1:0]                 rsp_valid_out;
    wire [NUM_REQS-1:0][RSP_DATAW-1:0]  rsp_data_out;
    wire [NUM_REQS-1:0]                 rsp_ready_out;

    wire [NUM_BANKS-1:0][NUM_REQS-1:0] bank_rsp_targets;
    wire [NUM_REQS-1:0][NUM_BANKS-1:0] bank_rsp_req_ready;

    for (genvar bank_id = 0; bank_id < NUM_BANKS; ++bank_id) begin : g_bank_rsp_targets
        for (genvar req_id = 0; req_id < NUM_REQS; ++req_id) begin : g_bank_rsp_target
            assign bank_rsp_targets[bank_id][req_id] = (per_bank_rsp_idx[bank_id] == REQ_SEL_WIDTH'(req_id))
                                                    || per_bank_rsp_meta[bank_id][req_id];
        end
    end

    for (genvar req_id = 0; req_id < NUM_REQS; ++req_id) begin : g_rsp_arb
        wire [NUM_BANKS-1:0] arb_valid_in;
        wire [NUM_BANKS-1:0][RSP_DATAW-1:0] arb_data_in;
        wire [NUM_BANKS-1:0] arb_ready_in;
        wire [0:0] arb_valid_out;
        wire [0:0][RSP_DATAW-1:0] arb_data_out;

        for (genvar bank_id = 0; bank_id < NUM_BANKS; ++bank_id) begin : g_rsp_arb_inputs
            wire [TAG_WIDTH-1:0] rsp_tag = bank_rsp_targets[bank_id][req_id] && per_bank_rsp_meta[bank_id][req_id]
                                         ? per_bank_rsp_meta[bank_id][DUP_MASK_WIDTH + req_id * TAG_WIDTH +: TAG_WIDTH]
                                         : per_bank_rsp_tag[bank_id];
            assign arb_valid_in[bank_id] = per_bank_rsp_valid[bank_id] && bank_rsp_targets[bank_id][req_id];
            assign arb_data_in[bank_id] = {per_bank_rsp_data[bank_id], rsp_tag};
            assign bank_rsp_req_ready[req_id][bank_id] = arb_ready_in[bank_id];
        end

        VX_stream_arb #(
            .NUM_INPUTS  (NUM_BANKS),
            .NUM_OUTPUTS (1),
            .DATAW       (RSP_DATAW),
            .ARBITER     ("P"),
            .OUT_BUF     (OUT_BUF)
        ) rsp_arb (
            .clk       (clk),
            .reset     (reset),
            .valid_in  (arb_valid_in),
            .data_in   (arb_data_in),
            .ready_in  (arb_ready_in),
            .valid_out (arb_valid_out),
            .data_out  (arb_data_out),
            .ready_out (rsp_ready_out[req_id]),
            `UNUSED_PIN (sel_out)
        );

        assign rsp_valid_out[req_id] = arb_valid_out[0];
        assign rsp_data_out[req_id] = arb_data_out[0];
    end

    for (genvar bank_id = 0; bank_id < NUM_BANKS; ++bank_id) begin : g_bank_rsp_ready
        wire [NUM_REQS-1:0] bank_rsp_req_ready_mask;
        for (genvar req_id = 0; req_id < NUM_REQS; ++req_id) begin : g_bank_rsp_req_ready_mask
            assign bank_rsp_req_ready_mask[req_id] = bank_rsp_req_ready[req_id][bank_id];
        end
        assign per_bank_rsp_ready[bank_id] = &(~bank_rsp_targets[bank_id] | bank_rsp_req_ready_mask);
    end

    for (genvar i = 0; i < NUM_REQS; ++i) begin : g_mem_bus_if
        assign mem_bus_if[i].rsp_valid = rsp_valid_out[i];
        assign mem_bus_if[i].rsp_data  = rsp_data_out[i];
        assign rsp_ready_out[i] = mem_bus_if[i].rsp_ready;
    end

`ifdef PERF_ENABLE
    // per cycle: reads, writes
    wire [`CLOG2(NUM_REQS+1)-1:0] perf_reads_per_cycle;
    wire [`CLOG2(NUM_REQS+1)-1:0] perf_writes_per_cycle;
    wire [`CLOG2(NUM_REQS+1)-1:0] perf_crsp_stall_per_cycle;

    wire [NUM_REQS-1:0] perf_reads_per_req_in, perf_writes_per_req_in;
    wire [NUM_REQS-1:0] perf_reads_per_req, perf_writes_per_req;
    wire [NUM_REQS-1:0] perf_crsp_stall_per_req = rsp_valid_out & ~rsp_ready_out;

    for (genvar i = 0; i < NUM_REQS; ++i) begin : g_perf_req
        assign perf_reads_per_req_in[i] = mem_bus_if[i].req_valid && mem_bus_if[i].req_ready && ~mem_bus_if[i].req_data.rw;
        assign perf_writes_per_req_in[i] = mem_bus_if[i].req_valid && mem_bus_if[i].req_ready && mem_bus_if[i].req_data.rw;
    end

    `BUFFER(perf_reads_per_req, perf_reads_per_req_in);
    `BUFFER(perf_writes_per_req, perf_writes_per_req_in);

    `POP_COUNT(perf_reads_per_cycle, perf_reads_per_req);
    `POP_COUNT(perf_writes_per_cycle, perf_writes_per_req);
    `POP_COUNT(perf_crsp_stall_per_cycle, perf_crsp_stall_per_req);

    reg [PERF_CTR_BITS-1:0] perf_reads;
    reg [PERF_CTR_BITS-1:0] perf_writes;
    reg [PERF_CTR_BITS-1:0] perf_crsp_stalls;

    always @(posedge clk) begin
        if (reset) begin
            perf_reads       <= '0;
            perf_writes      <= '0;
            perf_crsp_stalls <= '0;
        end else begin
            perf_reads       <= perf_reads  + PERF_CTR_BITS'(perf_reads_per_cycle);
            perf_writes      <= perf_writes + PERF_CTR_BITS'(perf_writes_per_cycle);
            perf_crsp_stalls <= perf_crsp_stalls + PERF_CTR_BITS'(perf_crsp_stall_per_cycle);
        end
    end

    assign lmem_perf.reads       = perf_reads;
    assign lmem_perf.writes      = perf_writes;
    assign lmem_perf.bank_stalls = perf_collisions;
    assign lmem_perf.crsp_stalls = perf_crsp_stalls;

`endif

`ifdef DBG_TRACE_MEM

    wire [NUM_BANKS-1:0][TAG_WIDTH-UUID_WIDTH-1:0] per_bank_req_tag_value;
    wire [NUM_BANKS-1:0][`UP(UUID_WIDTH)-1:0] per_bank_req_uuid;

    wire [NUM_BANKS-1:0][TAG_WIDTH-UUID_WIDTH-1:0] per_bank_rsp_tag_value;
    wire [NUM_BANKS-1:0][`UP(UUID_WIDTH)-1:0] per_bank_rsp_uuid;

    for (genvar i = 0; i < NUM_BANKS; ++i) begin : g_per_bank_req_uuid
        assign per_bank_req_tag_value[i] = per_bank_req_tag[i][TAG_WIDTH-UUID_WIDTH-1:0];
        assign per_bank_rsp_tag_value[i] = per_bank_rsp_tag[i][TAG_WIDTH-UUID_WIDTH-1:0];
        if (UUID_WIDTH != 0) begin : g_uuid
            assign per_bank_req_uuid[i] = per_bank_req_tag[i][TAG_WIDTH-1 -: UUID_WIDTH];
            assign per_bank_rsp_uuid[i] = per_bank_rsp_tag[i][TAG_WIDTH-1 -: UUID_WIDTH];
        end else begin : g_no_uuid
            assign per_bank_req_uuid[i] = 0;
            assign per_bank_rsp_uuid[i] = 0;
        end
    end

    for (genvar i = 0; i < NUM_REQS; ++i) begin : g_req_trace
        always @(posedge clk) begin
            if (mem_bus_if[i].req_valid && mem_bus_if[i].req_ready) begin
                if (mem_bus_if[i].req_data.rw) begin
                    `TRACE(2, ("%t: %s core-wr-req[%0d]: addr=0x%0h, byteen=0x%h, data=0x%h, tag=0x%0h (#%0d)\n",
                        $time, INSTANCE_ID, i, mem_bus_if[i].req_data.addr, mem_bus_if[i].req_data.byteen, mem_bus_if[i].req_data.data, mem_bus_if[i].req_data.tag.value, mem_bus_if[i].req_data.tag.uuid))
                end else begin
                    `TRACE(2, ("%t: %s core-rd-req[%0d]: addr=0x%0h, tag=0x%0h (#%0d)\n",
                        $time, INSTANCE_ID, i, mem_bus_if[i].req_data.addr, mem_bus_if[i].req_data.tag.value, mem_bus_if[i].req_data.tag.uuid))
                end
            end
            if (mem_bus_if[i].rsp_valid && mem_bus_if[i].rsp_ready) begin
                `TRACE(2, ("%t: %s core-rd-rsp[%0d]: data=0x%h, tag=0x%0h (#%0d)\n",
                    $time, INSTANCE_ID, i, mem_bus_if[i].rsp_data.data, mem_bus_if[i].rsp_data.tag.value, mem_bus_if[i].rsp_data.tag.uuid))
            end
        end
    end

    for (genvar i = 0; i < NUM_BANKS; ++i) begin : g_bank_trace
        always @(posedge clk) begin
            if (per_bank_req_valid[i] && per_bank_req_ready[i]) begin
                if (per_bank_req_rw[i]) begin
                    `TRACE(2, ("%t: %s bank-wr-req[%0d]: addr=0x%0h, byteen=0x%h, data=0x%h, tag=0x%0h (#%0d)\n",
                        $time, INSTANCE_ID, i, per_bank_req_addr[i], per_bank_req_byteen[i], per_bank_req_data[i], per_bank_req_tag_value[i], per_bank_req_uuid[i]))
                end else begin
                    `TRACE(2, ("%t: %s bank-rd-req[%0d]: addr=0x%0h, tag=0x%0h (#%0d)\n",
                        $time, INSTANCE_ID, i, per_bank_req_addr[i], per_bank_req_tag_value[i], per_bank_req_uuid[i]))
                end
            end
            if (per_bank_rsp_valid[i] && per_bank_rsp_ready[i]) begin
                `TRACE(2, ("%t: %s bank-rd-rsp[%0d]: data=0x%h, tag=0x%0h (#%0d)\n",
                    $time, INSTANCE_ID, i, per_bank_rsp_data[i], per_bank_rsp_tag_value[i], per_bank_rsp_uuid[i]))
            end
        end
    end

`endif

endmodule
