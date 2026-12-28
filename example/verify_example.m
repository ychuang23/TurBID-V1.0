function verify_example()
%VERIFY_EXAMPLE Check original model identity, inference and dynamic coupling.
% This function uses only synthetic checks and the actual fixed-case simulation.
% SPDX-License-Identifier: GPL-3.0-only
    root = fileparts(mfilename('fullpath'));
    if usejava('jvm')
        fid = fopen(fullfile(root,'final_resmlp_7d.mat'),'rb');
        assert(fid>=0,'Missing pretrained weights.');
        guard = onCleanup(@() fclose(fid));
        digest = java.security.MessageDigest.getInstance('SHA-256');
        digest.update(fread(fid,Inf,'*int8'));
        actual = lower(reshape(dec2hex(typecast(digest.digest(),'uint8'),2).',1,[]));
        clear guard
        assert(strcmp(actual,'7d5fffd9ef784a246fac13e3e6ed602cbee35ea84a1ed761ea69edcba0654842'), ...
            'The bundled parameter file differs from the verified export.');
    else
        warning('blade:NoJVM','Skipping the file digest without a JVM.');
    end

    % ONNX Runtime references for [60 80 20 0.8 -0.4 0.2 0.4] and
    % [90 0 30 1 0 0 0]. Test feature order, SI conversion and rotation.
    net = blade.loadRestitutionNetwork();
    q = [0.8;0.2;0.4;0.4];
    n = [0;0;1];
    [e,ratio,x] = blade.predictRestitution(net,[80;0;-60],n,0.020,q);
    assert(norm(x-[60 80 20 0.8 -0.4 0.2 0.4])<1e-12);
    assert(abs(ratio-0.4918859601020813)<2e-6 && abs(e^2-ratio)<1e-14);
    assert(abs(blade.predictRestitution(net,[80;0;-60],n,0.020,-q)-e)<1e-12);
    [~,ratio] = blade.predictRestitution(net,-90*n,n,0.030,[1;0;0;0]);
    assert(abs(ratio-0.05576053261756897)<2e-6);

    cfg = TurBID_config();
    cfg.output.showGeometry = false;
    cfg.output.exportVideo = false;
    cfg.output.postprocess = false;
    cfg.output.saveEvents = false;
    cfg.output.verbose = false;
    cfg.output.directory = tempdir;
    cfg.run.batch = false;
    cfg.compute.mode = 'serial';
    cfg.contact.restitutionModel = 'resmlp';
    nn = run_model(cfg);
    E = nn.allEvents;
    assert(~isempty(E) && E(1).faceID==2);
    I = E(strcmp({E.eventKind},'impact'));
    assert(all(strcmp({I.restitutionModel},'resmlp')) && numel(unique([I.e]))>1);
    for k=1:numel(I)
        a = I(k);
        v = [a.vrx;a.vry;a.vrz];
        normal = [a.nx;a.ny;a.nz];
        assert(abs(a.nnInput(1)-abs(dot(v,normal)))<1e-10);
        assert(abs(a.nnInput(2)-norm(cross(v,normal)))<1e-10);
        assert(abs(a.nnInput(3)-a.d*1000)<1e-12);
        assert(a.nnInput(4)>=0 && abs(norm(a.nnInput(4:7))-1)<1e-12);
        assert(a.impactConverged && a.e>=0 && a.e<=1 && a.WC<0);
        assert(abs(a.nnRatio-a.e^2)<1e-12 && abs(a.WR-a.nnRatio*abs(a.WC))<1e-10);
    end

    cfg.contact.restitutionModel = 'constant';
    cfg.contact.e = 0;
    baseline = run_model(cfg);
    Z = baseline.allEvents;
    assert(all([Z.e]==0) && all([Z.WR]==0) && all(isnan([Z.nnRatio])));
    assert(E(1).t==Z(1).t && E(1).K_absoluteTotal==Z(1).K_absoluteTotal);
    assert(norm(E(1).vR_post-Z(1).vR_post)>1e-6);
    assert(norm(E(1).omegaAbsR_post-Z(1).omegaAbsR_post)>1e-6);

    % Trigger a real upstream crossing before any solid contact.
    cfg.contact.restitutionModel = 'resmlp';
    cfg.initial.relativeVelocity = [-2000;0;0];
    crossing = run_model(cfg);
    X = crossing.terminalEvents;
    assert(isscalar(X) && strcmp(X.eventKind,'exit') && X.faceID==5);
    assert(X.J==0 && X.WR==0 && isnan(X.nnRatio) && strcmp(X.restitutionModel,'none'));
    fprintf('PASS | reference inputs, %d contact updates, zero-e comparison, free exit.\n',numel(I));
end
