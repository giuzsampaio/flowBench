classdef RotatingDuct < ComponentBase
    % ROTATINGDUCT  Forced flow in a radial duct of rotating machinery.
    %
    %   Models flow through a duct in a rotating frame of reference
    %   (e.g., turbine disc cavity, rotating heat pipe, motor rotor
    %   cooling passage).  Includes centrifugal pumping pressure,
    %   Coriolis effects on friction, and static duct friction.
    %
    %   Centrifugal pressure:
    %       dP_centrifugal = 0.5 * rho * omega^2 * (r_outer^2 - r_inner^2)
    %
    %   Rotation number:
    %       Ro = omega * D / V
    %
    %   Friction modification:
    %       f_rotating / f_static = 1 + C_rot * Ro^n
    %       (Wagner & Velkoff type correlation)
    %
    %   References:
    %       Owen, J.M. and Rogers, R.H., "Flow and Heat Transfer in
    %           Rotating-Disc Systems", Vols. 1&2, Research Studies Press.
    %       Wagner, J.H., et al., "Heat Transfer in Rotating Serpentine
    %           Passages with Smooth Walls", ASME J. Turbomachinery, 1991.
    %       Dittus, F.W. and Boelter, L.M.K., 1930.
    %
    %   See also ComponentBase, Coil, Bend.

    % -----------------------------------------------------------------
    %  Properties
    % -----------------------------------------------------------------
    properties
        innerRadius    (1,1) double = 0.05     % Inner radius of duct [m]
        outerRadius    (1,1) double = 0.20     % Outer radius of duct [m]
        ductDiameter   (1,1) double = 0.020    % Duct hydraulic diameter [m]
        rotationSpeed  (1,1) double = 100      % Angular velocity [rad/s]
        roughness      (1,1) double = 5e-6     % Wall roughness [m]
    end

    properties (Dependent, SetAccess = private)
        ductArea       % Duct cross-section area [m^2]
        ductLength     % Radial length of the duct [m]
    end

    % -----------------------------------------------------------------
    %  Constructor
    % -----------------------------------------------------------------
    methods
        function obj = RotatingDuct()
            obj.type     = 'RotatingDuct';
            obj.category = 'Advanced';
            obj.numPorts = 2;
            obj.portPositions = [0 0; 1 0];
        end
    end

    % -----------------------------------------------------------------
    %  Dependent get methods
    % -----------------------------------------------------------------
    methods
        function A = get.ductArea(obj)
            A = pi / 4 * obj.ductDiameter^2;
        end

        function L = get.ductLength(obj)
            L = obj.outerRadius - obj.innerRadius;
        end
    end

    % -----------------------------------------------------------------
    %  Core interface
    % -----------------------------------------------------------------
    methods
        function dP = computePressureDrop(obj, mdot, fluid, P, T)
            % COMPUTEPRESSUREDROP  Pressure drop in rotating duct [Pa].
            %
            %   Total dP = dP_friction(rotating) + dP_centrifugal
            %   (centrifugal term acts as pumping for outward flow)

            rho   = fluid.density(P, T);
            mu    = fluid.viscosity(T);
            D     = obj.ductDiameter;
            A     = obj.ductArea;
            L     = obj.ductLength;
            omega = obj.rotationSpeed;
            V     = mdot / (rho * A);
            Re    = rho * abs(V) * D / mu;
            eD    = obj.roughness / D;

            % --- Static friction factor ---
            f_static = obj.frictionFactor(Re, eD);

            % --- Rotation number ---
            if abs(V) > 1e-12
                Ro = omega * D / abs(V);
            else
                Ro = 0;
            end

            % --- Rotational friction enhancement ---
            % Wagner et al. (1991) correlation:
            %   f_rot / f_static = 1 + C * Ro^n
            % Typical values for radial outward flow:
            %   C = 4.0, n = 0.5 for moderate Ro
            %   Saturates at high Ro
            if Ro > 0
                f_ratio = 1 + 4.0 * Ro^0.5;
                f_ratio = min(f_ratio, 10);  % physical upper bound
            else
                f_ratio = 1.0;
            end

            f_rotating = f_static * f_ratio;

            % Friction pressure drop
            dP_friction = f_rotating * (L / D) * 0.5 * rho * V^2;

            % --- Centrifugal pressure term ---
            % For outward flow (positive mdot), centrifugal effect aids flow
            % dP_centrifugal = 0.5 * rho * omega^2 * (r_out^2 - r_in^2)
            dP_centrifugal = 0.5 * rho * omega^2 * ...
                (obj.outerRadius^2 - obj.innerRadius^2);

            % Net pressure drop:
            % For outward flow: friction opposes, centrifugal aids
            % dP_total = dP_friction - dP_centrifugal (for outward flow)
            % For inward flow: friction opposes, centrifugal opposes
            % dP_total = dP_friction + dP_centrifugal (for inward flow)
            if mdot >= 0
                % Outward radial flow
                dP = dP_friction - dP_centrifugal;
            else
                % Inward radial flow
                dP = dP_friction + dP_centrifugal;
            end

            % Entrance/exit losses (flow entering/leaving the rotating frame)
            K_entrance = 0.5;
            K_exit = 1.0;
            dP_minor = (K_entrance + K_exit) * 0.5 * rho * V^2;
            dP = dP + dP_minor;

            % Apply user correlation override if present
            if ~isempty(obj.userCorrelation) && isobject(obj.userCorrelation)
                dP = obj.userCorrelation.evaluate(abs(mdot));
                dP = dP * sign(mdot + eps);
                return;
            end

            % Sign convention
            dP = dP * sign(mdot + eps);
        end

        function Q = computeHeatTransfer(obj, mdot, fluid, Tin)
            % COMPUTEHEATTRANSFER  Heat transfer in rotating duct [W].
            %
            %   Rotation enhances heat transfer through Coriolis-induced
            %   secondary flows.

            tp = obj.thermalProps;
            hasSA  = ~isnan(tp.surfaceArea);
            hasHTC = ~isnan(tp.heatTransferCoeff);
            hasTw  = ~isnan(tp.wallTemp);

            if hasSA && hasHTC && hasTw
                Q = tp.heatTransferCoeff * tp.surfaceArea * (tp.wallTemp - Tin);
                return;
            end

            if ~hasTw || abs(mdot) < 1e-12
                Q = 0;
                return;
            end

            T_wall = tp.wallTemp;
            mu  = fluid.viscosity(Tin);
            Pr  = fluid.prandtl(Tin);
            k   = fluid.thermalConductivity(Tin);
            rho = fluid.density(101325, Tin);
            D   = obj.ductDiameter;
            A   = obj.ductArea;
            L   = obj.ductLength;
            V   = abs(mdot) / (rho * A);
            Re  = rho * V * D / mu;
            omega = obj.rotationSpeed;

            % Rotation number
            if V > 1e-12
                Ro = omega * D / V;
            else
                Ro = 0;
            end

            % Dittus-Boelter with rotational enhancement
            if Re > 1e4 && Pr >= 0.6
                Nu_static = 0.023 * Re^0.8 * Pr^0.4;
            elseif Re > 2300
                eD = obj.roughness / D;
                f  = obj.frictionFactor(Re, eD);
                Nu_static = (f/8) * (Re - 1000) * Pr / ...
                    (1 + 12.7 * sqrt(f/8) * (Pr^(2/3) - 1));
                Nu_static = max(Nu_static, 3.66);
            else
                Nu_static = 3.66;
            end

            % Rotational enhancement (Wagner type)
            % Nu_rot / Nu_static ~ 1 + C_ht * Ro^n_ht
            if Ro > 0
                ht_ratio = 1 + 2.5 * Ro^0.4;
                ht_ratio = min(ht_ratio, 5);
            else
                ht_ratio = 1.0;
            end

            Nu = Nu_static * ht_ratio;
            h  = Nu * k / D;
            A_surface = pi * D * L;

            Q = h * A_surface * (T_wall - Tin);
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
            s.innerRadius   = obj.innerRadius;
            s.outerRadius   = obj.outerRadius;
            s.ductDiameter  = obj.ductDiameter;
            s.rotationSpeed = obj.rotationSpeed;
            s.roughness     = obj.roughness;
        end

        function restoreFromStruct(obj, s)
            if isfield(s, 'innerRadius'),   obj.innerRadius   = s.innerRadius;   end
            if isfield(s, 'outerRadius'),   obj.outerRadius   = s.outerRadius;   end
            if isfield(s, 'ductDiameter'),  obj.ductDiameter  = s.ductDiameter;  end
            if isfield(s, 'rotationSpeed'), obj.rotationSpeed = s.rotationSpeed; end
            if isfield(s, 'roughness'),     obj.roughness     = s.roughness;     end
        end

        function desc = describe(obj)
            desc = sprintf('RotatingDuct: r=[%.0f,%.0f] mm, D=%.1f mm, omega=%.0f rad/s', ...
                obj.innerRadius*1000, obj.outerRadius*1000, ...
                obj.ductDiameter*1000, obj.rotationSpeed);
        end
    end

    methods (Static)
        function obj = fromStruct(s)
            obj = ComponentBase.fromStruct(s);
        end
    end
end
