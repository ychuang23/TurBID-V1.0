function geometry = createBodyGeometry(shape,dimensions,density)
%CREATEBODYGEOMETRY Body geometry and mass properties in SI units.
%   geometry = blade.createBodyGeometry('cuboid',[chord thickness span],rho)
%   Body axes are x'=chord, y'=thickness, z'=span. verticesBody are centred
%   at the mass centroid. centroidFromBase locates that centroid relative to
%   the centre of the body's base section, before installation rotation.
%   Only the cuboid backend is implemented. Curved/LEAP geometry requires a
%   separate mesh, mass-properties and contact implementation.
% SPDX-License-Identifier: GPL-3.0-only

    if ~((ischar(shape) && isrow(shape)) || (isstring(shape) && isscalar(shape)))
        error('blade:BodyShape','shape must be a character row or scalar string.');
    end
    shape = lower(strtrim(char(shape)));
    if ~strcmp(shape,'cuboid')
        error('blade:UnsupportedBodyShape', ...
            'Body shape "%s" is not implemented. The available backend is "cuboid".',shape);
    end
    validateattributes(dimensions,{'numeric'}, ...
        {'real','finite','vector','numel',3,'positive'},mfilename,'dimensions');
    validateattributes(density,{'numeric'}, ...
        {'real','finite','scalar','positive'},mfilename,'density');
    dimensions = double(dimensions(:).');
    density = double(density);
    c = dimensions(1);
    t = dimensions(2);
    d = dimensions(3);
    mass = c*t*d*density;

    geometry = struct();
    geometry.shape = shape;
    geometry.dimensions = dimensions;
    % Preserve the original run_model vertex and face ordering.
    geometry.verticesBody = 0.5*[ ...
        -c,-t,-d; c,-t,-d; c,t,-d; -c,t,-d; ...
        -c,-t, d; c,-t, d; c,t, d; -c,t, d];
    geometry.faces = [1 2 3 4;5 6 7 8;1 2 6 5;2 3 7 6;3 4 8 7;4 1 5 8];
    geometry.mass = mass;
    geometry.inertiaBody = (mass/12)*diag([t^2+d^2,c^2+d^2,c^2+t^2]);
    geometry.centroidFromBase = [0;0;d/2];
    % Geometric face labels; machine-dependent pressure/back names are separate.
    geometry.faceRegions = {'fracture','tip','negativeY','edge','positiveY','edge'};
    geometry.hasTipFace = true;
    geometry.radialCoordinates = geometry.verticesBody(:,3)+geometry.centroidFromBase(3);
end
