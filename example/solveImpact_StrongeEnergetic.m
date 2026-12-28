function [v, omega, out] = solveImpact_StrongeEnergetic( ...
    v, omega, m, IwInv, rC, n, vWall, contactCfg)
%SOLVEIMPACT_STRONGEENERGETIC Contact impact parametrized by normal impulse.
% e^2 = WR/|WC|. All velocities share one basis; omega here is RELATIVE to
% that basis' rotating frame, and vWall is the wall velocity in that frame.
% Frozen contact geometry/inertia, Coulomb friction, and explicit impulse
% integration. Step limits follow slip-direction change and deceleration.
% Compression-end, slip-stop and restitution-work events truncate a step;
% such final event steps may be smaller than dpMin.
% SPDX-License-Identifier: GPL-3.0-only

    e = contactCfg.e;
    validateattributes(e,{'numeric'},{'real','finite','scalar','>=',0,'<=',1});
    energyRatio = e^2;
    mus = contactCfg.muStatic;
    mud = contactCfg.muDynamic;
    opts = contactCfg.impulse;
    n = n(:)/norm(n);
    [t1,t2] = buildTangentialBasis(n);
    T = [t1,t2];
    S = skew(rC);
    M = eye(3)/m-S*IwInv*S;
    A = T.'*M*T;
    b = T.'*M*n;
    if rcond(A) <= opts.matrixRcondTol
        error('blade:SingularTangentialMobility','Tangential contact mobility is ill-conditioned.');
    end

    p = 0; WC = 0; WR = 0;
    pComp = NaN;
    phase = 1;
    nextStep = opts.dpInitial;
    slipStops = 0;
    stickSteps = 0;
    u = v+cross(omega,rC)-vWall;
    if dot(u,n) >= 0
        out = impactRecord(0,0,0,0,0,e,energyRatio,0,0);
        return;
    end

    for k = 1:opts.maxSteps
        u = v+cross(omega,rC)-vWall;
        vn = dot(u,n);
        ut = T.'*u;
        speed = norm(ut);
        [friction,sticking] = tangentialFlow(ut,A,b,mus,mud,opts.slipSpeedTol);
        dPdp = n+T*friction;
        accel = M*dPdp;
        an = dot(accel,n);
        at = T.'*accel;
        dp = min(nextStep,opts.dpMax);
        slipStop = false;

        if speed > opts.slipSpeedTol
            % A large constant sliding velocity needs no small impulse step.
            % Limit changes of direction and relative speed, not speed itself.
            parallel = dot(ut,at)/speed;
            perpendicular = norm(at-parallel*ut/speed);
            if perpendicular > 0
                dp = min(dp,opts.maxSlipDirectionChange*speed/perpendicular);
            end
            if parallel < 0
                closestP = -dot(ut,at)/max(dot(at,at),realmin);
                closestSpeed = norm(ut+closestP*at);
                if closestSpeed <= opts.slipSpeedTol
                    % Exact affine slip-stop event for this explicit flow.
                    if closestP <= dp
                        dp = closestP;
                        slipStop = true;
                    end
                else
                    dp = min(dp,opts.maxSlipDecreaseFraction*speed/(-parallel));
                end
            end
        end

        compressionEnd = false;
        restitutionEnd = false;
        if phase == 1 && an > 0
            dpNormal = max(0,-vn/an);
            if dpNormal <= dp
                dp = dpNormal;
                compressionEnd = true;
                slipStop = false; % simultaneous slip is detected next time
            end
        elseif phase == 2
            remainingWork = energyRatio*abs(WC)-WR;
            % With frozen flow, W(dp)=vn*dp+an*dp^2/2.
            stepWork = vn*dp+0.5*an*dp^2;
            if stepWork >= remainingWork
                lo = 0; hi = dp;
                for j = 1:52
                    mid = 0.5*(lo+hi);
                    if vn*mid+0.5*an*mid^2 < remainingWork
                        lo = mid;
                    else
                        hi = mid;
                    end
                end
                dp = 0.5*(lo+hi);
                restitutionEnd = true;
                slipStop = false;
            elseif vn+an*dp <= 0
                error('blade:RestitutionInterrupted', ...
                    'Normal velocity became nonpositive before the Stronge work target.');
            end
        end
        if ~(isfinite(dp) && dp >= 0)
            error('blade:InvalidImpulseStep','Impulse step is not finite and nonnegative.');
        end

        dP = dp*dPdp;
        v = v+dP/m;
        omega = omega+IwInv*cross(rC,dP);
        work = vn*dp+0.5*an*dp^2;
        p = p+dp;
        stickSteps = stickSteps+sticking;
        slipStops = slipStops+slipStop;
        if phase == 1
            WC = WC+work;
            if compressionEnd
                pComp = p;
                if energyRatio == 0
                    out = impactRecord(p,pComp,WC,0,k,e,energyRatio,slipStops,stickSteps);
                    return;
                end
                phase = 2;
            end
        else
            WR = WR+work;
            if restitutionEnd
                WR = energyRatio*abs(WC);
                out = impactRecord(p,pComp,WC,WR,k,e,energyRatio,slipStops,stickSteps);
                return;
            end
        end
        % Event refinement can reduce dp below dpMin. Subsequent proposals
        % recover without carrying an artificially tiny event step forever.
        nextStep = min(opts.dpMax,max(opts.dpMin,dp*opts.stepGrowth));
        if compressionEnd || slipStop
            nextStep = min(opts.dpMax,max(nextStep,opts.dpInitial));
        end
    end
    error('blade:ImpactStepLimit', ...
        ['Impact did not reach the Stronge stopping condition in %d steps ' ...
         '(normal speed %.6g m/s, impulse %.6g N*s). Review impulse settings.'], ...
        opts.maxSteps,dot(v+cross(omega,rC)-vWall,n),p);
