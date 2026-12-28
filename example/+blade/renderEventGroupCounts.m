function files = renderEventGroupCounts(summary,outDir)
%RENDEREVENTGROUPCOUNTS Event kinds remain separate; no title or legend frame.
% SPDX-License-Identifier: GPL-3.0-only
    graphicsGuard = blade.configureGraphicsDefaults(); %#ok<NASGU>
    if ~isfolder(outDir),mkdir(outDir);end
    fig=figure('Visible','off','Color','w','Units','inches','Position',[1 1 8 6], ...
        'ToolBar','none','MenuBar','none');
    cleanup=onCleanup(@() close(fig));
    ax=axes(fig);
    values=[summary.impactCount,summary.crossingCount,summary.exitCount,summary.unspecifiedCount];
    kinds={'Impact','Crossing','Exit','Unspecified'};active=any(values>0,1);
    bar(ax,values(:,active),'stacked');
    labels=regexprep(summary.mainGroup,'Blade_0*(\d+)','Blade $1');
    xticks(ax,1:height(summary));xticklabels(ax,labels);xtickangle(ax,30);
    ax.TickLabelInterpreter='none';
    ylabel(ax,'Event count');
    legend(ax,kinds(active),'Location','northoutside','Orientation','horizontal');
    blade.applyPlotStyle(fig);
    files=blade.saveStyledFigure(fig,fullfile(outDir,'main_group_event_counts'),300);
end
