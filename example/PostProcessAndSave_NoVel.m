function PostProcessAndSave_NoVel(ALL, FIRST_ALL, TERM, chm, outDir, N_runs, st, axialMin, axialMax, postCfg) %#ok<INUSD>
%POSTPROCESSANDSAVE_NOVEL Output each actually struck physical blade separately.
% Blade numbering is user-facing bladeNo; faceID remains a surface/category detail.
% Unhit and released slots appear only in blade_hits.log, never in blade figures.
% SPDX-License-Identifier: GPL-3.0-only
    if nargin<10, postCfg=model_post_config(); end
    graphicsGuard = blade.configureGraphicsDefaults(); %#ok<NASGU>
    validatePostConfig(postCfg);
    if ~isfolder(outDir), mkdir(outDir); end
    % These objects remain internal physics only; they are not output statistics.
    if ~isempty(ALL), ALL=ALL(~ismember([ALL.faceID],[7 8 31 32 33 34])); end
    if ~isempty(FIRST_ALL), FIRST_ALL=FIRST_ALL(~ismember([FIRST_ALL.faceID],[7 8 31 32 33 34])); end
    if ~isempty(TERM), TERM=TERM(~ismember([TERM.faceID],[7 8 31 32 33 34])); end
    plan=blade.buildOutputPlan(ALL,chm);
    blade.writeObjectEventTables(ALL,plan,outDir);
    if isempty(ALL)
        warning('No events recorded. All blade slots were written to blade_hits.log.');
        return;
    end
    faceNames=containers.Map('KeyType','double','ValueType','char');
    ids=[1 2 3 4 5 6 7 8 9 10 11 31 32 33 34 200];
    names={'Disk cylinder','Casing','Nearest blade 1','Nearest blade 3','Inlet','Outlet', ...
        'Root remnant','Trailing edge','Other physical blade','Disk upstream cap','Disk downstream cap', ...
        'Internal gap 1','Internal gap 2','Internal gap 3','Internal gap 4','Containment failure'};
    for k=1:numel(ids), faceNames(ids(k))=names{k}; end
    writeEventsToExcel2(ALL,FIRST_ALL,TERM,fullfile(outDir,'impact_data.xlsx'));
    plotMainGroupCounts(blade.eventGroupSummary(ALL),outDir);
    for k=1:numel(plan.objects)
        obj=plan.objects(k);
        folder=fullfile(outDir,obj.key);
        Eall=ALL(obj.eventIndices);
        Efirst=ALL(obj.firstIndices);
        if isfinite(obj.bladeNo)
            mesh=blade.buildBladeImpactMesh(Efirst,N_runs,postCfg,chm);
            blade.renderBladeImpactMesh(mesh,postCfg,folder);
            save(fullfile(folder,[obj.key '_mesh_statistics.mat']),'mesh');
            centers=mesh.cellCenterLocal;
            cells=table(mesh.surfaceAxis,mesh.surfaceSign,centers(:,1),centers(:,2),centers(:,3)+mesh.half(3), ...
                mesh.area,mesh.count,mesh.P,mesh.meanKE,mesh.Qhi,mesh.R,mesh.RA,mesh.betaMean,mesh.phiMean, ...
                'VariableNames',{'surfaceAxis','surfaceSign','chord_s','thicknessCoordinate','r_span', ...
                'area','count','P','meanKE','Qhi','R','RA','betaMean','phiMean'});
            writetable(cells,fullfile(folder,[obj.key '_events.xlsx']), ...
                'Sheet','CELL_STATISTICS','WriteMode','overwritesheet');
            continue;
        end
        plotObjectEvents(Efirst,obj,chm,postCfg,folder,N_runs,faceNames);
        plotObjectEnergyCCDF(Efirst,Eall,obj.label,folder,postCfg.ccdfPoints);
        if obj.faceID==0
            % The disk is one physical object; preserve its cylindrical/cap detail.
            for fid=[1 10 11]
                part=Eall([Eall.faceID]==fid);
                if isempty(part), continue; end
                sub=obj; sub.key=sprintf('Disk_face_%d',fid); sub.label=faceNames(fid); sub.faceID=fid;
                plotObjectEvents(firstPerSample(part),sub,chm,postCfg,folder,N_runs,faceNames);
            end
        end
    end
    fprintf('Object statistics saved to: %s\n',outDir);
end

function Efirst=firstPerSample(E)
    indices=[];
    for sid=unique([E.sampleID])
        candidates=find([E.sampleID]==sid);
        [~,j]=min([E(candidates).t]);
        indices(end+1)=candidates(j); %#ok<AGROW>
    end
    Efirst=E(indices);
end

