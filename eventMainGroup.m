function [group,subtype] = eventMainGroup(E)
%EVENTMAINGROUP Actual physical blade numbers and the remaining physical objects.
% Internal gap crossings remain in detail tables, outside the main groups.
% SPDX-License-Identifier: GPL-3.0-only
    group = strings(numel(E),1); subtype=group;
    for k=1:numel(E)
        switch E(k).faceID
            case {3,4,9}
                group(k)="Unclassified blade"; subtype(k)="blade";
                if isfield(E,'bladeNo') && ~isempty(E(k).bladeNo) && isfinite(E(k).bladeNo)
                    group(k)=string(sprintf('Blade_%03d',E(k).bladeNo));
                end
            case 7, group(k)="Root remnant"; subtype(k)="root_remnant";
            case 2, group(k)="Casing"; subtype(k)="casing";
            case 200, group(k)="Casing"; subtype(k)="containment_failure";
            case 1, group(k)="Disk"; subtype(k)="disk_cylinder";
            case 10, group(k)="Disk"; subtype(k)="disk_upstream_cap";
            case 11, group(k)="Disk"; subtype(k)="disk_downstream_cap";
            case 5, group(k)="Inlet"; subtype(k)="inlet";
            case 6, group(k)="Outlet"; subtype(k)="outlet";
            case 8, group(k)="Trailing edge"; subtype(k)="trailing_edge";
            case {31,32,33,34}, group(k)="Internal crossing"; subtype(k)="side_gap";
            otherwise, group(k)="Unclassified"; subtype(k)="unclassified";
        end
    end
end
