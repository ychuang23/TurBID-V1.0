function checkMeshCamera(mesh,outDir)
%CHECKMESHCAMERA Synthetic negative-side hits must face the saved camera.
% This is a rendering fixture, not a trajectory result.
% SPDX-License-Identifier: GPL-3.0-only
    if ~isfolder(outDir),mkdir(outDir);end
    mesh.count(:)=0;mesh.hitMask(:)=false;mesh.P(:)=0;
    for name={'meanKE','Qhi','R','RA','betaMean','phiMean'},mesh.(name{1})(:)=NaN;end
    for axisIndex=1:3
        cells=find(mesh.surfaceAxis==axisIndex & mesh.surfaceSign<0);
        idx=cells(ceil(numel(cells)/2));
        mesh.count(idx)=1;mesh.hitMask(idx)=true;mesh.P(idx)=.1;
        mesh.meanKE(idx)=10*axisIndex;mesh.Qhi(idx)=10*axisIndex;
        mesh.R(idx)=mesh.P(idx)*mesh.Qhi(idx);mesh.RA(idx)=mesh.R(idx)/mesh.area(idx);
    end
    cfg=model_post_config();cfg.atlas.useRA=false;cfg.meshIncludeIncidence=false;cfg.meshImageDpi=150;
    blade.renderBladeImpactMesh(mesh,cfg,outDir);
    fig=openfig(fullfile(outDir,sprintf('Blade_%03d_P.fig',mesh.bladeNo)),'invisible');
    cleanup=onCleanup(@() close(fig));
    ax=findall(fig,'Type','axes');assert(isscalar(ax));
    camera=ax.CameraPosition(:);
    for idx=find(mesh.hitMask).'
        normal=mesh.rotation(:,mesh.surfaceAxis(idx))*mesh.surfaceSign(idx);
        center=mesh.center+mesh.rotation*mesh.cellCenterLocal(idx,:).';
        assert(dot(camera-center,normal)>0,'blade:HiddenHitFace','A struck face is behind the saved camera.');
    end
    physical=findobj(ax,'Tag','PhysicalBladeMesh');
    assert(all(physical.FaceVertexCData(~mesh.hitMask,:)==1,'all'));
    assert(isempty(findobj(ax,'Tag','RootDisplayExtension')), ...
        'blade:RootHitOccluded','The render-only extension must not hide a root-face impact.');
    label=findobj(ax,'Tag','RootReferenceLabel');assert(strcmp(strtrim(label.String),'r = 0'));
end
