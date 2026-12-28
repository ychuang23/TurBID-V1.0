function checkObjectOutput(outputDir,renderFigures)
%CHECKOBJECTOUTPUT Verify blade grouping, mesh statistics and optional figures.
% SPDX-License-Identifier: GPL-3.0-only
    [E,chm] = syntheticBladeEvents();
    plan=blade.buildOutputPlan(E,chm);
    assert(numel(plan.objects)==2);
    assert(isequal(string({plan.objects.key}),["Blade_004","Blade_090"]));
    assert(isequal(plan.objects(1).firstIndices,[2;4]));
    assert(isequal(plan.objects(2).firstIndices,[3;5;6]));
    assert(plan.bladeLog.impactCount(4)==2 && plan.bladeLog.impactCount(90)==4);
    assert(all(plan.bladeLog.impactCount([1 2 3 5])==0));
    assert(contains(plan.bladeLog.status(2),"released"));
    [groups,first]=blade.eventGroupSummary(E);
    assert(sum(startsWith(groups.mainGroup,"Blade_"))==2 && height(first)==5);
    assert(~any(contains(groups.mainGroup,"Forward")|contains(groups.mainGroup,"Following")|contains(groups.mainGroup,"Root")|contains(groups.mainGroup,"Trailing")));
    files=blade.writeObjectEventTables(E,plan,outputDir);
    assert(numel(files)==2 && all(isfile(files)) && isfile(fullfile(outputDir,'blade_hits.log')));
    for no=[1 2 3 5],assert(~isfolder(fullfile(outputDir,sprintf('Blade_%03d',no))));end
    assert(numel(dir(fullfile(outputDir,'**','*.xlsx')))==2);
    T=readtable(files(2),'Sheet','FIRST');assert(height(T)==3 && all(T.bladeNo==90));
    % A shorter repeat run must not inherit old rows in either event sheet.
    subset = E(3);
    blade.writeObjectEventTables(subset,blade.buildOutputPlan(subset,chm),outputDir);
    for sheet = ["ALL_EVENTS","FIRST"]
        current = readtable(files(2),'Sheet',sheet);
        assert(height(current)==1 && current.sampleID==subset.sampleID);
    end
    cfg=model_post_config();cfg.meshImageDpi=120;
    if renderFigures
        indices=vertcat(plan.objects.firstIndices);
        PostProcessAndSave_NoVel(E,E(indices),E,chm,outputDir,10,struct(),chm.inletX,chm.outletX,cfg);
        assert(isfile(fullfile(outputDir,'impact_data.xlsx')));
    end
    for k=1:numel(plan.objects)
        obj=plan.objects(k);selected=E(obj.eventIndices);
        mesh=blade.buildBladeImpactMesh(selected,10,cfg,chm);
        assert(size(mesh.faces,1)==2*(30*8+30*32+8*32));
        h=mesh.half;
        assert(abs(sum(mesh.area)-8*(h(1)*h(2)+h(1)*h(3)+h(2)*h(3)))<1e-13);
        assert(mesh.firstEventCount==numel(obj.firstIndices));
        assert(all(mesh.P(~mesh.hitMask)==0));
        if obj.bladeNo==4
            index=find(mesh.hitMask);assert(numel(index)==1);
            assert(abs(mesh.P(index)-.2)<1e-14 && mesh.meanKE(index)==25 && abs(mesh.Qhi(index)-29.5)<1e-14);
            assert(abs(mesh.RA(index)-(.2*29.5)/mesh.area(index))<1e-8);
        else
            assert(nnz(mesh.hitMask)==3 && isequal(sort(mesh.surfaceAxis(mesh.hitMask)),[1;2;3]));
        end
        if renderFigures
            folder=fullfile(outputDir,obj.key);
            png=fullfile(folder,[obj.key '_P.png']);
            figureFile=fullfile(folder,[obj.key '_P.fig']);
            assert(isfile(png) && isfile(figureFile));
            assert(~isfolder(fullfile(folder,'Root_remnant')) && ~isfolder(fullfile(folder,'Trailing_edge')));
            fig=openfig(figureFile,'invisible');
            closer=onCleanup(@() close(fig));
            patchHandle=findobj(fig,'Tag','PhysicalBladeMesh');
            colors=patchHandle.FaceVertexCData;
            assert(all(all(colors(~mesh.hitMask,:)==1)));
            assert(any(any(colors(mesh.hitMask,:)~=1)));
            assert(numel(findobj(fig,'Tag','RootDisplayExtension'))==1);
            clear closer
        end
    end
end


