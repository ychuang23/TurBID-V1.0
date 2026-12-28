function files = saveStyledFigure(fig,basePath,dpi,paperSize,pdfContentType)
%SAVESTYLEDFIGURE Save exact-size PNG/PDF/FIG without tight bounding-box cropping.
% Use pdfContentType='image' for transparent 3-D geometry; default is vector.
% SPDX-License-Identifier: GPL-3.0-only
    if nargin<3,dpi=300;end
    if nargin<4,paperSize=[8 6];end
    if nargin<5,pdfContentType='vector';end
    pdfContentType=validatestring(pdfContentType,{'vector','image'});
    set(fig,'Visible','off','Units','inches','Position',[1 1 paperSize], ...
        'PaperUnits','inches','PaperSize',paperSize,'PaperPosition',[0 0 paperSize], ...
        'PaperPositionMode','manual','Color','w','InvertHardcopy','off','ToolBar','none','MenuBar','none');
    drawnow;blade.applyPlotStyle(fig);drawnow;
    files=string({[basePath '.png'],[basePath '.fig'],[basePath '.pdf']});
    print(fig,char(files(1)),'-dpng',sprintf('-r%d',dpi));
    % exportgraphics embeds the actual Arial font; legacy print -dpdf maps it
    % to Helvetica. A full-canvas white boundary prevents exportgraphics from
    % tight-cropping the page. It is an export-only anchor, not a plot border.
    boundary=annotation(fig,'rectangle',[0 0 1 1],'Color',[1 1 1], ...
        'LineWidth',0.01,'FaceColor','none','HandleVisibility','off', ...
        'Tag','ExportCanvasBoundary');
    boundaryCleanup=onCleanup(@() deleteIfValid(boundary));
    % The physical 6-face grid intentionally has thousands of vector cells.
    % Suppress only MATLAB's raster-performance suggestion, never text/font warnings.
    suggestion=warning('off','MATLAB:print:ContentTypeImageSuggested');
    warningCleanup=onCleanup(@() warning(suggestion));
    [priorWarning,priorWarningID]=lastwarn;
    exportgraphics(fig,char(files(3)),'ContentType',pdfContentType, ...
        'Resolution',dpi,'BackgroundColor','white');
    [~,latestWarningID]=lastwarn;
    if strcmp(latestWarningID,'MATLAB:print:ContentTypeImageSuggested')
        % MATLAB updates lastwarn even when this performance notice is disabled.
        lastwarn(priorWarning,priorWarningID);
    end
    clear warningCleanup;
    clear boundaryCleanup;
    blade.applyPlotStyle(fig);
    savefig(fig,files(2));
end

function deleteIfValid(handle)
    if isgraphics(handle),delete(handle);end
end
