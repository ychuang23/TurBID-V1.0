function [pc, v, q, omegaAbsR, evOut, lastBounceFace, stopNow] = ...
    ResolveContactsImpulse_AnnularSector(pc, v, q, omegaAbsR, m, Ibody, chm, obs, Vb, ...
        sampleID, tNow, lastBounceFace, contactCfg, contactState)
%RESOLVECONTACTSIMPULSE_ANNULARSECTOR Resolve solid impacts and axial exits.
    % At each solid impact choose a fresh Stronge e before impulse integration.
    % v is COM velocity relative to the rotating frame.
    % omegaAbsR is absolute angular velocity expressed in the rotating basis.
    % Contact kinematics use omegaRel = omegaAbsR - OmegaVec.
    % Only true inlet/outlet planes create exit events, without impulses.
% SPDX-License-Identifier: GPL-3.0-only
    if nargin < 14
        contactState = legacyContactState();
    end
    OmegaWallVec = contactState.OmegaWallVec;
    ICmeta = contactState.ICmeta;
    chmRot = contactState.chmRot;
    containPE = contactState.containPE;

    OmegaVec = -OmegaWallVec;
    evOut = [];
    stopNow = false;

    R = blade.quatToRotm(q);
    Iw = R*Ibody*R.';
    IwInv = inv(Iw);
    rows = chmRot.blades;
    if isempty(rows)
        rowCenters = zeros(3,0);
        rowRadiusSquared = zeros(1,0);
    else
        rowCenters = reshape([rows.center],3,[]);
        rowRadiusSquared = sum(reshape([rows.half],3,[]).^2,1);
    end

    % Full 360-degree domain. Virtual sector and trailing-edge planes exert
    % no forces and create no output events. The actual rectangular blades
    % use all six OBB surfaces, including their finite root/tip/chord ends.
    % First resolve all solid-contact vertices, then check true domain exits.
    % An exit still means FIRST VERTEX crossing, not whole-fragment passage.
    for pass = 1:2
        for i = 1:size(Vb,1)
            rC = R*Vb(i,:).';
            pC = pc+rC; % refresh after previous position corrections
            nList = zeros(3,0); penList = []; idList = [];
            rowList = []; axisList = []; signList = [];
            if pass == 1
                % Objects outside the configured domain are not simulated.
                if pC(1)<chmRot.inletX || pC(1)>chmRot.outletX
                    continue;
                end
                Rcyl = hypot(pC(2),pC(3));
                if Rcyl>0
                    er = [0;pC(2)/Rcyl;pC(3)/Rcyl];
                else
                    er = [0;0;1]; % only relevant to a point exactly on the axis
                end
                % The disk is a FINITE solid cylinder, including both end caps.
                if pC(1)>chm.xmin && pC(1)<chm.xmax && Rcyl<chm.Rin
                    [penDisk,which] = min([chm.Rin-Rcyl,pC(1)-chm.xmin,chm.xmax-pC(1)]);
                    diskNormals = [er,[-1;0;0],[1;0;0]];
                    diskIDs = [1,10,11];
                    appendCandidate(diskNormals(:,which),penDisk,diskIDs(which),0,NaN,NaN);
                end
                % The casing spans the entire independently configured domain.
                if Rcyl>chmRot.Rout_eff
                    appendCandidate(-er,Rcyl-chmRot.Rout_eff,2,0,NaN,NaN);
                end
                % Bounding-sphere rejection keeps all 89 physical blades active
                % while only doing OBB transforms near the current vertex.
                near = find(sum((rowCenters-pC).^2,1)<rowRadiusSquared);
                for j = near
                    [inside,penBox,nBox,surfaceAxis,surfaceSign] = pointOBBContact(pC,rows(j));
                    if inside
                        appendCandidate(nBox,penBox,rows(j).faceID,j,surfaceAxis,surfaceSign);
                    end
                end
                % Residual root contributes to dynamics, but not output statistics.
                if isfield(obs,'isOBB') && obs.isOBB
                    [inside,penBox,nBox,surfaceAxis,surfaceSign] = pointOBBContact(pC,obs);
                    if inside
                        appendCandidate(nBox,penBox,7,-1,surfaceAxis,surfaceSign);
                    end
                end
            else
                if pC(1)<chmRot.inletX
                    appendCandidate([1;0;0],chmRot.inletX-pC(1),5,0,NaN,NaN);
                elseif pC(1)>chmRot.outletX
                    appendCandidate([-1;0;0],pC(1)-chmRot.outletX,6,0,NaN,NaN);
                end
            end
            if isempty(penList), continue; end
            [pen,selected] = max(penList);
            n = nList(:,selected);
            n = n/norm(n);
            faceID_raw = idList(selected);
            faceID = faceID_raw;
            targetRow = rowList(selected);
            targetSurfaceAxis = axisList(selected);
            targetSurfaceSign = signList(selected);
            isExit = pass==2;
            termCode = 0;
            if isExit
                termCode = 51+(faceID_raw==6);
            else
                pc = pc+pen*n;
                pC = pc+rC;
            end

            % Pre-event states, all expressed in the rotating coordinate basis.
            v_pre = v;
            omegaAbs_pre = omegaAbsR;
            omegaRel_pre = omegaAbs_pre - OmegaVec;
            q_pre = q;
            vG = v_pre;
            Vabs_pre = v_pre + cross(OmegaVec, pc);
            vP = v_pre + cross(omegaRel_pre, rC);

            vWall = zeros(3,1);
            vRel = v_pre; % COM relative to rotor-attached surfaces
            if faceID_raw == 2
                vWall = cross(OmegaWallVec,pC); % stationary casing in rotating frame
                vRel = Vabs_pre; % COM relative to stationary casing, at the COM
            end
            vRel_cp = vP - vWall;
            vn_rel_cp = dot(vRel_cp,n);
            if vn_rel_cp >= 0
                continue;
            end

            % Geometry-only acute incidence angles; keep signed normal speeds
            % separately. Contact triggering above remains strictly signed.
            normalSpeedCentroid = dot(vRel,n);
            beta_in = acuteIncidenceAngle(vRel,n);
            beta_contact = acuteIncidenceAngle(vRel_cp,n);
            qn = blade.normalizeQuaternion(q_pre);
            [yaw_in,pitch_in,roll_in] = blade.rotmToEulerZYX(blade.quatToRotm(qn));
            nnInput = nan(1,7);
            nnRatio = NaN;
            if isExit
                eventKind = 'exit';
                source = 'none';
                impactInfo = struct('p_comp_end',0,'p_end',0,'WC',0,'WR',0, ...
                    'steps',0,'converged',true,'e',0,'energyRatio',0);
            else
                eventKind = 'impact';
                source = contactCfg.restitutionModel;
                localContact = contactCfg;
                if strcmp(source,'resmlp')
                    if ~isfield(contactState,'restitutionNetwork') || isempty(contactState.restitutionNetwork)
                        contactState.restitutionNetwork = blade.loadRestitutionNetwork();
                    end
                    [localContact.e,nnRatio,nnInput] = blade.predictRestitution( ...
                        contactState.restitutionNetwork,vRel,n,ICmeta.d,qn);
                elseif ~strcmp(source,'constant')
                    error('blade:RestitutionModel','Unknown restitution model.');
                end
                [v, omegaRelAfter, impactInfo] = solveImpact_StrongeEnergetic( ...
                    v_pre,omegaRel_pre,m,IwInv,rC,n,vWall,localContact);
                omegaAbsR = omegaRelAfter + OmegaVec;
            end
            e = impactInfo.e;
            energyRatio = impactInfo.energyRatio;
            pComp = impactInfo.p_comp_end;
            pEnd = impactInfo.p_end;
            if faceID_raw==7
                if pEnd>0, lastBounceFace=7; end
                continue; % root physics retained; no root event/statistical output
            end

            % Separate translation/spin and relative/absolute frame conventions.
            K_translationRel = 0.5*m*dot(v_pre,v_pre);
            K_rotationRel = 0.5*omegaRel_pre.'*Iw*omegaRel_pre;
            K_translationAbs = 0.5*m*dot(Vabs_pre,Vabs_pre);
            K_rotationAbs = 0.5*omegaAbs_pre.'*Iw*omegaAbs_pre;
            K_frameTotal = K_translationRel + K_rotationRel;
            K_absoluteTotal = K_translationAbs + K_rotationAbs;

            % Compare absolute pre-impact energy with the casing threshold.
            if faceID_raw == 2
                Epmin = calcContainmentPotentialEnergyMin(ICmeta.w,ICmeta.h,ICmeta.d,containPE);
                if K_absoluteTotal > Epmin
                    faceID = 200;
                    termCode = 200;
                end
            end
            if ~isExit && targetRow>0 && pEnd>0
                termCode = 300; % first actual strike on any other blade ends sample
            end
            if ~isExit && ismember(faceID,[1,3,4,9,10,11])
                KE = K_frameTotal;
                KE_type = 1;
            else
                KE = K_absoluteTotal;
                KE_type = 2;
            end

            ev = struct();
            ev.sampleID = sampleID;
            ev.t = tNow;
            ev.faceID = faceID;
            ev.eventKind = eventKind;
            ev.x = pC(1); ev.y = pC(2); ev.z = pC(3);
            ev.R_cyl = hypot(pC(2),pC(3));
            ev.r_span = NaN; % defined only on a target blade, from its root tangent plane
            ev.vx = vG(1); ev.vy = vG(2); ev.vz = vG(3);
            ev.speed = norm(vG);
            ev.KE = KE;
            ev.KE_type = KE_type;
            ev.K_translationRel = K_translationRel;
            ev.K_rotationRel = K_rotationRel;
            ev.K_translationAbs = K_translationAbs;
            ev.K_rotationAbs = K_rotationAbs;
            ev.K_frameTotal = K_frameTotal;
            ev.K_absoluteTotal = K_absoluteTotal;
            ev.K_absTranslationTotal = K_absoluteTotal; % compatibility alias
            ev.KE_rot = K_frameTotal; % compatibility alias: rotating-frame total
            ev.KE_abs = K_absoluteTotal; % compatibility alias: absolute total
            ev.omegaAbsR_pre = omegaAbs_pre;
            ev.omegaRelR_pre = omegaRel_pre;
            ev.omegaAbsR_post = omegaAbsR;
            ev.omegaRelR_post = omegaAbsR-OmegaVec;
            ev.vR_post = v;
            ev.prevFaceID = lastBounceFace;
            ev.termCode = termCode;
            ev.terminationReason = terminationReason(termCode);
            ev.nx = n(1); ev.ny = n(2); ev.nz = n(3);
            ev.vrx = vRel(1); ev.vry = vRel(2); ev.vrz = vRel(3);
            ev.vpx = vP(1); ev.vpy = vP(2); ev.vpz = vP(3);
            ev.vrpx = vRel_cp(1); ev.vrpy = vRel_cp(2); ev.vrpz = vRel_cp(3);
            ev.qw = qn(1); ev.qx = qn(2); ev.qy = qn(3); ev.qz = qn(4);
            ev.p0 = pComp;
            ev.J = pEnd;
            ev.restitutionModel = source;
            ev.nnRatio = nnRatio;
            ev.nnInput = nnInput;
            ev.e = e;
            ev.energyRatio = energyRatio;
            ev.RE = energyRatio; % compatibility alias: e^2
            ev.eCeq = e;
            ev.Jc = pComp;
            ev.Jr = pEnd-pComp;
            ev.eImp = e;
            ev.WC = impactInfo.WC;
            ev.WR = impactInfo.WR;
            ev.nImpSteps = impactInfo.steps;
            ev.impactConverged = impactInfo.converged;
            ev.v_in = -vn_rel_cp;
            ev.beta_in = beta_in;
            ev.beta_contact = beta_contact;
            ev.normalSpeedCentroid = normalSpeedCentroid;
            ev.normalSpeedContact = vn_rel_cp;
            ev.yaw_in = yaw_in;
            ev.pitch_in = pitch_in;
            ev.roll_in = roll_in;
            ev.depth_in = ICmeta.d;
            % Uniform schema: explicit target mesh coordinates for blade hits.
            ev.bladeNo = NaN;
            ev.bladeIndex = NaN;
            ev.targetSurfaceAxis = NaN;
            ev.targetSurfaceSign = NaN;
            ev.targetSurfaceRegion = '';
            ev.machineType = '';
            ev.pressureSideSign = NaN;
            ev.backSideSign = NaN;
            ev.targetLocalPoint = nan(3,1);
            ev.targetCenter = nan(3,1);
            ev.targetRotation = nan(3,3);
            ev.targetHalf = nan(3,1);
            ev.targetChordDir = nan(3,1);
            ev.targetSpanDir = nan(3,1);
            ev.chordCoordinate = NaN;
            if targetRow>0
                target = rows(targetRow);
                ev.bladeNo = target.bladeNo;
                ev.bladeIndex = target.bladeIndex;
                ev.targetSurfaceAxis = targetSurfaceAxis;
                ev.targetSurfaceSign = targetSurfaceSign;
                ev.targetLocalPoint = target.R.'*(pC-target.center);
                ev.targetCenter = target.center;
                ev.targetRotation = target.R;
                ev.targetHalf = target.half;
                ev.targetChordDir = target.R(:,1);
                ev.targetSpanDir = target.R(:,3);
                ev.chordCoordinate = ev.targetLocalPoint(1);
                axisOrigin = zeros(3,1);
                if isfield(ICmeta,'axialOffset'), axisOrigin(1)=ICmeta.axialOffset; end
                % Statistics reference the disk-root tangent plane, independently
                % of any root extension used only by the geometry renderer.
                ev.r_span = dot(pC-axisOrigin,ev.targetSpanDir)-chm.Rin;
            end
            ev.surfaceAxis = ev.targetSurfaceAxis; % compatibility alias
            ev.chordS = ev.chordCoordinate;
            ev.ystar = ev.chordCoordinate; % compatibility alias; not global y
            for field = {'w','h','d','rpm','r0','x0','y0','ang_deg','installationAngleDeg','rootChord','thickness','axialOffset'}
                if isfield(ICmeta,field{1})
                    ev.(field{1}) = ICmeta.(field{1});
                end
            end
            for field = {'machineType','pressureSideSign','backSideSign'}
                if isfield(ICmeta,field{1}), ev.(field{1})=ICmeta.(field{1}); end
            end
            if targetRow>0
                % Broad-face names are solid-attached identities, not contact normals.
                if targetSurfaceAxis==2 && isfinite(ev.pressureSideSign)
                    if targetSurfaceSign==ev.pressureSideSign
                        ev.targetSurfaceRegion='pressure';
                    else
                        ev.targetSurfaceRegion='back';
                    end
                elseif targetSurfaceAxis==1
                    ev.targetSurfaceRegion='edge';
                elseif targetSurfaceAxis==3 && targetSurfaceSign>0
                    ev.targetSurfaceRegion='tip';
                elseif targetSurfaceAxis==3
                    ev.targetSurfaceRegion='root';
                end
            end
            if ~isfield(ev,'installationAngleDeg') && isfield(ICmeta,'ang_deg')
                ev.installationAngleDeg = ICmeta.ang_deg;
            end
            evOut = [evOut;ev]; %#ok<AGROW>

            if isExit
                % Exit is not a bounce and has not changed any rigid-body state.
                stopNow = true;
                return;
            elseif pEnd > 0
                lastBounceFace = faceID;
                if ismember(termCode,[200,300])
                    stopNow = true;
                    q = blade.normalizeQuaternion(q);
                    return;
                end
            end
        end
    end % solid pass followed by exit pass
    q = blade.normalizeQuaternion(q);

    function appendCandidate(normal,penetration,id,rowIndex,surfaceAxis,surfaceSign)
        nList(:,end+1) = normal;
        penList(end+1) = penetration;
        idList(end+1) = id;
        rowList(end+1) = rowIndex;
        axisList(end+1) = surfaceAxis;
        signList(end+1) = surfaceSign;
    end