function plotObjectEvents(E,obj,chm,cfg,outDir,N_runs,faceNames)
    tag=obj.key; fid=obj.faceID;
    if fid==0
        plotScatter3Color_KE(E,[obj.label ': first event'],outDir,[tag '_first_energy']);
        plotPrevFaceScatter(E,[obj.label ': previous solid surface'],outDir,[tag '_previous'],faceNames);
        return;
    elseif ismember(fid,[1 2 200])
        % The disk cylinder uses physical disk bounds, the casing uses the domain.
        plotChm=chm;
        if fid==1, plotChm.inletX=chm.xmin; plotChm.outletX=chm.xmax; end
        plotCasingGammaX_KE(E,[obj.label ': first event'],outDir,[tag '_first_energy'],plotChm);
        plotCasingGammaX_PrevFace(E,[obj.label ': previous solid surface'],outDir,[tag '_previous'],plotChm,faceNames);
    elseif ismember(fid,[5 6 10 11])
        plotYZPlane2D_KE(E,[obj.label ': first event'],outDir,[tag '_first_energy_yz']);
        plotYZPlane2D_PrevFace(E,[obj.label ': previous solid surface'],outDir,[tag '_previous_yz'],faceNames);
    else
        error('blade:OutputFace','Unsupported non-blade output face %d.',fid);
    end
    [u,v,KE,info]=blade.eventSurfaceCoordinates(E,fid,chm);
    [beta,phi,ok]=blade.eventIncidence(E,fid,chm); beta(~ok)=NaN; phi(~ok)=NaN;
    switch fid
        case 1, bins=cfg.bins.atlas.rotor;
        case {2,200}, bins=cfg.bins.atlas.casing;
        case {5,6}, bins=cfg.bins.atlas.axialPlane;
        case {10,11}, bins=cfg.bins.atlas.diskCap;
        otherwise, error('blade:OutputFace','Unsupported output face %d.',fid);
    end
    atlasCfg=cfg.atlas; atlasCfg.qLevel=cfg.qLevel; atlasCfg.nU=bins.nU; atlasCfg.nV=bins.nV;
    atlas=buildRiskAtlas_FirstOnly(u,v,KE,beta,phi,[E.sampleID],N_runs,info,atlasCfg);
    plotAtlasMapsPerFace(atlas,obj.label,outDir,[tag '_atlas']);
    plotAtlasZoningPerFace(atlas,obj.label,outDir,[tag '_zoning']);
    plotAtlasIncidencePerFace(atlas,obj.label,outDir,[tag '_incidence']);
    plotFirstImpactDistributionFit(u,v,obj.label,info,outDir,[tag '_fit'],cfg.fit);
    plotFirstImpactAttitude(E,obj.label,outDir,[tag '_attitude'],cfg.attitudeBins);
    cfg1D=cfg.profile; cfg1D.qLevel=cfg.qLevel; cfg1D.binCfg=cfg.bins.profile;
    if ismember(fid,[2 200])
        comparison.casing.fids=[2 200];
        plotMarginal1D_Rout_gamma_x(E,chm,comparison,cfg1D,outDir);
        plotEnergyProfile1D_Rout_gamma_x(E,chm,comparison,cfg1D,outDir);
    end
end

function plotObjectEnergyCCDF(Efirst,Eall,label,outDir,nPoints)
    first=energyFromEvents(Efirst); allEvents=energyFromEvents(Eall);
    values=[first(:);allEvents(:)]; values=values(isfinite(values));
    if isempty(values), return; end
    thresholds=linspace(0,max(max(values),eps),nPoints);
    figure('Visible','off'); setFig8x6();
    semilogy(thresholds,ccdf_from_samples(first,thresholds),'LineWidth',2); hold on;
    semilogy(thresholds,ccdf_from_samples(allEvents,thresholds),'--','LineWidth',2);
    xlabel('E_0 (J)'); ylabel('Pr(E > E_0)'); title([label ': event energy CCDF']);
    legend('First per sample','All events','Location','northeast'); grid off;
    saveFig(outDir,'energy_ccdf_first_vs_all');
end

% ===================== plotting utilities =====================
function setFig8x6()
    set(gcf,'Visible','off','Color','w','Units','inches','Position',[1 1 8 6],'ToolBar','none','MenuBar','none');
end

function setFig12x9()
    set(gcf,'Visible','off','Color','w','Units','inches','Position',[1 1 12 9],'ToolBar','none','MenuBar','none');
end

function saveFig(outDir, baseName)
    blade.saveStyledFigure(gcf,fullfile(outDir,baseName),300);
    close(gcf);
end

function plotScatter3Color_KE(E, ttl, outDir, baseName)
    figure('Visible','off'); setFig12x9();
    if isempty(E)
        title([ttl ' (empty)']); grid off; axis equal;
        xlabel('x (m)'); ylabel('y (m)'); zlabel('z (m)');
        saveFig(outDir, baseName); return;
    end
    x=[E.x]; y=[E.y]; z=[E.z]; KE=[E.KE];
    scatter3(x,y,z,24,KE,'filled');
    grid on; axis equal;
    xlabel('x (m)'); ylabel('y (m)'); zlabel('z (m)');
    title(ttl);
    cb=colorbar; cb.Label.String='E_k (J)';
    cb.Position(1) = cb.Position(1) + 0.035;
    set(gca,'LooseInset',get(gca,'TightInset'));
    saveFig(outDir, baseName);
end

function plotPrevFaceScatter(E, ttl, outDir, baseName, faceNames)

    figure('Visible','off'); setFig12x9();
    if isempty(E)
        title([ttl ' (empty)']); grid off; axis equal;
        xlabel('x (m)'); ylabel('y (m)'); zlabel('z (m)');
        saveFig(outDir, baseName); return;
    end
    x=[E.x]; y=[E.y]; z=[E.z];
    prev=[E.prevFaceID];

    [idx,cmap,prevLabels] = previousFacePalette(prev,faceNames);

    scatter3(x,y,z,24,idx,'filled');
    colormap(cmap);
    caxis([1 size(cmap,1)]);
    cb=colorbar;
    cb.Ticks = 1:numel(prevLabels);
    cb.TickLabels = prevLabels;

    grid on; axis equal;
    xlabel('x (m)'); ylabel('y (m)'); zlabel('z (m)');
    title(ttl);
    saveFig(outDir, baseName);
end

function plotYZPlane2D_KE(E, ttl, outDir, baseName)
    figure('Visible','off'); setFig8x6();

    if isempty(E)
        title([ttl ' (empty)']); grid off;
        xlabel('y (m)'); ylabel('z (m)');
        axis equal; axis tight;
        saveFig(outDir, baseName);
        return;
    end

    y  = [E.y];
    z  = [E.z];
    KE = [E.KE];

    scatter(y, z, 24, KE, 'filled');
    grid off; axis equal; axis tight;
    xlabel('y (m)'); ylabel('z (m)');
    title(ttl);

    cb = colorbar;
    cb.Label.String = 'E_k (J)';

    ax = gca;
    ax.Position(3) = ax.Position(3) - 0.06;
    ax.Position(1) = ax.Position(1) + 0.03;
    set(gca,'LooseInset',get(gca,'TightInset'))

    cb = colorbar;
    cb.Position(1) = cb.Position(1) + 0.04;
    cb.Position(3) = 0.02;

    title(ttl,'FontSize',18,'FontWeight','normal')
    ax.XAxis.Exponent = 0;

    saveFig(outDir, baseName);
