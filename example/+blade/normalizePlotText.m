function value = normalizePlotText(value)
%NORMALIZEPLOTTEXT Known MATLAB TeX symbols become literal Arial Unicode glyphs.
% TeX grouping/subscripts/superscripts remain intact; unknown commands are untouched.
% SPDX-License-Identifier: GPL-3.0-only
    if iscell(value)
        value=cellfun(@blade.normalizePlotText,value,'UniformOutput',false);return;
    end
    if isstring(value)
        for k=1:numel(value),value(k)=string(blade.normalizePlotText(char(value(k))));end
        return;
    end
    if ~ischar(value),return;end
    if size(value,1)>1,value=blade.normalizePlotText(cellstr(value));return;end
    value=regexprep(value,'\^\{\\circ\}',char(176));
    commands={'alpha','beta','gamma','delta','epsilon','theta','lambda','mu','nu','xi', ...
        'pi','rho','sigma','tau','phi','Phi','psi','omega','Omega','Delta','Gamma','Theta', ...
        'Sigma','Pi','cdot','times','pm','leq','geq','infty','circ'};
    codes=[945 946 947 948 949 952 955 956 957 958 960 961 963 964 966 934 968 969 937 ...
        916 915 920 931 928 183 215 177 8804 8805 8734 176];
    for k=1:numel(commands)
        value=regexprep(value,['\\' commands{k} '(?![A-Za-z])'],char(codes(k)));
    end
    value=regexprep(value,'\\fontname\{[^}]*\}','\\fontname{Arial}');
end
