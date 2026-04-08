classdef FlowLink < handle
    % FlowLink  Base class for all flow links in the network.
    %
    %   A FlowLink connects two FlowNodes and carries flow. Subclasses
    %   implement specific pressure-drop and heat-transfer models.
    %
    %   This is a concrete class (not abstract) so that fromStruct can
    %   instantiate it directly when dispatching to subclasses.  The base
    %   implementations of computeLinkPressureDrop and
    %   getLinearizedCoefficients throw errors and must be overridden.
    %
    %   Subclasses: StandardLink, ZeroResistanceLink, UserDefinedLink,
    %               CardPassageLink, SpecifiedFlowLink

    properties
        id              (1,:) char      = ''            % Unique identifier (UUID)
        name            (1,:) char      = ''            % Display name
        type            (1,:) char      = 'Standard'    % 'Standard','ZeroResistance','UserDefined','CardPassage','SpecifiedFlow'

        nodeFromID      (1,:) char      = ''            % Source node ID
        nodeToID        (1,:) char      = ''            % Destination node ID

        component                       = []            % Attached component (handle or empty)

        % --- Solution variables (set by solver) ---
        massFlowRate    (1,1) double    = 0             % Mass flow rate (kg/s), positive = from->to
        velocity        (1,1) double    = 0             % Bulk velocity (m/s)
        reynoldsNumber  (1,1) double    = 0             % Reynolds number
        pressureDrop    (1,1) double    = 0             % Total pressure drop from->to (Pa)
        heatTransferRate(1,1) double    = 0             % Heat transfer rate (W)

        % --- Geometry ---
        multiplier      (1,1) double    = 1             % Parallel paths multiplier
        diameter        (1,1) double    = 0.05          % Hydraulic diameter (m)
        length          (1,1) double    = 1             % Pipe length (m)
        roughness       (1,1) double    = 1e-6          % Surface roughness (m), default smooth
        area            (1,1) double    = 0             % Cross-sectional area (m2)
    end

    properties (Dependent)
        isConnected     % True if both nodeFromID and nodeToID are set
        fromNodeID      % Alias for nodeFromID (used by solver)
        toNodeID        % Alias for nodeToID   (used by solver)
    end

    events
        LinkModified
    end

    methods
        function obj = FlowLink(name)
            % FlowLink  Construct a new link with a unique UUID.
            %
            %   lnk = FlowLink()
            %   lnk = FlowLink('Pipe-1')

            obj.id = FlowLink.generateUUID();
            obj.computeArea();
            if nargin >= 1 && ~isempty(name)
                obj.name = name;
            end
        end

        function computeArea(obj)
            % computeArea  Compute cross-sectional area from diameter.

            obj.area = pi/4 * obj.diameter^2;
        end

        function dir = getFlowDirection(obj)
            % getFlowDirection  Return +1 (from->to), -1 (to->from), or 0.

            if obj.massFlowRate > 0
                dir = 1;
            elseif obj.massFlowRate < 0
                dir = -1;
            else
                dir = 0;
            end
        end

        function val = get.isConnected(obj)
            val = ~isempty(obj.nodeFromID) && ~isempty(obj.nodeToID);
        end

        function val = get.fromNodeID(obj)
            val = obj.nodeFromID;
        end
        function set.fromNodeID(obj, val)
            obj.nodeFromID = val;
        end

        function val = get.toNodeID(obj)
            val = obj.nodeToID;
        end
        function set.toNodeID(obj, val)
            obj.nodeToID = val;
        end

        % ----------------------------------------------------------------
        %   Methods that subclasses MUST override.
        %   Base implementations throw an error if called directly on a
        %   plain FlowLink.  This pattern avoids making FlowLink abstract
        %   while still enforcing override discipline.
        % ----------------------------------------------------------------

        function dP = computeLinkPressureDrop(obj, mdot, fluid, P, T) %#ok<INUSD>
            % computeLinkPressureDrop  Compute pressure drop for the link.
            %
            %   dP = link.computeLinkPressureDrop(mdot, fluid, P, T)
            %
            %   mdot  - mass flow rate (kg/s)
            %   fluid - Fluid object (provides density, viscosity, etc.)
            %   P     - upstream pressure (Pa)
            %   T     - upstream temperature (K)
            %
            %   Must be overridden by subclasses.

            error('FlowLink:NotImplemented', ...
                ['computeLinkPressureDrop must be overridden by subclass ''%s''. ', ...
                 'Do not call this method on a plain FlowLink.'], class(obj));
        end

        function [a, b] = getLinearizedCoefficients(obj, mdot, fluid, P, T) %#ok<INUSD>
            % getLinearizedCoefficients  Return linearized dP = a*mdot + b.
            %
            %   [a, b] = link.getLinearizedCoefficients(mdot, fluid, P, T)
            %
            %   Linearization around the current operating point for use in
            %   the pressure-correction solver.
            %
            %   Must be overridden by subclasses.

            error('FlowLink:NotImplemented', ...
                ['getLinearizedCoefficients must be overridden by subclass ''%s''. ', ...
                 'Do not call this method on a plain FlowLink.'], class(obj));
        end

        % ----------------------------------------------------------------
        %   Serialization
        % ----------------------------------------------------------------

        function s = toStruct(obj)
            % toStruct  Serialize link to a struct.

            s.id                = obj.id;
            s.name              = obj.name;
            s.type              = obj.type;
            s.nodeFromID        = obj.nodeFromID;
            s.nodeToID          = obj.nodeToID;
            s.massFlowRate      = obj.massFlowRate;
            s.velocity          = obj.velocity;
            s.reynoldsNumber    = obj.reynoldsNumber;
            s.pressureDrop      = obj.pressureDrop;
            s.heatTransferRate  = obj.heatTransferRate;
            s.multiplier        = obj.multiplier;
            s.diameter          = obj.diameter;
            s.length            = obj.length;
            s.roughness         = obj.roughness;
            s.area              = obj.area;
            s.className         = class(obj);

            % Serialize attached component if present
            if ~isempty(obj.component) && isvalid(obj.component) ...
                    && ismethod(obj.component, 'toStruct')
                s.component = obj.component.toStruct();
            else
                s.component = [];
            end
        end
    end

    methods (Static)
        function obj = fromStruct(s)
            % fromStruct  Reconstruct a FlowLink (or subclass) from a struct.
            %
            %   link = FlowLink.fromStruct(s)
            %
            %   Dispatches to the correct subclass constructor based on
            %   s.type or s.className.

            % Determine subclass
            if isfield(s, 'className') && ~isempty(s.className)
                className = s.className;
            elseif isfield(s, 'type')
                className = FlowLink.typeToClassName(s.type);
            else
                className = 'FlowLink';
            end

            % Instantiate the right subclass
            switch className
                case 'StandardLink'
                    obj = StandardLink();
                case 'ZeroResistanceLink'
                    obj = ZeroResistanceLink();
                case 'UserDefinedLink'
                    obj = UserDefinedLink();
                case 'CardPassageLink'
                    obj = CardPassageLink();
                case 'SpecifiedFlowLink'
                    obj = SpecifiedFlowLink();
                otherwise
                    obj = FlowLink();
            end

            % Populate common properties
            if isfield(s, 'id'),                obj.id = s.id; end
            if isfield(s, 'name'),              obj.name = s.name; end
            if isfield(s, 'type'),              obj.type = s.type; end
            if isfield(s, 'nodeFromID'),        obj.nodeFromID = s.nodeFromID; end
            if isfield(s, 'nodeToID'),          obj.nodeToID = s.nodeToID; end
            if isfield(s, 'massFlowRate'),      obj.massFlowRate = s.massFlowRate; end
            if isfield(s, 'velocity'),          obj.velocity = s.velocity; end
            if isfield(s, 'reynoldsNumber'),    obj.reynoldsNumber = s.reynoldsNumber; end
            if isfield(s, 'pressureDrop'),      obj.pressureDrop = s.pressureDrop; end
            if isfield(s, 'heatTransferRate'),  obj.heatTransferRate = s.heatTransferRate; end
            if isfield(s, 'multiplier'),        obj.multiplier = s.multiplier; end
            if isfield(s, 'diameter'),          obj.diameter = s.diameter; end
            if isfield(s, 'length'),            obj.length = s.length; end
            if isfield(s, 'roughness'),         obj.roughness = s.roughness; end
            if isfield(s, 'area'),              obj.area = s.area; end

            % Populate subclass-specific properties
            switch className
                case 'UserDefinedLink'
                    if isfield(s, 'correlation') && ~isempty(s.correlation)
                        obj.correlation = Correlation.fromStruct(s.correlation);
                    end
                case 'CardPassageLink'
                    if isfield(s, 'cardWidth'),    obj.cardWidth = s.cardWidth; end
                    if isfield(s, 'cardHeight'),   obj.cardHeight = s.cardHeight; end
                    if isfield(s, 'cardSpacing'),  obj.cardSpacing = s.cardSpacing; end
                    if isfield(s, 'numCards'),     obj.numCards = s.numCards; end
                case 'SpecifiedFlowLink'
                    if isfield(s, 'specifiedMassFlowRate')
                        obj.specifiedMassFlowRate = s.specifiedMassFlowRate;
                    end
            end

            % Reconstruct component if stored
            % (Component reconstruction depends on the component library;
            %  we store it but defer full reconstruction to the caller.)
            if isfield(s, 'component') && isstruct(s.component) ...
                    && isfield(s.component, 'className')
                try
                    compClass = s.component.className;
                    if exist(compClass, 'class') == 8  %#ok<EXIST>
                        compMeta = meta.class.fromName(compClass);
                        fromStructMethod = findobj(compMeta.MethodList, 'Name', 'fromStruct');
                        if ~isempty(fromStructMethod) && fromStructMethod.Static
                            obj.component = feval([compClass '.fromStruct'], s.component);
                        end
                    end
                catch
                    % Component class not on path; leave empty
                    obj.component = [];
                end
            end
        end
    end

    methods (Static, Access = private)
        function uuid = generateUUID()
            try
                uuid = char(java.util.UUID.randomUUID());
            catch
                hexChars = '0123456789abcdef';
                sections = [8, 4, 4, 4, 12];
                parts = cell(1, numel(sections));
                for k = 1:numel(sections)
                    idx = randi(16, 1, sections(k));
                    parts{k} = hexChars(idx);
                end
                uuid = strjoin(parts, '-');
            end
        end

        function cn = typeToClassName(linkType)
            % typeToClassName  Map link type string to class name.

            switch linkType
                case 'Standard',        cn = 'StandardLink';
                case 'ZeroResistance',  cn = 'ZeroResistanceLink';
                case 'UserDefined',     cn = 'UserDefinedLink';
                case 'CardPassage',     cn = 'CardPassageLink';
                case 'SpecifiedFlow',   cn = 'SpecifiedFlowLink';
                otherwise,              cn = 'FlowLink';
            end
        end
    end
end
