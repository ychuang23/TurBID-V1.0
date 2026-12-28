% TurBID  Simulate blade-fragment motion and impacts in a full rotor annulus.
% Run this script from the project root. Edit TurBID_config.m for inputs.
% The configuration and simulation results remain in the caller's workspace.
% 直接运行本脚本。参数见 TurBID_config.m，结果保存在 result 目录。
% SPDX-License-Identifier: GPL-3.0-only

cfg = TurBID_config();
results = run_model(cfg);
