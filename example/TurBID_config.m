function cfg = TurBID_config()
%TURBID_CONFIG Return simulation, contact, computation and output settings.
% Lengths in m, time in s, mass in kg. Fields ending in Deg use degrees.
% 只调用此函数不会运行仿真。派生几何见 derive_model_parameters(cfg)。
% SPDX-License-Identifier: GPL-3.0-only

    % 机型在这里选择；再根据转动方向和安装姿态映射叶盆/叶背。
    cfg.rotor.machineType = 'turbine';     % turbine 涡轮 / compressor 压气机（含风扇）

    cfg.run.batch = false;                % false: fixed example, true: Latin hypercube design
    cfg.run.nSamples = 1;                 % Batch size. One draw still uses lhsdesign.
    cfg.run.seed = 123;
    cfg.compute.mode = 'auto';             % auto / serial / cpu；CPU使用独立MATLAB进程
    cfg.compute.parallelThreshold = 10;    % auto：>10组CPU并行，<=10组串行
    cfg.compute.workers = 12;               % 可调并行进程数；已有过程池可复用

    cfg.geometry.innerRadius = 0.300;       % 轮盘外半径 Rin
    cfg.geometry.outerRadius = 0.347;       % 名义机匣内半径 Rout
    cfg.geometry.diskHeight = 0.050;        % 轮盘圆柱的轴向高度；x 范围 +/-25 mm
    cfg.geometry.tipRadialClearance = 3e-4; % 安装后的最外顶角到名义机匣的径向间隙 0.3 mm
    % 以下是接触边界的实际外移量，不是判定误差带，会改变碰撞位置。
    cfg.geometry.casingContactOffset = 0;   % 机匣接触半径相对名义半径的外移量
    cfg.geometry.axialContactOffset = 0;    % 入口和出口相对各自统计面的外移量
    cfg.geometry.rootFragmentGap = 1e-6;     % 残根顶面与碎片底面的初始 z 间隙

    cfg.blade.shape = 'cuboid';            % 当前仅实现长方体；复杂曲边叶片走独立几何接口
    cfg.blade.rootChord = 0.030;           % 局部 x' 弦长，零安装角时沿气流 +x
    cfg.blade.thickness = 0.005;           % 局部 y' 厚度
    cfg.blade.installationAngleDeg = -15;  % 绕初始 +z 右手转角；也可给 [min max] 抽样
    cfg.blade.axialOffset = 0;             % 叶根中心相对轮盘中间截面的 x 偏置
    cfg.blade.pitchDeg = 4;                % 周向叶片节距，默认一圈90个位置
    cfg.fragment.spanRange = [0.001 0.045]; % 断裂面到叶尖的展向长度范围
    cfg.material.density = 8.78e3;          % 均匀密度 kg/m^3

    % 全360度运动域。默认入口/出口等于盘端面，后续可独立扩展。
    cfg.domain.inletX = -cfg.geometry.diskHeight/2;
    cfg.domain.outletX = cfg.geometry.diskHeight/2;

    cfg.rotor.rpmRange = [3000 5000];
    cfg.rotor.singleRpm = 5000;
    % 全局 +x 是气流/下游方向；转轴过原点，Omega_x = -rpm*2*pi/60。
    cfg.initial.relativeVelocity = [0; 0; 0]; % 质心相对旋转系速度 m/s
    cfg.initial.relativeAngularVelocity = [0; 0; 0]; % rad/s，转子基分量；自然释放无额外自转
    % batch=false 时，展长和安装角采用区间中点，转速采用 singleRpm。
    % 安装角共同控制碎片、完整叶片和残根。

    cfg.physics.gravity = 9.80665;          % 绝对坐标系 -z 方向；旋转系分量随时间变换
    cfg.physics.axialAeroAcceleration = 0; % m/s^2，作用于质心；正值下游+x，负值上游-x
    cfg.physics.linearDamping = 0;         % 速度指数衰减率 1/s
    cfg.physics.angularDamping = 0;        % 角动量指数衰减率 1/s

    % The example evaluates the pretrained network BEFORE each solid impact.
    % Switch to 'constant' for a baseline with the same initial conditions.
    cfg.contact.restitutionModel = 'resmlp'; % 'resmlp' / 'constant'
    cfg.contact.e = 0;                     % Only used in 'constant' mode
    cfg.contact.muStatic = 0.30;
    cfg.contact.muDynamic = 0.30;
    cfg.contact.impulse.dpInitial = 1e-4;   % 法向冲量步长 N*s
    cfg.contact.impulse.dpMin = 1e-7;
    cfg.contact.impulse.dpMax = 5e-3;
    cfg.contact.impulse.maxSteps = 20000;
    cfg.contact.impulse.slipSpeedTol = 1e-10; % m/s
    cfg.contact.impulse.matrixRcondTol = 1e-10;
    cfg.contact.impulse.stepGrowth = 1.5;
    cfg.contact.impulse.maxSlipDirectionChange = 0.02; % rad/步，切向方向变化控制
    cfg.contact.impulse.maxSlipDecreaseFraction = 0.5; % 非共线滑速每步最大相对减幅

    cfg.numerics.dt = 1e-5;
    cfg.numerics.endTime = 0.04;
    cfg.numerics.contactIterations = 10;    % 每个时间步的接触修正次数

    cfg.containment.thickness = 0.005;      % 机匣厚度 m
    cfg.containment.K = 2.5;
    cfg.containment.Fs = 0.7;
    cfg.containment.staticShearStrength = 650e6; % Pa
    cfg.containment.dynamicStrengthFactor = 1.3;

    % 输出位置固定在代码目录下，避免随 MATLAB 当前目录漂移。
    cfg.output.directory = fullfile(fileparts(mfilename('fullpath')), 'result');
    cfg.output.verbose = true;
    cfg.output.showGeometry = false;        % Optional live view
    cfg.output.showInitialEachSample = true;
    cfg.output.postprocess = true;          % Fixed case: restitution history. Batch: full statistics.
    cfg.output.saveEvents = true;           % 保存完整事件和实际配置到 MAT
    cfg.output.exportVideo = false;         % 仅非批量模式有效
    cfg.output.renderStep = 20;
    cfg.output.fps = 120;
    cfg.output.videoName = 'Cuboid_annular_sector.mp4';

    % 碎片运动显示配色；受击统计图另用白底mesh着色。
    cfg.visual.fragmentAppearance.fracture = [1 0 0];       % 断面红色，优先于tip band
    cfg.visual.fragmentAppearance.tip = [0 0 1];            % 叶尖蓝色
    cfg.visual.fragmentAppearance.back = [1 0.96 0.70];     % 叶背/吸力面淡黄；正负面由机型及姿态决定
    cfg.visual.fragmentAppearance.pressure = [1 0.82 0.88];  % 叶盆/压力面淡粉；脱落后保持固连标识
    cfg.visual.fragmentAppearance.edge = [0.85 0.85 0.85];  % 弦向端面
    cfg.visual.fragmentAppearance.tipBandDepth = 0.005;     % 线状叶尖往-r方向5mm显示带

    % 初始局部几何：机匣透明浅灰，轮盘较深灰；alpha为不透明度。
    cfg.visual.chamberAppearance.casingColor = [0.75 0.75 0.75];
    cfg.visual.chamberAppearance.casingAlpha = 0.30;
    cfg.visual.chamberAppearance.diskColor = [0.45 0.45 0.45];
    cfg.visual.chamberAppearance.diskAlpha = 0.65;

    cfg.post = model_post_config();
end
