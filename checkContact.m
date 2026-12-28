function checkContact()
%CHECKCONTACT Analytic impact cases and annular contact boundaries.
% SPDX-License-Identifier: GPL-3.0-only
    cfg = TurBID_config();
    contact = cfg.contact;
    contact.e = 0;
    contact.muStatic = 0;
    contact.muDynamic = 0;
    % Coarse impulse steps deliberately cross the compression-end event.
    contact.impulse.dpInitial = 10;
    contact.impulse.dpMin = 10;
    contact.impulse.dpMax = 10;
    contact.impulse.maxSteps = 20;
    n = [0;0;1];
    zero = zeros(3,1);

    % 1. Central, frictionless, perfectly plastic impact: J=m*speed.
    m = 2;
    speed = 3.7;
    [v, omega, out] = solveImpact_StrongeEnergetic( ...
        -speed*n, zero, m, eye(3), zero, n, zero, contact);
    assert(norm(v) < 1e-12 && norm(omega) < 1e-12);
    assert(abs(out.p_end - m*speed) < 1e-12);
    assert(out.p_end == out.p_comp_end && out.WR == 0);
    assert(abs(out.WC + 0.5*m*speed^2) < 1e-12);
    assert(out.e == 0 && out.energyRatio == 0 && out.converged);

    % 2. Eccentric frictionless contact: contact mobility predicts impulse.
    r = [0.2;0.1;0];
    Iinv = diag([3,4,5]);
    v0 = -0.5*n;
    mobility = 1/m + cross(r,n).' * Iinv * cross(r,n);
    J = 0.5 / mobility;
    [v, omega, out] = solveImpact_StrongeEnergetic( ...
        v0, zero, m, Iinv, r, n, zero, contact);
    assert(abs(out.p_end - J) < 1e-12);
    assert(abs(dot(v + cross(omega,r), n)) < 1e-12);
    K0 = 0.5*m*dot(v0,v0);
    K1 = 0.5*m*dot(v,v) + 0.5*omega.'*(Iinv\omega);
    assert(abs(K1-K0-out.WC) < 1e-12);
    assert(out.WR == 0);

    % 3. Central sliding contact, no slip reversal: Coulomb analytic result.
    contact.muStatic = 0.3;
    contact.muDynamic = 0.3;
    [v, ~, out] = solveImpact_StrongeEnergetic( ...
        [10;0;-2], zero, 1, eye(3), zero, n, zero, contact);
    assert(norm(v-[9.4;0;0]) < 1e-12);
    assert(abs(out.p_end-2) < 1e-12 && out.WR == 0);

    % 4. Distinguish e from e^2, and locate the restitution work target.
    contact.muStatic = 0;
    contact.muDynamic = 0;
    contact.e = 0.5;
    [v, ~, out] = solveImpact_StrongeEnergetic( ...
        -speed*n, zero, m, eye(3), zero, n, zero, contact);
    assert(norm(v-0.5*speed*n) < 1e-12);
    assert(abs(out.WR/abs(out.WC)-0.25) < 1e-12);
    assert(abs(out.p_end-m*speed*1.5) < 1e-12);

    % 5. A separating contact returns no impulse or work.
    [v, ~, out] = solveImpact_StrongeEnergetic( ...
        n, zero, 1, eye(3), zero, n, zero, contact);
    assert(isequal(v,n) && out.p_end == 0 && out.WC == 0 && out.WR == 0);

    % 6. Iteration exhaustion must be visible, not recorded as completed impact.
    contact.e = 0;
    contact.impulse.maxSteps = 1;
    contact.impulse.dpInitial = 1e-4;
    reachedLimit = false;
    try
        solveImpact_StrongeEnergetic(-n, zero, 1, eye(3), zero, n, zero, contact);
    catch ME
        reachedLimit = strcmp(ME.identifier, 'blade:ImpactStepLimit');
    end
    assert(reachedLimit);
    testContactEntry(cfg.contact);
    testIncipientSlip(cfg.contact);
    testSlipControl(cfg.contact);
