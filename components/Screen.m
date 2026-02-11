classdef Screen < ComponentBase
    % SCREEN  Wire mesh or perforated plate flow resistance.
    %
    %   Models the pressure drop through a wire mesh screen or perforated
    %   plate using Idelchik-type correlations.
    %
    %   Loss coefficient:
    %       K = kScreen * (1/porosity^2 - 1)
    %   where kScreen depends on the wire Reynolds number:
    %       Re_wire > 400:  kScreen ~ 1.0
    %       Re_wire < 400:  kScreen increases per Idelchik data
    %
    %   References:
    %       Idelchik, I.E., "Handbook of Hydraulic Resistance", 3rd ed.,
    %           Diagrams 8-1 through 8-6.
    %       Wieghardt, K., "On the resistance of screens", Aeronautical
    %           Quarterly, 1953.
    %
    %   See also ComponentBase, Filter.

    % -----------------------------------------------------------------
    %  Properties
    % -----------------------------------------------------------------
    properties
        porosity      (1,1) double = 0.60      % Open-area ratio (0-1)
        wireDiameter  (1,1) double = 0.5e-3    % Wire diameter [m]
        meshCount     (1,1) double = 1000       % Wires per metre
        thickness     (1,1) double = 1.0e-3    % Screen thickness [m]
        pipeDiameter  (1,1) double = 0.05      % Upstream pipe diameter [m]
    end

    properties (Dependent, SetAccess = private)
        pipeArea       % Pipe cross-section area [m^2]
    end

    % -----------------------------------------------------------------
    %  Constructor
    % -----------------------------------------------------------------
    methods
        function obj = Screen()
            obj.type     = 'Screen';
            obj.category = 'Resistive';
            obj.numPorts = 2;
            obj.portPositions = [0 0; 1 0];
        end
    end

    % -----------------------------------------------------------------
    %  Dependent get methods
    % -----------------------------------------------------------------
    methods
        function A = get.pipeArea(obj)
            A = pi / 4 * obj.pipeDiameter^2;
        end
    end

    % -----------------------------------------------------------------
    %  Core interface
    % -----------------------------------------------------------------
    methods
        function dP = computePressureDrop(obj, mdot, fluid, P, T)
            % COMPUTEPRESSUREDROP  Pressure loss through screen [Pa].

            rho = fluid.density(P, T);
            mu  = fluid.viscosity(T);
            A   = obj.pipeArea;
            V_approach = mdot / (rho * A);

            % Wire Reynolds number
            Re_wire = rho * abs(V_approach) * obj.wireDiameter / mu;

            % kScreen coefficient (Idelchik correlation)
            kScreen = Screen.kScreenCoeff(Re_wire);

            % Loss coefficient
            beta = obj.porosity;
            K = kScreen * (1 / beta^2 - 1);

            % Apply user correlation override if present
            if ~isempty(obj.userCorrelation) && isobject(obj.userCorrelation)
                K = obj.userCorrelation.evaluate(Re_wire);
            end

            dP = K * 0.5 * rho * V_approach^2;

            % Sign convention
            dP = dP * sign(mdot + eps);
        end

        function Q = computeHeatTransfer(obj, mdot, fluid, Tin)
            % COMPUTEHEATTRANSFER  Heat transfer through screen [W].
            %
            %   Screens typically have negligible heat transfer unless
            %   thermalProps are explicitly set.

            tp = obj.thermalProps;
            hasSA  = ~isnan(tp.surfaceArea);
            hasHTC = ~isnan(tp.heatTransferCoeff);
            hasTw  = ~isnan(tp.wallTemp);

            if hasSA && hasHTC && hasTw
                Q = tp.heatTransferCoeff * tp.surfaceArea * (tp.wallTemp - Tin);
            else
                Q = 0;
            end
        end

        function [a, b] = getLinearizedCoefficients(obj, mdot, fluid, P, T)
            % GETLINEARIZEDCOEFFICIENTS  Finite-difference linearisation.

            dP1   = obj.computePressureDrop(mdot, fluid, P, T);
            delta = max(1e-8, abs(mdot) * 1e-4);
            dP2   = obj.computePressureDrop(mdot + delta, fluid, P, T);
            a     = (dP2 - dP1) / delta;
            b     = dP1 - a * mdot;
        end
    end

    % -----------------------------------------------------------------
    %  Serialization
    % -----------------------------------------------------------------
    methods
        function s = toStruct(obj)
            s = toStruct@ComponentBase(obj);
            s.porosity     = obj.porosity;
            s.wireDiameter = obj.wireDiameter;
            s.meshCount    = obj.meshCount;
            s.thickness    = obj.thickness;
            s.pipeDiameter = obj.pipeDiameter;
        end

        function restoreFromStruct(obj, s)
            if isfield(s, 'porosity'),     obj.porosity     = s.porosity;     end
            if isfield(s, 'wireDiameter'), obj.wireDiameter = s.wireDiameter; end
            if isfield(s, 'meshCount'),    obj.meshCount    = s.meshCount;    end
            if isfield(s, 'thickness'),    obj.thickness    = s.thickness;    end
            if isfield(s, 'pipeDiameter'), obj.pipeDiameter = s.pipeDiameter; end
        end

        function desc = describe(obj)
            desc = sprintf('Screen: porosity=%.2f, wire=%.2f mm, pipe D=%.1f mm', ...
                obj.porosity, obj.wireDiameter*1000, obj.pipeDiameter*1000);
        end
    end

    % -----------------------------------------------------------------
    %  Static correlations
    % -----------------------------------------------------------------
    methods (Static)
        function kS = kScreenCoeff(Re_wire)
            % KSCREENCOEFF  Screen drag coefficient vs wire Reynolds number.
            %
            %   Based on Idelchik data for woven-wire screens.
            %   Re_wire > 1000:  kS ~ 1.0
            %   Re_wire ~ 400:   kS ~ 1.0
            %   Re_wire ~ 100:   kS ~ 1.3
            %   Re_wire ~ 40:    kS ~ 1.5
            %   Re_wire ~ 10:    kS ~ 2.1
            %   Re_wire < 1:     kS ~ 6.0 (creeping flow, proportional to 1/Re)

            Re_data = [0.1,   1,   5,   10,  20,   40,  100,  400, 1000, 5000];
            kS_data = [70.0, 7.0, 3.2, 2.1, 1.65, 1.5, 1.3, 1.0,  1.0,  1.0];

            if Re_wire <= 0
                kS = kS_data(1);
            elseif Re_wire >= Re_data(end)
                kS = 1.0;
            else
                kS = interp1(log10(Re_data), kS_data, log10(Re_wire), 'pchip');
            end
        end

        function obj = fromStruct(s)
            obj = ComponentBase.fromStruct(s);
        end
    end
end
