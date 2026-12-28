function p2 = rotPointAroundAxis(p, A0, u, ang)
% SPDX-License-Identifier: GPL-3.0-only
    p = p(:); A0=A0(:); u=u(:);
    if norm(u)<1e-12
        p2 = p; return;
    end
    u = u / norm(u);
    R = blade.rotAxisAngle(u, ang);
    p2 = A0 + R*(p - A0);
end
