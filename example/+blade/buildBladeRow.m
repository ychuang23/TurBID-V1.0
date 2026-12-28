function blades = buildBladeRow(rootChord,thickness,innerRadius,tipRadius,angleDeg,axialOffset,pitchDeg)
%BUILDBLADEROW Complete rectangular blade row, excluding the released slot 0.
% Global x is downstream. gamma=atan2(-y,z) increases about the +x axis.
% Signed bladeIndex -1/+1 denotes the forward/following nearest neighbour.
% User-facing bladeNo is 1 for slot -1, 2 for the absent slot 0, then 3,4,...
% Each blade is an OBB with local axes chord, thickness and radial span.
% SPDX-License-Identifier: GPL-3.0-only
    validateattributes(rootChord,{'numeric'},{'scalar','real','finite','positive'});
    validateattributes(thickness,{'numeric'},{'scalar','real','finite','positive'});
    validateattributes(innerRadius,{'numeric'},{'scalar','real','finite','positive'});
    validateattributes(tipRadius,{'numeric'},{'scalar','real','finite','>',innerRadius});
    validateattributes(angleDeg,{'numeric'},{'scalar','real','finite','>',-90,'<',90});
    validateattributes(axialOffset,{'numeric'},{'scalar','real','finite'});
    validateattributes(pitchDeg,{'numeric'},{'scalar','real','finite','positive','<',180});
    numberOfSlots = round(360/pitchDeg);
    assert(abs(numberOfSlots*pitchDeg-360)<1e-9,'blade:RowPitch', ...
        'Blade pitch must divide a complete 360 degree row.');
    % The root face lies on the tangent plane at the disk, so local span r=0
    % is fixed at radial height innerRadius for every installation angle.
    baseZ = innerRadius;
    tipZ = blade.tipHeightAtAngle(rootChord,thickness,tipRadius,angleDeg);
    assert(tipZ>baseZ,'blade:RowSpan','Blade tip must be outside its root.');
    template = struct('center',zeros(3,1),'half',zeros(3,1),'R',eye(3), ...
        'bladeIndex',0,'bladeNo',0,'thetaDeg',0,'faceID',0);
    blades = repmat(template,numberOfSlots-1,1);
    for slot = 1:numberOfSlots-1
        signedIndex = slot;
        if slot>numberOfSlots/2, signedIndex=slot-numberOfSlots; end
        thetaDeg = signedIndex*pitchDeg;
        baseRotation = blade.rotAxisAngle([1;0;0],deg2rad(thetaDeg));
        radialDir = baseRotation*[0;0;1];
        orientation = blade.rotAxisAngle(radialDir,deg2rad(angleDeg))*baseRotation;
        blades(slot).center = [axialOffset;0;0]+(baseZ+tipZ)/2*radialDir;
        blades(slot).half = [rootChord/2;thickness/2;(tipZ-baseZ)/2];
        blades(slot).R = orientation;
        blades(slot).bladeIndex = signedIndex;
        blades(slot).bladeNo = mod(signedIndex+1,numberOfSlots)+1;
        blades(slot).thetaDeg = thetaDeg;
        % Face 9 groups non-neighbour blades; bladeIndex retains their identity.
        if signedIndex == -1
            blades(slot).faceID = 3;
        elseif signedIndex == 1
            blades(slot).faceID = 4;
        else
            blades(slot).faceID = 9;
        end
    end
end
