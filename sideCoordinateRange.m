function [sRange,rRange] = sideCoordinateRange(E,chm,faceID)
%SIDECOORDINATERANGE Enclose installed side bounds across event configurations.
% SPDX-License-Identifier: GPL-3.0-only
    if faceID==9
        if isempty(E), template=struct('bladeIndex',2); else, template=E(1); end
        frame = blade.sideSurfaceFrame(chm,faceID,template);
    else
        frame = blade.sideSurfaceFrame(chm,faceID);
    end
    sRange = frame.sRange;
    rRange = frame.rRange;
    for k = 1:numel(E)
        frame = blade.sideSurfaceFrame(chm,faceID,E(k));
        sRange = [min(sRange(1),frame.sRange(1)),max(sRange(2),frame.sRange(2))];
        rRange = [min(rRange(1),frame.rRange(1)),max(rRange(2),frame.rRange(2))];
    end
    if sRange(2) <= sRange(1)
        error('blade:EmptySideRange','Face %d has no positive chordwise plotting extent.',faceID);
    end
end
