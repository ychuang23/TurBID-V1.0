function files = renderBladeImpactMesh(mesh,cfg,outDir)
%RENDERBLADEIMPACTMESH RGB-colored six-face grids; every unhit cell is pure white.
% SPDX-License-Identifier: GPL-3.0-only
    if ~isfolder(outDir), mkdir(outDir); end
    graphicsGuard = blade.configureGraphicsDefaults(); %#ok<NASGU>
    metrics={'P','meanKE','Qhi','R'};
    labels={'First-impact probability','Conditional mean energy (J)', ...
        sprintf('Conditional Q_{%g} energy (J)',cfg.qLevel),'Risk P Q (J)'};
    if cfg.atlas.useRA,metrics{end+1}='RA';labels{end+1}='Area risk (J/m^{2})';end
    if cfg.meshIncludeIncidence
        if any(isfinite(mesh.betaMean)), metrics{end+1}='betaMean';labels{end+1}='Mean incidence angle \beta (deg)';end
        if any(isfinite(mesh.phiMean)), metrics{end+1}='phiMean';labels{end+1}='Mean tangential azimuth \Phi (rad)';end
    end
    files=strings(numel(metrics),3);
    for k=1:numel(metrics)
        metric=metrics{k}; values=mesh.(metric);
        if strcmp(metric,'betaMean'), values=rad2deg(values); end
        mask=mesh.hitMask & isfinite(values);
        limits=[min(values(mask)),max(values(mask))];
        if isempty(limits), limits=[0 1]; end
        if strcmp(metric,'P'), limits=[0,max(max(values(mask)),eps)]; end
        if strcmp(metric,'betaMean'), limits=[0 90]; end
        if strcmp(metric,'phiMean'), limits=[-pi pi]; end
        if limits(2)<=limits(1)
            width=max(1,abs(limits(1)))*0.01; limits=limits+[-width width];
        end
        cmap=parula(256);
        if strcmp(metric,'phiMean'), cmap=hsv(256); end
        colors=ones(size(mesh.faces,1),3);
        colorIndex=1+floor((values(mask)-limits(1))/diff(limits)*(size(cmap,1)-1));
        colorIndex=max(1,min(size(cmap,1),colorIndex));
        colors(mask,:)=cmap(colorIndex,:);
        fig=figure('Visible','off','Color','w','Units','inches','Position',[1 1 8 6], ...
            'ToolBar','none','MenuBar','none');
        closer=onCleanup(@() close(fig));
        ax=axes(fig);
        patch(ax,'Vertices',mesh.vertices,'Faces',mesh.faces,'FaceVertexCData',colors, ...
            'FaceColor','flat','EdgeColor',[0.8 0.8 0.8],'LineWidth',0.3,'FaceLighting','none', ...
            'Tag','PhysicalBladeMesh');
        hold(ax,'on');
        drawRootDisplayExtension(ax,mesh);
        axis(ax,'equal'); axis(ax,'tight'); grid(ax,'off');
        xlabel(ax,'x (m)');ylabel(ax,'y (m)');zlabel(ax,'z (m)');
        colormap(ax,cmap); clim(ax,limits); cb=colorbar(ax); cb.Label.String=labels{k};
        % Choose a viewpoint facing the most populated side, preserving all six faces.
        localView=[1;-3;1.6];
        for axisIndex=1:3
            positive=sum(mesh.count(mesh.surfaceAxis==axisIndex & mesh.surfaceSign>0));
            negative=sum(mesh.count(mesh.surfaceAxis==axisIndex & mesh.surfaceSign<0));
            if positive>negative,localView(axisIndex)=abs(localView(axisIndex));
            elseif negative>positive,localView(axisIndex)=-abs(localView(axisIndex));end
        end
        camera=mesh.center+mesh.rotation*localView*max(mesh.half)*4;
        campos(ax,camera.');camtarget(ax,mesh.center.');camup(ax,(mesh.rotation*[0;0;1]).');
        % Put the root-zero label at the camera-facing corner, not behind the solid.
        label=findobj(ax,'Tag','RootReferenceLabel');
        anchor=[sign(localView(1))*mesh.half(1);sign(localView(2))*mesh.half(2);-mesh.half(3)];
        label.Position=(mesh.center+mesh.rotation*anchor).';
        prefix=sprintf('Blade_%03d_%s',mesh.bladeNo,metric);
        files(k,:)=blade.saveStyledFigure(fig,fullfile(outDir,prefix),cfg.meshImageDpi);
        rotate3d(fig,'on');blade.applyPlotStyle(fig);savefig(fig,files(k,2));
        clear closer;
    end
end

function drawRootDisplayExtension(ax,mesh)
% Render-only geometry. Physical mesh cells, r=0 and cell areas are unchanged.
    box=struct('center',mesh.center,'half',mesh.half,'R',mesh.rotation);
    displayBox=blade.rootDisplayBox(box,mesh.rootRadius);
    physicalBase=mesh.center-mesh.half(3)*mesh.rotation(:,3);
    displayBase=displayBox.center-displayBox.half(3)*displayBox.R(:,3);
    extension=dot(physicalBase-displayBase,mesh.rotation(:,3));
    hx=mesh.half(1);hy=mesh.half(2);hz=mesh.half(3);
    base=[-hx -hy -hz;hx -hy -hz;hx hy -hz;-hx hy -hz];
    rootHit=any(mesh.hitMask & mesh.surfaceAxis==3 & mesh.surfaceSign<0);
    if extension>0 && ~rootHit
        local=[base;base-[0 0 extension]];
        world=(mesh.rotation*local.'+mesh.center).';
        faces=[1 2 6 5;2 3 7 6;3 4 8 7;4 1 5 8;5 6 7 8];
        patch(ax,'Vertices',world,'Faces',faces,'FaceColor',[1 1 1], ...
            'EdgeColor',[.8 .8 .8],'FaceLighting','none','Tag','RootDisplayExtension');
    end
    root=(mesh.rotation*base.'+mesh.center).';root(end+1,:)=root(1,:);
    plot3(ax,root(:,1),root(:,2),root(:,3),'--','Color',[.3 .3 .3],'LineWidth',0.7);
    text(ax,root(1,1),root(1,2),root(1,3),' r = 0','Interpreter','tex', ...
        'FontName','Arial','FontSize',10,'VerticalAlignment','top','Clipping','off', ...
        'Tag','RootReferenceLabel');
end
