classdef WyeSymmetric < ComponentBase
    % WYESYMMETRIC  Symmetric Y-junction component.
    %
    %   Models the pressure loss through a symmetric Y-junction where
    %   both branches have equal diameters and branch angles. Loss
    %   coefficients depend on the branch angle and flow configuration
    %   (diverging or converging).
    %
    %   Port convention:
    %     Port 1 — main inlet  [0, 0.5]
    %     Port 2 — branch 1    [1, 0]
    %     Port 3 — branch 2    [1, 1]
    %
    %   Correlation (Idelchik):
    %     K_branch = 1 + Kd, where Kd = 0.5 * (1 - cos(angle))
    %     for diverging flow. Smaller angles yield lower losses.
    %
    %   Example:
    %       w = WyeSymmetric();
    %       w.diameter_main   = 0.05;
    %       w.diameter_branch = 0.04;
    %       w.branchAngle     = 45;
    %       dP = w.computePressureDrop(0.5, fluid, 101325, 300);
    %
    %   References:
    %       Idelchik, I.E., "Handbook of Hydraulic Resistance", 3rd ed.
    %       Miller, D.S., "Internal Flow Systems", 2nd ed.
    %
    %   See also ComponentBase, Tee, WyeAsymmetric.

    % -----------------------------------------------------------------
    %  Properties
    % -----------------------------------------------------------------
    properties
        diameter_main   (1,1) double = 0.05     % Main passage diameter [m]
        diameter_branch (1,1) double = 0.04     % Branch diameter [m]
        branchAngle     (1,1) double = 45       % Branch half-angle [degrees] (15-90)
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
        function obj = WyeSymmetric()
            obj.type          = 'WyeSymmetric';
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
            % COMPUTEPRESSUREDROP  Pressure loss across the Y-junction [Pa].
            %
            %   Idelchik-based correlation:
            %     Diverging: K_branch = 1 + Kd, Kd = 0.5*(1 - cos(angle))
            %     Converging: K_branch incorporates momentum recovery
            %
            %   Area ratio and flow split effects are included.

            rho = fluid.density(P, T);
            A_m = obj.area_main;

            V_main = abs(mdot) / (rho * A_m);

            % Clamp angle to valid range [15, 90] degrees
            theta = max(15, min(90, obj.branchAngle));
            theta_rad = theta * pi / 180;

            % Branch flow ratio clamped to [0, 1]
            qr = max(0, min(1, obj.branchFlowRatio));

            % Area ratio correction
            AR = obj.areaRatio;

            if strcmp(obj.flowConfig, 'diverging')
                % --- Diverging (main flow splits into two branches) ---
                % Idelchik: angle-dependent loss
                Kd = 0.5 * (1 - cos(theta_rad));

                % Base branch loss coefficient
                K_branch = 1.0 + Kd;

                % Flow split effect: losses increase with asymmetric split
                % For symmetric wye with equal split (qr = 0.5), minimal penalty
                K_branch = K_branch * (1.0 + 0.3 * (2 * qr - 1)^2);

                % Area ratio effect: if branch is smaller than half of main,
                % additional contraction loss
                AR_eff = 2 * AR;  % effective area ratio (two branches vs one main)
                if AR_eff < 1.0
                    K_branch = K_branch + 0.5 * (1 - AR_eff)^2;
                end

                K = K_branch;
            else
                % --- Converging (two branch flows merge into main) ---
                % Momentum interaction loss
                Kc = 0.5 * (1 - cos(theta_rad));

                % Base converging loss
                K_branch = 0.8 + Kc;

                % Flow split effect on merging
                K_branch = K_branch * (1.0 + 0.2 * (2 * qr - 1)^2);

                % Area ratio effect
                AR_eff = 2 * AR;
                if AR_eff > 1.0
                    % Expansion loss into main
                    K_branch = K_branch + 0.3 * (AR_eff - 1)^2;
                end

                K = K_branch;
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
            s.branchFlowRatio = obj.branchFlowRatio;
            s.flowConfig      = obj.flowConfig;
        end

        function restoreFromStruct(obj, s)
            if isfield(s, 'diameter_main'),   obj.diameter_main   = s.diameter_main;   end
            if isfield(s, 'diameter_branch'), obj.diameter_branch = s.diameter_branch; end
            if isfield(s, 'branchAngle'),     obj.branchAngle     = s.branchAngle;     end
            if isfield(s, 'branchFlowRatio'), obj.branchFlowRatio = s.branchFlowRatio; end
            if isfield(s, 'flowConfig'),      obj.flowConfig      = s.flowConfig;      end
        end

        function desc = describe(obj)
            desc = sprintf('WyeSymmetric: D_main=%.1f mm, D_branch=%.1f mm, angle=%.0f deg, %s', ...
                obj.diameter_main * 1000, obj.diameter_branch * 1000, ...
                obj.branchAngle, obj.flowConfig);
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
