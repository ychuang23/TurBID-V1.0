function geom = derive_model_parameters(cfg)
%DERIVE_MODEL_PARAMETERS 校验独立输入并推导几何、投影、间隙；不运行仿真。
% 全局 +x 沿气流，+z 沿初始叶高，y 按右手系；局部 x'弦长、y'厚度、z'展长。
% SPDX-License-Identifier: GPL-3.0-only
    g = cfg.geometry;
    b = cfg.blade;
    validatestring(b.shape, {'cuboid'});
    validatestring(cfg.rotor.machineType, {'turbine','compressor'});
    validateattributes(g.innerRadius, {'numeric'}, {'scalar','real','positive','finite'});
    validateattributes(g.outerRadius, {'numeric'}, {'scalar','real','>',g.innerRadius,'finite'});
    validateattributes(g.diskHeight, {'numeric'}, {'scalar','positive','finite'});
    validateattributes(g.tipRadialClearance, {'numeric'}, {'scalar','positive','finite','<',g.outerRadius-g.innerRadius});
    validateattributes(g.casingContactOffset, {'numeric'}, {'scalar','nonnegative','finite'});
    validateattributes(g.axialContactOffset, {'numeric'}, {'scalar','nonnegative','finite'});
    validateattributes(g.rootFragmentGap, {'numeric'}, {'scalar','nonnegative','finite'});
    validateattributes(b.rootChord, {'numeric'}, {'scalar','positive','finite'});
    validateattributes(b.thickness, {'numeric'}, {'scalar','positive','finite'});
    validateattributes(b.axialOffset, {'numeric'}, {'scalar','finite'});
    validateattributes(b.pitchDeg, {'numeric'}, {'scalar','>',0,'<',90,'finite'});
    geom.bladeSlotCount = round(360/b.pitchDeg);
    assert(abs(geom.bladeSlotCount*b.pitchDeg-360)<1e-9, 'blade:Pitch', ...
        '叶片节距应整除360度，以得到均匀完整的一圈叶片。');
    geom.remainingBladeCount = geom.bladeSlotCount-1;
    validateattributes(cfg.domain.inletX, {'numeric'}, {'scalar','finite','<=',-g.diskHeight/2});
    validateattributes(cfg.domain.outletX, {'numeric'}, {'scalar','finite','>=',g.diskHeight/2});
    validateattributes(b.installationAngleDeg, {'numeric'}, {'vector','real','finite','nonempty','nondecreasing'});
    assert(ismember(numel(b.installationAngleDeg),[1 2]), 'blade:AngleRange', ...
        '安装角输入为标量或 [min max]。');
    assert(all(abs(b.installationAngleDeg)<90), 'blade:AngleRange', ...
        '当前平面叶片模型要求安装角在 (-90,90) deg 内，使弦向 x'' 的轴向投影为正。');
    geom.installationAngleRangeDeg = [b.installationAngleDeg(1), b.installationAngleDeg(end)];
    geom.singleAngleDeg = mean(geom.installationAngleRangeDeg);
    validateattributes(cfg.fragment.spanRange, {'numeric'}, {'size',[1 2],'positive','finite','nondecreasing'});
    validateattributes(cfg.material.density, {'numeric'}, {'scalar','positive','finite'});
    validateattributes(cfg.rotor.rpmRange, {'numeric'}, {'size',[1 2],'positive','finite','nondecreasing'});
    validateattributes(cfg.rotor.singleRpm, {'numeric'}, {'scalar','positive','finite'});
    validateattributes(cfg.initial.relativeVelocity, {'numeric'}, {'numel',3,'real','finite'});
    validateattributes(cfg.initial.relativeAngularVelocity, {'numeric'}, {'numel',3,'real','finite'});
    validateattributes(cfg.physics.gravity, {'numeric'}, {'scalar','nonnegative','finite'});
    validateattributes(cfg.physics.axialAeroAcceleration, {'numeric'}, {'scalar','real','finite'});
    validateattributes(cfg.physics.linearDamping, {'numeric'}, {'scalar','nonnegative','finite'});
    validateattributes(cfg.physics.angularDamping, {'numeric'}, {'scalar','nonnegative','finite'});
    validateattributes(cfg.numerics.dt, {'numeric'}, {'scalar','positive','finite'});
    validateattributes(cfg.numerics.endTime, {'numeric'}, {'scalar','nonnegative','finite'});
    validateattributes(cfg.numerics.contactIterations, {'numeric'}, {'scalar','integer','positive'});
    validateattributes(cfg.run.nSamples, {'numeric'}, {'scalar','integer','positive'});
    validateattributes(cfg.run.seed, {'numeric'}, {'scalar','integer','nonnegative','finite'});
    validatestring(cfg.compute.mode, {'auto','serial','cpu'});
    validateattributes(cfg.compute.parallelThreshold, {'numeric'}, {'scalar','integer','nonnegative','finite'});
    validateattributes(cfg.compute.workers, {'numeric'}, {'scalar','integer','positive','finite'});
    model = cfg.contact.restitutionModel;
    assert(((ischar(model) && isrow(model)) || (isstring(model) && isscalar(model))) && ...
        any(strcmp(model,{'constant','resmlp'})), 'blade:RestitutionModel', ...
        'Choose ''resmlp'' or ''constant'' for cfg.contact.restitutionModel.');
    validateattributes(cfg.contact.e,{'numeric'},{'scalar','real','finite','>=',0,'<=',1});
    validateattributes(cfg.contact.muStatic, {'numeric'}, {'scalar','nonnegative','finite'});
    validateattributes(cfg.contact.muDynamic, {'numeric'}, {'scalar','nonnegative','finite'});
    assert(cfg.contact.muDynamic<=cfg.contact.muStatic, 'blade:Friction', 'muDynamic 应不大于 muStatic。');
    ip = cfg.contact.impulse;
    validateattributes(ip.dpMin, {'numeric'}, {'scalar','positive','finite'});
    validateattributes(ip.dpMax, {'numeric'}, {'scalar','>=',ip.dpMin,'finite'});
    validateattributes(ip.dpInitial, {'numeric'}, {'scalar','>=',ip.dpMin,'<=',ip.dpMax,'finite'});
    validateattributes(ip.maxSteps, {'numeric'}, {'scalar','integer','positive'});
    validateattributes(ip.slipSpeedTol, {'numeric'}, {'scalar','positive','finite'});
    validateattributes(ip.matrixRcondTol, {'numeric'}, {'scalar','>',0,'<',1,'finite'});
    validateattributes(ip.stepGrowth, {'numeric'}, {'scalar','>=',1,'finite'});
    validateattributes(ip.maxSlipDirectionChange, {'numeric'}, {'scalar','>',0,'<',pi/2,'finite'});
    validateattributes(ip.maxSlipDecreaseFraction, {'numeric'}, {'scalar','>',0,'<',1,'finite'});

    % 轴向和周向矩形投影在安装角区间上的极值。
    a = deg2rad(geom.installationAngleRangeDeg);
    k = floor(a(1)/pi)-1:ceil(a(2)/pi)+1;
    phiY = atan2(b.rootChord,b.thickness);
    phiX = atan2(b.thickness,b.rootChord);
    candidates = [a, k*pi+phiY, k*pi-phiY, k*pi+phiX, k*pi-phiX, k*pi, k*pi+pi/2];
    candidates = candidates(candidates>=a(1) & candidates<=a(2));
    chordProjection = b.rootChord*abs(cos(candidates));
    axialFootprint = chordProjection + b.thickness*abs(sin(candidates));
    geom.chordAxialProjectionRange = [min(chordProjection),max(chordProjection)];
    geom.rootAxialFootprintRange = [min(axialFootprint),max(axialFootprint)];
    geom.rootChordAxialProjection = b.rootChord*abs(cosd(geom.singleAngleDeg));
    geom.rootAxialFootprint = geom.rootChordAxialProjection+b.thickness*abs(sind(geom.singleAngleDeg));
    geom.rootAxialInterval = b.axialOffset+[-1 1]*geom.rootAxialFootprint/2;
    geom.upstreamRootGap = g.diskHeight/2+b.axialOffset-geom.rootAxialFootprint/2;
    geom.downstreamRootGap = g.diskHeight/2-b.axialOffset-geom.rootAxialFootprint/2;
    geom.trailingEdgeX = geom.rootAxialInterval(2);
    assert(abs(b.axialOffset)+max(axialFootprint)/2 <= g.diskHeight/2, ...
        'blade:AxialPlacement', '安装后叶根包络超出轮盘轴向高度，请调整偏置、弦长、厚度或安装角。');

    geom.tipRadius = g.outerRadius-g.tipRadialClearance;
    tipCandidates = blade.tipHeightAtAngle(b.rootChord,b.thickness,geom.tipRadius,rad2deg(candidates));
    geom.tipZRange = [min(tipCandidates),max(tipCandidates)];
    geom.rootBaseZRange = [g.innerRadius,g.innerRadius];
    geom.tipZ = blade.tipHeightAtAngle(b.rootChord,b.thickness,geom.tipRadius,geom.singleAngleDeg);
    geom.rootBaseZ = g.innerRadius; % 长方体底面与轮盘圆柱侧面相切的固定平面
    geom.spanGeometryLimit = geom.tipZRange(1)-g.innerRadius;
    geom.spanLimit = geom.spanGeometryLimit;
    assert(geom.spanLimit>0, 'blade:Geometry', '可用碎片高度必须为正。');
    assert(cfg.fragment.spanRange(2)<=geom.spanLimit, 'blade:SpanRange', ...
        '抽样长度上限 %.6g m 超过几何上限 %.6g m，请显式调整输入。', ...
        cfg.fragment.spanRange(2),geom.spanLimit);
    geom.casingContactRadius = g.outerRadius+g.casingContactOffset;
    geom.diskAxialPlanes = [-g.diskHeight/2,g.diskHeight/2];
    geom.domainAxialPlanes = [cfg.domain.inletX,cfg.domain.outletX];
    geom.domainExitPlanes = geom.domainAxialPlanes+[-1 1]*g.axialContactOffset;
    geom.massRange = b.rootChord*b.thickness*cfg.material.density*cfg.fragment.spanRange;
    geom.singleSpan = mean(cfg.fragment.spanRange);
    geom.dynamicShearStrength = cfg.containment.dynamicStrengthFactor*cfg.containment.staticShearStrength;
    geom.initialMaxTipRadius = geom.tipRadius;
    geom.initialNominalCasingGap = g.tipRadialClearance;
    geom.initialContactCasingGap = g.tipRadialClearance+g.casingContactOffset;
end
