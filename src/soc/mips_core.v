`default_nettype none

module mips_core #(
    parameter RESET_PC = 32'h8000_0000,
    parameter integer ICACHE_INDEX_BITS = 5
)(
    input  wire        clk,
    input  wire        reset,

    output reg         if_bus_valid = 1'b0,
    output reg  [31:0] if_bus_addr = 32'b0,
    input  wire [31:0] if_bus_rdata,
    input  wire        if_bus_ready,

    output reg         bus_valid = 1'b0,
    output reg         bus_write = 1'b0,
    output reg  [1:0]  bus_size = 2'b10,
    output reg  [31:0] bus_addr = 32'b0,
    output reg  [31:0] bus_wdata = 32'b0,
    input  wire [31:0] bus_rdata,
    input  wire        bus_ready,

    output wire        store_bus_valid,
    output wire [1:0]  store_bus_size,
    output wire [31:0] store_bus_addr,
    output wire [31:0] store_bus_wdata,
    input  wire        store_bus_accept,
    input  wire        store_bus_busy,

    output reg  [31:0] debug_wb_pc = 32'b0,
    output reg  [3:0]  debug_wb_rf_wen = 4'b0,
    output reg  [4:0]  debug_wb_rf_wnum = 5'b0,
    output reg  [31:0] debug_wb_rf_wdata = 32'b0,
    output wire [31:0] debug_pc
`ifdef SIMULATION
    ,
    output wire [2:0]  debug_bus_owner,
    output wire        debug_cache_init_active,
    output wire        debug_if_bus_valid,
    output wire        debug_fetch_issue_wants,
    output wire        debug_fetch_issue_hit,
    output wire        debug_fetch_issue_dual_hit,
    output wire        debug_pair_issue,
    output wire        debug_dcache_mem_hit,
    output wire        debug_mem_stage_needs_bus,
    output wire        debug_mem_stall,
    output wire        debug_load_use_hazard,
    output wire        debug_mul_hazard,
    output wire        debug_control_taken_now,
    output wire        debug_control_pred_miss_now,
    output wire        debug_icache_miss_complete,
    output wire        debug_dcache_load_miss_complete,
    output wire        debug_dcache_prefetch_complete,
    output wire [31:2] debug_dcache_mem_addr,
    output wire        debug_dcache_mem_way,
    output wire [31:2] debug_dcache_fill_addr,
    output wire        debug_dcache_fill_way,
    output wire        debug_dcache_store_update,
    output wire        debug_mem_store_complete,
    output wire        debug_dcache_silent_store,
    output wire        debug_mmio_or_base_load_complete,
    output wire        debug_mul_issue,
    output wire        debug_storeq_full_stall,
    output wire        debug_storeq_load_forward,
    output wire        debug_storeq_load_block,
    output wire        debug_storeq_drain_complete,
    output wire        debug_storeq_enqueue,
    output wire [1:0]  debug_storeq_count,
    output wire        debug_branch_resolved,
    output wire        debug_branch_pred_taken,
    output wire        debug_branch_pred_hit,
    output wire        debug_branch_unpred_taken,
    output wire        debug_control_ex_dependency,
    output wire        debug_fetch_ahead_empty_opportunity,
    output wire        debug_fetch_ahead_buffered_opportunity,
    output wire        debug_dcache_no_allocate_mode,
    output wire        debug_dcache_direct_issue,
    output wire        debug_dcache_no_allocate_complete,
    output wire [3:0]  debug_cycle_reason,
    output wire        debug_if_id_valid,
    output wire [31:0] debug_if_id_pc,
    output wire [31:0] debug_if_id_rs_payload,
    output wire [31:0] debug_id_control_rs_value,
    output wire        debug_control_ex_hazard,
    output wire        debug_control_mem_hazard,
    output wire        debug_control_wb_hazard,
    output wire        debug_fetch_buf_take,
    output wire        debug_fetch_response_take,
    output wire        debug_mem_wb_valid,
    output wire [4:0]  debug_mem_wb_addr,
    output wire [31:0] debug_mem_wb_data,
    output reg         debug_trace_issue_valid = 1'b0,
    output reg  [31:0] debug_trace_issue_pc = 32'b0,
    output reg  [31:0] debug_trace_issue_inst = 32'b0,
    output reg         debug_trace_secondary_issue_valid = 1'b0,
    output reg  [31:0] debug_trace_secondary_issue_pc = 32'b0,
    output reg  [31:0] debug_trace_secondary_issue_inst = 32'b0,
    output reg         debug_trace_mem_valid = 1'b0,
    output reg  [31:0] debug_trace_mem_addr = 32'b0,
    output reg         debug_trace_mem_write = 1'b0,
    output reg  [1:0]  debug_trace_mem_size = 2'b0,
    output reg         debug_trace_mem_cacheable = 1'b0
`endif
);

localparam SIZE_BYTE = 2'b00;
localparam SIZE_WORD = 2'b10;

localparam BUS_NONE = 3'd0;
localparam BUS_FUSED = 3'd1;
localparam BUS_MEM  = 3'd2;
localparam BUS_DCPF = 3'd3;

localparam integer ICACHE_LINES = (1 << ICACHE_INDEX_BITS);
localparam integer ICACHE_TAG_LSB = ICACHE_INDEX_BITS + 2;
localparam integer DCACHE_INDEX_BITS = 16;
localparam integer DCACHE_LINES = (1 << DCACHE_INDEX_BITS);
localparam integer DCACHE_TAG_LSB = DCACHE_INDEX_BITS + 3;
localparam integer DCACHE_TAG_MSB = 21;
localparam integer DCACHE_TAG_BITS = DCACHE_TAG_MSB - DCACHE_TAG_LSB + 1;
localparam integer DCACHE_META_BITS = DCACHE_TAG_BITS + 2;
localparam DCACHE_NO_ALLOCATE_ENABLE = 1'b1;
localparam [8:0] DCACHE_NO_ALLOCATE_MISS_THRESHOLD = 9'd192;
localparam [13:0] DCACHE_NO_ALLOCATE_LOADS = 14'd16383;
localparam [31:0] CACHEABLE_LOW = 32'h8010_0000;
localparam [31:0] CACHEABLE_HIGH = 32'h8080_0000;
localparam DCACHE_PREFETCH_ENABLE = 1'b1;

reg [31:0] gpr [0:31];

reg [2:0]  bus_owner;
reg [31:0] if_req_pc;
reg [31:0] fetch_pc;
wire        fetch_buf_valid;
wire [31:0] fetch_buf_pc;
wire [31:0] fetch_buf_inst;
wire        fetch_spill_valid;
wire [31:0] fetch_spill_pc;
wire [31:0] fetch_spill_inst;
wire [2:0]  fetch_queue_count;
reg [31:0] icache_data [0:ICACHE_LINES-1];
reg [31:ICACHE_TAG_LSB] icache_tag [0:ICACHE_LINES-1];
reg [ICACHE_LINES-1:0] icache_valid;
reg        icache_resp_valid;
reg [31:0] icache_resp_pc;
reg [31:0] icache_resp_inst;
reg        icache_resp_second_valid;
reg [31:0] icache_resp_second_pc;
reg [31:0] icache_resp_second_inst;
reg        icache_invalidate_valid;
reg [ICACHE_INDEX_BITS-1:0] icache_invalidate_index;
reg [31:ICACHE_TAG_LSB] icache_invalidate_tag;
reg        icache_init_active;
reg [ICACHE_INDEX_BITS-1:0] icache_init_index;
reg        dcache_init_active;
reg [DCACHE_INDEX_BITS-1:0] dcache_init_index;
wire       cache_init_active = icache_init_active || dcache_init_active;
wire [31:0] dcache_ram_read_way0_low;
wire [31:0] dcache_ram_read_way0_high;
wire [DCACHE_META_BITS-1:0] dcache_ram_read_meta;
wire [DCACHE_META_BITS-1:0] dcache_early_ex_meta_ram;
wire       dcache_meta_write_en;
wire [DCACHE_INDEX_BITS-1:0] dcache_meta_write_addr;
wire [DCACHE_META_BITS-1:0] dcache_meta_write_data;
`ifdef SIMULATION
reg        dcache_lookup_valid;
reg [DCACHE_INDEX_BITS-1:0] dcache_lookup_index;
reg        dcache_lookup_mismatch_reported;
`endif
reg        dcache_forward_pending_hit_way0;
reg        dcache_forward_pending_hit_way1;
reg        dcache_forward_applied_hit_way0;
reg        dcache_forward_applied_hit_way1;
reg        dcache_forward_pending_tag_match;
reg        dcache_forward_pending_word_hit;
reg        dcache_forward_applied_tag_match;
reg        dcache_forward_applied_word_hit;
reg        dcache_update_pending_valid;
reg [DCACHE_INDEX_BITS-1:0] dcache_update_pending_index;
reg        dcache_update_pending_way;
reg        dcache_update_pending_word;
reg [63:0] dcache_update_pending_data;
reg [DCACHE_TAG_BITS-1:0] dcache_update_pending_tag;
reg [1:0]  dcache_update_pending_valid_bits;
reg [63:0] dcache_update_applied_data;
reg [1:0]  dcache_update_applied_valid_bits;
reg        dcache_update_deferred_valid;
reg [DCACHE_INDEX_BITS-1:0] dcache_update_deferred_index;
reg        dcache_update_deferred_way;
reg        dcache_update_deferred_word;
reg [63:0] dcache_update_deferred_data;
reg [DCACHE_TAG_BITS-1:0] dcache_update_deferred_tag;
reg [1:0]  dcache_update_deferred_valid_bits;
reg        dcache_update_deferred_demand;
reg        dcache_fused_invalidate_valid;
reg        dcache_fused_invalidate_decode;
reg [31:2] dcache_fused_invalidate_ex_addr;
reg [31:2] dcache_fused_invalidate_decode_addr;
reg        dcache_prefetch_valid;
reg [31:0] dcache_prefetch_addr;
reg [1:0]  dcache_prefetch_bits;
reg        dcache_prefetch_way;
reg [63:0] dcache_prefetch_data;
reg [1:0]  dcache_prefetch_active_bits;
reg        dcache_prefetch_active_way;
reg [63:0] dcache_prefetch_active_data;
reg        dcache_prefetch_killed;
reg        dcache_prefetch_stream_seed;
reg        dcache_prefetch_active_stream;
reg        dcache_stream_request_valid;
reg [31:0] dcache_stream_request_addr;
reg        dcache_stream_valid;
reg        dcache_stream_proven;
reg [5:0]  dcache_stream_proven_age;
reg [31:0] dcache_stream_addr;
reg [31:0] dcache_stream_data;
reg        dcache_no_allocate_mode;
reg [13:0] dcache_no_allocate_remaining;
reg [7:0]  dcache_policy_loads;
reg [7:0]  dcache_policy_misses;
reg        dcache_policy_high_window;

reg        redirect_pending;
reg [31:0] redirect_target;
reg [31:0] redirect_delay_pc;
reg        control_redirect_valid;
reg [31:0] control_redirect_target;
reg        recent_fetch_pair_valid;
reg [31:0] recent_fetch_pair_pc0;
reg [31:0] recent_fetch_pair_inst0;
reg [31:0] recent_fetch_pair_pc1;
reg [31:0] recent_fetch_pair_inst1;
reg        branch_bundle_predictor_valid;
reg [31:0] branch_bundle_predictor_pc;
reg [4:0]  branch_bundle_predictor_rs;
reg [4:0]  branch_bundle_predictor_compare_reg;
reg [31:0] branch_bundle_predictor_compare_value;
reg [31:0] branch_bundle_predictor_delay_inst;
reg [31:0] branch_bundle_predictor_target_pc;
reg [31:0] branch_bundle_predictor_target_inst;
reg [31:0] branch_bundle_predictor_target_next_inst;
reg        branch_bundle_recover_pending;

reg        if_id_valid;
reg [31:0] if_id_pc;
reg [31:0] if_id_inst;
reg [31:0] if_id_rs_gpr_value;
reg [31:0] if_id_rt_gpr_value;
reg        if_id_pred_taken;
reg        if_id_is_control;

reg        id_ex_valid;
reg [31:0] id_ex_pc;
reg [5:0]  id_ex_op;
reg [5:0]  id_ex_func;
reg [4:0]  id_ex_rs;
reg [4:0]  id_ex_rt;
reg [31:0] id_ex_rs_value;
reg [31:0] id_ex_rt_value;
reg        id_ex_rs_from_pair_mem;
reg        id_ex_rt_from_pair_mem;
reg        id_ex_rs_from_ex_mem_alu;
reg        id_ex_rt_from_ex_mem_alu;
reg        id_ex_rs_from_ex_mem_load;
reg        id_ex_rt_from_ex_mem_load;
reg        id_ex_rs_from_mul_prod;
reg [4:0]  id_ex_sa;
reg [15:0] id_ex_imm;
reg        id_ex_wb_en;
reg [4:0]  id_ex_wb_addr;
reg        id_ex_mem_read;
reg        id_ex_mem_write;
reg [1:0]  id_ex_mem_size;
reg        id_ex_mem_signed;

reg        ex_mem_valid;
reg [31:0] ex_mem_pc;
reg        ex_mem_wb_en;
reg [4:0]  ex_mem_wb_addr;
reg [31:0] ex_mem_wb_data;
reg        ex_mem_mem_read;
reg        ex_mem_mem_write;
reg [1:0]  ex_mem_mem_size;
reg        ex_mem_mem_signed;
reg [31:0] ex_mem_mem_addr;
reg [31:0] ex_mem_store_data;
reg [4:0]  ex_mem_store_rt;
reg        ex_mem_no_allocate;

reg        mem_active;
reg [1:0]  storeq_count;
(* max_fanout = 16 *) reg storeq_head;
reg [31:0] storeq_addr0;
reg [31:0] storeq_data0;
reg [1:0]  storeq_size0;
reg [31:0] storeq_addr1;
reg [31:0] storeq_data1;
reg [1:0]  storeq_size1;

reg        fused_load_pending;
reg        fused_load_has_store;
reg        decode_fused_pair_hint;
reg [31:0] fused_load_pc;
reg [31:0] fused_load_addr;
reg [4:0]  fused_load_wb_addr;
reg [1:0]  fused_load_size;
reg        fused_load_signed;
reg [31:0] fused_store_pending_addr;

reg        mem_wb_valid;
reg [31:0] mem_wb_pc;
reg        mem_wb_wb_en;
reg [4:0]  mem_wb_wb_addr;
reg [31:0] mem_wb_wb_data;

reg        pair_ex_valid;
reg [31:0] pair_ex_pc;
reg [5:0]  pair_ex_op;
reg [5:0]  pair_ex_func;
reg [4:0]  pair_ex_rs;
reg [4:0]  pair_ex_rt;
reg [31:0] pair_ex_rs_value;
reg [31:0] pair_ex_rt_value;
reg [4:0]  pair_ex_sa;
reg [15:0] pair_ex_imm;
reg [4:0]  pair_ex_wb_addr;
reg        pair_ex_supersedes_mul;
reg        pair_ex_chain_rs;
reg        pair_ex_chain_rt;
reg        pair_mem_valid;
reg [31:0] pair_mem_pc;
reg [4:0]  pair_mem_wb_addr;
reg [31:0] pair_mem_wb_data;
reg        pair_mem_supersedes_mul;
reg        pair_wb_valid;
reg [31:0] pair_wb_pc;
reg [4:0]  pair_wb_addr;
reg [31:0] pair_wb_data;

wire [5:0] id_op    = if_id_inst[31:26];
wire [4:0] id_rs    = if_id_inst[25:21];
wire [4:0] id_rt    = if_id_inst[20:16];
wire [4:0] id_rd    = if_id_inst[15:11];
wire [4:0] id_sa    = if_id_inst[10:6];
wire [5:0] id_func  = if_id_inst[5:0];
wire [15:0] id_imm  = if_id_inst[15:0];
wire id_is_control_encoding =
    (id_op == 6'b000000 && (id_func == 6'b001000 || id_func == 6'b001001)) ||
    id_op == 6'b000001 || id_op == 6'b000010 || id_op == 6'b000011 ||
    id_op == 6'b000100 || id_op == 6'b000101 || id_op == 6'b000110 ||
    id_op == 6'b000111;
wire id_control_uses_rs = id_is_control_encoding &&
                          id_op != 6'b000010 && id_op != 6'b000011;
wire id_control_uses_rt = id_op == 6'b000100 || id_op == 6'b000101;

wire [5:0] ex_op    = id_ex_op;
wire [5:0] ex_func  = id_ex_func;

reg id_uses_rs;
reg id_uses_rt;
reg id_wb_en;
reg [4:0] id_wb_addr;
reg id_mem_read;
reg id_mem_write;
reg [1:0] id_mem_size;
reg id_mem_signed;
reg id_branch_taken;
reg [31:0] id_branch_target;

wire [31:0] id_rs_gpr = if_id_rs_gpr_value;
wire [31:0] id_rt_gpr = if_id_rt_gpr_value;
reg [31:0] id_rs_value;
reg [31:0] id_rt_value;
reg [31:0] id_rs_nonfused_value;
reg [31:0] id_control_rs_value;
reg [31:0] id_control_rt_value;

wire [31:0] ex_imm_sext = {{16{id_ex_imm[15]}}, id_ex_imm};
wire [31:0] ex_imm_zext = {16'b0, id_ex_imm};

reg [31:0] ex_rs_value;
reg [31:0] ex_rt_value;
reg [31:0] ex_alu_result;
wire [31:0] ex_registered_alu_result;
reg [31:0] ex_store_data;
wire [31:0] mem_store_data;
wire [31:0] ex_addr_result = ex_rs_value + ex_imm_sext;

reg [31:0] pair_ex_rs_forwarded;
reg [31:0] pair_ex_rt_forwarded;
reg [31:0] pair_ex_alu_result;
reg [31:0] decode_alu_load_result;

wire signed [31:0] ex_rs_signed_base = ex_rs_value;
wire signed [31:0] ex_rt_signed_base = ex_rt_value;

wire id_ex_is_mul = id_ex_valid && ex_op == 6'b011100;

wire        mul_stage_valid;
wire [4:0]  mul_stage_wb_addr;
wire [31:0] mul_stage_data;
wire        mul_prod_valid;
wire [4:0]  mul_prod_wb_addr;
wire [31:0] mul_prod_data;
wire        mul_wb_valid;
wire [31:0] mul_wb_pc;
wire [4:0]  mul_wb_addr;
wire [31:0] mul_wb_data;
wire        mul_wb_writes_now;
wire        mul_pipe_block;
wire        mul_issue_accept;

wire [DCACHE_INDEX_BITS-1:0] dcache_mem_index = ex_mem_mem_addr[DCACHE_TAG_LSB-1:3];
wire [DCACHE_TAG_BITS-1:0] dcache_mem_tag =
    ex_mem_mem_addr[DCACHE_TAG_MSB:DCACHE_TAG_LSB];
wire dcache_mem_word = ex_mem_mem_addr[2];
wire dcache_mem_cacheable = ex_mem_mem_addr >= 32'h8040_0000 && ex_mem_mem_addr < 32'h8080_0000;
`ifdef SIMULATION
wire dcache_lookup_mismatch =
    ex_mem_valid && (ex_mem_mem_read || ex_mem_mem_write) && dcache_mem_cacheable &&
    (!dcache_lookup_valid || dcache_lookup_index != dcache_mem_index);
