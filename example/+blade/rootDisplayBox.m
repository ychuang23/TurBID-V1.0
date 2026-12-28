function displayBox = rootDisplayBox(physicalBox,innerRadius)
%ROOTDISPLAYBOX Render-only root extension into the disk cylinder.
% The input OBB remains unchanged. The output's radial top is unchanged;
% only its displayed bottom is lowered so the complete root section enters
% the disk. This helper must not be used to construct collision geometry.
% SPDX-License-Identifier: GPL-3.0-only
    displayBox = physicalBox;
    radialDir = physicalBox.R(:,3);
    circumDir = cross(radialDir,[1;0;0]);
    circumDir = circumDir/norm(circumDir);
    halfCircum = physicalBox.half(1)*abs(dot(physicalBox.R(:,1),circumDir)) ...
        + physicalBox.half(2)*abs(dot(physicalBox.R(:,2),circumDir));
    assert(halfCircum<innerRadius,'blade:RootDisplayWidth', ...
        'The displayed root section must fit within the disk radius.');
    physicalBottom = dot(physicalBox.center,radialDir)-physicalBox.half(3);
    assert(abs(physicalBottom-innerRadius)<1e-9,'blade:RootDisplayBase', ...
        'Only root-attached boxes with physical base at Rin may be extended.');
    displayedBottom = sqrt(innerRadius^2-halfCircum^2)-1e-6;
    extension = physicalBottom-displayedBottom;
    displayBox.center = physicalBox.center-extension/2*radialDir;
    displayBox.half(3) = physicalBox.half(3)+extension/2;
    displayBox.isOBB = true;
end
