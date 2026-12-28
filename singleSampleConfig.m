function child = singleSampleConfig(cfg,rpm,span,angleDeg)
%SINGLESAMPLECONFIG Reuse the serial solver without worker side effects.
% SPDX-License-Identifier: GPL-3.0-only
    child = cfg;
    child.run.batch = false;
    child.run.nSamples = 1;
    child.compute.mode = 'serial';
    child.rotor.singleRpm = rpm;
    child.fragment.spanRange = [span span];
    child.blade.installationAngleDeg = angleDeg;
    child.output.showGeometry = false;
    child.output.showInitialEachSample = false;
    child.output.exportVideo = false;
    child.output.postprocess = false;
    child.output.saveEvents = false;
    child.output.verbose = false;
end
