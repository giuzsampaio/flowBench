classdef (Abstract) ComponentBase < handle
    % ComponentBase  Abstract base class for all flow network components.
    %
    %   ComponentBase defines the common interface and shared functionality
    %   for every hydraulic / pneumatic component in flowBench.  Concrete
    %   subclasses (Pipe, Bend, Valve, ...) must implement the three
    %   abstract methods that characterise the component's behaviour:
    %
    %       dP = computePressureDrop(obj, mdot, fluid, P, T)
    %       Q  = computeHeatTransfer(obj, mdot, fluid, Tin)
    %       [a, b] = getLinearizedCoefficients(obj, mdot, fluid, P, T)
    %
    %   The class also provides serialization (toStruct / fromStruct),
    %   icon loading, and a human-readable description.
    %
    %   See also Bend, AreaChange, Orifice, Valve, Inlet, Exhaust.

    % -----------------------------------------------------------------
    %  Properties
    % -----------------------------------------------------------------
    properties
        name            (1,:) char   = ''           % Human-readable name
        type            (1,:) char   = ''           % Component type tag
        category        (1,:) char   = 'Resistive'  % 'Resistive','Junction','FlowDriving','Boundary','Advanced'
        numPorts        (1,1) double = 2            % Number of flow ports
        portPositions   (:,2) double = [0 0; 1 0]   % Nx2 relative port positions
        geometry        (1,1) struct = struct()      % Arbitrary geometry parameters
        thermalProps    (1,1) struct = struct( ...
                            'surfaceArea',       NaN, ...
                            'heatTransferCoeff', NaN, ...
                            'wallTemp',          NaN, ...
                            'thermalResistance', NaN)
        rotation        (1,1) double = 0            % Orientation: 0, 90, 180, 270 deg
        userCorrelation                             % Correlation object or []
        defaultSaveable (1,1) logical = true        % Include in save files
        iconFile        (1,:) char   = ''           % Path to icon image
    end

    % -----------------------------------------------------------------
    %  Abstract methods — every concrete component MUST implement these
    % -----------------------------------------------------------------
    methods (Abstract)
        dP     = computePressureDrop(obj, mdot, fluid, P, T)
        %COMPUTEPRESSUREDROP  Return pressure drop [Pa] for mass flow mdot [kg/s].

        Q      = computeHeatTransfer(obj, mdot, fluid, Tin)
        %COMPUTEHEATTRANSFER  Return heat transfer rate [W] to the fluid.

        [a, b] = getLinearizedCoefficients(obj, mdot, fluid, P, T)
        %GETLINEARIZEDCOEFFICIENTS  Linearise dP around the current
        %   operating point:  dP ~ a * mdot + b.
        %   a = d(dP)/d(mdot),  b = dP_0 - a * mdot_0.
    end

    % -----------------------------------------------------------------
    %  Common concrete methods
    % -----------------------------------------------------------------
    methods
        function icon = getIcon(obj)
            % GETICON  Load and return the component icon.
            %
            %   icon = comp.getIcon()
            %
            %   Returns the image data (uint8 H x W x 3) from the file
            %   specified in obj.iconFile.  If the file is missing or
            %   empty, a 32x32 grey default icon is returned.

            if ~isempty(obj.iconFile) && isfile(obj.iconFile)
                try
                    icon = imread(obj.iconFile);
                    return
                catch
                    % fall through to default
                end
            end
            % Default: 32x32 mid-grey square
            icon = uint8(180 * ones(32, 32, 3));
        end

        function s = toStruct(obj)
            % TOSTRUCT  Serialize all ComponentBase properties to a struct.
            %
            %   s = comp.toStruct()
            %
            %   Subclasses should call  s = toStruct@ComponentBase(obj)
            %   and then append their own fields to s.

            s.className       = class(obj);
            s.name            = obj.name;
            s.type            = obj.type;
            s.category        = obj.category;
            s.numPorts        = obj.numPorts;
            s.portPositions   = obj.portPositions;
            s.geometry        = obj.geometry;
            s.thermalProps    = obj.thermalProps;
            s.rotation        = obj.rotation;
            s.defaultSaveable = obj.defaultSaveable;
            s.iconFile        = obj.iconFile;

            % Serialize user correlation if present
            if ~isempty(obj.userCorrelation) && isobject(obj.userCorrelation)
                s.userCorrelation = obj.userCorrelation.toStruct();
            else
                s.userCorrelation = [];
            end
        end

        function desc = describe(obj)
            % DESCRIBE  Return a human-readable one-line description.
            %
            %   desc = comp.describe()

            if isempty(obj.name)
                label = obj.type;
            else
                label = obj.name;
            end
            desc = sprintf('%s  [%s | %s | %d ports]', ...
                label, obj.type, obj.category, obj.numPorts);
        end
    end

    % -----------------------------------------------------------------
    %  Static factory
    % -----------------------------------------------------------------
    methods (Static)
        function obj = fromStruct(s)
            % FROMSTRUCT  Reconstruct a ComponentBase subclass from a struct.
            %
            %   comp = ComponentBase.fromStruct(s)
            %
            %   s must contain a 'className' field produced by toStruct.

            if ~isfield(s, 'className')
                error('ComponentBase:fromStruct:noClass', ...
                    'Struct must contain a ''className'' field.');
            end

            % Instantiate the correct subclass via its fromStruct
            constructor = str2func(s.className);
            obj = constructor();                      % default constructor

            % Restore base properties
            if isfield(s, 'name'),            obj.name            = s.name;            end
            if isfield(s, 'type'),            obj.type            = s.type;            end
            if isfield(s, 'category'),        obj.category        = s.category;        end
            if isfield(s, 'numPorts'),        obj.numPorts        = s.numPorts;        end
            if isfield(s, 'portPositions'),   obj.portPositions   = s.portPositions;   end
            if isfield(s, 'geometry'),        obj.geometry        = s.geometry;        end
            if isfield(s, 'thermalProps'),     obj.thermalProps    = s.thermalProps;    end
            if isfield(s, 'rotation'),        obj.rotation        = s.rotation;        end
            if isfield(s, 'defaultSaveable'), obj.defaultSaveable = s.defaultSaveable; end
            if isfield(s, 'iconFile'),        obj.iconFile        = s.iconFile;        end

            % Restore user correlation
            if isfield(s, 'userCorrelation') && isstruct(s.userCorrelation)
                obj.userCorrelation = Correlation.fromStruct(s.userCorrelation);
            else
                obj.userCorrelation = [];
            end

            % Let the subclass restore its own fields via overloaded
            % fromStruct if available.  We look for a method named
            % restoreFromStruct on the object (non-static helper).
            if ismethod(obj, 'restoreFromStruct')
                obj.restoreFromStruct(s);
            end
        end
    end

    % -----------------------------------------------------------------
    %  Protected helpers available to subclasses
    % -----------------------------------------------------------------
    methods (Access = protected)
        function Q = computeHeatTransferBase(obj, mdot, fluid, Tin)
            % COMPUTEHEATTRANSFERBASE  Default heat-transfer calculation
            %   shared by resistive components.
            %
            %   If thermalProps are fully specified the method computes
            %   convective heat transfer Q = U * A * (T_wall - T_fluid).
            %   Otherwise Q = 0.

            tp = obj.thermalProps;
            Q  = 0;

            % Check whether enough thermal data is available
            hasSA  = ~isnan(tp.surfaceArea);
            hasHTC = ~isnan(tp.heatTransferCoeff);
            hasTw  = ~isnan(tp.wallTemp);
            hasRth = ~isnan(tp.thermalResistance);

            if hasTw
                if hasRth && tp.thermalResistance > 0
                    % Q = (Tw - Tin) / R_th
                    Q = (tp.wallTemp - Tin) / tp.thermalResistance;
                elseif hasSA && hasHTC
                    % Q = h * A * (Tw - Tin)
                    Q = tp.heatTransferCoeff * tp.surfaceArea * (tp.wallTemp - Tin);
                end
            end
        end

        function [a, b] = linearizeByFiniteDifference(obj, mdot, fluid, P, T)
            % LINEARIZEBYFINITEDIFFERENCE  Numerical linearisation of dP
            %   vs mdot for use by getLinearizedCoefficients.
            %
            %   dP ~ a * mdot + b   where
            %     a = d(dP)/d(mdot)   (slope)
            %     b = dP_0 - a * mdot_0

            mdot0 = mdot;
            dP0   = obj.computePressureDrop(mdot0, fluid, P, T);

            % Central finite difference (or forward if mdot is very small)
            delta = max(abs(mdot0) * 1e-6, 1e-10);
            dP_plus  = obj.computePressureDrop(mdot0 + delta, fluid, P, T);
            dP_minus = obj.computePressureDrop(mdot0 - delta, fluid, P, T);

            a = (dP_plus - dP_minus) / (2 * delta);
            b = dP0 - a * mdot0;
        end

        function Re = reynoldsNumber(~, mdot, D, mu)
            % REYNOLDSNUMBER  Compute Reynolds number from mass flow.
            %   Re = 4 * mdot / (pi * D * mu)
            A  = pi / 4 * D^2;
            V  = abs(mdot) / (A * 1);   % velocity placeholder — need rho
            Re = abs(mdot) * D / (A * mu);  %  = rho*V*D / mu  with mdot = rho*V*A
            % Simplify: Re = 4*|mdot| / (pi*D*mu)
            Re = 4 * abs(mdot) / (pi * D * mu);
        end

        function f = frictionFactor(~, Re, eD)
            % FRICTIONFACTOR  Darcy friction factor via Churchill (1977).
            %   Valid for all Re (laminar, transitional, turbulent).
            %   eD = roughness / diameter.

            if Re < 1
                f = 64;  % effectively 64/Re with Re~1
                return
            end

            if Re <= 2300
                f = 64 / Re;
                return
            end

            % Churchill 1977 — explicit for all Re
            A_ch = (-2.457 * log((7/Re)^0.9 + 0.27 * eD))^16;
            B_ch = (37530 / Re)^16;
            f = 8 * ((8/Re)^12 + 1/(A_ch + B_ch)^1.5)^(1/12);
        end
    end
end
