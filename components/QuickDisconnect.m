classdef QuickDisconnect < ComponentBase
    % QUICKDISCONNECT  Flow isolation fitting with direction-dependent loss.
    %
    %   Models a quick-disconnect (QD) fitting used in liquid cooling
    %   systems.  QD fittings have different loss coefficients for
    %   forward and reverse flow due to internal check-valve geometry.
    %   When closed (isOpen = false), the fitting blocks all flow
    %   (infinite pressure drop).
    %
    %   dP = K * 0.5 * rho * V^2
    %   where K = K_forward  for mdot > 0
    %         K = K_reverse  for mdot < 0
    %
    %   References:
    %       Idelchik, I.E., "Handbook of Hydraulic Resistance", 3rd ed.,
    %           Section 9.
    %       Crane Technical Paper 410, "Flow of Fluids Through Valves,
    %           Fittings, and Pipe", 2009.
    %
    %   See also ComponentBase, Valve.

    % -----------------------------------------------------------------
    %  Properties
    % -----------------------------------------------------------------
    properties
        diameter   (1,1) double  = 0.0127    % QD bore diameter [m] (default 1/2 inch)
        K_forward  (1,1) double  = 2.0       % Loss coefficient, forward flow
        K_reverse  (1,1) double  = 5.0       % Loss coefficient, reverse flow
        isOpen     (1,1) logical = true       % true = connected, false = blocked
    end

    properties (Dependent, SetAccess = private)
        area       % Flow cross-section area [m^2]
    end

    % -----------------------------------------------------------------
    %  Constructor
    % -----------------------------------------------------------------
    methods
        function obj = QuickDisconnect()
            obj.type     = 'QuickDisconnect';
            obj.category = 'Resistive';
            obj.numPorts = 2;
            obj.portPositions = [0 0; 1 0];
        end
    end

    % -----------------------------------------------------------------
    %  Dependent get methods
    % -----------------------------------------------------------------
    methods
        function A = get.area(obj)
            A = pi / 4 * obj.diameter^2;
        end
    end

    % -----------------------------------------------------------------
    %  Core interface
    % -----------------------------------------------------------------
    methods
        function dP = computePressureDrop(obj, mdot, fluid, P, T)
            % COMPUTEPRESSUREDROP  Pressure loss through QD fitting [Pa].

            if ~obj.isOpen
                % Fitting is disconnected / closed: blocks all flow
                dP = Inf * sign(mdot + eps);
                return;
            end

            rho = fluid.density(P, T);
            A   = obj.area;
            V   = mdot / (rho * A);

            % Direction-dependent K factor
            if mdot >= 0
                K = obj.K_forward;
            else
                K = obj.K_reverse;
            end

            % Apply user correlation override if present
            if ~isempty(obj.userCorrelation) && isobject(obj.userCorrelation)
                Re = 4 * abs(mdot) / (pi * obj.diameter * fluid.viscosity(T));
                K = obj.userCorrelation.evaluate(Re);
            end

            dP = K * 0.5 * rho * V^2;

            % Sign convention
            dP = dP * sign(mdot + eps);
        end

        function Q = computeHeatTransfer(obj, mdot, fluid, Tin)
            % COMPUTEHEATTRANSFER  Heat transfer through QD fitting [W].
            %
            %   QD fittings are small and contribute negligible heat
            %   transfer unless thermalProps are explicitly set.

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

            if ~obj.isOpen
                a = Inf;
                b = 0;
                return;
            end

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
            s.diameter  = obj.diameter;
            s.K_forward = obj.K_forward;
            s.K_reverse = obj.K_reverse;
            s.isOpen    = obj.isOpen;
        end

        function restoreFromStruct(obj, s)
            if isfield(s, 'diameter'),  obj.diameter  = s.diameter;  end
            if isfield(s, 'K_forward'), obj.K_forward = s.K_forward; end
            if isfield(s, 'K_reverse'), obj.K_reverse = s.K_reverse; end
            if isfield(s, 'isOpen'),    obj.isOpen    = s.isOpen;    end
        end

        function desc = describe(obj)
            state = 'OPEN';
            if ~obj.isOpen
                state = 'CLOSED';
            end
            desc = sprintf('QuickDisconnect: D=%.1f mm, Kf=%.1f, Kr=%.1f [%s]', ...
                obj.diameter*1000, obj.K_forward, obj.K_reverse, state);
        end
    end

    methods (Static)
        function obj = fromStruct(s)
            obj = ComponentBase.fromStruct(s);
        end
    end
end
