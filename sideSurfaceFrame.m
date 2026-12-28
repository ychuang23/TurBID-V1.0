function frame = sideSurfaceFrame(chm, faceID, event)
%SIDESURFACEFRAME Local (s,r) basis for a blade/gap surface in x-axial axes.
% s follows the installed chord; s=0 is the axial installation centre.
% gamma=atan2(-y,z), so the radial direction is [0;-sin(gamma);cos(gamma)].
% SPDX-License-Identifier: GPL-3.0-only
    if nargin < 3, event = struct(); end
    if ismember(faceID, [3 31 32])
        gamma = -chm.alpha;
    elseif ismember(faceID, [4 33 34])
        gamma = chm.alpha;
    elseif faceID == 7
        gamma = 0;
    elseif faceID == 9
        if ~isfield(event,'bladeIndex') || isempty(event.bladeIndex) || ~isfinite(event.bladeIndex)
            error('blade:MissingBladeIndex','Other-blade events require bladeIndex.');
        end
        pitchDeg = scalarField(chm,'pitchDeg',chm.degree);
        gamma = deg2rad(event.bladeIndex*pitchDeg);
    else
        error('blade:SideFace', 'Face %d is not a blade/gap side surface.',faceID);
    end
    angle = scalarField(event,'installationAngleDeg',scalarField(event,'ang_deg',chm.installationAngleDeg));
    offset = scalarField(event,'axialOffset',chm.bladeAxialOffset);
    chord = scalarField(event,'rootChord',chm.rootChord);
    frame.radial = [0;-sin(gamma);cos(gamma)];
    frame.axisPoint = [offset;0;0];
    frame.center = frame.axisPoint + 0.5*(chm.Rin+chm.Rout)*frame.radial;
    frame.chord = blade.rotAxisAngle(frame.radial,deg2rad(angle))*[1;0;0];
    if isfield(event,'targetChordDir') && numel(event.targetChordDir)==3 && all(isfinite(event.targetChordDir(:))) && norm(event.targetChordDir)>0
        frame.chord = event.targetChordDir(:)/norm(event.targetChordDir);
    end
    if isfield(event,'targetSpanDir') && numel(event.targetSpanDir)==3 && all(isfinite(event.targetSpanDir(:))) && norm(event.targetSpanDir)>0
        frame.radial = event.targetSpanDir(:)/norm(event.targetSpanDir);
    end
    axialProjection = frame.chord(1);
    if abs(axialProjection) < 1e-10
        error('blade:SideAxialProjection','A chord perpendicular to x has no finite axial s bounds.');
    end
    frame.sAxial = sort(([chm.xmin chm.xmax]-offset)/axialProjection);
    frame.sBlade = [-chord/2 chord/2];
    if ismember(faceID,[3 4 7 9])
        frame.sRange = frame.sBlade;
    elseif ismember(faceID,[31 33])
        frame.sRange = [frame.sAxial(1),frame.sBlade(1)];
    else
        frame.sRange = [frame.sBlade(2),frame.sAxial(2)];
    end
    % Span from the fixed root plane, measured along the target span direction.
    frame.rRange = [0,chm.Rout-chm.Rin];
end

function value = scalarField(s,name,fallback)
    value = fallback;
    if isfield(s,name) && ~isempty(s.(name)) && isscalar(s.(name)) && isfinite(s.(name))
        value = s.(name);
    end
end
