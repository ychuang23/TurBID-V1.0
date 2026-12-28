function writeRestitutionHistory(events,outDir)
%WRITERESTITUTIONHISTORY Inspect contact updates in solver order.
% Several updates can occur at one time. Axial exits have no impulse.
% SPDX-License-Identifier: GPL-3.0-only
    T = blade.eventsToTable(events);
    T = T(T.eventKind=="impact",{'sampleID','t','mainGroup','faceID','bladeNo', ...
        'restitutionModel','nnVn_mps','nnVt_mps','nnSpan_mm','nnQw','nnQx','nnQy','nnQz', ...
        'normalSpeedCentroid','normalSpeedContact','nnRatio','e','energyRatio','J','WC','WR'});
    T.update = (1:height(T)).';
    T = movevars(T,'update','Before','sampleID');
    writetable(T,fullfile(outDir,'restitution.csv'));
    if isempty(T), return; end
    guard = blade.configureGraphicsDefaults(); %#ok<NASGU>
    fig = figure('Visible','off','Color','white','Units','inches','Position',[1 1 8 6]);
    cleanup = onCleanup(@() close(fig)); %#ok<NASGU>
    navy = [0.08 0.28 0.48];
    orange = [0.81 0.32 0.09];
    ax = axes(fig,'Position',[0.145 0.53 0.81 0.40],'NextPlot','add');
    plot(ax,T.update,T.e,'-o','Color',navy,'LineWidth',1.55,'MarkerSize',5,'MarkerFaceColor','w');
    plot(ax,T.update,T.energyRatio,'--s','Color',orange,'LineWidth',1.55,'MarkerSize',5,'MarkerFaceColor','w');
    ylabel(ax,'Restitution');
    ylim(ax,[max(0,min(T.energyRatio)-0.10), min(1.02,max(T.e)+0.15)]);
    legend(ax,{'Stronge coefficient e','Work ratio e^2'},'Location','best','Box','off');
    bottom = axes(fig,'Position',[0.145 0.14 0.81 0.31]);
    bar(bottom,T.update,T.J,0.62,'FaceColor',[0.23 0.53 0.58],'EdgeColor','none');
    xlabel(bottom,'Contact update');
    ylabel(bottom,'Normal impulse (N s)');
    for a=[ax bottom]
        set(a,'Box','off','TickDir','out','FontSize',12,'XLim',[0.35 height(T)+0.65]);
        if height(T)<=16
            a.XTick = T.update;
        end
    end
    ax.XTickLabel = [];
    blade.saveStyledFigure(fig,fullfile(outDir,'restitution'),300,[8 6]);
end
