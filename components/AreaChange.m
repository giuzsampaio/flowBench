classdef AreaChange < ComponentBase
    % AREACHANGE  Abrupt, gradual, or rounded area change (expansion / contraction).
    %
    %   Models the pressure loss through a sudden or gradual change in
    %   cross-sectional area using well-established correlations:
    %
    %     * Abrupt expansion  : Borda-Carnot  K = (1 - A1/A2)^2
    %     * Abrupt contraction: Idelchik      K = 0.5*(1 - A2/A1)
    %     * Gradual expansion : Idelchik diffuser efficiency model
    %     * Gradual contraction: half-angle-dependent K
    %     * Rounded           : reduced K factors with empirical correction
    %
    %   Convention: port 1 is upstream (smaller area for expansion,
    %   larger area for contraction).  isExpansion is computed
    %   automatically from the diameters.
    %
    %   Example:
    %       ac = AreaChange();
    %       ac.diameter1 = 0.05;
    %       ac.diameter2 = 0.10;
    %       ac.changeType = 'abrupt';
    %       dP = ac.computePressureDrop(0.5, fluid, 101325, 300);
    %
    %   References:
    %       Idelchik, I.E., "Handbook of Hydraulic Resistance", 3rd ed.
    %       Miller, D.S., "Internal Flow Systems", 2nd ed.
    %
    %   See also ComponentBase, Bend, Orifice.

    % -----------------------------------------------------------------
    %  Properties
    % -----------------------------------------------------------------
    properties
        diameter1   (1,1) double = 0.05     % Upstream diameter [m]
        diameter2   (1,1) double = 0.10     % Downstream diameter [m]
        changeType  (1,:) char   = 'abrupt' % 'abrupt', 'gradual', 'rounded'
        halfAngle   (1,1) double = 7        % Half-angle for gradual type [degrees]
    end

    properties (Dependent, SetAccess = private)
        area1           % Upstream area [m^2]
        area2           % Downstream area [m^2]
        areaRatio       % A2 / A1
        isExpansion     % true if A2 > A1
    end

    % -----------------------------------------------------------------
    %  Constructor
    % -----------------------------------------------------------------
    methods
        function obj = AreaChange()
            obj.type     = 'AreaChange';
            obj.category = 'Resistive';
            obj.numPorts = 2;
            obj.portPositions = [0 0; 1 0];
        end
    end

    % -----------------------------------------------------------------
    %  Dependent get methods
    % -----------------------------------------------------------------
    methods
        function A = get.area1(obj)
            A = pi / 4 * obj.diameter1^2;
        end

        function A = get.area2(obj)
            A = pi / 4 * obj.diameter2^2;
        end

        function r = get.areaRatio(obj)
            r = obj.area2 / obj.area1;
        end

        function tf = get.isExpansion(obj)
            tf = obj.area2 > obj.area1;
        end
    end

    % -----------------------------------------------------------------
    %  Core interface
    % -----------------------------------------------------------------
    methods
        function dP = computePressureDrop(obj, mdot, fluid, P, T)
            % COMPUTEPRESSUREDROP  Pressure loss through the area change [Pa].
            %
            %   dP = ac.computePressureDrop(mdot, fluid, P, T)

            rho = fluid.density(P, T);
            mu  = fluid.viscosity(T);
            A1  = obj.area1;
            A2  = obj.area2;

            % Reference velocity: based on upstream (smaller-area) section
            if obj.isExpansion
                A_small = A1;
                A_large = A2;
            else
                A_small = A2;
                A_large = A1;
            end
            V_small = abs(mdot) / (rho * A_small);

            % Reynolds number based on smaller diameter
            D_small = sqrt(4 * A_small / pi);
            Re = rho * V_small * D_small / mu;

            % Compute K factor based on type and direction
            K = AreaChange.computeKFactor(obj.isExpansion, obj.changeType, ...
                    A_small, A_large, obj.halfAngle, Re);

            % Apply user correlation override
            if ~isempty(obj.userCorrelation) && isobject(obj.userCorrelation)
                K = obj.userCorrelation.evaluate(Re);
            end

            % dP referenced to the smaller-area (higher-velocity) section
            dP = K * 0.5 * rho * V_small^2;
            dP = dP * sign(mdot + eps);
        end

        function Q = computeHeatTransfer(obj, mdot, fluid, Tin)
            Q = obj.computeHeatTransferBase(mdot, fluid, Tin);
        end

        function [a, b] = getLinearizedCoefficients(obj, mdot, fluid, P, T)
            % GETLINEARIZEDCOEFFICIENTS  Analytical linearisation.
            %
            %   dP = K / (2*rho*A_small^2) * mdot^2   => quadratic in mdot.
            %   d(dP)/d(mdot) = K / (rho*A_small^2) * |mdot|

            rho = fluid.density(P, T);
            mu  = fluid.viscosity(T);

            if obj.isExpansion
                A_small = obj.area1;
                A_large = obj.area2;
            else
                A_small = obj.area2;
                A_large = obj.area1;
            end
            D_small = sqrt(4 * A_small / pi);
            V_small = abs(mdot) / (rho * A_small);
            Re = rho * V_small * D_small / mu;

            K = AreaChange.computeKFactor(obj.isExpansion, obj.changeType, ...
                    A_small, A_large, obj.halfAngle, Re);

            if ~isempty(obj.userCorrelation) && isobject(obj.userCorrelation)
                K = obj.userCorrelation.evaluate(Re);
            end

            coeff = K / (2 * rho * A_small^2);
            dP0 = coeff * mdot * abs(mdot);
            a   = 2 * coeff * abs(mdot);
            b   = dP0 - a * mdot;
        end
    end

    % -----------------------------------------------------------------
    %  Serialization
    % -----------------------------------------------------------------
    methods
        function s = toStruct(obj)
            s = toStruct@ComponentBase(obj);
            s.diameter1  = obj.diameter1;
            s.diameter2  = obj.diameter2;
            s.changeType = obj.changeType;
            s.halfAngle  = obj.halfAngle;
        end

        function restoreFromStruct(obj, s)
            if isfield(s, 'diameter1'),  obj.diameter1  = s.diameter1;  end
            if isfield(s, 'diameter2'),  obj.diameter2  = s.diameter2;  end
            if isfield(s, 'changeType'), obj.changeType = s.changeType; end
            if isfield(s, 'halfAngle'),  obj.halfAngle  = s.halfAngle;  end
        end

        function desc = describe(obj)
            if obj.isExpansion
                dir = 'expansion';
            else
                dir = 'contraction';
            end
            desc = sprintf('AreaChange: %s %s, D1=%.1f mm -> D2=%.1f mm (AR=%.2f)', ...
                obj.changeType, dir, obj.diameter1*1e3, obj.diameter2*1e3, obj.areaRatio);
        end
    end

    % -----------------------------------------------------------------
    %  Static correlations
    % -----------------------------------------------------------------
    methods (Static)
        function K = computeKFactor(isExp, changeType, A_small, A_large, halfAngle, Re)
            % COMPUTEKFACTOR  Loss coefficient for area changes.
            %
            %   All K factors are referenced to the dynamic pressure at the
            %   smaller (higher-velocity) cross-section.

            sigma = A_small / A_large;   % always < 1

            switch lower(changeType)
                case 'abrupt'
                    if isExp
                        % --- Borda-Carnot expansion ---
                        %   K = (1 - A_small/A_large)^2 = (1 - sigma)^2
                        K = (1 - sigma)^2;

                        % Laminar correction (Idelchik): for Re < 10
                        if Re < 10 && Re > 0
                            K = K * (30 / Re);
                        elseif Re >= 10 && Re < 3500
                            % Transitional correction
                            K = K * max(1, 3.3 / (Re/1000));
                        end
                    else
                        % --- Abrupt contraction (Idelchik) ---
                        %   K = 0.5 * (1 - sigma)
                        %   (referenced to downstream / smaller area velocity)
                        K = 0.5 * (1 - sigma);

                        % Refinement (Idelchik Table 3-4):
                        %   K = 0.5 * (1 - sigma)^0.75  for sigma > 0.2
                        if sigma > 0.2
                            K = 0.5 * (1 - sigma)^0.75;
                        end

                        % Laminar correction
                        if Re > 0 && Re < 10
                            K = K + 30 / Re;
                        end
                    end

                case 'gradual'
                    alpha = halfAngle;  % half-angle in degrees
                    if isExp
                        % --- Gradual expansion / diffuser (Idelchik) ---
                        %   K = K_diffuser + K_friction
                        %   K_diffuser = eta * (1 - sigma)^2
                        %   where eta depends on half-angle:
                        %     eta ≈ 2.6 * sin(alpha)  for alpha <= 22 deg
                        %     eta ≈ 1.0               for alpha > 22 deg (separation)
                        %
                        %   Idelchik diffuser chart (half-angle vs. efficiency):
                        %     alpha <= 4 deg  :  eta = 0.14 (nearly ideal)
                        %     alpha  = 7 deg  :  eta = 0.26
                        %     alpha  = 10 deg :  eta = 0.37
                        %     alpha  = 15 deg :  eta = 0.55
                        %     alpha  = 20 deg :  eta = 0.80
                        %     alpha >= 40 deg :  eta = 1.0 (approaching sudden)

                        if alpha <= 22
                            eta = 2.6 * sind(alpha);
                        else
                            eta = 1.0;
                        end

                        K_expansion = eta * (1 - sigma)^2;

                        % Friction component along the diffuser length
                        %   L_diffuser = (D_large - D_small) / (2 * tan(alpha))
                        D_small = sqrt(4 * A_small / pi);
                        D_large = sqrt(4 * A_large / pi);
                        alpha_rad = alpha * pi / 180;
                        if alpha_rad > 0
                            L_diff = (D_large - D_small) / (2 * tan(alpha_rad));
                        else
                            L_diff = 0;
                        end

                        % Average friction factor (turbulent approximation)
                        D_avg = (D_small + D_large) / 2;
                        f = 0.02;   % representative value for smooth pipe
                        if Re > 0
                            eD = 0;
                            if Re <= 2300
                                f = 64 / max(Re, 1);
                            else
                                A_ch = (-2.457 * log((7/Re)^0.9 + 0.27 * eD))^16;
                                B_ch = (37530 / Re)^16;
                                f = 8 * ((8/Re)^12 + 1/(A_ch + B_ch)^1.5)^(1/12);
                            end
                        end
                        K_friction = f * L_diff / D_avg * sigma^2;

                        K = K_expansion + K_friction;
                    else
                        % --- Gradual contraction ---
                        %   K depends on the half-angle.
                        %   For well-designed contractions (alpha < 22 deg):
                        %     K ≈ 0.04 + 0.005 * alpha   (very small)
                        %   For larger angles:
                        %     K approaches the abrupt contraction value

                        % Idelchik / Miller gradual contraction model:
                        %   K = K_abrupt * C(alpha)
                        %   C(alpha) = (sin(alpha/2))^0.5  (Idelchik approximation)
                        K_abrupt = 0.5 * (1 - sigma);
                        if sigma > 0.2
                            K_abrupt = 0.5 * (1 - sigma)^0.75;
                        end

                        if alpha <= 45
                            C_alpha = sqrt(sind(alpha));
                        elseif alpha <= 90
                            C_alpha = 1.0;   % approaches abrupt
                        else
                            C_alpha = 1.0;
                        end

                        K = K_abrupt * C_alpha;
                    end

                case 'rounded'
                    if isExp
                        % Rounded expansion: K reduced by ~50% from abrupt
                        K_abrupt = (1 - sigma)^2;
                        K = 0.5 * K_abrupt;
                    else
                        % --- Rounded contraction ---
                        %   Well-rounded entry:  K ~ 0.03-0.06
                        %   Moderately rounded:  K ~ 0.1-0.2
                        %   Use: K = 0.5*(1-sigma) * correction
                        %   Idelchik: for r/D >= 0.15, K drops significantly
                        %   We use a generous rounding assumption: K = 0.1*(1-sigma)
                        K = 0.1 * (1 - sigma);
                    end

                otherwise
                    error('AreaChange:InvalidType', ...
                        'changeType must be ''abrupt'', ''gradual'', or ''rounded''. Got: ''%s''', ...
                        changeType);
            end
        end

        function obj = fromStruct(s)
            obj = ComponentBase.fromStruct(s);
        end
    end
end
