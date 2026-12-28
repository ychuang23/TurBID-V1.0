function checkPlotStyle(outDir,mesh)
%CHECKPLOTSTYLE Check rendered typography, dimensions and synthetic mesh plots.
% SPDX-License-Identifier: GPL-3.0-only
    graphicsGuard = blade.configureGraphicsDefaults(); %#ok<NASGU>
    [oldMessage,oldID] = lastwarn;
    warningGuard = onCleanup(@() lastwarn(oldMessage,oldID)); %#ok<NASGU>
    lastwarn('');
    rendererOutput=evalc('renderTypographyPreview(outDir);');
    mainGroup=["Blade_004";"Blade_090";"Casing";"Disk";"Inlet";"Outlet"];
    impactCount=[2;4;1;0;0;0];crossingCount=zeros(6,1);exitCount=[0;0;0;0;0;1];
    unspecifiedCount=zeros(6,1);
    summary=table(mainGroup,impactCount,crossingCount,exitCount,unspecifiedCount);
    rendererOutput=[rendererOutput,evalc('blade.renderEventGroupCounts(summary,outDir);')];
    cfg=model_post_config();cfg.meshImageDpi=150;
    meshDir=fullfile(outDir,sprintf('Blade_%03d',mesh.bladeNo));
    rendererOutput=[rendererOutput,evalc('blade.renderBladeImpactMesh(mesh,cfg,meshDir);')];
    saved=dir(fullfile(outDir,'**','*.fig'));
    assert(~isempty(saved),'No FIG files were generated.');
    for k=1:numel(saved)
        fig=openfig(fullfile(saved(k).folder,saved(k).name),'invisible');
        closer=onCleanup(@() close(fig));
        assert(norm(fig.PaperSize-[8 6])<1e-12);
        inspectStyle(fig);
        clear closer
    end
    pngFiles=dir(fullfile(outDir,'**','*.png'));
    assert(numel(pngFiles)==numel(saved),'PNG and FIG output counts differ.');
    for k=1:numel(pngFiles)
        info=imfinfo(fullfile(pngFiles(k).folder,pngFiles(k).name));
        assert(abs(info.Width/info.Height-4/3)<1e-12,'blade:FigureAspect','PNG is not 8:6.');
    end
    pdfFiles=dir(fullfile(outDir,'**','*.pdf'));
    assert(numel(pdfFiles)==numel(saved),'PDF and FIG output counts differ.');
    for k=1:numel(pdfFiles)
        raw=fileread(fullfile(pdfFiles(k).folder,pdfFiles(k).name));
        box=regexp(raw,'/MediaBox\s*\[([^\]]+)\]','tokens','once');
        assert(~isempty(box),'blade:PdfPageSize','Missing PDF MediaBox.');
        points=sscanf(box{1},'%f');
        assert(norm(points(:)-[0;0;576;432])<1e-8,'blade:PdfPageSize','PDF is not 8 by 6 inches.');
    end
    drawnow;
    [warningMessage,warningID]=lastwarn;
    assert(~contains(rendererOutput,'Warning:') && ~contains(rendererOutput,'警告:'), ...
        'blade:TypographyRendererWarning','Renderer emitted a warning. %s',rendererOutput);
    assert(isempty(warningMessage),'blade:TypographyRendererWarning', ...
        'Renderer produced warning %s: %s',warningID,warningMessage);
end

function renderTypographyPreview(outDir)
    fig=figure('Visible','off','Color','w','Units','pixels','Position',[100 100 1050 700], ...
        'ToolBar','none','MenuBar','none');
    cleanup=onCleanup(@() close(fig));
    ax=axes(fig,'FontName','Times New Roman');hold(ax,'on');
    x=linspace(0,1,60);
    a=plot(ax,x,.2+.1*sin(2*pi*x),'LineWidth',1.6);
    b=plot(ax,x,.4+.1*cos(2*pi*x),'LineWidth',1.6);
    scatter(ax,[.2 .5 .8],[.55 .55 .55],40,[0 .5 1],'filled');
    xlim(ax,[0 1]);ylim(ax,[0 1]);
    xlabel(ax,'x'' (m), r (m), Q_{0.95} (J)','Interpreter','tex');
    ylabel(ax,'\beta (rad), \Phi (rad)','Interpreter','tex');
    text(ax,.04,.92,'\beta, \Phi, \gamma, \mu_{s}, \mu_{d}, r, x'', Q_{0.95}', ...
        'Interpreter','tex','FontSize',16);
    text(ax,.04,.80,'Area: m^{2}; acceleration: m\cdot s^{-2}', ...
        'Interpreter','tex','FontSize',16);
    text(ax,.04,.68,'Blade_004 / case_name_with_underscores', ...
        'Interpreter','none','FontSize',15);
    lg=legend(ax,[a b],{'\mu_{s} = 0.30','\mu_{d} = 0.30'}, ...
        'Interpreter','tex','Location','southoutside','Orientation','horizontal','Box','on');
    cb=colorbar(ax);cb.Label.String='Q_{0.95} (J)';cb.Label.Interpreter='tex';
    clim(ax,[-pi pi]);cb.Ticks=[-pi -pi/2 0 pi/2 pi];
    cb.TickLabels={'-\pi','-\pi/2','0','\pi/2','\pi'};
    % Intentionally wrong pre-style settings prove that the final policy dominates.
    title(ax,'This title must be removed');subtitle(ax,'This subtitle must be removed');
    lg.Title.String='This legend title must be removed';grid(ax,'on');ax.XMinorGrid='on';
    blade.applyPlotStyle(fig);inspectStyle(fig);drawnow;
    blade.saveStyledFigure(fig,fullfile(outDir,'arial_tex_labels'),160);
end

function inspectStyle(fig)
    fonts=findall(fig,'-property','FontName');
    for k=1:numel(fonts)
        assert(strcmp(fonts(k).FontName,'Arial'),'blade:NonArialObject', ...
            'Found %s on a %s object.',fonts(k).FontName,class(fonts(k)));
    end
    ax=findall(fig,'Type','axes');
    for k=1:numel(ax)
        assert(all(strlength(string(ax(k).Title.String))==0));
        assert(all(strlength(string(ax(k).Subtitle.String))==0));
        assert(all(strcmp({ax(k).XGrid,ax(k).YGrid,ax(k).ZGrid, ...
            ax(k).XMinorGrid,ax(k).YMinorGrid,ax(k).ZMinorGrid},'off')));
    end
    legends=findall(fig,'Type','legend');
    for k=1:numel(legends)
        assert(strcmp(legends(k).Box,'off'));
        assert(all(strlength(string(legends(k).Title.String))==0));
    end
    textObjects=findall(fig,'-property','Interpreter');
    for k=1:numel(textObjects)
        assert(any(strcmp(textObjects(k).Interpreter,{'tex','none'})));
    end
end
