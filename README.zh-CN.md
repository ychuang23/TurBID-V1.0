# TurBID 叶片碎片撞击动力学

[English](README.md) · [几何与接触坐标](docs/geometry.md) · [GPL-3.0-only](LICENSE)

TurBID 用 MATLAB 计算叶片尖部断裂后的三维刚体运动，记录碎片与机匣、轮盘及其余叶片之间的碰撞，以及碎片穿过入口或出口的事件。可计算指定工况，也可以批量抽样，统计各目标受击的位置、入射方向和能量。

**本研究涉及保密项目，开源遵循项目保密要求。**

本仓库提供的是论文《Fast prediction of impact distributions for turbine blade debris in low-speed regime》所用代码的更新、增强并打包后的版本。如果您在研究中使用本代码，请引用原论文：

Huang Y., Yang J., Xu M., Chen R. Fast prediction of impact distributions for turbine blade debris in low-speed regime. Aerospace Science and Technology, 177 (2026), 112841.

[![DOI](https://img.shields.io/badge/DOI-10.1016%2Fj.ast.2026.112841-blue)](https://doi.org/10.1016/j.ast.2026.112841)
[![License](https://img.shields.io/badge/License-GPLv3-green.svg)](LICENSE)
[![MATLAB](https://img.shields.io/badge/MATLAB-R2023b-orange.svg)](https://www.mathworks.com/)


## 运行

> [!important]
> **强调必看**：需要强调的是，在 TurBID V1.0 中，Stronge 能量恢复系数默认为 0。用户可根据具体研究需求修改实现，或为恢复系数开发合适的代理模型。

在 MATLAB 中将包含 [TurBID.m](TurBID.m) 的目录设为当前文件夹，保留同级的 `+blade` 包目录。项目在 Windows、MATLAB R2023b 上测试。

| 用途 | 依赖 |
| --- | --- |
| 指定工况、基础测试 | MATLAB |
| 默认算例、批量拉丁超立方抽样 | Statistics and Machine Learning Toolbox 中的 `lhsdesign` |
| CPU 多进程 | Parallel Computing Toolbox |
| 可选 MP4 录制 | 可用的图形窗口和支持 MPEG-4 的 `VideoWriter` |

直接运行以下命令，脚本将读取 [TurBID_config.m](TurBID_config.m)，在工作区留下配置 `cfg` 和结果 `results`。

```matlab
TurBID
disp(results.samples)
disp(results.terminalEvents)
```

当前默认是**批量模式抽取 1 组**，种子为 123。这组算例用于检查计算和输出流程。研究受击概率时应增加样本量并检查统计收敛性。

### 只核对几何

```matlab
cfg = TurBID_config();
geom = derive_model_parameters(cfg);
disp(geom)
```

### 指定工况

将 `batch` 设为 `false` 后，转速取 `singleRpm`，碎片展长和安装角取各自范围的中点。以下算例采用 5000 rpm、23 mm 和 −15°，只保存 MAT 数据，可在基础 MATLAB 上运行。

```matlab
cfg = TurBID_config();
cfg.run.batch = false;
cfg.output.showGeometry = false;
cfg.output.exportVideo = false;
cfg.output.directory = fullfile(cfg.output.directory, 'fixed');
fixed = run_model(cfg);
disp(numel(fixed.allEvents))
```

### 批量计算

```matlab
cfg = TurBID_config();
cfg.run.nSamples = 400;
cfg.run.seed = 123;
cfg.output.showGeometry = false;
cfg.output.directory = fullfile(cfg.output.directory, 'batch400');
batch = run_model(cfg);
disp(batch.backend)
```

客户端统一生成设计点、汇总事件和写入文件。`auto` 模式下，实际样本数不超过 10 时串行，大于 10 时尝试启用最多 12 个 MATLAB 工作进程。已有进程池会复用，进程数受现有池容量限制。无法启用进程池时自动回退串行。显式选择 `'cpu'` 时，缺少并行环境会报错。

## 参数与单位

下表为 [TurBID_config.m](TurBID_config.m) 中的默认输入，字段名省略了 `cfg.`。代码采用国际单位制，转速用 rpm，名称带 `Deg` 的角度用度。统计分箱、分位数、网格和绘图参数见 [model_post_config.m](model_post_config.m)。

| 几何及工况 | 默认值 | 含义 |
| --- | --- | --- |
| `rotor.machineType` | `'turbine'` | 涡轮，压气机或风扇选 `'compressor'` |
| `geometry.innerRadius` / `outerRadius` | 0.300 / 0.347 m | 轮盘外半径和机匣内半径 |
| `geometry.diskHeight` | 0.050 m | 轮盘轴向高度，端面位于 ±25 mm |
| `domain.inletX` / `outletX` | −0.025 / +0.025 m | 独立入口和出口，默认取轮盘端面，可向前后扩展 |
| `geometry.tipRadialClearance` | 0.0003 m | 安装后最外顶角到机匣的径向间隙 |
| `geometry.rootFragmentGap` | 0.000001 m | 残根与碎片断面之间的初始间隙 |
| `geometry.casingContactOffset` / `axialContactOffset` | 0 / 0 m | 机匣和出入口实际接触边界的外移量 |
| `blade.shape` | `'cuboid'` | 均匀密度长方体 |
| `blade.rootChord` / `thickness` | 0.030 / 0.005 m | 叶根弦长和厚度 |
| `blade.installationAngleDeg` | −15° | 整排安装角，可给标量或递增的两端值 |
| `blade.axialOffset` | 0 m | 叶根中心相对轮盘轴向中面的偏置 |
| `blade.pitchDeg` | 4° | 周向节距，须整除 360° |
| `fragment.spanRange` | [0.001, 0.045] m | 碎片从断面到叶尖的展长范围 |
| `material.density` | 8780 kg/m³ | 碎片质量范围为 1.317–59.265 g |
| `rotor.rpmRange` / `singleRpm` | [3000, 5000] / 5000 | 批量转速范围和指定工况转速 |
| `initial.relativeVelocity` / `relativeAngularVelocity` | 两个零向量 | 释放时随转子共同运动，无额外相对平动或自转 |
| `physics.gravity` | 9.80665 m/s² | 绝对系 −z 方向 |
| `physics.axialAeroAcceleration` | 0 m/s² | 作用在质心，正值向下游，负值向上游 |
| `physics.linearDamping` / `angularDamping` | 0 / 0 s⁻¹ | 相对平动速度和角动量的衰减率 |

| 接触及数值设置 | 默认值 | 含义 |
| --- | --- | --- |
| `contact.e` | 0 | 主模型固定为零，Stronge 法向恢复功为零 |
| `contact.muStatic` / `muDynamic` | 0.30 / 0.30 | 静、动摩擦系数，满足 0 ≤ 动摩擦系数 ≤ 静摩擦系数 |
| `contact.impulse.dpInitial` / `dpMin` / `dpMax` | 1e−4 / 1e−7 / 5e−3 N·s | 法向冲量步长，事件定位时可小于常规下限 |
| `contact.impulse.maxSteps` / `slipSpeedTol` | 20000 / 1e−10 m/s | 单次冲击步数上限和滑速判零容差 |
| `containment.thickness` / `K` / `Fs` | 0.005 m / 2.5 / 0.7 | 机匣厚度及经验判据系数 |
| `containment.staticShearStrength` / `dynamicStrengthFactor` | 650 MPa / 1.3 | 动态剪切强度由两者相乘得到 |
| `numerics.dt` / `endTime` | 1e−5 / 0.04 s | 时间步长和每组最长模拟时间 |
| `numerics.contactIterations` | 10 | 每一时间步内接触扫描次数上限 |
| `compute.mode` / `parallelThreshold` / `workers` | `'auto'` / 10 / 12 | 计算后端、并行阈值和进程数上限 |

设置安装角区间时，保持顶角间隙会改变实际叶高。当前同一叶片的六面受击网格要求目标尺寸一致。需要网格统计时，建议按安装角分别运行。只需比较轨迹和事件时可设 `cfg.output.postprocess = false`。

## 几何和速度约定

- 全局 +x 沿气流下游，初始叶高沿 +z。轮盘轴向中面为 x = 0。零安装角下，局部 x′ 沿弦向并指向 +x，y′ 沿厚度，z′ 沿叶高。安装角按右手规则绕径向轴旋转。
- 根部实体轴向占宽为 `c*abs(cosd(a)) + t*abs(sind(a))`。默认占宽约 30.272 mm，前后各余 9.864 mm。最外顶角半径为 346.7 mm，顶面高度约 346.643 mm。固定安装角时，展长改变断裂位置。
- `r_span` 从目标叶片原底面与轮盘圆柱相切的平面起算，沿展向增加。`R_cyl = hypot(y,z)` 从轴心起算。绘图时叶根向轮盘延伸，受击网格仍以原底面为零点。
- 默认转子角速度为 `Omega = [-rpm*2*pi/60; 0; 0]`。在转子基下，绝对质心速度为 `v + cross(Omega,pc)`，相对自转角速度为 `omegaAbsR - Omega`。机匣静止，转子系中其接触点速度为 `-cross(Omega,pC)`。
- 叶盆和叶背按机型及安装姿态确定并随碎片固连。默认涡轮 +y′ 为叶背淡黄，−y′ 为叶盆淡粉。压气机标记相反。断面红色，叶尖蓝色。该标记仅表示平板叶片的表面约定。

## 结果和终止条件

默认自动创建代码目录下的 `result/`。每项研究可单独设置 `cfg.output.directory`。重复使用目录会更新同名输出，并保留之前生成的其它目标文件夹。查阅本次受击对象时以本次 MAT 数据和 `blade_hits.log` 为准。

| 输出 | 内容 |
| --- | --- |
| `impact_events.mat` | 配置 `cfg`、几何 `geom`、设计点 `design`、样本数 `nSamples`、计算后端 `backend`、事件 `ALL`、各面或各叶片首次事件 `FIRST_ALL`、终止事件 `TERM` |
| `blade_hits.log` | 所有叶片位置的撞击次数、独立样本数和状态，包括零撞击位置及断叶位置 |
| `impact_data.xlsx` | 全部事件、首次事件、终止事件和分类统计 |
| `Blade_003/` 等 | 实际受击叶片的工作簿、六面网格统计、PNG、PDF 和可交互 FIG，未受击网格保持白色 |
| `Casing/`、`Disk/`、`Inlet/`、`Outlet/` | 有事件的目标对应的统计图和表格 |

MAT 保存由 `output.saveEvents` 控制。图表和工作簿只在批量模式开启后处理时生成。无事件时仍写入叶片日志。指定工况可同时开启 `output.showGeometry` 和 `output.exportVideo` 录制视频。

普通机匣和轮盘碰撞后继续计算。残根参与接触，受击统计中省略残根。入口和出口只记录穿越，无冲量。终止码 51 和 52 分别表示首个顶点越过入口和出口，200 表示触发机匣经验能量判据，300 表示首次撞上其它完整叶片。达到最大时间的样本没有额外的终止事件。

撞击前的 `K_translationAbs` 和 `K_rotationAbs` 分别为绝对系平动能和自转动能，单位 J。后缀 `Rel` 表示转子系。综合列 `KE` 对叶片和轮盘采用转子系，对机匣和出入口采用绝对系。旧字段 `KE_rot` 表示转子系总动能。跨目标比较时请使用同一参考系。

`beta_in` 和 `beta_contact` 分别由质心速度和接触点相对速度计算，取相对法向的锐角，范围为 0 至 π/2。叶面方位角 Φ 从 +x′ 朝 +r 计，范围为 [−π, π]。角度内部用 rad 表示，方向未定义时记为 `NaN`。网格概率 P 的分母为总样本数。条件高分位能量 Q 默认取 95% 分位数，风险量 R = P × Q，单位面积风险量 RA = R / 单元面积。

## 验证与适用范围

在项目根目录运行基础测试。图形测试和并行一致性测试分别使用 `Graphics`、`Parallel` 标签。运行全部测试可用 `runtests('tests')`，并行依赖缺失时对应测试会标记为未完成。输出写在临时目录中。

```matlab
report = runtests('tests', 'Tag', 'Core');
assertSuccess(report)
```

当前模型按离散时间步检测碎片顶点，可能遗漏边与边相交或快速穿越。冲量积分步数不能直接解释为贴壁时长。模型仅计算刚体运动，结构变形、应力和模态需另行计算。研究具体工况时应检查时间步和冲量步长的收敛性。

## 许可

本项目采用 [GNU GPL 第 3 版](LICENSE)（`GPL-3.0-only`），不提供担保。对外分发受本协议约束的修改版时，须按 GPLv3 授权，并根据协议条款提供相应源码。
