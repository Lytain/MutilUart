module clock (
    output reg clk_50M,
    output reg clk_11M0592
  );

  initial
  begin
    clk_50M = 0;
    clk_11M0592 = 0;
  end

  always #(45.211) clk_11M0592 = ~clk_11M0592;
  always #(10) clk_50M = ~clk_50M;

endmodule
