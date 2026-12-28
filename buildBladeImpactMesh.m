function mesh = buildBladeImpactMesh(E,N_runs,cfg,chm)
%BUILDBLADEIMPACTMESH Six real OBB faces, with FIRST impact statistics per cell.
% Local axes are chord/thickness/span. Surface axis/sign come from the actual
% contacted OBB face, so edge and tip impacts are not folded onto a broad face.
% SPDX-License-Identifier: GPL-3.0-only
    assert(~isempty(E),'blade:EmptyBladeMesh','A blade mesh requires actual impacts.');
    assert(all(strcmp({E.eventKind},'impact')),'blade:MeshEventKind','Only impacts enter blade meshes.');
    assert(numel(unique([E.bladeNo]))==1,'blade:MixedBladeMesh','A mesh must represent one physical blade.');
    % Enforce FIRST independently of any caller-provided face-based list.
    first=[];
    for sid=unique([E.sampleID])
        idx=find([E.sampleID]==sid); [~,j]=min([E(idx).t]); first(end+1)=idx(j); %#ok<AGROW>
    end
    E=E(first);
    half=E(1).targetHalf(:); rotation=E(1).targetRotation; center=E(1).targetCenter(:);
    validateattributes(half,{'numeric'},{'size',[3 1],'positive','finite'});
    validateattributes(rotation,{'numeric'},{'size',[3 3],'finite'});
    validateattributes(center,{'numeric'},{'size',[3 1],'finite'});
    bins=[cfg.meshBins.chord,cfg.meshBins.thickness,cfg.meshBins.span];
    edges={linspace(-half(1),half(1),bins(1)+1), ...
        linspace(-half(2),half(2),bins(2)+1),linspace(-half(3),half(3),bins(3)+1)};
    nCells=2*(bins(1)*bins(2)+bins(1)*bins(3)+bins(2)*bins(3));
    vertices=zeros(4*nCells,3); area=zeros(nCells,1); surfaceAxis=zeros(nCells,1); surfaceSign=surfaceAxis;
    offsets=zeros(3,2); cellID=0;
    for axis=1:3
        tangential=setdiff(1:3,axis,'stable'); a=tangential(1); b=tangential(2);
        for signIndex=1:2
            signValue=2*signIndex-3; offsets(axis,signIndex)=cellID+1;
            for j=1:bins(b)
                for i=1:bins(a)
                    cellID=cellID+1;
                    v=zeros(4,3); v(:,axis)=signValue*half(axis);
                    v(:,a)=[edges{a}(i);edges{a}(i+1);edges{a}(i+1);edges{a}(i)];
                    v(:,b)=[edges{b}(j);edges{b}(j);edges{b}(j+1);edges{b}(j+1)];
                    vertices(4*(cellID-1)+(1:4),:)=v;
                    area(cellID)=(edges{a}(i+1)-edges{a}(i))*(edges{b}(j+1)-edges{b}(j));
                    surfaceAxis(cellID)=axis; surfaceSign(cellID)=signValue;
                end
            end
        end
    end
    counts=zeros(nCells,1); ids=cell(nCells,1); energies=cell(nCells,1);
    betas=cell(nCells,1); phis=cell(nCells,1);
    for k=1:numel(E)
        assert(norm(E(k).targetHalf(:)-half)<1e-10,'blade:VaryingTargetDimensions', ...
            'Physical blade dimensions must agree within an atlas.');
        axis=E(k).targetSurfaceAxis; signValue=E(k).targetSurfaceSign;
        assert(ismember(axis,[1 2 3]) && ismember(signValue,[-1 1]),'blade:TargetFace','Invalid target face metadata.');
        p=E(k).targetLocalPoint(:);
        tangential=setdiff(1:3,axis,'stable'); a=tangential(1); b=tangential(2);
        assert(all(abs(p(tangential))<=half(tangential)+1e-9),'blade:MeshPointOutside', ...
            'Impact point lies outside its target face.');
        ij=floor((p+half)./(2*half).*bins(:))+1;
        ij=max(1,min(ij,bins(:)));
        cellID=offsets(axis,(signValue+3)/2)+(ij(b)-1)*bins(a)+ij(a)-1;
        counts(cellID)=counts(cellID)+1;
        ids{cellID}(end+1)=E(k).sampleID;
        energies{cellID}(end+1)=E(k).KE;
        [beta,phi]=blade.eventIncidence(E(k),E(k).faceID,chm);
        if isfinite(beta), betas{cellID}(end+1)=beta; end
        if isfinite(phi), phis{cellID}(end+1)=phi; end
    end
    P=zeros(nCells,1); meanKE=nan(nCells,1); Qhi=meanKE; betaMean=meanKE; phiMean=meanKE;
    for k=find(counts>0).'
        P(k)=numel(unique(ids{k}))/N_runs;
        values=energies{k}; values=values(isfinite(values));
        if ~isempty(values)
            meanKE(k)=mean(values); Qhi(k)=linearQuantile(values,cfg.qLevel);
        end
        if ~isempty(betas{k}), betaMean(k)=mean(betas{k}); end
        if ~isempty(phis{k}), phiMean(k)=atan2(mean(sin(phis{k})),mean(cos(phis{k}))); end
    end
    mesh=struct('bladeNo',E(1).bladeNo,'localVertices',vertices, ...
        'vertices',(rotation*vertices.'+center).','faces',reshape(1:4*nCells,4,[]).', ...
        'area',area,'surfaceAxis',surfaceAxis,'surfaceSign',surfaceSign, ...
        'count',counts,'hitMask',counts>0,'P',P,'meanKE',meanKE,'Qhi',Qhi, ...
        'R',P.*Qhi,'RA',(P.*Qhi)./area,'betaMean',betaMean,'phiMean',phiMean, ...
        'center',center,'rotation',rotation,'half',half,'rootRadius',chm.Rin,'firstEventCount',numel(E));
    mesh.cellCenterLocal=squeeze(mean(reshape(vertices,4,nCells,3),1));
end

function q=linearQuantile(values,level)
    values=sort(values(:)); position=1+(numel(values)-1)*level;
    lo=floor(position); hi=ceil(position); fraction=position-lo;
    q=(1-fraction)*values(lo)+fraction*values(hi);
end