end

function plotYZPlane2D_PrevFace(E, ttl, outDir, baseName, faceNames)

    figure('Visible','off'); setFig8x6();

    if isempty(E)
        title([ttl ' (empty)']); grid off;
        xlabel('y (m)'); ylabel('z (m)');
        axis equal; axis tight;
        saveFig(outDir, baseName);
        return;
    end

    y = [E.y];
    z = [E.z];
    prev = [E.prevFaceID];

    [idx,cmap,prevLabels] = previousFacePalette(prev,faceNames);

    scatter(y, z, 24, idx, 'filled');
    colormap(cmap);
    caxis([1 size(cmap,1)]);

    ax = gca;
    ax.Position(3) = ax.Position(3) - 0.06;
    ax.Position(1) = ax.Position(1) + 0.03;
    set(gca,'LooseInset',get(gca,'TightInset'))

    cb = colorbar;
    cb.Ticks = 1:numel(prevLabels);
    cb.TickLabels = prevLabels;
    cb.Position(1) = cb.Position(1) + 0.04;
    cb.Position(3) = 0.02;

    title(ttl,'FontSize',18,'FontWeight','normal')
    ax.XAxis.Exponent = 0;

    grid off; axis equal; axis tight;
    xlabel('y (m)'); ylabel('z (m)');
    title(ttl);

    saveFig(outDir, baseName);
end

% ===================== excel =====================
function writeEventsToExcel2(ALL, FIRST_ALL, TERM, xlsxName)
    T_all   = events2table_basic(ALL);
    T_first = events2table_basic(FIRST_ALL);
    T_term  = events2table_basic(TERM);

    % Clear each managed sheet so shorter runs cannot leave stale rows.
    writetable(T_all,   xlsxName, 'Sheet', 'ALL_EVENTS', 'WriteMode','overwritesheet');
    writetable(T_first, xlsxName, 'Sheet', 'FIRST_PER_FACE', 'WriteMode','overwritesheet');
    writetable(T_term,  xlsxName, 'Sheet', 'TERMINAL_EVENTS', 'WriteMode','overwritesheet');
    [groupSummary,firstPerGroup]=blade.eventGroupSummary(ALL);
    writetable(groupSummary,xlsxName,'Sheet','COUNTGROUP','WriteMode','overwritesheet');
    writetable(firstPerGroup,xlsxName,'Sheet','FIRST_PER_GROUP','WriteMode','overwritesheet');

    if ~isempty(T_all)
        u = unique(T_all.faceID);
        cnt = zeros(size(u));
        for i=1:numel(u)
            cnt(i)=sum(T_all.faceID==u(i));
        end
        Tc = table(u, cnt, 'VariableNames',{'faceID','count'});
        writetable(Tc, xlsxName, 'Sheet', 'COUNTS','WriteMode','overwritesheet');
    end
end

function T = events2table_basic(E)
    T = blade.eventsToTable(E, 'basic');
end

function plotMainGroupCounts(summary,outDir)
    blade.renderEventGroupCounts(summary,outDir);
end

