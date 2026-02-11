classdef Cross < ComponentBase
    % CROSS  4-port junction component.
    %
    %   Models the pressure loss through a 4-way (cross) junction. Loss
    %   coefficients depend on flow path: through-flow with crossing
    %   (K ~ 1.5) or 90-degree turning flow (K ~ 2.0).
    %
    %   Port convention:
    %     Port 1 — left   [0,   0.5]
    %     Port 2 — right  [1,   0.5]
    %     Port 3 — bottom [0.5, 0]
    %     Port 4 — top    [0.5, 1]
    %
    %   Example:
    %       c = Cross();
    %       c.diameter = 0.05;
    %       dP = c.computePressureDrop(0.5, fluid, 101325, 300);
    %
    %   References:
    %       Idelchik, I.E., "Handbook of Hydraulic Resistance", 3rd ed.
    %       Miller, D.S., "Internal Flow Systems", 2nd ed.
    %
    %   See also ComponentBase, Tee, WyeSymmetric.

    % -----------------------------------------------------------------
    %  Properties
    % -----------------------------------------------------------------
    properties
        diameter    (1,1) double = 0.05     % Internal diameter [m]
        cornerType  (1,:) char   = 'sharp'  % 'sharp' or 'rounded'
        flowPath    (1,:) char   = 'through' % 'through' or 'turning'
        flowSplitRatios (1,3) double = [0.333 0.333 0.334]
            % Fraction of inlet flow going to each of the 3 outlet ports
    end

    properties (Dependent, SetAccess = private)
        area    % Flow cross-section area [m^2]
    end

    % -----------------------------------------------------------------
    %  Constructor
    % -----------------------------------------------------------------
    methods
        function obj = Cross()
            obj.type          = 'Cross';
            obj.category      = 'Junction';
            obj.numPorts      = 4;
            obj.portPositions = [0 0.5; 1 0.5; 0.5 0; 0.5 1];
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
            % COMPUTEPRESSUREDROP  Pressure loss across the cross junction [Pa].
            %
            %   For through-flow with crossing streams:
            %     K_through = 1.5  (sharp corners)
            %   For 90-degree turning flow:
            %     K_turn = 2.0     (sharp corners)
            %   For flow splitting into multiple outlets, the loss is
            %   computed based on the dominant path.
            %
            %   Rounded corners reduce losses by approximately 25%.

            rho = fluid.density(P, T);
            A   = obj.area;
            V   = abs(mdot) / (rho * A);

            % Rounding correction
            if strcmp(obj.cornerType, 'rounded')
                C_round = 0.75;
            else
                C_round = 1.0;
            end

            % Flow split ratios for the 3 outlet branches
            q = obj.flowSplitRatios;
            q = q / sum(q);  % Normalize

            % Compute weighted K-factor based on flow distribution.
            % Through-flow (opposite port): K = 1.5
            % Turning flow (side ports):    K = 2.0
            % Mixing penalty when multiple outlets active: +0.3
            K_through = 1.5;
            K_turn    = 2.0;

            % Dominant path: the outlet with the largest flow fraction
            % Port mapping: q(1) = opposite (through), q(2) = side-1, q(3) = side-2
            K_paths = [K_through, K_turn, K_turn];

            % Weighted average K factor
            K = sum(q .* K_paths);

            % Additional mixing loss when flow is substantially split
            % (more than one outlet carries significant flow)
            numActive = sum(q > 0.1);
            if numActive >= 2
                % Interaction penalty from colliding streams (Idelchik)
                K = K + 0.3 * (numActive - 1);
            end

            K = K * C_round;

            % Apply user correlation override if present
            if ~isempty(obj.userCorrelation) && isobject(obj.userCorrelation)
                Re = obj.reynoldsNumber(mdot, obj.diameter, fluid.viscosity(T));
                K = obj.userCorrelation.evaluate(Re);
            end

            dP = K * 0.5 * rho * V^2;
            dP = dP * sign(mdot + eps);
        end

        function Q = computeHeatTransfer(obj, mdot, fluid, Tin)
            % COMPUTEHEATTRANSFER  Heat transfer through cross walls [W].
            Q = obj.computeHeatTransferBase(mdot, fluid, Tin);
        end

        function [a, b] = getLinearizedCoefficients(obj, mdot, fluid, P, T)
            % GETLINEARIZEDCOEFFICIENTS  Finite-difference linearisation.
            %   dP ~ a * mdot + b

            delta = max(1e-8, abs(mdot) * 1e-4);
            dP1 = obj.computePressureDrop(mdot, fluid, P, T);
            dP2 = obj.computePressureDrop(mdot + delta, fluid, P, T);
            a = (dP2 - dP1) / delta;
            b = dP1 - a * mdot;
        end
    end

    % -----------------------------------------------------------------
    %  Serialization
    % -----------------------------------------------------------------
    methods
        function s = toStruct(obj)
            s = toStruct@ComponentBase(obj);
            s.diameter        = obj.diameter;
            s.cornerType      = obj.cornerType;
            s.flowPath        = obj.flowPath;
            s.flowSplitRatios = obj.flowSplitRatios;
        end

        function restoreFromStruct(obj, s)
            if isfield(s, 'diameter'),        obj.diameter        = s.diameter;        end
            if isfield(s, 'cornerType'),      obj.cornerType      = s.cornerType;      end
            if isfield(s, 'flowPath'),        obj.flowPath        = s.flowPath;        end
            if isfield(s, 'flowSplitRatios'), obj.flowSplitRatios = s.flowSplitRatios; end
        end

        function desc = describe(obj)
            desc = sprintf('Cross: D=%.1f mm, %s corners', ...
                obj.diameter * 1000, obj.cornerType);
        end
    end

    % -----------------------------------------------------------------
    %  Static factory
    % -----------------------------------------------------------------
    methods (Static)
        function obj = fromStruct(s)
            obj = ComponentBase.fromStruct(s);
        end
    end
end
