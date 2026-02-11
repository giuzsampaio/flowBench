classdef Coil < ComponentBase
    % COIL  Flow through a curved tube / helical coil.
    %
    %   Models the pressure drop through a helical coil using the Dean
    %   number correction to straight-pipe friction (Schmidt correlation).
    %
    %   Dean number:  De = Re * sqrt(tubeDiameter / coilDiameter)
    %   For De > 11.6 the friction factor ratio is:
    %       f_curved / f_straight = 1 + 0.033 * (log10(De))^4
    %
    %   References:
    %       Schmidt, E.F., "Waermeuebergang und Druckverlust in
    %           rohrschlangen", Chem. Ing. Tech., 1967.
    %       Ito, H., "Friction factors for turbulent flow in curved pipes",
    %           J. Basic Eng., 1959.
    %
    %   See also ComponentBase, Bend.

    % -----------------------------------------------------------------
    %  Properties
    % -----------------------------------------------------------------
    properties
        coilDiameter   (1,1) double = 0.30    % Helix diameter [m]
        tubeDiameter   (1,1) double = 0.025   % Internal tube diameter [m]
        nTurns         (1,1) double = 5        % Number of coil turns
        roughness      (1,1) double = 1.5e-6   % Absolute wall roughness [m]
    end

    properties (Dependent, SetAccess = private)
        tubeArea       % Cross-section area of the tube [m^2]
        coilLength     % Total developed length of the coil [m]
    end

    % -----------------------------------------------------------------
    %  Constructor
    % -----------------------------------------------------------------
    methods
        function obj = Coil()
            obj.type     = 'Coil';
            obj.category = 'Resistive';
            obj.numPorts = 2;
            obj.portPositions = [0 0; 1 0];
        end
    end

    % -----------------------------------------------------------------
    %  Dependent get methods
    % -----------------------------------------------------------------
    methods
        function A = get.tubeArea(obj)
            A = pi / 4 * obj.tubeDiameter^2;
        end

        function L = get.coilLength(obj)
            L = pi * obj.coilDiameter * obj.nTurns;
        end
    end

    % -----------------------------------------------------------------
    %  Core interface
    % -----------------------------------------------------------------
    methods
        function dP = computePressureDrop(obj, mdot, fluid, P, T)
            % COMPUTEPRESSUREDROP  Pressure loss through helical coil [Pa].

            rho = fluid.density(P, T);
            mu  = fluid.viscosity(T);
            D   = obj.tubeDiameter;
            A   = obj.tubeArea;
            L   = obj.coilLength;
            V   = mdot / (rho * A);
            Re  = 4 * abs(mdot) / (pi * D * mu);
            eD  = obj.roughness / D;

            % Straight-pipe Darcy friction factor (Churchill 1977)
            f_straight = obj.frictionFactor(Re, eD);

            % Dean number
            De = Re * sqrt(D / obj.coilDiameter);

            % Schmidt correlation: friction factor increase for curved pipe
            if De > 11.6
                f_ratio = 1 + 0.033 * (log10(De))^4;
            else
                f_ratio = 1.0;
            end

            f_curved = f_straight * f_ratio;

            % Apply user correlation override if present
            if ~isempty(obj.userCorrelation) && isobject(obj.userCorrelation)
                f_curved = obj.userCorrelation.evaluate(De);
            end

            % Darcy-Weisbach
            dP = f_curved * (L / D) * 0.5 * rho * V^2;

            % Sign convention
            dP = dP * sign(mdot + eps);
        end

        function Q = computeHeatTransfer(obj, mdot, fluid, Tin)
            % COMPUTEHEATTRANSFER  Heat transfer in coil [W].
            %
            %   If thermalProps are set, uses wall-to-fluid convection.
            %   Otherwise, estimates h via Dittus-Boelter with Dean-number
            %   enhancement and computes Q = h * A_surface * (Twall - Tin).

            tp = obj.thermalProps;
            hasSA  = ~isnan(tp.surfaceArea);
            hasHTC = ~isnan(tp.heatTransferCoeff);
            hasTw  = ~isnan(tp.wallTemp);

            if hasSA && hasHTC && hasTw
                Q = tp.heatTransferCoeff * tp.surfaceArea * (tp.wallTemp - Tin);
                return;
            end

            % Attempt Dittus-Boelter with coil enhancement
            if hasTw && abs(mdot) > 0
                D   = obj.tubeDiameter;
                mu  = fluid.viscosity(Tin);
                Re  = 4 * abs(mdot) / (pi * D * mu);
                Pr  = fluid.prandtl(Tin);
                k   = fluid.thermalConductivity(Tin);

                % Dittus-Boelter: Nu = 0.023 * Re^0.8 * Pr^0.4
                if Re > 1e4 && Pr >= 0.6 && Pr <= 160
                    Nu_straight = 0.023 * Re^0.8 * Pr^0.4;
                elseif Re > 2300
                    % Gnielinski
                    eD = obj.roughness / D;
                    f  = obj.frictionFactor(Re, eD);
                    Nu_straight = (f/8) * (Re - 1000) * Pr / ...
                        (1 + 12.7 * sqrt(f/8) * (Pr^(2/3) - 1));
                    Nu_straight = max(Nu_straight, 3.66);
                else
                    Nu_straight = 3.66;
                end

                % Dean-number enhancement for coil heat transfer
                De = Re * sqrt(D / obj.coilDiameter);
                if De > 11.6
                    ht_ratio = 1 + 0.033 * (log10(De))^4;
                else
                    ht_ratio = 1.0;
                end

                Nu = Nu_straight * ht_ratio;
                h  = Nu * k / D;
                A_surface = pi * D * obj.coilLength;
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
            s.coilDiameter = obj.coilDiameter;
            s.tubeDiameter = obj.tubeDiameter;
            s.nTurns       = obj.nTurns;
            s.roughness    = obj.roughness;
        end

        function restoreFromStruct(obj, s)
            if isfield(s, 'coilDiameter'), obj.coilDiameter = s.coilDiameter; end
            if isfield(s, 'tubeDiameter'), obj.tubeDiameter = s.tubeDiameter; end
            if isfield(s, 'nTurns'),       obj.nTurns       = s.nTurns;       end
            if isfield(s, 'roughness'),    obj.roughness    = s.roughness;    end
        end

        function desc = describe(obj)
            desc = sprintf('Coil: D_coil=%.0f mm, D_tube=%.1f mm, %g turns, L=%.2f m', ...
                obj.coilDiameter*1000, obj.tubeDiameter*1000, ...
                obj.nTurns, obj.coilLength);
        end
    end

    methods (Static)
        function obj = fromStruct(s)
            obj = ComponentBase.fromStruct(s);
        end
    end
end
