function results = run_model(cfg)
%RUN_MODEL Simulate a fixed case or a batch and return the event records.
% Use cfg = TurBID_config() to inspect or override the default settings.
% x 正向为轴向下游，z 为初始径向，y 补足右手坐标系。
% 本体零安装角轴 x'=弦向、y'=厚度方向、z'=展向。
% q 将本体基映射到转子基；v 为转子系质心速度；omegaAbsR 为绝对角速度的转子基分量。
% SPDX-License-Identifier: GPL-3.0-only
    if nargin < 1
        cfg = TurBID_config();
    end
    geom = derive_model_parameters(cfg);
    design = blade.sampleInputs(cfg,geom);
    nSamples = numel(design.rpm);
    chm = blade.makeChamberGeometry(cfg,geom);
    if ~isfolder(cfg.output.directory)
        [ok,message] = mkdir(cfg.output.directory);
        if ~ok
            error('blade:OutputDirectory','Cannot create output directory: %s',message);
        end
    end
    [backend,~] = blade.selectComputeBackend(cfg,nSamples);
    if cfg.output.verbose
        fprintf('Backend: %s | workers: %d | samples: %d. %s\n', ...
            backend.mode,backend.workers,nSamples,backend.reason);
    end
    if strcmp(backend.mode,'cpu')
        % One client-side representative geometry; workers never draw.
        if cfg.output.showGeometry
            preview = blade.singleSampleConfig(cfg,cfg.rotor.singleRpm, ...
                mean(cfg.fragment.spanRange),geom.singleAngleDeg);
            preview.numerics.endTime = 0;
            preview.output.showGeometry = true;
            run_model(preview);
        end
        ALL = blade.runSamplesOnCpu(cfg,design,backend.workers);
    else
        ALL = runSerial(cfg,geom,chm,design);
    end
    results = finishModel(cfg,geom,chm,ALL,nSamples,design,backend);
end

