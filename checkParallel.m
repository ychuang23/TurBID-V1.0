function checkParallel(outputDir)
%CHECKPARALLEL Compare serial and process-pool results for two short samples.
% Existing pools are preserved. A process pool is created only if needed.
% SPDX-License-Identifier: GPL-3.0-only
    cfg = TurBID_config();
    cfg.run.batch = true;
    cfg.run.nSamples = 2;
    cfg.compute.workers = 2;
    cfg.compute.parallelThreshold = 10;
    cfg.numerics.endTime = 0.001;
    cfg.physics.axialAeroAcceleration = 7.5;
    cfg.output.showGeometry = false;
    cfg.output.showInitialEachSample = false;
    cfg.output.exportVideo = false;
    cfg.output.postprocess = false;
    cfg.output.saveEvents = false;
    cfg.output.verbose = false;
    cfg.output.directory = outputDir;

    cfg.compute.mode = 'auto';
    [at10,~] = blade.selectComputeBackend(cfg,10);
    assert(strcmp(at10.mode,'serial') && at10.workers==1);
    [at11,pool] = blade.selectComputeBackend(cfg,11);
    if ~isempty(pool) && ~at11.poolReused
        closeTestPool = onCleanup(@() delete(pool)); %#ok<NASGU>
    end
    assert(strcmp(at11.mode,'cpu') && at11.workers==2, ...
        'This CPU regression check requires an available process pool and PCT.');
    poolBefore = pool;

    oneWorker = cfg;
    oneWorker.compute.workers = 1;
    [limited,reusedPool] = blade.selectComputeBackend(oneWorker,11);
    assert(limited.poolReused && limited.workers==1);
    assert(isequal(poolBefore,reusedPool) && reusedPool.NumWorkers==at11.poolWorkers);

    single = cfg;
    single.run.batch = false;
    single.run.nSamples = 400;
    singleDesign = blade.sampleInputs(single,derive_model_parameters(single));
    [singleBackend,~] = blade.selectComputeBackend(single,numel(singleDesign.rpm));
    assert(strcmp(singleBackend.mode,'serial') && numel(singleDesign.rpm)==1);

    cfg.compute.mode = 'serial';
    state = rng;
    serial = run_model(cfg);
    assert(isequal(rng,state),'Serial sampling changed the random generator state.');
    cfg.compute.mode = 'cpu';
    parallel = run_model(cfg);
    assert(isequal(rng,state),'Parallel sampling changed the random generator state.');
    assert(isequal(serial.samples,parallel.samples),'Client LHS designs differ.');
    assert(strcmp(serial.backend.mode,'serial') && strcmp(parallel.backend.mode,'cpu'));
    assert(parallel.backend.workers==2 && parallel.backend.poolReused);
    assert(isequal(gcp('nocreate'),poolBefore),'The existing pool was replaced.');
    compareEvents(serial.allEvents,parallel.allEvents);
    compareEvents(serial.firstPerFace,parallel.firstPerFace);
    compareEvents(serial.terminalEvents,parallel.terminalEvents);
    assert(isequal(unique([parallel.allEvents.sampleID]),[1 2]));
    assert(~any(ismember([parallel.allEvents.faceID],[7 8 31 32 33 34])));
    for sid = 1:2
        events = parallel.allEvents([parallel.allEvents.sampleID]==sid);
        bladeHits = events(ismember([events.faceID],[3 4 9]));
        assert(numel(bladeHits)<=1);
        if ~isempty(bladeHits), assert(bladeHits.termCode==300); end
    end
    files = dir(cfg.output.directory);
    assert(~any(~[files.isdir]),'A worker or disabled master output wrote a file.');
end

function compareEvents(a,b)
    assert(numel(a)==numel(b),'Serial/CPU event counts differ.');
    if isempty(a), return; end
    fields = fieldnames(a);
    assert(isequal(fields,fieldnames(b)),'Event schemas differ.');
    for event = 1:numel(a)
        for k = 1:numel(fields)
            name = fields{k};
            x = a(event).(name);
            y = b(event).(name);
            if isnumeric(x) || islogical(x)
                assert(isequal(size(x),size(y)),'Event field %s has different shape.',name);
                assert(isequal(isnan(x),isnan(y)) && isequal(isinf(x),isinf(y)), ...
                    'Event field %s has different finite/NaN masks.',name);
                assert(isequal(x(isinf(x)),y(isinf(y))));
                finite = isfinite(x);
                delta = abs(double(x(finite))-double(y(finite)));
                scale = 1+max(abs(double(x(finite))),abs(double(y(finite))));
                assert(all(delta<=1e-10*scale),'Serial/CPU field %s differs.',name);
            else
                assert(isequal(x,y),'Serial/CPU field %s differs.',name);
            end
        end
    end
end
