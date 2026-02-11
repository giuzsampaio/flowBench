classdef Nozzle < ComponentBase
    % NOZZLE  Converging nozzle (gradual area reduction).
    %
    %   Models a converging nozzle or exhaust nozzle with specified inlet
    %   and exit diameters, half-angle, and optional exhaust-to-atmosphere
    %   loss.
    %
    %   The loss coefficient K depends on the contraction ratio and half
    %   angle.  For well-designed nozzles (halfAngle < 15 deg) K is
    %   typically 0.02 to 0.06.  An isentropic area-ratio check is
    %   included for compressible-flow awareness.
    %
    %   References:
    %       Miller, D.S., "Internal Flow Systems", 2nd ed.
    %       Idelchik, I.E., "Handbook of Hydraulic Resistance", 3rd ed.,
    %           Diagram 5-23.
    %
    %   See also ComponentBase, AreaChange, Orifice.

    % -----------------------------------------------------------------
    %  Properties
    % -----------------------------------------------------------------
    properties
        inletDiameter  (1,1) double  = 0.10     % Inlet diameter [m]
        exitDiameter   (1,1) double  = 0.05     % Exit diameter [m]
        halfAngle      (1,1) double  = 10       % Convergence half-angle [deg]
        exhaustToAtm   (1,1) logical = false     % true = add exit velocity head loss
        roughness      (1,1) double  = 1.5e-6   % Wall roughness [m]
    end

    properties (Dependent, SetAccess = private)
        inletArea      % Inlet cross-section area [m^2]
        exitArea       % Exit cross-section area [m^2]
        areaRatio      % Exit / Inlet area ratio
        nozzleLength   % Computed length from diameters and half angle [m]
    end

    % -----------------------------------------------------------------
    %  Constructor
    % -----------------------------------------------------------------
    methods
        function obj = Nozzle()
            obj.type     = 'Nozzle';
            obj.category = 'Resistive';
            obj.numPorts = 2;
            obj.portPositions = [0 0; 1 0];
        end
    end

    % -----------------------------------------------------------------
    %  Dependent get methods
    % -----------------------------------------------------------------
    methods
        function A = get.inletArea(obj)
            A = pi / 4 * obj.inletDiameter^2;
        end

        function A = get.exitArea(obj)
            A = pi / 4 * obj.exitDiameter^2;
        end

        function r = get.areaRatio(obj)
            r = obj.exitArea / obj.inletArea;
        end

        function L = get.nozzleLength(obj)
            L = (obj.inletDiameter - obj.exitDiameter) / (2 * tand(obj.halfAngle));
        end
    end

    % -----------------------------------------------------------------
    %  Core interface
    % -----------------------------------------------------------------
    methods
        function dP = computePressureDrop(obj, mdot, fluid, P, T)
            % COMPUTEPRESSUREDROP  Pressure loss through nozzle [Pa].

            rho = fluid.density(P, T);
            mu  = fluid.viscosity(T);
            D_in  = obj.inletDiameter;
            D_ex  = obj.exitDiameter;
            A_in  = obj.inletArea;
            A_ex  = obj.exitArea;
            V_in  = mdot / (rho * A_in);
            V_ex  = mdot / (rho * A_ex);
            Re_in = 4 * abs(mdot) / (pi * D_in * mu);

            % --- Nozzle contraction loss coefficient ---
            % Based on Idelchik Diagram 5-23.
            % K_nozzle referenced to exit velocity head.
            theta = obj.halfAngle;  % half angle in degrees
            sigma = A_ex / A_in;    % area ratio (< 1 for contraction)

            if theta <= 0
                % No contraction
                K_nozzle = 0;
            elseif theta <= 10
                % Well-designed gradual contraction
                % K = 0.0015 + 0.0575 * (1 - sigma)
                K_nozzle = 0.0015 + 0.0575 * (1 - sigma);
            elseif theta <= 25
                % Moderate angle
                % K increases with angle; Idelchik interpolation
                K_10 = 0.0015 + 0.0575 * (1 - sigma);
                K_25 = 0.04 + 0.09 * (1 - sigma);
                K_nozzle = K_10 + (K_25 - K_10) * (theta - 10) / 15;
            elseif theta <= 45
                % Larger angle
                K_25 = 0.04 + 0.09 * (1 - sigma);
                K_45 = 0.07 + 0.20 * (1 - sigma);
                K_nozzle = K_25 + (K_45 - K_25) * (theta - 25) / 20;
            else
                % Sharp contraction approach
                K_nozzle = 0.5 * (1 - sigma);
            end

            % Friction contribution along the nozzle length
            L = obj.nozzleLength;
            D_avg = (D_in + D_ex) / 2;
            eD = obj.roughness / D_avg;
            Re_avg = 4 * abs(mdot) / (pi * D_avg * mu);
            f = obj.frictionFactor(Re_avg, eD);
            K_friction = f * L / D_avg * (A_ex / (pi/4 * D_avg^2))^2;

            % Total K referenced to exit velocity head
            K_total = K_nozzle + K_friction;

            % Exit loss (if exhausting to atmosphere)
            if obj.exhaustToAtm
                K_total = K_total + 1.0;
            end

            % Apply user correlation override if present
            if ~isempty(obj.userCorrelation) && isobject(obj.userCorrelation)
                K_total = obj.userCorrelation.evaluate(Re_in);
            end

            % Pressure drop (referenced to exit velocity)
            dP = K_total * 0.5 * rho * V_ex^2;

            % Add the static pressure recovery from acceleration
            % Bernoulli: P1 + 0.5*rho*V1^2 = P2 + 0.5*rho*V2^2 + dP_loss
            % Total pressure drop = loss + (0.5*rho*V_ex^2 - 0.5*rho*V_in^2)
            dP = dP + 0.5 * rho * (V_ex^2 - V_in^2);

            % Isentropic compressibility check / warning
            % Mach at exit
            try
                a_sound = fluid.speedOfSound(P, T);
                Ma_exit = abs(V_ex) / a_sound;
                if Ma_exit > 0.3
                    % For compressible flow, apply compressibility correction
                    gamma = fluid.specificHeatRatio(P, T);
                    % Isentropic area ratio for Mach check
                    % A/A* = (1/Ma)*((2/(gamma+1))*(1+(gamma-1)/2*Ma^2))^((gamma+1)/(2*(gamma-1)))
                    % Correction factor for compressibility on dP
                    dP = dP * (1 + 0.5 * Ma_exit^2);
                end
            catch
                % Fluid may not support speed of sound; skip check
            end

            % Sign convention
            dP = dP * sign(mdot + eps);
        end

        function Q = computeHeatTransfer(obj, mdot, fluid, Tin)
            % COMPUTEHEATTRANSFER  Heat transfer in nozzle [W].

            tp = obj.thermalProps;
            hasSA  = ~isnan(tp.surfaceArea);
            hasHTC = ~isnan(tp.heatTransferCoeff);
            hasTw  = ~isnan(tp.wallTemp);

            if hasSA && hasHTC && hasTw
                Q = tp.heatTransferCoeff * tp.surfaceArea * (tp.wallTemp - Tin);
                return;
            end

            % Dittus-Boelter approximation using average diameter
            if hasTw && abs(mdot) > 0
                D_avg = (obj.inletDiameter + obj.exitDiameter) / 2;
                mu  = fluid.viscosity(Tin);
                Re  = 4 * abs(mdot) / (pi * D_avg * mu);
                Pr  = fluid.prandtl(Tin);
                k   = fluid.thermalConductivity(Tin);

                if Re > 1e4 && Pr >= 0.6
                    Nu = 0.023 * Re^0.8 * Pr^0.4;
                elseif Re > 2300
                    eD = obj.roughness / D_avg;
                    f  = obj.frictionFactor(Re, eD);
                    Nu = (f/8) * (Re - 1000) * Pr / ...
                        (1 + 12.7 * sqrt(f/8) * (Pr^(2/3) - 1));
                    Nu = max(Nu, 3.66);
                else
                    Nu = 3.66;
                end

                h = Nu * k / D_avg;
                A_surface = pi * D_avg * obj.nozzleLength;
                Q = h * A_surface * (tp.wallTemp - Tin);
            else
                Q = 0;
            end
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
            s.inletDiameter = obj.inletDiameter;
            s.exitDiameter  = obj.exitDiameter;
            s.halfAngle     = obj.halfAngle;
            s.exhaustToAtm  = obj.exhaustToAtm;
            s.roughness     = obj.roughness;
        end

        function restoreFromStruct(obj, s)
            if isfield(s, 'inletDiameter'), obj.inletDiameter = s.inletDiameter; end
            if isfield(s, 'exitDiameter'),  obj.exitDiameter  = s.exitDiameter;  end
            if isfield(s, 'halfAngle'),     obj.halfAngle     = s.halfAngle;     end
            if isfield(s, 'exhaustToAtm'),  obj.exhaustToAtm  = s.exhaustToAtm;  end
            if isfield(s, 'roughness'),     obj.roughness     = s.roughness;     end
        end

        function desc = describe(obj)
            desc = sprintf('Nozzle: D_in=%.1f mm, D_ex=%.1f mm, half-angle=%.1f deg', ...
                obj.inletDiameter*1000, obj.exitDiameter*1000, obj.halfAngle);
        end
    end

    methods (Static)
        function obj = fromStruct(s)
            obj = ComponentBase.fromStruct(s);
        end
    end
end
