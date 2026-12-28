function guard = configureGraphicsDefaults()
%CONFIGUREGRAPHICSDEFAULTS Shared figure defaults for the blade project.
% Hold the returned guard for the duration of a plot or an export. Restore
% the caller's own defaults, including those inherited from the factory.
% SPDX-License-Identifier: GPL-3.0-only
    settings = {'defaultAxesFontName','Arial','defaultTextFontName','Arial', ...
        'defaultLegendFontName','Arial','defaultColorbarFontName','Arial', ...
        'defaultUicontrolFontName','Arial','defaultUitableFontName','Arial', ...
        'defaultTextInterpreter','tex','defaultAxesTickLabelInterpreter','tex', ...
        'defaultLegendInterpreter','tex','defaultColorbarTickLabelInterpreter','tex', ...
        'defaultLegendBox','off','defaultAxesXGrid','off','defaultAxesYGrid','off', ...
        'defaultAxesZGrid','off','defaultAxesXMinorGrid','off','defaultAxesYMinorGrid','off', ...
        'defaultAxesZMinorGrid','off'};
    if nargout > 0
        previous = get(groot,'default');
        names = fieldnames(previous);
        restore = settings;
        for k = 1:2:numel(settings)
            match = find(strcmpi(names,settings{k}),1);
            if isempty(match)
                restore{k+1} = 'remove';
            else
                restore{k+1} = previous.(names{match});
            end
        end
        guard = onCleanup(@() set(groot,restore{:}));
    end
    set(groot,settings{:});
end
