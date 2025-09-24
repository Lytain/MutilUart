# 硬件串口、多路串口设备与监控工具实现

> **持续更新，欢迎关注！**

本篇实现多路串口调试方案。同时，调研市面上比较好用的监控工具。

之所以复刻这个项目，是出于以下几点考虑：
1. 为了提高板级验证效率。采用PL侧Uart监控FPGA数据，可避免使用PS侧软件串口进行监控。在提高监控效率的同时，降低软件程序的设计压力。
2. 之前一直使用CH340G设计的这类单路串口。在多组信号调试时，可能需要频繁切换杜邦线，会比较麻烦。故想着改用多路串口实现方案。

    <img src="pics/SignalUart.png" alt="biubiuOwO" width="60%" />
3. 市面上的多路串口实现稍贵。8路串口的价格，可以去到50元以上了。后面我会给出复刻实际用到的器件，其实单片成本大约在25元以内。

    <img src="pics/TaobaoMutilUart.png" alt="biubiuOwO" width="60%" />

为逐步解释下整个**多路串口调试方案**的实现。我将重点分成四个部分：
1. 硬件串口的RTL实现。
2. 多路串口设备复刻。
3. 监控软件调研评估。
4. 电机采样数据案例。

一些参考到的实现，我会在描述中插入(合十感谢)，就不再单独列表。

## 硬件串口的RTL实现

RTL的实现，是我在学习FoC电机驱动时，参考WangXuan95的设计([基于FPGA的FOC控制器](https://github.com/WangXuan95/FPGA-FOC))注意到的。这个设计中，有一个名为uart_monitor.v的串口监控模块，本意是用来监控FoC算法中Id、Iq参考值和实际值用的。使用方法如下，只需在数据valid时，将需要监控的数据一同传入即可，所有监控数据，将会按照i_val0、i_val1、i_val2和i_val3的顺序，从uart_tx发出(需要将这个信号绑定到PIN上)。

```verilog
// UART发送器(监视器)，格式为：115200,8,n,1
uart_monitor #(
    // UART分频倍率，原本案例中取320。因为时钟频率为36.864MHz, 36.864MHz/320=115200
    .CLK_DIV      ( 16'd320        )
) u_uart_monitor  (
    .rstn         ( rstn           ),
    .clk          ( clk            ),
    .i_en         ( en_idq         ),  // 当en_idq为高电平脉冲时，启动UART发送
    .i_val0       ( id             ),  // 以十进制的形式发送变量id
    .i_val1       ( id_aim         ),  // 以十进制的形式发送变量id_aim
    .i_val2       ( iq             ),  // 以十进制的形式发送变量iq
    .i_val3       ( iq_aim         ),  // 以十进制的形式发送变量iq_aim
    .o_uart_tx    ( uart_tx        )   // UART发送信号
);
```

### 仿真环境

为了更好的理解这个模块，我从个人开发环境(LY25ASIC)中移植了一套模板，使用的仿真平台是**VCS**和**Verdi**。脚本可以参考/prjs/sim/Makefile。如果要复刻这个仿真，你只需做以下几步操作：
1. 将/prjs/filelist下的uart_monitor.f文件列表内容，修改成自己工作环境下的文件路径。
2. 在/prjs/sim目录下，执行make anvlog elab simv wave_verdi，即可编译、仿真并打开波形。

因为重点验证是uart_monitor原型功能，实际还缺另一侧的uart_model。逛了一圈，发现很多自己设计CPU里，都用了fpga4fun.com的一个uart_model，因此我也借鉴了下，具体文件包括：
```verilog
/prjs/tb/async.sv
/prjs/tb/clock.sv
/prjs/tb/uart_model.sv
```

uart_model模型中做了一些调整：
1. 将clock.sv中关于时间精度(`timescale 1ps/1ps)的描述去除(因为在Makefile里已经做了统一)，**同时修改时钟生成的延迟**(这里遇到bug，调了下才发现)。
2. uart_model拓展了下功能，在每处理一个字节时，会追加到汇总字符串uart_rx_all里，并在仿真结束时一次性打印全部接收到内容。

另外，还有一些关于仿真环境需要注明的：
1. 不发送数据时，uart_tx处于空闲高电平状态，不会触发uart_model打印。结合i_en使能，实际只有出现有效的起始位**下降沿**，并通过半位对齐采样后才开始接收。
2. 不用打开async.sv里的SIMULATION宏，其将导致接收端按“每时钟一位”推进，和被测uart_monitor的真实波特率位时间不匹配，从而误码。

下面是仿真的结果和波形，复现时可以做对比观察：

<img src="pics/UartModelSimLog.png" alt="biubiuOwO" width="70%" />

<img src="pics/UartModelWave.png" alt="biubiuOwO" width="70%" />

### 硬件RTL逻辑

基本的帧结构：tx_shift<={2'b10,8数据位,2'b11}，即“1”(前导高位/空闲保持)+“0”(起始位)+8数据位(LSB→MSB)+“11”(两个停止位)，是12位一帧的。比标准8N1的10位多出了2位(多出的为前导高位和第二个停止位)。

状态机：
- IDLE   : 默认状态，等待使能信号i_en
- SELECT : 依次选择输入的四个有效数据值，准备转换
- WAIT   : 等待转换完成
- PARSING: 将选中的输入值转换为字符串
- SENDING: 逐字节发送转换后的字符串数据

<img src="pics/UartMFSM.png" alt="biubiuOwO" width="70%" />

代码中没有单独设计SENDING状态，但实际上，SENDING状态后是会回到SELECT状态的。具体得看default的处理，在SENDING状态，每发送一个字节，cnt加1。当cnt==7时，说明8个字节(6位数字+空格+分隔符)已经全部发送完毕。这时，stat被赋值为SELECT，状态机会回到SELECT，准备选择下一个要发送的数据(处理完i_val0~i_val3)。

后面，改用了三段式实现，功能一致。这里就不传上来了，可以自己尝试下。

## 多路串口设备复刻

分别参考了和的方案。

### 复刻方案一：


### 复刻方案二：


## 监控软件调研评估


## 电机采样数据案例


## 总结与思考



后续，有机会可以对硬件RTL和软件监控程序做一些新的尝试，具体可以包括：
1. (硬件RTL)将每次传输的数据量，设计为可做调节的(parameter)，将带来两个好处：一是减少串口设备量，二是软件单次可监控到的数据量变多。但随着每次传输的数据量增大，我们不得不考虑：两次valid的时间窗口是否能完全传输所有数据，以及每次valid是否有这么多数据需要传输。
2. (硬件RTL)修改每次处理的i_val\*数据的位宽，不再用16bit，而是更大的数据位宽。
3. (监控程序)单独设计一个监控软件，在接收数据后，可以做更多软件层面上的golden datas check。

当然，目前的一套流程，基本上也可以满足板级验证的大部分需求了。
