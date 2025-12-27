module process_element #(
    parameter constant DATA_WIDTH = 4,
    parameter constant ACC_WIDTH  = 9,
    parameter constant FIFO_DEPTH = 4,
    parameter constant SIZE       = 2
)(
    input clk,
    input rstn,
    input in_valid,                         // Input valid signal
    input [DATA_WIDTH-1:0] data_in,         // Input data
    input [DATA_WIDTH-1:0] weight_in,       // Input weight
    input [ACC_WIDTH-1:0]  part_sum_in,     // Parital sum input
    input shift_en,                         // Shift data count for PE1*
    output reg out_valid,                   // Otuput valid signal
    output reg [ACC_WIDTH-1:0] part_sum_out // Partial sum output
);

    wire fifo_empty, fifo_full;

    // Intermediate signals for weight buffer, product/sum buffer and counter
    reg [DATA_WIDTH-1:0] prev_weight_in, buff_weight_in, temp_buff_weight_in;
    reg [ACC_WIDTH-1:0]  product, prev_sum_in;
    reg [SIZE-1:0]       data_count;
    reg [SIZE-1:0]       temp_data_count;

    reg valid_product, weight_startm, pe_start;

    // 20251227 - Change always_latch to always_comb + Add default assignments to fix lint_vc error
    // 20250625 - Explicitly define block as latch to resolve inferred latch lint error
    always_comb begin
        if (in_valid) begin
            product       = data_in * prev_weight_in;                 // A * B
            part_sum_out  = (data_in * prev_weight_in) + part_sum_in; // (A1 * B1) + (A2 * B2)
            valid_product = 1'b1;
        end else begin
            product       = 'd0; // Default assignment to avoid latch inference
            part_sum_out  = 'd0; // Default assignment to avoid latch inference
            valid_product = 1'b0;
        end
    end

    always @(posedge clk or negedge rstn) begin
        if (!rstn) begin
            prev_weight_in      <= 'd0;
            buff_weight_in      <= 'd0;
            temp_buff_weight_in <= 'd0;
        end else if (|weight_in) begin // 20250625 - OR signal to get 1-bit comparison to fix lint error
            if (data_count == 'd0) begin
                prev_weight_in <= weight_in;
            end else if (data_count < SIZE + 1'b1) begin
                if (|(buff_weight_in)) begin // 20250625 - OR signal to get 1-bit comparison to fix lint error
                    temp_buff_weight_in <= weight_in;
                end else begin
                    buff_weight_in <= weight_in;
                end
            end
        end else if (in_valid) begin
            if (data_count == SIZE + 1'b1 && !shift_en) begin // 20250625 - Define bit-width to fix lint error
                prev_weight_in      <= buff_weight_in;
                buff_weight_in      <= temp_buff_weight_in;
                temp_buff_weight_in <= weight_in;
            end else if (temp_data_count == SIZE + 1'b1 && shift_en) begin // 20250625 - Define bit-width to fix lint error
                prev_weight_in      <= buff_weight_in;
                // buff_weight_in      <= temp_buff_weight_in;
                temp_buff_weight_in <= weight_in;
            end

            if (data_count == SIZE + 1'b1 && shift_en) begin // 20250625 - Define bit-width to fix lint error
                buff_weight_in <= temp_buff_weight_in;
            end
        end
    end

    // 20250625 - Move temp_data_count/data_count into separate blocks to fix lint error
    always @(posedge clk or negedge rstn) begin
        if (~rstn) begin
            temp_data_count <= 'd0;
            data_count      <= 'd0;
        end else begin
            if (|(weight_in) && data_count == 'd0) begin
                if (shift_en) begin
                    temp_data_count <= 'd1;
                end else begin
                    data_count <= 'd1;
                end
            end else if (in_valid) begin
                if (data_count == SIZE + 1'b1 && !shift_en) begin
                    data_count <= 'd2; // Modify to match size
                end else if (temp_data_count == SIZE + 1'b1 && shift_en) begin
                    temp_data_count <= 'd2; // Modify to match size
                end else if (shift_en) begin
                    temp_data_count <= temp_data_count + 1'b1;
                end else begin
                    data_count <= data_count + 1'b1;
                end
            end else if (shift_en) begin
                data_count <= temp_data_count;
            end
        end
    end

    // 20250625 - Move prev_sum_in into separate block to fix lint error
    always @(posedge clk or negedge rstn) begin
        if (!rstn) begin
            prev_sum_in <= 'd0;
        end else if (|(part_sum_in)) begin
            prev_sum_in <= part_sum_in;
        end
    end

    // 20250625 - Use always_comb and simplify logic to fix lint
    always_comb begin
        out_valid = valid_product;
    end

endmodule
