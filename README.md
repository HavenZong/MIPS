# NSCSCC 2026 个人赛 MIPS 初赛提交

## 参赛信息

- 学校：武汉大学
- 姓名：宗子昊
- 赛道：个人赛 MIPS
- 目标平台：ThinPAD，Xilinx Artix-7 `xc7a200tfbg676-2`

## 设计概况

本项目实现一套运行于 ThinPAD 的 32 位 MIPS 微系统。CPU 采用顺序流水线，支持比赛
MIPS-C3 功能测试所需的整数运算、逻辑运算、移位、分支跳转、字节/字访存和乘法等
指令，并通过 BaseRAM、ExtRAM 和串口运行监控程序及性能测试。

最终设计工作频率为 65.625 MHz，主要包括双宽取指与四项 Fetch Queue、受约束的成对
发射、分支与跳转提前重定向、I-cache、两路 D-cache、Store Queue、访存前递、自适应
no-allocate 和流水乘法等机制。微架构、验证结果、资源时序和性能数据见 `design.pdf`。

## 提交内容

```text
src/soc/                              可综合 Verilog HDL 源码
src/soc/xilinx_ip/                    Xilinx IP 配置文件
run_vivado/constraints/thinpad_top.xdc  板级引脚和时序约束
asm/                                  大赛汇编入口及 Makefile
design.pdf                            MIPS 微系统设计报告
```

顶层模块为 `thinpad_top`。提交中不包含 Vivado 自动生成的 `project/`、`.Xil/`、
`*.runs/`、`*.cache/`、`ip_user_files/`、checkpoint、stub 或网表文件。
`asm/` 保留大赛模板文件，汇编编译按官方要求在决赛阶段启用。

## 构建说明

工程使用仓库提供的官方受控流程创建和实现，未修改 `.gitlab-ci.yml` 或
`run_vivado/flow/**`。在配置 Vivado 2019.2、MIPS 工具链和 Python 的环境中，可执行：

```bash
vivado -mode batch -source run_vivado/flow/create_vivado_project.tcl
python3 run_vivado/flow/lint_hdl.py run_vivado/project/thinpad_top.xpr
vivado -mode batch -source run_vivado/flow/implement_design.tcl
python3 run_vivado/flow/check_timing.py run_vivado/project/thinpad_top.runs/impl_1/timing_summary.rpt
vivado -mode batch -source run_vivado/flow/generate_bitstream.tcl
```

## 外部内容说明

- `src/soc/async.v` 中的 RS-232 收发模块来源已在文件头和设计报告中注明。
- `SEG7_LUT.v`、板级端口及 ThinPAD 引脚约束来自大赛发布模板和实验平台资料。
- `MMCME2_BASE`、`BUFG` 及由 Vivado 推断的存储器和 DSP 为 Xilinx 器件原语或资源。
- 未使用商业或开源第三方 CPU 核、第三方 Cache IP。

详细来源、修改范围和参考文献见 `design.pdf` 第四、第五章。
