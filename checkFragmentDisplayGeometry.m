function checkFragmentDisplayGeometry()
%CHECKFRAGMENTDISPLAYGEOMETRY Display-only colours and exact tip-band clipping.
% SPDX-License-Identifier: GPL-3.0-only
    appearance = struct('fracture',[1,0,0],'tip',[0,0,1], ...
        'pressure',[1,0.82,0.88],'back',[1,0.96,0.70], ...
        'edge',[0.85,0.85,0.85],'tipBandDepth',0.005);

    % Default cuboid: preserve geometry, bind colours to the correct body faces.
    body = blade.createBodyGeometry('cuboid',[0.03,0.005,0.02],8780);
    original = body;
    identity = blade.identifyRotorSurfaces('turbine',[-100;0;0],[0;0;0.3],eye(3));
    display = blade.fragmentDisplayGeometry(body,appearance,identity);
    expected = [appearance.fracture;appearance.tip;appearance.pressure; ...
        appearance.edge;appearance.back;appearance.edge];
    assert(isequal(display.verticesBody,body.verticesBody));
    assert(isequal(display.faces,body.faces) && isequal(display.faceColors,expected));
    assert(isequaln(body,original));
    assert(all(body.verticesBody(body.faces(3,:),2)<0)); % geometric negative-y face
    assert(all(body.verticesBody(body.faces(5,:),2)>0)); % geometric positive-y face

    % Zero-thickness rectangular sheet: split only its top 5 mm, exactly.
    sheet = struct('verticesBody',[0,0,0;0.01,0,0;0.01,0,0.02;0,0,0.02], ...
        'faces',[1,2,3,4],'faceRegions',{{'pressure'}},'hasTipFace',false, ...
        'radialCoordinates',[0;0;0.02;0.02]);
    originalSheet = sheet;
    display = blade.fragmentDisplayGeometry(sheet,appearance);
    assert(size(display.faces,1)==2 && isequaln(sheet,originalSheet));
    blue = all(display.faceColors==appearance.tip,2);
    assert(sum(blue)==1);
    [blueArea,baseArea] = verifyBand(display,appearance,0.015);
    assert(abs(blueArea-0.01*0.005)<1e-15);
    assert(abs(baseArea-0.01*0.015)<1e-15);
    cutPoints = display.verticesBody(abs(display.verticesBody(:,3)-0.015)<1e-14,:);
    assert(size(unique(cutPoints,'rows'),1)==2);

    % A coarse triangle splits into triangle/quad, without colouring it all blue.
    triangle = sheet;
    triangle.verticesBody = [0,0,0;0.02,0,0;0,0,0.02];
    triangle.faces = [1,2,3];
    triangle.radialCoordinates = [0;0;0.02];
    display = blade.fragmentDisplayGeometry(triangle,appearance);
    [blueArea,baseArea] = verifyBand(display,appearance,0.015);
    assert(any(isnan(display.faces(:)))); % mixed polygon sizes are padded for patch
    assert(abs(blueArea-0.5*0.005^2)<1e-15);
    assert(abs(blueArea+baseArea-0.5*0.02^2)<1e-15);

    % When the 5 mm band covers a short fragment, fracture red takes priority.
    short = blade.createBodyGeometry('cuboid',[0.01,0.002,0.003],8780);
    short.hasTipFace = false; % exercise the future tip-line display branch
    originalShort = short;
    display = blade.fragmentDisplayGeometry(short,appearance,identity);
    red = all(display.faceColors==appearance.fracture,2);
    blue = all(display.faceColors==appearance.tip,2);
    assert(sum(red)==1 && sum(blue)==5 && all(red|blue));
    redIndices = display.faces(red,:);
    redIndices = redIndices(~isnan(redIndices));
    redPoints = display.verticesBody(redIndices,:);
    assert(all(abs(redPoints(:,3)+0.0015)<1e-14));
    assert(isequaln(short,originalShort));
    assert(short.mass==originalShort.mass && isequal(short.inertiaBody,originalShort.inertiaBody));
end

function [blueArea,baseArea] = verifyBand(display,appearance,threshold)
    blueArea = 0; baseArea = 0;
    for face=1:size(display.faces,1)
        indices = display.faces(face,~isnan(display.faces(face,:)));
        polygon = display.verticesBody(indices,:);
        centred = polygon-polygon(1,:);
        area = norm(sum(cross(centred,centred([2:end,1],:),2),1))/2;
        if isequal(display.faceColors(face,:),appearance.tip)
            assert(all(polygon(:,3)>=threshold-1e-14));
            blueArea = blueArea+area;
        else
            assert(isequal(display.faceColors(face,:),appearance.pressure));
            assert(all(polygon(:,3)<=threshold+1e-14));
            baseArea = baseArea+area;
        end
    end
end
