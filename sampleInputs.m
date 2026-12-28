function design = sampleInputs(cfg,geom)
%SAMPLEINPUTS Generate one client-side design shared by serial/CPU execution.
% Columns are kept as named vectors so completed samples can be reassembled
% in their original order regardless of process-worker completion order.
% SPDX-License-Identifier: GPL-3.0-only
    if cfg.run.batch
        if isempty(which('lhsdesign')) || ~license('test','Statistics_Toolbox')
            error('blade:SamplingToolbox', ...
                ['Batch sampling requires Statistics and Machine Learning Toolbox ' ...
                 '(lhsdesign). Set cfg.run.batch = false for a fixed case.']);
        end
        previousRng = rng;
        restoreRng = onCleanup(@() rng(previousRng)); %#ok<NASGU>
        rng(cfg.run.seed);
        U = lhsdesign(cfg.run.nSamples,3);
        design.rpm = cfg.rotor.rpmRange(1)+diff(cfg.rotor.rpmRange)*U(:,1);
        design.span = cfg.fragment.spanRange(1)+diff(cfg.fragment.spanRange)*U(:,2);
        design.angleDeg = geom.installationAngleRangeDeg(1)+diff(geom.installationAngleRangeDeg)*U(:,3);
    else
        design.rpm = cfg.rotor.singleRpm;
        design.span = mean(cfg.fragment.spanRange);
        design.angleDeg = geom.singleAngleDeg;
    end
    % Identify once in the installed rotor, never from a tumbling debris pose.
    for sample=1:numel(design.rpm)
        omega=[-design.rpm(sample)*2*pi/60;0;0];
        root=[cfg.blade.axialOffset;0;cfg.geometry.innerRadius];
        rotation=blade.rotAxisAngle([0;0;1],deg2rad(design.angleDeg(sample)));
        identity=blade.identifyRotorSurfaces(cfg.rotor.machineType,omega,root,rotation);
        design.surfaceIdentity(sample,1)=identity;
    end
end
