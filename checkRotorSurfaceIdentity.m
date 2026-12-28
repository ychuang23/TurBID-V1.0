function checkRotorSurfaceIdentity()
%CHECKROTORSURFACEIDENTITY Machine type and release geometry fix body labels.
% SPDX-License-Identifier: GPL-3.0-only
    appearance = struct('fracture',[1,0,0],'tip',[0,0,1], ...
        'pressure',[1,0.82,0.88],'back',[1,0.96,0.70], ...
        'edge',[0.85,0.85,0.85],'tipBandDepth',0.005);
    rootPosition = [0.07;0;0.3]; % axial offset must not change circumferential U
    body = blade.createBodyGeometry('cuboid',[0.03,0.005,0.02],8780);
    assert(strcmp(body.faceRegions{3},'negativeY') && strcmp(body.faceRegions{5},'positiveY'));

    % Eight combinations of turbine/compressor, +/- rotation and +/- installation.
    for machineType={'turbine','compressor'}
        for rotationSign=[-1,1]
            for angleDeg=[-25,25]
                R = blade.rotAxisAngle([0;0;1],deg2rad(angleDeg));
                identity = blade.identifyRotorSurfaces(machineType{1}, ...
                    [100*rotationSign;0;0],rootPosition,R);
                forwardSign = -rotationSign; % U points to -rotationSign*y at +z root
                if strcmp(machineType{1},'turbine')
                    expectedBack = forwardSign;
                else
                    expectedBack = -forwardSign;
                end
                assert(identity.backSideSign==expectedBack);
                assert(identity.pressureSideSign==-expectedBack);
                assert(strcmp(identity.machineType,machineType{1}) && ~isempty(identity.basis));
                mesh = blade.fragmentDisplayGeometry(body,appearance,identity);
                if expectedBack==1
                    assert(isequal(mesh.faceColors(5,:),appearance.back));
                    assert(isequal(mesh.faceColors(3,:),appearance.pressure));
                else
                    assert(isequal(mesh.faceColors(3,:),appearance.back));
                    assert(isequal(mesh.faceColors(5,:),appearance.pressure));
                end
            end
        end
    end

    % Clear failure rather than a guessed pressure/back assignment.
    expectError(@() blade.identifyRotorSurfaces('turbine',zeros(3,1),rootPosition,eye(3)), ...
        'blade:SurfaceIdentityDegenerate');
    expectError(@() blade.identifyRotorSurfaces('turbine',[-100;0;0],[0.3;0;0],eye(3)), ...
        'blade:SurfaceIdentityDegenerate');
    tangentR = blade.rotAxisAngle([0;0;1],pi/2);
    expectError(@() blade.identifyRotorSurfaces('turbine',[-100;0;0],rootPosition,tangentR), ...
        'blade:SurfaceIdentityDegenerate');
    expectError(@() blade.identifyRotorSurfaces('unknown',[-100;0;0],rootPosition,eye(3)), ...
        'blade:MachineType');
    expectError(@() blade.fragmentDisplayGeometry(body,appearance),'blade:MissingSurfaceIdentity');
    invalid = struct('pressureSideSign',1,'backSideSign',1);
    expectError(@() blade.fragmentDisplayGeometry(body,appearance,invalid),'blade:InvalidSurfaceIdentity');

    % Detached motion keeps labels fixed to the original body faces.
    releaseR = blade.rotAxisAngle([0;0;1],deg2rad(-15));
    fixedIdentity = blade.identifyRotorSurfaces('turbine',[-100;0;0],rootPosition,releaseR);
    releaseMesh = blade.fragmentDisplayGeometry(body,appearance,fixedIdentity);
    flightR = releaseR*blade.rotAxisAngle([1;0;0],pi);
    wronglyReidentified = blade.identifyRotorSurfaces('turbine',[-100;0;0],rootPosition,flightR);
    assert(wronglyReidentified.backSideSign==-fixedIdentity.backSideSign);
    worldAtRelease = (releaseR*releaseMesh.verticesBody.').';
    worldInFlight = (flightR*releaseMesh.verticesBody.').';
    assert(norm(worldAtRelease-worldInFlight,'fro')>0);
    flightMesh = blade.fragmentDisplayGeometry(body,appearance,fixedIdentity);
    assert(isequal(flightMesh.faceColors,releaseMesh.faceColors));

    % A future real curved mesh may carry authoritative surface labels itself.
    labelled = body;
    labelled.faceRegions = {'fracture','tip','pressure','edge','back','edge'};
    direct = blade.fragmentDisplayGeometry(labelled,appearance);
    compressor = blade.identifyRotorSurfaces('compressor',[-100;0;0],rootPosition,releaseR);
    withIdentity = blade.fragmentDisplayGeometry(labelled,appearance,compressor);
    assert(isequal(direct.faceColors,withIdentity.faceColors));
    assert(isequal(direct.faceColors(3,:),appearance.pressure));
    assert(isequal(direct.faceColors(5,:),appearance.back));
end

function expectError(action,identifier)
    matched = false;
    try
        action();
    catch exception
        matched = strcmp(exception.identifier,identifier);
    end
    assert(matched,'Expected error %s.',identifier);
end
