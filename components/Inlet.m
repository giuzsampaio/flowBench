classdef Inlet < ComponentBase
    % INLET  Pipe entrance / inlet loss element.
    %
    %   Models the irrecoverable pressure loss at the entrance to a pipe
    %   or duct from a large reservoir (plenum).  The loss coefficient K
    %   depends on the inlet geometry (straight / bell-mouthed) and the
    %   mounting configuration (freestanding / wall-mounted).
    %
    %   Example:
    %       in = Inlet();
    %       in.diameter  = 0.05;
    %       in.inletType = 'bellmouth';
    %       in.bellmouthRadius = 0.02;
    %       dP = in.computePressureDrop(0.5, fluid, 101325, 300);
    %
    %   K-factor data from:
    %       Idelchik, I.E., "Handbook of Hydraulic Resistance", 3rd ed.,
    %         Tables 3-1 through 3-4.
    %       Miller, D.S., "Internal Flow Systems", 2nd ed., Chapter 10.
    %
    %   See also ComponentBase, Exhaust.

    % -----------------------------------------------------------------
    %  Properties
    % -----------------------------------------------------------------
    properties
        inletType       (1,:) char   = 'straight'     % 'straight' or 'bellmouth'
        mounting        (1,:) char   = 'wallmounted'   % 'freestanding' or 'wallmounted'
        diameter        (1,1) double = 0.05            % Pipe internal diameter [m]
        bellmouthRadius (1,1) double = 0.0             % Radius of bell-mouth lip [m]
    end

    properties (Dependent, SetAccess = private)
        area    % Pipe cross-section area [m^2]
    end

    % -----------------------------------------------------------------
    %  Constructor
    % -----------------------------------------------------------------
    methods
        function obj = Inlet()
            obj.type     = 'Inlet';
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
            % COMPUTEPRESSUREDROP  Inlet entrance loss [Pa].
            %
            %   dP = K * 0.5 * rho * V^2
            %   where V is the mean velocity in the pipe.

            rho = fluid.density(P, T);
            A   = obj.area;
            V   = abs(mdot) / (rho * A);

            K = obj.entranceLossK();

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

            K = obj.entranceLossK();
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
        function K = entranceLossK(obj)
            % ENTRANCELOSSK  Compute entrance loss coefficient.
            %
            %   Straight (sharp-edged) entries:
            %     Wall-mounted (flush):        K = 0.50  (Idelchik 3-1)
            %     Freestanding (projecting):   K = 0.50  (conservative;
            %       re-entrant / Borda inlet would be ~1.0, but a
            %       "straight freestanding" is modelled as flush-cut end)
            %
            %   Bell-mouth entries depend on r/D ratio:
            %     r/D >= 0.15 : K ~ 0.03 - 0.04  (well-rounded)
            %     r/D  = 0.10 : K ~ 0.09
            %     r/D  = 0.06 : K ~ 0.15
            %     r/D  = 0.02 : K ~ 0.28
            %     r/D  = 0    : K ~ 0.50  (sharp edge)
            %
            %   Data source: Idelchik Table 3-4 (flush wall entries with
            %   rounded edges).

            switch lower(obj.inletType)
                case 'straight'
                    switch lower(obj.mounting)
                        case 'wallmounted'
                            K = 0.50;
                        case 'freestanding'
                            % Projecting pipe (Borda-type re-entrant)
                            % For a pipe projecting into a tank: K ~ 0.8-1.0
                            % For flush-cut freestanding end: K ~ 0.5
                            K = 0.50;
                        otherwise
                            K = 0.50;
                    end

                case 'bellmouth'
                    % r/D-dependent K from Idelchik Table 3-4
                    rD = obj.bellmouthRadius / max(obj.diameter, 1e-12);

                    % Tabulated data (Idelchik, wall-mounted, bell-mouth)
                    rD_table = [0.00, 0.01, 0.02, 0.03, 0.04, 0.06, ...
                                0.08, 0.10, 0.12, 0.15, 0.20, 0.50];
                    K_table  = [0.50, 0.43, 0.36, 0.31, 0.26, 0.20, ...
                                0.15, 0.12, 0.09, 0.06, 0.03, 0.03];

                    K_base = interp1(rD_table, K_table, ...
                        min(rD, rD_table(end)), 'pchip');

                    switch lower(obj.mounting)
                        case 'wallmounted'
                            K = K_base;
                        case 'freestanding'
                            % Freestanding bellmouth: slightly higher loss
                            % because flow can approach from all directions
                            % including the back side.  Add ~0.01-0.02.
                            K = K_base + 0.01;
                        otherwise
                            K = K_base;
                    end

                otherwise
                    K = 0.50;
            end

            K = max(K, 0);
        end
    end

    % -----------------------------------------------------------------
    %  Serialization
    % -----------------------------------------------------------------
    methods
        function s = toStruct(obj)
            s = toStruct@ComponentBase(obj);
            s.inletType       = obj.inletType;
            s.mounting        = obj.mounting;
            s.diameter        = obj.diameter;
            s.bellmouthRadius = obj.bellmouthRadius;
        end

        function restoreFromStruct(obj, s)
            if isfield(s, 'inletType'),       obj.inletType       = s.inletType;       end
            if isfield(s, 'mounting'),        obj.mounting        = s.mounting;        end
            if isfield(s, 'diameter'),        obj.diameter        = s.diameter;        end
            if isfield(s, 'bellmouthRadius'), obj.bellmouthRadius = s.bellmouthRadius; end
        end

        function desc = describe(obj)
            if strcmpi(obj.inletType, 'bellmouth')
                extra = sprintf(', r/D=%.3f', obj.bellmouthRadius / max(obj.diameter, 1e-12));
            else
                extra = '';
            end
            desc = sprintf('Inlet: %s %s, D=%.1f mm%s', ...
                obj.inletType, obj.mounting, obj.diameter*1e3, extra);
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
