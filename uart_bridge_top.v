module uart_bridge_top #(
    // Cấu hình cho Cổng A (Port A Configuration)
    parameter BAUD_A    = 115200,
    parameter DEPTH_A2B = 4,   // Chiều sâu (Depth) = 2^4 = 16 bytes
    
    // Cấu hình cho Cổng B (Port B Configuration)
    parameter BAUD_B    = 115200,
    parameter DEPTH_B2A = 4,
    
    // Tần số hệ thống (System Clock Frequency)
    parameter CLK_FREQ  = 27_000_000 
)(
    input  wire clk,
    input  wire rst_n,
    
    // Giao tiếp vật lý Cổng A (Physical I/O Port A)
    input  wire rx_a,
    output wire tx_a,
    
    // Giao tiếp vật lý Cổng B (Physical I/O Port B)
    input  wire rx_b,
    output wire tx_b
);

    // =====================================================
    // KHAI BÁO TÍN HIỆU NỘI BỘ (INTERNAL SIGNALS)
    // =====================================================
    
    // Luồng A -> B (Stream A to B)
    wire rx_en_a, tx_en_b;
    wire [7:0] data_rx_a, data_fifo_a2b;
    wire rdy_a, full_a2b, empty_a2b, busy_b;
    reg  tx_req_b, rd_en_a2b, rdy_a_d1;

    // Luồng B -> A (Stream B to A)
    wire rx_en_b, tx_en_a;
    wire [7:0] data_rx_b, data_fifo_b2a;
    wire rdy_b, full_b2a, empty_b2a, busy_a;
    reg  tx_req_a, rd_en_b2a, rdy_b_d1;

    // =====================================================
    // BỘ TẠO XUNG NHỊP BAUD (BAUDRATE GENERATORS)
    // =====================================================
    baudrate_gen #(.CLK_FREQ_HZ(CLK_FREQ), .BAUD_RATE(BAUD_A)) br_a (
        .clk(clk), .rx_en(rx_en_a), .tx_en(tx_en_a)
    );
    
    baudrate_gen #(.CLK_FREQ_HZ(CLK_FREQ), .BAUD_RATE(BAUD_B)) br_b (
        .clk(clk), .rx_en(rx_en_b), .tx_en(tx_en_b)
    );

    // =====================================================
    // LUỒNG 1: THIẾT BỊ A SANG THIẾT BỊ B (A -> B)
    // =====================================================
    
    // 1. Máy thu (Receiver) Cổng A
    receiver i_rx_a (
        .clk(clk), .rst_n(rst_n), .rx(rx_a), .clk_en(rx_en_a),
        .rdy(rdy_a), .data_out(data_rx_a), .rdy_clr(rdy_a)
    );

    // 2. Bộ đệm đồng bộ (Synchronous FIFO) A -> B
    // Bộ phát hiện sườn (Edge Detector) để tạo xung ghi duy nhất
    always @(posedge clk) rdy_a_d1 <= rdy_a;
    wire wr_en_a2b = (rdy_a && !rdy_a_d1); 

    sync_fifo #(.ADDR_WIDTH(DEPTH_A2B), .DATA_WIDTH(8)) fifo_a2b (
        .clk(clk), .rst_n(rst_n),
        .wr_en(wr_en_a2b && !full_a2b), .data_in(data_rx_a), .full(full_a2b),
        .rd_en(rd_en_a2b), .data_out(data_fifo_a2b), .empty(empty_a2b)
    );

    // 3. Máy phát (Transmitter) Cổng B
    transmitter i_tx_b (
        .clk(clk), .rst_n(rst_n), .clk_en(tx_en_b), .wr_en(tx_req_b),
        .data_in(data_fifo_a2b), .tx(tx_b), .tx_busy(busy_b)
    );

    // 4. Logic điều khiển (Control Logic) luồng A -> B
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tx_req_b  <= 1'b0; 
            rd_en_a2b <= 1'b0;
        end else begin
            rd_en_a2b <= 1'b0; // Tự động xóa cờ đọc
            
            // Bước 1: Yêu cầu FIFO xuất dữ liệu (khi FIFO không rỗng và TX đang rảnh)
            if (!empty_a2b && !busy_b && !tx_req_b && !rd_en_a2b) begin
                rd_en_a2b <= 1'b1; 
            end 
            // Bước 2: Tín hiệu rd_en_a2b mất 1 clock để lấy data. Ta lấy chính nó làm trễ để kích TX
            else if (rd_en_a2b) begin
                tx_req_b <= 1'b1;  // Lúc này data đã có sẵn ở ngõ ra FIFO
            end 
            // Bước 3: Đợi khối TX xác nhận "Đang bận" (busy_b = 1) rồi mới xóa cờ yêu cầu
            else if (busy_b) begin
                tx_req_b <= 1'b0;
            end
        end
    end

    // =====================================================
    // LUỒNG 2: THIẾT BỊ B SANG THIẾT BỊ A (B -> A)
    // =====================================================
    
    // 1. Máy thu (Receiver) Cổng B
    receiver i_rx_b (
        .clk(clk), .rst_n(rst_n), .rx(rx_b), .clk_en(rx_en_b),
        .rdy(rdy_b), .data_out(data_rx_b), .rdy_clr(rdy_b)
    );

    // 2. Bộ đệm đồng bộ (Synchronous FIFO) B -> A
    always @(posedge clk) rdy_b_d1 <= rdy_b;
    wire wr_en_b2a = (rdy_b && !rdy_b_d1);

    sync_fifo #(.ADDR_WIDTH(DEPTH_B2A), .DATA_WIDTH(8)) fifo_b2a (
        .clk(clk), .rst_n(rst_n),
        .wr_en(wr_en_b2a && !full_b2a), .data_in(data_rx_b), .full(full_b2a),
        .rd_en(rd_en_b2a), .data_out(data_fifo_b2a), .empty(empty_b2a)
    );

    // 3. Máy phát (Transmitter) Cổng A
    transmitter i_tx_a (
        .clk(clk), .rst_n(rst_n), .clk_en(tx_en_a), .wr_en(tx_req_a),
        .data_in(data_fifo_b2a), .tx(tx_a), .tx_busy(busy_a)
    );

    // 4. Logic điều khiển (Control Logic) luồng B -> A
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            tx_req_a  <= 1'b0; 
            rd_en_b2a <= 1'b0;
        end else begin
            rd_en_b2a <= 1'b0; // Tự động xóa cờ đọc
            
            // Bước 1: Yêu cầu FIFO xuất dữ liệu
            if (!empty_b2a && !busy_a && !tx_req_a && !rd_en_b2a) begin
                rd_en_b2a <= 1'b1; 
            end 
            // Bước 2: Đợi 1 nhịp clock rồi kích TX
            else if (rd_en_b2a) begin
                tx_req_a <= 1'b1;
            end 
            // Bước 3: Đợi khối TX xác nhận bận rồi mới xóa cờ
            else if (busy_a) begin
                tx_req_a <= 1'b0;
            end
        end
    end 

endmodule