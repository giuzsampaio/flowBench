classdef Tee < ComponentBase
    % TEE  3-port junction (90-degree tee) component.
    %
    %   Models the pressure loss through a tee junction using loss
    %   coefficients from Miller and Idelchik that depend on flow
    %   configuration (diverging vs converging) and the branch flow
    %   split ratio.
    %
    %   Port convention:
    %     Port 1 — main inlet     [0, 0]
    %     Port 2 — main outlet    [1, 0]
    %     Port 3 — branch         [0.5, 0.5]
    %
    %   Example:
    %       t = Tee();
    %       t.diameter_main   = 0.05;
    %       t.diameter_branch = 0.03;
    %       dP = t.computePressureDrop(0.5, fluid, 101325, 300);
    %
    %   References:
    %       Idelchik, I.E., "Handbook of Hydraulic Resistance", 3rd ed.
    %       Miller, D.S., "Internal Flow Systems", 2nd ed.
    %
    %   See also ComponentBase, Cross, WyeSymmetric.

    % -----------------------------------------------------------------
    %  Properties
    % -----------------------------------------------------------------
    properties
        diameter_main   (1,1) double = 0.05     % Main passage diameter [m]
        diameter_branch (1,1) double = 0.03     % Branch diameter [m]
        branchAngle     (1,1) double = 90       % Branch angle [degrees]
        cornerType      (1,:) char   = 'sharp'  % 'sharp' or 'rounded'
        radius          (1,1) double = 0.0      % Rounding radius [m] (for rounded)
        branchFlowRatio (1,1) double = 0.5      % q_branch / q_total (updated by solver)
        flowConfig      (1,:) char   = 'diverging' % 'diverging' or 'converging'
    end

    properties (Dependent, SetAccess = private)
        area_main       % Main flow area [m^2]
        area_branch     % Branch flow area [m^2]
        areaRatio       % A_branch / A_main
    end

    % -----------------------------------------------------------------
    %  Constructor
    % -----------------------------------------------------------------
    methods
        function obj = Tee()
            obj.type          = 'Tee';
            obj.category      = 'Junction';
            obj.numPorts      = 3;
            obj.portPositions = [0 0; 1 0; 0.5 0.5];
        end
    end

    % -----------------------------------------------------------------
    %  Dependent get methods
    % -----------------------------------------------------------------
    methods
        function A = get.area_main(obj)
            A = pi / 4 * obj.diameter_main^2;
        end
        function A = get.area_branch(obj)
            A = pi / 4 * obj.diameter_branch^2;
        end
        function r = get.areaRatio(obj)
            r = obj.area_branch / obj.area_main;
        end
    end

    % -----------------------------------------------------------------
    %  Core interface
    % -----------------------------------------------------------------
    methods
        function dP = computePressureDrop(obj, mdot, fluid, P, T)
            % COMPUTEPRESSUREDROP  Pressure loss across the tee [Pa].
            %
            %   Returns the dominant pressure-drop path based on the
            %   current flow configuration and branch flow ratio.
            %
            %   For diverging flow (splitting):
            %     K_branch = 1.0 + 0.3*(q_b/q_t)^2 (sharp 90-deg tee)
            %     K_run    = 0.4*(q_b/q_t)^2
            %   For converging flow (merging):
            %     K_branch = 1.0
            %     K_run    = 0.4*(1 - q_b/q_t)^2
            %
            %   Angle and rounding corrections are applied.

            rho = fluid.density(P, T);
            A_m = obj.area_main;

            V_main = abs(mdot) / (rho * A_m);

            % Branch flow ratio clamped to [0, 1]
            qr = max(0, min(1, obj.branchFlowRatio));

            % Area ratio effect on branch loss (Idelchik correction)
            AR = obj.areaRatio;

            % Angle correction factor (deviations from 90 deg)
            % At 90 deg, C_angle = 1.0. For other angles, scale per Idelchik.
            theta = obj.branchAngle;
            C_angle = 1.0 - 0.8 * (1 - sind(theta));

            % Rounding correction factor
            if strcmp(obj.cornerType, 'rounded') && obj.radius > 0
                % Rounded corners reduce loss by up to 30%
                rD = obj.radius / obj.diameter_main;
                C_round = max(0.5, 1.0 - 0.6 * rD);
            else
                C_round = 1.0;
            end

            if strcmp(obj.flowConfig, 'diverging')
                % --- Diverging (flow splits from main into branch) ---
                % Branch loss coefficient (Miller / Idelchik for sharp 90-deg tee)
                K_branch = (1.0 + 0.3 * qr^2) * C_angle * C_round;

                % Area ratio correction: if branch is smaller, velocity is
                % higher and additional loss from contraction into branch
                if AR < 1.0
                    K_branch = K_branch + 0.5 * (1 - AR)^2 / AR^2 * qr^2;
                end

                % Run (straight-through) loss coefficient
                K_run = 0.4 * qr^2 * C_round;

                % Return the larger of the two paths (dominant loss)
                K = max(K_branch, K_run);
            else
                % --- Converging (flows merge into main) ---
                % Branch loss coefficient
                K_branch = 1.0 * C_angle * C_round;

                % Area ratio correction for converging
                if AR < 1.0
                    K_branch = K_branch + 0.3 * (1 - AR);
                end

                % Run (straight-through) loss coefficient
                K_run = 0.4 * (1 - qr)^2 * C_round;

                K = max(K_branch, K_run);
            end

            % Apply user correlation override if present
            if ~isempty(obj.userCorrelation) && isobject(obj.userCorrelation)
                Re = obj.reynoldsNumber(mdot, obj.diameter_main, fluid.viscosity(T));
                K = obj.userCorrelation.evaluate(Re);
            end

            dP = K * 0.5 * rho * V_main^2;
            dP = dP * sign(mdot + eps);
        end

        function Q = computeHeatTransfer(obj, mdot, fluid, Tin)
            % COMPUTEHEATTRANSFER  Heat transfer through tee walls [W].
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

        function [K_branch, K_run] = getLossCoefficients(obj)
            % GETLOSSCOEFFICIENTS  Return current K factors for branch and run.
            %
            %   Utility method for solvers that need individual path losses.

            qr = max(0, min(1, obj.branchFlowRatio));
            theta = obj.branchAngle;
            C_angle = 1.0 - 0.8 * (1 - sind(theta));

            if strcmp(obj.cornerType, 'rounded') && obj.radius > 0
                rD = obj.radius / obj.diameter_main;
                C_round = max(0.5, 1.0 - 0.6 * rD);
            else
                C_round = 1.0;
            end

            AR = obj.areaRatio;

            if strcmp(obj.flowConfig, 'diverging')
                K_branch = (1.0 + 0.3 * qr^2) * C_angle * C_round;
                if AR < 1.0
                    K_branch = K_branch + 0.5 * (1 - AR)^2 / AR^2 * qr^2;
                end
                K_run = 0.4 * qr^2 * C_round;
            else
                K_branch = 1.0 * C_angle * C_round;
                if AR < 1.0
                    K_branch = K_branch + 0.3 * (1 - AR);
                end
                K_run = 0.4 * (1 - qr)^2 * C_round;
            end
        end
    end

    % -----------------------------------------------------------------
    %  Serialization
    % -----------------------------------------------------------------
    methods
        function s = toStruct(obj)
            s = toStruct@ComponentBase(obj);
            s.diameter_main   = obj.diameter_main;
            s.diameter_branch = obj.diameter_branch;
            s.branchAngle     = obj.branchAngle;
            s.cornerType      = obj.cornerType;
            s.radius          = obj.radius;
            s.branchFlowRatio = obj.branchFlowRatio;
            s.flowConfig      = obj.flowConfig;
        end

        function restoreFromStruct(obj, s)
            if isfield(s, 'diameter_main'),   obj.diameter_main   = s.diameter_main;   end
            if isfield(s, 'diameter_branch'), obj.diameter_branch = s.diameter_branch; end
            if isfield(s, 'branchAngle'),     obj.branchAngle     = s.branchAngle;     end
            if isfield(s, 'cornerType'),      obj.cornerType      = s.cornerType;      end
            if isfield(s, 'radius'),          obj.radius          = s.radius;          end
            if isfield(s, 'branchFlowRatio'), obj.branchFlowRatio = s.branchFlowRatio; end
            if isfield(s, 'flowConfig'),      obj.flowConfig      = s.flowConfig;      end
        end

        function desc = describe(obj)
            desc = sprintf('Tee: D_main=%.1f mm, D_branch=%.1f mm, %s, %s', ...
                obj.diameter_main * 1000, obj.diameter_branch * 1000, ...
                obj.cornerType, obj.flowConfig);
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
