# TurBID with a pretrained restitution model

[中文说明](README.zh-CN.md) · [Model verification](MODEL.md) · [GPL-3.0-only](LICENSE)

This self-contained example runs the full rotating blade-row simulation. A pretrained residual neural network updates the restitution coefficient **before each solid-contact impulse**. The resulting changes in translation and spin determine the subsequent trajectory. The main TurBID V1.0 case in the parent folder retains its zero-restitution setting.

## Run a blade release

Set the MATLAB current folder to `example` and run [TurBID.m](TurBID.m).

```matlab
TurBID
disp(results.terminalEvents)
```

Keep [the +blade package](+blade) and [the weights](final_resmlp_7d.mat) beside the script. The fixed case runs in base MATLAB, tested on Windows with R2023b. The numerical inference code needs no Python session, Deep Learning Toolbox or training data.

The example releases a 23 mm tip fragment at 5000 rpm with a −15° installation angle. It checks the casing, disk, residual root and all 89 intact blades. The first hit on an intact blade ends the run. Other stopping conditions include a vertex crossing the inlet or outlet, the casing energy criterion and the time limit.

| Reference event | Time (ms) | Network ratio | Stronge e |
| --- | ---: | ---: | ---: |
| First casing contact | 0.090 | 0.886610 | 0.941600 |
| Blade 3, terminal contact | 0.270 | 0.552355 | 0.743206 |

These are numerical checks for the supplied configuration. Contact timing is sensitive to the time step and the ordering of simultaneous contacts.

## Read the results

The program creates `result/` under this folder. A repeat run writes to the same filenames.

- `impact_events.mat` contains the configuration, all reported events, first contacts and terminal events.
- `restitution.csv` lists solver updates in order, including the seven network inputs, the predicted ratio (`nnRatio`), the coefficient passed to the solver (`e`), normal impulse (`J`, N s) and compression and restitution work (`WC`, `WR`, J). Time `t` is in seconds.
- `restitution.png`, `.pdf` and `.fig` show restitution and normal impulse. Multiple updates can share a time stamp. The horizontal axis counts contact updates, which can include multiple vertices and iterative corrections.

## Compare with a fixed coefficient

Run the following from `example/` to keep the comparison in its own folder.

```matlab
cfg = TurBID_config();
cfg.contact.restitutionModel = 'constant';
cfg.contact.e = 0;
cfg.output.directory = fullfile(cfg.output.directory,'zero_e');
baseline = run_model(cfg);
```

[TurBID_config.m](TurBID_config.m) defaults to `'resmlp'`. In this mode the solver gets a new value at each impact and ignores the constant setting. Set `cfg.run.batch = true` to use the original Latin hypercube sampling and impact maps. Batch sampling requires Statistics and Machine Learning Toolbox. Automatic CPU parallelism above ten cases uses up to twelve workers when Parallel Computing Toolbox is available.

## Physical interpretation

The network estimates a kinetic-energy ratio. This example uses that output as a proxy for the normal restitution-to-compression work ratio, with `e = sqrt(nnRatio)`. That mapping is a modelling assumption. See [the model notes](MODEL.md) for conventions, scope and the optional `verify_example` check.

## Related publication

Y. Huang, J. Yang, M. Xu and R. Chen. [Fast prediction of impact distributions for turbine blade debris in low-speed regime](https://doi.org/10.1016/j.ast.2026.112841). *Aerospace Science and Technology* 177, Part E (2026), 112841.
