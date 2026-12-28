function ALL = runSamplesOnCpu(cfg,design,workerLimit)
%RUNSAMPLESONCPU Run independent samples in the existing process pool.
% The caller creates the output directory. Workers disable all writes/plots
% and return events only; concatenation preserves the client design order.
% SPDX-License-Identifier: GPL-3.0-only
    count = numel(design.rpm);
    rpm = design.rpm;
    span = design.span;
    angle = design.angleDeg;
    eventsBySample = cell(count,1);
    parfor (sample = 1:count,workerLimit)
        child = blade.singleSampleConfig(cfg,rpm(sample),span(sample),angle(sample));
        result = run_model(child);
        events = result.allEvents;
        for event = 1:numel(events)
            events(event).sampleID = sample;
        end
        eventsBySample{sample} = events;
    end
    present = ~cellfun(@isempty,eventsBySample);
    if any(present)
        ALL = vertcat(eventsBySample{present});
    else
        ALL = [];
    end
end