function atlas = buildRiskAtlas_FirstOnly(u, v, KE, beta, phi, sampleID, N_runs, info, cfg)
    uEdges = linspace(info.uRange(1), info.uRange(2), cfg.nU+1);
    vEdges = linspace(info.vRange(1), info.vRange(2), cfg.nV+1);
    du = diff(uEdges(1:2));
    dv = diff(vEdges(1:2));

    [~,~,iu] = histcounts(u, uEdges);
    [~,~,iv] = histcounts(v, vEdges);

    valid = (iu>=1 & iu<=cfg.nU & iv>=1 & iv<=cfg.nV);

    iu = iu(valid); iv = iv(valid);
    KEv   = KE(valid);
    sid   = sampleID(valid);

    betav = beta(valid);
    phiv  = phi(valid);

    Nbin = zeros(cfg.nV, cfg.nU);
    Mbin = zeros(cfg.nV, cfg.nU);
    sumE = zeros(cfg.nV, cfg.nU);
    listE = cell(cfg.nV, cfg.nU);

    listB = cell(cfg.nV, cfg.nU);
    sumCos = zeros(cfg.nV, cfg.nU);
    sumSin = zeros(cfg.nV, cfg.nU);
    cntPhi = zeros(cfg.nV, cfg.nU);

    for k=1:numel(KEv)
        jj = iv(k); ii = iu(k);
        Mbin(jj,ii) = Mbin(jj,ii) + 1;
        sumE(jj,ii) = sumE(jj,ii) + KEv(k);
        listE{jj,ii}(end+1) = KEv(k); %#ok<AGROW>

        if isfinite(betav(k))
            listB{jj,ii}(end+1) = betav(k); %#ok<AGROW>
        end
        if isfinite(phiv(k))
            sumCos(jj,ii) = sumCos(jj,ii) + cos(phiv(k));
            sumSin(jj,ii) = sumSin(jj,ii) + sin(phiv(k));
            cntPhi(jj,ii) = cntPhi(jj,ii) + 1;
        end
    end

    if ~isempty(sid)
        key = (iv-1)*cfg.nU + iu;
        uk = unique(key);
        for t=1:numel(uk)
            k0 = uk(t);
            mask = (key == k0);
            jj = floor((k0-1)/cfg.nU)+1;
            ii = mod((k0-1),cfg.nU)+1;
            Nbin(jj,ii) = numel(unique(sid(mask)));
        end
    end

    P = Nbin / max(N_runs,1);

    Ebar = nan(cfg.nV, cfg.nU);
    Qhi  = nan(cfg.nV, cfg.nU);

    for jj=1:cfg.nV
        for ii=1:cfg.nU
            if Mbin(jj,ii)>0
                Ebar(jj,ii) = sumE(jj,ii)/Mbin(jj,ii);
                Qhi(jj,ii)  = quantileSafe(listE{jj,ii}, cfg.qLevel);
            end
        end
    end

    R = P .* Qhi;

    Aij = ones(cfg.nV, cfg.nU) * (du*dv);
    if strcmp(info.surfaceType,'cylinder')
        Aij = info.Rref * (du * dv);
    end

    if cfg.useRA
        RA = R ./ max(Aij,1e-18);
    else
        RA = [];
    end

    validMask = (Mbin >= cfg.Mmin) & isfinite(Qhi) & isfinite(R) & isfinite(P);

    [ZP, muP, sgP] = zscoreField(P, validMask);
    [ZQ, muQ, sgQ] = zscoreField(Qhi, validMask);
    [ZR, muR, sgR] = zscoreField(R, validMask);

    zone = zeros(cfg.nV, cfg.nU);
    zone( validMask & (ZP>=cfg.tauP) & (ZQ< cfg.tauQ) ) = 1;
    zone( validMask & (ZP< cfg.tauP) & (ZQ>=cfg.tauQ) ) = 2;
    zone( validMask & (ZP>=cfg.tauP) & (ZQ>=cfg.tauQ) ) = 3;

    betaMean = nan(cfg.nV, cfg.nU);
    betaMed  = nan(cfg.nV, cfg.nU);
    phiBar   = nan(cfg.nV, cfg.nU);
    Rdir     = nan(cfg.nV, cfg.nU);

    for jj=1:cfg.nV
        for ii=1:cfg.nU
            if ~isempty(listB{jj,ii})
                bb = listB{jj,ii}(:);
                betaMean(jj,ii) = mean(bb,'omitnan');
                betaMed(jj,ii)  = median(bb,'omitnan');
            end
            if cntPhi(jj,ii) > 0
                c = sumCos(jj,ii) / cntPhi(jj,ii);
                s = sumSin(jj,ii) / cntPhi(jj,ii);
                phiBar(jj,ii) = atan2(s, c);
                Rdir(jj,ii)   = sqrt(c*c + s*s);
            end
        end
    end

    atlas = struct();
    atlas.uEdges = uEdges; atlas.vEdges = vEdges;
    atlas.uCenters = 0.5*(uEdges(1:end-1)+uEdges(2:end));
    atlas.vCenters = 0.5*(vEdges(1:end-1)+vEdges(2:end));
    atlas.P = P;
    atlas.Ebar = Ebar;
    atlas.Qhi = Qhi;
    atlas.qLevel = cfg.qLevel;
    atlas.R = R;
    atlas.RA = RA;
    atlas.Aij = Aij;
    atlas.M = Mbin;
    atlas.N = Nbin;
    atlas.validMask = validMask;
    atlas.ZP = ZP; atlas.ZQ = ZQ; atlas.ZR = ZR;
    atlas.mu = struct('P',muP,'Q',muQ,'R',muR);
    atlas.sg = struct('P',sgP,'Q',sgQ,'R',sgR);
    atlas.zone = zone;
    atlas.info = info;
    atlas.betaMean = betaMean;
    atlas.betaMed  = betaMed;
    atlas.phiBar   = phiBar;
    atlas.Rdir     = Rdir;
end

function q = quantileSafe(x, qlev)
    x = x(:);
    x = x(isfinite(x));
    if isempty(x)
        q = NaN;
        return;
    end
    x = sort(x);
    n = numel(x);
    p = 1 + (n-1)*qlev;
    k = floor(p);
    a = p - k;
    if k < 1
        q = x(1);
    elseif k >= n
        q = x(n);
    else
        q = (1-a)*x(k) + a*x(k+1);
    end
end

function [Z, mu, sg] = zscoreField(A, validMask)
    vals = A(validMask);
    vals = vals(isfinite(vals));
    if isempty(vals)
        Z = nan(size(A));
        mu = NaN; sg = NaN;
        return;
    end
    mu = mean(vals);
    sg = std(vals);
    if sg < 1e-12
        Z = nan(size(A));
        return;
    end
    Z = (A - mu) / sg;
end

