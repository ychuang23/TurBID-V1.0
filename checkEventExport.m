function checkEventExport(outputDir)
%CHECKEVENTEXPORT Event compatibility, workbook round trip and coordinates.
% SPDX-License-Identifier: GPL-3.0-only
    E=struct('sampleID',1,'t',0.001,'faceID',9,'x',0,'y',0,'z',0.32, ...
        'KE',13,'prevFaceID',0,'termCode',300,'eventKind','impact', ...
        'terminationReason','bladeImpact','bladeNo',90,'bladeIndex',-2, ...
        'K_translationAbs',10,'K_rotationAbs',3,'K_translationRel',1,'K_rotationRel',2, ...
        'K_absoluteTotal',13,'K_frameTotal',3,'KE_type',2,'J',0.2,'WC',-0.7,'WR',0,'e',0,'energyRatio',0, ...
        'targetSurfaceAxis',2,'targetSurfaceSign',1,'surfaceAxis',2, ...
        'targetLocalPoint',[.01;.0025;0],'targetCenter',[0;0;.32335], ...
        'targetRotation',eye(3),'targetHalf',[.015;.0025;.02335], ...
        'targetChordDir',[1;0;0],'targetSpanDir',[0;0;1]);
    E.machineType='turbine'; E.pressureSideSign=-1; E.backSideSign=1;
    E.targetSurfaceRegion='back';
    T=blade.eventsToTable(E,'basic');
    assert(T.eventKind=="impact" && T.terminationReason=="bladeImpact" && T.termCode==300);
    assert(T.bladeNo==90 && T.mainGroup=="Blade_090");
    assert(T.machineType=="turbine" && T.targetSurfaceRegion=="back" && T.pressureSideSign==-1);
    assert(T.K_absoluteTotal==T.K_translationAbs+T.K_rotationAbs);
    assert(T.K_frameTotal==T.K_translationRel+T.K_rotationRel);
    assert(T.targetLocalPointX==.01 && T.targetRotation33==1 && T.targetSurfaceAxis==2);
    legacy=rmfield(E,{'eventKind','terminationReason','K_absoluteTotal','e','targetRotation'});
    old=blade.eventsToTable(legacy,'first');
    assert(old.eventKind=="" && old.terminationReason=="" && isnan(old.K_absoluteTotal) && isnan(old.e));
    empty=blade.eventsToTable([],'basic');
    assert(height(empty)==0 && isequal(empty.Properties.VariableNames,T.Properties.VariableNames));
    file=fullfile(outputDir,'events.xlsx');
    for sheet=["ALL_EVENTS","FIRST_PER_FACE","TERMINAL_EVENTS","FIRST"]
        writetable(T,file,'Sheet',sheet);
        readback=readtable(file,'Sheet',sheet,'TextType','string','VariableNamingRule','preserve');
        assert(readback.bladeNo==90 && readback.termCode==300 && readback.terminationReason=="bladeImpact");
    end
    chm=struct('Rin',.3,'Rout',.347,'alpha',deg2rad(4),'degree',4, ...
        'xmin',-.025,'xmax',.025,'inletX',-.06,'outletX',.08, ...
        'rootChord',.03,'bladeAxialOffset',.004,'installationAngleDeg',30);
    for index=[-2,17]
        E.bladeIndex=index;E.installationAngleDeg=30;E.axialOffset=.004;
        E=rmfieldIfPresent(E,{'targetChordDir','targetSpanDir'});
        frame=blade.sideSurfaceFrame(chm,9,E);
        p=frame.axisPoint+.32*frame.radial+.01*frame.chord;
        E.x=p(1);E.y=p(2);E.z=p(3);
        [s,r]=blade.sideCoordinates(E,chm);
        assert(abs(s-.01)<1e-14 && abs(r-.02)<1e-14);
        assert(abs(hypot(p(2),p(3))-.32)>1e-7); % R_cyl is distinct from planar span.
        n=cross(frame.chord,frame.radial);v=-2*n+3*frame.chord+4*frame.radial;
        E.nx=n(1);E.ny=n(2);E.nz=n(3);E.vrx=v(1);E.vry=v(2);E.vrz=v(3);
        [beta,phi,ok]=blade.eventIncidence(E,9,chm);
        assert(ok && abs(beta-atan2(5,2))<1e-14 && abs(phi-atan2(4,3))<1e-14);
        E.nx=-n(1);E.ny=-n(2);E.nz=-n(3);
        [beta2,phi2]=blade.eventIncidence(E,9,chm);
        assert(abs(beta-beta2)<1e-14 && abs(phi-phi2)<1e-14);
    end
    E.faceID=2;E.x=.04;E.y=-chm.Rout*sin(2.4);E.z=chm.Rout*cos(2.4);
    [u,v,~,info]=blade.eventSurfaceCoordinates(E,2,chm);
    assert(abs(u-2.4)<1e-14 && v==.04 && isequal(info.uRange,[-pi pi]));
    assert(isequal(info.vRange,[chm.inletX chm.outletX]));
    [~,~,~,info]=blade.eventSurfaceCoordinates(E,1,chm);
    assert(isequal(info.vRange,[chm.xmin chm.xmax]));
end

function E=rmfieldIfPresent(E,names)
    names=intersect(names,fieldnames(E));
    if ~isempty(names),E=rmfield(E,names);end
end
