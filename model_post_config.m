function cfg = model_post_config()
%MODEL_POST_CONFIG 后处理统计设置。长度使用 m，能量使用 J，角度使用 rad。
% 修改分箱、分位数或最小计数会改变统计图，不改变动力学轨迹。
% SPDX-License-Identifier: GPL-3.0-only

    cfg.qLevel = 0.95;              % 图谱和一维能量曲线统一使用的分位数
    cfg.atlas.Mmin = 3;             % 风险标准化/分区所需最少事件数
    cfg.atlas.tauP = 0;             % 概率 Z 分数阈值
    cfg.atlas.tauQ = 0;             % 条件能量分位数 Z 分数阈值
    cfg.atlas.useRA = true;         % 输出单位面积风险

    % 非叶片二维分箱。圆柱面 u=gamma、v=x；端面 u=y、v=z。
    cfg.bins.atlas.rotor = struct('nU',48,'nV',32);
    cfg.bins.atlas.casing = struct('nU',48,'nV',32);
    cfg.bins.atlas.axialPlane = struct('nU',40,'nV',40);
    cfg.bins.atlas.diskCap = struct('nU',40,'nV',40);

    % 完整叶片六个实体面。三方向分别为弦向、厚度、展向。
    cfg.meshBins.chord = 30;
    cfg.meshBins.thickness = 8;
    cfg.meshBins.span = 32;
    cfg.meshIncludeIncidence = true;
    cfg.meshImageDpi = 300;

    % 一维分箱。
    cfg.bins.profile.casing_gamma = 60;
    cfg.bins.profile.casing_x = 40;

    % 机匣一维条件能量曲线。
    cfg.profile.nMinCasing = 8;
    cfg.profile.doSmooth = false;   % 仅作用于机匣一维条件能量曲线
    cfg.profile.smoothSpan = 5;

    cfg.fit.coverage = 0.95;        % 二维高斯假设下的协方差椭圆覆盖率
    cfg.fit.minSamples = 5;
    cfg.attitudeBins = 30;
    cfg.ccdfPoints = 250;           % CCDF 能量阈值采样点数
end