`endif
wire [63:0] dcache_read_data_way0 =
    dcache_forward_pending_hit_way0 ? dcache_update_pending_data :
    dcache_forward_applied_hit_way0 ? dcache_update_applied_data :
    {dcache_ram_read_way0_high, dcache_ram_read_way0_low};
wire [1:0] dcache_read_valid_way0 =
    dcache_forward_pending_hit_way0 ? dcache_update_pending_valid_bits :
    dcache_forward_applied_hit_way0 ? dcache_update_applied_valid_bits :
    dcache_ram_read_meta[1:0];
wire [DCACHE_TAG_BITS-1:0] dcache_ram_read_tag =
    dcache_ram_read_meta[DCACHE_META_BITS-1:2];
wire dcache_ram_tag_match_way0 =
    (|dcache_ram_read_meta[1:0]) && dcache_ram_read_tag == dcache_mem_tag;
wire dcache_mem_tag_match_way0 =
    dcache_forward_pending_hit_way0 ? dcache_forward_pending_tag_match :
    dcache_forward_applied_hit_way0 ? dcache_forward_applied_tag_match :
                                       dcache_ram_tag_match_way0;
wire dcache_mem_word_hit_way0 =
    dcache_forward_pending_hit_way0 ? dcache_forward_pending_word_hit :
    dcache_forward_applied_hit_way0 ? dcache_forward_applied_word_hit :
    dcache_ram_tag_match_way0 && dcache_read_valid_way0[dcache_mem_word];
wire dcache_mem_selected_way = 1'b0;
wire [1:0] dcache_mem_valid_bits = dcache_read_valid_way0;
wire [63:0] dcache_read_data = dcache_read_data_way0;
wire dcache_mem_tag_match = dcache_mem_tag_match_way0;
wire dcache_mem_hit = ex_mem_valid && ex_mem_mem_read && !ex_mem_no_allocate &&
                      dcache_mem_cacheable &&
                      dcache_mem_word_hit_way0;
wire [31:0] dcache_mem_word_data =
    dcache_mem_word ? dcache_read_data[63:32] : dcache_read_data[31:0];
wire dcache_stream_target_load =
    ex_mem_valid && ex_mem_mem_read && !ex_mem_no_allocate &&
    dcache_mem_cacheable;
wire dcache_stream_buffer_hit =
    dcache_stream_target_load && dcache_stream_valid &&
    dcache_stream_addr[31:2] == ex_mem_mem_addr[31:2];
wire dcache_stream_response_hit =
    dcache_stream_target_load && bus_valid && bus_ready &&
    bus_owner == BUS_DCPF && dcache_prefetch_active_stream &&
    !dcache_prefetch_killed && bus_addr[31:2] == ex_mem_mem_addr[31:2];
wire dcache_stream_hit =
    dcache_stream_buffer_hit || dcache_stream_response_hit;
wire [31:0] dcache_stream_hit_data =
    dcache_stream_response_hit ? bus_rdata : dcache_stream_data;
wire dcache_store_hit = ex_mem_valid && ex_mem_mem_write && dcache_mem_cacheable &&
                        dcache_mem_word_hit_way0;
wire [31:0] dcache_store_byte_word =
    (ex_mem_mem_addr[1:0] == 2'b00) ? {dcache_mem_word_data[31:8], mem_store_data[7:0]} :
    (ex_mem_mem_addr[1:0] == 2'b01) ? {dcache_mem_word_data[31:16], mem_store_data[7:0], dcache_mem_word_data[7:0]} :
    (ex_mem_mem_addr[1:0] == 2'b10) ? {dcache_mem_word_data[31:24], mem_store_data[7:0], dcache_mem_word_data[15:0]} :
                                      {mem_store_data[7:0], dcache_mem_word_data[23:0]};
wire [31:0] dcache_store_word_data =
    (ex_mem_mem_size == SIZE_BYTE) ? dcache_store_byte_word : mem_store_data;
wire [63:0] dcache_store_line_data =
    dcache_mem_word ? {dcache_store_word_data, dcache_read_data[31:0]} :
                      {dcache_read_data[63:32], dcache_store_word_data};
wire dcache_store_cache_candidate =
    ex_mem_valid && ex_mem_mem_write && dcache_mem_cacheable &&
    (dcache_store_hit || ex_mem_mem_size == SIZE_WORD);
wire storeq_valid0 = storeq_count != 2'd0;
wire storeq_valid1 = storeq_count >= 2'd2;
wire storeq_full = storeq_count == 2'd2;
wire [2:0] storeq_reserved_count =
    {1'b0, storeq_count} +
    ((fused_load_pending && fused_load_has_store) ? 3'd1 : 3'd0) +
    (decode_fused_pair_hint ? 3'd1 : 3'd0);
wire [31:0] storeq_front_addr = storeq_head ? storeq_addr1 : storeq_addr0;
wire [31:0] storeq_front_data = storeq_head ? storeq_data1 : storeq_data0;
wire [1:0] storeq_front_size = storeq_head ? storeq_size1 : storeq_size0;
wire [31:0] storeq_back_addr = storeq_head ? storeq_addr0 : storeq_addr1;
wire [31:0] storeq_back_data = storeq_head ? storeq_data0 : storeq_data1;
wire [1:0] storeq_back_size = storeq_head ? storeq_size0 : storeq_size1;
assign store_bus_valid = storeq_valid0;
assign store_bus_size = storeq_front_size;
assign store_bus_addr = storeq_front_addr;
assign store_bus_wdata = storeq_front_data;
wire storeq_drain_complete = store_bus_valid && store_bus_accept;
wire storeq_same_word0 =
    storeq_valid0 && storeq_front_addr[31:2] == ex_mem_mem_addr[31:2];
wire storeq_same_byte0 =
    storeq_same_word0 && storeq_front_addr[1:0] == ex_mem_mem_addr[1:0];
wire storeq_same_word1 =
    storeq_valid1 && storeq_back_addr[31:2] == ex_mem_mem_addr[31:2];
wire storeq_same_byte1 =
    storeq_same_word1 && storeq_back_addr[1:0] == ex_mem_mem_addr[1:0];
wire storeq_front_word_match =
    storeq_same_word0 && storeq_front_size == SIZE_WORD;
wire storeq_back_word_match =
    storeq_same_word1 && storeq_back_size == SIZE_WORD;
wire storeq_load_word_forward =
    ex_mem_valid && ex_mem_mem_read && ex_mem_mem_size == SIZE_WORD &&
    (storeq_back_word_match || storeq_front_word_match);
wire storeq_load_byte_forward =
    ex_mem_valid && ex_mem_mem_read && ex_mem_mem_size == SIZE_BYTE &&
    ((storeq_back_word_match ||
      (storeq_same_byte1 && storeq_back_size == SIZE_BYTE)) ||
     (storeq_front_word_match ||
      (storeq_same_byte0 && storeq_front_size == SIZE_BYTE)));
wire storeq_front_byte_overlay =
    ex_mem_valid && ex_mem_mem_read && storeq_same_word0 &&
    storeq_front_size == SIZE_BYTE && !storeq_back_word_match;
wire storeq_back_byte_overlay =
    ex_mem_valid && ex_mem_mem_read && storeq_same_word1 &&
    storeq_back_size == SIZE_BYTE;
wire [3:0] storeq_front_byte_mask =
    storeq_front_byte_overlay ? (4'b0001 << storeq_front_addr[1:0]) : 4'b0000;
wire [3:0] storeq_back_byte_mask =
    storeq_back_byte_overlay ? (4'b0001 << storeq_back_addr[1:0]) : 4'b0000;
wire [3:0] storeq_word_overlay_mask =
    storeq_front_byte_mask | storeq_back_byte_mask;
wire [31:0] storeq_word_overlay_data = {
    storeq_back_byte_mask[3] ? storeq_back_data[7:0] : storeq_front_data[7:0],
    storeq_back_byte_mask[2] ? storeq_back_data[7:0] : storeq_front_data[7:0],
    storeq_back_byte_mask[1] ? storeq_back_data[7:0] : storeq_front_data[7:0],
    storeq_back_byte_mask[0] ? storeq_back_data[7:0] : storeq_front_data[7:0]
};
wire [7:0] storeq_load_byte =
    (storeq_same_byte1 && storeq_back_size == SIZE_BYTE) ?
        storeq_back_data[7:0] :
    (storeq_same_word1 &&
     storeq_back_size == SIZE_WORD && ex_mem_mem_addr[1:0] == 2'b00) ?
        storeq_back_data[7:0] :
    (storeq_same_word1 &&
     storeq_back_size == SIZE_WORD && ex_mem_mem_addr[1:0] == 2'b01) ?
        storeq_back_data[15:8] :
    (storeq_same_word1 &&
     storeq_back_size == SIZE_WORD && ex_mem_mem_addr[1:0] == 2'b10) ?
        storeq_back_data[23:16] :
    (storeq_same_word1 && storeq_back_size == SIZE_WORD) ?
        storeq_back_data[31:24] :
    (storeq_same_byte0 && storeq_front_size == SIZE_BYTE) ?
        storeq_front_data[7:0] :
    (ex_mem_mem_addr[1:0] == 2'b00) ? storeq_front_data[7:0] :
    (ex_mem_mem_addr[1:0] == 2'b01) ? storeq_front_data[15:8] :
    (ex_mem_mem_addr[1:0] == 2'b10) ? storeq_front_data[23:16] :
                                      storeq_front_data[31:24];
wire [31:0] storeq_load_word_base =
    storeq_back_word_match ? storeq_back_data :
    storeq_front_word_match ? storeq_front_data :
    dcache_stream_hit ? dcache_stream_hit_data :
    dcache_mem_hit ? dcache_mem_word_data : bus_rdata;
wire [31:0] mem_load_word = {
    storeq_word_overlay_mask[3] ? storeq_word_overlay_data[31:24] :
                                  storeq_load_word_base[31:24],
    storeq_word_overlay_mask[2] ? storeq_word_overlay_data[23:16] :
                                  storeq_load_word_base[23:16],
    storeq_word_overlay_mask[1] ? storeq_word_overlay_data[15:8] :
                                  storeq_load_word_base[15:8],
    storeq_word_overlay_mask[0] ? storeq_word_overlay_data[7:0] :
                                  storeq_load_word_base[7:0]
};
wire [31:0] storeq_bus_merged_word = {
    storeq_word_overlay_mask[3] ? storeq_word_overlay_data[31:24] :
                                  bus_rdata[31:24],
    storeq_word_overlay_mask[2] ? storeq_word_overlay_data[23:16] :
                                  bus_rdata[23:16],
    storeq_word_overlay_mask[1] ? storeq_word_overlay_data[15:8] :
                                  bus_rdata[15:8],
    storeq_word_overlay_mask[0] ? storeq_word_overlay_data[7:0] :
                                  bus_rdata[7:0]
};
wire [7:0] mem_load_byte =
    storeq_load_byte_forward ? storeq_load_byte :
    (ex_mem_mem_addr[1:0] == 2'b00) ? mem_load_word[7:0] :
    (ex_mem_mem_addr[1:0] == 2'b01) ? mem_load_word[15:8] :
    (ex_mem_mem_addr[1:0] == 2'b10) ? mem_load_word[23:16] :
                                      mem_load_word[31:24];
wire [31:0] mem_load_value =
    (ex_mem_mem_size == SIZE_BYTE) ? {{24{ex_mem_mem_signed && mem_load_byte[7]}}, mem_load_byte} : mem_load_word;

wire mem_store_queueable = ex_mem_valid && ex_mem_mem_write && dcache_mem_cacheable;
wire mem_store_enqueue_complete = mem_store_queueable && (!storeq_full || storeq_drain_complete);
wire dcache_store_cache_complete =
    dcache_store_cache_candidate && mem_store_enqueue_complete;
wire mem_load_forward_complete =
    storeq_load_word_forward || storeq_load_byte_forward || dcache_stream_hit;
wire mem_direct_needs_bus =
    ex_mem_valid &&
    ((ex_mem_mem_write && !dcache_mem_cacheable) ||
     (ex_mem_mem_read && !dcache_mem_hit && !mem_load_forward_complete));
wire mem_stage_needs_bus =
    mem_direct_needs_bus;
wire mem_bus_completes = mem_direct_needs_bus && mem_active && bus_owner == BUS_MEM && bus_ready;
wire fused_load_response =
    fused_load_pending && bus_valid && bus_ready && bus_owner == BUS_FUSED;
wire storeq_enqueue_normal =
    !fused_load_response && mem_store_enqueue_complete;
wire [2:0] storeq_reserved_after_normal =
    storeq_reserved_count + (storeq_enqueue_normal ? 3'd1 : 3'd0) -
    (storeq_drain_complete ? 3'd1 : 3'd0);
wire storeq_can_reserve_fused = storeq_reserved_after_normal < 3'd2;
wire storeq_can_reserve_fused_without_hint =
    storeq_reserved_after_normal -
    (decode_fused_pair_hint ? 3'd1 : 3'd0) < 3'd2;
wire bus_free_after_ready = !bus_valid || bus_ready;
wire mem_completes =
    dcache_store_cache_complete || mem_store_enqueue_complete ||
    mem_load_forward_complete || dcache_mem_hit || mem_bus_completes;
wire mem_load_response_forward =
    mem_completes && ex_mem_valid && ex_mem_mem_read && ex_mem_wb_en &&
    ex_mem_wb_addr != 5'b0;
wire dcache_demand_miss_complete =
    mem_bus_completes && ex_mem_mem_read && dcache_mem_cacheable;
wire dcache_demand_complete =
    dcache_mem_hit || dcache_stream_hit || dcache_demand_miss_complete;
wire [8:0] dcache_policy_misses_next =
    {1'b0, dcache_policy_misses} +
    ((dcache_demand_miss_complete && !ex_mem_no_allocate) ? 9'd1 : 9'd0);
wire dcache_no_allocate_enter =
    DCACHE_NO_ALLOCATE_ENABLE && !dcache_no_allocate_mode &&
    dcache_demand_complete &&
    dcache_policy_loads == 8'hff && dcache_policy_high_window &&
    dcache_policy_misses_next >= DCACHE_NO_ALLOCATE_MISS_THRESHOLD;
wire mem_stall =
    (mem_store_queueable && storeq_full && !storeq_drain_complete) ||
    (mem_direct_needs_bus && !mem_bus_completes);
wire mem_blocks_fetch = mem_stall;

wire id_ex_load_cacheable =
    ex_addr_result >= 32'h8040_0000 && ex_addr_result < 32'h8080_0000;
wire id_ex_no_allocate_load =
    dcache_no_allocate_mode && id_ex_valid && id_ex_mem_read &&
    id_ex_load_cacheable;
wire load_to_store_data_fusion =
    if_id_valid && id_mem_write && id_ex_valid && id_ex_mem_read &&
    id_ex_wb_addr != 5'b0 && id_rt == id_ex_wb_addr &&
    id_rs != id_ex_wb_addr;
wire load_use_hazard =
    if_id_valid && id_ex_valid && id_ex_mem_read && id_ex_wb_addr != 5'b0 &&
    id_is_control_encoding &&
    ((id_uses_rs && id_rs == id_ex_wb_addr) ||
     (id_uses_rt && id_rt == id_ex_wb_addr)) &&
    !load_to_store_data_fusion;
wire mem_wb_writes_now = mem_wb_valid && mem_wb_wb_en && mem_wb_wb_addr != 5'b0;
wire pair_mem_forwards_now = pair_mem_valid && pair_mem_wb_addr != 5'b0;
wire pair_wb_writes_now = pair_wb_valid && pair_wb_addr != 5'b0 &&
                          !mem_stall && !mul_pipe_block;
wire id_rs_from_mul_prod_now =
    if_id_valid && id_uses_rs && id_rs != 5'b0 &&
    mul_prod_valid && mul_prod_wb_addr == id_rs &&
    !(ex_mem_valid && ex_mem_wb_en && !ex_mem_mem_read &&
      ex_mem_wb_addr != 5'b0 && ex_mem_wb_addr == id_rs) &&
    !(mem_wb_writes_now && mem_wb_wb_addr == id_rs);
wire pair_mem_supersedes_mul_now =
    pair_mem_valid && pair_mem_supersedes_mul &&
    pair_mem_wb_addr != 5'b0;
wire mul_prod_superseded =
    mul_prod_valid && mul_prod_wb_addr != 5'b0 &&
    ((mem_wb_writes_now && mem_wb_wb_addr == mul_prod_wb_addr) ||
     (pair_mem_supersedes_mul_now &&
      pair_mem_wb_addr == mul_prod_wb_addr));
wire mul_wb_superseded =
    mul_wb_valid && mul_wb_addr != 5'b0 &&
    ((mem_wb_writes_now && mem_wb_wb_addr == mul_wb_addr) ||
     (pair_mem_supersedes_mul_now && pair_mem_wb_addr == mul_wb_addr));
assign mem_store_data =
    (mem_wb_writes_now && mem_wb_wb_addr == ex_mem_store_rt) ?
        mem_wb_wb_data :
    (mul_prod_valid && mul_prod_wb_addr != 5'b0 &&
     mul_prod_wb_addr == ex_mem_store_rt) ?
        mul_prod_data :
    (mul_wb_valid && mul_wb_addr != 5'b0 &&
     mul_wb_addr == ex_mem_store_rt) ?
        mul_wb_data :
        ex_mem_store_data;
wire ex_mem_rs_forward =
    ex_mem_valid && ex_mem_wb_en && !ex_mem_mem_read &&
    ex_mem_wb_addr != 5'b0 && ex_mem_wb_addr == id_ex_rs;
(* max_fanout = 32 *) wire mem_response_rs_forward =
    mem_load_response_forward && ex_mem_wb_addr == id_ex_rs;
(* max_fanout = 32 *) wire mem_response_rt_forward =
    mem_load_response_forward && ex_mem_wb_addr == id_ex_rt;
(* max_fanout = 32 *) wire ex_mem_wb_rs_forward =
    !mem_response_rs_forward && !ex_mem_rs_forward &&
    mem_wb_writes_now && mem_wb_wb_addr == id_ex_rs;
wire ex_mul_prod_rs_forward =
    !mem_response_rs_forward && !ex_mem_rs_forward &&
    !ex_mem_wb_rs_forward && mul_prod_valid &&
    mul_prod_wb_addr != 5'b0 && mul_prod_wb_addr == id_ex_rs;
wire ex_mul_stage_rs_forward =
    !mem_response_rs_forward && !ex_mem_rs_forward &&
    !ex_mem_wb_rs_forward && mul_stage_valid &&
    mul_stage_wb_addr != 5'b0 && mul_stage_wb_addr == id_ex_rs;
wire ex_mul_wb_rs_forward =
    !mem_response_rs_forward && !ex_mem_rs_forward &&
    !ex_mem_wb_rs_forward && !ex_mul_prod_rs_forward &&
    mul_wb_valid && mul_wb_addr != 5'b0 &&
    mul_wb_addr == id_ex_rs;
wire [31:0] ex_direct_rs_value =
    (pair_mem_forwards_now && pair_mem_wb_addr == id_ex_rs) ?
        pair_mem_wb_data :
    ex_mem_rs_forward ? ex_mem_wb_data :
    (pair_wb_valid && pair_wb_addr != 5'b0 && pair_wb_addr == id_ex_rs) ?
        pair_wb_data :
    ex_mem_wb_rs_forward ? mem_wb_wb_data :
                            id_ex_rs_value;
wire [31:0] ex_direct_addr_result = ex_direct_rs_value + ex_imm_sext;
wire [31:0] dcache_ex_rs_value =
    mem_response_rs_forward ? mem_load_value :
    (pair_mem_forwards_now && pair_mem_wb_addr == id_ex_rs) ?
        pair_mem_wb_data :
    ex_mem_rs_forward ? ex_mem_wb_data :
    (pair_wb_valid && pair_wb_addr != 5'b0 && pair_wb_addr == id_ex_rs) ?
        pair_wb_data :
    ex_mem_wb_rs_forward ? mem_wb_wb_data :
    ex_mul_stage_rs_forward ? mul_stage_data :
    id_ex_rs_from_mul_prod ? mul_wb_data :
                             id_ex_rs_value;
wire [31:0] dcache_ex_addr_result = dcache_ex_rs_value + ex_imm_sext;
wire [DCACHE_INDEX_BITS-1:0] dcache_ex_index =
    dcache_ex_addr_result[DCACHE_TAG_LSB-1:3];
wire [DCACHE_INDEX_BITS-1:0] dcache_read_index = dcache_ex_index;
wire dcache_lookup_advance = !mem_stall && !mul_pipe_block;
wire [DCACHE_INDEX_BITS-1:0] dcache_early_ex_index =
    ex_direct_addr_result[DCACHE_TAG_LSB-1:3];
wire [DCACHE_TAG_BITS-1:0] dcache_early_ex_tag =
    ex_direct_addr_result[DCACHE_TAG_MSB:DCACHE_TAG_LSB];
wire dcache_early_ex_word = ex_direct_addr_result[2];
wire dcache_early_ex_capture =
    dcache_update_capture_valid &&
    dcache_update_capture_index == dcache_early_ex_index;
wire dcache_early_ex_pending =
    dcache_update_pending_valid &&
    dcache_update_pending_index == dcache_early_ex_index;
wire [DCACHE_META_BITS-1:0] dcache_early_ex_meta =
    dcache_early_ex_capture ?
        {dcache_update_capture_tag, dcache_update_capture_valid_bits} :
    dcache_early_ex_pending ?
        {dcache_update_pending_tag, dcache_update_pending_valid_bits} :
        dcache_early_ex_meta_ram;
wire [DCACHE_TAG_BITS-1:0] dcache_early_ex_meta_tag =
    dcache_early_ex_meta[DCACHE_META_BITS-1:2];
wire [1:0] dcache_early_ex_valid = dcache_early_ex_meta[1:0];
wire dcache_early_ex_invalidate =
    dcache_fused_invalidate_valid &&
    dcache_fused_invalidate_index == dcache_early_ex_index;
wire dcache_early_ex_hit = !dcache_early_ex_invalidate &&
    dcache_early_ex_meta_tag == dcache_early_ex_tag &&
    dcache_early_ex_valid[dcache_early_ex_word];
wire id_ex_direct_no_allocate_load =
    dcache_no_allocate_mode && id_ex_valid && id_ex_mem_read &&
    !mem_response_rs_forward &&
    !ex_mul_stage_rs_forward && !ex_mul_prod_rs_forward &&
    !ex_mul_wb_rs_forward &&
    ex_direct_addr_result >= 32'h8040_0000 &&
    ex_direct_addr_result < 32'h8080_0000;
wire id_ex_direct_cached_miss_load =
    !dcache_no_allocate_mode && id_ex_valid && id_ex_mem_read &&
    !mem_response_rs_forward &&
    !ex_mul_stage_rs_forward && !ex_mul_prod_rs_forward &&
    !ex_mul_wb_rs_forward &&
    ex_direct_addr_result >= 32'h8040_0000 &&
    ex_direct_addr_result < 32'h8080_0000 &&
    !dcache_early_ex_hit;
wire id_ex_direct_base_load =
    id_ex_valid && id_ex_mem_read &&
    !mem_response_rs_forward &&
    !ex_mul_stage_rs_forward && !ex_mul_prod_rs_forward &&
    !ex_mul_wb_rs_forward &&
    ex_direct_addr_result >= 32'h8000_0000 &&
    ex_direct_addr_result < 32'h8040_0000;
wire id_ex_direct_early_load =
    id_ex_direct_no_allocate_load || id_ex_direct_cached_miss_load ||
    id_ex_direct_base_load;
wire ex_direct_queued_store_conflict =
    (id_ex_direct_no_allocate_load || id_ex_direct_cached_miss_load) &&
    (((storeq_valid0 && !storeq_drain_complete) &&
      storeq_front_addr[31:2] == ex_direct_addr_result[31:2]) ||
     (storeq_valid1 &&
      storeq_back_addr[31:2] == ex_direct_addr_result[31:2]));
wire ex_direct_enqueued_store_conflict =
    (id_ex_direct_no_allocate_load || id_ex_direct_cached_miss_load) &&
    mem_store_enqueue_complete &&
    ex_mem_mem_addr[31:2] == ex_direct_addr_result[31:2];
wire can_issue_ex_direct_load =
    id_ex_direct_early_load && !mem_stall && !mul_pipe_block &&
    bus_free_after_ready && !mem_active &&
    (id_ex_direct_base_load ||
     (!ex_direct_queued_store_conflict &&
      !ex_direct_enqueued_store_conflict));
wire mul_ex_hazard =
    if_id_valid && id_ex_is_mul && id_ex_wb_addr != 5'b0 &&
    id_is_control_encoding &&
    ((id_uses_rs && id_rs == id_ex_wb_addr) || (id_uses_rt && id_rt == id_ex_wb_addr) ||
     (id_wb_en && id_wb_addr == id_ex_wb_addr));
wire mul_stage_hazard =
    if_id_valid && mul_stage_valid && mul_stage_wb_addr != 5'b0 &&
    id_is_control_encoding &&
    ((id_control_uses_rs && id_rs == mul_stage_wb_addr) ||
     (id_control_uses_rt && id_rt == mul_stage_wb_addr));
wire mul_prod_hazard =
    if_id_valid && mul_prod_valid && mul_prod_wb_addr != 5'b0 &&
    id_is_control_encoding &&
    ((id_control_uses_rs && id_rs == mul_prod_wb_addr) ||
     (id_control_uses_rt && id_rt == mul_prod_wb_addr));
wire mul_hazard = mul_ex_hazard || mul_stage_hazard || mul_prod_hazard ||
                  mul_pipe_block;

wire bus_fetch_response_now = if_bus_valid && if_bus_ready;
wire fetch_response_now = bus_fetch_response_now || icache_resp_valid;
wire [31:0] fetch_response_pc = icache_resp_valid ? icache_resp_pc : if_req_pc;
wire [31:0] fetch_response_inst = icache_resp_valid ? icache_resp_inst : if_bus_rdata;
wire id_is_register_jump =
    id_op == 6'b000000 && (id_func == 6'b001000 || id_func == 6'b001001);
wire control_ex_forward_candidate =
    if_id_valid && id_is_control_encoding && id_ex_valid && id_ex_wb_en &&
    !id_ex_mem_read && !id_ex_is_mul && id_ex_wb_addr != 5'b0 &&
    ((id_control_uses_rs && id_rs == id_ex_wb_addr) ||
     (id_control_uses_rt && id_rt == id_ex_wb_addr));
wire id_ex_registered_rs_forward =
    id_ex_rs_from_pair_mem || id_ex_rs_from_ex_mem_alu;
wire id_ex_registered_rt_forward =
    id_ex_rt_from_pair_mem || id_ex_rt_from_ex_mem_alu;
wire [31:0] ex_registered_rs_value =
    id_ex_rs_from_pair_mem ? pair_mem_wb_data :
    id_ex_rs_from_ex_mem_alu ? ex_mem_wb_data : id_ex_rs_value;
wire [31:0] ex_registered_rt_value =
    id_ex_rt_from_pair_mem ? pair_mem_wb_data :
    id_ex_rt_from_ex_mem_alu ? ex_mem_wb_data : id_ex_rt_value;
wire ex_registered_rr_add =
    ex_op == 6'b000000 &&
    (ex_func == 6'b100000 || ex_func == 6'b100001);
wire ex_registered_imm_add = ex_op == 6'b001000 || ex_op == 6'b001001;
wire ex_registered_result_supported =
    ex_registered_rr_add || ex_registered_imm_add;
wire [31:0] ex_registered_add_rhs =
    ex_registered_rr_add ? ex_registered_rt_value : ex_imm_sext;
assign ex_registered_alu_result =
    ex_registered_rs_value + ex_registered_add_rhs;
wire id_ex_result_uses_rs =
    (ex_op == 6'b000000 &&
     ex_func != 6'b000000 && ex_func != 6'b000010 &&
     ex_func != 6'b000011 && ex_func != 6'b001000 &&
     ex_func != 6'b001001) ||
    ex_op == 6'b011100 || ex_op == 6'b001000 || ex_op == 6'b001001 ||
    ex_op == 6'b001100 || ex_op == 6'b001101 || ex_op == 6'b001110;
wire id_ex_result_uses_rt =
    ex_op == 6'b000000 && ex_func != 6'b001000 && ex_func != 6'b001001;
wire id_ex_dynamic_rs_input =
    id_ex_result_uses_rs && id_ex_rs != 5'b0 &&
    (id_ex_rs_from_ex_mem_load ||
     (!id_ex_registered_rs_forward &&
      ((mul_stage_valid && mul_stage_wb_addr != 5'b0 &&
        mul_stage_wb_addr == id_ex_rs) ||
       (mul_prod_valid && mul_prod_wb_addr != 5'b0 &&
        mul_prod_wb_addr == id_ex_rs) ||
       (mul_wb_valid && mul_wb_addr != 5'b0 &&
        mul_wb_addr == id_ex_rs) || id_ex_rs_from_mul_prod)));
wire id_ex_dynamic_rt_input =
    id_ex_result_uses_rt && id_ex_rt != 5'b0 &&
    (id_ex_rt_from_ex_mem_load ||
     (!id_ex_registered_rt_forward &&
      ((mul_stage_valid && mul_stage_wb_addr != 5'b0 &&
        mul_stage_wb_addr == id_ex_rt) ||
       (mul_prod_valid && mul_prod_wb_addr != 5'b0 &&
        mul_prod_wb_addr == id_ex_rt) ||
       (mul_wb_valid && mul_wb_addr != 5'b0 &&
        mul_wb_addr == id_ex_rt))));
wire id_ex_older_load_input =
    ex_mem_valid && ex_mem_wb_en && ex_mem_mem_read &&
    ex_mem_wb_addr != 5'b0 &&
    (ex_mem_wb_addr == id_ex_rs || ex_mem_wb_addr == id_ex_rt);
wire control_ex_registered_input =
    (id_ex_result_uses_rs && id_ex_registered_rs_forward) ||
    (id_ex_result_uses_rt && id_ex_registered_rt_forward);
wire control_ex_dependency =
    control_ex_forward_candidate &&
    (!ex_registered_result_supported ||
     id_ex_dynamic_rs_input || id_ex_dynamic_rt_input ||
     control_ex_registered_input);
wire control_ex_forward =
    control_ex_forward_candidate && ex_registered_result_supported &&
    !id_ex_dynamic_rs_input && !id_ex_dynamic_rt_input &&
    !control_ex_registered_input;
wire control_mem_load_dependency =
    if_id_valid && id_is_control_encoding && ex_mem_valid &&
    ex_mem_wb_en && ex_mem_mem_read && ex_mem_wb_addr != 5'b0 &&
    ((id_control_uses_rs && id_rs == ex_mem_wb_addr) ||
     (id_control_uses_rt && id_rt == ex_mem_wb_addr));
wire control_mem_wb_dependency =
    if_id_valid && id_is_control_encoding && mem_wb_writes_now &&
    ((id_control_uses_rs && id_rs == mem_wb_wb_addr) ||
     (id_control_uses_rt && id_rt == mem_wb_wb_addr));
wire control_fused_response_dependency =
    if_id_valid && id_is_control_encoding && fused_load_response &&
    fused_load_wb_addr != 5'b0 &&
    ((id_control_uses_rs && id_rs == fused_load_wb_addr) ||
     (id_control_uses_rt && id_rt == fused_load_wb_addr));
wire control_pair_ex_dependency =
    if_id_valid && id_is_control_encoding && pair_ex_valid &&
    pair_ex_wb_addr != 5'b0 &&
    ((id_control_uses_rs && id_rs == pair_ex_wb_addr) ||
     (id_control_uses_rt && id_rt == pair_ex_wb_addr));
wire control_dependency = control_ex_dependency || control_mem_load_dependency ||
                          control_mem_wb_dependency ||
                          control_fused_response_dependency ||
                          control_pair_ex_dependency;
wire fused_load_reg_hazard =
    fused_load_pending && !fused_load_response &&
    fused_load_wb_addr != 5'b0 && if_id_valid &&
    ((id_uses_rs && id_rs == fused_load_wb_addr) ||
     (id_uses_rt && id_rt == fused_load_wb_addr) ||
     (id_wb_en && id_wb_addr == fused_load_wb_addr));
wire fused_load_memory_hazard =
    fused_load_pending && !fused_load_response &&
    if_id_valid && (id_mem_read || id_mem_write);
wire control_storeq_drain_hazard =
    if_id_valid && id_is_register_jump &&
    (storeq_valid0 || fused_load_pending || store_bus_busy);
wire front_stall = mem_stall || load_use_hazard || mul_hazard ||
                   control_dependency || fused_load_reg_hazard ||
                   fused_load_memory_hazard || control_storeq_drain_hazard ||
                   branch_bundle_recover_pending;
wire id_advance = if_id_valid && !front_stall;
wire if_id_can_accept = !front_stall && (!if_id_valid || id_advance);
wire control_resolving_now = if_id_valid && !front_stall && if_id_is_control;
wire control_taken_now = if_id_valid && !front_stall && if_id_is_control && id_branch_taken;
wire [31:0] control_delay_pc_now = if_id_pc + 32'd4;
wire control_pred_miss_now =
    if_id_valid && !front_stall && if_id_is_control && if_id_pred_taken && !id_branch_taken;
wire control_redirect_needed =
    if_id_valid && !front_stall && if_id_is_control &&
    (id_branch_taken != if_id_pred_taken);
wire [31:0] control_redirect_target_now =
    id_branch_taken ? id_branch_target : if_id_pc + 32'd8;
wire fetch_buf_take = fetch_buf_valid && if_id_can_accept &&
                      !control_redirect_valid &&
                      (!redirect_pending || fetch_buf_pc == redirect_delay_pc) &&
                      (!control_resolving_now || fetch_buf_pc == control_delay_pc_now);
wire fetch_response_can_enqueue = fetch_response_now &&
                                  !control_redirect_valid &&
                                  (!redirect_pending || fetch_response_pc == redirect_delay_pc) &&
                                  (!control_resolving_now ||
                                   fetch_response_pc == control_delay_pc_now ||
                                   (!control_taken_now &&
                                    fetch_response_pc == if_id_pc + 32'd8));
wire [5:0] fetch_buf_op = fetch_buf_inst[31:26];
wire [31:0] fetch_buf_predict_target =
    fetch_buf_pc + 32'd4 + {{14{fetch_buf_inst[15]}}, fetch_buf_inst[15:0], 2'b00};
wire [4:0] fetch_buf_rs = fetch_buf_inst[25:21];
wire [4:0] fetch_buf_rt = fetch_buf_inst[20:16];
wire [31:0] fetch_buf_rs_gpr_value =
    (fetch_buf_rs == 5'd0) ? 32'b0 :
    (pair_mem_forwards_now && pair_mem_wb_addr == fetch_buf_rs) ? pair_mem_wb_data :
    (pair_wb_valid && pair_wb_addr != 5'b0 && pair_wb_addr == fetch_buf_rs) ? pair_wb_data :
    (mem_wb_writes_now && mem_wb_wb_addr == fetch_buf_rs) ? mem_wb_wb_data :
    (mul_wb_writes_now && mul_wb_addr == fetch_buf_rs) ? mul_wb_data :
    gpr[fetch_buf_rs];
wire [31:0] fetch_buf_rt_gpr_value =
    (fetch_buf_rt == 5'd0) ? 32'b0 :
    (pair_mem_forwards_now && pair_mem_wb_addr == fetch_buf_rt) ? pair_mem_wb_data :
    (pair_wb_valid && pair_wb_addr != 5'b0 && pair_wb_addr == fetch_buf_rt) ? pair_wb_data :
    (mem_wb_writes_now && mem_wb_wb_addr == fetch_buf_rt) ? mem_wb_wb_data :
    (mul_wb_writes_now && mul_wb_addr == fetch_buf_rt) ? mul_wb_data :
    gpr[fetch_buf_rt];
wire fetch_buf_predict_taken;
wire fetch_buf_is_control;
wire fetch_spill_is_control;
wire [4:0] fetch_spill_rs = fetch_spill_inst[25:21];
wire [4:0] fetch_spill_rt = fetch_spill_inst[20:16];
wire [31:0] fetch_spill_rs_gpr_value =
    (fetch_spill_rs == 5'd0) ? 32'b0 :
    (pair_mem_forwards_now && pair_mem_wb_addr == fetch_spill_rs) ?
        pair_mem_wb_data :
    (pair_wb_valid && pair_wb_addr != 5'b0 && pair_wb_addr == fetch_spill_rs) ?
        pair_wb_data :
    (mem_wb_writes_now && mem_wb_wb_addr == fetch_spill_rs) ?
        mem_wb_wb_data :
    (mul_wb_writes_now && mul_wb_addr == fetch_spill_rs) ? mul_wb_data :
        gpr[fetch_spill_rs];
wire [31:0] fetch_spill_rt_gpr_value =
    (fetch_spill_rt == 5'd0) ? 32'b0 :
    (pair_mem_forwards_now && pair_mem_wb_addr == fetch_spill_rt) ?
        pair_mem_wb_data :
    (pair_wb_valid && pair_wb_addr != 5'b0 && pair_wb_addr == fetch_spill_rt) ?
        pair_wb_data :
    (mem_wb_writes_now && mem_wb_wb_addr == fetch_spill_rt) ?
        mem_wb_wb_data :
    (mul_wb_writes_now && mul_wb_addr == fetch_spill_rt) ? mul_wb_data :
        gpr[fetch_spill_rt];
wire [5:0] fetch_response_op = fetch_response_inst[31:26];
wire [5:0] fetch_response_func = fetch_response_inst[5:0];
wire fetch_response_is_control =
    (fetch_response_op == 6'b000000 &&
     (fetch_response_func == 6'b001000 || fetch_response_func == 6'b001001)) ||
    fetch_response_op == 6'b000001 || fetch_response_op == 6'b000010 ||
    fetch_response_op == 6'b000011 || fetch_response_op == 6'b000100 ||
    fetch_response_op == 6'b000101 || fetch_response_op == 6'b000110 ||
    fetch_response_op == 6'b000111;
wire fetch_response_take = fetch_response_can_enqueue && if_id_can_accept &&
                           fetch_queue_count == 3'd0 &&
                           icache_resp_valid;
wire fetch_response_control_delay_take =
    control_resolving_now && icache_resp_valid && if_id_can_accept &&
    fetch_queue_count == 3'd0 && !control_redirect_valid &&
    (!redirect_pending || fetch_response_pc == redirect_delay_pc) &&
    fetch_response_pc == control_delay_pc_now;
wire fetch_response_is_cond_branch =
    fetch_response_op == 6'b000001 || fetch_response_op == 6'b000100 ||
    fetch_response_op == 6'b000101 || fetch_response_op == 6'b000110 ||
    fetch_response_op == 6'b000111;
wire fetch_response_predict_taken =
    fetch_response_is_cond_branch && fetch_response_inst[15];
wire [31:0] fetch_response_predict_target =
    fetch_response_pc + 32'd4 +
    {{14{fetch_response_inst[15]}}, fetch_response_inst[15:0], 2'b00};
wire [4:0] fetch_response_rs = fetch_response_inst[25:21];
wire [4:0] fetch_response_rt = fetch_response_inst[20:16];
wire [31:0] fetch_response_rs_gpr_value =
    (fetch_response_rs == 5'd0) ? 32'b0 :
    (pair_mem_forwards_now && pair_mem_wb_addr == fetch_response_rs) ? pair_mem_wb_data :
    (pair_wb_valid && pair_wb_addr != 5'b0 && pair_wb_addr == fetch_response_rs) ? pair_wb_data :
    (mem_wb_writes_now && mem_wb_wb_addr == fetch_response_rs) ? mem_wb_wb_data :
    (mul_wb_writes_now && mul_wb_addr == fetch_response_rs) ? mul_wb_data :
    gpr[fetch_response_rs];
wire [31:0] fetch_response_rt_gpr_value =
    (fetch_response_rt == 5'd0) ? 32'b0 :
    (pair_mem_forwards_now && pair_mem_wb_addr == fetch_response_rt) ? pair_mem_wb_data :
    (pair_wb_valid && pair_wb_addr != 5'b0 && pair_wb_addr == fetch_response_rt) ? pair_wb_data :
    (mem_wb_writes_now && mem_wb_wb_addr == fetch_response_rt) ? mem_wb_wb_data :
    (mul_wb_writes_now && mul_wb_addr == fetch_response_rt) ? mul_wb_data :
    gpr[fetch_response_rt];
wire fetch_response_second_valid =
    icache_resp_valid && icache_resp_second_valid;
wire [5:0] fetch_response_second_op = icache_resp_second_inst[31:26];
wire [5:0] fetch_response_second_func = icache_resp_second_inst[5:0];
wire fetch_response_second_is_control =
    (fetch_response_second_op == 6'b000000 &&
     (fetch_response_second_func == 6'b001000 ||
      fetch_response_second_func == 6'b001001)) ||
    fetch_response_second_op == 6'b000001 ||
    fetch_response_second_op == 6'b000010 ||
    fetch_response_second_op == 6'b000011 ||
    fetch_response_second_op == 6'b000100 ||
    fetch_response_second_op == 6'b000101 ||
    fetch_response_second_op == 6'b000110 ||
    fetch_response_second_op == 6'b000111;
wire fetch_response_second_is_cond_branch =
    fetch_response_second_op == 6'b000001 ||
    fetch_response_second_op == 6'b000100 ||
    fetch_response_second_op == 6'b000101 ||
    fetch_response_second_op == 6'b000110 ||
    fetch_response_second_op == 6'b000111;
wire fetch_response_second_predict_taken =
    fetch_response_second_is_cond_branch && icache_resp_second_inst[15];
wire [31:0] fetch_response_second_predict_target =
    icache_resp_second_pc + 32'd4 +
    {{14{icache_resp_second_inst[15]}}, icache_resp_second_inst[15:0], 2'b00};
wire [4:0] fetch_response_second_rs = icache_resp_second_inst[25:21];
wire [4:0] fetch_response_second_rt = icache_resp_second_inst[20:16];
wire [31:0] fetch_response_second_rs_gpr_value =
    (fetch_response_second_rs == 5'd0) ? 32'b0 :
    (pair_mem_forwards_now && pair_mem_wb_addr == fetch_response_second_rs) ?
        pair_mem_wb_data :
    (pair_wb_valid && pair_wb_addr != 5'b0 &&
     pair_wb_addr == fetch_response_second_rs) ? pair_wb_data :
    (mem_wb_writes_now && mem_wb_wb_addr == fetch_response_second_rs) ?
        mem_wb_wb_data :
    (mul_wb_writes_now && mul_wb_addr == fetch_response_second_rs) ?
        mul_wb_data : gpr[fetch_response_second_rs];
wire [31:0] fetch_response_second_rt_gpr_value =
    (fetch_response_second_rt == 5'd0) ? 32'b0 :
    (pair_mem_forwards_now && pair_mem_wb_addr == fetch_response_second_rt) ?
        pair_mem_wb_data :
    (pair_wb_valid && pair_wb_addr != 5'b0 &&
     pair_wb_addr == fetch_response_second_rt) ? pair_wb_data :
    (mem_wb_writes_now && mem_wb_wb_addr == fetch_response_second_rt) ?
        mem_wb_wb_data :
    (mul_wb_writes_now && mul_wb_addr == fetch_response_second_rt) ?
        mul_wb_data : gpr[fetch_response_second_rt];
wire fetch_response_branch_bundle;
wire response_branch_taken;
wire delay_bundle_from_buffer = fetch_buf_take;
wire [31:0] delay_bundle_pc =
    delay_bundle_from_buffer ? fetch_buf_pc : fetch_response_pc;
wire [31:0] delay_bundle_inst =
    delay_bundle_from_buffer ? fetch_buf_inst : fetch_response_inst;
wire [5:0] delay_bundle_op = delay_bundle_inst[31:26];
wire [5:0] delay_bundle_func = delay_bundle_inst[5:0];
wire [4:0] delay_bundle_rs = delay_bundle_inst[25:21];
wire [4:0] delay_bundle_rt = delay_bundle_inst[20:16];
wire [31:0] delay_bundle_rs_gpr_value =
    delay_bundle_from_buffer ? fetch_buf_rs_gpr_value : fetch_response_rs_gpr_value;
wire [31:0] delay_bundle_rt_gpr_value =
    delay_bundle_from_buffer ? fetch_buf_rt_gpr_value : fetch_response_rt_gpr_value;
wire delay_bundle_source_is_control =
    delay_bundle_from_buffer ? fetch_buf_is_control : fetch_response_is_control;
reg delay_bundle_supported;
reg delay_bundle_uses_rs;
reg delay_bundle_uses_rt;
reg delay_bundle_wb_en;
reg [4:0] delay_bundle_wb_addr;
reg delay_bundle_mem_read;
reg delay_bundle_mem_write;
reg [1:0] delay_bundle_mem_size;
reg delay_bundle_mem_signed;

always @(*) begin
    delay_bundle_supported = 1'b1;
    delay_bundle_uses_rs = 1'b0;
    delay_bundle_uses_rt = 1'b0;
    delay_bundle_wb_en = 1'b0;
    delay_bundle_wb_addr = 5'b0;
    delay_bundle_mem_read = 1'b0;
    delay_bundle_mem_write = 1'b0;
    delay_bundle_mem_size = SIZE_WORD;
    delay_bundle_mem_signed = 1'b0;

    case (delay_bundle_op)
        6'b000000: begin
            if (delay_bundle_func == 6'b001000 ||
                delay_bundle_func == 6'b001001) begin
                delay_bundle_supported = 1'b0;
            end else if (delay_bundle_func == 6'b000000 ||
                         delay_bundle_func == 6'b000010 ||
                         delay_bundle_func == 6'b000011) begin
                delay_bundle_uses_rt = 1'b1;
                delay_bundle_wb_en = 1'b1;
                delay_bundle_wb_addr = delay_bundle_inst[15:11];
            end else begin
                delay_bundle_uses_rs = 1'b1;
                delay_bundle_uses_rt = 1'b1;
                delay_bundle_wb_en = 1'b1;
                delay_bundle_wb_addr = delay_bundle_inst[15:11];
            end
        end
        6'b011100: begin
            delay_bundle_uses_rs = 1'b1;
            delay_bundle_uses_rt = 1'b1;
            delay_bundle_wb_en = 1'b1;
            delay_bundle_wb_addr = delay_bundle_inst[15:11];
        end
        6'b001000,
        6'b001001,
        6'b001100,
        6'b001101,
        6'b001110,
        6'b001111: begin
            delay_bundle_uses_rs = delay_bundle_op != 6'b001111;
            delay_bundle_wb_en = 1'b1;
            delay_bundle_wb_addr = delay_bundle_rt;
        end
        6'b100000: begin
            delay_bundle_uses_rs = 1'b1;
            delay_bundle_wb_en = 1'b1;
            delay_bundle_wb_addr = delay_bundle_rt;
            delay_bundle_mem_read = 1'b1;
            delay_bundle_mem_size = SIZE_BYTE;
            delay_bundle_mem_signed = 1'b1;
        end
        6'b100011: begin
            delay_bundle_uses_rs = 1'b1;
            delay_bundle_wb_en = 1'b1;
            delay_bundle_wb_addr = delay_bundle_rt;
            delay_bundle_mem_read = 1'b1;
        end
        6'b101000: begin
            delay_bundle_uses_rs = 1'b1;
            delay_bundle_uses_rt = 1'b1;
            delay_bundle_mem_write = 1'b1;
            delay_bundle_mem_size = SIZE_BYTE;
        end
        6'b101011: begin
            delay_bundle_uses_rs = 1'b1;
            delay_bundle_uses_rt = 1'b1;
            delay_bundle_mem_write = 1'b1;
        end
        default: delay_bundle_supported = 1'b0;
    endcase
end

(* max_fanout = 32 *) wire fetch_response_delay_bundle =
    control_resolving_now && (if_id_pred_taken == id_branch_taken) &&
    !id_wb_en && (fetch_buf_take || fetch_response_control_delay_take) &&
    !delay_bundle_source_is_control &&
    delay_bundle_supported;
wire delay_bundle_execute =
    fetch_response_delay_bundle || fetch_response_branch_bundle;
wire [31:0] delay_bundle_continue_pc =
    id_branch_taken ? redirect_target : if_id_pc + 32'd8;
wire delay_bundle_rs_from_mul_prod_now =
    (delay_bundle_mem_read || delay_bundle_mem_write) &&
    delay_bundle_rs != 5'b0 && mul_prod_valid &&
    mul_prod_wb_addr == delay_bundle_rs &&
    !(ex_mem_valid && ex_mem_wb_en && !ex_mem_mem_read &&
      ex_mem_wb_addr != 5'b0 && ex_mem_wb_addr == delay_bundle_rs) &&
    !(mem_wb_writes_now && mem_wb_wb_addr == delay_bundle_rs);
wire id_input_rs_from_ex_mem_load =
    id_uses_rs && id_rs != 5'b0 && id_ex_valid && id_ex_wb_en &&
    id_ex_mem_read && id_ex_wb_addr == id_rs;
wire id_input_rt_from_ex_mem_load =
    id_uses_rt && id_rt != 5'b0 && id_ex_valid && id_ex_wb_en &&
    id_ex_mem_read && id_ex_wb_addr == id_rt;
wire id_input_rs_from_pair_mem =
    !id_input_rs_from_ex_mem_load && id_uses_rs && id_rs != 5'b0 &&
    pair_ex_valid && pair_ex_wb_addr == id_rs;
wire id_input_rt_from_pair_mem =
    !id_input_rt_from_ex_mem_load && id_uses_rt && id_rt != 5'b0 &&
    pair_ex_valid && pair_ex_wb_addr == id_rt;
wire id_input_rs_from_ex_mem_alu =
    !id_input_rs_from_ex_mem_load && !id_input_rs_from_pair_mem &&
    id_uses_rs && id_rs != 5'b0 && id_ex_valid && id_ex_wb_en &&
    !id_ex_mem_read && !id_ex_is_mul && id_ex_wb_addr == id_rs;
wire id_input_rt_from_ex_mem_alu =
    !id_input_rt_from_ex_mem_load && !id_input_rt_from_pair_mem &&
    id_uses_rt && id_rt != 5'b0 && id_ex_valid && id_ex_wb_en &&
    !id_ex_mem_read && !id_ex_is_mul && id_ex_wb_addr == id_rt;
wire delay_input_rs_from_ex_mem_load =
    delay_bundle_uses_rs && delay_bundle_rs != 5'b0 &&
    id_ex_valid && id_ex_wb_en && id_ex_mem_read &&
    id_ex_wb_addr == delay_bundle_rs;
wire delay_input_rt_from_ex_mem_load =
    delay_bundle_uses_rt && delay_bundle_rt != 5'b0 &&
    id_ex_valid && id_ex_wb_en && id_ex_mem_read &&
    id_ex_wb_addr == delay_bundle_rt;
wire delay_input_rs_from_pair_mem =
    !delay_input_rs_from_ex_mem_load && delay_bundle_uses_rs &&
    delay_bundle_rs != 5'b0 && pair_ex_valid &&
    pair_ex_wb_addr == delay_bundle_rs;
wire delay_input_rt_from_pair_mem =
    !delay_input_rt_from_ex_mem_load && delay_bundle_uses_rt &&
    delay_bundle_rt != 5'b0 && pair_ex_valid &&
    pair_ex_wb_addr == delay_bundle_rt;
wire delay_input_rs_from_ex_mem_alu =
    !delay_input_rs_from_ex_mem_load && !delay_input_rs_from_pair_mem &&
    delay_bundle_uses_rs && delay_bundle_rs != 5'b0 &&
    id_ex_valid && id_ex_wb_en && !id_ex_mem_read && !id_ex_is_mul &&
    id_ex_wb_addr == delay_bundle_rs;
wire delay_input_rt_from_ex_mem_alu =
    !delay_input_rt_from_ex_mem_load && !delay_input_rt_from_pair_mem &&
    delay_bundle_uses_rt && delay_bundle_rt != 5'b0 &&
    id_ex_valid && id_ex_wb_en && !id_ex_mem_read && !id_ex_is_mul &&
    id_ex_wb_addr == delay_bundle_rt;
wire pair_lane0_supported = if_id_valid && !id_is_control_encoding &&
                            (id_wb_en || id_mem_write);
wire pair_lane1_simple = delay_bundle_supported && delay_bundle_wb_en &&
                         !delay_bundle_mem_read && !delay_bundle_mem_write &&
                         !delay_bundle_source_is_control &&
                         delay_bundle_op != 6'b011100;
wire pair_lane_raw = id_wb_addr != 5'b0 &&
    ((delay_bundle_uses_rs && delay_bundle_rs == id_wb_addr) ||
     (delay_bundle_uses_rt && delay_bundle_rt == id_wb_addr));
wire pair_lane_waw = id_wb_addr != 5'b0 &&
                     delay_bundle_wb_addr == id_wb_addr;
wire pair_lane_alu_chain = pair_lane0_supported && id_wb_en &&
    !id_mem_read && !id_mem_write && id_op != 6'b011100 &&
    pair_lane1_simple && id_wb_addr != 5'b0 &&
    delay_bundle_wb_addr == id_wb_addr &&
    ((delay_bundle_uses_rs && delay_bundle_rs == id_wb_addr) ||
     (delay_bundle_uses_rt && delay_bundle_rt == id_wb_addr));
wire pair_id_ex_mul_accumulate =
    id_ex_valid && id_ex_is_mul && id_ex_wb_addr != 5'b0 &&
    delay_bundle_op == 6'b000000 &&
    (delay_bundle_func == 6'b100000 || delay_bundle_func == 6'b100001) &&
    delay_bundle_wb_en && delay_bundle_wb_addr == id_ex_wb_addr &&
    ((delay_bundle_uses_rs && delay_bundle_rs == id_ex_wb_addr) ||
     (delay_bundle_uses_rt && delay_bundle_rt == id_ex_wb_addr));
wire pair_pending_load_mul_dependency =
    (id_ex_valid && id_ex_wb_en && id_ex_wb_addr != 5'b0 &&
     (id_ex_mem_read || id_ex_is_mul) &&
     ((delay_bundle_uses_rs && delay_bundle_rs == id_ex_wb_addr) ||
      (delay_bundle_uses_rt && delay_bundle_rt == id_ex_wb_addr) ||
      (delay_bundle_wb_en && delay_bundle_wb_addr == id_ex_wb_addr)) &&
     !pair_id_ex_mul_accumulate);
wire pair_pending_fused_dependency =
    fused_load_pending && !fused_load_response &&
    fused_load_wb_addr != 5'b0 &&
    ((delay_bundle_uses_rs && delay_bundle_rs == fused_load_wb_addr) ||
     (delay_bundle_uses_rt && delay_bundle_rt == fused_load_wb_addr) ||
     (delay_bundle_wb_en && delay_bundle_wb_addr == fused_load_wb_addr));
wire pair_issue_supersedes_mul =
    delay_bundle_wb_en && delay_bundle_wb_addr != 5'b0 &&
    ((pair_id_ex_mul_accumulate &&
      id_ex_wb_addr == delay_bundle_wb_addr) ||
     (mul_stage_valid && mul_stage_wb_addr == delay_bundle_wb_addr) ||
     (mul_prod_valid && mul_prod_wb_addr == delay_bundle_wb_addr) ||
     (mul_wb_valid && mul_wb_addr == delay_bundle_wb_addr));
wire pair_issue = id_advance && (fetch_buf_take || fetch_response_take) &&
                  pair_lane0_supported && pair_lane1_simple &&
                  delay_bundle_pc == if_id_pc + 32'd4 &&
                  ((!pair_lane_raw && !pair_lane_waw) ||
                   pair_lane_alu_chain) &&
                  !pair_pending_load_mul_dependency &&
                  !pair_pending_fused_dependency &&
                  !redirect_pending && !control_redirect_valid;
wire decode_alu_load_lane0_supported = if_id_valid && id_wb_en &&
    !id_mem_read && !id_mem_write && !id_is_control_encoding &&
    (id_op == 6'b000000 || id_op == 6'b001000 || id_op == 6'b001001 ||
     id_op == 6'b001100 || id_op == 6'b001101 || id_op == 6'b001110 ||
     id_op == 6'b001111) &&
    !(id_op == 6'b000000 &&
      (id_func == 6'b001000 || id_func == 6'b001001));
wire [31:0] decode_alu_load_rs_value =
    (pair_ex_valid && pair_ex_wb_addr != 5'b0 &&
     pair_ex_wb_addr == id_rs) ? pair_ex_alu_result :
    (id_ex_valid && id_ex_wb_en && !id_ex_mem_read && !id_ex_is_mul &&
     id_ex_wb_addr != 5'b0 && id_ex_wb_addr == id_rs) ? ex_alu_result :
    (mem_load_response_forward && ex_mem_wb_addr == id_rs) ?
        mem_load_value : id_rs_value;
wire [31:0] decode_alu_load_rt_value =
    (pair_ex_valid && pair_ex_wb_addr != 5'b0 &&
     pair_ex_wb_addr == id_rt) ? pair_ex_alu_result :
    (id_ex_valid && id_ex_wb_en && !id_ex_mem_read && !id_ex_is_mul &&
     id_ex_wb_addr != 5'b0 && id_ex_wb_addr == id_rt) ? ex_alu_result :
    (mem_load_response_forward && ex_mem_wb_addr == id_rt) ?
        mem_load_value : id_rt_value;

always @(*) begin
    decode_alu_load_result = 32'b0;
    case (id_op)
        6'b000000: begin
            case (id_func)
                6'b100000,
                6'b100001: decode_alu_load_result =
                    decode_alu_load_rs_value + decode_alu_load_rt_value;
                6'b100010: decode_alu_load_result =
                    decode_alu_load_rs_value - decode_alu_load_rt_value;
                6'b101010: decode_alu_load_result =
                    ($signed(decode_alu_load_rs_value) <
                     $signed(decode_alu_load_rt_value)) ? 32'd1 : 32'd0;
                6'b100100: decode_alu_load_result =
                    decode_alu_load_rs_value & decode_alu_load_rt_value;
                6'b100101: decode_alu_load_result =
                    decode_alu_load_rs_value | decode_alu_load_rt_value;
                6'b100110: decode_alu_load_result =
                    decode_alu_load_rs_value ^ decode_alu_load_rt_value;
                6'b000000: decode_alu_load_result =
                    decode_alu_load_rt_value << id_sa;
                6'b000010: decode_alu_load_result =
                    decode_alu_load_rt_value >> id_sa;
                6'b000011: decode_alu_load_result =
                    $signed(decode_alu_load_rt_value) >>> id_sa;
                6'b000100: decode_alu_load_result =
                    decode_alu_load_rt_value << decode_alu_load_rs_value[4:0];
                6'b000110: decode_alu_load_result =
                    decode_alu_load_rt_value >> decode_alu_load_rs_value[4:0];
                6'b000111: decode_alu_load_result =
                    $signed(decode_alu_load_rt_value) >>>
                    decode_alu_load_rs_value[4:0];
                default: decode_alu_load_result = 32'b0;
            endcase
        end
        6'b001000,
        6'b001001: decode_alu_load_result =
            decode_alu_load_rs_value + {{16{id_imm[15]}}, id_imm};
        6'b001100: decode_alu_load_result =
            decode_alu_load_rs_value & {16'b0, id_imm};
        6'b001101: decode_alu_load_result =
            decode_alu_load_rs_value | {16'b0, id_imm};
        6'b001110: decode_alu_load_result =
            decode_alu_load_rs_value ^ {16'b0, id_imm};
        6'b001111: decode_alu_load_result = {id_imm, 16'b0};
        default: decode_alu_load_result = 32'b0;
    endcase
end

wire [31:0] decode_alu_load_addr =
    decode_alu_load_result + {{16{delay_bundle_inst[15]}},
                              delay_bundle_inst[15:0]};
wire decode_alu_load_mul_dependency =
    ((mul_stage_valid && mul_stage_wb_addr != 5'b0 &&
      ((id_uses_rs && id_rs == mul_stage_wb_addr) ||
       (id_uses_rt && id_rt == mul_stage_wb_addr))) ||
     (mul_prod_valid && mul_prod_wb_addr != 5'b0 &&
      ((id_uses_rs && id_rs == mul_prod_wb_addr) ||
       (id_uses_rt && id_rt == mul_prod_wb_addr))));
wire decode_alu_load_store_conflict =
    ((storeq_valid0 && !storeq_drain_complete &&
      storeq_front_addr[31:2] == decode_alu_load_addr[31:2]) ||
     (storeq_valid1 &&
      storeq_back_addr[31:2] == decode_alu_load_addr[31:2]) ||
     (mem_store_enqueue_complete &&
      ex_mem_mem_addr[31:2] == decode_alu_load_addr[31:2]));
wire decode_alu_load_issue =
    id_advance && decode_alu_load_lane0_supported &&
    (fetch_buf_take || fetch_response_take) &&
    delay_bundle_pc == if_id_pc + 32'd4 &&
    delay_bundle_mem_read && delay_bundle_mem_size == SIZE_WORD &&
    delay_bundle_wb_en && delay_bundle_wb_addr != 5'b0 &&
    delay_bundle_rs == id_wb_addr &&
    delay_bundle_wb_addr != id_wb_addr &&
    dcache_no_allocate_mode && dcache_no_allocate_remaining != 14'b0 &&
    decode_alu_load_addr[1:0] == 2'b00 &&
    decode_alu_load_addr >= 32'h8040_0000 &&
    decode_alu_load_addr < 32'h8080_0000 &&
    !decode_alu_load_mul_dependency && !mem_stall && !mul_pipe_block &&
    bus_free_after_ready && !mem_active && !fused_load_pending &&
    !mem_stage_needs_bus && !can_issue_ex_direct_load &&
    !mem_store_enqueue_complete &&
    !decode_alu_load_store_conflict &&
    !redirect_pending && !control_redirect_valid;
`ifdef SIMULATION
wire pair_issue_without_pc_guard =
    id_advance && (fetch_buf_take || fetch_response_take) &&
    pair_lane0_supported && pair_lane1_simple &&
    ((!pair_lane_raw && !pair_lane_waw) || pair_lane_alu_chain) &&
    !pair_pending_load_mul_dependency &&
    !pair_pending_fused_dependency &&
    !redirect_pending && !control_redirect_valid;
