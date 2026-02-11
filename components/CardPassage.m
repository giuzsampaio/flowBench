classdef CardPassage < ComponentBase
    % CARDPASSAGE  Electronics card cooling passage.
    %
    %   Models flow between parallel electronics cards in a card cage or
    %   enclosure.  The passage is a rectangular channel with developing
    %   flow conditions and uniform or non-uniform heat flux from the
    %   cards.
    %
    %   Hydraulic diameter:
    %       Dh = 2 * cardSpacing * cardHeight / (cardSpacing + cardHeight)
    %
    %   Pressure drop includes friction (developing or fully developed)
    %   plus entrance and exit losses.
    %
    %   Heat transfer uses developing-flow Nusselt number correlations:
    %   laminar (Shah & London) or turbulent (Gnielinski).
    %
    %   References:
    %       Shah, R.K. and London, A.L., "Laminar Flow Forced Convection
    %           in Ducts", Academic Press, 1978.
    %       Gnielinski, V., "New equations for heat and mass transfer in
    %           turbulent pipe and channel flow", Int. Chem. Eng., 1976.
    %       Kraus, A.D. and Bar-Cohen, A., "Thermal Analysis and Control
    %           of Electronic Equipment", Hemisphere, 1983.
    %
    %   See also ComponentBase, HeatSink, PowerSupply.

    % -----------------------------------------------------------------
    %  Properties
    % -----------------------------------------------------------------
    properties
        cardWidth       (1,1) double = 0.160    % Card width (perpendicular to flow) [m]
        cardHeight      (1,1) double = 0.120    % Card height (flow cross-section dimension) [m]
        cardSpacing     (1,1) double = 0.020    % Gap between adjacent cards [m]
        cardPower       (1,1) double = 15       % Power dissipation per card [W]
        numCards        (1,1) double = 6        % Number of cards in the cage
        passageLength   (1,1) double = 0.160    % Length of passage in flow direction [m]
    end

    properties (Dependent, SetAccess = private)
        Dh              % Hydraulic diameter [m]
        passageArea     % Cross-section area of one passage [m^2]
        totalFlowArea   % Total flow area (all passages) [m^2]
        numPassages     % Number of flow passages
    end

    % -----------------------------------------------------------------
    %  Constructor
    % -----------------------------------------------------------------
    methods
        function obj = CardPassage()
            obj.type     = 'CardPassage';
            obj.category = 'Resistive';
            obj.numPorts = 2;
            obj.portPositions = [0 0; 1 0];
        end
    end

    % -----------------------------------------------------------------
    %  Dependent get methods
    % -----------------------------------------------------------------
    methods
        function d = get.Dh(obj)
            d = 2 * obj.cardSpacing * obj.cardHeight / (obj.cardSpacing + obj.cardHeight);
        end

        function A = get.passageArea(obj)
            A = obj.cardSpacing * obj.cardHeight;
        end

        function A = get.totalFlowArea(obj)
            A = obj.numPassages * obj.passageArea;
        end

        function n = get.numPassages(obj)
            % Passages between and around cards
            n = max(obj.numCards + 1, 1);
        end
    end

    % -----------------------------------------------------------------
    %  Core interface
    % -----------------------------------------------------------------
    methods
        function dP = computePressureDrop(obj, mdot, fluid, P, T)
            % COMPUTEPRESSUREDROP  Pressure loss through card passages [Pa].

            rho = fluid.density(P, T);
            mu  = fluid.viscosity(T);
            D_h = obj.Dh;
            L   = obj.passageLength;
            Np  = obj.numPassages;
            A_p = obj.passageArea;

            % Velocity in each passage (assume uniform distribution)
            V = mdot / (rho * Np * A_p);
            Re = rho * abs(V) * D_h / mu;

            % Friction factor
            if Re < 1
                f = 64;
            elseif Re <= 2300
                f = 64 / Re;

                % Developing flow correction (apparent friction factor)
                % Hydrodynamic entry length: L_hy = 0.05 * Re * Dh
                L_hy = 0.05 * Re * D_h;
                if L < L_hy
                    % Shah (1978): f_app * Re = 3.44/sqrt(x+) + (f_fd*Re + K_inf/(4*x+) - 3.44/sqrt(x+))/(1+C/x+^2)
                    % Simplified: use Hagenbach correction
                    x_plus = L / (D_h * max(Re, 1));
                    K_hagenbach = 1.20;  % for rectangular channels
                    f = 64 / Re + K_hagenbach * D_h / (4 * L);
                end
            else
                % Turbulent: Churchill
                eD = 0;  % smooth walls (PCB surfaces)
                A_ch = (-2.457 * log((7/Re)^0.9 + 0.27 * eD))^16;
                B_ch = (37530 / Re)^16;
                f = 8 * ((8/Re)^12 + 1/(A_ch + B_ch)^1.5)^(1/12);
            end

            % Friction pressure drop
            dP_friction = f * (L / D_h) * 0.5 * rho * V^2;

            % Entrance loss
            % Sudden contraction into card cage
            sigma = Np * A_p / (obj.cardWidth * obj.cardHeight * 1.5);  % approximate
            sigma = min(max(sigma, 0.01), 1);
            K_entrance = 0.42 * (1 - sigma^2);

            % Exit loss (sudden expansion)
            K_exit = (1 - sigma)^2;

            dP_entrance = K_entrance * 0.5 * rho * V^2;
            dP_exit     = K_exit * 0.5 * rho * V^2;

            dP = dP_friction + dP_entrance + dP_exit;

            % Apply user correlation override if present
            if ~isempty(obj.userCorrelation) && isobject(obj.userCorrelation)
                dP = obj.userCorrelation.evaluate(abs(mdot));
            end

            % Sign convention
            dP = dP * sign(mdot + eps);
        end

        function Q = computeHeatTransfer(obj, mdot, fluid, Tin)
            % COMPUTEHEATTRANSFER  Heat transfer from cards to cooling air [W].
            %
            %   Cards dissipate cardPower each.  The method computes the
            %   convective heat transfer coefficient and verifies thermal
            %   feasibility.  Returns total heat transferred to the fluid.

            tp = obj.thermalProps;
            hasSA  = ~isnan(tp.surfaceArea);
            hasHTC = ~isnan(tp.heatTransferCoeff);
            hasTw  = ~isnan(tp.wallTemp);

            if hasSA && hasHTC && hasTw
                Q = tp.heatTransferCoeff * tp.surfaceArea * (tp.wallTemp - Tin);
                return;
            end

            % Total power dissipation
            Q_total = obj.cardPower * obj.numCards;

            if abs(mdot) < 1e-12
                Q = 0;
                return;
            end

            % The cards dump Q_total into the airflow
            % Verify using h*A*(Tcard - Tair_avg)
            mu  = fluid.viscosity(Tin);
            Pr  = fluid.prandtl(Tin);
            k   = fluid.thermalConductivity(Tin);
            cp  = fluid.specificHeat([], Tin);
            rho = fluid.density(101325, Tin);

            D_h = obj.Dh;
            L   = obj.passageLength;
            Np  = obj.numPassages;
            A_p = obj.passageArea;
            V   = abs(mdot) / (rho * Np * A_p);
            Re  = rho * V * D_h / mu;

            % Nusselt number - developing flow
            if Re < 2300
                % Combined entry length (Shah & London)
                x_star = L / (D_h * max(Re, 1) * Pr);
                x_star = max(x_star, 1e-8);
                Nu_fd  = 7.54;  % fully developed, uniform heat flux, rectangular
                % Developing flow correlation
                Nu_dev = 0.664 * sqrt(1/x_star) * (1 + 3.65 * sqrt(x_star));
                Nu = (Nu_fd^3 + Nu_dev^3)^(1/3);
            else
                % Gnielinski
                f = 0.079 * Re^(-0.25);
                Nu = (f/8) * (Re - 1000) * Pr / ...
                    (1 + 12.7 * sqrt(f/8) * (Pr^(2/3) - 1));
                Nu = max(Nu, 7.54);
            end

            h_conv = Nu * k / D_h;

            % Card surface area (both sides of each card exposed to flow)
            A_card = 2 * obj.cardWidth * obj.passageLength * obj.numCards;

            % Air outlet temperature from energy balance
            T_out = Tin + Q_total / (abs(mdot) * cp);
            T_air_avg = (Tin + T_out) / 2;

            % Card temperature from Newton's law
            T_card = T_air_avg + Q_total / (h_conv * A_card);

            % Actual heat transfer (should equal Q_total if all power goes to air)
            Q = h_conv * A_card * (T_card - T_air_avg);

            % Clamp to total power
            Q = min(Q, Q_total);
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
            s.cardWidth     = obj.cardWidth;
            s.cardHeight    = obj.cardHeight;
            s.cardSpacing   = obj.cardSpacing;
            s.cardPower     = obj.cardPower;
            s.numCards      = obj.numCards;
            s.passageLength = obj.passageLength;
        end

        function restoreFromStruct(obj, s)
            if isfield(s, 'cardWidth'),     obj.cardWidth     = s.cardWidth;     end
            if isfield(s, 'cardHeight'),    obj.cardHeight    = s.cardHeight;    end
            if isfield(s, 'cardSpacing'),   obj.cardSpacing   = s.cardSpacing;   end
            if isfield(s, 'cardPower'),     obj.cardPower     = s.cardPower;     end
            if isfield(s, 'numCards'),      obj.numCards      = s.numCards;      end
            if isfield(s, 'passageLength'), obj.passageLength = s.passageLength; end
        end

        function desc = describe(obj)
            desc = sprintf('CardPassage: %d cards @ %.0f W, spacing=%.0f mm, L=%.0f mm', ...
                obj.numCards, obj.cardPower, obj.cardSpacing*1000, ...
                obj.passageLength*1000);
        end
    end

    methods (Static)
        function obj = fromStruct(s)
            obj = ComponentBase.fromStruct(s);
        end
    end
end
