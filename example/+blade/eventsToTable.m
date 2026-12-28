function T = eventsToTable(E, kind)
%EVENTSTOTABLE Export event identity, energy decomposition and contact work.
% kind='basic' retains the combined workbook's original columns.
% kind='first' retains the per-face workbook's original initial-condition columns.
% Missing legacy fields become NaN (numeric) or empty string (eventKind).
% Energies/work are J, J is normal impulse in N*s, e is dimensionless.
% KE_type retains its numeric convention: 1=rotor-frame total, 2=absolute total.
% Global axes: x downstream/axial, y circumferential, z initial blade span.
% x0 is the axial initial centre; legacy y0 is retained only as an old column.
% SPDX-License-Identifier: GPL-3.0-only
    if nargin < 2
        kind = 'basic';
    end
    switch kind
        case 'basic'
            names = {'sampleID','t','faceID','x','y','z','KE','prevFaceID','termCode'};
        case 'first'
            names = {'x','y','z','KE','w','h','d','rpm','r0','y0','ang_deg','sampleID','t'};
        otherwise
            error('blade:EventTableKind', 'Unknown event table kind: %s.', kind);
    end
    T = table();
    for k = 1:numel(names)
        T.(names{k}) = numericColumn(E, names{k});
    end

    for textField=["eventKind","terminationReason","machineType","targetSurfaceRegion","restitutionModel"]
        values=strings(numel(E),1);
        if isfield(E,textField)
            for k=1:numel(E)
                if ~isempty(E(k).(textField)), values(k)=string(E(k).(textField)); end
            end
        end
        T.(textField)=values;
    end
    [T.mainGroup,T.eventSubtype]=blade.eventMainGroup(E);
    names = {'K_translationAbs','K_rotationAbs','K_translationRel','K_rotationRel', ...
        'K_absoluteTotal','K_frameTotal','KE_type','J','WC','WR','e','energyRatio','nnRatio', ...
        'rootChord','thickness','axialOffset','x0','installationAngleDeg','chordS', ...
        'R_cyl','r_span','beta_in','beta_contact','normalSpeedCentroid','normalSpeedContact', ...
        'bladeIndex','bladeNo','surfaceAxis','targetSurfaceAxis','targetSurfaceSign', ...
        'pressureSideSign','backSideSign', ...
        'faceID','termCode','prevFaceID'};
    for k = 1:numel(names)
        T.(names{k}) = numericColumn(E, names{k});
    end
    inputs = nan(numel(E),7);
    if isfield(E,'nnInput') && ~isempty(E)
        inputs = vertcat(E.nnInput);
    end
    inputNames = {'nnVn_mps','nnVt_mps','nnSpan_mm','nnQw','nnQx','nnQy','nnQz'};
    for k=1:numel(inputNames)
        T.(inputNames{k}) = inputs(:,k);
    end
    for direction = ["targetChordDir","targetSpanDir","targetLocalPoint","targetCenter","targetHalf"]
        for component=1:3
            values=nan(numel(E),1);
            if isfield(E,direction)
                for k=1:numel(E)
                    vector=E(k).(direction);
                    if numel(vector)==3, values(k)=vector(component); end
                end
            end
            labels='XYZ';
            T.(char(direction+labels(component)))=values;
        end
    end
    for row=1:3
        for column=1:3
            values=nan(numel(E),1);
            if isfield(E,'targetRotation')
                for k=1:numel(E)
                    if isequal(size(E(k).targetRotation),[3 3]), values(k)=E(k).targetRotation(row,column); end
                end
            end
            T.(sprintf('targetRotation%d%d',row,column))=values;
        end
    end
end

function values = numericColumn(E, fieldName)
    values = nan(numel(E),1);
    if ~isfield(E, fieldName)
        return;
    end
    for k = 1:numel(E)
        value = E(k).(fieldName);
        if isempty(value)
            continue;
        end
        if ~(isnumeric(value) || islogical(value)) || ~isscalar(value)
            error('blade:EventTableField', 'Event field %s must be a numeric scalar.', fieldName);
        end
        values(k) = value;
    end
end
