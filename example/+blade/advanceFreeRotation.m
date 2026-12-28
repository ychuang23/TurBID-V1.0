function [qNew, omegaAbsRNew] = advanceFreeRotation(q, omegaAbsR, Ibody, OmegaVec, dt, cAng)
%ADVANCEFREEROTATION Torque-free rigid-body rotation in rotating coordinates.
% q maps body coordinates to rotor coordinates, scalar quaternion first.
% omegaAbsR is ABSOLUTE angular velocity expressed in rotor coordinates.
% OmegaVec is the constant angular velocity of the rotor coordinate frame.
% Thus the quaternion rate uses omegaRelR = omegaAbsR - OmegaVec.
%
% Rotor-coordinate angular momentum satisfies
%   dL_R/dt = -cross(OmegaVec,L_R) - cAng*L_R.
% Its transport is integrated exactly for constant OmegaVec/cAng. An explicit
% midpoint attitude update uses quaternion exponentials on the LEFT. This is
% second order in time; it preserves absolute angular momentum when cAng=0,
% but does not exactly conserve kinetic energy for an asymmetric body.
% cAng (1/s) represents an isotropic damping torque -cAng*L, not aerodynamics.
% SPDX-License-Identifier: GPL-3.0-only

    q = blade.normalizeQuaternion(q);
    omegaAbsR = omegaAbsR(:);
    OmegaVec = OmegaVec(:);
    R0 = blade.quatToRotm(q);
    L0 = R0 * (Ibody * (R0.' * omegaAbsR));

    rotorRate = norm(OmegaVec);
    transportHalf = blade.rotAxisAngle(OmegaVec, -rotorRate*dt/2);
    Lhalf = exp(-cAng*dt/2) * (transportHalf * L0);

    % Predict orientation at the midpoint using the initial spatial rate.
    qHalf = advanceQuaternionSpatial(q, omegaAbsR - OmegaVec, dt/2);
    Rhalf = blade.quatToRotm(qHalf);
    omegaAbsRHalf = Rhalf * (Ibody \ (Rhalf.' * Lhalf));

    % Midpoint spatial rate advances the attitude over the full interval.
    qNew = advanceQuaternionSpatial(q, omegaAbsRHalf - OmegaVec, dt);
    Lnew = exp(-cAng*dt/2) * (transportHalf * Lhalf);
    Rnew = blade.quatToRotm(qNew);
    omegaAbsRNew = Rnew * (Ibody \ (Rnew.' * Lnew));
end

function qNew = advanceQuaternionSpatial(q, omegaSpatial, dt)
% The quaternion exponential avoids norm drift in a constant-rate substep.
    rotationVector = dt * omegaSpatial;
    angle = norm(rotationVector);
    if angle == 0
        qNew = q;
        return;
    end
    dq = [cos(angle/2); (sin(angle/2)/angle) * rotationVector];
    qNew = blade.normalizeQuaternion(blade.multiplyQuaternion(dq, q));
end
