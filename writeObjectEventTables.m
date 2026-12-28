function files = writeObjectEventTables(E,plan,outDir)
%WRITEOBJECTEVENTTABLES Write hit-only object workbooks and the all-slot text log.
% SPDX-License-Identifier: GPL-3.0-only
    if ~isfolder(outDir), mkdir(outDir); end
    logPath=fullfile(outDir,'blade_hits.log');
    [fid,message]=fopen(logPath,'w','n','UTF-8');
    if fid<0, error('blade:HitLog','Cannot open blade hit log: %s',message); end
    closer=onCleanup(@() fclose(fid));
    fprintf(fid,'bladeNo\tbladeIndex\timpactCount\tuniqueSampleCount\tstatus\n');
    L=plan.bladeLog;
    for k=1:height(L)
        fprintf(fid,'%d\t%d\t%d\t%d\t%s\n',L.bladeNo(k),L.bladeIndex(k), ...
            L.impactCount(k),L.uniqueSampleCount(k),char(L.status(k)));
    end
    clear closer;
    files=strings(numel(plan.objects),1);
    for k=1:numel(plan.objects)
        obj=plan.objects(k);
        folder=fullfile(outDir,obj.key);
        if ~isfolder(folder), mkdir(folder); end
        files(k)=string(fullfile(folder,[obj.key '_events.xlsx']));
        writetable(blade.eventsToTable(E(obj.eventIndices),'basic'),files(k), ...
            'Sheet','ALL_EVENTS','WriteMode','overwritesheet');
        writetable(blade.eventsToTable(E(obj.firstIndices),'first'),files(k), ...
            'Sheet','FIRST','WriteMode','overwritesheet');
    end
end