end

function state = legacyContactState()
% Older callers supplied per-sample data via globals. run_model passes it
% explicitly so independent runs do not change the caller's contact state.
    global OmegaWallVec ICmeta chmRot containPE
    state = struct('OmegaWallVec',OmegaWallVec,'ICmeta',ICmeta, ...
        'chmRot',chmRot,'containPE',containPE);
end

function [inside,pen,normal,surfaceAxis,surfaceSign] = pointOBBContact(point,box)
    local = box.R.'*(point-box.center(:));
    clearance = box.half(:)-abs(local);
    inside = all(clearance>0);
    pen = 0; normal = zeros(3,1); surfaceAxis = NaN; surfaceSign = NaN;
    if ~inside, return; end
    [pen,surfaceAxis] = min(clearance);
    surfaceSign = sign(local(surfaceAxis));
    if surfaceSign==0, surfaceSign=1; end
    normal = surfaceSign*box.R(:,surfaceAxis);
end

function Epmin = calcContainmentPotentialEnergyMin(w,h,d,containPE)
    Pmin = 2*min([w+h,w+d,h+d]);
    Epmin = Pmin*containPE.l^2*containPE.tau_D*(0.5*containPE.K+containPE.Fs);
end

function angle = acuteIncidenceAngle(velocity,normal)
    % Surface normal points from the solid toward free space; it is not the
    % body's fixed positive thickness axis. Angle is geometric, in [0,pi/2].
    if norm(velocity) == 0
        angle = NaN;
        return;
    end
    normalSpeed = dot(velocity,normal);
    tangentVelocity = velocity-normalSpeed*normal;
    angle = atan2(norm(tangentVelocity),abs(normalSpeed));
end

function reason = terminationReason(code)
    switch code
        case 300, reason = 'bladeImpact';
        case 200, reason = 'containmentFailure';
        case 51, reason = 'inletExit';
        case 52, reason = 'outletExit';
        otherwise, reason = 'none';
    end
end
