# TurBID 神经网络恢复系数算例

[English](README.md) · [模型来源与校验](MODEL.md) · [GPL-3.0-only](LICENSE)

本目录包含完整的 TurBID 碎片运动与接触求解程序。每次发生实体接触时，程序先用原有预训练网络预测能量比，再将对应的恢复系数传入 Stronge 冲量求解器。更新后的平动速度和角速度继续参与下一步运动计算。上一级目录的初版保持原有零恢复系数设置。

## 运行

将 MATLAB 当前目录切换到 `example`，保留 `+blade` 文件夹和 `final_resmlp_7d.mat` 的相对位置，运行本目录的 [TurBID.m](TurBID.m)。

```matlab
TurBID
disp(results.terminalEvents)
```

默认工况为 5000 rpm、碎片展向高度 23 mm、安装角 −15°。已在 Windows、MATLAB R2023b 下验证。固定工况仅需要基础 MATLAB，无需 Python、深度学习工具箱或训练数据。

## 查看结果

输出保存在本目录下的 `result/`。重复运行会写入相同文件名。

- `impact_events.mat` 保存配置、事件、各目标首次接触和终止记录。
- `restitution.csv` 逐条列出接触更新，包含时间 `t`（s）、受击对象、网络七维输入、网络输出 `nnRatio`、实际使用的 `e`、法向冲量 `J`（N·s）、压缩功 `WC` 和恢复功 `WR`（J）。
- `restitution.png`、`.pdf` 和 `.fig` 显示恢复系数、恢复功比及法向冲量随接触更新序号的变化。同一时刻可能涉及多个顶点和多次迭代，不能把每条记录都算作一次独立反弹。

参考运行中，0.090 ms 首次撞击机匣，网络预测能量比为 0.886610，求解器采用的 e 为 0.941600。0.270 ms 撞击 3 号叶片，e 为 0.743206，计算终止。

## 对照计算

在 [TurBID_config.m](TurBID_config.m) 中，`cfg.contact.restitutionModel` 默认为 `'resmlp'`。此时程序逐次计算恢复系数，忽略配置中的常数 `cfg.contact.e`。以下命令可在同一初始工况下运行零恢复系数对照组。

```matlab
cfg = TurBID_config();
cfg.contact.restitutionModel = 'constant';
cfg.contact.e = 0;
cfg.output.directory = fullfile(cfg.output.directory,'zero_e');
baseline = run_model(cfg);
```

将 `cfg.run.batch` 设为 `true` 并修改 `cfg.run.nSamples` 可启用拉丁超立方抽样和原有的分对象统计图表。抽样需要 Statistics and Machine Learning Toolbox。自动模式在超过 10 组且具备 Parallel Computing Toolbox 时使用最多 12 个进程。

## 模型核验与使用边界

运行 `verify_example` 可检查权重文件、参考预测、恢复功、运动响应和无冲量出口。原始 PyTorch、ONNX 与 MATLAB 中的 166,273 个网络参数及 14 个标准化参数均已逐项核对。实际运行只读取 [MAT 文件](final_resmlp_7d.mat)。

网络输入依次为质心相对速度的法向分量绝对值、切向分量大小、毫米制碎片高度和标量在前的单位四元数。机匣使用绝对速度，轮盘及叶片使用相对转子的速度。接触判定和摩擦使用接触点相对速度。程序将当前姿态换算到旧版坐标约定，并按训练时的顺序和单位构造特征。

**网络预测的是碰撞前后动能之比。** 本例沿用旧模型的假设，将预测值作为法向恢复功与压缩功绝对值之比，取 `e = sqrt(nnRatio)`。此映射及其对不同受击对象和连续接触的适用性需要另行验证。本例对所有实体接触启用网络，包括完整叶片。旧版对相邻叶片使用固定能量比。入口、出口只做穿越判断，残余叶根参与动力学但不单独统计。

相关论文见 [Huang 等，Aerospace Science and Technology，2026](https://doi.org/10.1016/j.ast.2026.112841)。
