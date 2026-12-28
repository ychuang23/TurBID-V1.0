function a = accelerationInRotorFrame(pc, vR, OmegaVec, time, gravity, axialAeroAcceleration)
%ACCELERATIONINROTORFRAME 固定原点、恒定转速时的旋转系质心加速度。
% 绝对系重力为 [0;0;-gravity]，两个坐标系在 t=0 对齐。
% 全局/转子系共用x转轴；轴向气动力加速度作用于质心，不产生力矩。
% SPDX-License-Identifier: GPL-3.0-only
    if nargin < 6
        axialAeroAcceleration = 0;
    end
    gR = blade.rotAxisAngle(OmegaVec, -norm(OmegaVec)*time) * [0;0;-gravity];
    a = gR + [axialAeroAcceleration;0;0] ...
        - cross(OmegaVec, cross(OmegaVec, pc)) - 2*cross(OmegaVec, vR);
end