function plotAtlasMapsPerFace(atlas, faceTitle, outDir, baseTag)
    u = atlas.uCenters; v = atlas.vCenters;

    figure('Visible','off'); setFig8x6();
    imagescWhiteNoInfo(u, v, atlas.P, atlas.N > 0);
    xlabel(atlas.info.uLabel); ylabel(atlas.info.vLabel);
    title(sprintf('%s: First-event probability', faceTitle));
    colormap(parula(256));
    grid off; cb = colorbar; cb.Label.String = 'P';
    saveFig(outDir, [baseTag '_P']);

    figure('Visible','off'); setFig8x6();
    imagescWhiteNoInfo(u, v, atlas.Ebar, isfinite(atlas.Ebar));
    xlabel(atlas.info.uLabel); ylabel(atlas.info.vLabel);
    title(sprintf('%s: First-event conditional mean energy', faceTitle));
    colormap(hot(256));
    grid off; cb = colorbar;
    cb.Label.String = 'Mean E_k';
    cb.Label.Interpreter = 'tex';
    saveFig(outDir, [baseTag '_Ebar']);

    figure('Visible','off'); setFig8x6();
    imagescWhiteNoInfo(u, v, atlas.Qhi, isfinite(atlas.Qhi));
    xlabel(atlas.info.uLabel); ylabel(atlas.info.vLabel);
    title(sprintf('%s: First-event conditional Q_{%g}', faceTitle, atlas.qLevel));
    colormap(hot(256));
    grid off; cb = colorbar; cb.Label.String = sprintf('Q_{%g} (J)', atlas.qLevel);
    saveFig(outDir, [baseTag '_Qhi']);

    figure('Visible','off'); setFig8x6();
    imagescWhiteNoInfo(u, v, atlas.R, isfinite(atlas.R));
    xlabel(atlas.info.uLabel); ylabel(atlas.info.vLabel);
    title(sprintf('%s: First-event risk', faceTitle));
    colormap(parula(256));
    grid off; cb = colorbar; cb.Label.String = 'R (J)';
    saveFig(outDir, [baseTag '_R']);

    if ~isempty(atlas.RA)
        figure('Visible','off'); setFig8x6();
        imagescWhiteNoInfo(u, v, atlas.RA, isfinite(atlas.RA));
        xlabel(atlas.info.uLabel); ylabel(atlas.info.vLabel);
        title(sprintf('%s: reference-area exposure R^{(A)}', faceTitle));
        colormap(parula(256));
        grid off; cb = colorbar; cb.Label.String = 'R^{(A)} (J/m^{2})';
        saveFig(outDir, [baseTag '_RA']);
    end

    figure('Visible','off'); setFig8x6();
    imagescWhiteNoInfo(u, v, atlas.ZR, isfinite(atlas.ZR));
    xlabel(atlas.info.uLabel); ylabel(atlas.info.vLabel);
    title(sprintf('%s: standardized risk', faceTitle));
    colormap(parula(256));
    grid off; cb = colorbar; cb.Label.String = 'Z_R';
    saveFig(outDir, [baseTag '_ZR']);
end

function plotAtlasZoningPerFace(atlas, faceTitle, outDir, baseTag)
    u = atlas.uCenters; v = atlas.vCenters;
    Z = atlas.zone;

    figure('Visible','off'); setFig8x6();
    imagesc(u, v, Z); set(gca,'YDir','normal');
    cmap = [ ...
        0.85 0.85 0.85;
        0.98 0.55 0.20;
        0.65 0.35 0.15;
        0.55 0.00 0.15];
    colormap(cmap);
    xlabel(atlas.info.uLabel); ylabel(atlas.info.vLabel);
    title(sprintf('%s: zoning', faceTitle));
    grid off;
    cb = colorbar;
    cb.Ticks = [0 1 2 3];
    cb.TickLabels = {'none','Frequent','Severe','FS'};
    caxis([0 3]);
    saveFig(outDir, [baseTag '_zone']);
end

function plotAtlasIncidencePerFace(atlas, faceTitle, outDir, baseTag)
    u = atlas.uCenters; v = atlas.vCenters;

    betaMeanDeg = atlas.betaMean * (180/pi);
    betaMedDeg  = atlas.betaMed  * (180/pi);

    figure('Visible','off'); setFig8x6();
    imagescWhiteNoInfo(u, v, betaMeanDeg, isfinite(betaMeanDeg));
    xlabel(atlas.info.uLabel); ylabel(atlas.info.vLabel);
    title(sprintf('%s: First-event incidence mean angle', faceTitle));
    colormap(parula(256));
    grid off; cb = colorbar; cb.Label.String = '\beta (deg)';
    saveFig(outDir, [baseTag '_beta_mean']);

    figure('Visible','off'); setFig8x6();
    imagescWhiteNoInfo(u, v, betaMedDeg, isfinite(betaMedDeg));
    xlabel(atlas.info.uLabel); ylabel(atlas.info.vLabel);
    title(sprintf('%s: First-event incidence median angle', faceTitle));
    colormap(parula(256));
    grid off; cb = colorbar; cb.Label.String = '\beta median (deg)';
    saveFig(outDir, [baseTag '_beta_median']);

    figure('Visible','off'); setFig8x6();
    imagescWhiteNoInfo(u, v, atlas.Rdir, isfinite(atlas.Rdir));
    xlabel(atlas.info.uLabel); ylabel(atlas.info.vLabel);
    title(sprintf('%s: First-event direction concentration', faceTitle));
    colormap(parula(256));
    grid off; cb = colorbar; cb.Label.String = 'R_{dir}';
    caxis([0 1]);
    saveFig(outDir, [baseTag '_Rdir']);

    figure('Visible','off'); setFig8x6();
    A = atlas.phiBar;
    imagescWhiteNoInfo(u, v, A, isfinite(A));
    xlabel(atlas.info.uLabel);
    ylabel(atlas.info.vLabel);
    title(sprintf('%s: First-event circular mean direction', faceTitle));
    colormap(cyclicPhiMap(256));
    caxis([-pi pi]);
    grid off;
    cb = colorbar;
    cb.Label.String = 'Mean \Phi (rad)';
    cb.Label.Interpreter = 'tex';
    cb.Ticks = [-pi, -pi/2, 0, pi/2, pi];
    cb.TickLabels = {'-\pi','-\pi/2','0','\pi/2','\pi'};
    cb.TickLabelInterpreter = 'tex';
    saveFig(outDir, [baseTag '_phiBar']);

    phi = atlas.phiBar;
    R   = atlas.Rdir;
    H = (phi + pi) / (2*pi);
    S = ones(size(H));
    Vv = max(min(R,1),0);
    HSV = cat(3, H, S, Vv);
    RGB = hsv2rgb(HSV);

    figure('Visible','off'); setFig8x6();
    hImg = image(u, v, RGB);
    set(gca,'YDir','normal');
    xlabel(atlas.info.uLabel); ylabel(atlas.info.vLabel);
    title(sprintf('%s: First-event hue', faceTitle));
    grid off;
    if ~all(isnan(R(:)))
        set(hImg, 'AlphaData', max(min(R,1),0));
    end
    saveFig(outDir, [baseTag '_phiHue_R']);
