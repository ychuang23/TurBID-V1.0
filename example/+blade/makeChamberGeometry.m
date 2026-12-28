function chm = makeChamberGeometry(cfg,geom)
%MAKECHAMBERGEOMETRY Shared client/serial chamber and domain description.
% SPDX-License-Identifier: GPL-3.0-only
    rootChord = cfg.blade.rootChord;
    thickness = cfg.blade.thickness;
    axialOffset = cfg.blade.axialOffset;
    chm = struct();
    chm.machineType = cfg.rotor.machineType;
    chm.degree = cfg.blade.pitchDeg; % 仅用于最近邻方位，不定义截断扇区
    chm.bladeSlotCount = geom.bladeSlotCount;
    chm.releasedBladeNo = 2;
    chm.Rin = cfg.geometry.innerRadius;
    chm.Rout = cfg.geometry.outerRadius;
    chm.tipRadius = geom.tipRadius;
    chm.alpha = deg2rad(chm.degree);
    chm.diskHeight = cfg.geometry.diskHeight;
    chm.xmin = -chm.diskHeight/2;
    chm.xmax = chm.diskHeight/2;
    chm.inletX = cfg.domain.inletX;
    chm.outletX = cfg.domain.outletX;
    chm.domainExitPlanes = geom.domainExitPlanes;
    chm.rootChord = rootChord;
    chm.thickness = thickness;
    chm.bladeAxialOffset = axialOffset;
    chm.installationAngleDeg = geom.singleAngleDeg;
    chm.referenceInstallationAngleDeg = geom.singleAngleDeg;
    chm.nPlus0 = [0; -cos(chm.alpha); -sin(chm.alpha)];
    chm.nMinus0 = [0; cos(chm.alpha); -sin(chm.alpha)];
    chm.casingContactOffset = cfg.geometry.casingContactOffset;
    chm.axialContactOffset = cfg.geometry.axialContactOffset;
end
