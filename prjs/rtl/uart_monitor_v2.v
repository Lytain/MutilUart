/*
 * @Author: biubiu
 * @Date: 2025-09-24 10:24:21
 * @LastEditors: biubiu, lytain2020@gmail.com
 * @LastEditTime: 2025-09-24 12:10:00
 * @FilePath: \\prjs\\rtl\\uart_monitor_v2.v
 * @Description:
 * The Code is referenced form WangXuan95's FoC repository and slightly adjusted.
 * Note: verilog 2001 standard. Synthesizable. Add some comments by biubiu.
 * This version reworks the control FSM into a canonical three-segment style (current-state, next-state, datapath/output).
 * Copyright (c) 2025 by biubiu, All Rights Reserved. VsCode, space size(4).
 */

// 功能：UART发送器
// 格式为：115200,8,n,1
// 可以把i_val0,i_val1,i_val2,i_val3变成10进制格式，放在一行里，通过UART发送出去
module uart_monitor #(
    // UART分频倍率，例如若时钟频率为36.864MHz, CLK_DIV=320，则UART波特率为36.864MHz/320=115200
    parameter [15:0] CLK_DIV = 217
) (
    input  wire               rstn,
    input  wire               clk,
    input  wire               i_en,
    input  wire signed [15:0] i_val0,
    input  wire signed [15:0] i_val1,
    input  wire signed [15:0] i_val2,
    input  wire signed [15:0] i_val3,
    output reg                o_uart_tx
);

// -------------------------------
// 状态机定义
// -------------------------------
localparam [2:0] IDLE    = 3'd0;  // 默认状态，等待使能信号i_en
localparam [2:0] SELECT  = 3'd1;  // 依次选择输入的四个有效数据值，准备转换
localparam [2:0] WAIT    = 3'd2;  // 等待转换完成
localparam [2:0] PARSING = 3'd3;  // 将选中的输入值转换为字符串
localparam [2:0] SENDING = 3'd4;  // 逐字节发送转换后的字符串数据

reg  [2:0] state, state_n;

// 发送通道
wire       tx_rdy;
reg        tx_en;
reg  [7:0] tx_data;

// 十进制转换通道
reg                itoa_en;
reg  signed [15:0] itoa_val;
reg                itoa_oen;
reg         [7:0]  itoa_str [0:5];

// 选择第几个值（0..3）
reg  [2:0] vcnt;      // 当前值索引
reg  [2:0] cnt;       // 发送字节计数 0..7
reg  [7:0] eov;       // end-of-value 分隔符（空格或换行）
wire [7:0] s_str[0:7];

assign s_str[0] = itoa_str[0];
assign s_str[1] = itoa_str[1];
assign s_str[2] = itoa_str[2];
assign s_str[3] = itoa_str[3];
assign s_str[4] = itoa_str[4];
assign s_str[5] = itoa_str[5];
assign s_str[6] = 8'h20;  // 空格分隔
assign s_str[7] = eov;    // 末尾分隔：空格或换行

// -------------------------------------------------
// 时序逻辑：状态寄存器
// -------------------------------------------------
always @(posedge clk or negedge rstn) begin
    if(~rstn) begin
        state <= IDLE;
    end else begin
        state <= state_n;
    end
end

// -------------------------------------------------
// 组合逻辑：下一状态与控制信号
// -------------------------------------------------
reg                sel_valid;    // 在SELECT阶段是否选择到一个值
reg  signed [15:0] selected_val;
reg         [7:0]  eov_c;        // 组合出的eov值