end

function plotFirstImpactDistributionFit(u, v, faceTitle, info, outDir, baseTag, fitCfg)
    if isempty(u) || numel(u) < fitCfg.minSamples
        return;
    end

    u = u(:); v = v(:);
    ok = isfinite(u) & isfinite(v);
    u = u(ok); v = v(ok);
    if numel(u) < fitCfg.minSamples
        return;
    end

    mu = [mean(u); mean(v)];
    C = cov([u v]);
    if any(~isfinite(C(:))) || rcond(C) < 1e-12
        return;
    end

    p = fitCfg.coverage;
    k2 = -2*log(1-p);
    k  = sqrt(k2);

    [V,D] = eig(C);
    t = linspace(0,2*pi,361);
    circ = [cos(t); sin(t)];
    ell = mu + k * (V*sqrt(D)) * circ;

    figure('Visible','off'); setFig8x6();
    scatter(u, v, 18, 'filled'); hold on;
    plot(ell(1,:), ell(2,:), 'LineWidth', 2);
    grid off;
    xlabel(info.uLabel); ylabel(info.vLabel);
    title(sprintf('%s: First-event distribution (%g%% covariance ellipse)', faceTitle, 100*p));
    saveFig(outDir, baseTag);
end

function plotFirstImpactAttitude(E, faceTitle, outDir, baseTag, nBins)
    if isempty(E) || ~isfield(E,'qw')
        return;
    end

    nE = numel(E);
    yaw = nan(nE,1); pitch = nan(nE,1); roll = nan(nE,1);
    KE = nan(nE,1);

    for i=1:nE
        q = [E(i).qw; E(i).qx; E(i).qy; E(i).qz];
        if ~all(isfinite(q))
            continue;
        end
        R = blade.quatToRotm(q);
        [yaw(i), pitch(i), roll(i)] = blade.rotmToEulerZYX(R);
        KE(i) = E(i).KE;
    end

    ok = isfinite(yaw) & isfinite(pitch) & isfinite(roll);
    yaw=yaw(ok); pitch=pitch(ok); roll=roll(ok); KE=KE(ok);
    if isempty(yaw), return; end

    figure('Visible','off'); setFig8x6();
    histogram(yaw, nBins); grid off;
    xlabel('yaw \psi (rad)'); ylabel('count');
    title(sprintf('%s: First-event attitude (yaw)', faceTitle));
    saveFig(outDir, [baseTag '_yaw']);

    figure('Visible','off'); setFig8x6();
    histogram(pitch, nBins); grid off;
    xlabel('pitch \theta (rad)'); ylabel('count');
    title(sprintf('%s: First-event attitude (pitch)', faceTitle));
    saveFig(outDir, [baseTag '_pitch']);

    figure('Visible','off'); setFig8x6();
    histogram(roll, nBins); grid off;
    xlabel('roll \phi (rad)'); ylabel('count');
    title(sprintf('%s: First-event attitude (roll)', faceTitle));
    saveFig(outDir, [baseTag '_roll']);

    figure('Visible','off'); setFig8x6();
    scatter3(roll, pitch, yaw, 24, KE, 'filled'); grid on;
    xlabel('roll \phi (rad)'); ylabel('pitch \theta (rad)'); zlabel('yaw \psi (rad)');
    title(sprintf('%s: First-event attitude cloud', faceTitle));
    cb=colorbar; cb.Label.String='E_k (J)';
    saveFig(outDir, [baseTag '_cloud']);
end

function plotMarginal1D_Rout_gamma_x(FIRST_ALL, chm, cfgComp, cfg1D, outDir)

    E = selectByFace(FIRST_ALL, cfgComp.casing.fids);

    edgesG = linspace(-pi, pi, cfg1D.binCfg.casing_gamma+1);
    edgesX = linspace(chm.inletX, chm.outletX, cfg1D.binCfg.casing_x+1);

    if isempty(E)
        [gc, dg] = marginalPdfWithZeroBins([], edgesG);
        [xc, dy] = marginalPdfWithZeroBins([], edgesX);
    else
        circumY = [E.y].';
        z = [E.z].';
        gamma = atan2(-circumY, z);
        axialX     = [E.x].';

        ok = isfinite(gamma) & isfinite(axialX);
        gamma = gamma(ok);
        axialX     = axialX(ok);

        [gc, dg] = marginalPdfWithZeroBins(gamma, edgesG);
        [xc, dy] = marginalPdfWithZeroBins(axialX, edgesX);
    end

    figure('Visible','off'); setFig8x6();
    plot(gc, dg, 'LineWidth', 2);
    grid off;
    xlabel('\gamma (rad)');
    ylabel('density');
    title('Casing marginal P(\gamma)');
    saveFig(outDir, 'marginal_casing_gamma');

    figure('Visible','off'); setFig8x6();
    plot(xc, dy, 'LineWidth', 2);
    grid off;
    xlabel('x (m)');
    ylabel('density');
    title('Casing marginal P(x)');
    saveFig(outDir, 'marginal_casing_x');
end

