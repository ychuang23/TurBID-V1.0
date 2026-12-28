# TurBID

[中文使用说明](README.zh-CN.md) · [Geometry and contact coordinates](docs/geometry.md) · [GPL-3.0-only](LICENSE)

TurBID is a MATLAB rigid-body model of a blade fragment released inside a rotating blade row. It tracks translation and spin, resolves frictional impacts with the casing, disk and blades, and maps the first impact on each target. A run can follow one release or sample many combinations of speed, fragment span and installation angle. 

**This study involves confidential projects; therefore, any open-source release shall comply with the project’s confidentiality requirements.**



This repository provides an updated, enhanced, and packaged version of the code accompanying the paper “Fast prediction of impact distributions for turbine blade debris in low-speed regime”. If you use this code in your research, please cite the original paper：

Huang Y., Yang J., Xu M., Chen R. Fast prediction of impact distributions for turbine blade debris in low-speed regime. Aerospace Science and Technology, 177 (2026), 112841. https://doi.org/10.1016/j.ast.2026.112841

[![DOI](https://img.shields.io/badge/DOI-10.1016%2Fj.ast.2026.112841-blue)](https://doi.org/10.1016/j.ast.2026.112841)
[![License](https://img.shields.io/badge/License-GPLv3-green.svg)](LICENSE)
[![MATLAB](https://img.shields.io/badge/MATLAB-R2023b-orange.svg)](https://www.mathworks.com/)

## Run the example

> [!IMPORTANT]
> **Restitution coefficient**
>
> In TurBID V1.0, Stronge’s energetic coefficient of restitution is **set to $e=0$ by default**.
> Users may modify the implementation or develop a suitable surrogate model for the restitution coefficient according to their specific research needs.


The script reads [TurBID_config.m](TurBID_config.m), runs **one seeded Latin hypercube sample** and writes the event archive, workbooks and figures to `result/`. This small example exercises the output pipeline. A probability estimate needs a larger sample design.

Open the directory containing [TurBID.m](TurBID.m) as the MATLAB current folder. Keep the `+blade` package beside it. The project was tested on Windows with MATLAB R2023b.

| Task | Software |
| --- | --- |
| Fixed case without video, core tests | MATLAB |
| Default example and other Latin hypercube batches | Statistics and Machine Learning Toolbox for `lhsdesign` |
| CPU process workers | Parallel Computing Toolbox |
| Optional MP4 capture | A graphics session and support for the MPEG-4 profile of `VideoWriter` |

```matlab
TurBID
disp(results.samples)
disp(results.terminalEvents)
```



### Fixed case with base MATLAB



This example uses 5000 rpm, the midpoint of the fragment span range (23 mm) and the default installation angle (−15°). It saves the MAT file without graphics or video.

```matlab
cfg = TurBID_config();
cfg.run.batch = false;
cfg.output.showGeometry = false;
cfg.output.exportVideo = false;
cfg.output.directory = fullfile(cfg.output.directory, 'fixed');
fixed = run_model(cfg);
disp(numel(fixed.allEvents))
```

### Batch study

```matlab
cfg = TurBID_config();
cfg.run.nSamples = 400;
cfg.run.seed = 123;
cfg.output.showGeometry = false;
cfg.output.directory = fullfile(cfg.output.directory, 'batch400');
batch = run_model(cfg);
disp(batch.backend)
```

In `auto` mode, up to 10 samples run serially. Larger batches request up to 12 process workers and fall back to serial execution if a suitable pool is unavailable. The client generates the sample design and writes all results. Set `cfg.compute.mode` to `'serial'` or `'cpu'` to select a backend explicitly.

Choose a separate output directory for each study. Reusing a directory updates matching files and retains folders from earlier studies. Set `cfg.output.postprocess = false` to skip batch figures and workbooks. The default MAT archive still contains the inputs, design and events.

## Read the results

| Workspace field | MAT variable | Contents |
| --- | --- | --- |
| `results.samples` | `design` | Input values and surface labels for each sample |
| `results.allEvents` | `ALL` | Recorded impacts and axial exits |
| `results.firstPerFace` | `FIRST_ALL` | First event per sample and face ID, with intact blades grouped by blade number |
| `results.terminalEvents` | `TERM` | Explicit stop events. Reaching the time limit creates no terminal record. |

The archive is `impact_events.mat`. Batch post-processing writes `blade_hits.log` for every slot. When events exist, `impact_data.xlsx` contains the combined tables. Per-target folders such as `Casing/` and `Blade_003/` hold workbooks and plots. Unhit mesh cells are white. The first-hit probability in a cell uses the total number of samples as its denominator.

Use `K_translationAbs` and `K_rotationAbs` to compare pre-impact energies across targets. The convenience field `KE` uses the rotor frame for attached blades and the disk, and the inertial frame for the casing and exits. All energy fields use joules.

## Model and scope

- The positive x axis points downstream. The initial span points along +z. The fragment starts in co-rotation with a 0.3 mm outer-corner clearance. Gravity points along inertial −z. Optional axial acceleration acts at the centre of mass.
- Contact uses Coulomb friction and Stronge's energetic restitution law. The simulation fixes `e = 0`. Static and dynamic coefficients default to 0.30 each. The residual root participates in contact and is excluded from impact statistics.
- The first impact on another blade, the first vertex crossing the inlet or outlet, the casing energy criterion, or the time limit ends a sample.
- The geometry is a uniform rectangular solid. Discrete vertex tests can miss edge intersections or fast passage through a surface. The solver tracks rigid motion and uses an empirical casing threshold. It does not resolve elastic stresses or continuous contact duration.
- A six-face impact mesh needs consistent target dimensions. Use one installation angle per batch for mesh comparisons. For angle sweeps, disable post-processing or run one batch per angle.

The related turbine-debris study describes a state-dependent restitution model. This repository uses the fixed-zero setting above. [Huang et al., Aerospace Science and Technology (2026)](https://doi.org/10.1016/j.ast.2026.112841)

## Code and tests

| File | Role |
| --- | --- |
| [TurBID_config.m](TurBID_config.m) and [model_post_config.m](model_post_config.m) | Physical parameters, sampling, output and plotting settings |
| [derive_model_parameters.m](derive_model_parameters.m) | Input checks and derived geometry, callable without a simulation |
| [run_model.m](run_model.m) | Integration, sample orchestration and event aggregation |
| [ResolveContactsImpulse_AnnularSector.m](ResolveContactsImpulse_AnnularSector.m) | Solid contacts, exits and termination |
| [solveImpact_StrongeEnergetic.m](solveImpact_StrongeEnergetic.m) | Normal impulse integration and stick–slip transitions |
| [PostProcessAndSave_NoVel.m](PostProcessAndSave_NoVel.m) and [+blade](+blade) | Reporting, geometry, dynamics and rendering helpers |

From the repository root, run the core checks with

```matlab
report = runtests('tests', 'Tag', 'Core');
assertSuccess(report)
```

Use `runtests('tests')` for the full suite, including figure exports and a serial versus two-worker comparison. The parallel test reports incomplete when its required toolboxes or pool are unavailable. Tests write into temporary folders.

## License

TurBID is distributed under the [GNU General Public License, version 3 only](LICENSE) (`GPL-3.0-only`), without warranty. If you distribute a covered modified version, license it under GPLv3 and provide the corresponding source as required by the license.