end

function [friction,sticking] = tangentialFlow(ut,A,b,mus,mud,speedTol)
    speed = norm(ut);
    sticking = false;
    if speed > speedTol
        friction = -mud*ut/speed;
        return;
    end
    required = -A\b;
    if norm(required) <= mus
        friction = required;
        sticking = true;
        return;
    end
    if mud == 0
        friction = zeros(2,1);
        return;
    end
    % At zero slip, choose a direction s consistent with its emerging slip
    % acceleration: b-mud*A*s = lambda*s, |s|=1, lambda>=0.
    % This also handles anisotropic tangential mobility consistently.
    lo = 0;
    hi = max(norm(b),eps);
    while norm((mud*A+hi*eye(2))\b) > 1
        hi = 2*hi;
    end
    for j = 1:52
        mid = 0.5*(lo+hi);
        if norm((mud*A+mid*eye(2))\b) > 1
            lo = mid;
        else
            hi = mid;
        end
    end
    direction = (mud*A+0.5*(lo+hi)*eye(2))\b;
    direction = direction/max(norm(direction),realmin);
    friction = -mud*direction;
end

function out = impactRecord(p,pComp,WC,WR,steps,e,energyRatio,slipStops,stickSteps)
    out = struct('p_end',p,'p_comp_end',pComp,'WC',WC,'WR',WR, ...
        'steps',steps,'converged',true,'e',e,'energyRatio',energyRatio, ...
        'slipStops',slipStops,'stickSteps',stickSteps);
end

function [t1,t2] = buildTangentialBasis(n)
    ref = [1;0;0];
    if abs(dot(ref,n)) > 0.9, ref = [0;1;0]; end
    t1 = ref-dot(ref,n)*n;
    t1 = t1/norm(t1);
    t2 = cross(n,t1);
end

function S = skew(a)
    S = [0,-a(3),a(2);a(3),0,-a(1);-a(2),a(1),0];
end
