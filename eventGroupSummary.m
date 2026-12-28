function [summary,firstPerGroup] = eventGroupSummary(E)
%EVENTGROUPSUMMARY Counts by physical group, keeping contact and passage separate.
% SPDX-License-Identifier: GPL-3.0-only
    T=blade.eventsToTable(E,'basic');
    hitBlades=sort(unique(T.mainGroup(startsWith(T.mainGroup,"Blade_") & T.eventKind=="impact")));
    mainGroup=[hitBlades;"Casing";"Disk";"Inlet";"Outlet"];
    count=zeros(numel(mainGroup),1);
    summary=table(mainGroup,count,count,count,count,count,count,'VariableNames', ...
        {'mainGroup','impactCount','crossingCount','exitCount','unspecifiedCount','totalEventCount','uniqueSampleCount'});
    firstPerGroup=blade.eventsToTable([],'basic');
    if isempty(E), return; end
    for k=1:height(summary)
        selected=T(T.mainGroup==mainGroup(k),:);
        summary.impactCount(k)=sum(selected.eventKind=="impact");
        summary.crossingCount(k)=sum(selected.eventKind=="crossing");
        summary.exitCount(k)=sum(selected.eventKind=="exit");
        summary.totalEventCount(k)=height(selected);
        summary.unspecifiedCount(k)=height(selected)-summary.impactCount(k)-summary.crossingCount(k)-summary.exitCount(k);
        ids=unique(selected.sampleID(isfinite(selected.sampleID)));
        summary.uniqueSampleCount(k)=numel(ids);
        for j=1:numel(ids)
            candidates=selected(selected.sampleID==ids(j),:);
            [~,first]=min(candidates.t);
            firstPerGroup=[firstPerGroup;candidates(first,:)]; %#ok<AGROW>
        end
    end
end