function plotEnergyProfile1D_Rout_gamma_x(FIRST_ALL, chm, cfgComp, cfg1D, outDir)

    Ec = selectByFace(FIRST_ALL, cfgComp.casing.fids);
    if isempty(Ec)
        return;
    end

    [gamma_c, x_c, E_c] = gammaXKEfromEvents(Ec);

    gEdges = linspace(-pi, pi, cfg1D.binCfg.casing_gamma+1);
    xEdges = linspace(chm.inletX, chm.outletX, cfg1D.binCfg.casing_x+1);

    [gc0, Eg_mean, Eg_qhi] = binnedEnergyStats(gamma_c, E_c, gEdges, cfg1D.nMinCasing, cfg1D.qLevel);
    [xc0, Ex_mean, Ex_qhi] = binnedEnergyStats(x_c,     E_c, xEdges, cfg1D.nMinCasing, cfg1D.qLevel);

    if cfg1D.doSmooth
        Eg_mean = smooth1D(Eg_mean, cfg1D.smoothSpan);
        Eg_qhi  = smooth1D(Eg_qhi,  cfg1D.smoothSpan);
        Ex_mean = smooth1D(Ex_mean, cfg1D.smoothSpan);
        Ex_qhi  = smooth1D(Ex_qhi,  cfg1D.smoothSpan);
    end

    % ---- vs gamma ----
    figure('Visible','off'); setFig8x6();
    plot(gc0, Eg_mean, 'LineWidth', 2, 'Color', [0 0.4470 0.7410]); hold on;
    plot(gc0, Eg_qhi,  'LineWidth', 2, 'Color', [0.8500 0.3250 0.0980]);
    grid off;
    xlabel('\gamma (rad)');
    ylabel('E_k (J)');
    title('Casing energy profile vs \gamma (first event)');
    lgd = legend('Mean', sprintf('Q_{%g}', cfg1D.qLevel), ...
        'Location', 'southoutside', ...
        'Orientation', 'horizontal', ...
        'NumColumns', 2);
    set(lgd,'Interpreter','tex');
    ax = gca;
    ax.Position(2) = ax.Position(2) + 0.06;
    ax.Position(4) = ax.Position(4) - 0.04;
    saveFig(outDir, 'energy_profile_rout_gamma');

    % ---- vs x ----
    figure('Visible','off'); setFig8x6();
    plot(xc0, Ex_mean, 'LineWidth', 2, 'Color', [0 0.4470 0.7410]); hold on;
    plot(xc0, Ex_qhi,  'LineWidth', 2, 'Color', [0.8500 0.3250 0.0980]);
    grid off;
    xlabel('x (m)');
    ylabel('E_k (J)');
    title('Casing energy profile vs x (first event)');
    lgd = legend('Mean', sprintf('Q_{%g}', cfg1D.qLevel), ...
        'Location', 'southoutside', ...
        'Orientation', 'horizontal', ...
        'NumColumns', 2);
    set(lgd,'Interpreter','tex');
    ax = gca;
    ax.Position(2) = ax.Position(2) + 0.06;
    ax.Position(4) = ax.Position(4) - 0.04;
    saveFig(outDir, 'energy_profile_rout_x');
end

function [gamma, axialX, KE] = gammaXKEfromEvents(E)
    if isempty(E)
        gamma = []; axialX = []; KE = [];
        return;
    end
    circumY = [E.y].'; z = [E.z].'; axialX = [E.x].'; KE = [E.KE].';
    gamma = atan2(-circumY, z);
    ok = isfinite(gamma) & isfinite(axialX) & isfinite(KE);
    gamma = gamma(ok); axialX = axialX(ok); KE = KE(ok);
end

function Eout = energyFromEvents(E)
    if isempty(E) || ~isfield(E,'KE')
        Eout = [];
        return;
    end
    Eout = [E.KE].';
    Eout = Eout(isfinite(Eout));
end

function Esel = selectByFace(E, fids)
    if isempty(E)
        Esel = E;
        return;
    end

    fid0 = [E.faceID];
    mask = ismember(fid0, fids);

    mask = mask(:);
    Esel = E(mask);
end

function [xc, Em, Qhi] = binnedEnergyStats(x, E, edges, nMin, qLevel)
    x = x(:); E = E(:);
    ok = isfinite(x) & isfinite(E);
    x = x(ok); E = E(ok);

    xc = 0.5*(edges(1:end-1)+edges(2:end));
    Em  = nan(size(xc));
    Qhi = nan(size(xc));

    if isempty(x), return; end

    [~,~,ib] = histcounts(x, edges);
    for b=1:numel(xc)
        idx = (ib==b);
        if sum(idx) < nMin
            continue;
        end
        Eb = E(idx);
        Em(b)  = mean(Eb,'omitnan');
        Qhi(b) = quantileSafe(Eb, qLevel);
    end
end

function y = smooth1D(x, span)
    y = x;
    if ~isfinite(span) || span <= 1
        return;
    end
    span = max(1, round(span));
    if mod(span,2)==0, span = span+1; end
    k = floor(span/2);
    for i=1:numel(x)
        i1 = max(1, i-k);
        i2 = min(numel(x), i+k);
        y(i) = mean(x(i1:i2), 'omitnan');
    end
end

function cc = ccdf_from_samples(E, E0)
    E = E(:);
    E = E(isfinite(E));
    if isempty(E)
        cc = nan(size(E0));
        return;
    end
    N = numel(E);
    cc = zeros(size(E0));
    for i=1:numel(E0)
        cc(i) = sum(E > E0(i)) / N;
    end
    cc(cc==0) = NaN;
end

function name = getFaceName(fid, faceNames)
    if isKey(faceNames, fid)
        name = faceNames(fid);
    else
        name = sprintf('face %d', fid);
    end
end

function [idx,cmap,labs] = previousFacePalette(prev,faceNames)
    ids = [0 1 2 3 4 7 9 10 11];
    idx = (numel(ids)+1)*ones(size(prev));
    labs = cell(1,numel(ids)+1);
    labs{1} = 'None';
    for k=1:numel(ids)
        idx(prev==ids(k))=k;
        if k>1, labs{k}=getFaceName(ids(k),faceNames); end
    end
    labs{end}='Other/unknown';
    cmap = [0 .8 0; 1 .55 0; 1 0 0; 1 .4 .7; .55 0 .8; lines(numel(ids)-4)];
end