function ALL = runSerial(cfg,geom,chm,design)
    nSamples = numel(design.rpm);
    doBatch = cfg.run.batch;
    % Load once per serial run, outside the contact loop. In a process pool
    % each worker has its own copy. Do not serialize weights into event files.
    net = [];
    if strcmp(cfg.contact.restitutionModel,'resmlp')
        net = blade.loadRestitutionNetwork();
    end
    showGeometry = cfg.output.showGeometry;
    verbose = cfg.output.verbose;
    g = cfg.physics.gravity;
    axialAeroAcceleration = cfg.physics.axialAeroAcceleration;
    dt = cfg.numerics.dt;
    tEnd = cfg.numerics.endTime;
    cLin = cfg.physics.linearDamping;
    cAng = cfg.physics.angularDamping;
    nContactIter = cfg.numerics.contactIterations;
    rootFragmentGap = cfg.geometry.rootFragmentGap;
    rho = cfg.material.density;
    rootChord = cfg.blade.rootChord;
    thickness = cfg.blade.thickness;
    axialOffset = cfg.blade.axialOffset;

    containPE = struct('l',cfg.containment.thickness, 'K',cfg.containment.K, ...
        'Fs',cfg.containment.Fs, 'tau_s',cfg.containment.staticShearStrength, ...
        'tau_D',geom.dynamicShearStrength);

    renderStep = cfg.output.renderStep;
    fps = cfg.output.fps;
    mp4Name = fullfile(cfg.output.directory,cfg.output.videoName);
    enableVideoExport = ~doBatch && cfg.output.exportVideo && showGeometry;

    % 残根零安装角的包围盒。每个样本再按安装角构造 OBB。
    obs.xmin = axialOffset-rootChord/2;
    obs.xmax = axialOffset+rootChord/2;
    obs.ymin = -thickness/2;
    obs.ymax = thickness/2;
    obs.zmin = chm.Rin;
    obs.bladeNo = chm.releasedBladeNo;

    if showGeometry
        graphicsGuard = blade.configureGraphicsDefaults(); %#ok<NASGU>
        hFigure = figure('Color','w','Units','inches','Position',[1 1 8 6]);
        hAxes = axes(hFigure,'Box','on','BoxStyle','full','NextPlot','add', ...
            'Position',[0.12 0.14 0.76 0.72]);
        set(hFigure,'Renderer','opengl');
        if enableVideoExport
            vWriter = VideoWriter(mp4Name,'MPEG-4');
            vWriter.FrameRate = fps;
            vWriter.Quality = 95;
            open(vWriter);
            closeVideo = onCleanup(@() close(vWriter));
        end
    end

    ALL = [];
    hFragPatch = [];

    for s = 1:nSamples
        rpm = design.rpm(s);
        d = design.span(s);
        ang0_deg = design.angleDeg(s);

        bodyGeometry = blade.createBodyGeometry(cfg.blade.shape,[rootChord thickness d],rho);
        m = bodyGeometry.mass;
        Vb = bodyGeometry.verticesBody;
        Ibody = bodyGeometry.inertiaBody;
        surfaceIdentity = design.surfaceIdentity(s);
        if verbose
            fprintf('Sample %d/%d | rpm %.6g | span %.6g m | angle %.6g deg\n', ...
                s,nSamples,rpm,d,ang0_deg);
        end

        hz = 0.5*d;

        Omega = -rpm*2*pi/60;
        OmegaVec = [Omega; 0; 0];

        % casing relative angular velocity in rotor-attached frame:
        % if rotor frame rotates with OmegaVec, casing appears as -OmegaVec
        OmegaWallVec = -OmegaVec;

        % 同一个安装角驱动碎片、侧叶片面和残根。
        chm.installationAngleDeg = ang0_deg;
        chmRot = chamberRotation(chm,ang0_deg);

        % 安装后最外顶角保持给定径向间隙；同一安装角下，d 不改变顶面位置。
        z_top_fixed = blade.tipHeightAtAngle(rootChord, thickness, geom.tipRadius, ang0_deg);
        pc_z = z_top_fixed - hz;
        z_bot = pc_z - hz;

        % The remnant ends just below the fracture plane.
        obs_s = obs;
        obs_s.zmin = chm.Rin; % 固定叶根切平面，局部展向 r=0。
        obs_s.zmax = z_bot - rootFragmentGap;

        z_obsmax_limit = blade.tipHeightAtAngle(rootChord,thickness,chm.Rout,ang0_deg) - 1e-9;
        obs_s.zmax = min(obs_s.zmax, z_obsmax_limit);

        if obs_s.zmax <= obs_s.zmin + 1e-10
            obs_s.zmax = obs_s.zmin + 1e-6;
        end

        % 残根绕穿过轴向安装中心的径向轴旋转。
        cObs = [0.5*(obs_s.xmin+obs_s.xmax);
                0.5*(obs_s.ymin+obs_s.ymax);
                0.5*(obs_s.zmin+obs_s.zmax)];
        aP0_obs  = [axialOffset; 0; 0];
        aDir_obs = cObs - aP0_obs;
        if norm(aDir_obs) < 1e-12
            aDir_obs = [0;0;1];
        end
        aDir_obs = aDir_obs / norm(aDir_obs);

        Robs = blade.rotAxisAngle(aDir_obs, chmRot.ang_geo);

        obs_s.isOBB   = true;
        obs_s.center  = cObs;
        obs_s.half    = [0.5*(obs_s.xmax-obs_s.xmin);
                         0.5*(obs_s.ymax-obs_s.ymin);
                         0.5*(obs_s.zmax-obs_s.zmin)];
        obs_s.R       = Robs;        % local->world
        obs_s.axisP0  = aP0_obs;
        obs_s.axisDir = aDir_obs;
        obs_s.ang_geo = ang0_deg;

        % Initial pose and velocity in the rotor basis.
        pc = [axialOffset; 0; pc_z];

        % 同一个安装角同时用于碎片初始姿态与侧面/残根几何。
        ang0 = deg2rad(ang0_deg);
        q = [cos(ang0/2); 0; 0; sin(ang0/2)];

        v = cfg.initial.relativeVelocity(:);

        % 绝对角速度用转子基表达；自然释放时 omegaRel=0、omegaAbs=OmegaVec。
        omegaAbsR = OmegaVec + cfg.initial.relativeAngularVelocity(:);

        lastBounceFace = 0;

        % 旧 w/h/y0 仅用于旧输出兼容；新代码采用显式几何名称和 x0。
        r0 = hypot(pc(2),pc(3));
        ICmeta = struct('w',thickness,'h',rootChord,'d',d,'rpm',rpm,'r0',r0, ...
            'rootChord',rootChord,'thickness',thickness,'axialOffset',axialOffset, ...
            'x0',pc(1),'y0',pc(1),'ang_deg',ang0_deg,'installationAngleDeg',ang0_deg);
        ICmeta.machineType = surfaceIdentity.machineType;
        ICmeta.pressureSideSign = surfaceIdentity.pressureSideSign;
        ICmeta.backSideSign = surfaceIdentity.backSideSign;
        contactState = struct('OmegaWallVec',OmegaWallVec,'ICmeta',ICmeta, ...
            'chmRot',chmRot,'containPE',containPE,'restitutionNetwork',net);

        if showGeometry && (s==1 || cfg.output.showInitialEachSample)
            displayMesh = blade.fragmentDisplayGeometry(bodyGeometry,cfg.visual.fragmentAppearance,surfaceIdentity);
            cla(hAxes);
            drawAnnularDomain(hAxes,chm,chmRot,cfg.visual.chamberAppearance);

            rootDisplay = blade.rootDisplayBox(obs_s,chm.Rin);
            drawObstacleWireframe(hAxes,rootDisplay);
            drawObstaclePatch(hAxes,rootDisplay);

            configureGeometryAxes(hAxes,chm,chmRot);

            R0 = blade.quatToRotm(q);
            Vw0 = (R0 * displayMesh.verticesBody.').' + pc.';
            hFragPatch = patch('Faces',displayMesh.faces,'Vertices',Vw0, ...
                'FaceVertexCData',displayMesh.faceColors,'FaceColor','flat','FaceAlpha',1, ...
                'EdgeColor','k','LineWidth',0.5,'Parent',hAxes);

            blade.applyPlotStyle(hFigure);
            drawnow;
        end

        % Time integration
        N = floor(tEnd/dt) + 1;
        stopSample = false;

        for k = 2:N
            tNow = (k-1)*dt;

            % Midpoint RK2 (rotating frame)
            pc0    = pc;
            v0     = v;
            a1 = blade.accelerationInRotorFrame(pc0, v0, OmegaVec, tNow-dt, g, axialAeroAcceleration);

            pc_h    = pc0 + 0.5*dt * v0;
            v_h     = v0  + 0.5*dt * a1;
            a2 = blade.accelerationInRotorFrame(pc_h, v_h, OmegaVec, tNow-dt/2, g, axialAeroAcceleration);

            pc    = pc0 + dt * v_h;
            v     = v0  + dt * a2;
            v = v * exp(-cLin*dt);
            [q, omegaAbsR] = blade.advanceFreeRotation(q, omegaAbsR, Ibody, OmegaVec, dt, cAng);

            % contacts
            for it = 1:nContactIter
                [pc, v, q, omegaAbsR, evStep, lastBounceFace, stopNow] = ...
                    ResolveContactsImpulse_AnnularSector(pc, v, q, omegaAbsR, m, Ibody, chm, obs_s, Vb, ...
                        s, tNow, lastBounceFace, cfg.contact, contactState);
                if ~isempty(evStep)
                    ALL = [ALL; evStep(:)]; %#ok<AGROW>
                end
                if stopNow
                    stopSample = true;
                    break;
                end
            end

            if stopSample
                break;
            end

            if showGeometry && ~doBatch
                if mod(k, renderStep) == 0 || k==N
                    Rk = blade.quatToRotm(q);
                    Vwk = (Rk * displayMesh.verticesBody.').' + pc.';
                    if ~isempty(hFragPatch) && isvalid(hFragPatch)
                        hFragPatch.Vertices = Vwk;
                    end
                    drawnow;

                    if enableVideoExport
                        fr = getframe(hFigure);
                        writeVideo(vWriter, fr);
                    end
                end
            end
        end
    end

    if enableVideoExport
        clear closeVideo
        if verbose
            fprintf('Saved MP4: %s\n',mp4Name);
        end
    end
end

function results = finishModel(cfg,geom,chm,ALL,nSamples,design,backend)
% Shared aggregation/output for serial and process-worker execution.
    [FIRST_ALL,TERM] = buildFirstAndTerminal(ALL,nSamples);
    results = struct('config',cfg,'geometry',geom,'allEvents',ALL, ...
        'firstPerFace',FIRST_ALL,'terminalEvents',TERM,'nSamples',nSamples, ...
        'samples',design,'backend',backend);
    if cfg.output.saveEvents
        save(fullfile(cfg.output.directory,'impact_events.mat'), ...
            'cfg','geom','ALL','FIRST_ALL','TERM','nSamples','design','backend');
    end
    if cfg.run.batch && cfg.output.postprocess
        PostProcessAndSave_NoVel(ALL,FIRST_ALL,TERM,chm,cfg.output.directory,nSamples, ...
            struct(),chm.inletX,chm.outletX,cfg.post);
    elseif cfg.output.postprocess
        blade.writeRestitutionHistory(ALL,cfg.output.directory);
    end
    if cfg.output.verbose
        fprintf('DONE. backend=%s, workers=%d, samples=%d, outDir=%s\n', ...
            backend.mode,backend.workers,nSamples,cfg.output.directory);
    end
end

function [FIRST_ALL, TERM] = buildFirstAndTerminal(ALL, N_runs)

    if isempty(ALL)
        FIRST_ALL = struct([]);
        TERM      = struct([]);
        return;
    end

    FIRST_ALL = ALL([]);
    TERM      = ALL([]);

    % Every extant blade has its own first impact. Face IDs 3/4/9 classify
    % neighbours/other blades for compatibility, not the statistical target.
    faceList = [1 2 5 6 10 11 200];

    for sid = 1:N_runs
        Ei = ALL([ALL.sampleID] == sid);
        if isempty(Ei), continue; end

        % ===== 1) per-face first impact =====
        for f = 1:numel(faceList)
            fid = faceList(f);
            Eif = Ei([Ei.faceID] == fid);
            if isempty(Eif), continue; end

            [~,k] = min([Eif.t]);
            FIRST_ALL(end+1) = Eif(k); %#ok<AGROW>
        end

        isBladeImpact = ismember([Ei.faceID],[3 4 9]);
        if isfield(Ei,'eventKind')
            isBladeImpact = isBladeImpact & strcmp({Ei.eventKind},'impact');
        end
        Eb = Ei(isBladeImpact);
        if ~isempty(Eb)
            assert(isfield(Eb,'bladeNo'),'blade:MissingTargetBladeNumber', ...
                'Physical blade impacts must record their actual bladeNo.');
            numbers = [Eb.bladeNo];
            assert(all(isfinite(numbers) & numbers>=1 & numbers==floor(numbers)), ...
                'blade:MissingTargetBladeNumber','Every blade impact needs a valid bladeNo.');
            for number = unique(numbers)
                Eblade = Eb(numbers==number);
                [~,k] = min([Eblade.t]);
                FIRST_ALL(end+1) = Eblade(k); %#ok<AGROW>
            end
        end

        % ===== 2) terminal event =====
        if isfield(Ei,'termCode')
            tc = [Ei.termCode];
            Et = Ei(tc ~= 0);
        else
            Et = [];
        end

        if ~isempty(Et)
            [~,kt] = max([Et.t]);
            TERM(end+1) = Et(kt); %#ok<AGROW>
        end
    end
