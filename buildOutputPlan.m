function plan = buildOutputPlan(E,chm)
%BUILDOUTPUTPLAN Group actual blade impacts by physical blade number.
% No unhit blade becomes an output object. All slots are represented in bladeLog.
% SPDX-License-Identifier: GPL-3.0-only
    N=chm.bladeSlotCount;
    released=chm.releasedBladeNo;
    bladeNo=(1:N).';
    bladeIndex=mod(bladeNo-2,N);
    bladeIndex(bladeIndex>floor(N/2))=bladeIndex(bladeIndex>floor(N/2))-N;
    impactCount=zeros(N,1); uniqueSampleCount=zeros(N,1); status=repmat("zero impacts",N,1);
    status(released)="released; root remnant is separate";
    objects=struct('key',{},'label',{},'faceID',{},'bladeNo',{},'eventIndices',{},'firstIndices',{});
    if ~isempty(E)
        T=blade.eventsToTable(E,'basic');
        bladeMask=ismember(T.faceID,[3 4 9]) & T.eventKind=="impact";
        for no=1:N
            indices=find(bladeMask & T.bladeNo==no);
            impactCount(no)=numel(indices);
            uniqueSampleCount(no)=numel(unique(T.sampleID(indices)));
            if isempty(indices), continue; end
            if no==released
                error('blade:ReleasedBladeImpact','Released blade %d cannot be an intact collision target.',no);
            end
            status(no)="hit";
            obj=makeObject(sprintf('Blade_%03d',no),sprintf('Blade %d',no),9,no,indices,T);
            % Use the actual face identifier for nearest-neighbour coordinate fallback.
            obj.faceID=T.faceID(indices(1));
            objects(end+1)=obj; %#ok<AGROW>
        end
        definitions={ ...
            'Casing','Casing',[2 200],2; ...
            'Disk','Disk',[1 10 11],0; ...
            'Inlet','Inlet',5,5; ...
            'Outlet','Outlet',6,6};
        for k=1:size(definitions,1)
            indices=find(ismember(T.faceID,definitions{k,3}));
            if isempty(indices), continue; end
            objects(end+1)=makeObject(definitions{k,1},definitions{k,2},definitions{k,4},NaN,indices,T); %#ok<AGROW>
        end
    end
    plan.objects=objects;
    plan.bladeLog=table(bladeNo,bladeIndex,impactCount,uniqueSampleCount,status);
end

function obj=makeObject(key,label,faceID,bladeNo,indices,T)
    firstIndices=zeros(0,1);
    ids=unique(T.sampleID(indices));
    for k=1:numel(ids)
        candidates=indices(T.sampleID(indices)==ids(k));
        [~,first]=min(T.t(candidates));
        firstIndices(end+1,1)=candidates(first); %#ok<AGROW>
    end
    obj=struct('key',key,'label',label,'faceID',faceID,'bladeNo',bladeNo, ...
        'eventIndices',indices,'firstIndices',firstIndices);
end