always @(*) begin
    // 缺省保持
    state_n      = state;
    tx_en        = 1'b0;
    tx_data      = 8'd0;

    sel_valid    = 1'b0;
    selected_val = 16'sd0;
    eov_c        = eov;

    // SENDING阶段的逐字节拉起
    if(state==SENDING) begin
        tx_en   = 1'b1;
        tx_data = s_str[cnt];
    end

    case(state)
        IDLE: begin
            if(i_en)
                state_n = SELECT;
        end

        SELECT: begin
            // 组合选择：当vcnt在0..3时，发起一次选择与转换启动
            if(vcnt==3'd0) begin
                sel_valid    = 1'b1;
                selected_val = i_val0;
                eov_c        = 8'h20;
                state_n      = WAIT;
            end else if(vcnt==3'd1) begin
                sel_valid    = 1'b1;
                selected_val = i_val1;
                eov_c        = 8'h20;
                state_n      = WAIT;
            end else if(vcnt==3'd2) begin
                sel_valid    = 1'b1;
                selected_val = i_val2;
                eov_c        = 8'h20;
                state_n      = WAIT;
            end else if(vcnt==3'd3) begin
                sel_valid    = 1'b1;
                selected_val = i_val3;
                eov_c        = 8'h0A; // 最后一个值后换行
                state_n      = WAIT;
            end else begin
                // 安全兜底：超过3则回到IDLE
                state_n = IDLE;
            end
        end

        WAIT: begin
            state_n = PARSING;
        end

        PARSING: begin
            if(itoa_oen)
                state_n = SENDING;
        end

        SENDING: begin
            if(tx_rdy) begin
                if(cnt==3'd7)
                    state_n = SELECT; // 发送完当前8字节，回到SELECT选择下一个值
            end
        end

        default: begin
            state_n = IDLE;
        end
    endcase
end

// -------------------------------------------------
// 时序逻辑：数据通路、寄存器更新
// -------------------------------------------------
always @(posedge clk or negedge rstn) begin
    if(~rstn) begin
        itoa_en  <= 1'b0;
        itoa_val <= 16'sd0;
        vcnt     <= 3'd0;
        cnt      <= 3'd0;
        eov      <= 8'h20;
    end else begin
        // 缺省
        itoa_en <= 1'b0;

        // 在SELECT阶段命中一次选择时：更新itoa输入、拉起itoa_en、递增vcnt
        if(state==SELECT && sel_valid) begin
            itoa_en  <= 1'b1;
            itoa_val <= selected_val;
            eov      <= eov_c;
            vcnt     <= vcnt + 3'd1;
        end else if(state==SELECT && vcnt>3'd3) begin
            // 安全兜底，避免vcnt越界
            vcnt <= 3'd0;
            eov  <= 8'h20;
        end else if(state==IDLE) begin
            // 空闲时复位索引
            vcnt <= 3'd0;
        end

        // 发送计数：在SENDING阶段，每发完一个字节且tx_rdy拉高时自增；3位宽自然回卷到0
        if(state==SENDING && tx_rdy) begin
            cnt <= cnt + 3'd1;
        end
    end
end

// -------------------------------
// itoa: 16位有符号 -> 定宽6字符的十进制ASCII
// -------------------------------
reg [ 2:0] itoa_cnt;
reg        itoa_sign;
reg        itoa_zero;
reg [15:0] itoa_abs;
wire[15:0] itoa_rem_w = (itoa_abs % 16'd10);
reg [ 3:0] itoa_rem;

always @ (posedge clk or negedge rstn) begin
    if(~rstn) begin
        itoa_cnt <= 3'd0;
        {itoa_sign, itoa_abs, itoa_zero, itoa_rem} <= 0;
        itoa_oen <= 1'b0;
        itoa_str[0] <= 0;
        itoa_str[1] <= 0;
        itoa_str[2] <= 0;
        itoa_str[3] <= 0;
        itoa_str[4] <= 0;
        itoa_str[5] <= 0;
    end else begin
        if(itoa_cnt==3'd0) begin
            // 成功选中阶段，监听itoa_en信号(外部一拍transition)情况，开始转换一次，并把输入数符号位保存到itoa_sign
            // 生成绝对值itoa_abs，负数取相反数后转无符号，正数直接转无符号，后续对绝对值做十进制分解
            if(itoa_en)
                itoa_cnt <= 3'd1;
            itoa_sign <= itoa_val[15];
            itoa_abs  <= itoa_val[15] ? $unsigned(-itoa_val) : $unsigned(itoa_val);
        end else begin
            // 循环阶段，itoa_cnt>0，每拍推进一次
            itoa_cnt  <= (itoa_cnt + 3'd1);
            itoa_abs  <= (itoa_abs / 16'd10);
            itoa_rem  <= itoa_rem_w[3:0];
            itoa_zero <= (itoa_abs == 16'd0);
            if(itoa_cnt>3'd1) begin
                itoa_str[5] <= itoa_str[4];
                itoa_str[4] <= itoa_str[3];
                itoa_str[3] <= itoa_str[2];
                itoa_str[2] <= itoa_str[1];
                itoa_str[1] <= itoa_str[0];
                // 低位数字在右边，高位用空格或符号补齐
                if(itoa_cnt>3'd2 && itoa_zero) begin
                    itoa_str[0] <= itoa_sign ? 8'h2D : 8'h20;
                    itoa_sign   <= 1'b0;
                end else begin
                    itoa_str[0] <= {4'h3, itoa_rem};
                end
            end
        end
        itoa_oen <= (itoa_cnt == 3'd7);
    end
end

// -------------------------------
// UART串行发送器
// 帧结构：{1(前导高位), 0(起始), 8个数据位LSB->MSB, 1(停止), 1(停止)} => 12位
// -------------------------------
reg [15:0] ccnt;
reg [ 3:0] tx_cnt;
reg [12:1] tx_shift;

assign tx_rdy = (tx_cnt==4'd0);

always @ (posedge clk or negedge rstn) begin
    if(~rstn) begin
        // o_uart_tx线路空闲保持为高电平
        o_uart_tx <= 1'b1;
        ccnt      <= 0;
        tx_cnt    <= 0;
        tx_shift  <= 12'hFFF;
    end else begin
        if(tx_cnt==4'd0) begin
            o_uart_tx <= 1'b1;
            ccnt      <= 0;
            if(tx_en) begin
                tx_cnt   <= 4'd12;
                // 前导高位“1”和起始位“0”由发送移位寄存器装载时一次性拼出来
                // 两个停止位由同一处装载时尾部的2'b11给出
                tx_shift <= {2'b10, tx_data[0], tx_data[1], tx_data[2], tx_data[3], tx_data[4], tx_data[5], tx_data[6], tx_data[7], 2'b11};
            end
        end else begin
            // 所有比特发送按tx_cnt从12递减，逐位输出
            o_uart_tx <= tx_shift[tx_cnt];
            if( ccnt + 16'd1 < CLK_DIV ) begin
                ccnt <= ccnt + 16'd1;
            end else begin
                ccnt   <= 0;
                tx_cnt <= tx_cnt - 4'd1;
            end
        end
    end
end

endmodule


