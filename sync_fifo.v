module sync_fifo #(
    parameter DATA_WIDTH = 8,
    parameter ADDR_WIDTH = 4  // DEPTH = 2^ADDR_WIDTH = 16
)(
    input  wire clk,
    input  wire rst_n,
    
    // Giao tiếp ghi (Write Interface)
    input  wire wr_en,
    input  wire [DATA_WIDTH-1:0] data_in,
    output wire full,
    
    // Giao tiếp đọc (Read Interface)
    input  wire rd_en,
    output reg  [DATA_WIDTH-1:0] data_out,
    output wire empty
);

    // Tính toán chiều sâu thực tế
    localparam DEPTH = 1 << ADDR_WIDTH;

    // Bộ nhớ (Memory Array)
    reg [DATA_WIDTH-1:0] mem [0:DEPTH-1];

    // Con trỏ có thêm 1 bit MSB (Most Significant Bit - Bit có trọng số cao nhất) để phân biệt trạng thái
    reg [ADDR_WIDTH:0] wr_ptr;
    reg [ADDR_WIDTH:0] rd_ptr;

    // Điều kiện Full / Empty
    // Trống (Empty) khi 2 con trỏ hoàn toàn giống nhau
    assign empty = (wr_ptr == rd_ptr);
    
    // Đầy (Full) khi bit MSB khác nhau, nhưng các bit còn lại giống nhau
    assign full  = (wr_ptr[ADDR_WIDTH] != rd_ptr[ADDR_WIDTH]) && 
                   (wr_ptr[ADDR_WIDTH-1:0] == rd_ptr[ADDR_WIDTH-1:0]);

    // Logic Ghi (Write Logic)
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wr_ptr <= 0;
        end else if (wr_en && !full) begin
            mem[wr_ptr[ADDR_WIDTH-1:0]] <= data_in;
            wr_ptr <= wr_ptr + 1'b1;
        end
    end

    // Logic Đọc (Read Logic)
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            rd_ptr <= 0;
            data_out <= 0;
        end else if (rd_en && !empty) begin
            data_out <= mem[rd_ptr[ADDR_WIDTH-1:0]];
            rd_ptr <= rd_ptr + 1'b1;
        end
    end

endmodule