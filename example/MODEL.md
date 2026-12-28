# Pretrained network and impact coupling

[Run the example](README.md) · [中文说明](README.zh-CN.md)

## Parameter identity

The original network is a 7-input ResMLP. A 128-unit input projection and five two-layer residual blocks use ReLU activations. A scalar sigmoid produces the prediction. [The MATLAB forward pass](+blade/predictRestitution.m) evaluates this network with the original parameters. The network is frozen throughout the simulation.

The supplied [MAT file](final_resmlp_7d.mat) contains the numeric parameters and the matching input standardization constants. PyTorch linear layers store output-by-input matrices. The MATLAB export transposes those matrices for row-vector multiplication and stacks corresponding residual layers along dimension three.

The original training checkpoint and the archived simulator's checkpoint matched byte for byte. After reversing the storage changes, all 24 tensors (166,273 float32 values) matched bit for bit across PyTorch, ONNX and MATLAB. The seven means and seven scales matched the original float64 arrays exactly. No fitting was performed.

| Artifact | SHA-256 |
| --- | --- |
| Original PyTorch `final_resmlp_7d.pt` | `fc1c4f6ce39929396425a491f65cba09194cb31ef061fd25e6cc6e6a5e6fde30` |
| Original ONNX `final_resmlp_7d.onnx` | `2c1f56eb97657183811125b10435eb1623b101e9cfeb14d7116e8f3dac91ccd9` |
| Original scaler `preprocess_scaler_7d.npz` | `8d5bf8abd5b270a81b9420ff1f0876a7310efdbdb60500343ca472951e71a808` |
| Bundled `final_resmlp_7d.mat` | `7d5fffd9ef784a246fac13e3e6ed602cbee35ea84a1ed761ea69edcba0654842` |

## How the network affects motion

1. [The contact resolver](ResolveContactsImpulse_AnnularSector.m) requires the contact point to be approaching the solid. It uses the signed relative contact-point velocity for this decision and for friction.
2. The network uses the pre-impulse **centroid** velocity relative to the target. For the stationary casing this is the absolute centroid velocity expressed in the rotating basis. For a rotor-attached target this is the centroid velocity relative to the rotor.
3. With surface normal `n` and relative velocity `v`, the seven inputs are `[abs(v·n), norm(v − (v·n)n), 1000*d, qw, qx, qy, qz]`. Speeds are in m/s and fragment span `d` is supplied in metres, then converted to millimetres. This follows the training feature order and units. The use of the acute incidence angle folds the sign of the centroid normal speed. A rotating corner can approach even while the centroid recedes.
4. TurBID uses chord, thickness and span as body axes, with the rotor along x. To express the pose in the earlier thickness, chord and span convention with the rotor along y, the example applies the same proper rotation to both bases. The scalar-first unit quaternion changes from `[w,x,y,z]` to `[w,−y,x,z]`. If the scalar part is negative, all signs are reversed. The logged `nnQ*` fields contain the resulting network pose.
5. Each feature is standardized using its original mean and scale. The network produces `nnRatio`. The example sets `e = sqrt(nnRatio)` for this update only. [Stronge integration](solveImpact_StrongeEnergetic.m) uses the target `WR = e^2 * abs(WC)` and updates both velocity and angular velocity before the next contact.

## Scope

The training target was the ratio of kinetic energies across a contact-force peak. Treating this ratio as a normal work ratio is an assumption of the coupling. Friction and rotation can change the total kinetic-energy balance. The predicted ratio need not equal the ratio of total kinetic energies computed by the rigid-body solver.

The example applies the network to all solid targets, including intact blades. The earlier simulator used a prescribed ratio for adjacent blades. The example also follows the training conventions for speed components and height units. Model identity therefore does not imply identical historical trajectories. The pose mapping, transfer to different targets and use during repeated contact corrections require application-specific validation. Inlet and outlet crossings apply no impulse. Residual-root contacts affect motion and are excluded from reporting.

## Check the installation

Run `verify_example` in MATLAB from this folder. [The check](verify_example.m) verifies the MAT file digest when a JVM is available, compares synthetic probes against stored ONNX references, checks the work balance, repeats the release with zero restitution and verifies free exit.

In the reference run, the seven inputs were independently reconstructed from the saved pre-impact states. Replaying all 15 reported contact updates through the original ONNX model gave maximum absolute differences below **8.35 × 10⁻⁸** for the ratio and **4.45 × 10⁻⁸** for the equivalent coefficient. These comparisons test the implementation. They do not measure prediction error against physical experiments.
