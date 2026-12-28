function [yaw, pitch, roll] = rotmToEulerZYX(R)
% SPDX-License-Identifier: GPL-3.0-only
    sp = -R(3,1);
    sp = max(min(sp,1),-1);
    pitch = asin(sp);

    if abs(cos(pitch)) < 1e-12
        roll = 0;
        yaw  = atan2(-R(1,2), R(2,2));
    else
        yaw  = atan2(R(2,1), R(1,1));
        roll = atan2(R(3,2), R(3,3));
    end
end
