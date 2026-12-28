function [s,r] = sideCoordinates(E,chm)
%SIDECOORDINATES Chord s and span r measured from the fixed root tangent plane.
% R_cyl=hypot(y,z) remains a separate cylindrical-radius quantity.
% SPDX-License-Identifier: GPL-3.0-only
    s = nan(numel(E),1);
    r = nan(numel(E),1);
    for k = 1:numel(E)
        frame = blade.sideSurfaceFrame(chm,E(k).faceID,E(k));
        p = [E(k).x;E(k).y;E(k).z];
        s(k) = dot(p-frame.center,frame.chord);
        r(k) = dot(p-frame.axisPoint,frame.radial)-chm.Rin;
    end
end
