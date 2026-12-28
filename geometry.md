# Blade geometry and contact coordinates

TurBID models a uniform cuboid cut from the tip of a rectangular blade. The fragment, the attached blade row and the residual root share the installation angle. The model uses metres, kilograms and seconds. Configuration fields ending in `Deg` use degrees.

## Inspect a fragment

Run this example from the repository root in MATLAB. It uses the midpoints of the configured ranges and does not run a simulation.

```matlab
cfg = TurBID_config();
geom = derive_model_parameters(cfg);
d = geom.singleSpan;
dimensions = [cfg.blade.rootChord, cfg.blade.thickness, d];
body = blade.createBodyGeometry(cfg.blade.shape, dimensions, cfg.material.density);
disp(body.mass)
disp(body.inertiaBody)
```

[`blade.createBodyGeometry`](../+blade/createBodyGeometry.m) accepts `'cuboid'` and requires three positive lengths and a positive density in kg/m³. Its body frame is centred at the fragment's centre of mass. The local axes are chordwise **x′**, through-thickness **y′** and spanwise **z′** toward the tip.

| Returned field | Meaning for a cuboid |
| --- | --- |
| `shape`, `dimensions` | `'cuboid'` and a row vector of chord, thickness and fragment span |
| `verticesBody` | 8 × 3 array of body-frame points in metres. Rows 1–4 bound the fracture plane and rows 5–8 bound the tip. |
| `faces` | 6 × 4 array of one-based vertex indices for display |
| `faceRegions` | One label per face, in order: `fracture`, `tip`, `negativeY`, `edge`, `positiveY`, `edge` |
| `mass` | Density times the volume of the detached fragment, in kg |
| `inertiaBody` | 3 × 3 inertia tensor about the centre of mass in body axes, in kg·m². The cuboid's principal axes coincide with its body axes. |
| `centroidFromBase` | Vector from the centre of the fracture face to the centre of mass, `[0; 0; d/2]` |
| `hasTipFace` | `true` for a cuboid with a finite-area tip |
| `radialCoordinates` | Per-vertex span measured from the fragment's fracture face, ranging from 0 to `d` |

## Installation and span

The rotor axis is **x**, positive downstream. At the release slot, the root lies on the disk tangent plane `z = innerRadius`. At zero installation angle the chord points along +x. Positive installation angles follow the right-hand rule about the local outward radial axis, initially +z. The configured `axialOffset` locates the root centre relative to the disk midplane.

For chord `c`, thickness `t` and installation angle `a` in degrees, [`derive_model_parameters`](../derive_model_parameters.m) and [`blade.tipHeightAtAngle`](../+blade/tipHeightAtAngle.m) use

```matlab
axialFootprint = c*abs(cosd(a)) + t*abs(sind(a));
halfWidthY = (c*abs(sind(a)) + t*abs(cosd(a)))/2;
tipRadius = cfg.geometry.outerRadius - cfg.geometry.tipRadialClearance;
tipZ = sqrt(tipRadius^2 - halfWidthY^2);
```

The full axial footprint must fit between the two disk end planes for every configured angle. The outermost tip corner sets the radial clearance. At a fixed angle, changing `d` moves the fracture plane to `tipZ - d` and the fragment centre to `tipZ - d/2`. The tip remains at the same height.

Three different distances appear in the code.

| Quantity | Reference |
| --- | --- |
| `R_cyl` | Cylindrical distance from the engine axis, `hypot(y,z)` |
| `r_span` | Perpendicular distance from the target blade's physical root tangent plane, positive toward its tip |
| `body.radialCoordinates` | Distance along the detached fragment from its own fracture face |

For a blade hit, the target's span direction is `targetRotation(:,3)`. The event stores `r_span = dot(pC - axisOrigin, targetSpanDir) - innerRadius`, where `axisOrigin = [axialOffset; 0; 0]` and `pC` is the contact point in rotor coordinates. The root extension drawn by [`blade.rootDisplayBox`](../+blade/rootDisplayBox.m) only closes the visual gap at the curved disk. The physical tangent plane defines the statistics and collision geometry.

## Surface identity and display

[`blade.identifyRotorSurfaces`](../+blade/identifyRotorSurfaces.m) compares the installed +y′ normal with the root velocity `cross(OmegaVec, rootPosition)`. The sign of their dot product identifies the side facing the direction of rotation. The caller selects `cfg.rotor.machineType`.

| Machine type | Rotation-facing side | Opposite side |
| --- | --- | --- |
| `'turbine'` (default) | Back (suction) | Pressure |
| `'compressor'` (including a fan) | Pressure | Back (suction) |

These labels follow a flat-plate convention and stay attached to the body during flight. They describe the installed orientation without solving an aerodynamic pressure field.

[`blade.fragmentDisplayGeometry`](../+blade/fragmentDisplayGeometry.m) creates a separate display mesh. The default colours are red for fracture, blue for tip, pale yellow for back, pale pink for pressure and grey for chord ends. For a mesh with `hasTipFace = false`, the renderer splits convex polygons at `max(radialCoordinates) - tipBandDepth` to draw a tip band (5 mm by default). The fracture keeps its own colour. The renderer can also accept explicit `pressure` and `back` labels.

## Contact geometry and extension limits

[`blade.buildBladeRow`](../+blade/buildBladeRow.m) creates one oriented box for each intact blade around the full annulus. At the default 4° pitch there are 90 slots. The released blade occupies slot number 2, with blade 1 ahead in the direction of travel and blade 3 following. The residual root participates in collisions but is excluded from event statistics.

[`ResolveContactsImpulse_AnnularSector`](../ResolveContactsImpulse_AnnularSector.m) checks individual fragment vertices at discrete time steps. For a point inside a blade box, the nearest box face provides the outward normal. A vertex-only test can miss edge intersections and fast passage through a thin target. [`blade.buildBladeImpactMesh`](../+blade/buildBladeImpactMesh.m) bins the first hit per sample on each target blade using `targetSurfaceAxis`, `targetSurfaceSign` and `targetLocalPoint`. All samples in a single blade atlas must share the same target half-dimensions.

Supporting a curved blade requires changes beyond the fragment factory.

1. Convert source units and axes to the engine frame, define the root datum and cut location, and build a closed surface with consistent face orientation and surface labels.
2. Compute mass, centroid and the full centroidal inertia tensor from the actual volume and density. Re-centre the vertices, preserve products of inertia and update the release pose in [`run_model`](../run_model.m) to use the computed centroid.
3. Update installation, clearance, residual-root and containment calculations that assume rectangular dimensions. Use boxes for candidate rejection and resolve contacts on the actual surfaces, including edge and swept contacts where needed.
4. Map contact points to physical surface elements and their local frames. Replace the six-face box bins with mesh cells and use each cell's actual area for area-normalized statistics.
