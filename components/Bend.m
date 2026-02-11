classdef Bend < ComponentBase
    % BEND  Smooth or sharp (mitre) pipe bend.
    %
    %   Models the pressure loss through a pipe bend using K-factor
    %   correlations from Idelchik and Miller.  Smooth bends use the
    %   classical r/D-dependent correlation; sharp (mitre) bends use
    %   angle-dependent tabulated data.
    %
    %   Example:
    %       b = Bend();
    %       b.diameter = 0.05;
    %       b.angle = 90;
    %       b.radiusRatio = 1.5;
    %       dP = b.computePressureDrop(0.5, fluid, 101325, 300);
    %
    %   References:
    %       Idelchik, I.E., "Handbook of Hydraulic Resistance", 3rd ed.
    %       Miller, D.S., "Internal Flow Systems", 2nd ed.
    %
    %   See also ComponentBase, AreaChange, Orifice.

    % -----------------------------------------------------------------
    %  Properties
    % -----------------------------------------------------------------
    properties
        angle       (1,1) double  = 90       % Bend angle [degrees]
        radiusRatio (1,1) double  = 1.5      % Bend radius / pipe diameter (r/D)
        diameter    (1,1) double  = 0.05     % Internal pipe diameter [m]
        roughness   (1,1) double  = 1.5e-6   % Absolute wall roughness [m]
        isSharp     (1,1) logical = false     % true = mitre bend
    end

    properties (Dependent, SetAccess = private)
        area        % Flow cross-section area [m^2]
    end

    % -----------------------------------------------------------------
    %  Constructor
    % -----------------------------------------------------------------
    methods
        function obj = Bend()
            obj.type     = 'Bend';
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
            % COMPUTEPRESSUREDROP  Pressure loss across the bend [Pa].
            %
            %   dP = bend.computePressureDrop(mdot, fluid, P, T)
            %
            %   mdot  - mass flow rate [kg/s]
            %   fluid - Fluid object
            %   P     - upstream static pressure [Pa]
            %   T     - upstream static temperature [K]

            rho = fluid.density(P, T);
            mu  = fluid.viscosity(T);
            D   = obj.diameter;
            A   = obj.area;
            V   = mdot / (rho * A);
            Re  = obj.reynoldsNumber(mdot, D, mu);

            if obj.isSharp
                K = Bend.mitreK(obj.angle);
            else
                K = Bend.smoothBendK(obj.angle, obj.radiusRatio, Re, D, obj.roughness);
            end

            % Apply user correlation override if present
            if ~isempty(obj.userCorrelation) && isobject(obj.userCorrelation)
                K = obj.userCorrelation.evaluate(Re);
            end

            dP = K * 0.5 * rho * V^2;

            % Sign convention: positive dP = pressure drop in flow direction
            dP = dP * sign(mdot + eps);
        end

        function Q = computeHeatTransfer(obj, mdot, fluid, Tin)
            % COMPUTEHEATTRANSFER  Heat transfer through bend wall [W].
            Q = obj.computeHeatTransferBase(mdot, fluid, Tin);
        end

        function [a, b] = getLinearizedCoefficients(obj, mdot, fluid, P, T)
            % GETLINEARIZEDCOEFFICIENTS  Analytical linearisation.
            %
            %   dP = K * 0.5 * rho * V^2 = K / (2*rho*A^2) * mdot^2
            %   => d(dP)/d(mdot) = K / (rho * A^2) * mdot
            %
            %   a = d(dP)/d(mdot),  b = dP0 - a*mdot0

            rho = fluid.density(P, T);
            mu  = fluid.viscosity(T);
            D   = obj.diameter;
            A   = obj.area;
            Re  = obj.reynoldsNumber(mdot, D, mu);

            if obj.isSharp
                K = Bend.mitreK(obj.angle);
            else
                K = Bend.smoothBendK(obj.angle, obj.radiusRatio, Re, D, obj.roughness);
            end

            if ~isempty(obj.userCorrelation) && isobject(obj.userCorrelation)
                K = obj.userCorrelation.evaluate(Re);
            end

            coeff = K / (2 * rho * A^2);
            dP0 = coeff * mdot * abs(mdot);
            % d(dP)/d(mdot) = 2 * coeff * |mdot|  for mdot > 0
            a = 2 * coeff * abs(mdot);
            b = dP0 - a * mdot;
        end
    end

    % -----------------------------------------------------------------
    %  Serialization
    % -----------------------------------------------------------------
    methods
        function s = toStruct(obj)
            s = toStruct@ComponentBase(obj);
            s.angle       = obj.angle;
            s.radiusRatio = obj.radiusRatio;
            s.diameter    = obj.diameter;
            s.roughness   = obj.roughness;
            s.isSharp     = obj.isSharp;
        end

        function restoreFromStruct(obj, s)
            if isfield(s, 'angle'),       obj.angle       = s.angle;       end
            if isfield(s, 'radiusRatio'), obj.radiusRatio = s.radiusRatio; end
            if isfield(s, 'diameter'),    obj.diameter    = s.diameter;    end
            if isfield(s, 'roughness'),   obj.roughness   = s.roughness;   end
            if isfield(s, 'isSharp'),     obj.isSharp     = s.isSharp;     end
        end

        function desc = describe(obj)
            if obj.isSharp
                style = 'mitre';
            else
                style = sprintf('smooth r/D=%.2f', obj.radiusRatio);
            end
            desc = sprintf('Bend: %s, %.0f deg, D=%.1f mm', ...
                style, obj.angle, obj.diameter * 1000);
        end
    end

    % -----------------------------------------------------------------
    %  Static correlations
    % -----------------------------------------------------------------
    methods (Static)
        function K = smoothBendK(angleDeg, rD, Re, D, roughness)
            % SMOOTHBENDK  K-factor for a smooth circular bend.
            %
            %   Uses the Idelchik / Miller composite model:
            %     K_total = K_bend + K_friction
            %
            %   K_bend (90 deg reference):
            %     K_90 = 0.131 + 0.1632 * (D/(2*r))^3.5    (Miller)
            %   where r = rD * D  (bend centreline radius).
            %
            %   Angle scaling factor (Idelchik):
            %     C_angle = 1.0                        for theta = 90
            %     C_angle = 0.9 * sin(theta)           for theta <= 70
            %     C_angle = 0.7 + 0.35 * theta/90      for 70 < theta < 90
            %     C_angle = 1.0 + theta/90 * 0.0        for theta > 90  (linear extrap)
            %
            %   K_friction = f * theta/360 * pi * 2 * rD   (curved-pipe friction)

            eD = roughness / D;

            % --- K_bend at 90 deg (Miller eq.) ---
            if rD < 0.5
                rD = 0.5;   % physical lower bound
            end
            invRatio = 1 / (2 * rD);   % D / (2*r)
            K_90 = 0.131 + 0.1632 * invRatio^3.5;

            % --- Angle correction factor (Idelchik) ---
            theta = angleDeg;
            if theta <= 0
                K = 0;
                return
            end
            if theta <= 70
                C_angle = 0.9 * sind(theta);
            elseif theta <= 90
                C_angle = 0.7 + 0.35 * (theta / 90);
            elseif theta <= 180
                C_angle = 1.0 + 0.3 * ((theta - 90) / 90);
            else
                C_angle = 1.3 + 0.3 * ((theta - 180) / 180);
            end

            K_bend = K_90 * C_angle;

            % --- Re-dependent correction (laminar flow) ---
            %   In laminar flow the losses are relatively higher.
            %   Idelchik gives: multiply by (50/Re)^0.2  for Re < 2000
            if Re > 1 && Re < 2000
                K_bend = K_bend * (50 / Re)^0.2;
            end

            % --- Friction component in the curved section ---
            %   Equivalent length = rD * D * theta_rad
            %   K_friction = f * L_eq / D = f * rD * theta_rad
            theta_rad = theta * pi / 180;

            % Churchill friction factor
            if Re < 1
                f = 64;
            elseif Re <= 2300
                f = 64 / Re;
            else
                A_ch = (-2.457 * log((7/Re)^0.9 + 0.27 * eD))^16;
                B_ch = (37530 / Re)^16;
                f = 8 * ((8/Re)^12 + 1/(A_ch + B_ch)^1.5)^(1/12);
            end

            K_friction = f * rD * theta_rad;

            K = K_bend + K_friction;
        end

        function K = mitreK(angleDeg)
            % MITREK  K-factor for a sharp (mitre) bend.
            %
            %   Tabulated data from Idelchik Table 6-1 for mitre bends.
            %   Linear interpolation between data points.
            %
            %          Angle [deg]    K
            %          -----------  -----
            %              0         0.00
            %             15         0.06
            %             30         0.16
            %             45         0.35
            %             60         0.74
            %             75         1.07
            %             90         1.20
            %            120         1.60
            %            150         2.00

            angles = [0,   15,   30,   45,   60,   75,   90,  120,  150, 180];
            Kvals  = [0.0, 0.06, 0.16, 0.35, 0.74, 1.07, 1.20, 1.60, 2.00, 2.40];

            theta = max(0, min(angleDeg, 180));
            K = interp1(angles, Kvals, theta, 'pchip');
        end

        function obj = fromStruct(s)
            % FROMSTRUCT  Reconstruct a Bend from a saved struct.
            obj = ComponentBase.fromStruct(s);
        end
    end
end