function plotCasingGammaX_KE(E, ttl, outDir, baseName, chm)
    figure('Visible','off'); setFig8x6();

    if isempty(E)
        title([ttl ' (empty)']); grid off;
        xlabel('\gamma (rad)'); ylabel('x (m)');
        xlim([-pi, pi]);
        ylim([chm.inletX, chm.outletX]);
        saveFig(outDir, baseName);
        return;
    end

    circumY = [E.y].';
    z = [E.z].';
    axialX = [E.x].';
    KE = [E.KE].';

    gamma = atan2(-circumY, z);

    ok = isfinite(gamma) & isfinite(axialX) & isfinite(KE);
    gamma = gamma(ok);
    axialX     = axialX(ok);
    KE    = KE(ok);

    scatter(gamma, axialX, 24, KE, 'filled');
    grid off;
    xlabel('\gamma (rad)');
    ylabel('x (m)');
    title(ttl);

    xlim([-pi, pi]);
    ylim([chm.inletX, chm.outletX]);

    cb = colorbar;
    cb.Label.String = 'E_k (J)';

    saveFig(outDir, baseName);
end

function plotCasingGammaX_PrevFace(E, ttl, outDir, baseName, chm, faceNames)
    figure('Visible','off'); setFig8x6();

    if isempty(E)
        title([ttl ' (empty)']); grid off;
        xlabel('\gamma (rad)'); ylabel('x (m)');
        xlim([-pi, pi]);
        ylim([chm.inletX, chm.outletX]);
        saveFig(outDir, baseName);
        return;
    end

    circumY = [E.y].';
    z = [E.z].';
    axialX = [E.x].';
    prev = [E.prevFaceID].';

    gamma = atan2(-circumY, z);

    ok = isfinite(gamma) & isfinite(axialX) & isfinite(prev);
    gamma = gamma(ok);
    axialX     = axialX(ok);
    prev  = prev(ok);

    [idx,cmap,prevLabels] = previousFacePalette(prev,faceNames);

    scatter(gamma, axialX, 24, idx, 'filled');
    colormap(cmap);
    caxis([1 size(cmap,1)]);

    cb = colorbar;
    cb.Ticks = 1:numel(prevLabels);
    cb.TickLabels = prevLabels;

    grid off;
    xlabel('\gamma (rad)');
    ylabel('x (m)');
    title(ttl);

    xlim([-pi, pi]);
    ylim([chm.inletX, chm.outletX]);

    saveFig(outDir, baseName);
end

function [xc, dens] = marginalPdfWithZeroBins(x, edges)
    xc = 0.5*(edges(1:end-1) + edges(2:end));

    if isempty(x)
        dens = zeros(size(xc));
        return;
    end

    x = x(isfinite(x));
    if isempty(x)
        dens = zeros(size(xc));
        return;
    end

    N = histcounts(x, edges);   % 空 bin 会自然保留为 0
    bw = diff(edges);

    nTot = sum(N);
    if nTot <= 0
        dens = zeros(size(xc));
    else
        dens = N ./ (nTot .* bw);
    end
end

function cmap = cyclicPhiMap(n)
    if nargin < 1
        n = 256;
    end

    % Hue: 0 -> 1, drop duplicated endpoint
    h = linspace(0, 1, n+1)';
    h(end) = [];

    % softened HSV for smoother publication-style cyclic map
    s = 0.75 * ones(n,1);
    v = 0.95 * ones(n,1);

    hsvMap = [h, s, v];
    cmap = hsv2rgb(hsvMap);
end

function hImg = imagescWhiteNoInfo(x, y, A, validMask)
    hImg = imagesc(x, y, A);
    set(gca, 'YDir', 'normal');
    set(gca, 'Color', [1 1 1]);   % 白底

    alphaData = double(validMask);
    alphaData(~isfinite(alphaData)) = 0;
    set(hImg, 'AlphaData', alphaData);
end

function validatePostConfig(cfg)
    validateattributes(cfg.qLevel, {'numeric'}, {'scalar','real','finite','>',0,'<',1});
    validateattributes(cfg.atlas.Mmin, {'numeric'}, {'scalar','integer','positive'});
    validateattributes(cfg.atlas.tauP, {'numeric'}, {'scalar','real','finite'});
    validateattributes(cfg.atlas.tauQ, {'numeric'}, {'scalar','real','finite'});
    validateattributes(cfg.atlas.useRA, {'logical','numeric'}, {'scalar','binary'});
    groups = fieldnames(cfg.bins.atlas);
    for i = 1:numel(groups)
        bins = cfg.bins.atlas.(groups{i});
        validateattributes([bins.nU bins.nV], {'numeric'}, {'integer','positive','finite'});
    end
    groups = fieldnames(cfg.bins.profile);
    for i = 1:numel(groups)
        validateattributes(cfg.bins.profile.(groups{i}), {'numeric'}, {'scalar','integer','positive','finite'});
    end
    validateattributes(cfg.profile.nMinCasing, {'numeric'}, {'scalar','integer','positive'});
    validateattributes([cfg.meshBins.chord,cfg.meshBins.thickness,cfg.meshBins.span], {'numeric'}, {'integer','positive','finite'});
    validateattributes(cfg.meshIncludeIncidence, {'logical','numeric'}, {'scalar','binary'});
    validateattributes(cfg.meshImageDpi, {'numeric'}, {'scalar','positive','finite'});
    validateattributes(cfg.profile.doSmooth, {'logical','numeric'}, {'scalar','binary'});
    validateattributes(cfg.profile.smoothSpan, {'numeric'}, {'scalar','integer','positive'});
    validateattributes(cfg.fit.coverage, {'numeric'}, {'scalar','real','finite','>',0,'<',1});
    validateattributes(cfg.fit.minSamples, {'numeric'}, {'scalar','integer','>=',3});
    validateattributes(cfg.attitudeBins, {'numeric'}, {'scalar','integer','positive'});
    validateattributes(cfg.ccdfPoints, {'numeric'}, {'scalar','integer','>=',2});
end
