function net = loadRestitutionNetwork()
%LOADRESTITUTIONNETWORK Load numeric weights and the matching input scaler.
% The MAT file contains no training data, runtime objects or function handles.
% SPDX-License-Identifier: GPL-3.0-only
    root = fileparts(fileparts(mfilename('fullpath')));
    file = fullfile(root,'final_resmlp_7d.mat');
    if ~isfile(file)
        error('blade:MissingNetwork','Missing pretrained weights at %s.',file);
    end
    shapes = struct('mu',[1 7],'sigma',[1 7],'Win',[7 128],'bin',[1 128], ...
        'W1',[128 128 5],'b1',[1 128 5],'W2',[128 128 5],'b2',[1 128 5], ...
        'Wout',[128 1],'bout',[1 1]);
    names = fieldnames(shapes);
    net = load(file,names{:});
    for i=1:numel(names)
        key = names{i};
        assert(isfield(net,key) && isfloat(net.(key)) && isreal(net.(key)) && ...
            isequal(size(net.(key)),shapes.(key)) && all(isfinite(net.(key)),'all'), ...
            'blade:InvalidNetwork','Invalid network parameter %s in %s.',key,file);
    end
    assert(all(net.sigma>0),'blade:InvalidNetwork','Invalid feature scales.');
end
