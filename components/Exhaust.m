classdef Exhaust < ComponentBase
    % EXHAUST  Pipe exit / exhaust loss element.
    %
    %   Models the irrecoverable pressure loss at the exit of a pipe or
    %   duct discharging into a large reservoir (atmosphere or plenum).
    %   The entire velocity head is lost regardless of exit geometry
    %   (K = 1.0 for both straight and bell-mouthed exits), because the
    %   kinetic energy of the jet cannot be recovered by the pipe system.
    %
    %   A bell-mouthed exit reduces turbulent mixing losses downstream
    %   of the exit plane (lower noise, less erosion) but does not
    %   reduce the system pressure drop.
    %
    %   Example:
    %       ex = Exhaust();
    %       ex.diameter    = 0.05;
    %       ex.exhaustType = 'straight';
    %       dP = ex.computePressureDrop(0.5, fluid, 101325, 300);
    %
    %   References:
    %       Idelchik, I.E., "Handbook of Hydraulic Resistance", 3rd ed.,
    %         Section XI (Discharge from pipes).
    %       Miller, D.S., "Internal Flow Systems", 2nd ed.
    %
    %   See also ComponentBase, Inlet.

    % -----------------------------------------------------------------
    %  Properties
    % -----------------------------------------------------------------
    properties
        exhaustType (1,:) char   = 'straight'   % 'straight' or 'bellmouth'
        diameter    (1,1) double = 0.05          % Pipe internal diameter [m]
    end

    properties (Dependent, SetAccess = private)
        area    % Pipe cross-section area [m^2]
    end

    % -----------------------------------------------------------------
    %  Constructor
    % -----------------------------------------------------------------
    methods
        function obj = Exhaust()
            obj.type     = 'Exhaust';
            obj.category = 'Resistive';
            obj.numPorts = 2;
            obj.portPositions = [0 0; 1 0];
        end
    end

    % -----------------------------------------------------------------
    %  Dependent get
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
            % COMPUTEPRESSUREDROP  Exit loss [Pa].
            %
            %   dP = K * 0.5 * rho * V^2
            %
            %   K = 1.0 for all exit geometries (full velocity-head loss).

            rho = fluid.density(P, T);
            A   = obj.area;
            V   = abs(mdot) / (rho * A);

            K = obj.exitLossK();

            % Apply user correlation override
            if ~isempty(obj.userCorrelation) && isobject(obj.userCorrelation)
                mu = fluid.viscosity(T);
                Re = obj.reynoldsNumber(mdot, obj.diameter, mu);
                K  = obj.userCorrelation.evaluate(Re);
            end

            dP = K * 0.5 * rho * V^2;
            dP = dP * sign(mdot + eps);
        end

        function Q = computeHeatTransfer(obj, mdot, fluid, Tin)
            Q = obj.computeHeatTransferBase(mdot, fluid, Tin);
        end

        function [a, b] = getLinearizedCoefficients(obj, mdot, fluid, P, T)
            rho = fluid.density(P, T);
            A   = obj.area;

            K = obj.exitLossK();
            if ~isempty(obj.userCorrelation) && isobject(obj.userCorrelation)
                mu = fluid.viscosity(T);
                Re = obj.reynoldsNumber(mdot, obj.diameter, mu);
                K  = obj.userCorrelation.evaluate(Re);
            end

            coeff = K / (2 * rho * A^2);
            dP0 = coeff * mdot * abs(mdot);
            a   = 2 * coeff * abs(mdot);
            b   = dP0 - a * mdot;
        end
    end

    % -----------------------------------------------------------------
    %  Loss-coefficient calculation
    % -----------------------------------------------------------------
    methods
        function K = exitLossK(obj)
            % EXITLOSSK  Exit loss coefficient.
            %
            %   For any pipe exit discharging into a large volume the
            %   kinetic energy of the stream is entirely dissipated.
            %   Idelchik Section XI gives K = 1.0 for:
            %     - Sharp-edged (straight-cut) exit
            %     - Rounded (bell-mouth) exit
            %     - Conical diffuser exit (still K=1 referenced to exit V)
            %
            %   The bell-mouth shape reduces the vena-contracta effect
            %   and turbulent mixing downstream, but the velocity head
            %   referenced to the pipe area is still fully lost.

            switch lower(obj.exhaustType)
                case 'straight'
                    K = 1.0;
                case 'bellmouth'
                    K = 1.0;
                otherwise
                    K = 1.0;
            end
        end
    end

    % -----------------------------------------------------------------
    %  Serialization
    % -----------------------------------------------------------------
    methods
        function s = toStruct(obj)
            s = toStruct@ComponentBase(obj);
            s.exhaustType = obj.exhaustType;
            s.diameter    = obj.diameter;
        end

        function restoreFromStruct(obj, s)
            if isfield(s, 'exhaustType'), obj.exhaustType = s.exhaustType; end
            if isfield(s, 'diameter'),    obj.diameter    = s.diameter;    end
        end

        function desc = describe(obj)
            desc = sprintf('Exhaust: %s, D=%.1f mm', ...
                obj.exhaustType, obj.diameter*1e3);
        end
    end

    % -----------------------------------------------------------------
    %  Static
    % -----------------------------------------------------------------
    methods (Static)
        function obj = fromStruct(s)
            obj = ComponentBase.fromStruct(s);
        end
    end
end
