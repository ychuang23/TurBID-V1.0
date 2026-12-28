function [e,RE,x] = predictRestitution(net,vRel,n,span,q)
%PREDICTRESTITUTION Evaluate the 7-input ResMLP for one pre-impact state.
% vRel: target-relative COM velocity [m/s], n: unit surface normal,
% span: detached height [m], q: scalar-first body-to-rotor quaternion.
% The network estimates a kinetic-energy ratio. Treating that ratio as
% WR/abs(WC) is the modelling assumption of the example.
% SPDX-License-Identifier: GPL-3.0-only
    vn = dot(vRel,n);
    vt = norm(vRel-vn*n);
    % Old axes (thickness, chord, span) from (chord, thickness, span).
    % Apply the same proper basis change to rotor and body: R_old=P*R*P'.
    % P = [0 -1 0; 1 0 0; 0 0 1]. Canonicalize the quaternion sign.
    q = blade.normalizeQuaternion(q);
    q = [q(1),-q(3),q(2),q(4)];
    if q(1)<0, q=-q; end
    x = [abs(vn),vt,1000*span,q];
    % Fold the normal velocity as in the acute COM incidence angle.
    % The signed contact-point velocity has already triggered the impact.
    h = single((x-net.mu)./net.sigma);
    h = max(0,h*net.Win+net.bin);
    for k=1:5
        z = max(0,h*net.W1(:,:,k)+net.b1(:,:,k));
        h = max(0,h+(z*net.W2(:,:,k)+net.b2(:,:,k)));
    end
    logit = double(h*net.Wout+net.bout);
    assert(isfinite(logit),'blade:NetworkPrediction','Nonfinite network output.');
    RE = 1/(1+exp(-logit));
    e = sqrt(RE);
end
