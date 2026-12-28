function [u,v,KE,info] = eventSurfaceCoordinates(E,faceID,chm)
%EVENTSURFACECOORDINATES Intrinsic plotting axes for the x-axial convention.
% SPDX-License-Identifier: GPL-3.0-only
    X = [E.x].'; Y = [E.y].'; Z = [E.z].'; KE = [E.KE].';
    switch faceID
        case {1,2,200}
            u = atan2(-Y,Z); v = X;
            info.surfaceType = 'cylinder';
            info.uLabel = '\gamma (rad)'; info.vLabel = 'x (m)';
            info.uRange = [-pi,pi];
            if faceID == 1
                info.Rref = chm.Rin;
                info.vRange = [chm.xmin,chm.xmax];
            else
                info.Rref = chm.Rout;
                info.vRange = [chm.inletX,chm.outletX];
            end
        case {3,4,9}
            [u,v] = blade.sideCoordinates(E,chm);
            [info.uRange,info.vRange] = blade.sideCoordinateRange(E,chm,faceID);
            info.surfaceType = 'alpha_plane';
            info.uLabel = 's (m)'; info.vLabel = 'r (m)'; info.Rref = NaN;
        case {5,6,10,11}
            u = Y; v = Z;
            info.surfaceType = 'x_plane';
            info.uLabel = 'y (m)'; info.vLabel = 'z (m)';
            info.uRange = [-chm.Rout,chm.Rout];
            info.vRange = [-chm.Rout,chm.Rout];
            if ismember(faceID,[10 11])
                info.uRange = [-chm.Rin,chm.Rin];
                info.vRange = [-chm.Rin,chm.Rin];
            end
            info.Rref = NaN;
        otherwise
            u = Y; v = Z;
            info.surfaceType = 'generic';
            info.uLabel = 'y (m)'; info.vLabel = 'z (m)';
            info.uRange = [min(u),max(u)]; info.vRange = [min(v),max(v)];
            info.Rref = NaN;
    end
end