end

function testContactEntry(contact)
% Full-annulus physical geometry; no virtual sector/trailing-edge events.
    global OmegaWallVec ICmeta chmRot containPE
    previous = {OmegaWallVec,ICmeta,chmRot,containPE};
    cleanup = onCleanup(@() restoreContactGlobals(previous)); %#ok<NASGU>
    zero = zeros(3,1); q = [1;0;0;0];
    OmegaWallVec = zero;
    ICmeta = struct('d',0.1,'w',0.1,'h',0.1);
    containPE = struct('l',100,'tau_D',1e12,'K',2.5,'Fs',0.7);
    chm = struct('Rin',0.5,'Rout',100,'xmin',-0.5,'xmax',0.5);
    target = struct('center',[0;10.2;1],'half',[0.05;0.2;0.5], ...
        'R',eye(3),'bladeIndex',-1,'bladeNo',1,'faceID',3);
    chmRot = struct('blades',target,'inletX',-0.5,'outletX',0.5,'Rout_eff',100);
    contact.e = 0; contact.muStatic = 0; contact.muDynamic = 0;
    contact.impulse.dpInitial = 10; contact.impulse.dpMax = 10;
    obs = struct('isOBB',false);

    % 1. True axial exit changes neither state nor bounce history.
    pc0 = [0.6;0;1]; v0 = [2;0;0];
    [pc,v,qAfter,omega,ev,previousFace,terminal] = ResolveContactsImpulse_AnnularSector( ...
        pc0,v0,q,zero,1,eye(3),chm,obs,[0,0,0],1,0,3,contact);
    assert(isequal(pc,pc0) && isequal(v,v0) && isequal(qAfter,q) && isequal(omega,zero));
    assert(terminal && ev.faceID==6 && ev.termCode==52 && strcmp(ev.eventKind,'exit'));
    assert(ev.J==0 && ev.Jc==0 && ev.Jr==0 && ev.WC==0 && ev.WR==0);
    assert(previousFace==3 && ev.nImpSteps==0 && ev.KE_type==2 && isnan(ev.bladeNo));
    assert(strcmp(ev.terminationReason,'outletExit'));

    % 2. Actual blade thickness face, identity and geometry metadata.
    [~,v,~,~,ev,~,terminal] = ResolveContactsImpulse_AnnularSector( ...
        [0;10.01;1],[0;2;0],q,zero,1,eye(3),chm,obs,[0,0,0],1,0,0,contact);
    assert(norm(v)<1e-12 && terminal && ev.faceID==3 && ev.bladeNo==1);
    assert(ev.termCode==300 && strcmp(ev.terminationReason,'bladeImpact'));
    assert(strcmp(ev.eventKind,'impact') && ev.e==0 && ev.WR==0 && ev.Jr==0);
    assert(isequal([ev.nx;ev.ny;ev.nz],[0;-1;0]) && ev.KE_type==1);
    assert(ev.targetSurfaceAxis==2 && ev.targetSurfaceSign==-1);
    assert(norm(ev.targetLocalPoint-[0;-0.2;0])<1e-12 && ev.r_span==0.5);

    % 3. Space beyond a blade chord is freely traversable, not a sector exit.
    pc0 = [0.2;10.01;1]; v0 = [0;2;0];
    [pc,v,~,~,ev,~,terminal] = ResolveContactsImpulse_AnnularSector( ...
        pc0,v0,q,zero,1,eye(3),chm,obs,[0,0,0],1,0,0,contact);
    assert(isequal(pc,pc0) && isequal(v,v0) && isempty(ev) && ~terminal);

    % 4. Already-outside incoming point does not hit a fictitious exit wall.
    pc0 = [0.6;0;1]; v0 = [-2;0;0];
    [pc,v,~,~,ev,~,terminal] = ResolveContactsImpulse_AnnularSector( ...
        pc0,v0,q,zero,1,eye(3),chm,obs,[0,0,0],1,0,0,contact);
    assert(isequal(pc,pc0) && isequal(v,v0) && isempty(ev) && ~terminal);

    % 5. Natural synchronous release has no relative contact self-rotation.
    Omega = [2;0;0]; OmegaWallVec = -Omega;
    [~,v,~,omega,ev] = ResolveContactsImpulse_AnnularSector( ...
        [0;10.01;1],zero,q,Omega,1,eye(3),chm,obs,[0,0,0],1,0,0,contact);
    assert(isequal(v,zero) && isequal(omega,Omega) && isempty(ev));

    % 6. Casing COM incidence excludes the contact arm's velocity.
    arm = [0.1;0;0.2];
    [pc,v,~,omega,ev,~,terminal] = ResolveContactsImpulse_AnnularSector( ...
        [0;0;99.9],[0;0;1],q,Omega,1,eye(3),chm,obs,arm.',1,0,0,contact);
    expectedAbs = [0;0;1]+cross(Omega,pc);
    assert(norm([ev.vrx;ev.vry;ev.vrz]-expectedAbs)<1e-12);
    assert(norm([ev.vrpx;ev.vrpy;ev.vrpz]-expectedAbs-cross(Omega,arm))<1e-12);
    assert(ev.K_rotationRel==0 && abs(ev.K_rotationAbs-2)<1e-12);
    assert(ev.KE==ev.K_absoluteTotal && ev.KE_type==2 && isnan(ev.r_span));
    assert(~terminal && ev.termCode==0 && strcmp(ev.terminationReason,'none'));
    assert(abs(dot(v+cross(omega-Omega,arm)-cross(OmegaWallVec,[ev.x;ev.y;ev.z]), ...
        [ev.nx;ev.ny;ev.nz]))<1e-12);

    % 7. Beyond the finite disk, r<Rin is free; casing spans the whole domain.
    OmegaWallVec = zero; chmRot.inletX=-2; chmRot.outletX=2;
    disk = chm; disk.Rin=2;
    pc0=[1;0;1]; v0=[1;0;0];
    [pc,v,~,~,ev] = ResolveContactsImpulse_AnnularSector( ...
        pc0,v0,q,zero,1,eye(3),disk,obs,[0,0,0],1,0,0,contact);
    assert(isequal(pc,pc0) && isequal(v,v0) && isempty(ev));
    [~,~,~,~,ev] = ResolveContactsImpulse_AnnularSector( ...
        [1;0;101],[0;0;1],q,zero,1,eye(3),disk,obs,[0,0,0],1,0,0,contact);
    assert(ev.faceID==2 && strcmp(ev.eventKind,'impact'));
    chmRot.inletX=-0.5; chmRot.outletX=0.5;

    % 8. First blade strike terminates before a simultaneous vertex exit.
    vertices=[0.6,0,0;0,10.01,0];
    [~,v1,~,~,ev1,~,terminal1] = ResolveContactsImpulse_AnnularSector( ...
        [0;0;1],[2;2;0],q,zero,1,eye(3),chm,obs,vertices,1,0,0,contact);
    [~,v2,~,~,ev2,~,terminal2] = ResolveContactsImpulse_AnnularSector( ...
        [0;0;1],[2;2;0],q,zero,1,eye(3),chm,obs,flipud(vertices),1,0,0,contact);
    assert(terminal1 && terminal2 && norm(v1-v2)<1e-12);
    assert(numel(ev1)==1 && numel(ev2)==1 && strcmp(ev1.eventKind,'impact'));
    assert(ev1.termCode==300 && ev2.termCode==300 && v1(2)==0);

    % 9. Both real disk end caps have their actual outward axial normals.
    chmRot.inletX=-2; chmRot.outletX=2;
    for side=[-1,1]
        [~,v,~,~,ev,~,terminal] = ResolveContactsImpulse_AnnularSector( ...
            [side*0.49;0;1],[-side;0;0],q,zero,1,eye(3),disk,obs,[0,0,0],1,0,0,contact);
        assert(ev.faceID==10+(side==1) && ev.nx==side && norm(v)<1e-12);
        assert(ev.KE_type==1 && ev.KE==ev.K_frameTotal && isnan(ev.bladeNo));
        assert(~terminal && ev.termCode==0 && strcmp(ev.terminationReason,'none'));
    end

    % 10. Disk rim remains a rotor-relative cylinder event.
    OmegaWallVec=-Omega;
    [~,~,~,~,ev] = ResolveContactsImpulse_AnnularSector( ...
        [0;0;1.99],[0;0;-1],q,Omega,1,eye(3),disk,obs,[0,0,0],1,0,0,contact);
    assert(ev.faceID==1 && ev.KE_type==1 && ev.KE==0.5);

    % 11. Residual root affects motion and bounce history, but emits no event.
    root=struct('isOBB',true,'R',eye(3),'center',[0;0;1],'half',[0.1;0.1;0.1]);
    [~,v,~,~,ev,lastFace,terminal] = ResolveContactsImpulse_AnnularSector( ...
        [0;0;1.09],[0;0;-1],q,Omega,1,eye(3),chm,root,[0,0,0],1,0,0,contact);
    assert(norm(v)<1e-12 && isempty(ev) && lastFace==7 && ~terminal);
    OmegaWallVec=zero;

    % 12. Opposite COM normal signs have equal acute angles; spin may approach.
    arm=[0;0;0.2];
    [~,~,~,~,toward] = ResolveContactsImpulse_AnnularSector( ...
        [0;10.01;1],[1;1;0],q,zero,1,eye(3),chm,obs,arm.',1,0,0,contact);
    [~,~,~,~,recedingCOM] = ResolveContactsImpulse_AnnularSector( ...
        [0;10.01;1],[1;-1;0],q,[-10;0;0],1,eye(3),chm,obs,arm.',1,0,0,contact);
    assert(abs(toward.beta_in-pi/4)<1e-12 && abs(recedingCOM.beta_in-pi/4)<1e-12);
    assert(toward.normalSpeedCentroid<0 && recedingCOM.normalSpeedCentroid>0);
    assert(toward.normalSpeedContact<0 && recedingCOM.normalSpeedContact<0);
    assert(toward.beta_contact>=0 && toward.beta_contact<=pi/2 && toward.ny==-1);
    assert(abs(toward.R_cyl-hypot(toward.y,toward.z))<1e-12);
    assert(abs(toward.r_span-(toward.targetLocalPoint(3)+toward.targetHalf(3)))<1e-12);

    % 13. Separation cannot trigger a hit; zero COM speed gives NaN incidence.
    [~,~,~,~,none] = ResolveContactsImpulse_AnnularSector( ...
        [0;10.01;1],[1;-1;0],q,zero,1,eye(3),chm,obs,arm.',1,0,0,contact);
    assert(isempty(none));
    [~,~,~,~,spinOnly] = ResolveContactsImpulse_AnnularSector( ...
        [0;10.01;1],zero,q,[-10;0;0],1,eye(3),chm,obs,arm.',1,0,0,contact);
    assert(isnan(spinOnly.beta_in) && spinOnly.beta_contact==0);

    % 14. Every actual OBB subface is located and recorded for mesh binning.
    for axis=1:3
        for side=[-1,1]
            point=target.center; point(axis)=point(axis)+side*(target.half(axis)-1e-3);
            velocity=zeros(3,1); velocity(axis)=-side;
            [~,~,~,~,ev] = ResolveContactsImpulse_AnnularSector( ...
                point,velocity,q,zero,1,eye(3),chm,obs,[0,0,0],1,0,0,contact);
            assert(ev.bladeNo==1 && ev.targetSurfaceAxis==axis && ev.targetSurfaceSign==side);
            assert(abs(ev.targetLocalPoint(axis)-side*target.half(axis))<1e-12);
            assert(norm(ev.targetCenter+ev.targetRotation*ev.targetLocalPoint-[ev.x;ev.y;ev.z])<1e-12);
        end
    end

    % 15. Complete 90-slot geometry contains 89 targets, with no missing-slot wall.
    row=blade.buildBladeRow(0.03,0.005,0.3,0.3467,-15,0,4);
    assert(numel(row)==89 && numel(unique([row.bladeNo]))==89 && ~any([row.bladeNo]==2));
    chmRot.blades=row; chmRot.Rout_eff=0.347; chmRot.inletX=-0.1; chmRot.outletX=0.1;
    annulus=struct('Rin',0.3,'Rout',0.347,'xmin',-0.025,'xmax',0.025);
    pc0=[0;0;0.32];
    [pc,~,~,~,ev] = ResolveContactsImpulse_AnnularSector( ...
        pc0,[0;1;0],q,zero,1,eye(3),annulus,obs,[0,0,0],1,0,0,contact);
    assert(isequal(pc,pc0) && isempty(ev));

    % 16. Neighbours and hidden row blades report their individual user IDs.
    for index=[-2,-1,1,12]
        bladeTarget=row(find([row.bladeIndex]==index,1));
        local=[0;bladeTarget.half(2)-1e-5;0];
        point=bladeTarget.center+bladeTarget.R*local;
        [~,~,~,~,ev,~,terminal] = ResolveContactsImpulse_AnnularSector( ...
            point,-bladeTarget.R(:,2),q,zero,1,eye(3),annulus,obs,[0,0,0],1,0,0,contact);
        assert(ev.bladeIndex==index && ev.bladeNo==mod(index+1,90)+1);
        assert(terminal && ev.termCode==300 && strcmp(ev.terminationReason,'bladeImpact'));
        assert(ev.targetSurfaceAxis==2 && ev.targetSurfaceSign==1 && ev.KE_type==1);
        assert(abs(ev.r_span-bladeTarget.half(3))<1e-12);
        assert(norm(ev.targetChordDir-bladeTarget.R(:,1))<1e-12);
    end

    % 17. True tip clearance is free space, never a virtual sector wall.
    bladeTarget=row(find([row.bladeIndex]==1,1));
    point=bladeTarget.center+bladeTarget.R*[0;0;bladeTarget.half(3)+1e-4];
    [pc,~,~,~,ev,~,terminal] = ResolveContactsImpulse_AnnularSector( ...
        point,bladeTarget.R(:,2),q,zero,1,eye(3),annulus,obs,[0,0,0],1,0,0,contact);
    assert(norm(pc-point)<1e-12 && isempty(ev) && ~terminal);

    % 18. An opposite-side inter-blade passage is inside the full annulus.
    gamma=deg2rad(182); point=[0;-0.323*sin(gamma);0.323*cos(gamma)];
    [pc,~,~,~,ev,~,terminal] = ResolveContactsImpulse_AnnularSector( ...
        point,[0;1;0],q,zero,1,eye(3),annulus,obs,[0,0,0],1,0,0,contact);
    assert(norm(pc-point)<1e-12 && isempty(ev) && ~terminal);
    % 19. Span reference does not follow target root/mesh extension geometry.
    chmRot.blades=target; chmRot.Rout_eff=100; chmRot.inletX=-2; chmRot.outletX=2;
    extended=target; extended.center(3)=0.9; extended.half(3)=0.6;
    chmRot.blades=extended;
    [~,~,~,~,ev] = ResolveContactsImpulse_AnnularSector( ...
        [0;10.01;1],[0;2;0],q,zero,1,eye(3),chm,obs,[0,0,0],1,0,0,contact);
    assert(abs(ev.r_span-0.5)<1e-12);
    assert(abs(ev.r_span-(ev.targetLocalPoint(3)+ev.targetHalf(3)))>0.1);

    % 20. Casing containment failure still terminates with its own reason.
    containPE.tau_D=0;
    [~,~,~,~,ev,~,terminal] = ResolveContactsImpulse_AnnularSector( ...
        [0;0;101],[0;0;1],q,zero,1,eye(3),chm,obs,[0,0,0],1,0,0,contact);
    assert(terminal && ev.faceID==200 && ev.termCode==200);
    assert(strcmp(ev.terminationReason,'containmentFailure'));

    % 21. True inlet exit remains impulse-free and terminal.
    [~,~,~,~,ev,~,terminal] = ResolveContactsImpulse_AnnularSector( ...
        [-2.1;0;1],[-1;0;0],q,zero,1,eye(3),chm,obs,[0,0,0],1,0,0,contact);
    assert(terminal && ev.faceID==5 && ev.termCode==51 && ev.J==0);
    assert(strcmp(ev.terminationReason,'inletExit'));

end

function restoreContactGlobals(previous)
    global OmegaWallVec ICmeta chmRot containPE
    OmegaWallVec = previous{1};
    ICmeta = previous{2};
    chmRot = previous{3};
    containPE = previous{4};
end

function testIncipientSlip(contact)
    % 18. At vt=0, insufficient static friction points toward the required
    % sticking force. M_tn=-1 and M_tt=2 imply lambda=+0.5 along x.
    contact.e = 0;
    contact.muStatic = 0.1;
    contact.muDynamic = 0.1;
    contact.impulse.dpInitial = 10;
    contact.impulse.dpMax = 10;
    r = [1;0;1];
    n = [0;0;1];
    [v,omega,out] = solveImpact_StrongeEnergetic( ...
        [0;0;-1],zeros(3,1),1,eye(3),r,n,zeros(3,1),contact);
    expectedJ = 1/1.9;
    assert(abs(out.p_end-expectedJ) < 1e-12);
    assert(abs(v(1)-0.1*expectedJ) < 1e-12 && v(1) > 0);
    vContact = v+cross(omega,r);
    assert(vContact(1) < 0 && abs(vContact(3)) < 1e-12);
end

function testSlipControl(contact)
    contact.e = 0;
    contact.muStatic = 0.3;
    contact.muDynamic = 0.3;
    n = [0;0;1]; zero = zeros(3,1);
    % 19. Typical large slip and impulse converge without unconditional shrink.
    [v,~,out] = solveImpact_StrongeEnergetic( ...
        [100;0;-5],zero,0.03,eye(3),zero,n,zero,contact);
    assert(norm(v-[98.5;0;0])<1e-10 && abs(out.p_end-0.15)<1e-12);
    assert(out.steps<500 && out.WR==0);

    % 20. Nonzero two-component slip stops, then remains stuck to compression end.
    [v,~,out] = solveImpact_StrongeEnergetic( ...
        [0.12;0.16;-2],zero,1,eye(3),zero,n,zero,contact);
    assert(norm(v)<1e-10 && abs(out.p_end-2)<1e-10);
    assert(out.slipStops>=1 && out.stickSteps>0 && out.WR==0);

    % 21. Coupled anisotropic mobility reaches the sticking branch smoothly.
    contact.muStatic = 0.7;
    contact.muDynamic = 0.6;
    r = [0.3;0.2;0.4];
    [v,omega,out] = solveImpact_StrongeEnergetic( ...
        [0.2;0.1;-2],zero,1,diag([1,2,3]),r,n,zero,contact);
    u = v+cross(omega,r);
    assert(norm(u(1:2))<=2*contact.impulse.slipSpeedTol && abs(u(3))<1e-10);
    assert(out.stickSteps>0 && out.steps<contact.impulse.maxSteps);
end
