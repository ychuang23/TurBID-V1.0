function tipZ = tipHeightAtAngle(rootChord, thickness, tipRadius, angleDeg)
%TIPHEIGHTATANGLE 保证绕 z 安装后的最外顶角径向位置等于 tipRadius。
% SPDX-License-Identifier: GPL-3.0-only
    a = deg2rad(angleDeg);
    halfExtentY = abs(sin(a))*rootChord/2 + abs(cos(a))*thickness/2;
    if any(halfExtentY >= tipRadius)
        error('blade:TipPlacement', 'Section width at the specified angle exceeds tip radius.');
    end
    tipZ = sqrt(tipRadius^2 - halfExtentY.^2);
end
