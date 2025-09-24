module tb_uart_monitor;

  // 信号定义
  reg clk;
  reg rstn;
  reg i_en;
  reg signed [15:0] i_val0, i_val1, i_val2, i_val3;
  wire uart_tx;

  // 时钟生成
  initial
  begin
    clk = 0;
    forever
      #10 clk = ~clk; // 50MHz
  end

  // 复位
  initial
  begin
    rstn = 0;
    #100;
    rstn = 1;
  end

  // 激励信号初始化
  initial
  begin
    i_en   = 0;
    i_val0 = 0;
    i_val1 = 0;
    i_val2 = 0;
    i_val3 = 0;
    #200;
    i_en   = 1;
    i_val0 = 16'd123;
    i_val1 = 16'd100;
    i_val2 = -16'd50;
    i_val3 = 16'd60;
    #20;
    i_en = 0;
    #20000000;
    $finish;
  end

  // 实例化UART模型
  uart_model uart (
               .rxd (uart_tx),
               .txd ()
             );

  // 实例化待测模块
  // 时钟频率50MHz，50000000/115200≈434
  uart_monitor #(
                 .CLK_DIV      ( 16'd434 )
               ) u_uart_monitor (
                 .rstn         ( rstn    ),
                 .clk          ( clk     ),
                 .i_en         ( i_en    ),
                 .i_val0       ( i_val0  ),
                 .i_val1       ( i_val1  ),
                 .i_val2       ( i_val2  ),
                 .i_val3       ( i_val3  ),
                 .o_uart_tx    ( uart_tx )
               );

endmodule
