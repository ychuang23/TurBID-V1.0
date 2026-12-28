function display = fragmentDisplayGeometry(body,appearance,surfaceIdentity)
%FRAGMENTDISPLAYGEOMETRY Independent flat-colour mesh for fragment rendering.
%   display = blade.fragmentDisplayGeometry(body,appearance,surfaceIdentity)
%   verticesBody/faces/faceColors belong only to the display mesh. The input
%   physical mesh, mass and inertia are never modified.
%   faceRegions: fracture, tip, negativeY, positiveY, edge; true curved meshes
%   may instead supply their own pressure/back labels. Geometric +/-y labels
%   require an explicit identity fixed at release; no pose-based guessing.
%   If hasTipFace=false, each convex mesh polygon is split at the exact
%   piecewise-linear radial-coordinate threshold max(r)-tipBandDepth.
%   This handles a tip line without painting an entire coarse face blue.
%   Fracture faces stay red even when the blue band covers the whole span.
% SPDX-License-Identifier: GPL-3.0-only

    if nargin<3, surfaceIdentity=[]; end
    vertices = body.verticesBody;
    faces = body.faces;
    validateattributes(vertices,{'numeric'},{'real','finite','2d','ncols',3});
    validateattributes(faces,{'numeric'},{'real','2d'});
    validateattributes(body.hasTipFace,{'logical','numeric'},{'scalar'});
    if ~ismember(body.hasTipFace,[false,true])
        error('blade:DisplayTipFlag','hasTipFace must be true or false.');
    end
    regions = cellstr(string(body.faceRegions(:)));
    if numel(regions)~=size(faces,1)
        error('blade:DisplayFaceRegions','Each physical face needs one faceRegions label.');
    end
    names = {'fracture','tip','back','pressure','edge'};
    for k=1:numel(names)
        validateattributes(appearance.(names{k}),{'numeric'}, ...
            {'real','finite','vector','numel',3,'>=',0,'<=',1});
    end
    baseColors = zeros(size(faces,1),3);
    for face=1:size(faces,1)
        region = resolveRegion(regions{face},surfaceIdentity);
        regions{face} = region;
        if ~ismember(region,names)
            error('blade:DisplayFaceRegion','Unknown display face region "%s".',region);
        end
        color = appearance.(region);
        baseColors(face,:) = color(:).';
        indices = faces(face,~isnan(faces(face,:)));
        if numel(indices)<3 || any(indices<1 | indices>size(vertices,1) | indices~=fix(indices))
            error('blade:DisplayFaceIndices','Each face needs at least three valid vertex indices.');
        end
    end

    if body.hasTipFace
        % Default cuboid keeps the same six faces and their semantic colours.
        display = struct('verticesBody',vertices,'faces',faces,'faceColors',baseColors);
        return;
    end

    radial = body.radialCoordinates(:);
    validateattributes(radial,{'numeric'}, ...
        {'real','finite','vector','numel',size(vertices,1)});
    validateattributes(appearance.tipBandDepth,{'numeric'}, ...
        {'real','finite','scalar','nonnegative'});
    threshold = max(radial)-appearance.tipBandDepth;
    parts = cell(0,1);
    colors = zeros(0,3);
    for face=1:size(faces,1)
        indices = faces(face,~isnan(faces(face,:)));
        polygon = vertices(indices,:);
        coordinate = radial(indices);
        if strcmp(regions{face},'fracture')
            addPolygon(polygon,appearance.fracture);
        elseif all(coordinate>=threshold)
            addPolygon(polygon,appearance.tip);
        elseif all(coordinate<=threshold)
            addPolygon(polygon,baseColors(face,:));
        else
            % Sutherland-Hodgman clipping against the scalar-coordinate plane.
            lower = clipPolygon(polygon,coordinate,threshold,false);
            upper = clipPolygon(polygon,coordinate,threshold,true);
            addPolygon(lower,baseColors(face,:));
            addPolygon(upper,appearance.tip);
        end
    end
    if isempty(parts)
        display = struct('verticesBody',zeros(0,3),'faces',zeros(0,0),'faceColors',zeros(0,3));
        return;
    end
    lengths = cellfun(@(part) size(part,1),parts);
    display.verticesBody = vertcat(parts{:});
    display.faces = nan(numel(parts),max(lengths));
    offset = 0;
    for face=1:numel(parts)
        display.faces(face,1:lengths(face)) = offset+(1:lengths(face));
        offset = offset+lengths(face);
    end
    display.faceColors = colors;

    function addPolygon(polygon,color)
        polygon = removeRepeatedVertices(polygon);
        if size(polygon,1)<3, return; end
        edgeScale = max(vecnorm(polygon-polygon(1,:),2,2));
        centred = polygon-polygon(1,:);
        areaVector = sum(cross(centred,centred([2:end,1],:),2),1)/2;
        if norm(areaVector)<=64*eps*max(edgeScale^2,realmin)
            return; % A zero-area tip line is not a blue area face.
        end
        parts{end+1,1} = polygon;
        colors(end+1,:) = color(:).';
    end
end

function clipped = clipPolygon(polygon,coordinate,threshold,keepUpper)
    clipped = zeros(0,3);
    count = size(polygon,1);
    for current=1:count
        previous = mod(current-2,count)+1;
        p0 = polygon(previous,:); p1 = polygon(current,:);
        r0 = coordinate(previous); r1 = coordinate(current);
        if keepUpper
            inside0 = r0>=threshold; inside1 = r1>=threshold;
        else
            inside0 = r0<=threshold; inside1 = r1<=threshold;
        end
        if inside0~=inside1
            fraction = (threshold-r0)/(r1-r0);
            clipped(end+1,:) = p0+fraction*(p1-p0); %#ok<AGROW>
        end
        if inside1
            clipped(end+1,:) = p1; %#ok<AGROW>
        end
    end
end

function polygon = removeRepeatedVertices(polygon)
    if isempty(polygon), return; end
    scale = max(vecnorm(polygon-polygon(1,:),2,2));
    tolerance = 32*eps*max(scale,realmin);
    keep = [true;vecnorm(diff(polygon,1,1),2,2)>tolerance];
    polygon = polygon(keep,:);
    if size(polygon,1)>1 && norm(polygon(end,:)-polygon(1,:))<=tolerance
        polygon(end,:) = [];
    end
end

function region = resolveRegion(region,identity)
    if ~ismember(region,{'negativeY','positiveY'})
        return; % An actual curved surface can already carry its real label.
    end
    if ~isstruct(identity) || ~isscalar(identity) || ...
            ~isfield(identity,'pressureSideSign') || ~isfield(identity,'backSideSign')
        error('blade:MissingSurfaceIdentity', ...
            'Geometric +/-y faces require an explicit pressure/back identity fixed at release.');
    end
    pressureSign = identity.pressureSideSign;
    backSign = identity.backSideSign;
    if ~isnumeric(pressureSign) || ~isscalar(pressureSign) || ...
            ~isnumeric(backSign) || ~isscalar(backSign) || ...
            ~ismember(pressureSign,[-1,1]) || backSign~=-pressureSign
        error('blade:InvalidSurfaceIdentity','Pressure/back signs must be opposite values +1 and -1.');
    end
    faceSign = 2*strcmp(region,'positiveY')-1;
    if faceSign==pressureSign
        region = 'pressure';
    else
        region = 'back';
    end
end
