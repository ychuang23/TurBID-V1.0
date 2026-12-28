function q = normalizeQuaternion(q)
% SPDX-License-Identifier: GPL-3.0-only
    q = q(:);
    qnorm = norm(q);
    if ~isfinite(qnorm) || qnorm == 0
        error('blade:Quaternion', 'Quaternion must have a finite, nonzero norm.');
    end
    q = q / qnorm;
end
