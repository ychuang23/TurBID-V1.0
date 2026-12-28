function [beta,phi,okInc] = eventIncidence(E,faceID,chm)
%EVENTINCIDENCE Centroid-relative incidence and tangential direction in radians.
% beta=atan2(|v_t|,abs(v_n)) is in [0,pi/2]; velocity zero gives NaN.
% Blade/gap phi=atan2(v_t.e_r,v_t.e_xprime). e_xprime is the installed chord
% direction (zero angle: +global x); e_r points root to tip. Neither reference
% direction is reversed when the actual surface normal changes sign.
% Cylinders retain their original physical reference: gamma direction first,
% axial +x second. Axial planes retain old +circumferential first (-y), +z second.
% SPDX-License-Identifier: GPL-3.0-only
    beta = nan(numel(E),1); phi = beta; okInc = false(numel(E),1);
    if ~all(isfield(E,{'vrx','vry','vrz'})), return; end
    for k = 1:numel(E)
        velocity = [E(k).vrx;E(k).vry;E(k).vrz];
        if ~all(isfinite(velocity)) || norm(velocity)==0, continue; end
        p = [E(k).x;E(k).y;E(k).z];
        n = eventNormal(E(k),faceID,chm,p);
        if ~all(isfinite(n)) || norm(n)==0, continue; end
        n = n/norm(n);
        vn = dot(velocity,n);
        vt = velocity-vn*n;
        beta(k) = atan2(norm(vt),abs(vn));
        okInc(k) = true; % A purely normal event has valid beta=0, phi=NaN.
        if norm(vt) <= 1e-12*norm(velocity), continue; end
        switch faceID
            case {1,2,200}
                gamma = atan2(-p(2),p(3));
                t1 = [0;-cos(gamma);-sin(gamma)];
                t2 = [1;0;0];
            case {3,4,7,9,31,32,33,34}
                frame = blade.sideSurfaceFrame(chm,faceID,E(k));
                t1 = frame.chord-dot(frame.chord,n)*n;
                t2 = frame.radial-dot(frame.radial,n)*n;
            case {5,6,8,10,11}
                t1 = [0;-1;0]; t2 = [0;0;1];
            otherwise
                continue;
        end
        if norm(t1)<1e-12 || norm(t2)<1e-12, continue; end
        t1=t1/norm(t1); t2=t2/norm(t2);
        phi(k)=atan2(dot(vt,t2),dot(vt,t1));
    end
end

function n = eventNormal(event,faceID,chm,p)
    if all(isfield(event,{'nx','ny','nz'}))
        n = [event.nx;event.ny;event.nz];
        if all(isfinite(n)) && norm(n)>0, return; end
    end
    radius = hypot(p(2),p(3));
    er = [0;p(2);p(3)]/max(radius,realmin);
    switch faceID
        case 1, n=er;
        case {2,200}, n=-er;
        case 5, n=[1;0;0];
        case {6,8}, n=[-1;0;0];
        case 10, n=[-1;0;0];
        case 11, n=[1;0;0];
        case {3,4,9,31,32,33,34}
            frame=blade.sideSurfaceFrame(chm,faceID,event);
            n=cross(frame.chord,frame.radial);
            pInside=[frame.axisPoint(1);0;0.5*(chm.Rin+chm.Rout)];
            if dot(n,pInside-frame.center)<0, n=-n; end
        otherwise, n=nan(3,1);
    end
end
