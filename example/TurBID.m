% TurBID  Full rotor simulation with pretrained restitution at each impact.
% Run this script from example/. Edit TurBID_config.m for inputs.
% The configuration and simulation results remain in the caller's workspace.
% 直接运行本脚本。参数见 TurBID_config.m，结果保存在 result 目录。
% SPDX-License-Identifier: GPL-3.0-only

cfg = TurBID_config();
assert(isfield(cfg.contact,'restitutionModel'),'blade:WrongFolder', ...
    'Run TurBID.m from the example folder with its own TurBID_config.m.');
results = run_model(cfg);
if cfg.output.verbose && ~isempty(results.allEvents)
    impacts = results.allEvents(strcmp({results.allEvents.eventKind},'impact'));
    if ~isempty(impacts)
        fprintf('%s | %d recorded contact updates | Stronge e from %.6f to %.6f\n', ...
            cfg.contact.restitutionModel,numel(impacts),min([impacts.e]),max([impacts.e]));
    end
end
