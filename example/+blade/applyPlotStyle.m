function applyPlotStyle(fig)
%APPLYPLOTSTYLE Arial, supported TeX, no titles, no grid or legend frame.
% Explicit Interpreter='none' is preserved for ordinary names/file identifiers.
% SPDX-License-Identifier: GPL-3.0-only
    fonts=findall(fig,'-property','FontName');
    if ~isempty(fonts),set(fonts,'FontName','Arial');end
    interpreted=findall(fig,'-property','Interpreter');
    for k=1:numel(interpreted)
        if ~strcmpi(interpreted(k).Interpreter,'none')
            interpreted(k).Interpreter='tex';
            if isprop(interpreted(k),'String'),interpreted(k).String=blade.normalizePlotText(interpreted(k).String);end
        end
    end
    ticks=findall(fig,'-property','TickLabelInterpreter');
    for k=1:numel(ticks)
        if ~strcmpi(ticks(k).TickLabelInterpreter,'none')
            ticks(k).TickLabelInterpreter='tex';
            for name={'XTickLabel','YTickLabel','ZTickLabel','TickLabels'}
                if isprop(ticks(k),name{1})
                    original=ticks(k).(name{1});
                    normalized=blade.normalizePlotText(original);
                    % Leave automatic numeric ticks automatic.
                    if ~isequal(original,normalized),ticks(k).(name{1})=normalized;end
                end
            end
        end
    end
    axesList=findall(fig,'Type','axes');
    for k=1:numel(axesList)
        ax=axesList(k);
        ax.Title.String='';
        if isprop(ax,'Subtitle'),ax.Subtitle.String='';end
        set(ax,'XGrid','off','YGrid','off','ZGrid','off', ...
            'XMinorGrid','off','YMinorGrid','off','ZMinorGrid','off');
        if ~isempty(ax.Toolbar),ax.Toolbar.Visible='off';end
        for ruler=[ax.XAxis ax.YAxis ax.ZAxis]
            styleRuler(ruler);
        end
    end
    legends=findall(fig,'Type','legend');
    for k=1:numel(legends)
        legends(k).Box='off';legends(k).Title.String='';
    end
    colorbars=findall(fig,'Type','colorbar');
    for k=1:numel(colorbars)
        colorbars(k).Label.FontName='Arial';
        if ~strcmp(colorbars(k).Label.Interpreter,'none')
            colorbars(k).Label.Interpreter='tex';
            colorbars(k).Label.String=blade.normalizePlotText(colorbars(k).Label.String);
        end
        styleRuler(colorbars(k).Ruler);
    end
end

function styleRuler(ruler)
    if isprop(ruler,'FontName'),ruler.FontName='Arial';end
    if isprop(ruler,'SecondaryLabel')
        label=ruler.SecondaryLabel;label.FontName='Arial';
        label.Interpreter='tex';label.String=blade.normalizePlotText(label.String);
    end
end