end

function state = chamberRotation(chm,angleDeg)
% 扇区方位 gamma=atan2(-y,z)，保持 Fwd./Foll. 的编号和转向。
    state = struct();
    state.ang_geo = deg2rad(angleDeg);
    state.Rout_eff = chm.Rout+chm.casingContactOffset;
    state.inletX = chm.domainExitPlanes(1);
    state.outletX = chm.domainExitPlanes(2);
    state.blades = blade.buildBladeRow(chm.rootChord,chm.thickness,chm.Rin, ...
        chm.tipRadius,angleDeg,chm.bladeAxialOffset,chm.degree);
    projectedChord = chm.rootChord*abs(cosd(angleDeg))+chm.thickness*abs(sind(angleDeg));
    state.trailingEdgeX = chm.bladeAxialOffset+projectedChord/2;
end

function configureGeometryAxes(ax,chm,state)
% 局部放大断叶与两片邻叶；视窗不改变完整360度物理运动域。
    vertices = zeros(0,3);
    for index = [-1 1]
        leaf = state.blades(find([state.blades.bladeIndex]==index,1));
        leaf = blade.rootDisplayBox(leaf,chm.Rin);
        vertices = [vertices;obstacleVerticesFaces(leaf)]; %#ok<AGROW>
    end
    % Include the full released slot (fragment plus remnant), independent of d.
    tipZ = blade.tipHeightAtAngle(chm.rootChord,chm.thickness,chm.tipRadius,chm.installationAngleDeg);
    central = struct('center',[chm.bladeAxialOffset;0;(chm.Rin+tipZ)/2], ...
        'half',[chm.rootChord;chm.thickness;tipZ-chm.Rin]/2, ...
        'R',blade.rotAxisAngle([0;0;1],deg2rad(chm.installationAngleDeg)));
    central = blade.rootDisplayBox(central,chm.Rin);
    vertices = [vertices;obstacleVerticesFaces(central)];
    lower = min(vertices,[],1);
    upper = max(vertices,[],1);
    upper(3) = max(upper(3),chm.Rout);
    padding = max(0.12*(upper-lower),[0.003 0.003 0.004]);
    limits = [lower-padding;upper+padding];
    set(ax,'NextPlot','add','XLim',limits(:,1).', ...
        'YLim',limits(:,2).','ZLim',limits(:,3).', ...
        'XGrid','off','YGrid','off','ZGrid','off', ...
        'XMinorGrid','off','YMinorGrid','off','ZMinorGrid','off', ...
        'FontName','Arial','TickLabelInterpreter','tex','FontSize',12, ...
        'Clipping','on','ClippingStyle','3dbox');
    ax.XTickMode = 'auto';
    ax.YTickMode = 'auto';
    ax.ZTickMode = 'auto';
    ax.XTickLabelRotation = 0;
    xlabel(ax,'x (m)','FontSize',15);
    ylabel(ax,'y (m)','FontSize',15);
    zlabel(ax,'z, initial radial (m)','FontSize',15);
    view(ax,[-55,20]);
    camtarget(ax,mean(limits,1));
    daspect(ax,[1 1 1]);
    axis(ax,'vis3d');
