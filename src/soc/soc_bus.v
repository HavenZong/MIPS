`default_nettype none

module soc_bus #(
    parameter CLK_FREQ = 50000000,
    parameter UART_BAUD = 9600,
    parameter UART_DATA_ADDR = 32'hbfd0_03f8,
    parameter UART_STATUS_ADDR = 32'hbfd0_03fc
)(
    input  wire        clk,
    input  wire        reset,

    input  wire        cpu_valid,
    input  wire        cpu_write,
    input  wire [1:0]  cpu_size,
    input  wire [31:0] cpu_addr,
    input  wire [31:0] cpu_wdata,
    output reg  [31:0] cpu_rdata = 32'b0,
    output reg         cpu_ready = 1'b0,

    inout  wire [31:0] base_ram_data,
    output reg  [19:0] base_ram_addr = 20'b0,
    output reg  [3:0]  base_ram_be_n = 4'hf,
    output reg         base_ram_ce_n = 1'b1,
    output reg         base_ram_oe_n = 1'b1,
    output reg         base_ram_we_n = 1'b1,

    inout  wire [31:0] ext_ram_data,
    output reg  [19:0] ext_ram_addr = 20'b0,
    output reg  [3:0]  ext_ram_be_n = 4'hf,
    output reg         ext_ram_ce_n = 1'b1,
    output reg         ext_ram_oe_n = 1'b1,
    output reg         ext_ram_we_n = 1'b1,

    output wire        txd,
    input  wire        rxd
);

localparam SIZE_BYTE = 2'b00;
localparam B_IDLE        = 3'd0;
localparam B_SRAM_WAIT   = 3'd1;
localparam B_RESP        = 3'd2;
localparam B_UART_TXWAIT = 3'd3;
localparam B_UART_START  = 3'd4;
localparam B_UART_DUMMY  = 3'd5;
localparam UART_RX_FIFO_DEPTH = 1024;
localparam [19:0] UART_DUMMY_BASE = 20'hf8000; // ExtRAM byte offset 0x003e0000.
localparam [2:0] SRAM_WAIT_CYCLES = 3'd0;
localparam [2:0] EXT_RAM_READ_WAIT_CYCLES = 3'd1;
localparam [2:0] UART_DUMMY_WAIT_CYCLES = 3'd2;

reg [2:0] state = B_IDLE;
reg [2:0] wait_count = 3'b0;
reg active_ext = 1'b0;
reg active_write = 1'b0;

reg base_drive = 1'b0;
reg ext_drive = 1'b0;
reg [31:0] base_dout = 32'b0;
reg [31:0] ext_dout = 32'b0;

assign base_ram_data = base_drive ? base_dout : 32'bz;
assign ext_ram_data = ext_drive ? ext_dout : 32'bz;

wire uart_rx_ready;
wire uart_rx_clear;
wire [7:0] uart_rx_data;
reg [7:0] uart_rx_fifo [0:UART_RX_FIFO_DEPTH-1];
reg [9:0] uart_rx_head = 10'b0;
reg [9:0] uart_rx_tail = 10'b0;
reg [10:0] uart_rx_count = 11'b0;

reg [7:0] uart_tx_data = 8'b0;
reg uart_tx_start = 1'b0;
wire uart_tx_busy;
reg [7:0] uart_dummy_count = 8'b0;

async_receiver #(
    .ClkFrequency(CLK_FREQ),
    .Baud(UART_BAUD)
) uart_rx (
    .clk(clk),
    .reset(reset),
    .RxD(rxd),
    .RxD_data_ready(uart_rx_ready),
    .RxD_clear(uart_rx_clear),
    .RxD_data(uart_rx_data)
);

async_transmitter #(
    .ClkFrequency(CLK_FREQ),
    .Baud(UART_BAUD)
) uart_tx (
    .clk(clk),
    .reset(reset),
    .TxD(txd),
    .TxD_busy(uart_tx_busy),
    .TxD_start(uart_tx_start),
    .TxD_data(uart_tx_data)
);

assign uart_rx_clear = uart_rx_ready;

wire is_uart_data = (cpu_addr == UART_DATA_ADDR);
wire is_uart_status = (cpu_addr == UART_STATUS_ADDR);
wire is_uart = is_uart_data || is_uart_status;
wire uart_rx_fifo_empty = (uart_rx_count == 11'd0);
wire uart_rx_fifo_full = (uart_rx_count == 11'd1024);
wire [7:0] uart_status_value = {6'b0, !uart_rx_fifo_empty, !uart_tx_busy};
wire uart_rx_pop = (state == B_IDLE) && cpu_valid && !cpu_write && is_uart_data && !uart_rx_fifo_empty;
wire uart_rx_push = uart_rx_ready && (!uart_rx_fifo_full || uart_rx_pop);

wire [22:0] sram_addr = cpu_addr[22:0];
wire select_ext = sram_addr[22];
wire [19:0] ram_word_addr = sram_addr[21:2];

reg [3:0] byte_enable_n;
reg [31:0] write_data_shifted;

always @(*) begin
    byte_enable_n = 4'b0000;
    write_data_shifted = cpu_wdata;
    if (cpu_size == SIZE_BYTE) begin
        byte_enable_n = ~(4'b0001 << sram_addr[1:0]);
        write_data_shifted = {4{cpu_wdata[7:0]}} << (sram_addr[1:0] * 8);
    end
end

always @(posedge clk) begin
    if (reset) begin
        state <= B_IDLE;
        wait_count <= 3'b0;
        cpu_rdata <= 32'b0;
        cpu_ready <= 1'b0;
        base_ram_addr <= 20'b0;
        base_ram_be_n <= 4'hf;
        base_ram_ce_n <= 1'b1;
        base_ram_oe_n <= 1'b1;
        base_ram_we_n <= 1'b1;
        ext_ram_addr <= 20'b0;
        ext_ram_be_n <= 4'hf;
        ext_ram_ce_n <= 1'b1;
        ext_ram_oe_n <= 1'b1;
        ext_ram_we_n <= 1'b1;
        active_ext <= 1'b0;
        active_write <= 1'b0;
        base_drive <= 1'b0;
        ext_drive <= 1'b0;
        base_dout <= 32'b0;
        ext_dout <= 32'b0;
        uart_rx_head <= 10'b0;
        uart_rx_tail <= 10'b0;
        uart_rx_count <= 11'b0;
        uart_tx_data <= 8'b0;
        uart_tx_start <= 1'b0;
        uart_dummy_count <= 8'b0;
    end else begin
        cpu_ready <= 1'b0;
        uart_tx_start <= 1'b0;

        if (uart_rx_push) begin
            uart_rx_fifo[uart_rx_tail] <= uart_rx_data;
            uart_rx_tail <= uart_rx_tail + 10'd1;
        end
        if (uart_rx_pop) begin
            uart_rx_head <= uart_rx_head + 10'd1;
        end
        case ({uart_rx_push, uart_rx_pop})
            2'b10: uart_rx_count <= uart_rx_count + 11'd1;
            2'b01: uart_rx_count <= uart_rx_count - 11'd1;
            default: uart_rx_count <= uart_rx_count;
        endcase

        case (state)
            B_IDLE: begin
                base_ram_ce_n <= 1'b1;
                base_ram_oe_n <= 1'b1;
                base_ram_we_n <= 1'b1;
                base_ram_be_n <= 4'hf;
                ext_ram_ce_n <= 1'b1;
                ext_ram_oe_n <= 1'b1;
                ext_ram_we_n <= 1'b1;
                ext_ram_be_n <= 4'hf;
                base_drive <= 1'b0;
                ext_drive <= 1'b0;

                if (cpu_valid) begin
                    if (is_uart) begin
                        if (cpu_write && is_uart_data) begin
                            if (uart_tx_busy) begin
                                state <= B_UART_TXWAIT;
                            end else begin
                                uart_tx_data <= cpu_wdata[7:0];
                                state <= B_UART_START;
                            end
                        end else begin
                            if (is_uart_data) begin
                                cpu_rdata <= {24'b0, uart_rx_fifo_empty ? 8'b0 : uart_rx_fifo[uart_rx_head]};
                                ext_dout <= {8'h55, uart_dummy_count, 8'h52, uart_rx_fifo_empty ? 8'b0 : uart_rx_fifo[uart_rx_head]};
                            end else begin
                                cpu_rdata <= {24'b0, uart_status_value};
                                ext_dout <= {8'h55, uart_dummy_count, 8'h53, uart_status_value};
                            end
                            ext_ram_addr <= UART_DUMMY_BASE + {12'b0, uart_dummy_count};
                            ext_ram_be_n <= 4'b0000;
                            ext_ram_ce_n <= 1'b0;
                            ext_ram_oe_n <= 1'b1;
                            ext_ram_we_n <= 1'b0;
                            ext_drive <= 1'b1;
                            wait_count <= UART_DUMMY_WAIT_CYCLES;
                            uart_dummy_count <= uart_dummy_count + 8'd1;
                            state <= B_UART_DUMMY;
                        end
                    end else begin
                        active_ext <= select_ext;
                        active_write <= cpu_write;
                        wait_count <= (select_ext && !cpu_write) ?
                                      EXT_RAM_READ_WAIT_CYCLES : SRAM_WAIT_CYCLES;

                        if (select_ext) begin
                            ext_ram_addr <= ram_word_addr;
                            ext_ram_be_n <= cpu_write ? byte_enable_n : 4'b0000;
                            ext_ram_ce_n <= 1'b0;
                            ext_ram_oe_n <= cpu_write ? 1'b1 : 1'b0;
                            ext_ram_we_n <= cpu_write ? 1'b0 : 1'b1;
                            ext_dout <= write_data_shifted;
                            ext_drive <= cpu_write;
                        end else begin
                            base_ram_addr <= ram_word_addr;
                            base_ram_be_n <= cpu_write ? byte_enable_n : 4'b0000;
                            base_ram_ce_n <= 1'b0;
                            base_ram_oe_n <= cpu_write ? 1'b1 : 1'b0;
                            base_ram_we_n <= cpu_write ? 1'b0 : 1'b1;
                            base_dout <= write_data_shifted;
                            base_drive <= cpu_write;
                        end
                        state <= B_SRAM_WAIT;
                    end
                end
            end
            B_SRAM_WAIT: begin
                if (wait_count != 3'b0) begin
                    wait_count <= wait_count - 3'b1;
                end else begin
                    if (!active_write) begin
                        cpu_rdata <= active_ext ? ext_ram_data : base_ram_data;
                    end
                    if (active_ext) begin
                        ext_ram_ce_n <= 1'b1;
                        ext_ram_oe_n <= 1'b1;
                        ext_ram_we_n <= 1'b1;
                    end else begin
                        base_ram_ce_n <= 1'b1;
                        base_ram_oe_n <= 1'b1;
                        base_ram_we_n <= 1'b1;
                    end
                    cpu_ready <= 1'b1;
                    state <= B_RESP;
                end
            end
            B_UART_TXWAIT: begin
                if (!uart_tx_busy) begin
                    uart_tx_data <= cpu_wdata[7:0];
                    state <= B_UART_START;
                end
            end
            B_UART_START: begin
                if (!uart_tx_busy) begin
                    uart_tx_start <= 1'b1;
                    ext_ram_addr <= UART_DUMMY_BASE + {12'b0, uart_dummy_count};
                    ext_ram_be_n <= 4'b0000;
                    ext_ram_ce_n <= 1'b0;
                    ext_ram_oe_n <= 1'b1;
                    ext_ram_we_n <= 1'b0;
                    ext_dout <= {8'h55, uart_dummy_count, 8'h57, uart_tx_data};
                    ext_drive <= 1'b1;
                    wait_count <= UART_DUMMY_WAIT_CYCLES;
                    uart_dummy_count <= uart_dummy_count + 8'd1;
                    state <= B_UART_DUMMY;
                end
            end
            B_UART_DUMMY: begin
                if (wait_count != 3'b0) begin
                    wait_count <= wait_count - 3'b1;
                end else begin
                    ext_ram_ce_n <= 1'b1;
                    ext_ram_we_n <= 1'b1;
                    ext_ram_be_n <= 4'hf;
                    ext_drive <= 1'b0;
                    cpu_ready <= 1'b1;
                    state <= B_RESP;
                end
            end
            B_RESP: begin
                base_drive <= 1'b0;
                ext_drive <= 1'b0;
                state <= B_IDLE;
            end
            default: begin
                state <= B_IDLE;
            end
        endcase
    end
end

endmodule

module soc_dual_bus #(
    parameter CLK_FREQ = 50000000,
    parameter UART_BAUD = 9600,
    parameter UART_DATA_ADDR = 32'hbfd0_03f8,
    parameter UART_STATUS_ADDR = 32'hbfd0_03fc,
    parameter [2:0] BASE_READ_WAIT_CYCLES = 3'd1,
    parameter [2:0] BASE_WRITE_WAIT_CYCLES = 3'd1,
    parameter [2:0] EXT_READ_WAIT_CYCLES = 3'd1,
    parameter [2:0] EXT_WRITE_WAIT_CYCLES = 3'd1
)(
    input  wire        clk,
    input  wire        reset,

    input  wire        if_valid,
    input  wire [31:0] if_addr,
    output wire [31:0] if_rdata,
    output wire        if_ready,

    input  wire        data_valid,
    input  wire        data_write,
    input  wire [1:0]  data_size,
    input  wire [31:0] data_addr,
    input  wire [31:0] data_wdata,
    output reg  [31:0] data_rdata = 32'b0,
    output reg         data_ready = 1'b0,

    input  wire        store_valid,
    input  wire [1:0]  store_size,
    input  wire [31:0] store_addr,
    input  wire [31:0] store_wdata,
    output wire        store_accept,
    output wire        store_busy,
    output wire        store_ready,

    inout  wire [31:0] base_ram_data,
    output wire [19:0] base_ram_addr,
    output wire [3:0]  base_ram_be_n,
    output wire        base_ram_ce_n,
    output wire        base_ram_oe_n,
    output wire        base_ram_we_n,

    inout  wire [31:0] ext_ram_data,
    output wire [19:0] ext_ram_addr,
    output wire [3:0]  ext_ram_be_n,
    output wire        ext_ram_ce_n,
    output wire        ext_ram_oe_n,
    output wire        ext_ram_we_n,

    output wire        txd,
    input  wire        rxd
);

localparam U_IDLE   = 3'd0;
localparam U_TXWAIT = 3'd1;
localparam U_START  = 3'd2;
localparam U_DUMMY  = 3'd3;
localparam U_RESP   = 3'd4;
localparam UART_RX_FIFO_DEPTH = 1024;
localparam [19:0] UART_DUMMY_BASE = 20'hf8000;

wire [22:0] if_sram_addr = if_addr[22:0];
wire if_select_ext = if_sram_addr[22];
wire [19:0] if_word_addr = if_sram_addr[21:2];

wire [22:0] data_sram_addr = data_addr[22:0];
wire data_select_ext = data_sram_addr[22];
wire [19:0] data_word_addr = data_sram_addr[21:2];
wire [22:0] store_sram_addr = store_addr[22:0];
wire store_select_ext = store_sram_addr[22];
wire [19:0] store_word_addr = store_sram_addr[21:2];
wire is_uart_data = data_addr == UART_DATA_ADDR;
wire is_uart_status = data_addr == UART_STATUS_ADDR;
wire is_uart = is_uart_data || is_uart_status;

wire [31:0] base_if_rdata;
wire base_if_ready;
wire [31:0] base_data_rdata;
wire base_data_ready;
wire [31:0] ext_if_rdata;
wire ext_if_ready;
wire [31:0] ext_data_rdata;
wire ext_data_ready;
wire base_store_accept;
wire base_store_busy;
wire base_store_ready;
wire ext_store_accept;
wire ext_store_busy;
wire ext_store_ready;

reg ext_aux_valid = 1'b0;
reg [19:0] ext_aux_addr = 20'b0;
reg [31:0] ext_aux_wdata = 32'b0;
wire ext_aux_ready;

soc_sram_bank #(
    .READ_WAIT_CYCLES(BASE_READ_WAIT_CYCLES),
    .WRITE_WAIT_CYCLES(BASE_WRITE_WAIT_CYCLES)
) base_bank (
    .clk(clk),
    .reset(reset),
    .if_valid(if_valid && !if_select_ext),
    .if_addr(if_word_addr),
    .if_rdata(base_if_rdata),
    .if_ready(base_if_ready),
    .data_valid(data_valid && !is_uart && !data_select_ext),
    .data_write(data_write),
    .data_size(data_size),
    .data_byte_offset(data_sram_addr[1:0]),
    .data_addr(data_word_addr),
    .data_wdata(data_wdata),
    .data_rdata(base_data_rdata),
    .data_ready(base_data_ready),
    .store_valid(store_valid && !store_select_ext),
    .store_size(store_size),
    .store_byte_offset(store_sram_addr[1:0]),
    .store_addr(store_word_addr),
    .store_wdata(store_wdata),
    .store_accept(base_store_accept),
    .store_busy(base_store_busy),
    .store_ready(base_store_ready),
    .aux_valid(1'b0),
    .aux_addr(20'b0),
    .aux_wdata(32'b0),
    .aux_wait_cycles(3'b0),
    .aux_ready(),
    .ram_data(base_ram_data),
    .ram_addr(base_ram_addr),
    .ram_be_n(base_ram_be_n),
    .ram_ce_n(base_ram_ce_n),
    .ram_oe_n(base_ram_oe_n),
    .ram_we_n(base_ram_we_n)
);

soc_sram_bank #(
    .READ_WAIT_CYCLES(EXT_READ_WAIT_CYCLES),
    .WRITE_WAIT_CYCLES(EXT_WRITE_WAIT_CYCLES)
) ext_bank (
    .clk(clk),
    .reset(reset),
    .if_valid(if_valid && if_select_ext),
    .if_addr(if_word_addr),
    .if_rdata(ext_if_rdata),
    .if_ready(ext_if_ready),
    .data_valid(data_valid && !is_uart && data_select_ext),
    .data_write(data_write),
    .data_size(data_size),
    .data_byte_offset(data_sram_addr[1:0]),
    .data_addr(data_word_addr),
    .data_wdata(data_wdata),
    .data_rdata(ext_data_rdata),
    .data_ready(ext_data_ready),
    .store_valid(store_valid && store_select_ext),
    .store_size(store_size),
    .store_byte_offset(store_sram_addr[1:0]),
    .store_addr(store_word_addr),
    .store_wdata(store_wdata),
    .store_accept(ext_store_accept),
    .store_busy(ext_store_busy),
    .store_ready(ext_store_ready),
    .aux_valid(ext_aux_valid),
    .aux_addr(ext_aux_addr),
    .aux_wdata(ext_aux_wdata),
    .aux_wait_cycles(3'd2),
    .aux_ready(ext_aux_ready),
    .ram_data(ext_ram_data),
    .ram_addr(ext_ram_addr),
    .ram_be_n(ext_ram_be_n),
    .ram_ce_n(ext_ram_ce_n),
    .ram_oe_n(ext_ram_oe_n),
    .ram_we_n(ext_ram_we_n)
);

assign if_ready = base_if_ready || ext_if_ready;
assign if_rdata = base_if_ready ? base_if_rdata : ext_if_rdata;
assign store_accept = base_store_accept || ext_store_accept;
assign store_busy = base_store_busy || ext_store_busy;
assign store_ready = base_store_ready || ext_store_ready;

wire uart_rx_ready;
wire uart_rx_clear;
wire [7:0] uart_rx_data;
reg [7:0] uart_rx_fifo [0:UART_RX_FIFO_DEPTH-1];
reg [9:0] uart_rx_head = 10'b0;
reg [9:0] uart_rx_tail = 10'b0;
reg [10:0] uart_rx_count = 11'b0;
wire uart_rx_fifo_empty = uart_rx_count == 11'd0;
wire uart_rx_fifo_full = uart_rx_count == 11'd1024;

reg [7:0] uart_tx_data = 8'b0;
reg uart_tx_start = 1'b0;
wire uart_tx_busy;
reg [7:0] uart_dummy_count = 8'b0;
reg [2:0] uart_state = U_IDLE;
reg [31:0] uart_rdata = 32'b0;

wire uart_rx_pop = uart_state == U_IDLE && data_valid && !data_write &&
                   is_uart_data && !uart_rx_fifo_empty;
wire uart_rx_push = uart_rx_ready && (!uart_rx_fifo_full || uart_rx_pop);
wire [7:0] uart_status_value = {6'b0, !uart_rx_fifo_empty, !uart_tx_busy};

async_receiver #(
    .ClkFrequency(CLK_FREQ),
    .Baud(UART_BAUD)
) uart_rx (
    .clk(clk),
    .reset(reset),
    .RxD(rxd),
    .RxD_data_ready(uart_rx_ready),
    .RxD_clear(uart_rx_clear),
    .RxD_data(uart_rx_data)
);

async_transmitter #(
    .ClkFrequency(CLK_FREQ),
    .Baud(UART_BAUD)
) uart_tx (
    .clk(clk),
    .reset(reset),
    .TxD(txd),
    .TxD_busy(uart_tx_busy),
    .TxD_start(uart_tx_start),
    .TxD_data(uart_tx_data)
);

assign uart_rx_clear = uart_rx_ready;

wire uart_data_ready = uart_state == U_DUMMY && ext_aux_ready;

always @(*) begin
    data_ready = uart_data_ready || base_data_ready || ext_data_ready;
    data_rdata = 32'b0;
    if (uart_data_ready) begin
        data_rdata = uart_rdata;
    end else if (base_data_ready) begin
        data_rdata = base_data_rdata;
    end else if (ext_data_ready) begin
        data_rdata = ext_data_rdata;
    end
end

always @(posedge clk) begin
    if (reset) begin
        uart_rx_head <= 10'b0;
        uart_rx_tail <= 10'b0;
        uart_rx_count <= 11'b0;
        uart_tx_data <= 8'b0;
        uart_tx_start <= 1'b0;
        uart_dummy_count <= 8'b0;
        uart_state <= U_IDLE;
        uart_rdata <= 32'b0;
        ext_aux_valid <= 1'b0;
        ext_aux_addr <= 20'b0;
        ext_aux_wdata <= 32'b0;
    end else begin
        uart_tx_start <= 1'b0;

        if (uart_rx_push) begin
            uart_rx_fifo[uart_rx_tail] <= uart_rx_data;
            uart_rx_tail <= uart_rx_tail + 10'd1;
        end
        if (uart_rx_pop) begin
            uart_rx_head <= uart_rx_head + 10'd1;
        end
        case ({uart_rx_push, uart_rx_pop})
            2'b10: uart_rx_count <= uart_rx_count + 11'd1;
            2'b01: uart_rx_count <= uart_rx_count - 11'd1;
            default: uart_rx_count <= uart_rx_count;
        endcase

        case (uart_state)
            U_IDLE: begin
                ext_aux_valid <= 1'b0;
                if (data_valid && is_uart) begin
                    if (data_write && is_uart_data) begin
                        if (uart_tx_busy) begin
                            uart_state <= U_TXWAIT;
                        end else begin
                            uart_tx_data <= data_wdata[7:0];
                            uart_state <= U_START;
                        end
                    end else begin
                        if (is_uart_data) begin
                            uart_rdata <= {24'b0, uart_rx_fifo_empty ? 8'b0 : uart_rx_fifo[uart_rx_head]};
                            ext_aux_wdata <= {8'h55, uart_dummy_count, 8'h52,
                                              uart_rx_fifo_empty ? 8'b0 : uart_rx_fifo[uart_rx_head]};
                        end else begin
                            uart_rdata <= {24'b0, uart_status_value};
                            ext_aux_wdata <= {8'h55, uart_dummy_count, 8'h53, uart_status_value};
                        end
                        ext_aux_addr <= UART_DUMMY_BASE + {12'b0, uart_dummy_count};
                        ext_aux_valid <= 1'b1;
                        uart_dummy_count <= uart_dummy_count + 8'd1;
                        uart_state <= U_DUMMY;
                    end
                end
            end
            U_TXWAIT: begin
                if (!uart_tx_busy) begin
                    uart_tx_data <= data_wdata[7:0];
                    uart_state <= U_START;
                end
            end
            U_START: begin
                if (!uart_tx_busy) begin
                    uart_tx_start <= 1'b1;
                    ext_aux_addr <= UART_DUMMY_BASE + {12'b0, uart_dummy_count};
                    ext_aux_wdata <= {8'h55, uart_dummy_count, 8'h57, uart_tx_data};
                    ext_aux_valid <= 1'b1;
                    uart_dummy_count <= uart_dummy_count + 8'd1;
                    uart_state <= U_DUMMY;
                end
            end
            U_DUMMY: begin
                if (ext_aux_ready) begin
                    ext_aux_valid <= 1'b0;
                    uart_state <= U_RESP;
                end
            end
            U_RESP: begin
                uart_state <= U_IDLE;
            end
            default: begin
                uart_state <= U_IDLE;
            end
        endcase
    end
end

endmodule

module soc_sram_bank #(
    parameter [2:0] READ_WAIT_CYCLES = 3'd0,
    parameter [2:0] WRITE_WAIT_CYCLES = 3'd0
)(
    input  wire        clk,
    input  wire        reset,

    input  wire        if_valid,
    input  wire [19:0] if_addr,
    output wire [31:0] if_rdata,
    output wire        if_ready,

    input  wire        data_valid,
    input  wire        data_write,
    input  wire [1:0]  data_size,
    input  wire [1:0]  data_byte_offset,
    input  wire [19:0] data_addr,
    input  wire [31:0] data_wdata,
    output wire [31:0] data_rdata,
    output wire        data_ready,

    input  wire        store_valid,
    input  wire [1:0]  store_size,
    input  wire [1:0]  store_byte_offset,
    input  wire [19:0] store_addr,
    input  wire [31:0] store_wdata,
    output wire        store_accept,
    output wire        store_busy,
    output wire        store_ready,

    input  wire        aux_valid,
    input  wire [19:0] aux_addr,
    input  wire [31:0] aux_wdata,
    input  wire [2:0]  aux_wait_cycles,
    output wire        aux_ready,

    inout  wire [31:0] ram_data,
    (* IOB = "TRUE" *) output reg [19:0] ram_addr = 20'b0,
    (* IOB = "TRUE" *) output reg [3:0]  ram_be_n = 4'hf,
    (* IOB = "TRUE" *) output reg        ram_ce_n = 1'b1,
    (* IOB = "TRUE" *) output reg        ram_oe_n = 1'b1,
    (* IOB = "TRUE" *) output reg        ram_we_n = 1'b1
);

localparam SIZE_BYTE = 2'b00;
localparam BANK_IDLE = 2'd0;
localparam BANK_WAIT = 2'd1;
localparam OWNER_IF = 2'd0;
localparam OWNER_DATA = 2'd1;
localparam OWNER_AUX = 2'd2;
localparam OWNER_STORE = 2'd3;

reg [1:0] state = BANK_IDLE;
reg [1:0] owner = OWNER_IF;
reg [2:0] wait_count = 3'b0;
(* IOB = "TRUE" *) reg drive = 1'b0;
(* IOB = "TRUE" *) reg [31:0] ram_dout = 32'b0;
(* IOB = "TRUE" *) reg [31:0] ram_din;

assign ram_data = drive ? ram_dout : 32'bz;
assign if_rdata = ram_din;
assign data_rdata = ram_din;
wire response_valid = state == BANK_WAIT && wait_count == 3'b0;
assign if_ready = response_valid && owner == OWNER_IF;
assign data_ready = response_valid && owner == OWNER_DATA;
assign aux_ready = response_valid && owner == OWNER_AUX;
assign store_accept = state == BANK_IDLE && !aux_valid && !data_valid && store_valid;
assign store_busy = state != BANK_IDLE && owner == OWNER_STORE;
assign store_ready = response_valid && owner == OWNER_STORE;

always @(posedge clk) begin
    ram_din <= ram_data;
end

always @(posedge clk) begin
    if (reset) begin
        state <= BANK_IDLE;
        owner <= OWNER_IF;
        wait_count <= 3'b0;
        drive <= 1'b0;
        ram_dout <= 32'b0;
        ram_addr <= 20'b0;
        ram_be_n <= 4'hf;
        ram_ce_n <= 1'b1;
        ram_oe_n <= 1'b1;
        ram_we_n <= 1'b1;
    end else begin
        case (state)
            BANK_IDLE: begin
                drive <= 1'b0;
                ram_be_n <= 4'hf;
                ram_ce_n <= 1'b1;
                ram_oe_n <= 1'b1;
                ram_we_n <= 1'b1;

                if (aux_valid) begin
                    owner <= OWNER_AUX;
                    wait_count <= aux_wait_cycles;
                    ram_addr <= aux_addr;
                    ram_be_n <= 4'b0000;
                    ram_ce_n <= 1'b0;
                    ram_oe_n <= 1'b1;
                    ram_we_n <= 1'b0;
                    ram_dout <= aux_wdata;
                    drive <= 1'b1;
                    state <= BANK_WAIT;
                end else if (data_valid) begin
                    owner <= OWNER_DATA;
                    wait_count <= data_write ? WRITE_WAIT_CYCLES : READ_WAIT_CYCLES;
                    ram_addr <= data_addr;
                    ram_be_n <= data_write ?
                        ((data_size == SIZE_BYTE) ? ~(4'b0001 << data_byte_offset) : 4'b0000) :
                        4'b0000;
                    ram_ce_n <= 1'b0;
                    ram_oe_n <= data_write ? 1'b1 : 1'b0;
                    ram_we_n <= data_write ? 1'b0 : 1'b1;
                    ram_dout <= (data_size == SIZE_BYTE) ?
                        ({4{data_wdata[7:0]}} << (data_byte_offset * 8)) : data_wdata;
                    drive <= data_write;
                    state <= BANK_WAIT;
                end else if (store_valid) begin
                    owner <= OWNER_STORE;
                    wait_count <= WRITE_WAIT_CYCLES;
                    ram_addr <= store_addr;
                    ram_be_n <= (store_size == SIZE_BYTE) ?
                        ~(4'b0001 << store_byte_offset) : 4'b0000;
                    ram_ce_n <= 1'b0;
                    ram_oe_n <= 1'b1;
                    ram_we_n <= 1'b0;
                    ram_dout <= (store_size == SIZE_BYTE) ?
                        ({4{store_wdata[7:0]}} << (store_byte_offset * 8)) :
                        store_wdata;
                    drive <= 1'b1;
                    state <= BANK_WAIT;
                end else if (if_valid) begin
                    owner <= OWNER_IF;
                    wait_count <= READ_WAIT_CYCLES;
                    ram_addr <= if_addr;
                    ram_be_n <= 4'b0000;
                    ram_ce_n <= 1'b0;
                    ram_oe_n <= 1'b0;
                    ram_we_n <= 1'b1;
                    drive <= 1'b0;
                    state <= BANK_WAIT;
                end
            end
            BANK_WAIT: begin
                if (wait_count != 3'b0) begin
                    wait_count <= wait_count - 3'd1;
                end else begin
                    ram_be_n <= 4'hf;
                    ram_ce_n <= 1'b1;
                    ram_oe_n <= 1'b1;
                    ram_we_n <= 1'b1;
                    drive <= 1'b0;
                    state <= BANK_IDLE;
                end
            end
            default: begin
                state <= BANK_IDLE;
            end
        endcase
    end
end

endmodule

`default_nettype wire
