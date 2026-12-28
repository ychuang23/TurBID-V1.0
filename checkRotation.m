function checkRotation()
%CHECKROTATION Rigid-body conservation, convergence and angular damping.
% SPDX-License-Identifier: GPL-3.0-only
    q0 = axisQuaternion([1; 2; -0.5], 0.8);
    Omega = [0; -15; 0];
    sphereI = 0.7*eye(3);

    % A spherical body released co-rotating remains at rest in rotor attitude.
    [q, omega] = integrate(q0, Omega, sphereI, Omega, 0.001, 200, 0);
    attitudeError = norm(blade.quatToRotm(q)-blade.quatToRotm(q0), 'fro');
    assert(attitudeError < 1e-10, 'Co-rotating attitude drifted.');
    assert(norm(omega-Omega) < 1e-10, 'Co-rotating angular rate drifted.');

    % General initial attitude, non-principal spin and a rotating frame.
    Ibody = diag([0.4, 0.7, 1.3]);
    omega0 = [1.2; -1.8; 2.4];
    Omega = [0; 3; 0];
    [~, ~, momentumError] = integrate(q0, omega0, Ibody, Omega, 0.01, 200, 0);
    assert(momentumError < 1e-10, 'Absolute angular momentum is not conserved.');

    % Energy drift must converge at second order for the asymmetric body.
    steps = [0.02, 0.01, 0.005];
    energyErrors = zeros(size(steps));
    for k = 1:numel(steps)
        [~, ~, ~, energyErrors(k)] = integrate(q0, omega0, Ibody, Omega, ...
            steps(k), round(2/steps(k)), 0);
    end
    energyErrorRatios = energyErrors(1:end-1)./energyErrors(2:end);
    assert(all(energyErrorRatios > 2.8), ...
        'Torque-free energy error did not show second-order convergence.');

    % With Omega=0, a spherical body has a constant spatial angular velocity.
    dt = 0.002;
    count = 100;
    [q, omega] = integrate(q0, omega0, sphereI, zeros(3,1), dt, count, 0);
    Rexact = blade.rotAxisAngle(omega0, norm(omega0)*dt*count) * blade.quatToRotm(q0);
    assert(norm(blade.quatToRotm(q)-Rexact,'fro') < 1e-10, 'Omega=0 attitude is inconsistent.');
    assert(norm(omega-omega0) < 1e-10, 'Omega=0 angular rate is inconsistent.');

    % The optional isotropic angular-momentum damping has an exact decay law.
    cAng = 0.3;
    [~, ~, decayError] = integrate(q0, omega0, Ibody, Omega, 0.01, 100, cAng);
    assert(decayError < 1e-10, 'Angular-momentum damping law is inconsistent.');
end

function [q, omega, maxMomentumError, maxEnergyError] = integrate(q, omega, Ibody, Omega, dt, count, cAng)
    R0 = blade.quatToRotm(q);
    L0 = R0 * Ibody * R0.' * omega;
    E0 = 0.5 * dot(omega, L0);
    maxMomentumError = 0;
    maxEnergyError = 0;
    for k = 1:count
        [q, omega] = blade.advanceFreeRotation(q, omega, Ibody, Omega, dt, cAng);
        R = blade.quatToRotm(q);
        Lrotor = R * Ibody * R.' * omega;
        rotorToInertial = blade.rotAxisAngle(Omega, norm(Omega)*k*dt);
        Linertial = rotorToInertial * Lrotor;
        Lexpected = exp(-cAng*k*dt) * L0;
        maxMomentumError = max(maxMomentumError, norm(Linertial-Lexpected)/norm(L0));
        energy = 0.5 * dot(omega, Lrotor);
        maxEnergyError = max(maxEnergyError, abs(energy-E0)/E0);
    end
end

function q = axisQuaternion(axis, angle)
    q = [cos(angle/2); sin(angle/2)*axis(:)/norm(axis)];
end
