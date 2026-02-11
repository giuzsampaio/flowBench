classdef PowerSupply < ComponentBase
    % POWERSUPPLY  Internal flow path with thermal resistance and heat generation.
    %
    %   Models a power supply unit as a duct with internal flow area,
    %   hydraulic diameter, and a known power dissipation that adds heat
    %   to the cooling flow.
    %
    %   dP is computed from duct friction plus entrance/exit losses.
    %   Q = powerDissipation (all dissipated power goes to the airflow).
    %
    %   References:
    %       ASHRAE Handbook - Fundamentals, Chapter 22.
    %       Ellison, G.N., "Thermal Computations for Electronics",
    %           CRC Press, 2011.
    %
    %   See also ComponentBase, CardPassage, HeatSink.

    % -----------------------------------------------------------------
    %  Properties
    % -----------------------------------------------------------------
    properties
        length             (1,1) double = 0.15    % Length in flow direction [m]
        width              (1,1) double = 0.10    % Width [m]
        height             (1,1) double = 0.06    % Height [m]
        internalFlowArea   (1,1) double = 2e-3    % Internal flow cross-section area [m^2]
        internalDh         (1,1) double = 0.020   % Internal hydraulic diameter [m]
        powerDissipation   (1,1) double = 50      % Power dissipated into flow [W]
        thermalResistancePS (1,1) double = 2.0    % Junction-to-air thermal resistance [K/W]
        roughness          (1,1) double = 5e-4    % Internal wall roughness [m]
    end

    % -----------------------------------------------------------------
    %  Constructor
    % -----------------------------------------------------------------
    methods
        function obj = PowerSupply()
            obj.type     = 'PowerSupply';
            obj.category = 'Resistive';
            obj.numPorts = 2;
            obj.portPositions = [0 0; 1 0];
        end
    end

    % -----------------------------------------------------------------
    %  Core interface
    % -----------------------------------------------------------------
    methods
        function dP = computePressureDrop(obj, mdot, fluid, P, T)
            % COMPUTEPRESSUREDROP  Pressure loss through internal passages [Pa].

            rho = fluid.density(P, T);
            mu  = fluid.viscosity(T);
            D_h = obj.internalDh;
            A   = obj.internalFlowArea;
            L   = obj.length;
            V   = mdot / (rho * A);
            Re  = rho * abs(V) * D_h / mu;
            eD  = obj.roughness / D_h;

            % Friction factor (Churchill 1977)
            f = obj.frictionFactor(Re, eD);

            % Friction pressure drop
            dP_friction = f * (L / D_h) * 0.5 * rho * V^2;

            % Entrance loss (flow enters PSU through perforated panel)
            K_entrance = 0.5;
            dP_entrance = K_entrance * 0.5 * rho * V^2;

            % Internal turning and obstruction losses
            % Power supplies have internal components creating blockage
            K_internal = 2.0;  % typical for dense internal geometry
            dP_internal = K_internal * 0.5 * rho * V^2;

            % Exit loss
            K_exit = 1.0;
            dP_exit = K_exit * 0.5 * rho * V^2;

            dP = dP_friction + dP_entrance + dP_internal + dP_exit;

            % Apply user correlation override if present
            if ~isempty(obj.userCorrelation) && isobject(obj.userCorrelation)
                dP = obj.userCorrelation.evaluate(abs(mdot));
            end

            % Sign convention
            dP = dP * sign(mdot + eps);
        end

        function Q = computeHeatTransfer(obj, mdot, fluid, Tin)
            % COMPUTEHEATTRANSFER  Heat added to the flow [W].
            %
            %   The power supply dissipates a fixed amount of power,
            %   all of which is transferred to the cooling airstream.

            tp = obj.thermalProps;
            hasSA  = ~isnan(tp.surfaceArea);
            hasHTC = ~isnan(tp.heatTransferCoeff);
            hasTw  = ~isnan(tp.wallTemp);

            if hasSA && hasHTC && hasTw
                Q = tp.heatTransferCoeff * tp.surfaceArea * (tp.wallTemp - Tin);
                return;
            end

            % All dissipated power goes to the airflow
            if abs(mdot) < 1e-12
                % No flow: no heat transfer to fluid (heat stays in PSU)
                Q = 0;
            else
                Q = obj.powerDissipation;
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
            s.length            = obj.length;
            s.width             = obj.width;
            s.height            = obj.height;
            s.internalFlowArea  = obj.internalFlowArea;
            s.internalDh        = obj.internalDh;
            s.powerDissipation  = obj.powerDissipation;
            s.thermalResistancePS = obj.thermalResistancePS;
            s.roughness         = obj.roughness;
        end

        function restoreFromStruct(obj, s)
            if isfield(s, 'length'),            obj.length            = s.length;            end
            if isfield(s, 'width'),             obj.width             = s.width;             end
            if isfield(s, 'height'),            obj.height            = s.height;            end
            if isfield(s, 'internalFlowArea'),  obj.internalFlowArea  = s.internalFlowArea;  end
            if isfield(s, 'internalDh'),        obj.internalDh        = s.internalDh;        end
            if isfield(s, 'powerDissipation'),  obj.powerDissipation  = s.powerDissipation;  end
            if isfield(s, 'thermalResistancePS'), obj.thermalResistancePS = s.thermalResistancePS; end
            if isfield(s, 'roughness'),         obj.roughness         = s.roughness;         end
        end

        function desc = describe(obj)
            desc = sprintf('PowerSupply: %.0fW, %.0fx%.0fx%.0f mm, Rth=%.1f K/W', ...
                obj.powerDissipation, obj.length*1000, obj.width*1000, ...
                obj.height*1000, obj.thermalResistancePS);
        end
    end

    methods (Static)
        function obj = fromStruct(s)
            obj = ComponentBase.fromStruct(s);
        end
    end
end
