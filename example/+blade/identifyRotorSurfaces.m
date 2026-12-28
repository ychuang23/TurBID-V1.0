function identity = identifyRotorSurfaces(machineType,OmegaVec,rootPosition,bodyToRotor)
%IDENTIFYROTORSURFACES Fix body-face names from machine type and release geometry.
%   Call once at release/installation, then keep the returned identity attached
%   to the body during detached motion. Do not re-identify it from flight pose.
%   rootPosition is measured from the rotor-axis origin in the rotor basis.
%   U=OmegaVec x rootPosition, nPlus=bodyToRotor(:,2). Their dot product tells
%   whether the body's +y' face points in the rotation direction.
%   Conventional axial turbine: rotation-facing face is back (suction side).
%   Conventional axial compressor/fan: rotation-facing face is pressure side.
%   This is a flat-plate surface-label convention; real curved blades may
%   instead carry authoritative pressure/back labels from their geometry.
%   machineType is selected by the caller; work direction is not inferred
%   from a flat plate's installation angle.
% SPDX-License-Identifier: GPL-3.0-only

    if ~((ischar(machineType) && isrow(machineType)) || ...
            (isstring(machineType) && isscalar(machineType)))
        error('blade:MachineType','machineType must be turbine or compressor.');
    end
    machineType = lower(strtrim(char(machineType)));
    if ~ismember(machineType,{'turbine','compressor'})
        error('blade:MachineType','Unsupported machineType "%s"; choose turbine or compressor.',machineType);
    end
    validateattributes(OmegaVec,{'numeric'},{'real','finite','vector','numel',3});
    validateattributes(rootPosition,{'numeric'},{'real','finite','vector','numel',3});
    validateattributes(bodyToRotor,{'numeric'},{'real','finite','size',[3,3]});
    if norm(bodyToRotor.'*bodyToRotor-eye(3),'fro')>1e-8 || abs(det(bodyToRotor)-1)>1e-8
        error('blade:SurfaceRotation','bodyToRotor must be a proper rotation matrix.');
    end
    U = cross(OmegaVec(:),rootPosition(:));
    speed = norm(U);
    if ~isfinite(speed) || speed==0
        error('blade:SurfaceIdentityDegenerate', ...
            'Cannot identify pressure/back sides when local rotor speed U is zero.');
    end
    nPlus = bodyToRotor(:,2);
    alignment = dot(U/speed,nPlus);
    if abs(alignment)<=1e-10
        error('blade:SurfaceIdentityDegenerate', ...
            'Cannot identify pressure/back sides when U is tangent to the body y faces.');
    end
    forwardSign = sign(alignment);
    if strcmp(machineType,'turbine')
        backSign = forwardSign;
        pressureSign = -forwardSign;
        basis = ['Flat-plate label convention for an axial turbine: the rotation-facing side is back. ' ...
            'Body signs are fixed from dot(cross(Omega,rootPosition),R(:,2)) at release; ' ...
            'machine type is caller-specified, not inferred from installation angle.'];
    else
        pressureSign = forwardSign;
        backSign = -forwardSign;
        basis = ['Flat-plate label convention for an axial compressor/fan: the rotation-facing side is pressure. ' ...
            'Body signs are fixed from dot(cross(Omega,rootPosition),R(:,2)) at release; ' ...
            'machine type is caller-specified, not inferred from installation angle.'];
    end
    identity = struct('pressureSideSign',pressureSign,'backSideSign',backSign, ...
        'machineType',machineType,'basis',basis);
end
