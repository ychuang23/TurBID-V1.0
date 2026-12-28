function checkModel(outputDir)
%CHECKMODEL Configuration, reference frames and one serial integration step.
% SPDX-License-Identifier: GPL-3.0-only
    cfg = TurBID_config();
    geom = derive_model_parameters(cfg);
    assert(abs(geom.casingContactRadius-0.347) < 1e-14);
    assert(norm(geom.diskAxialPlanes-[-0.025 0.025]) < 1e-14);
    assert(norm(geom.domainExitPlanes-[-0.025 0.025]) < 1e-14);
    assert(geom.bladeSlotCount==90 && geom.remainingBladeCount==89);
    assert(geom.rootBaseZ==cfg.geometry.innerRadius);
    assert(norm(geom.massRange-[0.001317 0.059265]) < 1e-14);
    assert(abs(geom.initialNominalCasingGap-0.0003) < 1e-14);
    assert(abs(geom.rootAxialFootprint-(0.03*cosd(15)+0.005*sind(15))) < 1e-14);
    assert(abs(geom.rootChordAxialProjection-0.03*cosd(15)) < 1e-14);
    offsetCfg = cfg;
    offsetCfg.blade.axialOffset = 0.002;
    offsetGeom = derive_model_parameters(offsetCfg);
    assert(abs(mean(offsetGeom.rootAxialInterval)-0.002) < 1e-14);
    assert(abs(offsetGeom.upstreamRootGap-offsetGeom.downstreamRootGap-0.004) < 1e-14);
    extendedCfg = cfg;
    extendedCfg.domain.inletX = -0.04;
    extendedCfg.domain.outletX = 0.08;
    extendedGeom = derive_model_parameters(extendedCfg);
    assert(norm(extendedGeom.diskAxialPlanes-[-0.025 0.025]) < 1e-14);
    assert(norm(extendedGeom.domainExitPlanes-[-0.04 0.08]) < 1e-14);

    % 检查真实安装顶角，而不只是检验配置值。
    for angleDeg = [-45 -15 0 25 45]
        a = deg2rad(angleDeg);
        tipZ = blade.tipHeightAtAngle(cfg.blade.rootChord,cfg.blade.thickness,geom.tipRadius,angleDeg);
        R = blade.rotAxisAngle([0;0;1],a);
        xy = 0.5*[-cfg.blade.rootChord,-cfg.blade.thickness; cfg.blade.rootChord,-cfg.blade.thickness; ...
                   cfg.blade.rootChord, cfg.blade.thickness; -cfg.blade.rootChord,cfg.blade.thickness];
        corners = R*[xy.'; zeros(1,4)];
        corners(3,:) = tipZ;
        radius = hypot(corners(2,:),corners(3,:));
        assert(abs(cfg.geometry.outerRadius-max(radius)-0.0003) < 1e-14);
    end
    fixedCfg = cfg;
    fixedCfg.fragment.spanRange = [0.020 0.020];
    derive_model_parameters(fixedCfg); % 固定长度工况合法
    invalidCfg = cfg;
    invalidCfg.fragment.spanRange(2) = 0.1;
    rejected = false;
    try
        derive_model_parameters(invalidCfg);
    catch ME
        rejected = strcmp(ME.identifier,'blade:SpanRange');
    end
    assert(rejected, '超出几何的抽样范围未被拒绝。');

    % 绝对重力固定：把旋转系中计算的重力转回绝对系。
    Omega = [-100;0;0];
    probeP = [0.01;0.02;0.33];
    probeV = [1;2;3];
    baseA = blade.accelerationInRotorFrame(probeP,probeV,Omega,0.004,cfg.physics.gravity,0);
    plusA = blade.accelerationInRotorFrame(probeP,probeV,Omega,0.004,cfg.physics.gravity,2.5);
    minusA = blade.accelerationInRotorFrame(probeP,probeV,Omega,0.004,cfg.physics.gravity,-2.5);
    assert(norm(plusA-baseA-[2.5;0;0]) < 1e-12);
    assert(norm(minusA-baseA-[-2.5;0;0]) < 1e-12);
    for time = [0 0.003 0.010]
        gR = blade.accelerationInRotorFrame(zeros(3,1),zeros(3,1),Omega,time,cfg.physics.gravity);
        gI = blade.rotAxisAngle(Omega,norm(Omega)*time)*gR;
        assert(norm(gI-[0;0;-cfg.physics.gravity]) < 1e-12);
    end
    % 在绝对系解析抛物运动下，旋转系RK2的位置误差应二阶收敛。
    dtValues = [1e-4 5e-5 2.5e-5];
    errorValues = zeros(1,3);
    p0 = [0;0;0.33];
    endTime = 0.003;
    for j = 1:numel(dtValues)
        dt = dtValues(j);
        pc = p0;
        vR = zeros(3,1);
        for k = 1:round(endTime/dt)
            time = (k-1)*dt;
            a1 = blade.accelerationInRotorFrame(pc,vR,Omega,time,cfg.physics.gravity);
            ph = pc+dt*vR/2;
            vh = vR+dt*a1/2;
            a2 = blade.accelerationInRotorFrame(ph,vh,Omega,time+dt/2,cfg.physics.gravity);
            pc = pc+dt*vh;
            vR = vR+dt*a2;
        end
        pI = p0+cross(Omega,p0)*endTime+[0;0;-cfg.physics.gravity]*endTime^2/2;
        expected = blade.rotAxisAngle(Omega,-norm(Omega)*endTime)*pI;
        errorValues(j) = norm(pc-expected);
    end
    assert(all(errorValues(1:2)./errorValues(2:3) > 3.8));

    % 一个时间步仅验证主流程调用衔接，不生成轨迹统计或正式结果文件。
    cfg.run.batch = false;
    cfg.compute.mode = 'serial';
    cfg.numerics.endTime = cfg.numerics.dt;
    cfg.output.showGeometry = false;
    cfg.output.exportVideo = false;
    cfg.output.postprocess = false;
    cfg.output.saveEvents = false;
    cfg.output.verbose = false;
    cfg.output.directory = outputDir;
    global OmegaWallVec ICmeta chmRot containPE
    previous = {OmegaWallVec,ICmeta,chmRot,containPE};
    restoreState = onCleanup(@() restoreGlobals(previous)); %#ok<NASGU>
    state = rng;
    result = run_model(cfg);
    assert(result.nSamples == 1 && isempty(result.allEvents));
    assert(isequaln({OmegaWallVec,ICmeta,chmRot,containPE},previous), ...
        'The solver changed the calling session''s legacy contact data.');
    assert(isequal(rng,state),'The solver changed the random generator state.');
end

function restoreGlobals(previous)
    global OmegaWallVec ICmeta chmRot containPE
    [OmegaWallVec,ICmeta,chmRot,containPE] = deal(previous{:});
end
