classdef WyeAsymmetric < ComponentBase
    % WYEASYMMETRIC  Asymmetric Y-junction component.
    %
    %   Models the pressure loss through an asymmetric Y-junction where
    %   each branch has an independent diameter and angle. Loss
    %   coefficients are computed independently for each branch using
    %   Idelchik correlations.
    %
    %   Port convention:
    %     Port 1 — main inlet  [0, 0.5]
    %     Port 2 — branch 1    [1, 0]
    %     Port 3 — branch 2    [1, 1]
    %
    %   Example:
    %       w = WyeAsymmetric();
    %       w.diameter_main    = 0.05;
    %       w.diameter_branch1 = 0.04;
    %       w.diameter_branch2 = 0.03;
    %       w.angle1           = 30;
    %       w.angle2           = 60;
    %       dP = w.computePressureDrop(0.5, fluid, 101325, 300);
    %
    %   References:
    %       Idelchik, I.E., "Handbook of Hydraulic Resistance", 3rd ed.
    %       Miller, D.S., "Internal Flow Systems", 2nd ed.
    %
    %   See also ComponentBase, WyeSymmetric, Tee.

    % -----------------------------------------------------------------
    %  Properties
    % -----------------------------------------------------------------
    properties
        diameter_main    (1,1) double = 0.05    % Main passage diameter [m]
        diameter_branch1 (1,1) double = 0.04    % Branch 1 diameter [m]
        diameter_branch2 (1,1) double = 0.03    % Branch 2 diameter [m]
        angle1           (1,1) double = 30      % Branch 1 angle [degrees]
        angle2           (1,1) double = 60      % Branch 2 angle [degrees]
        flowRatio1       (1,1) double = 0.5     % q_branch1 / q_total (solver-updated)
        flowConfig       (1,:) char   = 'diverging' % 'diverging' or 'converging'
    end

    properties (Dependent, SetAccess = private)
        area_main       % Main flow area [m^2]
        area_branch1    % Branch 1 flow area [m^2]
        area_branch2    % Branch 2 flow area [m^2]
        flowRatio2      % q_branch2 / q_total = 1 - flowRatio1
    end

    % -----------------------------------------------------------------
    %  Constructor
    % -----------------------------------------------------------------
    methods
        function obj = WyeAsymmetric()
            obj.type          = 'WyeAsymmetric';
            obj.category      = 'Junction';
            obj.numPorts      = 3;
            obj.portPositions = [0 0.5; 1 0; 1 1];
        end
    end

    % -----------------------------------------------------------------
    %  Dependent get methods
    % -----------------------------------------------------------------
    methods
        function A = get.area_main(obj)
            A = pi / 4 * obj.diameter_main^2;
        end
        function A = get.area_branch1(obj)
            A = pi / 4 * obj.diameter_branch1^2;
        end
        function A = get.area_branch2(obj)
            A = pi / 4 * obj.diameter_branch2^2;
        end
        function r = get.flowRatio2(obj)
            r = 1.0 - obj.flowRatio1;
        end
    end

    % -----------------------------------------------------------------
    %  Core interface
    % -----------------------------------------------------------------
    methods
        function dP = computePressureDrop(obj, mdot, fluid, P, T)
            % COMPUTEPRESSUREDROP  Pressure loss across the asymmetric Y [Pa].
            %
            %   Each branch has independent loss computed via Idelchik
            %   correlations. The returned dP is the maximum of the two
            %   branch losses (dominant path).

            rho = fluid.density(P, T);
            A_m = obj.area_main;

            V_main = abs(mdot) / (rho * A_m);

            % Clamp angles
            theta1 = max(15, min(90, obj.angle1));
            theta2 = max(15, min(90, obj.angle2));
            theta1_rad = theta1 * pi / 180;
            theta2_rad = theta2 * pi / 180;

            % Flow ratios
            qr1 = max(0, min(1, obj.flowRatio1));
            qr2 = 1 - qr1;

            % Area ratios relative to main
            AR1 = obj.area_branch1 / A_m;
            AR2 = obj.area_branch2 / A_m;

            if strcmp(obj.flowConfig, 'diverging')
                % --- Branch 1 (Idelchik diverging) ---
                Kd1 = 0.5 * (1 - cos(theta1_rad));
                K1 = 1.0 + Kd1;
                % Flow fraction effect
                K1 = K1 * (0.5 + 0.5 * qr1 / max(qr1, 0.01));
                % Area ratio contraction effect
                if AR1 < 1.0
                    K1 = K1 + 0.5 * (1 - AR1)^2 / max(AR1, 0.01)^2 * qr1^2;
                end
                % Velocity in branch 1: V_b1 = V_main * qr1 * (A_main/A_branch1)
                % But we reference all losses to main velocity

                % --- Branch 2 (Idelchik diverging) ---
                Kd2 = 0.5 * (1 - cos(theta2_rad));
                K2 = 1.0 + Kd2;
                K2 = K2 * (0.5 + 0.5 * qr2 / max(qr2, 0.01));
                if AR2 < 1.0
                    K2 = K2 + 0.5 * (1 - AR2)^2 / max(AR2, 0.01)^2 * qr2^2;
                end

                % Interaction penalty: opposing branches diverting flow
                % increases loss due to flow separation at the junction
                theta_sum = theta1 + theta2;
                K_interact = 0.1 * (theta_sum / 180);

            else
                % --- Converging flow ---
                % Branch 1
                Kc1 = 0.5 * (1 - cos(theta1_rad));
                K1 = 0.8 + Kc1;
                K1 = K1 * (0.5 + 0.5 * qr1 / max(qr1, 0.01));
                if AR1 > 1.0
                    K1 = K1 + 0.3 * (AR1 - 1)^2;
                end

                % Branch 2
                Kc2 = 0.5 * (1 - cos(theta2_rad));
                K2 = 0.8 + Kc2;
                K2 = K2 * (0.5 + 0.5 * qr2 / max(qr2, 0.01));
                if AR2 > 1.0
                    K2 = K2 + 0.3 * (AR2 - 1)^2;
                end

                % Interaction for converging: impinging streams
                theta_sum = theta1 + theta2;
                K_interact = 0.15 * (theta_sum / 180);
            end

            % Dominant path: use the maximum loss of the two branches
            K = max(K1, K2) + K_interact;

            % Apply user correlation override if present
            if ~isempty(obj.userCorrelation) && isobject(obj.userCorrelation)
                Re = obj.reynoldsNumber(mdot, obj.diameter_main, fluid.viscosity(T));
                K = obj.userCorrelation.evaluate(Re);
            end

            dP = K * 0.5 * rho * V_main^2;
            dP = dP * sign(mdot + eps);
        end

        function Q = computeHeatTransfer(obj, mdot, fluid, Tin)
            % COMPUTEHEATTRANSFER  Heat transfer through wye walls [W].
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

        function [K1, K2] = getBranchLossCoefficients(obj)
            % GETBRANCHLOSSCOEFFICIENTS  Return K factors for each branch.
            %
            %   Utility method for solvers needing individual branch losses.

            theta1_rad = max(15, min(90, obj.angle1)) * pi / 180;
            theta2_rad = max(15, min(90, obj.angle2)) * pi / 180;
            qr1 = max(0, min(1, obj.flowRatio1));
            qr2 = 1 - qr1;
            AR1 = obj.area_branch1 / obj.area_main;
            AR2 = obj.area_branch2 / obj.area_main;

            if strcmp(obj.flowConfig, 'diverging')
                Kd1 = 0.5 * (1 - cos(theta1_rad));
                K1 = 1.0 + Kd1;
                K1 = K1 * (0.5 + 0.5 * qr1 / max(qr1, 0.01));
                if AR1 < 1.0
                    K1 = K1 + 0.5 * (1 - AR1)^2 / max(AR1, 0.01)^2 * qr1^2;
                end
                Kd2 = 0.5 * (1 - cos(theta2_rad));
                K2 = 1.0 + Kd2;
                K2 = K2 * (0.5 + 0.5 * qr2 / max(qr2, 0.01));
                if AR2 < 1.0
                    K2 = K2 + 0.5 * (1 - AR2)^2 / max(AR2, 0.01)^2 * qr2^2;
                end
            else
                Kc1 = 0.5 * (1 - cos(theta1_rad));
                K1 = 0.8 + Kc1;
                K1 = K1 * (0.5 + 0.5 * qr1 / max(qr1, 0.01));
                if AR1 > 1.0
                    K1 = K1 + 0.3 * (AR1 - 1)^2;
                end
                Kc2 = 0.5 * (1 - cos(theta2_rad));
                K2 = 0.8 + Kc2;
                K2 = K2 * (0.5 + 0.5 * qr2 / max(qr2, 0.01));
                if AR2 > 1.0
                    K2 = K2 + 0.3 * (AR2 - 1)^2;
                end
            end
        end
    end

    % -----------------------------------------------------------------
    %  Serialization
    % -----------------------------------------------------------------
    methods
        function s = toStruct(obj)
            s = toStruct@ComponentBase(obj);
            s.diameter_main    = obj.diameter_main;
            s.diameter_branch1 = obj.diameter_branch1;
            s.diameter_branch2 = obj.diameter_branch2;
            s.angle1           = obj.angle1;
            s.angle2           = obj.angle2;
            s.flowRatio1       = obj.flowRatio1;
            s.flowConfig       = obj.flowConfig;
        end

        function restoreFromStruct(obj, s)
            if isfield(s, 'diameter_main'),    obj.diameter_main    = s.diameter_main;    end
            if isfield(s, 'diameter_branch1'), obj.diameter_branch1 = s.diameter_branch1; end
            if isfield(s, 'diameter_branch2'), obj.diameter_branch2 = s.diameter_branch2; end
            if isfield(s, 'angle1'),           obj.angle1           = s.angle1;           end
            if isfield(s, 'angle2'),           obj.angle2           = s.angle2;           end
            if isfield(s, 'flowRatio1'),       obj.flowRatio1       = s.flowRatio1;       end
            if isfield(s, 'flowConfig'),       obj.flowConfig       = s.flowConfig;       end
        end

        function desc = describe(obj)
            desc = sprintf('WyeAsymmetric: D_main=%.1f mm, B1=%.1f mm@%.0f deg, B2=%.1f mm@%.0f deg', ...
                obj.diameter_main * 1000, ...
                obj.diameter_branch1 * 1000, obj.angle1, ...
                obj.diameter_branch2 * 1000, obj.angle2);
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
