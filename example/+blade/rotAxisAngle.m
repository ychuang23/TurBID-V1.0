function R = rotAxisAngle(u, ang)
% SPDX-License-Identifier: GPL-3.0-only
    u = u(:);
    if norm(u)<1e-12, R = eye(3); return; end
    u = u / norm(u);
    ux=u(1); uy=u(2); uz=u(3);
    c = cos(ang); s = sin(ang); C = 1-c;
    R = [ ...
        c+ux*ux*C,     ux*uy*C-uz*s, ux*uz*C+uy*s; ...
        uy*ux*C+uz*s,  c+uy*uy*C,    uy*uz*C-ux*s; ...
        uz*ux*C-uy*s,  uz*uy*C+ux*s, c+uz*uz*C ];
end