end

function drawAnnularDomain(ax,chm,state,appearance)
% 灰色轮盘与透明浅灰机匣曲面；由局部视窗裁剪显示。
    gamma = linspace(-pi,pi,361);
    [G,X] = meshgrid(gamma,[chm.xmin,chm.xmax]);
    surf(ax,X,-chm.Rin*sin(G),chm.Rin*cos(G), ...
        'FaceColor',appearance.diskColor,'FaceAlpha',appearance.diskAlpha, ...
        'EdgeColor','none','FaceLighting','none','Tag','disk_surface');
    [capGamma,capRadius] = meshgrid(gamma,[0,chm.Rin]);
    for x = [chm.xmin,chm.xmax]
        surf(ax,x*ones(size(capGamma)),-capRadius.*sin(capGamma),capRadius.*cos(capGamma), ...
            'FaceColor',appearance.diskColor,'FaceAlpha',appearance.diskAlpha, ...
            'EdgeColor','none','FaceLighting','none','Tag','disk_cap');
        plot3(ax,x*ones(size(gamma)),-chm.Rin*sin(gamma),chm.Rin*cos(gamma), ...
            'Color',[0.25 0.25 0.25],'LineWidth',0.8);
    end
    [casingGamma,casingX] = meshgrid(gamma,[chm.inletX,chm.outletX]);
    surf(ax,casingX,-chm.Rout*sin(casingGamma),chm.Rout*cos(casingGamma), ...
        'FaceColor',appearance.casingColor,'FaceAlpha',appearance.casingAlpha, ...
        'EdgeColor','none','FaceLighting','none','Tag','casing_surface');
    for x = [chm.inletX,chm.outletX]
        plot3(ax,x*ones(size(gamma)),-chm.Rout*sin(gamma),chm.Rout*cos(gamma), ...
            'Color',[0.45 0.45 0.45],'LineWidth',0.8,'Tag','casing_ring');
    end
    for theta = linspace(-pi,pi,13)
        plot3(ax,[chm.inletX,chm.outletX],-chm.Rout*sin(theta)*[1 1], ...
            chm.Rout*cos(theta)*[1 1],'Color',[0.65 0.65 0.65],'LineWidth',0.4);
    end
    for index = [-1 1]
        leaf = state.blades(find([state.blades.bladeIndex]==index,1));
        leaf = blade.rootDisplayBox(leaf,chm.Rin);
        [V,F] = obstacleVerticesFaces(leaf);
        if index == -1
            color = [0.2 0.45 0.8];
            name = sprintf('Blade %d (forward neighbour)',leaf.bladeNo);
        else
            color = [0.85 0.35 0.25];
            name = sprintf('Blade %d (following neighbour)',leaf.bladeNo);
        end
        patch('Faces',F,'Vertices',V,'FaceColor',color,'FaceAlpha',1, ...
            'EdgeColor',0.35*color,'LineWidth',0.7,'Parent',ax, ...
            'Tag','neighbour_blade','UserData',leaf.bladeNo,'DisplayName',name);
        text(ax,state.trailingEdgeX,leaf.center(2),leaf.center(3), ...
            sprintf(' %d',leaf.bladeNo),'Color',color,'FontSize',11, ...
            'FontWeight','bold','Tag','blade_number');
    end
