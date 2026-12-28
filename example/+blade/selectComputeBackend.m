function [backend,pool] = selectComputeBackend(cfg,actualSamples)
%SELECTCOMPUTEBACKEND Select serial or CPU process workers, preserving pools.
% auto uses CPU only when the actual sample count exceeds parallelThreshold.
% The supported parallel backend uses MATLAB process workers.
% SPDX-License-Identifier: GPL-3.0-only
    validateattributes(actualSamples,{'numeric'},{'scalar','integer','positive','finite'});
    requested = lower(char(cfg.compute.mode));
    backend = struct('requestedMode',requested,'mode','serial','workers',1, ...
        'poolWorkers',0,'poolReused',false,'reason','');
    pool = [];
    if strcmp(requested,'serial')
        backend.reason = 'Explicit serial mode.';
        return;
    end
    if strcmp(requested,'auto') && actualSamples<=cfg.compute.parallelThreshold
        backend.reason = sprintf('Actual samples %d <= auto threshold %d.', ...
            actualSamples,cfg.compute.parallelThreshold);
        return;
    end
    if ~ismember(requested,{'auto','cpu'})
        error('blade:ComputeMode','Compute mode must be auto, serial or cpu.');
    end
    hasPCT = license('test','Distrib_Computing_Toolbox') && ~isempty(which('parpool'));
    if ~hasPCT
        if strcmp(requested,'cpu')
            error('blade:ParallelUnavailable', ...
                'CPU mode requires Parallel Computing Toolbox and its license.');
        end
        backend.reason = 'Parallel Computing Toolbox unavailable; using serial.';
        return;
    end
    pool = gcp('nocreate');
    if ~isempty(pool) && isa(pool,'parallel.ThreadPool')
        pool = [];
        if strcmp(requested,'cpu')
            error('blade:ThreadPoolNotSupported', ...
                ['The existing thread pool is preserved. Choose serial mode ' ...
                 'or start a process pool before requesting CPU mode.']);
        end
        backend.reason = 'Existing thread pool preserved; auto uses serial.';
        return;
    end
    workerLimit = min(cfg.compute.workers,actualSamples);
    if isempty(pool)
        try
            pool = parpool('Processes',workerLimit);
        catch problem
            if strcmp(requested,'cpu'), rethrow(problem); end
            backend.reason = sprintf('Process pool could not start; using serial. %s',problem.message);
            return;
        end
        backend.reason = 'Created a CPU process pool.';
    else
        backend.poolReused = true;
        backend.reason = 'Reused the existing process pool without resizing it.';
    end
    backend.mode = 'cpu';
    backend.poolWorkers = pool.NumWorkers;
    backend.workers = min(workerLimit,pool.NumWorkers);
end