always @(posedge clk) begin
    if (!reset && pair_issue_without_pc_guard &&
        delay_bundle_pc != if_id_pc + 32'd4)
        $fatal(1, "pair issue candidate is not PC-adjacent");
end
`endif
wire mul_buffer_ex_bypass =
    !if_id_valid && id_ex_is_mul && id_ex_wb_addr != 5'b0 &&
    pair_ex_valid && !pair_ex_supersedes_mul &&
    pair_ex_pc == id_ex_pc + 32'd4 &&
    fetch_buf_take && pair_lane1_simple &&
    delay_bundle_pc == id_ex_pc + 32'd8 &&
    delay_bundle_wb_addr != id_ex_wb_addr &&
    ((delay_bundle_uses_rs && delay_bundle_rs == id_ex_wb_addr) ||
     (delay_bundle_uses_rt && delay_bundle_rt == id_ex_wb_addr)) &&
    !mul_stage_valid && !mul_prod_valid && !mul_wb_valid;
wire fetch_queue_has_first_space =
    fetch_queue_count < 3'd4;
wire fetch_queue_has_second_space =
    fetch_queue_count <= 3'd2;
wire fetch_response_first_accept = fetch_response_can_enqueue &&
    fetch_queue_has_first_space;
wire fetch_response_backpressured =
    fetch_response_now && fetch_response_can_enqueue &&
    !fetch_response_first_accept;
wire fetch_response_second_can_enqueue =
    !control_redirect_valid &&
    (!redirect_pending || icache_resp_second_pc == redirect_delay_pc) &&
    (!control_resolving_now ||
     icache_resp_second_pc == control_delay_pc_now ||
     (!control_taken_now &&
      (icache_resp_second_pc == if_id_pc + 32'd8 ||
       icache_resp_second_pc == if_id_pc + 32'd12)));
wire fetch_response_second_queue_space =
    fetch_queue_has_second_space;
wire icache_queue_second = fetch_response_second_valid &&
                           fetch_response_first_accept &&
                           fetch_response_second_can_enqueue &&
                           fetch_response_second_queue_space &&
                           (!pair_issue || fetch_buf_take) &&
                           !fetch_response_delay_bundle;
wire icache_defer_pair_second_for_space =
    pair_issue && fetch_buf_take && fetch_spill_valid &&
    !fetch_queue_has_second_space &&
    fetch_response_second_can_enqueue;
wire icache_promote_second = fetch_response_second_valid &&
                             fetch_response_first_accept &&
                             (!pair_issue ||
                              icache_defer_pair_second_for_space) &&
                             !fetch_response_delay_bundle &&
                             !icache_queue_second;
wire redirect_action_now = redirect_pending;
wire [31:0] redirect_fetch_pc = redirect_target;
wire fetch_control_pending = (if_id_valid && if_id_is_control) || control_redirect_valid;
wire fetch_ahead_control_safe = !fetch_control_pending && !redirect_pending;
wire stream_fetch_window = fetch_buf_valid && fetch_queue_count < 3'd4 &&
                           fetch_ahead_control_safe &&
                           (!fetch_buf_is_control || fetch_buf_predict_taken);
wire if_bus_free_after_ready = !if_bus_valid;
wire control_redirect_release = control_redirect_valid && if_bus_free_after_ready;
wire control_redirect_valid_next =
    control_redirect_needed || branch_bundle_recover_pending ||
    (control_redirect_valid && !control_redirect_release);
wire can_issue_control_redirect_fetch =
    control_redirect_valid && if_bus_free_after_ready;
wire can_issue_stream_fetch = if_bus_free_after_ready &&
                              (!fetch_response_now ||
                               (icache_resp_valid && fetch_buf_take &&
                                !fetch_buf_is_control)) &&
                              stream_fetch_window && !control_redirect_valid;
wire can_issue_mul_buffer_fetch =
    mul_buffer_ex_bypass && fetch_spill_valid && !fetch_spill_is_control &&
    if_bus_free_after_ready && !fetch_response_now &&
    !redirect_pending && !control_redirect_valid;
wire can_issue_fetch = if_bus_free_after_ready &&
                       (!fetch_response_now || fetch_response_take) &&
                       fetch_queue_count == 3'd0 &&
                       !fetch_control_pending &&
                       (!redirect_pending || fetch_pc == redirect_delay_pc);
wire can_issue_predicted_control_fetch =
    control_resolving_now &&
    (fetch_buf_take || fetch_response_control_delay_take) &&
    if_bus_free_after_ready && !control_redirect_valid;
`ifdef SIMULATION
wire fetch_ahead_empty_opportunity = mem_blocks_fetch && if_bus_free_after_ready &&
                                     !fetch_response_now && !fetch_buf_valid &&
                                     !fetch_spill_valid && fetch_ahead_control_safe;
wire fetch_ahead_buffered_opportunity = mem_blocks_fetch && if_bus_free_after_ready &&
                                        !fetch_response_now && fetch_buf_valid &&
                                        !fetch_spill_valid && fetch_ahead_control_safe &&
                                        (!fetch_buf_is_control || fetch_buf_predict_taken);
`endif
wire fetch_issue_wants = can_issue_predicted_control_fetch ||
                         can_issue_mul_buffer_fetch ||
                         can_issue_stream_fetch || can_issue_fetch;
wire icache_resp_payload_writable =
    !icache_resp_valid || fetch_issue_wants;
wire predicted_control_lookup_active = if_id_valid && if_id_is_control;
wire [31:0] predicted_control_pc =
    if_id_pred_taken ? redirect_target : if_id_pc + 32'd8;
wire [31:0] fetch_issue_pc =
    predicted_control_lookup_active ? predicted_control_pc : fetch_pc;
wire fetch_issue_cache_ok = predicted_control_lookup_active ||
                            (!(if_id_valid && if_id_is_control) &&
                             !redirect_pending && !control_redirect_valid);
wire fetch_issue_cacheable = fetch_issue_cache_ok &&
                             fetch_issue_pc >= CACHEABLE_LOW && fetch_issue_pc < CACHEABLE_HIGH;
wire [ICACHE_INDEX_BITS-1:0] fetch_issue_index = fetch_issue_pc[ICACHE_TAG_LSB-1:2];
wire [31:ICACHE_TAG_LSB] fetch_issue_tag = fetch_issue_pc[31:ICACHE_TAG_LSB];
wire fetch_issue_hit = fetch_issue_cacheable && icache_valid[fetch_issue_index] &&
                       icache_tag[fetch_issue_index] == fetch_issue_tag;
wire [31:0] fetch_issue_inst = icache_data[fetch_issue_index];
wire [31:0] fetch_issue_second_pc = fetch_issue_pc + 32'd4;
wire [31:0] fetch_issue_after_second_pc = fetch_issue_second_pc + 32'd4;
wire [ICACHE_INDEX_BITS-1:0] fetch_issue_second_index =
    fetch_issue_second_pc[ICACHE_TAG_LSB-1:2];
wire [31:ICACHE_TAG_LSB] fetch_issue_second_tag =
    fetch_issue_second_pc[31:ICACHE_TAG_LSB];
wire fetch_issue_second_hit = fetch_issue_hit &&
                              fetch_issue_second_pc < CACHEABLE_HIGH &&
                              icache_valid[fetch_issue_second_index] &&
                              icache_tag[fetch_issue_second_index] == fetch_issue_second_tag;
wire [31:0] fetch_issue_second_inst = icache_data[fetch_issue_second_index];
wire [5:0] fetch_issue_second_op = fetch_issue_second_inst[31:26];
wire [5:0] fetch_issue_second_func = fetch_issue_second_inst[5:0];
wire fetch_issue_second_is_control =
    (fetch_issue_second_op == 6'b000000 &&
     (fetch_issue_second_func == 6'b001000 ||
      fetch_issue_second_func == 6'b001001)) ||
    fetch_issue_second_op == 6'b000001 ||
    fetch_issue_second_op == 6'b000010 ||
    fetch_issue_second_op == 6'b000011 ||
    fetch_issue_second_op == 6'b000100 ||
    fetch_issue_second_op == 6'b000101 ||
    fetch_issue_second_op == 6'b000110 ||
    fetch_issue_second_op == 6'b000111;
wire fetch_issue_second_is_cond_branch =
    fetch_issue_second_op == 6'b000001 ||
    fetch_issue_second_op == 6'b000100 ||
    fetch_issue_second_op == 6'b000101 ||
    fetch_issue_second_op == 6'b000110 ||
    fetch_issue_second_op == 6'b000111;
wire fetch_issue_second_predict_taken =
    fetch_issue_second_is_cond_branch && fetch_issue_second_inst[15];
wire [5:0] fetch_issue_op = fetch_issue_inst[31:26];
wire [5:0] fetch_issue_func = fetch_issue_inst[5:0];
wire fetch_issue_is_control =
    (fetch_issue_op == 6'b000000 &&
     (fetch_issue_func == 6'b001000 || fetch_issue_func == 6'b001001)) ||
    fetch_issue_op == 6'b000001 || fetch_issue_op == 6'b000010 ||
    fetch_issue_op == 6'b000011 || fetch_issue_op == 6'b000100 ||
    fetch_issue_op == 6'b000101 || fetch_issue_op == 6'b000110 ||
    fetch_issue_op == 6'b000111;
wire fetch_issue_is_cond_branch =
    fetch_issue_op == 6'b000001 || fetch_issue_op == 6'b000100 ||
    fetch_issue_op == 6'b000101 || fetch_issue_op == 6'b000110 ||
    fetch_issue_op == 6'b000111;
wire [4:0] fetch_issue_rs = fetch_issue_inst[25:21];
wire [4:0] fetch_issue_rt = fetch_issue_inst[20:16];
wire fetch_issue_predict_taken =
    fetch_issue_is_cond_branch && fetch_issue_inst[15];
wire [31:0] fetch_issue_predict_target =
    fetch_issue_pc + 32'd4 +
    {{14{fetch_issue_inst[15]}}, fetch_issue_inst[15:0], 2'b00};
wire [31:0] fetch_issue_rs_gpr_value =
    (fetch_issue_rs == 5'd0) ? 32'b0 :
    (pair_mem_forwards_now && pair_mem_wb_addr == fetch_issue_rs) ? pair_mem_wb_data :
    (pair_wb_valid && pair_wb_addr != 5'b0 && pair_wb_addr == fetch_issue_rs) ?
        pair_wb_data :
    (mem_wb_writes_now && mem_wb_wb_addr == fetch_issue_rs) ? mem_wb_wb_data :
    (mul_wb_writes_now && mul_wb_addr == fetch_issue_rs) ? mul_wb_data :
        gpr[fetch_issue_rs];
wire [31:0] fetch_issue_rt_gpr_value =
    (fetch_issue_rt == 5'd0) ? 32'b0 :
    (pair_mem_forwards_now && pair_mem_wb_addr == fetch_issue_rt) ? pair_mem_wb_data :
    (pair_wb_valid && pair_wb_addr != 5'b0 && pair_wb_addr == fetch_issue_rt) ?
        pair_wb_data :
    (mem_wb_writes_now && mem_wb_wb_addr == fetch_issue_rt) ? mem_wb_wb_data :
    (mul_wb_writes_now && mul_wb_addr == fetch_issue_rt) ? mul_wb_data :
        gpr[fetch_issue_rt];
wire response_branch_id_ex_rs_match =
    id_ex_valid && id_ex_wb_en && id_ex_wb_addr != 5'b0 &&
    id_ex_wb_addr == fetch_response_rs;
wire response_branch_id_ex_rt_match =
    id_ex_valid && id_ex_wb_en && id_ex_wb_addr != 5'b0 &&
    id_ex_wb_addr == fetch_response_rt;
wire response_branch_pair_ex_ready =
    branch_bundle_predictor_rs != 5'b0 &&
    pair_ex_valid && pair_ex_wb_addr == branch_bundle_predictor_rs &&
    pair_ex_pc == branch_bundle_predictor_target_pc + 32'd4 &&
    pair_ex_op == 6'b001001;
wire [31:0] response_branch_rs_value =
    pair_ex_alu_result;
wire [31:0] response_branch_rt_value =
    branch_bundle_predictor_compare_value;
assign response_branch_taken =
    response_branch_rs_value != response_branch_rt_value;
wire [31:0] response_branch_target_inst = branch_bundle_predictor_target_inst;
wire [4:0] response_branch_target_rs = response_branch_target_inst[25:21];
wire [4:0] response_branch_target_rt = response_branch_target_inst[20:16];
wire [31:0] response_branch_target_rs_value =
    (response_branch_target_rs == 5'b0) ? 32'b0 :
    (pair_mem_forwards_now && pair_mem_wb_addr == response_branch_target_rs) ?
        pair_mem_wb_data :
    (pair_wb_valid && pair_wb_addr != 5'b0 &&
     pair_wb_addr == response_branch_target_rs) ? pair_wb_data :
    (mem_wb_writes_now && mem_wb_wb_addr == response_branch_target_rs) ?
        mem_wb_wb_data :
    (mul_wb_writes_now && mul_wb_addr == response_branch_target_rs) ?
        mul_wb_data : gpr[response_branch_target_rs];
wire [31:0] response_branch_target_rt_value =
    (response_branch_target_rt == 5'b0) ? 32'b0 :
    (pair_mem_forwards_now && pair_mem_wb_addr == response_branch_target_rt) ?
        pair_mem_wb_data :
    (pair_wb_valid && pair_wb_addr != 5'b0 &&
     pair_wb_addr == response_branch_target_rt) ? pair_wb_data :
    (mem_wb_writes_now && mem_wb_wb_addr == response_branch_target_rt) ?
        mem_wb_wb_data :
    (mul_wb_writes_now && mul_wb_addr == response_branch_target_rt) ?
        mul_wb_data : gpr[response_branch_target_rt];
wire [31:0] response_branch_target_next_pc =
    branch_bundle_predictor_target_pc + 32'd4;
wire [31:0] response_branch_target_next_inst =
    branch_bundle_predictor_target_next_inst;
wire [31:0] response_branch_delay_inst = branch_bundle_predictor_delay_inst;
wire [5:0] response_branch_delay_op = response_branch_delay_inst[31:26];
wire [5:0] response_branch_delay_func = response_branch_delay_inst[5:0];
wire [4:0] response_branch_delay_rs = response_branch_delay_inst[25:21];
wire [4:0] response_branch_delay_rt = response_branch_delay_inst[20:16];
wire [31:0] response_branch_delay_rs_value =
    (response_branch_delay_rs == 5'b0) ? 32'b0 :
    (pair_mem_forwards_now && pair_mem_wb_addr == response_branch_delay_rs) ?
        pair_mem_wb_data :
    (pair_wb_valid && pair_wb_addr != 5'b0 &&
     pair_wb_addr == response_branch_delay_rs) ? pair_wb_data :
    (mem_wb_writes_now && mem_wb_wb_addr == response_branch_delay_rs) ?
        mem_wb_wb_data :
    (mul_wb_writes_now && mul_wb_addr == response_branch_delay_rs) ?
        mul_wb_data : gpr[response_branch_delay_rs];
wire recent_fetch_pair_target_hit =
    recent_fetch_pair_valid && recent_fetch_pair_pc0 == id_branch_target &&
    recent_fetch_pair_pc1 == id_branch_target + 32'd4;
wire [5:0] recent_fetch_pair_target_op = recent_fetch_pair_inst0[31:26];
wire [5:0] recent_fetch_pair_target_func = recent_fetch_pair_inst0[5:0];
wire recent_fetch_pair_target_is_control =
    (recent_fetch_pair_target_op == 6'b000000 &&
     (recent_fetch_pair_target_func == 6'b001000 ||
      recent_fetch_pair_target_func == 6'b001001)) ||
    recent_fetch_pair_target_op == 6'b000001 ||
    recent_fetch_pair_target_op == 6'b000010 ||
    recent_fetch_pair_target_op == 6'b000011 ||
    recent_fetch_pair_target_op == 6'b000100 ||
    recent_fetch_pair_target_op == 6'b000101 ||
    recent_fetch_pair_target_op == 6'b000110 ||
    recent_fetch_pair_target_op == 6'b000111;
wire branch_bundle_train =
    fetch_response_delay_bundle && if_id_inst[31:26] == 6'b000101 &&
    id_branch_taken && recent_fetch_pair_target_hit &&
    delay_bundle_op == 6'b001001 && !recent_fetch_pair_target_is_control &&
    recent_fetch_pair_inst1[31:26] == 6'b001001 &&
    (delay_bundle_wb_addr == 5'b0 ||
     delay_bundle_wb_addr != if_id_inst[20:16]);
assign fetch_response_branch_bundle =
    fetch_response_take && !if_id_valid &&
    branch_bundle_predictor_valid &&
    branch_bundle_predictor_pc == fetch_response_pc &&
    response_branch_pair_ex_ready;
wire branch_bundle_compare_reg_written =
    branch_bundle_predictor_valid &&
    branch_bundle_predictor_compare_reg != 5'b0 &&
    ((id_advance && id_wb_en &&
      id_wb_addr == branch_bundle_predictor_compare_reg) ||
     (((pair_issue || decode_alu_load_issue) || mul_buffer_ex_bypass ||
       fetch_response_delay_bundle) &&
      delay_bundle_wb_en &&
      delay_bundle_wb_addr == branch_bundle_predictor_compare_reg) ||
     (fetch_response_branch_bundle &&
      response_branch_delay_rt == branch_bundle_predictor_compare_reg));
wire mul_buffer_spill_lookup_continuation =
    can_issue_mul_buffer_fetch && fetch_issue_hit && !fetch_issue_is_control;
wire mul_buffer_lookup_continuation =
    mul_buffer_ex_bypass && !fetch_spill_valid &&
    fetch_issue_wants && fetch_issue_hit && !fetch_issue_is_control;
(* keep = "true" *) wire mul_buffer_lookup_continuation_queue =
    mul_buffer_ex_bypass && !fetch_spill_valid &&
    fetch_issue_wants && fetch_issue_hit && !fetch_issue_is_control;
wire delay_bundle_lookup_continuation =
    fetch_response_delay_bundle && can_issue_predicted_control_fetch &&
    fetch_issue_hit;
wire delay_bundle_continuation = delay_bundle_lookup_continuation;
wire delay_bundle_continuation_second =
    delay_bundle_lookup_continuation && fetch_issue_second_hit;
wire decode_fused_lookahead_shape =
    fused_load_pending && delay_bundle_lookup_continuation &&
    fetch_issue_second_hit && storeq_can_reserve_fused &&
    fetch_issue_inst[31:26] == 6'b100011 &&
    fetch_issue_second_inst[31:26] == 6'b101011 &&
    fetch_issue_inst[20:16] != 5'b0 &&
    fetch_issue_second_inst[20:16] == fetch_issue_inst[20:16] &&
    fetch_issue_second_inst[25:21] != fetch_issue_inst[20:16];
wire [31:0] delay_bundle_continuation_pc = fetch_issue_pc;
wire [31:0] delay_bundle_continuation_inst = fetch_issue_inst;
wire [31:0] delay_bundle_continuation_rs_value = fetch_issue_rs_gpr_value;
wire [31:0] delay_bundle_continuation_rt_value = fetch_issue_rt_gpr_value;
wire delay_bundle_continuation_predict_taken = fetch_issue_predict_taken;
wire delay_bundle_continuation_is_control = fetch_issue_is_control;
wire [31:0] delay_bundle_continuation_predict_target = fetch_issue_predict_target;
wire [31:0] delay_bundle_continuation_second_pc = fetch_issue_second_pc;
wire [31:0] delay_bundle_continuation_second_inst = fetch_issue_second_inst;
wire fetch_issue_dual_hit = fetch_issue_second_hit &&
                            fetch_queue_count == 3'd0 &&
                            !(icache_resp_valid && fetch_response_is_control);
wire [31:0] fetch_issue_next_pc =
    fetch_issue_dual_hit ? fetch_issue_after_second_pc : fetch_issue_second_pc;
wire [ICACHE_INDEX_BITS-1:0] if_req_index = if_req_pc[ICACHE_TAG_LSB-1:2];
wire if_req_cacheable = if_req_pc >= CACHEABLE_LOW && if_req_pc < CACHEABLE_HIGH;
wire [ICACHE_INDEX_BITS-1:0] ex_mem_addr_index = ex_mem_mem_addr[ICACHE_TAG_LSB-1:2];
wire [31:ICACHE_TAG_LSB] ex_mem_addr_icache_tag = ex_mem_mem_addr[31:ICACHE_TAG_LSB];
wire ex_mem_addr_icache_cacheable =
    ex_mem_mem_addr >= CACHEABLE_LOW && ex_mem_mem_addr < CACHEABLE_HIGH;
wire [31:2] dcache_fused_invalidate_addr =
    dcache_fused_invalidate_decode ? dcache_fused_invalidate_decode_addr :
                                     dcache_fused_invalidate_ex_addr;
wire [DCACHE_INDEX_BITS-1:0] dcache_fused_invalidate_index =
    dcache_fused_invalidate_addr[DCACHE_TAG_LSB-1:3];
wire [ICACHE_INDEX_BITS-1:0] dcache_fused_icache_invalidate_index =
    dcache_fused_invalidate_addr[ICACHE_TAG_LSB-1:2];
wire [31:ICACHE_TAG_LSB] dcache_fused_icache_invalidate_tag =
    dcache_fused_invalidate_addr[31:ICACHE_TAG_LSB];
wire icache_invalidate_active_valid =
    icache_invalidate_valid || dcache_fused_invalidate_valid;
wire [ICACHE_INDEX_BITS-1:0] icache_invalidate_active_index =
    dcache_fused_invalidate_valid ? dcache_fused_icache_invalidate_index :
                                    icache_invalidate_index;
wire [31:ICACHE_TAG_LSB] icache_invalidate_active_tag =
    dcache_fused_invalidate_valid ? dcache_fused_icache_invalidate_tag :
                                    icache_invalidate_tag;
wire icache_invalidate_hit =
    icache_invalidate_active_valid &&
    icache_valid[icache_invalidate_active_index] &&
    icache_tag[icache_invalidate_active_index] == icache_invalidate_active_tag;
wire [31:2] icache_invalidate_active_word = {
    icache_invalidate_active_tag, icache_invalidate_active_index
};
wire branch_bundle_predictor_invalidate =
    branch_bundle_predictor_valid && icache_invalidate_active_valid &&
    (icache_invalidate_active_word == branch_bundle_predictor_pc[31:2] ||
     icache_invalidate_active_word ==
         branch_bundle_predictor_pc[31:2] + 30'd1 ||
     icache_invalidate_active_word == branch_bundle_predictor_target_pc[31:2] ||
     icache_invalidate_active_word ==
         branch_bundle_predictor_target_pc[31:2] + 30'd1);
wire [DCACHE_INDEX_BITS-1:0] bus_dcache_index = bus_addr[DCACHE_TAG_LSB-1:3];
wire bus_dcache_word = bus_addr[2];
wire bus_dcache_cacheable = bus_addr >= 32'h8040_0000 && bus_addr < 32'h8080_0000;
wire [1:0] bus_dcache_word_valid = bus_dcache_word ? 2'b10 : 2'b01;
wire [63:0] bus_dcache_base_data =
    (bus_owner == BUS_DCPF) ? dcache_prefetch_active_data : dcache_read_data;
wire [31:0] bus_dcache_response_word =
    (bus_owner == BUS_MEM) ? storeq_bus_merged_word : bus_rdata;
wire [63:0] bus_dcache_fill_data =
    bus_dcache_word ? {bus_dcache_response_word, bus_dcache_base_data[31:0]} :
                      {bus_dcache_base_data[63:32], bus_dcache_response_word};
wire [1:0] bus_dcache_fill_bits =
    dcache_mem_tag_match ?
    (dcache_mem_valid_bits | bus_dcache_word_valid) :
    bus_dcache_word_valid;
wire dcache_fill_complete =
    bus_valid && bus_ready &&
    (bus_owner == BUS_MEM || bus_owner == BUS_DCPF) && bus_dcache_cacheable &&
    !bus_write && (bus_owner == BUS_DCPF || !ex_mem_no_allocate) &&
    (bus_owner != BUS_DCPF ||
     (!dcache_prefetch_active_stream && !dcache_prefetch_killed));
wire dcache_ram_store_write = dcache_store_cache_complete;
wire [1:0] dcache_store_word_valid = dcache_mem_word ? 2'b10 : 2'b01;
wire [1:0] dcache_store_valid_bits =
    dcache_mem_tag_match ?
    (dcache_mem_valid_bits | dcache_store_word_valid) :
    dcache_store_word_valid;
wire [1:0] dcache_fill_valid_bits =
    (bus_owner == BUS_DCPF) ?
    (dcache_prefetch_active_bits | bus_dcache_word_valid) :
    bus_dcache_fill_bits;
wire dcache_fill_way = 1'b0;
wire dcache_fill_same_store_slot =
    dcache_ram_store_write && dcache_mem_index == bus_dcache_index &&
    dcache_mem_selected_way == dcache_fill_way;
wire dcache_fill_superseded_by_store =
    dcache_fill_same_store_slot &&
    (dcache_mem_tag != bus_addr[DCACHE_TAG_MSB:DCACHE_TAG_LSB] ||
     dcache_mem_word == bus_dcache_word);
wire dcache_update_select_deferred =
    dcache_update_deferred_valid && !dcache_ram_store_write;
wire dcache_ram_fill_write =
    !dcache_ram_store_write && !dcache_update_deferred_valid &&
    dcache_fill_complete;
wire dcache_update_deferred_pop = dcache_update_select_deferred;
wire dcache_update_deferred_push =
    dcache_fill_complete && !dcache_fill_superseded_by_store &&
    (dcache_ram_store_write || dcache_update_deferred_valid);
wire dcache_update_deferred_refill =
    dcache_update_deferred_pop && dcache_update_deferred_push;
wire dcache_update_deferred_pending_same_line =
    dcache_update_select_deferred && dcache_update_pending_valid &&
    dcache_update_deferred_index == dcache_update_pending_index &&
    dcache_update_deferred_way == dcache_update_pending_way &&
    dcache_update_deferred_tag == dcache_update_pending_tag;
wire [63:0] dcache_update_deferred_merged_data =
    !dcache_update_deferred_pending_same_line ? dcache_update_deferred_data :
    dcache_update_deferred_word ?
        {dcache_update_deferred_data[63:32], dcache_update_pending_data[31:0]} :
        {dcache_update_pending_data[63:32], dcache_update_deferred_data[31:0]};
wire [1:0] dcache_update_deferred_merged_valid_bits =
    dcache_update_deferred_pending_same_line ?
    (dcache_update_deferred_valid_bits | dcache_update_pending_valid_bits) :
    dcache_update_deferred_valid_bits;
wire dcache_update_capture_valid =
    dcache_ram_store_write || dcache_update_select_deferred || dcache_ram_fill_write;
wire [DCACHE_INDEX_BITS-1:0] dcache_update_capture_index =
    dcache_ram_store_write ? dcache_mem_index :
    dcache_update_select_deferred ? dcache_update_deferred_index :
                                     bus_dcache_index;
wire dcache_update_capture_way = 1'b0;
wire dcache_update_capture_word =
    dcache_ram_store_write ? dcache_mem_word :
    dcache_update_select_deferred ? dcache_update_deferred_word :
                                     bus_dcache_word;
wire [63:0] dcache_update_capture_data =
    dcache_ram_store_write ? dcache_store_line_data :
    dcache_update_select_deferred ? dcache_update_deferred_merged_data :
                                     bus_dcache_fill_data;
wire [DCACHE_TAG_BITS-1:0] dcache_update_capture_tag =
    dcache_ram_store_write ? dcache_mem_tag :
    dcache_update_select_deferred ? dcache_update_deferred_tag :
                                     bus_addr[DCACHE_TAG_MSB:DCACHE_TAG_LSB];
wire [1:0] dcache_update_capture_valid_bits =
    dcache_ram_store_write ? dcache_store_valid_bits :
    dcache_update_select_deferred ? dcache_update_deferred_merged_valid_bits :
                                     dcache_fill_valid_bits;
wire dcache_prefetch_store_conflict =
    bus_valid && bus_owner == BUS_DCPF && !dcache_prefetch_active_stream &&
    dcache_ram_store_write &&
    dcache_mem_index == bus_dcache_index &&
    dcache_mem_selected_way == dcache_prefetch_active_way;
wire [DCACHE_INDEX_BITS-1:0] dcache_forward_lookup_index =
    dcache_lookup_advance ? dcache_read_index : dcache_mem_index;
wire [DCACHE_TAG_BITS-1:0] dcache_forward_lookup_tag =
    dcache_lookup_advance ?
        dcache_ex_addr_result[DCACHE_TAG_MSB:DCACHE_TAG_LSB] : dcache_mem_tag;
wire dcache_forward_lookup_word =
    dcache_lookup_advance ? dcache_ex_addr_result[2] : dcache_mem_word;
wire dcache_forward_next_pending_hit_way0 =
    dcache_update_capture_valid &&
    dcache_update_capture_index == dcache_forward_lookup_index;
wire dcache_forward_next_pending_hit_way1 = 1'b0;
wire dcache_forward_next_applied_hit_way0 =
    dcache_update_pending_valid &&
    dcache_update_pending_index == dcache_forward_lookup_index;
wire dcache_forward_next_applied_hit_way1 = 1'b0;
wire dcache_forward_next_pending_tag_match =
    dcache_update_capture_valid && (|dcache_update_capture_valid_bits) &&
    dcache_update_capture_tag == dcache_forward_lookup_tag;
wire dcache_forward_next_pending_word_hit =
    dcache_forward_next_pending_tag_match &&
    dcache_update_capture_valid_bits[dcache_forward_lookup_word];
wire dcache_forward_next_applied_tag_match =
    dcache_update_pending_valid && (|dcache_update_pending_valid_bits) &&
    dcache_update_pending_tag == dcache_forward_lookup_tag;
wire dcache_forward_next_applied_word_hit =
    dcache_forward_next_applied_tag_match &&
    dcache_update_pending_valid_bits[dcache_forward_lookup_word];
wire [DCACHE_INDEX_BITS-1:0] dcache_ram_write_index =
    dcache_update_pending_index;
wire dcache_ram_write_way = 1'b0;
wire dcache_ram_write_low =
    dcache_update_pending_valid && !dcache_update_pending_word;
wire dcache_ram_write_high =
    dcache_update_pending_valid && dcache_update_pending_word;
wire [31:0] dcache_ram_write_data =
    dcache_update_pending_word ? dcache_update_pending_data[63:32] :
                                 dcache_update_pending_data[31:0];
wire [31:0] ex_fused_load_base =
    (pair_mem_forwards_now && pair_mem_wb_addr == id_ex_rs) ?
        pair_mem_wb_data :
    (ex_mem_valid && ex_mem_wb_en && !ex_mem_mem_read &&
     ex_mem_wb_addr != 5'b0 && ex_mem_wb_addr == id_ex_rs) ?
        ex_mem_wb_data :
    (pair_wb_valid && pair_wb_addr != 5'b0 && pair_wb_addr == id_ex_rs) ?
        pair_wb_data :
    (mem_wb_writes_now && mem_wb_wb_addr == id_ex_rs) ?
        mem_wb_wb_data :
    (mul_stage_valid && mul_stage_wb_addr != 5'b0 &&
     mul_stage_wb_addr == id_ex_rs) ?
        mul_stage_data :
    (mul_prod_valid && mul_prod_wb_addr != 5'b0 &&
     mul_prod_wb_addr == id_ex_rs) ?
        mul_prod_data :
    (mul_wb_valid && mul_wb_addr != 5'b0 && mul_wb_addr == id_ex_rs) ?
        mul_wb_data :
        id_ex_rs_value;
wire [31:0] ex_fused_load_addr = ex_fused_load_base + ex_imm_sext;
wire [31:0] ex_fused_store_base =
    (pair_mem_forwards_now && pair_mem_wb_addr == id_rs) ?
        pair_mem_wb_data :
    (ex_mem_valid && ex_mem_wb_en && !ex_mem_mem_read &&
     ex_mem_wb_addr != 5'b0 && ex_mem_wb_addr == id_rs) ?
        ex_mem_wb_data :
    (pair_wb_valid && pair_wb_addr != 5'b0 && pair_wb_addr == id_rs) ?
        pair_wb_data :
    (mem_wb_writes_now && mem_wb_wb_addr == id_rs) ?
        mem_wb_wb_data :
    (mul_wb_valid && mul_wb_addr != 5'b0 && mul_wb_addr == id_rs) ?
        mul_wb_data :
        id_rs_gpr;
wire [31:0] ex_fused_store_addr =
    ex_fused_store_base + {{16{id_imm[15]}}, id_imm};
wire ex_fused_load_store_issue =
    can_issue_ex_direct_load && !id_ex_older_load_input &&
    id_advance && load_to_store_data_fusion &&
    ex_fused_load_addr[1:0] == 2'b00 &&
    ex_fused_load_addr >= 32'h8000_0000 &&
    ex_fused_load_addr < 32'h8040_0000 &&
    id_ex_mem_size == SIZE_WORD && id_mem_size == SIZE_WORD &&
    ex_fused_store_addr[1:0] == 2'b00 &&
    ex_fused_store_addr >= 32'h8040_0000 &&
    ex_fused_store_addr < 32'h8080_0000 &&
    (!fused_load_pending || fused_load_response) &&
    storeq_can_reserve_fused &&
    !pair_issue &&
    !icache_invalidate_valid && !dcache_update_pending_valid &&
    !dcache_update_deferred_valid && !dcache_update_capture_valid;
wire decode_fused_load_base_ex_dependency =
    id_ex_valid && id_ex_wb_en && !id_ex_mem_read && !id_ex_is_mul &&
    id_ex_wb_addr != 5'b0 && id_ex_wb_addr == id_rs;
wire decode_fused_store_base_ex_dependency =
    id_ex_valid && id_ex_wb_en && !id_ex_mem_read && !id_ex_is_mul &&
    id_ex_wb_addr != 5'b0 && id_ex_wb_addr == fetch_buf_rs;
wire decode_fused_ex_forward_ready =
    ex_registered_result_supported &&
    !id_ex_dynamic_rs_input && !id_ex_dynamic_rt_input;
wire decode_fused_load_base_ex_forward =
    decode_fused_load_base_ex_dependency && decode_fused_ex_forward_ready;
wire decode_fused_store_base_ex_forward =
    decode_fused_store_base_ex_dependency && decode_fused_ex_forward_ready;
wire decode_fused_load_base_ex_unready =
    decode_fused_load_base_ex_dependency && !decode_fused_ex_forward_ready;
wire decode_fused_store_base_ex_unready =
    decode_fused_store_base_ex_dependency && !decode_fused_ex_forward_ready;
wire decode_fused_ex_forward_unready =
    decode_fused_load_base_ex_unready || decode_fused_store_base_ex_unready;
wire [31:0] decode_fused_load_base =
    decode_fused_load_base_ex_forward ? ex_registered_alu_result :
                                        id_rs_nonfused_value;
wire [31:0] decode_fused_store_base =
    decode_fused_store_base_ex_forward ? ex_registered_alu_result :
                                         fetch_buf_rs_gpr_value;
wire [31:0] decode_fused_load_addr =
    decode_fused_load_base + {{16{id_imm[15]}}, id_imm};
wire [31:0] decode_fused_store_addr =
    decode_fused_store_base +
    {{16{fetch_buf_inst[15]}}, fetch_buf_inst[15:0]};
wire decode_fused_load_region_safe =
    decode_fused_load_base[31:22] == 10'h200 &&
    (id_imm[15] ? decode_fused_load_base[21:15] != 7'h00 :
                  decode_fused_load_base[21:15] != 7'h7f);
wire decode_fused_store_region_safe =
    decode_fused_store_base[31:22] == 10'h201 &&
    (fetch_buf_inst[15] ? decode_fused_store_base[21:15] != 7'h00 :
                          decode_fused_store_base[21:15] != 7'h7f);
wire decode_fused_load_aligned =
    decode_fused_load_base[1:0] + id_imm[1:0] == 2'b00;
wire decode_fused_store_aligned =
    decode_fused_store_base[1:0] + fetch_buf_inst[1:0] == 2'b00;
wire decode_fused_id_ex_unresolved =
    id_ex_valid && id_ex_wb_en && id_ex_wb_addr != 5'b0 &&
    (id_ex_mem_read || id_ex_is_mul) &&
    (id_ex_wb_addr == id_rs || id_ex_wb_addr == fetch_buf_rs ||
     id_ex_wb_addr == id_wb_addr);
wire decode_fused_ex_mem_unresolved =
    ex_mem_valid && ex_mem_wb_en && ex_mem_mem_read &&
    ex_mem_wb_addr != 5'b0 &&
    (ex_mem_wb_addr == id_rs || ex_mem_wb_addr == fetch_buf_rs ||
     ex_mem_wb_addr == id_wb_addr);
wire decode_fused_pair_ex_unresolved =
    pair_ex_valid && pair_ex_wb_addr != 5'b0 &&
    (pair_ex_wb_addr == id_rs || pair_ex_wb_addr == fetch_buf_rs ||
     pair_ex_wb_addr == id_wb_addr);
wire decode_fused_mul_unresolved =
    ((mul_stage_valid && mul_stage_wb_addr != 5'b0 &&
      (mul_stage_wb_addr == id_rs || mul_stage_wb_addr == fetch_buf_rs ||
       mul_stage_wb_addr == id_wb_addr)) ||
     (mul_prod_valid && mul_prod_wb_addr != 5'b0 &&
      (mul_prod_wb_addr == id_rs || mul_prod_wb_addr == fetch_buf_rs ||
       mul_prod_wb_addr == id_wb_addr)) ||
     (mul_wb_valid && mul_wb_addr != 5'b0 &&
      (mul_wb_addr == id_rs || mul_wb_addr == fetch_buf_rs ||
       mul_wb_addr == id_wb_addr)));
wire decode_fused_response_base_dependency =
    fused_load_response && fused_load_wb_addr != 5'b0 &&
    (fused_load_wb_addr == id_rs || fused_load_wb_addr == fetch_buf_rs);
wire decode_load_preissue_id_ex_unresolved =
    id_ex_valid && id_ex_wb_en && id_ex_wb_addr != 5'b0 &&
    id_ex_mem_read && id_ex_wb_addr == id_rs;
wire decode_load_preissue_ex_mem_unresolved =
    ex_mem_valid && ex_mem_wb_en && ex_mem_mem_read &&
    ex_mem_wb_addr != 5'b0 && ex_mem_wb_addr == id_rs;
wire decode_load_preissue_pair_ex_unresolved =
    pair_ex_valid && pair_ex_wb_addr != 5'b0 &&
    pair_ex_wb_addr == id_rs;
wire [DCACHE_INDEX_BITS-1:0] dcache_early_decode_index =
    decode_fused_load_addr[DCACHE_TAG_LSB-1:3];
wire decode_load_preissue =
    id_advance && !id_ex_older_load_input &&
    dcache_no_allocate_mode && dcache_no_allocate_remaining != 14'b0 &&
    id_mem_read && id_mem_size == SIZE_WORD &&
    id_wb_en && id_wb_addr != 5'b0 &&
    decode_fused_load_addr[1:0] == 2'b00 &&
    decode_fused_load_addr >= 32'h8040_0000 &&
    decode_fused_load_addr < 32'h8080_0000 &&
    !mem_stall && !mul_pipe_block && bus_free_after_ready && !mem_active &&
    !(id_ex_valid && (id_ex_mem_read || id_ex_mem_write || id_ex_is_mul)) &&
    !mul_stage_valid && !mul_prod_valid &&
    !decode_load_preissue_id_ex_unresolved &&
    !decode_load_preissue_ex_mem_unresolved &&
    !decode_load_preissue_pair_ex_unresolved &&
    !decode_fused_load_base_ex_unready &&
    !fused_load_pending &&
    (!storeq_valid0 || storeq_drain_complete) &&
    !mem_store_enqueue_complete;
wire decode_fused_pair_shape =
    id_advance && id_mem_read && id_mem_size == SIZE_WORD &&
    id_wb_en && id_wb_addr != 5'b0 &&
    fetch_buf_take && fetch_buf_pc == if_id_pc + 32'd4 &&
    fetch_buf_op == 6'b101011 && fetch_buf_rt == id_wb_addr &&
    fetch_buf_rs != id_wb_addr;
wire decode_fused_cold_issue =
    decode_fused_pair_shape && !mem_stall && !mul_pipe_block &&
    !id_ex_older_load_input &&
    !bus_valid && !mem_active && !can_issue_ex_direct_load &&
    !(id_ex_valid && (id_ex_mem_read || id_ex_mem_write)) &&
    !decode_fused_ex_forward_unready &&
    !decode_fused_response_base_dependency &&
    !decode_fused_id_ex_unresolved && !decode_fused_ex_mem_unresolved &&
    !decode_fused_pair_ex_unresolved && !decode_fused_mul_unresolved &&
    decode_fused_load_region_safe && decode_fused_load_aligned &&
    decode_fused_store_region_safe && decode_fused_store_aligned &&
    !fused_load_pending &&
    storeq_can_reserve_fused &&
    !mem_store_enqueue_complete && !icache_invalidate_valid &&
    !dcache_update_pending_valid && !dcache_update_deferred_valid &&
    !dcache_update_capture_valid;
wire decode_fused_response_issue =
    decode_fused_pair_hint && fused_load_response &&
    !mem_stall && !mul_pipe_block && !mem_active &&
    decode_fused_load_region_safe && decode_fused_load_aligned &&
    decode_fused_store_region_safe && decode_fused_store_aligned &&
    !mem_store_enqueue_complete && !icache_invalidate_valid &&
    !dcache_update_pending_valid && !dcache_update_deferred_valid &&
    !dcache_update_capture_valid;
wire decode_fused_direct_issue =
    decode_fused_cold_issue || decode_fused_response_issue;
`ifdef SIMULATION
wire decode_fused_full_response_safe =
    decode_fused_pair_shape && !mem_stall && !mul_pipe_block &&
    !id_ex_older_load_input && bus_free_after_ready && !mem_active &&
    !can_issue_ex_direct_load &&
    !(id_ex_valid && (id_ex_mem_read || id_ex_mem_write)) &&
    !decode_fused_ex_forward_unready &&
    !decode_fused_response_base_dependency &&
    !decode_fused_id_ex_unresolved && !decode_fused_ex_mem_unresolved &&
    !decode_fused_pair_ex_unresolved && !decode_fused_mul_unresolved &&
    decode_fused_load_region_safe && decode_fused_load_aligned &&
    decode_fused_store_region_safe && decode_fused_store_aligned &&
    (!fused_load_pending || fused_load_response) &&
    storeq_can_reserve_fused_without_hint &&
    !mem_store_enqueue_complete && !icache_invalidate_valid &&
    !dcache_update_pending_valid && !dcache_update_deferred_valid &&
    !dcache_update_capture_valid;
`endif
wire decode_fused_load_store_issue = decode_fused_direct_issue;
wire fused_load_store_issue =
    ex_fused_load_store_issue || decode_fused_load_store_issue;
wire decoupled_load_issue = fused_load_store_issue || decode_alu_load_issue;
wire [31:0] fused_store_addr =
    decode_fused_direct_issue ? decode_fused_store_addr : ex_fused_store_addr;
wire [31:0] fused_issue_load_addr =
    decode_alu_load_issue ? decode_alu_load_addr :
    decode_fused_direct_issue ? decode_fused_load_addr : ex_fused_load_addr;
wire [31:0] fused_issue_load_pc =
    decode_alu_load_issue ? delay_bundle_pc :
    decode_fused_direct_issue ? if_id_pc : id_ex_pc;
wire [4:0] fused_issue_load_wb_addr =
    decode_alu_load_issue ? delay_bundle_wb_addr :
    decode_fused_direct_issue ? id_wb_addr : id_ex_wb_addr;
wire [1:0] fused_issue_load_size =
    (decode_fused_load_store_issue || decode_alu_load_issue) ?
        SIZE_WORD : id_ex_mem_size;
wire fused_issue_load_signed =
    (decode_fused_load_store_issue || decode_alu_load_issue) ?
        1'b0 : id_ex_mem_signed;
wire decode_fused_lookup_continuation =
    decode_fused_load_store_issue && can_issue_stream_fetch &&
    fetch_queue_count == 3'd1 && fetch_issue_hit;
wire pair_lookup_continuation =
    decode_fused_lookup_continuation;
wire [7:0] fused_load_byte =
    (fused_load_addr[1:0] == 2'b00) ? bus_rdata[7:0] :
    (fused_load_addr[1:0] == 2'b01) ? bus_rdata[15:8] :
    (fused_load_addr[1:0] == 2'b10) ? bus_rdata[23:16] : bus_rdata[31:24];
wire [31:0] fused_load_value =
    (fused_load_size == SIZE_BYTE) ?
        {{24{fused_load_signed && fused_load_byte[7]}}, fused_load_byte} :
        bus_rdata;
wire storeq_enqueue_fused = fused_load_response && fused_load_has_store;
wire storeq_enqueue = storeq_enqueue_fused || storeq_enqueue_normal;
wire storeq_enqueue_slot = storeq_head ^ storeq_count[0];

wire dcache_demand_prefetch_create =
    bus_valid && bus_ready && bus_owner == BUS_MEM && bus_dcache_cacheable &&
    !bus_write && !ex_mem_no_allocate &&
    !bus_dcache_word && !bus_dcache_fill_bits[1];
wire dcache_prefetch_response =
    bus_valid && bus_ready && bus_owner == BUS_DCPF;
wire dcache_stream_response =
    dcache_prefetch_response && dcache_prefetch_active_stream;
wire [31:0] dcache_stream_store_addr =
    storeq_enqueue_fused ? fused_store_pending_addr : ex_mem_mem_addr;
wire dcache_stream_store_event = storeq_enqueue;
wire dcache_stream_buffer_store_conflict =
    dcache_stream_store_event && dcache_stream_valid &&
    dcache_stream_store_addr[31:2] == dcache_stream_addr[31:2];
wire dcache_stream_request_store_conflict =
    dcache_stream_store_event && dcache_stream_request_valid &&
    dcache_stream_store_addr[31:2] == dcache_stream_request_addr[31:2];
wire dcache_stream_active_store_conflict =
    dcache_stream_store_event && bus_valid && bus_owner == BUS_DCPF &&
    dcache_prefetch_active_stream &&
    dcache_stream_store_addr[31:2] == bus_addr[31:2];
wire dcache_stream_request_available =
    dcache_stream_request_valid && !dcache_demand_prefetch_create;
wire dcache_prefetch_issue_ready =
    bus_free_after_ready && !mem_blocks_fetch && !storeq_valid0 &&
    !fused_load_pending && !store_bus_busy && !dcache_ram_store_write;
wire can_issue_dcache_prefetch_normal =
    DCACHE_PREFETCH_ENABLE && dcache_prefetch_valid &&
    dcache_prefetch_issue_ready;
wire can_issue_dcache_prefetch_stream =
    DCACHE_PREFETCH_ENABLE && !dcache_prefetch_valid &&
    dcache_stream_request_available && dcache_prefetch_issue_ready;
wire dcache_prefetch_launch_stream = can_issue_dcache_prefetch_stream;
wire can_issue_dcache_prefetch =
    can_issue_dcache_prefetch_normal || can_issue_dcache_prefetch_stream;

assign debug_pc = fetch_pc;

dcache_data_ram #(
    .ADDR_WIDTH(DCACHE_INDEX_BITS),
    .DATA_WIDTH(32)
) dcache_data_way0_low_ram (
    .clk(clk),
    .read_en(dcache_lookup_advance),
    .read_addr(dcache_read_index),
    .read_data(dcache_ram_read_way0_low),
    .write_en(dcache_ram_write_low && !dcache_ram_write_way),
    .write_addr(dcache_ram_write_index),
    .write_data(dcache_ram_write_data)
);

dcache_data_ram #(
    .ADDR_WIDTH(DCACHE_INDEX_BITS),
    .DATA_WIDTH(32)
) dcache_data_way0_high_ram (
    .clk(clk),
    .read_en(dcache_lookup_advance),
    .read_addr(dcache_read_index),
    .read_data(dcache_ram_read_way0_high),
    .write_en(dcache_ram_write_high && !dcache_ram_write_way),
    .write_addr(dcache_ram_write_index),
    .write_data(dcache_ram_write_data)
);

mul_pipeline u_mul_pipeline (
    .clk(clk),
    .reset(reset),
    .stall(mem_stall),
    .issue_valid(id_ex_is_mul),
    .issue_pc(id_ex_pc),
    .issue_wb_addr(id_ex_wb_addr),
    .issue_a(ex_rs_signed_base),
    .issue_b(ex_rt_signed_base),
    .wb_port_available(!mem_wb_writes_now),
    .wb_supersede(mul_wb_superseded),
    .stage_valid(mul_stage_valid),
    .stage_wb_addr(mul_stage_wb_addr),
    .stage_data(mul_stage_data),
    .prod_valid(mul_prod_valid),
    .prod_wb_addr(mul_prod_wb_addr),
    .prod_data(mul_prod_data),
    .prod_supersede(mul_prod_superseded),
    .wb_valid(mul_wb_valid),
    .wb_pc(mul_wb_pc),
    .wb_addr(mul_wb_addr),
    .wb_data(mul_wb_data),
    .wb_write(mul_wb_writes_now),
    .pipe_block(mul_pipe_block),
    .issue_accept(mul_issue_accept)
);

`ifndef FETCH_QUEUE_STANDALONE
(* keep_hierarchy = "yes" *) fetch_queue4_state u_fetch_queue_state (
    .clk(clk),
    .reset(reset),
    .enable(!cache_init_active),
    .fetch_response_now(fetch_response_now),
    .fetch_response_can_enqueue(fetch_response_can_enqueue),
    .fetch_response_first_accept(fetch_response_first_accept),
    .fetch_buf_take(fetch_buf_take),
    .fetch_response_take(fetch_response_take),
    .fetch_response_pc(fetch_response_pc),
    .fetch_response_inst(fetch_response_inst),
    .icache_queue_second(icache_queue_second),
    .icache_resp_second_pc(icache_resp_second_pc),
    .icache_resp_second_inst(icache_resp_second_inst),
    .mem_stall(mem_stall),
    .mul_pipe_block(mul_pipe_block),
    .load_use_hazard(load_use_hazard),
    .control_dependency(control_dependency),
    .fused_load_reg_hazard(fused_load_reg_hazard),
    .fused_load_memory_hazard(fused_load_memory_hazard),
    .control_storeq_drain_hazard(control_storeq_drain_hazard),
    .mul_ex_hazard(mul_ex_hazard),
    .mul_stage_hazard(mul_stage_hazard),
    .mul_prod_hazard(mul_prod_hazard),
    .mul_buffer_ex_bypass(mul_buffer_ex_bypass),
    .mul_buffer_spill_lookup_continuation(
        mul_buffer_spill_lookup_continuation),
    .mul_buffer_lookup_continuation(mul_buffer_lookup_continuation_queue),
    .fetch_spill_is_control(fetch_spill_is_control),
    .fetch_response_is_control(fetch_response_is_control),
    .fetch_response_predict_taken(fetch_response_predict_taken),
    .fetch_response_second_predict_taken(fetch_response_second_predict_taken),
    .fetch_response_second_is_control(fetch_response_second_is_control),
    .fetch_issue_pc(fetch_issue_pc),
    .fetch_issue_inst(fetch_issue_inst),
    .fetch_issue_predict_taken(fetch_issue_predict_taken),
    .fetch_issue_is_control(fetch_issue_is_control),
    .fetch_issue_second_hit(fetch_issue_second_hit),
    .fetch_issue_second_pc(fetch_issue_second_pc),
    .fetch_issue_second_inst(fetch_issue_second_inst),
    .fetch_issue_second_predict_taken(fetch_issue_second_predict_taken),
    .fetch_issue_second_is_control(fetch_issue_second_is_control),
    .fetch_response_delay_bundle(fetch_response_delay_bundle),
    .fetch_response_branch_bundle(fetch_response_branch_bundle),
    .delay_bundle_continuation_second(delay_bundle_continuation_second),
    .delay_bundle_continuation_second_pc(delay_bundle_continuation_second_pc),
    .delay_bundle_continuation_second_inst(
        delay_bundle_continuation_second_inst),
    .pair_issue(pair_issue),
    .decode_fused_load_store_issue(
        decode_fused_load_store_issue || decode_alu_load_issue),
    .pair_lookup_continuation(pair_lookup_continuation),
    .redirect_action_now(redirect_action_now),
    .control_redirect_valid(control_redirect_valid),
    .fetch_buf_valid(fetch_buf_valid),
    .fetch_buf_pc(fetch_buf_pc),
    .fetch_buf_inst(fetch_buf_inst),
    .fetch_buf_predict_taken(fetch_buf_predict_taken),
    .fetch_buf_is_control(fetch_buf_is_control),
    .fetch_spill_valid(fetch_spill_valid),
    .fetch_spill_pc(fetch_spill_pc),
    .fetch_spill_inst(fetch_spill_inst),
    .queue_count(fetch_queue_count)
);
`endif

`ifdef SIMULATION
assign debug_bus_owner = bus_owner;
assign debug_cache_init_active = cache_init_active;
assign debug_if_bus_valid = if_bus_valid;
assign debug_fetch_issue_wants = fetch_issue_wants;
assign debug_fetch_issue_hit = fetch_issue_hit;
assign debug_fetch_issue_dual_hit = fetch_issue_wants && fetch_issue_dual_hit;
assign debug_pair_issue = pair_issue || decode_alu_load_issue;
assign debug_dcache_mem_hit = dcache_mem_hit;
assign debug_mem_stage_needs_bus = mem_stage_needs_bus;
assign debug_mem_stall = mem_stall;
assign debug_load_use_hazard = load_use_hazard;
assign debug_mul_hazard = mul_hazard;
assign debug_control_taken_now = control_taken_now;
assign debug_control_pred_miss_now = control_pred_miss_now;
assign debug_icache_miss_complete = if_bus_valid && if_bus_ready;
assign debug_dcache_load_miss_complete =
    mem_bus_completes && ex_mem_mem_read && dcache_mem_cacheable;
assign debug_dcache_prefetch_complete =
    bus_valid && bus_ready && bus_owner == BUS_DCPF;
assign debug_dcache_mem_addr = ex_mem_mem_addr[31:2];
assign debug_dcache_mem_way = dcache_mem_selected_way;
assign debug_dcache_fill_addr = bus_addr[31:2];
assign debug_dcache_fill_way = dcache_fill_way;
assign debug_dcache_store_update = dcache_store_cache_complete;
assign debug_mem_store_complete =
    dcache_store_cache_complete ||
    (mem_bus_completes && ex_mem_mem_write) || storeq_drain_complete;
assign debug_dcache_silent_store = 1'b0;
assign debug_mmio_or_base_load_complete =
    mem_bus_completes && ex_mem_mem_read && !dcache_mem_cacheable;
assign debug_mul_issue = mul_issue_accept;
assign debug_storeq_full_stall = mem_store_queueable && storeq_full && !storeq_drain_complete;
assign debug_storeq_load_forward =
    mem_load_forward_complete ||
    (mem_completes && ex_mem_mem_read && |storeq_word_overlay_mask);
assign debug_storeq_load_block = 1'b0;
assign debug_storeq_drain_complete = storeq_drain_complete;
assign debug_storeq_enqueue = mem_store_enqueue_complete;
assign debug_storeq_count = storeq_reserved_count[1:0];
assign debug_branch_resolved = if_id_valid && !front_stall && if_id_is_control;
assign debug_branch_pred_taken = if_id_valid && !front_stall && if_id_is_control && if_id_pred_taken;
assign debug_branch_pred_hit = if_id_valid && !front_stall && if_id_is_control &&
                               if_id_pred_taken && id_branch_taken;
assign debug_branch_unpred_taken = if_id_valid && !front_stall && if_id_is_control &&
                                   !if_id_pred_taken && id_branch_taken;
assign debug_control_ex_dependency = control_dependency;
assign debug_fetch_ahead_empty_opportunity = fetch_ahead_empty_opportunity;
assign debug_fetch_ahead_buffered_opportunity = fetch_ahead_buffered_opportunity;
assign debug_dcache_no_allocate_mode = dcache_no_allocate_mode;
assign debug_dcache_direct_issue =
    can_issue_ex_direct_load || decode_load_preissue;
assign debug_dcache_no_allocate_complete =
    dcache_demand_miss_complete && ex_mem_no_allocate;
assign debug_if_id_valid = if_id_valid;
assign debug_if_id_pc = if_id_pc;
assign debug_if_id_rs_payload = if_id_rs_gpr_value;
assign debug_id_control_rs_value = id_control_rs_value;
assign debug_control_ex_hazard = control_ex_dependency;
assign debug_control_mem_hazard = control_mem_load_dependency;
assign debug_control_wb_hazard = control_mem_wb_dependency;
assign debug_fetch_buf_take = fetch_buf_take;
assign debug_fetch_response_take = fetch_response_take;
assign debug_mem_wb_valid = mem_wb_writes_now;
assign debug_mem_wb_addr = mem_wb_wb_addr;
assign debug_mem_wb_data = mem_wb_wb_data;
assign debug_cycle_reason =
    cache_init_active ? 4'd10 :
    id_advance ? 4'd0 :
    mem_stall ? 4'd1 :
    load_use_hazard ? 4'd2 :
    mul_hazard ? 4'd3 :
    control_dependency ? 4'd4 :
    control_storeq_drain_hazard ? 4'd5 :
    fetch_response_now ? 4'd6 :
    (fetch_control_pending || redirect_pending || control_redirect_valid) ? 4'd7 :
    if_bus_valid ? 4'd8 :
    (!if_id_valid && (fetch_buf_valid || fetch_spill_valid)) ? 4'd11 :
    fetch_issue_wants ? 4'd9 :
    (!if_id_valid && !fetch_buf_valid && !fetch_spill_valid) ? 4'd12 :
    4'd15;

always @(posedge clk) begin
    if (reset) begin
        dcache_lookup_mismatch_reported <= 1'b0;
    end else if (!cache_init_active && dcache_lookup_mismatch &&
                 !dcache_lookup_mismatch_reported) begin
        dcache_lookup_mismatch_reported <= 1'b1;
        $display("D-cache lookup context mismatch: lookup=%0h mem=%0h pc=%08x",
                 dcache_lookup_index, dcache_mem_index, ex_mem_pc);
    end
end

always @(posedge clk) begin
    if (reset) begin
        debug_trace_issue_valid <= 1'b0;
        debug_trace_issue_pc <= 32'b0;
        debug_trace_issue_inst <= 32'b0;
        debug_trace_secondary_issue_valid <= 1'b0;
        debug_trace_secondary_issue_pc <= 32'b0;
        debug_trace_secondary_issue_inst <= 32'b0;
        debug_trace_mem_valid <= 1'b0;
        debug_trace_mem_addr <= 32'b0;
        debug_trace_mem_write <= 1'b0;
        debug_trace_mem_size <= SIZE_WORD;
        debug_trace_mem_cacheable <= 1'b0;
    end else begin
        debug_trace_issue_valid <=
            id_advance || mul_buffer_ex_bypass || fetch_response_branch_bundle;
        if (fetch_response_branch_bundle) begin
            debug_trace_issue_pc <= fetch_response_pc;
            debug_trace_issue_inst <= fetch_response_inst;
        end else if (mul_buffer_ex_bypass) begin
            debug_trace_issue_pc <= delay_bundle_pc;
            debug_trace_issue_inst <= delay_bundle_inst;
        end else if (id_advance) begin
            debug_trace_issue_pc <= if_id_pc;
            debug_trace_issue_inst <= if_id_inst;
        end
        debug_trace_secondary_issue_valid <=
            pair_issue || delay_bundle_execute ||
            decode_fused_load_store_issue || decode_alu_load_issue;
        if (decode_fused_load_store_issue) begin
            debug_trace_secondary_issue_pc <= fetch_buf_pc;
            debug_trace_secondary_issue_inst <= fetch_buf_inst;
        end else if (decode_alu_load_issue) begin
            debug_trace_secondary_issue_pc <= delay_bundle_pc;
            debug_trace_secondary_issue_inst <= delay_bundle_inst;
        end else if (fetch_response_branch_bundle) begin
            debug_trace_secondary_issue_pc <= fetch_response_pc + 32'd4;
            debug_trace_secondary_issue_inst <= response_branch_delay_inst;
        end else if (pair_issue || fetch_response_delay_bundle) begin
            debug_trace_secondary_issue_pc <= delay_bundle_pc;
            debug_trace_secondary_issue_inst <= delay_bundle_inst;
        end

        debug_trace_mem_valid <=
            id_ex_valid && (id_ex_mem_read || id_ex_mem_write) &&
            !mem_stall && !mul_pipe_block;
        if (id_ex_valid && (id_ex_mem_read || id_ex_mem_write) &&
            !mem_stall && !mul_pipe_block) begin
            debug_trace_mem_addr <= ex_addr_result;
            debug_trace_mem_write <= id_ex_mem_write;
            debug_trace_mem_size <= id_ex_mem_size;
            debug_trace_mem_cacheable <=
                ex_addr_result >= 32'h8040_0000 && ex_addr_result < 32'h8080_0000;
        end
    end
end

`endif

always @(*) begin
    id_rs_value = id_rs_gpr;
    id_rt_value = id_rt_gpr;
    id_rs_nonfused_value = id_rs_gpr;
    id_control_rs_value = id_rs_gpr;
    id_control_rt_value = id_rt_gpr;

    if (control_ex_forward && id_ex_wb_addr == id_rs) begin
        id_control_rs_value = ex_registered_alu_result;
    end else if (fused_load_response && fused_load_wb_addr != 5'b0 &&
                 fused_load_wb_addr == id_rs) begin
        id_rs_value = fused_load_value;
    end else if (pair_mem_forwards_now && pair_mem_wb_addr == id_rs) begin
        id_rs_value = pair_mem_wb_data;
        id_rs_nonfused_value = pair_mem_wb_data;
        id_control_rs_value = pair_mem_wb_data;
    end else if (ex_mem_valid && ex_mem_wb_en && !ex_mem_mem_read &&
        ex_mem_wb_addr != 5'b0 && ex_mem_wb_addr == id_rs) begin
        id_rs_value = ex_mem_wb_data;
        id_rs_nonfused_value = ex_mem_wb_data;
        id_control_rs_value = ex_mem_wb_data;
    end else if (pair_wb_valid && pair_wb_addr != 5'b0 && pair_wb_addr == id_rs) begin
        id_rs_value = pair_wb_data;
        id_rs_nonfused_value = pair_wb_data;
        id_control_rs_value = pair_wb_data;
    end else if (mem_wb_valid && mem_wb_wb_en && mem_wb_wb_addr != 5'b0 && mem_wb_wb_addr == id_rs) begin
        id_rs_value = mem_wb_wb_data;
        id_rs_nonfused_value = mem_wb_wb_data;
    end else if (mul_wb_valid && mul_wb_addr != 5'b0 && mul_wb_addr == id_rs) begin
        id_rs_value = mul_wb_data;
        id_rs_nonfused_value = mul_wb_data;
        id_control_rs_value = mul_wb_data;
    end

    if (control_ex_forward && id_ex_wb_addr == id_rt) begin
        id_control_rt_value = ex_registered_alu_result;
    end else if (fused_load_response && fused_load_wb_addr != 5'b0 &&
                 fused_load_wb_addr == id_rt) begin
        id_rt_value = fused_load_value;
    end else if (pair_mem_forwards_now && pair_mem_wb_addr == id_rt) begin
        id_rt_value = pair_mem_wb_data;
        id_control_rt_value = pair_mem_wb_data;
    end else if (ex_mem_valid && ex_mem_wb_en && !ex_mem_mem_read &&
        ex_mem_wb_addr != 5'b0 && ex_mem_wb_addr == id_rt) begin
        id_rt_value = ex_mem_wb_data;
        id_control_rt_value = ex_mem_wb_data;
    end else if (pair_wb_valid && pair_wb_addr != 5'b0 && pair_wb_addr == id_rt) begin
        id_rt_value = pair_wb_data;
        id_control_rt_value = pair_wb_data;
    end else if (mem_wb_valid && mem_wb_wb_en && mem_wb_wb_addr != 5'b0 && mem_wb_wb_addr == id_rt) begin
        id_rt_value = mem_wb_wb_data;
    end else if (mul_wb_valid && mul_wb_addr != 5'b0 && mul_wb_addr == id_rt) begin
        id_rt_value = mul_wb_data;
        id_control_rt_value = mul_wb_data;
    end
end

always @(*) begin
    id_uses_rs = 1'b0;
    id_uses_rt = 1'b0;
    id_wb_en = 1'b0;
    id_wb_addr = 5'b0;
    id_mem_read = 1'b0;
    id_mem_write = 1'b0;
    id_mem_size = SIZE_WORD;
    id_mem_signed = 1'b0;
    id_branch_taken = 1'b0;
    id_branch_target = 32'b0;

    case (id_op)
        6'b000000: begin
            case (id_func)
                6'b001000: begin id_uses_rs = 1'b1; id_branch_taken = 1'b1; id_branch_target = id_control_rs_value; end // JR
                6'b001001: begin id_uses_rs = 1'b1; id_wb_en = 1'b1; id_wb_addr = id_rd; id_branch_taken = 1'b1; id_branch_target = id_control_rs_value; end // JALR
                6'b000000,
                6'b000010,
                6'b000011: begin id_uses_rt = 1'b1; id_wb_en = 1'b1; id_wb_addr = id_rd; end
                default: begin id_uses_rs = 1'b1; id_uses_rt = 1'b1; id_wb_en = 1'b1; id_wb_addr = id_rd; end
            endcase
        end
        6'b011100: begin id_uses_rs = 1'b1; id_uses_rt = 1'b1; id_wb_en = 1'b1; id_wb_addr = id_rd; end // MUL
        6'b001000,
        6'b001001,
        6'b001100,
        6'b001101,
        6'b001110: begin id_uses_rs = 1'b1; id_wb_en = 1'b1; id_wb_addr = id_rt; end
        6'b001111: begin id_wb_en = 1'b1; id_wb_addr = id_rt; end // LUI
        6'b100000: begin id_uses_rs = 1'b1; id_wb_en = 1'b1; id_wb_addr = id_rt; id_mem_read = 1'b1; id_mem_size = SIZE_BYTE; id_mem_signed = 1'b1; end
        6'b100011: begin id_uses_rs = 1'b1; id_wb_en = 1'b1; id_wb_addr = id_rt; id_mem_read = 1'b1; id_mem_size = SIZE_WORD; end
        6'b101000: begin id_uses_rs = 1'b1; id_uses_rt = 1'b1; id_mem_write = 1'b1; id_mem_size = SIZE_BYTE; end
        6'b101011: begin id_uses_rs = 1'b1; id_uses_rt = 1'b1; id_mem_write = 1'b1; id_mem_size = SIZE_WORD; end
        6'b000100: begin id_uses_rs = 1'b1; id_uses_rt = 1'b1; id_branch_taken = (id_control_rs_value == id_control_rt_value); id_branch_target = if_id_pc + 32'd4 + {{14{id_imm[15]}}, id_imm, 2'b00}; end
        6'b000101: begin id_uses_rs = 1'b1; id_uses_rt = 1'b1; id_branch_taken = (id_control_rs_value != id_control_rt_value); id_branch_target = if_id_pc + 32'd4 + {{14{id_imm[15]}}, id_imm, 2'b00}; end
        6'b000001: begin id_uses_rs = 1'b1; id_branch_taken = (id_rt == 5'b00001) ? ($signed(id_control_rs_value) >= 0) : ($signed(id_control_rs_value) < 0); id_branch_target = if_id_pc + 32'd4 + {{14{id_imm[15]}}, id_imm, 2'b00}; end
        6'b000111: begin id_uses_rs = 1'b1; id_branch_taken = ($signed(id_control_rs_value) > 0); id_branch_target = if_id_pc + 32'd4 + {{14{id_imm[15]}}, id_imm, 2'b00}; end
        6'b000110: begin id_uses_rs = 1'b1; id_branch_taken = ($signed(id_control_rs_value) <= 0); id_branch_target = if_id_pc + 32'd4 + {{14{id_imm[15]}}, id_imm, 2'b00}; end
        6'b000010: begin id_branch_taken = 1'b1; id_branch_target = {if_id_pc[31:28], if_id_inst[25:0], 2'b00}; end
        6'b000011: begin id_wb_en = 1'b1; id_wb_addr = 5'd31; id_branch_taken = 1'b1; id_branch_target = {if_id_pc[31:28], if_id_inst[25:0], 2'b00}; end
        default: begin end
    endcase
end

always @(*) begin
    ex_rs_value = id_ex_rs_value;
    ex_rt_value = id_ex_rt_value;

    if (mem_response_rs_forward) begin
        ex_rs_value = mem_load_value;
    end else if (pair_mem_forwards_now && pair_mem_wb_addr == id_ex_rs) begin
        ex_rs_value = pair_mem_wb_data;
    end else if (ex_mem_valid && ex_mem_wb_en && !ex_mem_mem_read && ex_mem_wb_addr != 5'b0 && ex_mem_wb_addr == id_ex_rs) begin
        ex_rs_value = ex_mem_wb_data;
    end else if (pair_wb_valid && pair_wb_addr != 5'b0 && pair_wb_addr == id_ex_rs) begin
        ex_rs_value = pair_wb_data;
    end else if (mem_wb_writes_now && mem_wb_wb_addr == id_ex_rs) begin
        ex_rs_value = mem_wb_wb_data;
    end else if (mul_stage_valid && mul_stage_wb_addr != 5'b0 &&
                 mul_stage_wb_addr == id_ex_rs) begin
        ex_rs_value = mul_stage_data;
    end else if (mul_prod_valid && mul_prod_wb_addr != 5'b0 &&
                 mul_prod_wb_addr == id_ex_rs) begin
        ex_rs_value = mul_prod_data;
    end else if (mul_wb_valid && mul_wb_addr != 5'b0 && mul_wb_addr == id_ex_rs) begin
        ex_rs_value = mul_wb_data;
    end

    if (mem_response_rt_forward) begin
        ex_rt_value = mem_load_value;
    end else if (pair_mem_forwards_now && pair_mem_wb_addr == id_ex_rt) begin
        ex_rt_value = pair_mem_wb_data;
    end else if (ex_mem_valid && ex_mem_wb_en && !ex_mem_mem_read && ex_mem_wb_addr != 5'b0 && ex_mem_wb_addr == id_ex_rt) begin
        ex_rt_value = ex_mem_wb_data;
    end else if (pair_wb_valid && pair_wb_addr != 5'b0 && pair_wb_addr == id_ex_rt) begin
        ex_rt_value = pair_wb_data;
    end else if (mem_wb_writes_now && mem_wb_wb_addr == id_ex_rt) begin
        ex_rt_value = mem_wb_wb_data;
    end else if (mul_stage_valid && mul_stage_wb_addr != 5'b0 &&
                 mul_stage_wb_addr == id_ex_rt) begin
        ex_rt_value = mul_stage_data;
    end else if (mul_prod_valid && mul_prod_wb_addr != 5'b0 &&
                 mul_prod_wb_addr == id_ex_rt) begin
        ex_rt_value = mul_prod_data;
    end else if (mul_wb_valid && mul_wb_addr != 5'b0 && mul_wb_addr == id_ex_rt) begin
        ex_rt_value = mul_wb_data;
    end
end

always @(*) begin
    ex_alu_result = 32'b0;
    ex_store_data = ex_rt_value;

    case (ex_op)
        6'b000000: begin
            case (ex_func)
                6'b100000,
                6'b100001: ex_alu_result = ex_rs_value + ex_rt_value;
                6'b100010: ex_alu_result = ex_rs_value - ex_rt_value;
                6'b101010: ex_alu_result = ($signed(ex_rs_value) < $signed(ex_rt_value)) ? 32'd1 : 32'd0;
                6'b100100: ex_alu_result = ex_rs_value & ex_rt_value;
                6'b100101: ex_alu_result = ex_rs_value | ex_rt_value;
                6'b100110: ex_alu_result = ex_rs_value ^ ex_rt_value;
                6'b000000: ex_alu_result = ex_rt_value << id_ex_sa;
                6'b000010: ex_alu_result = ex_rt_value >> id_ex_sa;
                6'b000011: ex_alu_result = $signed(ex_rt_value) >>> id_ex_sa;
                6'b000100: ex_alu_result = ex_rt_value << ex_rs_value[4:0];
                6'b000110: ex_alu_result = ex_rt_value >> ex_rs_value[4:0];
                6'b000111: ex_alu_result = $signed(ex_rt_value) >>> ex_rs_value[4:0];
                6'b001001: ex_alu_result = id_ex_pc + 32'd8;
                default: ex_alu_result = 32'b0;
            endcase
        end
        6'b011100: ex_alu_result = 32'b0;
        6'b001000,
        6'b001001: ex_alu_result = ex_addr_result;
        6'b001100: ex_alu_result = ex_rs_value & ex_imm_zext;
        6'b001101: ex_alu_result = ex_rs_value | ex_imm_zext;
        6'b001110: ex_alu_result = ex_rs_value ^ ex_imm_zext;
        6'b001111: ex_alu_result = {id_ex_imm, 16'b0};
        6'b100000,
        6'b100011,
        6'b101000,
        6'b101011: ex_alu_result = ex_addr_result;
        6'b000011: ex_alu_result = id_ex_pc + 32'd8;
        default: ex_alu_result = 32'b0;
    endcase
end

always @(*) begin
    pair_ex_rs_forwarded = pair_ex_rs_value;
    pair_ex_rt_forwarded = pair_ex_rt_value;

    if (pair_ex_chain_rs) begin
        pair_ex_rs_forwarded = ex_alu_result;
    end else if (pair_mem_forwards_now && pair_mem_wb_addr == pair_ex_rs) begin
        pair_ex_rs_forwarded = pair_mem_wb_data;
    end else if (ex_mem_valid && ex_mem_wb_en && !ex_mem_mem_read &&
                 ex_mem_wb_addr != 5'b0 && ex_mem_wb_addr == pair_ex_rs) begin
        pair_ex_rs_forwarded = ex_mem_wb_data;
    end else if (pair_wb_valid && pair_wb_addr != 5'b0 &&
                 pair_wb_addr == pair_ex_rs) begin
        pair_ex_rs_forwarded = pair_wb_data;
    end else if (mem_wb_writes_now && mem_wb_wb_addr == pair_ex_rs) begin
        pair_ex_rs_forwarded = mem_wb_wb_data;
    end else if (mul_stage_valid && mul_stage_wb_addr != 5'b0 &&
                 mul_stage_wb_addr == pair_ex_rs) begin
        pair_ex_rs_forwarded = mul_stage_data;
    end else if (mul_prod_valid && mul_prod_wb_addr != 5'b0 &&
                 mul_prod_wb_addr == pair_ex_rs) begin
        pair_ex_rs_forwarded = mul_prod_data;
    end else if (mul_wb_valid && mul_wb_addr != 5'b0 &&
                 mul_wb_addr == pair_ex_rs) begin
        pair_ex_rs_forwarded = mul_wb_data;
    end

    if (pair_ex_chain_rt) begin
        pair_ex_rt_forwarded = ex_alu_result;
    end else if (pair_mem_forwards_now && pair_mem_wb_addr == pair_ex_rt) begin
        pair_ex_rt_forwarded = pair_mem_wb_data;
    end else if (ex_mem_valid && ex_mem_wb_en && !ex_mem_mem_read &&
                 ex_mem_wb_addr != 5'b0 && ex_mem_wb_addr == pair_ex_rt) begin
        pair_ex_rt_forwarded = ex_mem_wb_data;
    end else if (pair_wb_valid && pair_wb_addr != 5'b0 &&
                 pair_wb_addr == pair_ex_rt) begin
        pair_ex_rt_forwarded = pair_wb_data;
    end else if (mem_wb_writes_now && mem_wb_wb_addr == pair_ex_rt) begin
        pair_ex_rt_forwarded = mem_wb_wb_data;
    end else if (mul_stage_valid && mul_stage_wb_addr != 5'b0 &&
                 mul_stage_wb_addr == pair_ex_rt) begin
        pair_ex_rt_forwarded = mul_stage_data;
    end else if (mul_prod_valid && mul_prod_wb_addr != 5'b0 &&
                 mul_prod_wb_addr == pair_ex_rt) begin
        pair_ex_rt_forwarded = mul_prod_data;
    end else if (mul_wb_valid && mul_wb_addr != 5'b0 &&
                 mul_wb_addr == pair_ex_rt) begin
        pair_ex_rt_forwarded = mul_wb_data;
    end
end

always @(*) begin
    pair_ex_alu_result = 32'b0;
    case (pair_ex_op)
        6'b000000: begin
            case (pair_ex_func)
                6'b100000,
                6'b100001: pair_ex_alu_result = pair_ex_rs_forwarded + pair_ex_rt_forwarded;
                6'b100010: pair_ex_alu_result = pair_ex_rs_forwarded - pair_ex_rt_forwarded;
                6'b101010: pair_ex_alu_result =
                    ($signed(pair_ex_rs_forwarded) < $signed(pair_ex_rt_forwarded)) ?
                    32'd1 : 32'd0;
                6'b100100: pair_ex_alu_result = pair_ex_rs_forwarded & pair_ex_rt_forwarded;
                6'b100101: pair_ex_alu_result = pair_ex_rs_forwarded | pair_ex_rt_forwarded;
                6'b100110: pair_ex_alu_result = pair_ex_rs_forwarded ^ pair_ex_rt_forwarded;
                6'b000000: pair_ex_alu_result = pair_ex_rt_forwarded << pair_ex_sa;
                6'b000010: pair_ex_alu_result = pair_ex_rt_forwarded >> pair_ex_sa;
                6'b000011: pair_ex_alu_result = $signed(pair_ex_rt_forwarded) >>> pair_ex_sa;
                6'b000100: pair_ex_alu_result =
                    pair_ex_rt_forwarded << pair_ex_rs_forwarded[4:0];
                6'b000110: pair_ex_alu_result =
                    pair_ex_rt_forwarded >> pair_ex_rs_forwarded[4:0];
                6'b000111: pair_ex_alu_result =
                    $signed(pair_ex_rt_forwarded) >>> pair_ex_rs_forwarded[4:0];
                default: pair_ex_alu_result = 32'b0;
            endcase
        end
        6'b001000,
        6'b001001: pair_ex_alu_result =
            pair_ex_rs_forwarded + {{16{pair_ex_imm[15]}}, pair_ex_imm};
        6'b001100: pair_ex_alu_result = pair_ex_rs_forwarded & {16'b0, pair_ex_imm};
        6'b001101: pair_ex_alu_result = pair_ex_rs_forwarded | {16'b0, pair_ex_imm};
        6'b001110: pair_ex_alu_result = pair_ex_rs_forwarded ^ {16'b0, pair_ex_imm};
        6'b001111: pair_ex_alu_result = {pair_ex_imm, 16'b0};
        default: pair_ex_alu_result = 32'b0;
    endcase
end

assign dcache_meta_write_en = dcache_init_active ||
    (!cache_init_active &&
     (dcache_fused_invalidate_valid || dcache_update_pending_valid));
assign dcache_meta_write_addr = dcache_init_active ? dcache_init_index :
    dcache_fused_invalidate_valid ? dcache_fused_invalidate_index :
                                    dcache_update_pending_index;
assign dcache_meta_write_data =
    (dcache_init_active || dcache_fused_invalidate_valid) ?
        {DCACHE_META_BITS{1'b0}} :
        {dcache_update_pending_tag, dcache_update_pending_valid_bits};

dcache_meta_block_ram #(
    .ADDR_WIDTH(DCACHE_INDEX_BITS),
    .DATA_WIDTH(DCACHE_META_BITS)
) dcache_meta_main_ram (
    .clk(clk),
    .read_en(dcache_lookup_advance),
    .read_addr(dcache_read_index),
    .read_data(dcache_ram_read_meta),
    .write_en(dcache_meta_write_en),
    .write_addr(dcache_meta_write_addr),
    .write_data(dcache_meta_write_data)
);

dcache_meta_block_ram #(
    .ADDR_WIDTH(DCACHE_INDEX_BITS),
    .DATA_WIDTH(DCACHE_META_BITS)
) dcache_meta_early_ex_ram (
    .clk(clk),
    .read_en(dcache_lookup_advance),
    .read_addr(dcache_early_decode_index),
    .read_data(dcache_early_ex_meta_ram),
    .write_en(dcache_meta_write_en),
    .write_addr(dcache_meta_write_addr),
    .write_data(dcache_meta_write_data)
);

integer i;

always @(posedge clk) begin
    if (reset) begin
`ifdef SIMULATION
        dcache_lookup_valid <= 1'b0;
        dcache_lookup_index <= {DCACHE_INDEX_BITS{1'b0}};
`endif
        dcache_forward_pending_hit_way0 <= 1'b0;
        dcache_forward_pending_hit_way1 <= 1'b0;
        dcache_forward_applied_hit_way0 <= 1'b0;
        dcache_forward_applied_hit_way1 <= 1'b0;
        dcache_forward_pending_tag_match <= 1'b0;
        dcache_forward_pending_word_hit <= 1'b0;
        dcache_forward_applied_tag_match <= 1'b0;
        dcache_forward_applied_word_hit <= 1'b0;
        dcache_update_pending_valid <= 1'b0;
        dcache_update_pending_index <= {DCACHE_INDEX_BITS{1'b0}};
        dcache_update_pending_way <= 1'b0;
        dcache_update_pending_word <= 1'b0;
        dcache_update_pending_data <= 64'b0;
        dcache_update_pending_tag <= {DCACHE_TAG_BITS{1'b0}};
        dcache_update_pending_valid_bits <= 2'b00;
        dcache_update_applied_data <= 64'b0;
        dcache_update_applied_valid_bits <= 2'b00;
        dcache_update_deferred_valid <= 1'b0;
        dcache_update_deferred_index <= {DCACHE_INDEX_BITS{1'b0}};
        dcache_update_deferred_way <= 1'b0;
        dcache_update_deferred_word <= 1'b0;
        dcache_update_deferred_data <= 64'b0;
        dcache_update_deferred_tag <= {DCACHE_TAG_BITS{1'b0}};
        dcache_update_deferred_valid_bits <= 2'b00;
        dcache_update_deferred_demand <= 1'b0;
        dcache_fused_invalidate_valid <= 1'b0;
        dcache_fused_invalidate_decode <= 1'b0;
        dcache_fused_invalidate_ex_addr <= 30'b0;
        dcache_fused_invalidate_decode_addr <= 30'b0;
    end else begin
        dcache_fused_invalidate_valid <= fused_load_store_issue;
        dcache_fused_invalidate_decode <= decode_fused_load_store_issue;
        dcache_fused_invalidate_ex_addr <= ex_fused_store_addr[31:2];
        dcache_fused_invalidate_decode_addr <= decode_fused_store_addr[31:2];

        dcache_forward_pending_hit_way0 <= dcache_forward_next_pending_hit_way0;
        dcache_forward_pending_hit_way1 <= dcache_forward_next_pending_hit_way1;
        dcache_forward_applied_hit_way0 <= dcache_forward_next_applied_hit_way0;
        dcache_forward_applied_hit_way1 <= dcache_forward_next_applied_hit_way1;
        dcache_forward_pending_tag_match <= dcache_forward_next_pending_tag_match;
        dcache_forward_pending_word_hit <= dcache_forward_next_pending_word_hit;
        dcache_forward_applied_tag_match <= dcache_forward_next_applied_tag_match;
        dcache_forward_applied_word_hit <= dcache_forward_next_applied_word_hit;

        if (dcache_lookup_advance) begin
`ifdef SIMULATION
            dcache_lookup_valid <= 1'b1;
            dcache_lookup_index <= dcache_read_index;
`endif
        end

        dcache_update_pending_valid <= dcache_update_capture_valid;
        if (dcache_update_capture_valid) begin
            dcache_update_pending_index <= dcache_update_capture_index;
            dcache_update_pending_way <= dcache_update_capture_way;
            dcache_update_pending_word <= dcache_update_capture_word;
            dcache_update_pending_data <= dcache_update_capture_data;
            dcache_update_pending_tag <= dcache_update_capture_tag;
            dcache_update_pending_valid_bits <= dcache_update_capture_valid_bits;
        end

        if (dcache_update_pending_valid) begin
            dcache_update_applied_data <= dcache_update_pending_data;
            dcache_update_applied_valid_bits <= dcache_update_pending_valid_bits;
        end

        if (dcache_update_deferred_pop) begin
            dcache_update_deferred_valid <= dcache_update_deferred_refill;
        end
        if (dcache_update_deferred_push &&
            (!dcache_update_deferred_valid || dcache_update_deferred_pop)) begin
            dcache_update_deferred_valid <= 1'b1;
            dcache_update_deferred_index <= bus_dcache_index;
            dcache_update_deferred_way <= dcache_fill_way;
            dcache_update_deferred_word <= bus_dcache_word;
            dcache_update_deferred_data <= bus_dcache_fill_data;
            dcache_update_deferred_tag <=
                bus_addr[DCACHE_TAG_MSB:DCACHE_TAG_LSB];
            dcache_update_deferred_valid_bits <= dcache_fill_valid_bits;
            dcache_update_deferred_demand <= bus_owner == BUS_MEM;
        end
    end
end

always @(posedge clk) begin
    if (reset) begin
        dcache_no_allocate_mode <= 1'b0;
        dcache_no_allocate_remaining <= 14'b0;
        dcache_policy_loads <= 8'b0;
        dcache_policy_misses <= 8'b0;
        dcache_policy_high_window <= 1'b0;
    end else if (DCACHE_NO_ALLOCATE_ENABLE && dcache_no_allocate_mode) begin
        if ((dcache_demand_miss_complete && ex_mem_no_allocate) ||
            (fused_load_response && !fused_load_has_store)) begin
            if (dcache_no_allocate_remaining == 14'b0) begin
                dcache_no_allocate_mode <= 1'b0;
                dcache_policy_loads <= 8'b0;
                dcache_policy_misses <= 8'b0;
                dcache_policy_high_window <= 1'b0;
            end else begin
                dcache_no_allocate_remaining <= dcache_no_allocate_remaining - 14'd1;
            end
        end
    end else if (DCACHE_NO_ALLOCATE_ENABLE && dcache_demand_complete) begin
        if (dcache_policy_loads == 8'hff) begin
            dcache_policy_loads <= 8'b0;
            dcache_policy_misses <= 8'b0;
            if (dcache_policy_misses_next >= DCACHE_NO_ALLOCATE_MISS_THRESHOLD) begin
                if (dcache_policy_high_window) begin
                    dcache_no_allocate_mode <= 1'b1;
                    dcache_no_allocate_remaining <= DCACHE_NO_ALLOCATE_LOADS;
                    dcache_policy_high_window <= 1'b0;
                end else begin
                    dcache_policy_high_window <= 1'b1;
                end
            end else begin
                dcache_policy_high_window <= 1'b0;
            end
        end else begin
            dcache_policy_loads <= dcache_policy_loads + 8'd1;
            if (dcache_demand_miss_complete)
                dcache_policy_misses <= dcache_policy_misses + 8'd1;
        end
    end
end

always @(posedge clk) begin
    if (fetch_response_branch_bundle) begin
        icache_resp_inst <= response_branch_target_next_inst;
    end else if (icache_promote_second) begin
        icache_resp_inst <= icache_resp_second_inst;
        if (fetch_issue_wants && fetch_issue_hit)
            icache_resp_second_inst <= fetch_issue_inst;
    end else if (fetch_response_backpressured && !icache_resp_valid &&
                 bus_fetch_response_now) begin
        icache_resp_inst <= if_bus_rdata;
    end else if (icache_resp_payload_writable) begin
        icache_resp_inst <= fetch_issue_inst;
        icache_resp_second_inst <= fetch_issue_second_inst;
    end
end

always @(posedge clk) begin
    if (reset) begin
        if_bus_valid <= 1'b0;
        if_bus_addr <= RESET_PC;
        bus_valid <= 1'b0;
        bus_write <= 1'b0;
        bus_size <= SIZE_WORD;
        bus_addr <= 32'b0;
        bus_owner <= BUS_NONE;
        if_req_pc <= RESET_PC;
        fetch_pc <= RESET_PC;
        icache_resp_valid <= 1'b0;
        icache_resp_pc <= 32'b0;
        icache_resp_second_valid <= 1'b0;
        icache_resp_second_pc <= 32'b0;
        icache_invalidate_valid <= 1'b0;
        icache_invalidate_index <= {ICACHE_INDEX_BITS{1'b0}};
        icache_invalidate_tag <= {(32-ICACHE_TAG_LSB){1'b0}};
        icache_init_active <= 1'b1;
        icache_init_index <= {ICACHE_INDEX_BITS{1'b0}};
        dcache_init_active <= 1'b1;
        dcache_init_index <= {DCACHE_INDEX_BITS{1'b0}};
        dcache_prefetch_valid <= 1'b0;
        dcache_prefetch_addr <= 32'b0;
        dcache_prefetch_bits <= 2'b00;
        dcache_prefetch_way <= 1'b0;
        dcache_prefetch_data <= 64'b0;
        dcache_prefetch_active_bits <= 2'b00;
        dcache_prefetch_active_way <= 1'b0;
        dcache_prefetch_active_data <= 64'b0;
        dcache_prefetch_killed <= 1'b0;
        dcache_prefetch_stream_seed <= 1'b0;
        dcache_prefetch_active_stream <= 1'b0;
        dcache_stream_request_valid <= 1'b0;
        dcache_stream_request_addr <= 32'b0;
        dcache_stream_valid <= 1'b0;
        dcache_stream_proven <= 1'b0;
        dcache_stream_proven_age <= 6'b0;
        dcache_stream_addr <= 32'b0;
        dcache_stream_data <= 32'b0;
        redirect_pending <= 1'b0;
        redirect_target <= 32'b0;
        redirect_delay_pc <= 32'b0;
        control_redirect_valid <= 1'b0;
        control_redirect_target <= 32'b0;
        recent_fetch_pair_valid <= 1'b0;
        recent_fetch_pair_pc0 <= 32'b0;
        recent_fetch_pair_inst0 <= 32'b0;
        recent_fetch_pair_pc1 <= 32'b0;
        recent_fetch_pair_inst1 <= 32'b0;
        branch_bundle_predictor_valid <= 1'b0;
        branch_bundle_predictor_pc <= 32'b0;
        branch_bundle_predictor_delay_inst <= 32'b0;
        branch_bundle_predictor_target_pc <= 32'b0;
        branch_bundle_predictor_target_inst <= 32'b0;
        branch_bundle_predictor_target_next_inst <= 32'b0;
        branch_bundle_recover_pending <= 1'b0;
        if_id_valid <= 1'b0;
        if_id_pc <= 32'b0;
        if_id_inst <= 32'b0;
        if_id_pred_taken <= 1'b0;
        if_id_is_control <= 1'b0;
        id_ex_valid <= 1'b0;
        id_ex_pc <= 32'b0;
        id_ex_op <= 6'b0;
        id_ex_func <= 6'b0;
        id_ex_rs <= 5'b0;
        id_ex_rt <= 5'b0;
        id_ex_rs_value <= 32'b0;
        id_ex_rt_value <= 32'b0;
        id_ex_rs_from_pair_mem <= 1'b0;
        id_ex_rt_from_pair_mem <= 1'b0;
        id_ex_rs_from_ex_mem_alu <= 1'b0;
        id_ex_rt_from_ex_mem_alu <= 1'b0;
        id_ex_rs_from_ex_mem_load <= 1'b0;
        id_ex_rt_from_ex_mem_load <= 1'b0;
        id_ex_rs_from_mul_prod <= 1'b0;
        id_ex_sa <= 5'b0;
        id_ex_imm <= 16'b0;
        id_ex_wb_en <= 1'b0;
        id_ex_wb_addr <= 5'b0;
        id_ex_mem_read <= 1'b0;
        id_ex_mem_write <= 1'b0;
        id_ex_mem_size <= SIZE_WORD;
        id_ex_mem_signed <= 1'b0;
        ex_mem_valid <= 1'b0;
        ex_mem_pc <= 32'b0;
        ex_mem_wb_en <= 1'b0;
        ex_mem_wb_addr <= 5'b0;
        ex_mem_wb_data <= 32'b0;
        ex_mem_mem_read <= 1'b0;
        ex_mem_mem_write <= 1'b0;
        ex_mem_mem_size <= SIZE_WORD;
        ex_mem_mem_signed <= 1'b0;
        ex_mem_mem_addr <= 32'b0;
        ex_mem_store_data <= 32'b0;
        ex_mem_store_rt <= 5'b0;
        ex_mem_no_allocate <= 1'b0;
        mem_active <= 1'b0;
        storeq_count <= 2'd0;
        storeq_head <= 1'b0;
        storeq_addr0 <= 32'b0;
        storeq_data0 <= 32'b0;
        storeq_size0 <= SIZE_WORD;
        storeq_addr1 <= 32'b0;
        storeq_data1 <= 32'b0;
        storeq_size1 <= SIZE_WORD;
        fused_load_pending <= 1'b0;
        fused_load_has_store <= 1'b0;
        decode_fused_pair_hint <= 1'b0;
        fused_load_pc <= 32'b0;
        fused_load_addr <= 32'b0;
        fused_load_wb_addr <= 5'b0;
        fused_load_size <= SIZE_WORD;
        fused_load_signed <= 1'b0;
        fused_store_pending_addr <= 32'b0;
        mem_wb_valid <= 1'b0;
        mem_wb_pc <= 32'b0;
        mem_wb_wb_en <= 1'b0;
        mem_wb_wb_addr <= 5'b0;
        mem_wb_wb_data <= 32'b0;
        pair_ex_valid <= 1'b0;
        pair_ex_pc <= 32'b0;
        pair_ex_op <= 6'b0;
        pair_ex_func <= 6'b0;
        pair_ex_rs <= 5'b0;
        pair_ex_rt <= 5'b0;
        pair_ex_rs_value <= 32'b0;
        pair_ex_rt_value <= 32'b0;
        pair_ex_sa <= 5'b0;
        pair_ex_imm <= 16'b0;
        pair_ex_wb_addr <= 5'b0;
        pair_ex_supersedes_mul <= 1'b0;
        pair_ex_chain_rs <= 1'b0;
        pair_ex_chain_rt <= 1'b0;
        pair_mem_valid <= 1'b0;
        pair_mem_pc <= 32'b0;
        pair_mem_wb_addr <= 5'b0;
        pair_mem_wb_data <= 32'b0;
        pair_mem_supersedes_mul <= 1'b0;
        pair_wb_valid <= 1'b0;
        pair_wb_pc <= 32'b0;
        pair_wb_addr <= 5'b0;
        pair_wb_data <= 32'b0;
        debug_wb_pc <= 32'b0;
        debug_wb_rf_wen <= 4'b0;
        debug_wb_rf_wnum <= 5'b0;
        debug_wb_rf_wdata <= 32'b0;
        for (i = 0; i < 32; i = i + 1) begin
            gpr[i] <= 32'b0;
        end
    end else if (cache_init_active) begin
        if (icache_init_active) begin
            icache_valid[icache_init_index] <= 1'b0;
            if (&icache_init_index) begin
                icache_init_active <= 1'b0;
            end else begin
                icache_init_index <=
                    icache_init_index + {{(ICACHE_INDEX_BITS-1){1'b0}}, 1'b1};
            end
        end
        if (dcache_init_active) begin
            if (&dcache_init_index) begin
                dcache_init_active <= 1'b0;
            end else begin
                dcache_init_index <=
                    dcache_init_index + {{(DCACHE_INDEX_BITS-1){1'b0}}, 1'b1};
            end
        end
    end else begin
        debug_wb_rf_wen <= 4'b0;
        control_redirect_valid <= control_redirect_valid_next;
        if (!control_redirect_valid) begin
            control_redirect_target <= control_redirect_target_now;
        end
        if ((pair_issue || decode_alu_load_issue) &&
            delay_bundle_pc == if_id_pc + 32'd4) begin
            recent_fetch_pair_valid <= 1'b1;
            recent_fetch_pair_pc0 <= if_id_pc;
            recent_fetch_pair_inst0 <= if_id_inst;
            recent_fetch_pair_pc1 <= delay_bundle_pc;
            recent_fetch_pair_inst1 <= delay_bundle_inst;
        end
        if (branch_bundle_predictor_invalidate ||
            branch_bundle_compare_reg_written) begin
            branch_bundle_predictor_valid <= 1'b0;
            recent_fetch_pair_valid <= 1'b0;
        end else if (branch_bundle_train) begin
            branch_bundle_predictor_valid <= 1'b1;
            branch_bundle_predictor_pc <= if_id_pc;
            branch_bundle_predictor_rs <= if_id_inst[25:21];
            branch_bundle_predictor_compare_reg <= if_id_inst[20:16];
            branch_bundle_predictor_compare_value <= id_control_rt_value;
            branch_bundle_predictor_delay_inst <= delay_bundle_inst;
            branch_bundle_predictor_target_pc <= id_branch_target;
            branch_bundle_predictor_target_inst <= recent_fetch_pair_inst0;
            branch_bundle_predictor_target_next_inst <= recent_fetch_pair_inst1;
        end

        if (mem_wb_writes_now) begin
            gpr[mem_wb_wb_addr] <= mem_wb_wb_data;
            if (if_id_valid && id_rs == mem_wb_wb_addr) begin
                if_id_rs_gpr_value <= mem_wb_wb_data;
            end
            if (if_id_valid && id_rt == mem_wb_wb_addr) begin
                if_id_rt_gpr_value <= mem_wb_wb_data;
            end
            debug_wb_pc <= mem_wb_pc;
            debug_wb_rf_wen <= 4'hf;
            debug_wb_rf_wnum <= mem_wb_wb_addr;
            debug_wb_rf_wdata <= mem_wb_wb_data;
        end else if (mul_wb_writes_now) begin
            gpr[mul_wb_addr] <= mul_wb_data;
            if (if_id_valid && id_rs == mul_wb_addr) begin
                if_id_rs_gpr_value <= mul_wb_data;
            end
            if (if_id_valid && id_rt == mul_wb_addr) begin
                if_id_rt_gpr_value <= mul_wb_data;
            end
            debug_wb_pc <= mul_wb_pc;
            debug_wb_rf_wen <= 4'hf;
            debug_wb_rf_wnum <= mul_wb_addr;
            debug_wb_rf_wdata <= mul_wb_data;
        end

        if (pair_wb_writes_now) begin
            gpr[pair_wb_addr] <= pair_wb_data;
            if (if_id_valid && id_rs == pair_wb_addr) begin
                if_id_rs_gpr_value <= pair_wb_data;
            end
            if (if_id_valid && id_rt == pair_wb_addr) begin
                if_id_rt_gpr_value <= pair_wb_data;
            end
            debug_wb_pc <= pair_wb_pc;
            debug_wb_rf_wen <= 4'hf;
            debug_wb_rf_wnum <= pair_wb_addr;
            debug_wb_rf_wdata <= pair_wb_data;
        end

        if (fused_load_response) begin
            fused_load_pending <= 1'b0;
            fused_load_has_store <= 1'b0;
            if (fused_load_wb_addr != 5'b0) begin
                gpr[fused_load_wb_addr] <= fused_load_value;
                if (if_id_valid && id_rs == fused_load_wb_addr)
                    if_id_rs_gpr_value <= fused_load_value;
                if (if_id_valid && id_rt == fused_load_wb_addr)
                    if_id_rt_gpr_value <= fused_load_value;
                debug_wb_pc <= fused_load_pc;
                debug_wb_rf_wen <= 4'hf;
                debug_wb_rf_wnum <= fused_load_wb_addr;
                debug_wb_rf_wdata <= fused_load_value;
            end
        end
        if (!fused_load_pending || fused_load_response ||
            control_redirect_valid) begin
            decode_fused_pair_hint <= 1'b0;
        end else if (decode_fused_lookahead_shape) begin
            decode_fused_pair_hint <= 1'b1;
        end

        gpr[0] <= 32'b0;

        if (fetch_response_now) begin
            if (fetch_response_backpressured) begin
                if (!icache_resp_valid) begin
                    icache_resp_valid <= 1'b1;
                    icache_resp_pc <= if_req_pc;
                    icache_resp_second_valid <= 1'b0;
                end
            end else if (icache_promote_second) begin
                icache_resp_valid <= 1'b1;
                icache_resp_pc <= icache_resp_second_pc;
                icache_resp_second_valid <= 1'b0;
            end else begin
                icache_resp_valid <= 1'b0;
                icache_resp_second_valid <= 1'b0;
            end
        end

        if (if_bus_valid && if_bus_ready) begin
            if_bus_valid <= 1'b0;
            if (if_req_cacheable) begin
                icache_data[if_req_index] <= if_bus_rdata;
                icache_tag[if_req_index] <= if_req_pc[31:ICACHE_TAG_LSB];
                icache_valid[if_req_index] <= 1'b1;
            end
        end

        if (bus_valid && bus_ready) begin
            if (bus_owner == BUS_MEM && bus_dcache_cacheable) begin
                if (bus_write) begin
                    dcache_prefetch_valid <= 1'b0;
                    dcache_prefetch_stream_seed <= 1'b0;
                end else if (ex_mem_no_allocate) begin
                    dcache_prefetch_valid <= 1'b0;
                    dcache_prefetch_stream_seed <= 1'b0;
                end else begin
                    dcache_prefetch_valid <= !bus_dcache_word && !bus_dcache_fill_bits[1];
                    dcache_prefetch_stream_seed <=
                        !bus_dcache_word && !bus_dcache_fill_bits[1] &&
                        dcache_stream_proven;
                    dcache_prefetch_addr <= bus_addr + 32'h0000_0004;
                    dcache_prefetch_bits <= bus_dcache_fill_bits;
                    dcache_prefetch_way <= dcache_fill_way;
                    dcache_prefetch_data <= bus_dcache_fill_data;
                end
            end
            bus_valid <= 1'b0;
            bus_owner <= BUS_NONE;
            if (bus_owner == BUS_DCPF) begin
                dcache_prefetch_killed <= 1'b0;
            end
        end

        if (dcache_prefetch_response) begin
            dcache_prefetch_active_stream <= 1'b0;
            dcache_prefetch_stream_seed <= 1'b0;
            if (dcache_prefetch_active_stream && !dcache_prefetch_killed) begin
                dcache_stream_valid <= 1'b1;
                dcache_stream_addr <= bus_addr;
                dcache_stream_data <= bus_rdata;
            end else if (!dcache_prefetch_active_stream &&
                         dcache_prefetch_stream_seed &&
                         !dcache_prefetch_killed &&
                         bus_addr < 32'h807f_fffc) begin
                dcache_stream_request_valid <= 1'b1;
                dcache_stream_request_addr <= bus_addr + 32'd4;
            end
        end

        if (dcache_mem_hit && dcache_mem_word &&
            !dcache_stream_valid && !dcache_stream_request_valid &&
            !(bus_valid && bus_owner == BUS_DCPF &&
              dcache_prefetch_active_stream) &&
            ex_mem_mem_addr < 32'h807f_fffc) begin
            dcache_stream_request_valid <= 1'b1;
            dcache_stream_request_addr <= ex_mem_mem_addr + 32'd4;
        end
        if (dcache_stream_proven) begin
            if (&dcache_stream_proven_age)
                dcache_stream_proven <= 1'b0;
            else
                dcache_stream_proven_age <= dcache_stream_proven_age + 6'd1;
        end

        if (dcache_stream_hit) begin
            dcache_stream_valid <= 1'b0;
            dcache_stream_proven <= 1'b1;
            dcache_stream_proven_age <= 6'b0;
            if (ex_mem_mem_addr < 32'h807f_fffc) begin
                dcache_stream_request_valid <= 1'b1;
                dcache_stream_request_addr <= ex_mem_mem_addr + 32'd4;
            end
        end

        if (dcache_demand_prefetch_create || dcache_no_allocate_enter) begin
            dcache_stream_valid <= 1'b0;
            dcache_stream_request_valid <= 1'b0;
        end
        if (dcache_no_allocate_enter)
            dcache_stream_proven <= 1'b0;

        if (dcache_stream_buffer_store_conflict)
            dcache_stream_valid <= 1'b0;
        if (dcache_stream_request_store_conflict)
            dcache_stream_request_valid <= 1'b0;

        if (dcache_prefetch_store_conflict ||
            dcache_stream_active_store_conflict) begin
            dcache_prefetch_killed <= 1'b1;
        end

`ifdef SIMULATION
        if (decode_fused_response_issue && !decode_fused_full_response_safe)
            $fatal(1, "fused lookahead bypassed a response safety condition");
        if (icache_invalidate_valid && dcache_fused_invalidate_valid)
            $fatal(1, "simultaneous I-cache invalidation commands");
        if (fused_load_response && mem_store_enqueue_complete)
            $fatal(1, "fused response collided with normal store enqueue");
        if (storeq_reserved_after_normal +
            ((fused_load_store_issue && !decode_fused_response_issue) ?
             3'd1 : 3'd0) > 3'd2)
            $fatal(1, "store queue reservation overflow");
`endif
        if (icache_invalidate_active_valid) begin
            if (icache_invalidate_hit) begin
                icache_valid[icache_invalidate_active_index] <= 1'b0;
            end
            icache_invalidate_valid <= 1'b0;
        end

        if (dcache_store_cache_complete) begin
            dcache_prefetch_valid <= 1'b0;
        end
        if (dcache_no_allocate_enter) begin
            dcache_prefetch_valid <= 1'b0;
        end

        if (mem_completes) begin
            mem_wb_valid <= ex_mem_valid;
            mem_wb_pc <= ex_mem_pc;
            mem_wb_wb_en <= ex_mem_wb_en && ex_mem_mem_read;
            mem_wb_wb_addr <= ex_mem_wb_addr;
            mem_wb_wb_data <= mem_load_value;
            mem_active <= 1'b0;
            if (dcache_store_cache_complete || mem_store_enqueue_complete) begin
                if (ex_mem_addr_icache_cacheable) begin
                    icache_invalidate_valid <= 1'b1;
                    icache_invalidate_index <= ex_mem_addr_index;
                    icache_invalidate_tag <= ex_mem_addr_icache_tag;
                end
                dcache_prefetch_valid <= 1'b0;
            end
        end else if (!mem_stall) begin
            mem_wb_valid <= ex_mem_valid && !(ex_mem_mem_read || ex_mem_mem_write);
            mem_wb_pc <= ex_mem_pc;
            mem_wb_wb_en <= ex_mem_wb_en && !(ex_mem_mem_read || ex_mem_mem_write);
            mem_wb_wb_addr <= ex_mem_wb_addr;
            mem_wb_wb_data <= ex_mem_wb_data;
        end else begin
            mem_wb_valid <= 1'b0;
        end

        if (!mem_stall && !mul_pipe_block) begin
            pair_wb_valid <= pair_mem_valid;
            pair_wb_pc <= pair_mem_pc;
            pair_wb_addr <= pair_mem_wb_addr;
            pair_wb_data <= pair_mem_wb_data;
            pair_mem_valid <= pair_ex_valid;
            pair_mem_pc <= pair_ex_pc;
            pair_mem_wb_addr <= pair_ex_wb_addr;
            pair_mem_wb_data <= pair_ex_alu_result;
            pair_mem_supersedes_mul <= pair_ex_supersedes_mul;
            pair_ex_valid <= pair_issue;
            pair_ex_supersedes_mul <= pair_issue_supersedes_mul;
            pair_ex_chain_rs <= pair_lane_alu_chain &&
                                delay_bundle_uses_rs &&
                                delay_bundle_rs == id_wb_addr;
            pair_ex_chain_rt <= pair_lane_alu_chain &&
                                delay_bundle_uses_rt &&
                                delay_bundle_rt == id_wb_addr;
            if (pair_issue) begin
                pair_ex_pc <= delay_bundle_pc;
                pair_ex_op <= delay_bundle_op;
                pair_ex_func <= delay_bundle_func;
                pair_ex_rs <= delay_bundle_rs;
                pair_ex_rt <= delay_bundle_rt;
                pair_ex_rs_value <= delay_bundle_rs_gpr_value;
                pair_ex_rt_value <= delay_bundle_rt_gpr_value;
                pair_ex_sa <= delay_bundle_inst[10:6];
                pair_ex_imm <= delay_bundle_inst[15:0];
                pair_ex_wb_addr <= delay_bundle_wb_addr;
            end

            ex_mem_valid <= id_ex_valid && !id_ex_is_mul &&
                            !ex_fused_load_store_issue;
            ex_mem_pc <= id_ex_pc;
            ex_mem_wb_en <= id_ex_wb_en && !id_ex_is_mul;
            ex_mem_wb_addr <= id_ex_wb_addr;
            ex_mem_wb_data <= ex_alu_result;
            ex_mem_mem_read <= id_ex_mem_read;
            ex_mem_mem_write <= id_ex_mem_write;
            ex_mem_mem_size <= id_ex_mem_size;
            ex_mem_mem_signed <= id_ex_mem_signed;
            ex_mem_mem_addr <= ex_addr_result;
            ex_mem_store_data <= ex_store_data;
            ex_mem_store_rt <= id_ex_rt;
            ex_mem_no_allocate <= id_ex_no_allocate_load;

            if (branch_bundle_recover_pending) begin
                id_ex_valid <= 1'b0;
                id_ex_wb_en <= 1'b0;
                id_ex_mem_read <= 1'b0;
                id_ex_mem_write <= 1'b0;
                id_ex_rs_from_pair_mem <= 1'b0;
                id_ex_rt_from_pair_mem <= 1'b0;
                id_ex_rs_from_ex_mem_alu <= 1'b0;
                id_ex_rt_from_ex_mem_alu <= 1'b0;
                id_ex_rs_from_ex_mem_load <= 1'b0;
                id_ex_rt_from_ex_mem_load <= 1'b0;
                id_ex_rs_from_mul_prod <= 1'b0;
                if_id_valid <= 1'b0;
                icache_resp_valid <= 1'b0;
                icache_resp_second_valid <= 1'b0;
                if (if_bus_free_after_ready) begin
                    branch_bundle_recover_pending <= 1'b0;
                    control_redirect_valid <= 1'b0;
                end
            end else if (load_use_hazard || control_dependency ||
                fused_load_reg_hazard || fused_load_memory_hazard ||
                control_storeq_drain_hazard ||
                mul_ex_hazard || mul_stage_hazard ||
                mul_prod_hazard) begin
                id_ex_valid <= 1'b0;
                id_ex_wb_en <= 1'b0;
                id_ex_mem_read <= 1'b0;
                id_ex_mem_write <= 1'b0;
                id_ex_rs_from_pair_mem <= 1'b0;
                id_ex_rt_from_pair_mem <= 1'b0;
                id_ex_rs_from_ex_mem_alu <= 1'b0;
                id_ex_rt_from_ex_mem_alu <= 1'b0;
                id_ex_rs_from_ex_mem_load <= 1'b0;
                id_ex_rt_from_ex_mem_load <= 1'b0;
                id_ex_rs_from_mul_prod <= 1'b0;
            end else if (mul_buffer_ex_bypass) begin
                id_ex_valid <= 1'b1;
                id_ex_pc <= delay_bundle_pc;
                id_ex_op <= delay_bundle_op;
                id_ex_func <= delay_bundle_func;
                id_ex_rs <= delay_bundle_rs;
                id_ex_rt <= delay_bundle_rt;
                id_ex_rs_value <= delay_bundle_rs_gpr_value;
                id_ex_rt_value <= delay_bundle_rt_gpr_value;
                id_ex_rs_from_pair_mem <= delay_input_rs_from_pair_mem;
                id_ex_rt_from_pair_mem <= delay_input_rt_from_pair_mem;
                id_ex_rs_from_ex_mem_alu <= delay_input_rs_from_ex_mem_alu;
                id_ex_rt_from_ex_mem_alu <= delay_input_rt_from_ex_mem_alu;
                id_ex_rs_from_ex_mem_load <= delay_input_rs_from_ex_mem_load;
                id_ex_rt_from_ex_mem_load <= delay_input_rt_from_ex_mem_load;
                id_ex_rs_from_mul_prod <= 1'b0;
                id_ex_sa <= delay_bundle_inst[10:6];
                id_ex_imm <= delay_bundle_inst[15:0];
                id_ex_wb_en <= delay_bundle_wb_en;
                id_ex_wb_addr <= delay_bundle_wb_addr;
                id_ex_mem_read <= 1'b0;
                id_ex_mem_write <= 1'b0;
                id_ex_mem_size <= SIZE_WORD;
                id_ex_mem_signed <= 1'b0;
                if_id_valid <= 1'b0;
                if (mul_buffer_spill_lookup_continuation) begin
                    if_id_valid <= 1'b1;
                    if_id_pc <= fetch_spill_pc;
                    if_id_inst <= fetch_spill_inst;
                    if_id_rs_gpr_value <= fetch_spill_rs_gpr_value;
                    if_id_rt_gpr_value <= fetch_spill_rt_gpr_value;
                    if_id_pred_taken <= 1'b0;
                    if_id_is_control <= 1'b0;
                end else if (mul_buffer_lookup_continuation) begin
                    if_id_valid <= 1'b1;
                    if_id_pc <= fetch_issue_pc;
                    if_id_inst <= fetch_issue_inst;
                    if_id_rs_gpr_value <= fetch_issue_rs_gpr_value;
                    if_id_rt_gpr_value <= fetch_issue_rt_gpr_value;
                    if_id_pred_taken <= 1'b0;
                    if_id_is_control <= 1'b0;
                end else if (fetch_spill_valid && !fetch_spill_is_control) begin
                    if_id_valid <= 1'b1;
                    if_id_pc <= fetch_spill_pc;
                    if_id_inst <= fetch_spill_inst;
                    if_id_rs_gpr_value <= fetch_spill_rs_gpr_value;
                    if_id_rt_gpr_value <= fetch_spill_rt_gpr_value;
                    if_id_pred_taken <= 1'b0;
                    if_id_is_control <= 1'b0;
                end else if (!fetch_spill_valid &&
                             fetch_response_can_enqueue &&
                             !fetch_response_is_control) begin
                    if_id_valid <= 1'b1;
                    if_id_pc <= fetch_response_pc;
                    if_id_inst <= fetch_response_inst;
                    if_id_rs_gpr_value <= fetch_response_rs_gpr_value;
                    if_id_rt_gpr_value <= fetch_response_rt_gpr_value;
                    if_id_pred_taken <= 1'b0;
                    if_id_is_control <= 1'b0;
                end
            end else if (fetch_response_branch_bundle) begin
                id_ex_valid <= 1'b1;
                id_ex_pc <= fetch_response_pc + 32'd4;
                id_ex_op <= response_branch_delay_op;
                id_ex_func <= response_branch_delay_func;
                id_ex_rs <= response_branch_delay_rs;
                id_ex_rt <= response_branch_delay_rt;
                id_ex_rs_value <= response_branch_delay_rs_value;
                id_ex_rt_value <= 32'b0;
                id_ex_rs_from_pair_mem <=
                    response_branch_delay_rs != 5'b0 && pair_ex_valid &&
                    pair_ex_wb_addr == response_branch_delay_rs;
                id_ex_rt_from_pair_mem <= 1'b0;
                id_ex_rs_from_ex_mem_alu <=
                    response_branch_delay_rs != 5'b0 && id_ex_valid && id_ex_wb_en &&
                    !id_ex_mem_read && !id_ex_is_mul &&
                    id_ex_wb_addr == response_branch_delay_rs;
                id_ex_rt_from_ex_mem_alu <= 1'b0;
                id_ex_rs_from_ex_mem_load <=
                    response_branch_delay_rs != 5'b0 && id_ex_valid && id_ex_wb_en &&
                    id_ex_mem_read && id_ex_wb_addr == response_branch_delay_rs;
                id_ex_rt_from_ex_mem_load <= 1'b0;
                id_ex_rs_from_mul_prod <= 1'b0;
                id_ex_sa <= response_branch_delay_inst[10:6];
                id_ex_imm <= response_branch_delay_inst[15:0];
                id_ex_wb_en <= 1'b1;
                id_ex_wb_addr <= response_branch_delay_rt;
                id_ex_mem_read <= 1'b0;
                id_ex_mem_write <= 1'b0;
                id_ex_mem_size <= SIZE_WORD;
                id_ex_mem_signed <= 1'b0;

                if_id_valid <= 1'b1;
                if_id_pc <= branch_bundle_predictor_target_pc;
                if_id_inst <= response_branch_target_inst;
                if_id_rs_gpr_value <= response_branch_target_rs_value;
                if_id_rt_gpr_value <= response_branch_target_rt_value;
                if_id_pred_taken <= 1'b0;
                if_id_is_control <= 1'b0;
                fetch_pc <= branch_bundle_predictor_target_pc + 32'd8;
                redirect_pending <= 1'b0;
                branch_bundle_recover_pending <= !response_branch_taken;
                if (!response_branch_taken) begin
                    control_redirect_valid <= 1'b1;
                    control_redirect_target <= fetch_response_pc + 32'd8;
                end
            end else if (fetch_response_delay_bundle) begin
                id_ex_valid <= 1'b1;
                id_ex_pc <= delay_bundle_pc;
                id_ex_op <= delay_bundle_op;
                id_ex_func <= delay_bundle_func;
                id_ex_rs <= delay_bundle_rs;
                id_ex_rt <= delay_bundle_rt;
                id_ex_rs_value <= delay_bundle_rs_gpr_value;
                id_ex_rt_value <= delay_bundle_rt_gpr_value;
                id_ex_rs_from_pair_mem <= delay_input_rs_from_pair_mem;
                id_ex_rt_from_pair_mem <= delay_input_rt_from_pair_mem;
                id_ex_rs_from_ex_mem_alu <= delay_input_rs_from_ex_mem_alu;
                id_ex_rt_from_ex_mem_alu <= delay_input_rt_from_ex_mem_alu;
                id_ex_rs_from_ex_mem_load <= delay_input_rs_from_ex_mem_load;
                id_ex_rt_from_ex_mem_load <= delay_input_rt_from_ex_mem_load;
                id_ex_rs_from_mul_prod <= delay_bundle_rs_from_mul_prod_now;
                id_ex_sa <= delay_bundle_inst[10:6];
                id_ex_imm <= delay_bundle_inst[15:0];
                id_ex_wb_en <= delay_bundle_wb_en;
                id_ex_wb_addr <= delay_bundle_wb_addr;
                id_ex_mem_read <= delay_bundle_mem_read;
                id_ex_mem_write <= delay_bundle_mem_write;
                id_ex_mem_size <= delay_bundle_mem_size;
                id_ex_mem_signed <= delay_bundle_mem_signed;

                if_id_valid <= delay_bundle_continuation;
                if (delay_bundle_continuation) begin
                    if_id_pc <= delay_bundle_continuation_pc;
                    if_id_inst <= delay_bundle_continuation_inst;
                    if_id_rs_gpr_value <= delay_bundle_continuation_rs_value;
                    if_id_rt_gpr_value <= delay_bundle_continuation_rt_value;
                    if_id_pred_taken <= delay_bundle_continuation_predict_taken;
                    if_id_is_control <= delay_bundle_continuation_is_control;
                end
                fetch_pc <= delay_bundle_continuation_second ?
                            delay_bundle_continuation_second_pc + 32'd4 :
                            delay_bundle_continue_pc +
                            (delay_bundle_continuation ? 32'd4 : 32'd0);
                redirect_pending <= delay_bundle_continuation &&
                                    delay_bundle_continuation_predict_taken;
                if (delay_bundle_continuation &&
                    delay_bundle_continuation_predict_taken) begin
                    redirect_target <= delay_bundle_continuation_predict_target;
                    redirect_delay_pc <= delay_bundle_continuation_pc + 32'd4;
                    fetch_pc <= delay_bundle_continuation_pc + 32'd4;
                end
                if (!can_issue_predicted_control_fetch &&
                    !delay_bundle_continuation) begin
                    control_redirect_valid <= 1'b1;
                    control_redirect_target <= delay_bundle_continue_pc;
                end
            end else begin
                id_ex_valid <= if_id_valid && !fused_load_store_issue;
                id_ex_pc <= if_id_pc;
                id_ex_op <= id_op;
                id_ex_func <= id_func;
                id_ex_rs <= id_rs;
                id_ex_rt <= id_rt;
                id_ex_rs_value <= id_rs_value;
                id_ex_rt_value <= id_rt_value;
                id_ex_rs_from_pair_mem <= id_input_rs_from_pair_mem;
                id_ex_rt_from_pair_mem <= id_input_rt_from_pair_mem;
                id_ex_rs_from_ex_mem_alu <= id_input_rs_from_ex_mem_alu;
                id_ex_rt_from_ex_mem_alu <= id_input_rt_from_ex_mem_alu;
                id_ex_rs_from_ex_mem_load <= id_input_rs_from_ex_mem_load;
                id_ex_rt_from_ex_mem_load <= id_input_rt_from_ex_mem_load;
                id_ex_rs_from_mul_prod <= id_rs_from_mul_prod_now;
                id_ex_sa <= id_sa;
                id_ex_imm <= id_imm;
                id_ex_wb_en <= id_wb_en;
                id_ex_wb_addr <= id_wb_addr;
                id_ex_mem_read <= id_mem_read;
                id_ex_mem_write <= id_mem_write;
                id_ex_mem_size <= id_mem_size;
                id_ex_mem_signed <= id_mem_signed;

                if (pair_issue || decode_fused_load_store_issue ||
                    decode_alu_load_issue) begin
                    if_id_valid <= 1'b0;
                    if (pair_lookup_continuation) begin
                        if_id_valid <= 1'b1;
                        if_id_pc <= fetch_issue_pc;
                        if_id_inst <= fetch_issue_inst;
                        if_id_rs_gpr_value <= fetch_issue_rs_gpr_value;
                        if_id_rt_gpr_value <= fetch_issue_rt_gpr_value;
                        if_id_pred_taken <= fetch_issue_predict_taken;
                        if_id_is_control <= fetch_issue_is_control;
                        if (fetch_issue_predict_taken) begin
                            redirect_pending <= 1'b1;
                            redirect_target <= fetch_issue_predict_target;
                            redirect_delay_pc <= fetch_issue_pc + 32'd4;
                        end
                    end else if (fetch_buf_take) begin
                        if (!fetch_spill_valid && fetch_response_can_enqueue) begin
                            if_id_valid <= 1'b1;
                            if_id_pc <= fetch_response_pc;
                            if_id_inst <= fetch_response_inst;
                            if_id_rs_gpr_value <= fetch_response_rs_gpr_value;
                            if_id_rt_gpr_value <= fetch_response_rt_gpr_value;
                            if_id_pred_taken <= fetch_response_predict_taken;
                            if_id_is_control <= fetch_response_is_control;
                            if (fetch_response_predict_taken) begin
                                redirect_pending <= 1'b1;
                                redirect_target <= fetch_response_predict_target;
                                redirect_delay_pc <= fetch_response_pc + 32'd4;
                            end
                        end
                    end else begin
                        if (fetch_response_second_valid) begin
                            if_id_valid <= 1'b1;
                            if_id_pc <= icache_resp_second_pc;
                            if_id_inst <= icache_resp_second_inst;
                            if_id_rs_gpr_value <= fetch_response_second_rs_gpr_value;
                            if_id_rt_gpr_value <= fetch_response_second_rt_gpr_value;
                            if_id_pred_taken <= fetch_response_second_predict_taken;
                            if_id_is_control <= fetch_response_second_is_control;
                            if (fetch_response_second_predict_taken) begin
                                redirect_pending <= 1'b1;
                                redirect_target <= fetch_response_second_predict_target;
                                redirect_delay_pc <= icache_resp_second_pc + 32'd4;
                            end
                        end
                    end
                end else if (fetch_buf_take) begin
                    if_id_valid <= 1'b1;
                    if_id_pc <= fetch_buf_pc;
                    if_id_inst <= fetch_buf_inst;
                    if_id_rs_gpr_value <= fetch_buf_rs_gpr_value;
                    if_id_rt_gpr_value <= fetch_buf_rt_gpr_value;
                    if_id_pred_taken <= fetch_buf_predict_taken && !redirect_pending && !control_resolving_now;
                    if_id_is_control <= fetch_buf_is_control;
                    if (redirect_action_now) begin
                        fetch_pc <= redirect_fetch_pc;
                        redirect_pending <= 1'b0;
                    end else begin
                        if (fetch_buf_predict_taken && !redirect_pending && !control_resolving_now) begin
                            redirect_pending <= 1'b1;
                            redirect_target <= fetch_buf_predict_target;
                            redirect_delay_pc <= fetch_buf_pc + 32'd4;
                            fetch_pc <= fetch_buf_pc + 32'd4;
                        end
                    end
                end else if (fetch_response_take) begin
                    if_id_valid <= 1'b1;
                    if_id_pc <= fetch_response_pc;
                    if_id_inst <= fetch_response_inst;
                    if_id_rs_gpr_value <= fetch_response_rs_gpr_value;
                    if_id_rt_gpr_value <= fetch_response_rt_gpr_value;
                    if_id_pred_taken <= fetch_response_predict_taken &&
                                        !redirect_pending && !control_resolving_now;
                    if_id_is_control <= fetch_response_is_control;
                    if (redirect_action_now) begin
                        fetch_pc <= redirect_fetch_pc;
                        redirect_pending <= 1'b0;
                    end else if (fetch_response_predict_taken &&
                                 !redirect_pending && !control_resolving_now) begin
                        redirect_pending <= 1'b1;
                        redirect_target <= fetch_response_predict_target;
                        redirect_delay_pc <= fetch_response_pc + 32'd4;
                        fetch_pc <= fetch_response_pc + 32'd4;
                    end
                end else if (if_id_valid) begin
                    if_id_valid <= 1'b0;
                end
            end
        end else begin
            if (ex_mem_mem_write && ex_mem_store_rt != 5'b0) begin
                if (mem_wb_writes_now && mem_wb_wb_addr == ex_mem_store_rt) begin
                    ex_mem_store_data <= mem_wb_wb_data;
                end else if (mul_prod_valid && mul_prod_wb_addr == ex_mem_store_rt) begin
                    ex_mem_store_data <= mul_prod_data;
                end else if (mul_wb_valid && mul_wb_addr == ex_mem_store_rt) begin
                    ex_mem_store_data <= mul_wb_data;
                end
            end
            if (mem_wb_writes_now) begin
                if (mem_wb_wb_addr == id_ex_rs) begin
                    id_ex_rs_value <= mem_wb_wb_data;
                    id_ex_rs_from_mul_prod <= 1'b0;
                end
                if (mem_wb_wb_addr == id_ex_rt) begin
                    id_ex_rt_value <= mem_wb_wb_data;
                end
            end else if (mul_wb_writes_now) begin
                if (mul_wb_addr == id_ex_rs) begin
                    id_ex_rs_value <= mul_wb_data;
                    id_ex_rs_from_mul_prod <= 1'b0;
                end
                if (mul_wb_addr == id_ex_rt) begin
                    id_ex_rt_value <= mul_wb_data;
                end
            end
        end

        if (control_redirect_valid) begin
            fetch_pc <= control_redirect_target;
            redirect_pending <= 1'b0;
        end

        if (bus_free_after_ready && mem_stage_needs_bus && !mem_active) begin
            bus_valid <= 1'b1;
            bus_owner <= BUS_MEM;
            bus_write <= ex_mem_mem_write;
            bus_size <= ex_mem_mem_size;
            bus_addr <= ex_mem_mem_addr;
            if (ex_mem_mem_write)
                bus_wdata <= mem_store_data;
            mem_active <= 1'b1;
            if (ex_mem_mem_write) begin
                if (ex_mem_addr_icache_cacheable) begin
                    icache_invalidate_valid <= 1'b1;
                    icache_invalidate_index <= ex_mem_addr_index;
                    icache_invalidate_tag <= ex_mem_addr_icache_tag;
                end
            end
        end else if (can_issue_ex_direct_load || decoupled_load_issue ||
                     decode_load_preissue) begin
            bus_valid <= 1'b1;
            bus_owner <= decoupled_load_issue ? BUS_FUSED : BUS_MEM;
            bus_write <= 1'b0;
            bus_size <= decoupled_load_issue ? fused_issue_load_size :
                        decode_load_preissue ? id_mem_size : id_ex_mem_size;
            bus_addr <= decoupled_load_issue ? fused_issue_load_addr :
                        decode_load_preissue ? decode_fused_load_addr :
                                               ex_direct_addr_result;
            if (decoupled_load_issue) begin
                fused_load_pending <= 1'b1;
                fused_load_has_store <= fused_load_store_issue;
                fused_load_pc <= fused_issue_load_pc;
                fused_load_addr <= fused_issue_load_addr;
                fused_load_wb_addr <= fused_issue_load_wb_addr;
                fused_load_size <= fused_issue_load_size;
                fused_load_signed <= fused_issue_load_signed;
                fused_store_pending_addr <= fused_store_addr;
            end else begin
                mem_active <= 1'b1;
            end
        end else if (can_issue_dcache_prefetch) begin
            bus_valid <= 1'b1;
            bus_owner <= BUS_DCPF;
            bus_write <= 1'b0;
            bus_size <= SIZE_WORD;
            bus_addr <= dcache_prefetch_launch_stream ?
                        dcache_stream_request_addr : dcache_prefetch_addr;
            dcache_prefetch_active_stream <= dcache_prefetch_launch_stream;
            if (can_issue_dcache_prefetch_stream) begin
                dcache_stream_request_valid <= 1'b0;
            end else begin
                dcache_prefetch_active_bits <= dcache_prefetch_bits;
                dcache_prefetch_active_way <= dcache_prefetch_way;
                dcache_prefetch_active_data <= dcache_prefetch_data;
                dcache_prefetch_valid <= dcache_demand_prefetch_create;
            end
            dcache_prefetch_killed <= 1'b0;
        end

        if (fetch_response_branch_bundle) begin
            icache_resp_valid <= 1'b1;
            icache_resp_pc <= response_branch_target_next_pc;
            icache_resp_second_valid <= 1'b0;
            fetch_pc <= branch_bundle_predictor_target_pc + 32'd8;
        end else if (can_issue_control_redirect_fetch) begin
            if_bus_valid <= 1'b1;
            if_bus_addr <= control_redirect_target;
            if_req_pc <= control_redirect_target;
            fetch_pc <= control_redirect_target + 32'd4;
        end else if (fetch_issue_wants) begin
            fetch_pc <= fetch_issue_next_pc;
            if_req_pc <= fetch_issue_pc;
            if (fetch_issue_hit) begin
                if (delay_bundle_lookup_continuation) begin
                    icache_resp_valid <= 1'b0;
                    icache_resp_second_valid <= 1'b0;
                    fetch_pc <= fetch_issue_second_hit ?
                                fetch_issue_after_second_pc :
                                fetch_issue_second_pc;
                end else if (mul_buffer_spill_lookup_continuation ||
                             mul_buffer_lookup_continuation) begin
                    icache_resp_valid <= 1'b0;
                    icache_resp_second_valid <= 1'b0;
                    fetch_pc <= fetch_issue_second_hit ?
                                fetch_issue_after_second_pc :
                                fetch_issue_second_pc;
                end else if (pair_lookup_continuation) begin
                    icache_resp_valid <= 1'b0;
                    icache_resp_second_valid <= 1'b0;
                    fetch_pc <= fetch_issue_predict_taken ?
                                fetch_issue_second_pc :
                                (fetch_issue_second_hit ?
                                 fetch_issue_after_second_pc :
                                 fetch_issue_second_pc);
                end else if (icache_promote_second) begin
                    icache_resp_second_valid <= 1'b1;
                    icache_resp_second_pc <= fetch_issue_pc;
                end else begin
                    icache_resp_valid <= 1'b1;
                    icache_resp_pc <= fetch_issue_pc;
                    icache_resp_second_valid <= fetch_issue_dual_hit;
                    icache_resp_second_pc <= fetch_issue_second_pc;
                end
            end else begin
                if (!icache_promote_second)
                    icache_resp_second_valid <= 1'b0;
                if_bus_valid <= 1'b1;
                if_bus_addr <= fetch_issue_pc;
            end
        end

        case ({storeq_enqueue, storeq_drain_complete})
            2'b10: storeq_count <= storeq_count + 2'd1;
            2'b01: storeq_count <= storeq_count - 2'd1;
            default: storeq_count <= storeq_count;
        endcase
        if (storeq_drain_complete)
            storeq_head <= ~storeq_head;

        if (storeq_enqueue) begin
            if (storeq_enqueue_slot) begin
                storeq_addr1 <= storeq_enqueue_fused ?
                                fused_store_pending_addr : ex_mem_mem_addr;
                storeq_size1 <= storeq_enqueue_fused ?
                                SIZE_WORD : ex_mem_mem_size;
                storeq_data1 <= storeq_enqueue_fused ?
                                fused_load_value : mem_store_data;
            end else begin
                storeq_addr0 <= storeq_enqueue_fused ?
                                fused_store_pending_addr : ex_mem_mem_addr;
                storeq_size0 <= storeq_enqueue_fused ?
                                SIZE_WORD : ex_mem_mem_size;
                storeq_data0 <= storeq_enqueue_fused ?
                                fused_load_value : mem_store_data;
            end
        end

    end
end

endmodule

`ifndef FETCH_QUEUE_STANDALONE
(* keep_hierarchy = "yes" *) module fetch_queue4_state(
    input  wire        clk,
    input  wire        reset,
    input  wire        enable,
    input  wire        fetch_response_now,
    input  wire        fetch_response_can_enqueue,
    input  wire        fetch_response_first_accept,
    input  wire        fetch_buf_take,
    input  wire        fetch_response_take,
    input  wire [31:0] fetch_response_pc,
    input  wire [31:0] fetch_response_inst,
    input  wire        icache_queue_second,
    input  wire [31:0] icache_resp_second_pc,
    input  wire [31:0] icache_resp_second_inst,
    input  wire        mem_stall,
    input  wire        mul_pipe_block,
    input  wire        load_use_hazard,
    input  wire        control_dependency,
    input  wire        fused_load_reg_hazard,
    input  wire        fused_load_memory_hazard,
    input  wire        control_storeq_drain_hazard,
    input  wire        mul_ex_hazard,
    input  wire        mul_stage_hazard,
    input  wire        mul_prod_hazard,
    input  wire        mul_buffer_ex_bypass,
    input  wire        mul_buffer_spill_lookup_continuation,
    input  wire        mul_buffer_lookup_continuation,
    input  wire        fetch_response_is_control,
    input  wire        fetch_response_predict_taken,
    input  wire        fetch_response_second_predict_taken,
    input  wire        fetch_response_second_is_control,
    input  wire [31:0] fetch_issue_pc,
    input  wire [31:0] fetch_issue_inst,
    input  wire        fetch_issue_predict_taken,
    input  wire        fetch_issue_is_control,
    input  wire        fetch_issue_second_hit,
    input  wire [31:0] fetch_issue_second_pc,
    input  wire [31:0] fetch_issue_second_inst,
    input  wire        fetch_issue_second_predict_taken,
    input  wire        fetch_issue_second_is_control,
    input  wire        fetch_response_delay_bundle,
    input  wire        fetch_response_branch_bundle,
    input  wire        delay_bundle_continuation_second,
    input  wire [31:0] delay_bundle_continuation_second_pc,
    input  wire [31:0] delay_bundle_continuation_second_inst,
    input  wire        pair_issue,
    input  wire        decode_fused_load_store_issue,
    input  wire        pair_lookup_continuation,
    input  wire        redirect_action_now,
    input  wire        control_redirect_valid,
    output wire        fetch_buf_valid,
    output wire [31:0] fetch_buf_pc,
    output wire [31:0] fetch_buf_inst,
    output wire        fetch_buf_predict_taken,
    output wire        fetch_buf_is_control,
    output wire        fetch_spill_valid,
    output wire [31:0] fetch_spill_pc,
    output wire [31:0] fetch_spill_inst,
    output wire        fetch_spill_is_control,
    output wire [2:0]  queue_count
);

wire pipeline_advance = !mem_stall && !mul_pipe_block;
wire decode_interlocked =
    load_use_hazard || control_dependency || fused_load_reg_hazard ||
    fused_load_memory_hazard || control_storeq_drain_hazard ||
    mul_ex_hazard || mul_stage_hazard || mul_prod_hazard;

reg        queue_flush;
reg [1:0]  queue_pop_count;
reg [1:0]  queue_push_count;
reg [31:0] queue_push0_pc;
reg [31:0] queue_push0_inst;
reg [31:0] queue_push1_pc;
reg [31:0] queue_push1_inst;
reg        queue_push0_issue1;
reg        queue_push0_response0;
reg        queue_push0_response1;
reg        queue_push1_response1;
reg        queue_txn_flush;
reg [1:0]  queue_txn_pop_count;
reg [1:0]  queue_txn_push_count;
reg        queue_txn_push0_issue1;
reg        queue_txn_push0_response0;
reg        queue_txn_push0_response1;
reg        queue_txn_push1_response1;
reg        queue_txn_issue0_pred_taken;
reg        queue_txn_issue0_is_control;
reg        queue_txn_issue1_pred_taken;
reg        queue_txn_issue1_is_control;
reg        queue_txn_response0_pred_taken;
reg        queue_txn_response0_is_control;
reg        queue_txn_response1_pred_taken;
reg        queue_txn_response1_is_control;
reg [63:0] queue_txn_issue0_packet;
reg [63:0] queue_txn_issue1_packet;
reg [63:0] queue_txn_response0_packet;
reg [63:0] queue_txn_response1_packet;

wire [63:0] queue_txn_push0_packet =
    queue_txn_push0_response1 ? queue_txn_response1_packet :
    queue_txn_push0_response0 ? queue_txn_response0_packet :
    queue_txn_push0_issue1 ? queue_txn_issue1_packet :
                             queue_txn_issue0_packet;
wire [63:0] queue_txn_push1_packet =
    queue_txn_push1_response1 ? queue_txn_response1_packet :
                                queue_txn_issue1_packet;
wire queue_txn_push0_pred_taken =
    queue_txn_push0_response1 ? queue_txn_response1_pred_taken :
    queue_txn_push0_response0 ? queue_txn_response0_pred_taken :
    queue_txn_push0_issue1 ? queue_txn_issue1_pred_taken :
                             queue_txn_issue0_pred_taken;
wire queue_txn_push0_is_control =
    queue_txn_push0_response1 ? queue_txn_response1_is_control :
    queue_txn_push0_response0 ? queue_txn_response0_is_control :
    queue_txn_push0_issue1 ? queue_txn_issue1_is_control :
                             queue_txn_issue0_is_control;
wire queue_txn_push1_pred_taken =
    queue_txn_push1_response1 ? queue_txn_response1_pred_taken :
                                queue_txn_issue1_pred_taken;
wire queue_txn_push1_is_control =
    queue_txn_push1_response1 ? queue_txn_response1_is_control :
                                queue_txn_issue1_is_control;

wire [3:0] unused_head0_epoch;
wire       unused_head0_is_delay_slot;
wire [3:0] unused_head1_epoch;
wire       unused_head1_pred_taken;
wire       unused_head1_is_delay_slot;

always @(*) begin
    queue_flush = 1'b0;
    queue_pop_count = 2'd0;
    queue_push_count = 2'd0;
    queue_push0_pc = 32'b0;
    queue_push0_inst = 32'b0;
    queue_push1_pc = 32'b0;
    queue_push1_inst = 32'b0;
    queue_push0_issue1 = 1'b0;
    queue_push0_response0 = 1'b0;
    queue_push0_response1 = 1'b0;
    queue_push1_response1 = 1'b0;

    if (enable) begin
        if (control_redirect_valid) begin
            queue_flush = 1'b1;
        end else if (pipeline_advance && !decode_interlocked) begin
            if (mul_buffer_ex_bypass) begin
                if (mul_buffer_spill_lookup_continuation) begin
                    queue_pop_count = 2'd2;
                    queue_push_count = fetch_issue_second_hit ? 2'd2 : 2'd1;
                    queue_push0_pc = fetch_issue_pc;
                    queue_push0_inst = fetch_issue_inst;
                    queue_push1_pc = fetch_issue_second_pc;
                    queue_push1_inst = fetch_issue_second_inst;
                end else if (mul_buffer_lookup_continuation) begin
                    queue_pop_count = 2'd1;
                    queue_push_count = fetch_issue_second_hit ? 2'd1 : 2'd0;
                    queue_push0_pc = fetch_issue_second_pc;
                    queue_push0_inst = fetch_issue_second_inst;
                    queue_push0_issue1 = 1'b1;
                end else if (fetch_spill_valid && !fetch_spill_is_control) begin
                    queue_pop_count = 2'd2;
                    if (fetch_response_first_accept) begin
                        queue_push_count = icache_queue_second ? 2'd2 : 2'd1;
                        queue_push0_pc = fetch_response_pc;
                        queue_push0_inst = fetch_response_inst;
                        queue_push0_response0 = 1'b1;
                        queue_push1_pc = icache_resp_second_pc;
                        queue_push1_inst = icache_resp_second_inst;
                        queue_push1_response1 = 1'b1;
                    end
                end else if (!fetch_spill_valid &&
                             fetch_response_first_accept &&
                             !fetch_response_is_control) begin
                    queue_pop_count = 2'd1;
                    queue_push_count = icache_queue_second ? 2'd1 : 2'd0;
                    queue_push0_pc = icache_resp_second_pc;
                    queue_push0_inst = icache_resp_second_inst;
                    queue_push0_response1 = 1'b1;
                end else begin
                    queue_pop_count = 2'd1;
                    if (fetch_response_first_accept) begin
                        queue_push_count = icache_queue_second ? 2'd2 : 2'd1;
                        queue_push0_pc = fetch_response_pc;
                        queue_push0_inst = fetch_response_inst;
                        queue_push0_response0 = 1'b1;
                        queue_push1_pc = icache_resp_second_pc;
                        queue_push1_inst = icache_resp_second_inst;
                        queue_push1_response1 = 1'b1;
                    end
                end
            end else if (fetch_response_delay_bundle) begin
                queue_flush = 1'b1;
                queue_push_count = delay_bundle_continuation_second ? 2'd1 : 2'd0;
                queue_push0_pc = delay_bundle_continuation_second_pc;
                queue_push0_inst = delay_bundle_continuation_second_inst;
                queue_push0_issue1 = 1'b1;
            end else if (pair_issue || decode_fused_load_store_issue) begin
                if (pair_lookup_continuation) begin
                    queue_pop_count = 2'd1;
                    queue_push_count = fetch_issue_second_hit ? 2'd1 : 2'd0;
                    queue_push0_pc = fetch_issue_second_pc;
                    queue_push0_inst = fetch_issue_second_inst;
                    queue_push0_issue1 = 1'b1;
                end else if (fetch_buf_take) begin
                    queue_pop_count = 2'd1;
                    if (fetch_spill_valid && fetch_response_first_accept) begin
                        queue_push_count = icache_queue_second ? 2'd2 : 2'd1;
                        queue_push0_pc = fetch_response_pc;
                        queue_push0_inst = fetch_response_inst;
                        queue_push0_response0 = 1'b1;
                        queue_push1_pc = icache_resp_second_pc;
                        queue_push1_inst = icache_resp_second_inst;
                        queue_push1_response1 = 1'b1;
                    end else if (!fetch_spill_valid &&
                                 fetch_response_first_accept &&
                                 icache_queue_second) begin
                        queue_push_count = 2'd1;
                        queue_push0_pc = icache_resp_second_pc;
                        queue_push0_inst = icache_resp_second_inst;
                        queue_push0_response1 = 1'b1;
                    end
                end
            end else if (fetch_buf_take) begin
                if (redirect_action_now) begin
                    queue_flush = 1'b1;
                end else begin
                    queue_pop_count = 2'd1;
                    if (fetch_response_first_accept) begin
                        queue_push_count = icache_queue_second ? 2'd2 : 2'd1;
                        queue_push0_pc = fetch_response_pc;
                        queue_push0_inst = fetch_response_inst;
                        queue_push0_response0 = 1'b1;
                        queue_push1_pc = icache_resp_second_pc;
                        queue_push1_inst = icache_resp_second_inst;
                        queue_push1_response1 = 1'b1;
                    end
                end
            end else if (fetch_response_take) begin
                if (redirect_action_now) begin
                    queue_flush = 1'b1;
                end else if (icache_queue_second) begin
                    queue_push_count = 2'd1;
                    queue_push0_pc = icache_resp_second_pc;
                    queue_push0_inst = icache_resp_second_inst;
                    queue_push0_response1 = 1'b1;
                end
            end else if (fetch_response_now &&
                         fetch_response_first_accept) begin
                queue_push_count = icache_queue_second ? 2'd2 : 2'd1;
                queue_push0_pc = fetch_response_pc;
                queue_push0_inst = fetch_response_inst;
                queue_push0_response0 = 1'b1;
                queue_push1_pc = icache_resp_second_pc;
                queue_push1_inst = icache_resp_second_inst;
                queue_push1_response1 = 1'b1;
            end
        end else if (fetch_response_now) begin
            if (fetch_response_first_accept && !fetch_buf_take &&
                !fetch_response_take) begin
                queue_push_count = icache_queue_second ? 2'd2 : 2'd1;
                queue_push0_pc = fetch_response_pc;
                queue_push0_inst = fetch_response_inst;
                queue_push0_response0 = 1'b1;
                queue_push1_pc = icache_resp_second_pc;
                queue_push1_inst = icache_resp_second_inst;
                queue_push1_response1 = 1'b1;
            end else if (fetch_response_take && icache_queue_second) begin
                queue_push_count = 2'd1;
                queue_push0_pc = icache_resp_second_pc;
                queue_push0_inst = icache_resp_second_inst;
                queue_push0_response1 = 1'b1;
            end
        end
    end
end

always @(posedge clk) begin
    if (reset) begin
        queue_txn_flush <= 1'b0;
        queue_txn_pop_count <= 2'd0;
        queue_txn_push_count <= 2'd0;
        queue_txn_push0_issue1 <= 1'b0;
        queue_txn_push0_response0 <= 1'b0;
        queue_txn_push0_response1 <= 1'b0;
        queue_txn_push1_response1 <= 1'b0;
        queue_txn_issue0_pred_taken <= 1'b0;
        queue_txn_issue0_is_control <= 1'b0;
        queue_txn_issue1_pred_taken <= 1'b0;
        queue_txn_issue1_is_control <= 1'b0;
        queue_txn_response0_pred_taken <= 1'b0;
        queue_txn_response0_is_control <= 1'b0;
        queue_txn_response1_pred_taken <= 1'b0;
        queue_txn_response1_is_control <= 1'b0;
        queue_txn_issue0_packet <= 64'b0;
        queue_txn_issue1_packet <= 64'b0;
        queue_txn_response0_packet <= 64'b0;
        queue_txn_response1_packet <= 64'b0;
    end else begin
        queue_txn_flush <= queue_flush;
        queue_txn_pop_count <= queue_pop_count;
        queue_txn_push_count <=
            fetch_response_branch_bundle ? 2'd0 : queue_push_count;
        queue_txn_push0_issue1 <= queue_push0_issue1;
        queue_txn_push0_response0 <= queue_push0_response0;
        queue_txn_push0_response1 <= queue_push0_response1;
        queue_txn_push1_response1 <= queue_push1_response1;
        queue_txn_issue0_pred_taken <= fetch_issue_predict_taken;
        queue_txn_issue0_is_control <= fetch_issue_is_control;
        queue_txn_issue1_pred_taken <= fetch_issue_second_predict_taken;
        queue_txn_issue1_is_control <= fetch_issue_second_is_control;
        queue_txn_response0_pred_taken <= fetch_response_predict_taken;
        queue_txn_response0_is_control <= fetch_response_is_control;
        queue_txn_response1_pred_taken <= fetch_response_second_predict_taken;
        queue_txn_response1_is_control <= fetch_response_second_is_control;
        queue_txn_issue0_packet <= {fetch_issue_inst, fetch_issue_pc};
        queue_txn_issue1_packet <= {
            fetch_issue_second_inst, fetch_issue_second_pc};
        queue_txn_response0_packet <= {
            fetch_response_inst, fetch_response_pc};
        queue_txn_response1_packet <= {
            icache_resp_second_inst, icache_resp_second_pc};
    end
end

fetch_queue4_txn u_queue (
    .clk(clk),
    .reset(reset),
    .flush(queue_txn_flush),
    .pop_count(queue_txn_pop_count),
    .push_count(queue_txn_push_count),
    .push0_pc(queue_txn_push0_packet[31:0]),
    .push0_inst(queue_txn_push0_packet[63:32]),
    .push0_epoch(4'b0),
    .push0_pred_taken(queue_txn_push0_pred_taken),
    .push0_is_control(queue_txn_push0_is_control),
    .push0_is_delay_slot(1'b0),
    .push1_pc(queue_txn_push1_packet[31:0]),
    .push1_inst(queue_txn_push1_packet[63:32]),
    .push1_epoch(4'b0),
    .push1_pred_taken(queue_txn_push1_pred_taken),
    .push1_is_control(queue_txn_push1_is_control),
    .push1_is_delay_slot(1'b0),
    .count(queue_count),
    .head0_valid(fetch_buf_valid),
    .head0_pc(fetch_buf_pc),
    .head0_inst(fetch_buf_inst),
    .head0_epoch(unused_head0_epoch),
    .head0_pred_taken(fetch_buf_predict_taken),
    .head0_is_control(fetch_buf_is_control),
    .head0_is_delay_slot(unused_head0_is_delay_slot),
    .head1_valid(fetch_spill_valid),
    .head1_pc(fetch_spill_pc),
    .head1_inst(fetch_spill_inst),
    .head1_epoch(unused_head1_epoch),
    .head1_pred_taken(unused_head1_pred_taken),
    .head1_is_control(fetch_spill_is_control),
    .head1_is_delay_slot(unused_head1_is_delay_slot)
);

`ifdef SIMULATION
wire [2:0]  shadow_queue_count;
wire        shadow_head0_valid;
wire [31:0] shadow_head0_pc;
wire [31:0] shadow_head0_inst;
wire [3:0]  shadow_head0_epoch;
wire        shadow_head0_pred_taken;
wire        shadow_head0_is_control;
wire        shadow_head0_is_delay_slot;
wire        shadow_head1_valid;
wire [31:0] shadow_head1_pc;
wire [31:0] shadow_head1_inst;
wire [3:0]  shadow_head1_epoch;
wire        shadow_head1_pred_taken;
wire        shadow_head1_is_control;
wire        shadow_head1_is_delay_slot;

fetch_queue4 u_queue_shadow (
    .clk(clk),
    .reset(reset),
    .flush(queue_flush),
    .pop_count(queue_pop_count),
    .push_count(fetch_response_branch_bundle ? 2'd0 : queue_push_count),
    .push0_pc(queue_push0_pc),
    .push0_inst(queue_push0_inst),
    .push0_epoch(4'b0),
    .push0_pred_taken(1'b0),
    .push0_is_control(1'b0),
    .push0_is_delay_slot(1'b0),
    .push1_pc(queue_push1_pc),
    .push1_inst(queue_push1_inst),
    .push1_epoch(4'b0),
    .push1_pred_taken(1'b0),
    .push1_is_control(1'b0),
    .push1_is_delay_slot(1'b0),
    .count(shadow_queue_count),
    .head0_valid(shadow_head0_valid),
    .head0_pc(shadow_head0_pc),
    .head0_inst(shadow_head0_inst),
    .head0_epoch(shadow_head0_epoch),
    .head0_pred_taken(shadow_head0_pred_taken),
    .head0_is_control(shadow_head0_is_control),
    .head0_is_delay_slot(shadow_head0_is_delay_slot),
    .head1_valid(shadow_head1_valid),
    .head1_pc(shadow_head1_pc),
    .head1_inst(shadow_head1_inst),
    .head1_epoch(shadow_head1_epoch),
    .head1_pred_taken(shadow_head1_pred_taken),
    .head1_is_control(shadow_head1_is_control),
    .head1_is_delay_slot(shadow_head1_is_delay_slot)
);

always @(posedge clk) begin
    if (!reset &&
        ((queue_txn_push0_issue1 && queue_txn_push0_response0) ||
         (queue_txn_push0_issue1 && queue_txn_push0_response1) ||
         (queue_txn_push0_response0 && queue_txn_push0_response1))) begin
        $fatal(1, "fetch transaction source tokens are not one-hot");
    end
    if (!reset &&
        (queue_count != shadow_queue_count ||
         fetch_buf_valid != shadow_head0_valid ||
         (fetch_buf_valid &&
          (fetch_buf_pc != shadow_head0_pc ||
           fetch_buf_inst != shadow_head0_inst)) ||
         fetch_spill_valid != shadow_head1_valid ||
         (fetch_spill_valid &&
          (fetch_spill_pc != shadow_head1_pc ||
           fetch_spill_inst != shadow_head1_inst)))) begin
        $fatal(1, "registered fetch queue transaction mismatch");
    end
end
`endif

`ifdef FETCH_QUEUE_COMPAT_CHECK
wire        legacy_fetch_buf_valid;
wire [31:0] legacy_fetch_buf_pc;
wire [31:0] legacy_fetch_buf_inst;
wire        legacy_fetch_spill_valid;
wire [31:0] legacy_fetch_spill_pc;
wire [31:0] legacy_fetch_spill_inst;

fetch_queue2_state u_legacy_queue (
    .clk(clk),
    .reset(reset),
    .enable(enable),
    .fetch_response_now(fetch_response_now),
    .fetch_response_can_enqueue(fetch_response_can_enqueue),
    .fetch_buf_take(fetch_buf_take),
    .fetch_response_take(fetch_response_take),
    .fetch_response_pc(fetch_response_pc),
    .fetch_response_inst(fetch_response_inst),
    .icache_queue_second(icache_queue_second),
    .icache_resp_second_pc(icache_resp_second_pc),
    .icache_resp_second_inst(icache_resp_second_inst),
    .mem_stall(mem_stall),
    .mul_pipe_block(mul_pipe_block),
    .load_use_hazard(load_use_hazard),
    .control_dependency(control_dependency),
    .fused_load_reg_hazard(fused_load_reg_hazard),
    .fused_load_memory_hazard(fused_load_memory_hazard),
    .control_storeq_drain_hazard(control_storeq_drain_hazard),
    .mul_ex_hazard(mul_ex_hazard),
    .mul_stage_hazard(mul_stage_hazard),
    .mul_prod_hazard(mul_prod_hazard),
    .mul_buffer_ex_bypass(mul_buffer_ex_bypass),
    .mul_buffer_spill_lookup_continuation(
        mul_buffer_spill_lookup_continuation),
    .mul_buffer_lookup_continuation(mul_buffer_lookup_continuation),
    .fetch_spill_is_control(fetch_spill_is_control),
    .fetch_response_is_control(fetch_response_is_control),
    .fetch_issue_pc(fetch_issue_pc),
    .fetch_issue_inst(fetch_issue_inst),
    .fetch_issue_second_hit(fetch_issue_second_hit),
    .fetch_issue_second_pc(fetch_issue_second_pc),
    .fetch_issue_second_inst(fetch_issue_second_inst),
    .fetch_response_delay_bundle(fetch_response_delay_bundle),
    .delay_bundle_continuation_second(delay_bundle_continuation_second),
    .delay_bundle_continuation_second_pc(delay_bundle_continuation_second_pc),
    .delay_bundle_continuation_second_inst(
        delay_bundle_continuation_second_inst),
    .pair_issue(pair_issue),
    .decode_fused_load_store_issue(
        decode_fused_load_store_issue || decode_alu_load_issue),
    .pair_lookup_continuation(pair_lookup_continuation),
    .redirect_action_now(redirect_action_now),
    .control_redirect_valid(control_redirect_valid),
    .fetch_buf_valid(legacy_fetch_buf_valid),
    .fetch_buf_pc(legacy_fetch_buf_pc),
    .fetch_buf_inst(legacy_fetch_buf_inst),
    .fetch_spill_valid(legacy_fetch_spill_valid),
    .fetch_spill_pc(legacy_fetch_spill_pc),
    .fetch_spill_inst(legacy_fetch_spill_inst)
);

reg [1:0] debug_prev_pop_count;
reg [1:0] debug_prev_push_count;
reg       debug_prev_flush;
reg       debug_prev_response_now;
reg       debug_prev_response_can_enqueue;
reg       debug_prev_fetch_buf_take;
reg       debug_prev_fetch_response_take;
reg       debug_prev_icache_queue_second;
reg       debug_prev_pair_issue;
reg       debug_prev_fused_issue;
reg       debug_prev_mul_bypass;
reg       debug_prev_mul_spill_continuation;
reg       debug_prev_mul_continuation;
reg       debug_prev_delay_bundle;
reg       debug_prev_pair_continuation;
reg       debug_prev_redirect_action;
reg       debug_prev_control_redirect;
reg       debug_prev_pipeline_advance;
reg       debug_prev_decode_interlocked;
reg       debug_prev_buf_valid;
reg       debug_prev_spill_valid;

always @(posedge clk) begin
    if (!reset) begin
        if (queue_count > 3'd2)
            $fatal(1, "fetch_queue4_state compatibility depth exceeded");
    end
    debug_prev_pop_count <= queue_pop_count;
    debug_prev_push_count <= queue_push_count;
    debug_prev_flush <= queue_flush;
    debug_prev_response_now <= fetch_response_now;
    debug_prev_response_can_enqueue <= fetch_response_can_enqueue;
    debug_prev_fetch_buf_take <= fetch_buf_take;
    debug_prev_fetch_response_take <= fetch_response_take;
    debug_prev_icache_queue_second <= icache_queue_second;
    debug_prev_pair_issue <= pair_issue;
    debug_prev_fused_issue <= decode_fused_load_store_issue;
    debug_prev_mul_bypass <= mul_buffer_ex_bypass;
    debug_prev_mul_spill_continuation <= mul_buffer_spill_lookup_continuation;
    debug_prev_mul_continuation <= mul_buffer_lookup_continuation;
    debug_prev_delay_bundle <= fetch_response_delay_bundle;
    debug_prev_pair_continuation <= pair_lookup_continuation;
    debug_prev_redirect_action <= redirect_action_now;
    debug_prev_control_redirect <= control_redirect_valid;
    debug_prev_pipeline_advance <= pipeline_advance;
    debug_prev_decode_interlocked <= decode_interlocked;
    debug_prev_buf_valid <= fetch_buf_valid;
    debug_prev_spill_valid <= fetch_spill_valid;
end

always @(negedge clk) begin
    if (!reset &&
        (fetch_buf_valid != legacy_fetch_buf_valid ||
         (fetch_buf_valid &&
          (fetch_buf_pc != legacy_fetch_buf_pc ||
           fetch_buf_inst != legacy_fetch_buf_inst)) ||
         fetch_spill_valid != legacy_fetch_spill_valid ||
         (fetch_spill_valid &&
          (fetch_spill_pc != legacy_fetch_spill_pc ||
           fetch_spill_inst != legacy_fetch_spill_inst)))) begin
        $display("queue mismatch new=%0d:%08x/%0d:%08x legacy=%0d:%08x/%0d:%08x prior=%0d/%0d pop=%0d push=%0d flush=%0d response=%0d can=%0d take=%0d/%0d second=%0d pair=%0d fused=%0d mul=%0d cont=%0d/%0d delay=%0d paircont=%0d redirect=%0d/%0d advance=%0d interlock=%0d",
                 fetch_buf_valid, fetch_buf_pc,
                 fetch_spill_valid, fetch_spill_pc,
                 legacy_fetch_buf_valid, legacy_fetch_buf_pc,
                 legacy_fetch_spill_valid, legacy_fetch_spill_pc,
                 debug_prev_buf_valid, debug_prev_spill_valid,
                 debug_prev_pop_count, debug_prev_push_count,
                 debug_prev_flush, debug_prev_response_now,
                 debug_prev_response_can_enqueue,
                 debug_prev_fetch_buf_take,
                 debug_prev_fetch_response_take,
                 debug_prev_icache_queue_second, debug_prev_pair_issue,
                 debug_prev_fused_issue, debug_prev_mul_bypass,
                 debug_prev_mul_spill_continuation,
                 debug_prev_mul_continuation,
                 debug_prev_delay_bundle,
                 debug_prev_pair_continuation,
                 debug_prev_redirect_action,
                 debug_prev_control_redirect,
                 debug_prev_pipeline_advance,
                 debug_prev_decode_interlocked);
        $fatal(1, "fetch queue compatibility mismatch");
    end
end
`endif

endmodule
`endif

(* keep_hierarchy = "yes" *) module fetch_queue2_state(
    input  wire        clk,
    input  wire        reset,
    input  wire        enable,
    input  wire        fetch_response_now,
    input  wire        fetch_response_can_enqueue,
    input  wire        fetch_buf_take,
    input  wire        fetch_response_take,
    input  wire [31:0] fetch_response_pc,
    input  wire [31:0] fetch_response_inst,
    input  wire        icache_queue_second,
    input  wire [31:0] icache_resp_second_pc,
    input  wire [31:0] icache_resp_second_inst,
    input  wire        mem_stall,
    input  wire        mul_pipe_block,
    input  wire        load_use_hazard,
    input  wire        control_dependency,
    input  wire        fused_load_reg_hazard,
    input  wire        fused_load_memory_hazard,
    input  wire        control_storeq_drain_hazard,
    input  wire        mul_ex_hazard,
    input  wire        mul_stage_hazard,
    input  wire        mul_prod_hazard,
    input  wire        mul_buffer_ex_bypass,
    input  wire        mul_buffer_spill_lookup_continuation,
    input  wire        mul_buffer_lookup_continuation,
    input  wire        fetch_spill_is_control,
    input  wire        fetch_response_is_control,
    input  wire [31:0] fetch_issue_pc,
    input  wire [31:0] fetch_issue_inst,
    input  wire        fetch_issue_second_hit,
    input  wire [31:0] fetch_issue_second_pc,
    input  wire [31:0] fetch_issue_second_inst,
    input  wire        fetch_response_delay_bundle,
    input  wire        delay_bundle_continuation_second,
    input  wire [31:0] delay_bundle_continuation_second_pc,
    input  wire [31:0] delay_bundle_continuation_second_inst,
    input  wire        pair_issue,
    input  wire        decode_fused_load_store_issue,
    input  wire        pair_lookup_continuation,
    input  wire        redirect_action_now,
    input  wire        control_redirect_valid,
    output reg         fetch_buf_valid,
    output reg  [31:0] fetch_buf_pc,
    output reg  [31:0] fetch_buf_inst,
    output reg         fetch_spill_valid,
    output reg  [31:0] fetch_spill_pc,
    output reg  [31:0] fetch_spill_inst
);

wire pipeline_advance = !mem_stall && !mul_pipe_block;
wire decode_interlocked =
    load_use_hazard || control_dependency || fused_load_reg_hazard ||
    fused_load_memory_hazard || control_storeq_drain_hazard ||
    mul_ex_hazard || mul_stage_hazard || mul_prod_hazard;

always @(posedge clk) begin
    if (reset) begin
        fetch_buf_valid <= 1'b0;
        fetch_buf_pc <= 32'b0;
        fetch_buf_inst <= 32'b0;
        fetch_spill_valid <= 1'b0;
        fetch_spill_pc <= 32'b0;
        fetch_spill_inst <= 32'b0;
    end else if (enable) begin
        if (fetch_response_now) begin
        if (fetch_response_can_enqueue && !fetch_buf_take &&
            !fetch_response_take) begin
            if (fetch_buf_valid && !fetch_spill_valid) begin
                fetch_spill_valid <= 1'b1;
                fetch_spill_pc <= fetch_response_pc;
                fetch_spill_inst <= fetch_response_inst;
            end else if (!fetch_buf_valid) begin
                fetch_buf_valid <= 1'b1;
                fetch_buf_pc <= fetch_response_pc;
                fetch_buf_inst <= fetch_response_inst;
                if (icache_queue_second) begin
                    fetch_spill_valid <= 1'b1;
                    fetch_spill_pc <= icache_resp_second_pc;
                    fetch_spill_inst <= icache_resp_second_inst;
                end
            end
        end else if (fetch_response_take && icache_queue_second) begin
            fetch_buf_valid <= 1'b1;
            fetch_buf_pc <= icache_resp_second_pc;
            fetch_buf_inst <= icache_resp_second_inst;
        end
    end

        if (pipeline_advance && !decode_interlocked) begin
        if (mul_buffer_ex_bypass) begin
            if (mul_buffer_spill_lookup_continuation) begin
                fetch_buf_valid <= 1'b1;
                fetch_buf_pc <= fetch_issue_pc;
                fetch_buf_inst <= fetch_issue_inst;
                fetch_spill_valid <= fetch_issue_second_hit;
                if (fetch_issue_second_hit) begin
                    fetch_spill_pc <= fetch_issue_second_pc;
                    fetch_spill_inst <= fetch_issue_second_inst;
                end
            end else if (mul_buffer_lookup_continuation) begin
                fetch_buf_valid <= fetch_issue_second_hit;
                if (fetch_issue_second_hit) begin
                    fetch_buf_pc <= fetch_issue_second_pc;
                    fetch_buf_inst <= fetch_issue_second_inst;
                end
                fetch_spill_valid <= 1'b0;
            end else if (fetch_spill_valid && !fetch_spill_is_control) begin
                if (fetch_response_can_enqueue) begin
                    fetch_buf_valid <= 1'b1;
                    fetch_buf_pc <= fetch_response_pc;
                    fetch_buf_inst <= fetch_response_inst;
                    fetch_spill_valid <= icache_queue_second;
                    if (icache_queue_second) begin
                        fetch_spill_pc <= icache_resp_second_pc;
                        fetch_spill_inst <= icache_resp_second_inst;
                    end
                end else begin
                    fetch_buf_valid <= 1'b0;
                    fetch_spill_valid <= 1'b0;
                end
            end else if (!fetch_spill_valid &&
                         fetch_response_can_enqueue &&
                         !fetch_response_is_control) begin
                fetch_buf_valid <= icache_queue_second;
                if (icache_queue_second) begin
                    fetch_buf_pc <= icache_resp_second_pc;
                    fetch_buf_inst <= icache_resp_second_inst;
                end
                fetch_spill_valid <= 1'b0;
            end else if (fetch_spill_valid) begin
                fetch_buf_valid <= 1'b1;
                fetch_buf_pc <= fetch_spill_pc;
                fetch_buf_inst <= fetch_spill_inst;
                if (fetch_response_can_enqueue) begin
                    fetch_spill_valid <= 1'b1;
                    fetch_spill_pc <= fetch_response_pc;
                    fetch_spill_inst <= fetch_response_inst;
                end else begin
                    fetch_spill_valid <= 1'b0;
                end
            end else if (fetch_response_can_enqueue) begin
                fetch_buf_valid <= 1'b1;
                fetch_buf_pc <= fetch_response_pc;
                fetch_buf_inst <= fetch_response_inst;
                if (icache_queue_second) begin
                    fetch_spill_valid <= 1'b1;
                    fetch_spill_pc <= icache_resp_second_pc;
                    fetch_spill_inst <= icache_resp_second_inst;
                end else begin
                    fetch_spill_valid <= 1'b0;
                end
            end else begin
                fetch_buf_valid <= 1'b0;
                fetch_spill_valid <= 1'b0;
            end
        end else if (fetch_response_delay_bundle) begin
            fetch_buf_valid <= delay_bundle_continuation_second;
            if (delay_bundle_continuation_second) begin
                fetch_buf_pc <= delay_bundle_continuation_second_pc;
                fetch_buf_inst <= delay_bundle_continuation_second_inst;
            end
            fetch_spill_valid <= 1'b0;
        end else if (pair_issue || decode_fused_load_store_issue) begin
            if (pair_lookup_continuation) begin
                fetch_buf_valid <= fetch_issue_second_hit;
                if (fetch_issue_second_hit) begin
                    fetch_buf_pc <= fetch_issue_second_pc;
                    fetch_buf_inst <= fetch_issue_second_inst;
                end
                fetch_spill_valid <= 1'b0;
            end else if (fetch_buf_take) begin
                if (fetch_spill_valid) begin
                    fetch_buf_valid <= 1'b1;
                    fetch_buf_pc <= fetch_spill_pc;
                    fetch_buf_inst <= fetch_spill_inst;
                    if (fetch_response_can_enqueue) begin
                        fetch_spill_valid <= 1'b1;
                        fetch_spill_pc <= fetch_response_pc;
                        fetch_spill_inst <= fetch_response_inst;
                    end else begin
                        fetch_spill_valid <= 1'b0;
                    end
                end else if (fetch_response_can_enqueue) begin
                    fetch_buf_valid <= icache_queue_second;
                    if (icache_queue_second) begin
                        fetch_buf_pc <= icache_resp_second_pc;
                        fetch_buf_inst <= icache_resp_second_inst;
                    end
                    fetch_spill_valid <= 1'b0;
                end else begin
                    fetch_buf_valid <= 1'b0;
                    fetch_spill_valid <= 1'b0;
                end
            end else begin
                fetch_buf_valid <= 1'b0;
                fetch_spill_valid <= 1'b0;
            end
        end else if (fetch_buf_take) begin
            if (redirect_action_now) begin
                fetch_buf_valid <= 1'b0;
                fetch_spill_valid <= 1'b0;
            end else if (fetch_spill_valid) begin
                fetch_buf_valid <= 1'b1;
                fetch_buf_pc <= fetch_spill_pc;
                fetch_buf_inst <= fetch_spill_inst;
                if (fetch_response_can_enqueue) begin
                    fetch_spill_valid <= 1'b1;
                    fetch_spill_pc <= fetch_response_pc;
                    fetch_spill_inst <= fetch_response_inst;
                end else begin
                    fetch_spill_valid <= 1'b0;
                end
            end else if (fetch_response_can_enqueue) begin
                fetch_buf_valid <= 1'b1;
                fetch_buf_pc <= fetch_response_pc;
                fetch_buf_inst <= fetch_response_inst;
                if (icache_queue_second) begin
                    fetch_spill_valid <= 1'b1;
                    fetch_spill_pc <= icache_resp_second_pc;
                    fetch_spill_inst <= icache_resp_second_inst;
                end else begin
                    fetch_spill_valid <= 1'b0;
                end
            end else begin
                fetch_buf_valid <= 1'b0;
                fetch_spill_valid <= 1'b0;
            end
        end else if (fetch_response_take) begin
            if (icache_queue_second) begin
                fetch_buf_valid <= 1'b1;
                fetch_buf_pc <= icache_resp_second_pc;
                fetch_buf_inst <= icache_resp_second_inst;
            end
            if (redirect_action_now) begin
                fetch_buf_valid <= 1'b0;
                fetch_spill_valid <= 1'b0;
            end
        end
    end

        if (control_redirect_valid) begin
            fetch_buf_valid <= 1'b0;
            fetch_spill_valid <= 1'b0;
        end
    end
end

endmodule

module fetch_queue4_txn(
    input  wire        clk,
    input  wire        reset,
    input  wire        flush,
    input  wire [1:0]  pop_count,
    input  wire [1:0]  push_count,
    input  wire [31:0] push0_pc,
    input  wire [31:0] push0_inst,
    input  wire [3:0]  push0_epoch,
    input  wire        push0_pred_taken,
    input  wire        push0_is_control,
    input  wire        push0_is_delay_slot,
    input  wire [31:0] push1_pc,
    input  wire [31:0] push1_inst,
    input  wire [3:0]  push1_epoch,
    input  wire        push1_pred_taken,
    input  wire        push1_is_control,
    input  wire        push1_is_delay_slot,
    output wire [2:0]  count,
    output wire        head0_valid,
    output wire [31:0] head0_pc,
    output wire [31:0] head0_inst,
    output wire [3:0]  head0_epoch,
    output wire        head0_pred_taken,
    output wire        head0_is_control,
    output wire        head0_is_delay_slot,
    output wire        head1_valid,
    output wire [31:0] head1_pc,
    output wire [31:0] head1_inst,
    output wire [3:0]  head1_epoch,
    output wire        head1_pred_taken,
    output wire        head1_is_control,
    output wire        head1_is_delay_slot
);

reg [2:0] count_reg;
reg [70:0] entry0;
reg [70:0] entry1;
reg [70:0] entry2;
reg [70:0] entry3;

wire [70:0] push0_entry = {
    push0_is_delay_slot, push0_is_control, push0_pred_taken,
    push0_epoch, push0_inst, push0_pc
};
wire [70:0] push1_entry = {
    push1_is_delay_slot, push1_is_control, push1_pred_taken,
    push1_epoch, push1_inst, push1_pc
};
wire [2:0] retained_count =
    flush ? 3'd0 : count_reg - {1'b0, pop_count};
wire [2:0] effective_count = retained_count + {1'b0, push_count};

function [70:0] physical_entry;
    input [2:0] index;
    begin
        case (index)
            3'd0: physical_entry = entry0;
            3'd1: physical_entry = entry1;
            3'd2: physical_entry = entry2;
            3'd3: physical_entry = entry3;
            default: physical_entry = 71'b0;
        endcase
    end
endfunction

function [70:0] effective_entry;
    input [2:0] index;
    reg [2:0] retained_index;
    begin
        retained_index = {1'b0, pop_count} + index;
        if (!flush && index < retained_count)
            effective_entry = physical_entry(retained_index);
        else if (push_count != 2'd0 && index == retained_count)
            effective_entry = push0_entry;
        else if (push_count == 2'd2 &&
                 index == retained_count + 3'd1)
            effective_entry = push1_entry;
        else
            effective_entry = 71'b0;
    end
endfunction

wire [70:0] effective_entry0 = effective_entry(3'd0);
wire [70:0] effective_entry1 = effective_entry(3'd1);
wire [70:0] effective_entry2 = effective_entry(3'd2);
wire [70:0] effective_entry3 = effective_entry(3'd3);

assign count = effective_count;
assign head0_valid = effective_count != 3'd0;
assign head0_pc = effective_entry0[31:0];
assign head0_inst = effective_entry0[63:32];
assign head0_epoch = effective_entry0[67:64];
assign head0_pred_taken = effective_entry0[68];
assign head0_is_control = effective_entry0[69];
assign head0_is_delay_slot = effective_entry0[70];
assign head1_valid = effective_count >= 3'd2;
assign head1_pc = effective_entry1[31:0];
assign head1_inst = effective_entry1[63:32];
assign head1_epoch = effective_entry1[67:64];
assign head1_pred_taken = effective_entry1[68];
assign head1_is_control = effective_entry1[69];
assign head1_is_delay_slot = effective_entry1[70];

always @(posedge clk) begin
    if (reset) begin
        count_reg <= 3'd0;
        entry0 <= 71'b0;
        entry1 <= 71'b0;
        entry2 <= 71'b0;
        entry3 <= 71'b0;
    end else begin
        count_reg <= effective_count;
        entry0 <= effective_entry0;
        entry1 <= effective_entry1;
        entry2 <= effective_entry2;
        entry3 <= effective_entry3;
    end

`ifdef SIMULATION
    if (!reset) begin
        if (!flush && {1'b0, pop_count} > count_reg)
            $fatal(1, "fetch_queue4_txn pop underflow");
        if (pop_count > 2'd2)
            $fatal(1, "fetch_queue4_txn accepts at most two pops");
        if (push_count > 2'd2)
            $fatal(1, "fetch_queue4_txn accepts at most two pushes");
        if (!flush &&
            ({1'b0, push_count} >
             3'd4 - count_reg + {1'b0, pop_count}))
            $fatal(1, "fetch_queue4_txn push overflow");
    end
`endif
end

endmodule

module fetch_queue4(
    input  wire        clk,
    input  wire        reset,
    input  wire        flush,
    input  wire [1:0]  pop_count,
    input  wire [1:0]  push_count,
    input  wire [31:0] push0_pc,
    input  wire [31:0] push0_inst,
    input  wire [3:0]  push0_epoch,
    input  wire        push0_pred_taken,
    input  wire        push0_is_control,
    input  wire        push0_is_delay_slot,
    input  wire [31:0] push1_pc,
    input  wire [31:0] push1_inst,
    input  wire [3:0]  push1_epoch,
    input  wire        push1_pred_taken,
    input  wire        push1_is_control,
    input  wire        push1_is_delay_slot,
    output wire [2:0]  count,
    output wire        head0_valid,
    output wire [31:0] head0_pc,
    output wire [31:0] head0_inst,
    output wire [3:0]  head0_epoch,
    output wire        head0_pred_taken,
    output wire        head0_is_control,
    output wire        head0_is_delay_slot,
    output wire        head1_valid,
    output wire [31:0] head1_pc,
    output wire [31:0] head1_inst,
    output wire [3:0]  head1_epoch,
    output wire        head1_pred_taken,
    output wire        head1_is_control,
    output wire        head1_is_delay_slot
);

reg [2:0] count_reg;
reg [1:0] head_index;
reg [1:0] tail_index;
(* ram_style = "distributed" *) reg [70:0] even_bank [0:1];
(* ram_style = "distributed" *) reg [70:0] odd_bank [0:1];
// RAM commit trails the logical FIFO by one edge; matching reads forward here.
reg        even_write_pending;
reg        odd_write_pending;
reg        even_write_address_pending;
reg        odd_write_address_pending;
reg [70:0] even_write_entry_pending;
reg [70:0] odd_write_entry_pending;

wire [70:0] push0_entry = {
    push0_is_delay_slot, push0_is_control, push0_pred_taken,
    push0_epoch, push0_inst, push0_pc
};
wire [70:0] push1_entry = {
    push1_is_delay_slot, push1_is_control, push1_pred_taken,
    push1_epoch, push1_inst, push1_pc
};
wire [2:0] retained_count =
    flush ? 3'd0 : count_reg - {1'b0, pop_count};
wire [2:0] count_next = retained_count + {1'b0, push_count};
wire [1:0] head_index_next =
    flush ? 2'd0 : head_index + pop_count;
wire [1:0] write_tail_index = flush ? 2'd0 : tail_index;
wire [1:0] tail_index_next =
    flush ? push_count : tail_index + push_count;
wire push0_valid = push_count != 2'd0;
wire push1_valid = push_count == 2'd2;
wire even_write_enable =
    push0_valid && (!write_tail_index[0] || push1_valid);
wire odd_write_enable =
    push0_valid && (write_tail_index[0] || push1_valid);
wire even_write_address = write_tail_index[1] ^ write_tail_index[0];
wire odd_write_address = write_tail_index[1];
wire [70:0] even_write_entry =
    write_tail_index[0] ? push1_entry : push0_entry;
wire [70:0] odd_write_entry =
    write_tail_index[0] ? push0_entry : push1_entry;
wire even_read_address = head_index[1] ^ head_index[0];
wire odd_read_address = head_index[1];
wire [70:0] even_read_entry =
    (even_write_pending &&
     even_write_address_pending == even_read_address) ?
        even_write_entry_pending : even_bank[even_read_address];
wire [70:0] odd_read_entry =
    (odd_write_pending &&
     odd_write_address_pending == odd_read_address) ?
        odd_write_entry_pending : odd_bank[odd_read_address];
wire [70:0] head0_entry =
    head_index[0] ? odd_read_entry : even_read_entry;
wire [70:0] head1_entry =
    head_index[0] ? even_read_entry : odd_read_entry;

assign count = count_reg;
assign head0_valid = count_reg != 3'd0;
assign head0_pc = head0_entry[31:0];
assign head0_inst = head0_entry[63:32];
assign head0_epoch = head0_entry[67:64];
assign head0_pred_taken = head0_entry[68];
assign head0_is_control = head0_entry[69];
assign head0_is_delay_slot = head0_entry[70];
assign head1_valid = count_reg >= 3'd2;
assign head1_pc = head1_entry[31:0];
assign head1_inst = head1_entry[63:32];
assign head1_epoch = head1_entry[67:64];
assign head1_pred_taken = head1_entry[68];
assign head1_is_control = head1_entry[69];
assign head1_is_delay_slot = head1_entry[70];

always @(posedge clk) begin
    if (reset) begin
        count_reg <= 3'b0;
        head_index <= 2'b0;
        tail_index <= 2'b0;
        even_write_pending <= 1'b0;
        odd_write_pending <= 1'b0;
    end else begin
        count_reg <= count_next;
        head_index <= head_index_next;
        tail_index <= tail_index_next;
        even_write_pending <= even_write_enable;
        odd_write_pending <= odd_write_enable;
        even_write_address_pending <= even_write_address;
        odd_write_address_pending <= odd_write_address;
        even_write_entry_pending <= even_write_entry;
        odd_write_entry_pending <= odd_write_entry;
        if (even_write_pending)
            even_bank[even_write_address_pending] <= even_write_entry_pending;
        if (odd_write_pending)
            odd_bank[odd_write_address_pending] <= odd_write_entry_pending;
    end

`ifdef SIMULATION
    if (!reset) begin
        if (!flush && {1'b0, pop_count} > count_reg)
            $fatal(1, "fetch_queue4 pop underflow");
        if (pop_count > 2'd2)
            $fatal(1, "fetch_queue4 accepts at most two pops");
        if (push_count > 2'd2)
            $fatal(1, "fetch_queue4 accepts at most two pushes");
        if (!flush &&
            ({1'b0, push_count} > 3'd4 - count_reg + {1'b0, pop_count}))
            $fatal(1, "fetch_queue4 push overflow");
    end
`endif
end

endmodule

module mul_pipeline(
    input  wire               clk,
    input  wire               reset,
    input  wire               stall,
    input  wire               issue_valid,
    input  wire [31:0]        issue_pc,
    input  wire [4:0]         issue_wb_addr,
    input  wire signed [31:0] issue_a,
    input  wire signed [31:0] issue_b,
    input  wire               wb_port_available,
    input  wire               wb_supersede,
    output wire               stage_valid,
    output wire [4:0]         stage_wb_addr,
    output wire [31:0]        stage_data,
    output wire               prod_valid,
    output wire [4:0]         prod_wb_addr,
    output wire [31:0]        prod_data,
    input  wire               prod_supersede,
    output wire               wb_valid,
    output wire [31:0]        wb_pc,
    output wire [4:0]         wb_addr,
    output wire [31:0]        wb_data,
    output wire               wb_write,
    output wire               pipe_block,
    output wire               issue_accept
);

reg stage_valid_reg = 1'b0;
reg [31:0] stage_pc_reg = 32'b0;
reg [4:0] stage_wb_addr_reg = 5'b0;
(* use_dsp = "yes" *) reg [31:0] stage_prod_ll_reg = 32'b0;
(* use_dsp = "yes" *) reg [31:0] stage_prod_hl_reg = 32'b0;
(* use_dsp = "yes" *) reg [31:0] stage_prod_lh_reg = 32'b0;
reg prod_valid_reg = 1'b0;
reg [31:0] prod_pc_reg = 32'b0;
reg [4:0] prod_wb_addr_reg = 5'b0;
reg [31:0] prod_data_reg = 32'b0;
reg wb_valid_reg = 1'b0;
reg [31:0] wb_pc_reg = 32'b0;
reg [4:0] wb_addr_reg = 5'b0;
reg [31:0] wb_data_reg = 32'b0;

wire [16:0] stage_product_high =
    {1'b0, stage_prod_ll_reg[31:16]} +
    {1'b0, stage_prod_hl_reg[15:0]} +
    {1'b0, stage_prod_lh_reg[15:0]};
wire [31:0] stage_product =
    {stage_product_high[15:0], stage_prod_ll_reg[15:0]};
wire [31:0] prod_result = prod_data_reg;

assign stage_valid = stage_valid_reg;
assign stage_wb_addr = stage_wb_addr_reg;
assign stage_data = stage_product;
assign prod_valid = prod_valid_reg;
assign prod_wb_addr = prod_wb_addr_reg;
assign prod_data = prod_result;
assign wb_valid = wb_valid_reg;
assign wb_pc = wb_pc_reg;
assign wb_addr = wb_addr_reg;
assign wb_data = wb_data_reg;
assign wb_write = wb_valid_reg && wb_addr_reg != 5'b0 && wb_port_available;

wire wb_slot_free = !wb_valid_reg || wb_write;
wire prod_can_advance = !prod_valid_reg || wb_slot_free;
assign pipe_block = (stage_valid_reg || issue_valid) && !prod_can_advance;
wire advance = !stall && !pipe_block;
assign issue_accept = advance && issue_valid;

always @(posedge clk) begin
    if (reset) begin
        stage_valid_reg <= 1'b0;
        stage_pc_reg <= 32'b0;
        stage_wb_addr_reg <= 5'b0;
        stage_prod_ll_reg <= 32'b0;
        stage_prod_hl_reg <= 32'b0;
        stage_prod_lh_reg <= 32'b0;
        prod_valid_reg <= 1'b0;
        prod_pc_reg <= 32'b0;
        prod_wb_addr_reg <= 5'b0;
        prod_data_reg <= 32'b0;
        wb_valid_reg <= 1'b0;
        wb_pc_reg <= 32'b0;
        wb_addr_reg <= 5'b0;
        wb_data_reg <= 32'b0;
    end else begin
        if (wb_write || wb_supersede) begin
            wb_valid_reg <= 1'b0;
        end
        if (prod_supersede) begin
            prod_valid_reg <= 1'b0;
        end

        if (advance) begin
            if (wb_slot_free) begin
                wb_valid_reg <= prod_valid_reg && !prod_supersede;
                wb_pc_reg <= prod_pc_reg;
                wb_addr_reg <= prod_wb_addr_reg;
                wb_data_reg <= prod_result;
            end

            if (prod_can_advance) begin
                prod_valid_reg <= stage_valid_reg;
                prod_pc_reg <= stage_pc_reg;
                prod_wb_addr_reg <= stage_wb_addr_reg;
                prod_data_reg <= stage_product;
                stage_valid_reg <= issue_valid;
                stage_pc_reg <= issue_pc;
                stage_wb_addr_reg <= issue_wb_addr;
                stage_prod_ll_reg <= issue_a[15:0] * issue_b[15:0];
                stage_prod_hl_reg <= issue_a[31:16] * issue_b[15:0];
                stage_prod_lh_reg <= issue_a[15:0] * issue_b[31:16];
            end
        end
    end
end

endmodule

module dcache_meta_block_ram #(
    parameter integer ADDR_WIDTH = 13,
    parameter integer DATA_WIDTH = 4
)(
    input  wire                  clk,
    input  wire                  read_en,
    input  wire [ADDR_WIDTH-1:0] read_addr,
    output reg  [DATA_WIDTH-1:0] read_data,
    input  wire                  write_en,
    input  wire [ADDR_WIDTH-1:0] write_addr,
    input  wire [DATA_WIDTH-1:0] write_data
);

(* ram_style = "block" *) reg [DATA_WIDTH-1:0] mem [0:(1 << ADDR_WIDTH)-1];

always @(posedge clk) begin
    if (read_en) begin
        read_data <= mem[read_addr];
    end
    if (write_en) begin
        mem[write_addr] <= write_data;
    end
end

endmodule

module dcache_meta_distributed_ram #(
    parameter integer ADDR_WIDTH = 13,
    parameter integer DATA_WIDTH = 4
)(
    input  wire                  clk,
    input  wire [ADDR_WIDTH-1:0] read_addr,
    output wire [DATA_WIDTH-1:0] read_data,
    input  wire                  write_en,
    input  wire [ADDR_WIDTH-1:0] write_addr,
    input  wire [DATA_WIDTH-1:0] write_data
);

(* ram_style = "distributed" *) reg [DATA_WIDTH-1:0] mem [0:(1 << ADDR_WIDTH)-1];

assign read_data = mem[read_addr];

always @(posedge clk) begin
    if (write_en) begin
        mem[write_addr] <= write_data;
    end
end

endmodule

module dcache_data_ram #(
    parameter integer ADDR_WIDTH = 13,
    parameter integer DATA_WIDTH = 32
)(
    input  wire                  clk,
    input  wire                  read_en,
    input  wire [ADDR_WIDTH-1:0] read_addr,
    output reg  [DATA_WIDTH-1:0] read_data,
    input  wire                  write_en,
    input  wire [ADDR_WIDTH-1:0] write_addr,
    input  wire [DATA_WIDTH-1:0] write_data
);

(* ram_style = "block" *) reg [DATA_WIDTH-1:0] mem [0:(1 << ADDR_WIDTH)-1];

always @(posedge clk) begin
    if (read_en) begin
        read_data <= mem[read_addr];
    end
    if (write_en) begin
        mem[write_addr] <= write_data;
    end
end

endmodule

`default_nettype wire