end

function drawObstaclePatch(ax, obs)
    [V,F] = obstacleVerticesFaces(obs);
    patch('Faces',F,'Vertices',V,'FaceColor',[0.9 0.9 0.9], ...
        'FaceAlpha',1,'EdgeColor',[0.05 0.05 0.05], ...
        'LineWidth',0.6,'Parent',ax);
end

function drawObstacleWireframe(ax, obs)
    [V,~] = obstacleVerticesFaces(obs);
    E = [1 2;2 3;3 4;4 1; 5 6;6 7;7 8;8 5; 1 5;2 6;3 7;4 8];
    for i=1:size(E,1)
        p1 = V(E(i,1),:); p2 = V(E(i,2),:);
        plot3(ax, [p1(1) p2(1)], [p1(2) p2(2)], [p1(3) p2(3)], 'k-', 'LineWidth',1.0);
    end
end

function [V,F] = obstacleVerticesFaces(obs)
    F = [1 2 3 4; 5 6 7 8; 1 2 6 5; 2 3 7 6; 3 4 8 7; 4 1 5 8];

    if isfield(obs,'isOBB') && obs.isOBB
        c = obs.center(:);
        h = obs.half(:);
        R = obs.R;

        L = [ ...
            -h(1) -h(2) -h(3);
             h(1) -h(2) -h(3);
             h(1)  h(2) -h(3);
            -h(1)  h(2) -h(3);
            -h(1) -h(2)  h(3);
             h(1) -h(2)  h(3);
             h(1)  h(2)  h(3);
            -h(1)  h(2)  h(3) ];
        Vw = (R * L.').' + c.';
        V = Vw;
    else
        x1=obs.xmin; x2=obs.xmax;
        y1=obs.ymin; y2=obs.ymax;
        z1=obs.zmin; z2=obs.zmax;
        V = [ ...
            x1 y1 z1;
            x2 y1 z1;
            x2 y2 z1;
            x1 y2 z1;
            x1 y1 z2;
            x2 y1 z2;
            x2 y2 z2;
            x1 y2 z2];
    end
end
