classdef CardPassageLink < FlowLink
    % CardPassageLink  PCB card passage link for electronics cooling.
    %
    %   Models flow through rectangular channels formed between parallel
    %   circuit boards (cards).  Uses developing-flow correlations for
    %   friction in rectangular ducts, including entrance effects.
    %
    %   The channel is defined by the card geometry:
    %     - cardWidth   : card dimension normal to flow (m)
    %     - cardHeight  : card dimension in flow direction (m) => channel length
    %     - cardSpacing : gap between adjacent cards (m) => channel height
    %     - numCards    : number of parallel cards (channels = numCards - 1, or
    %                     numCards if both ends are bounded)
    %
    %   The hydraulic diameter is computed from the rectangular channel
    %   cross-section (cardWidth x cardSpacing).
    %
    %   Example:
    %       lnk = CardPassageLink('PCB-Stack');
    %       lnk.cardWidth   = 0.160;  % 160 mm
    %       lnk.cardHeight  = 0.233;  % 233 mm (flow length)
    %       lnk.cardSpacing = 0.020;  % 20 mm pitch
    %       lnk.numCards    = 6;

    properties
        cardWidth       (1,1) double = 0.160    % Card width normal to flow (m)
        cardHeight      (1,1) double = 0.233    % Card height in flow direction (m)
        cardSpacing     (1,1) double = 0.020    % Spacing between cards (m)
        numCards        (1,1) double = 6        % Number of cards
    end

    methods
        function obj = CardPassageLink(name)
            % CardPassageLink  Construct a card passage link.

            obj@FlowLink();
            obj.type = 'CardPassage';
            obj.updateGeometry();
            if nargin >= 1 && ~isempty(name)
                obj.name = name;
            end
        end

        function updateGeometry(obj)
            % updateGeometry  Recompute diameter, length, and area from card params.
            %
            %   Rectangular channel:
            %     a = cardWidth, b = cardSpacing
            %     Dh = 2*a*b / (a + b)          (hydraulic diameter)
            %     Area = a * b                   (per channel)
            %     length = cardHeight            (flow path length)

            a = obj.cardWidth;
            b = obj.cardSpacing;

            if a > 0 && b > 0
                obj.diameter = 2 * a * b / (a + b);
                obj.area = a * b;
            else
                obj.diameter = 0;
                obj.area = 0;
            end
            obj.length = obj.cardHeight;
        end

        function dP = computeLinkPressureDrop(obj, mdot, fluid, P, T)
            % computeLinkPressureDrop  Developing-flow friction in rectangular channels.
            %
            %   dP = link.computeLinkPressureDrop(mdot, fluid, P, T)
            %
            %   Accounts for:
            %     1. Fully-developed friction (f_fd from Shah & London for
            %        rectangular ducts)
            %     2. Hydrodynamic entrance region (apparent friction factor
            %        increment using the Muzychka & Yovanovich correlation)
            %     3. Component losses (if attached)
            %
            %   The total flow is divided among (numCards - 1) parallel channels
            %   (assuming open ends) multiplied by obj.multiplier.

            arguments
                obj
                mdot    (1,1) double
                fluid
                P       (1,1) double
                T       (1,1) double
            end

            if abs(mdot) < 1e-30
                dP = 0;
                obj.pressureDrop = 0;
                obj.velocity = 0;
                obj.reynoldsNumber = 0;
                return
            end

            obj.updateGeometry();

            % Number of parallel channels
            nChannels = max(obj.numCards - 1, 1) * max(obj.multiplier, 1);

            mdotPerChannel = abs(mdot) / nChannels;

            % Fluid properties
            rho = fluid.density(P, T);
            mu  = fluid.viscosity(P, T);

            Dh = obj.diameter;
            Ac = obj.area;
            L  = obj.length;

            if Ac <= 0 || Dh <= 0
                dP = 0;
                obj.pressureDrop = 0;
                return
            end

            V  = mdotPerChannel / (rho * Ac);
            Re = rho * V * Dh / mu;

            obj.velocity = V;
            obj.reynoldsNumber = Re;

            % Aspect ratio (alpha = short side / long side, 0 < alpha <= 1)
            a = obj.cardWidth;
            b = obj.cardSpacing;
            alpha = min(a, b) / max(a, b);

            % --- Fully-developed friction factor (Shah & London) ---
            %   f_fd * Re = 96*(1 - 1.3553*alpha + 1.9467*alpha^2
            %               - 1.7012*alpha^3 + 0.9564*alpha^4 - 0.2537*alpha^5)
            %   for rectangular ducts. This gives the Fanning friction factor.
            fRe = 96 * (1 - 1.3553*alpha + 1.9467*alpha^2 ...
                          - 1.7012*alpha^3 + 0.9564*alpha^4 - 0.2537*alpha^5);

            if Re > 1
                f_fanning_fd = fRe / Re;
            else
                f_fanning_fd = fRe;  % limit for very low Re
            end

            % --- Apparent friction factor with entrance effects ---
            %   Dimensionless hydrodynamic entry length parameter:
            %   x+ = L / (Dh * Re)
            if Re > 1
                xPlus = L / (Dh * Re);
            else
                xPlus = L / Dh;
            end

            % Muzychka & Yovanovich (2009) developing flow model:
            %   f_app * Re = [ (3.44 / sqrt(x+))^2 + (f_fd * Re)^2 ]^0.5
            %
            % This blends the entrance region (3.44/sqrt(x+)) with
            % the fully-developed value.
            if xPlus > 0
                fRe_app = sqrt( (3.44 / sqrt(xPlus))^2 + fRe^2 );
            else
                fRe_app = fRe;
            end

            if Re > 1
                f_fanning_app = fRe_app / Re;
            else
                f_fanning_app = fRe_app;
            end

            % Darcy friction factor = 4 * Fanning friction factor
            f_darcy = 4 * f_fanning_app;

            % Transition to turbulent (Re > 2300): blend with Churchill
            if Re > 2300
                f_turb = StandardLink.churchillFrictionFactor(Re, 1e-6, Dh);
                % Smooth blending in transition zone [2300, 4000]
                if Re < 4000
                    sigma = (Re - 2300) / 1700;
                    f_darcy = (1 - sigma) * f_darcy + sigma * f_turb;
                else
                    f_darcy = f_turb;
                end
            end

            % Darcy-Weisbach pressure drop
            dynamicPressure = 0.5 * rho * V^2;
            dP_friction = f_darcy * (L / Dh) * dynamicPressure;

            % Component losses
            dP_component = 0;
            if ~isempty(obj.component) && isvalid(obj.component)
                if ismethod(obj.component, 'pressureLoss')
                    dP_component = obj.component.pressureLoss(mdotPerChannel, rho, V, ...
                        Dh, Ac, Re, P, T, fluid);
                elseif ismethod(obj.component, 'getLossFactor')
                    K = obj.component.getLossFactor(Re, Dh, Ac, ...
                        mdotPerChannel, rho, mu);
                    dP_component = K * dynamicPressure;
                end
            end

            dP_total = dP_friction + dP_component;
            dP = sign(mdot) * dP_total;
            obj.pressureDrop = dP;
        end

        function [a, b] = getLinearizedCoefficients(obj, mdot, fluid, P, T)
            % getLinearizedCoefficients  Numerical linearization.

            arguments
                obj
                mdot    (1,1) double
                fluid
                P       (1,1) double
                T       (1,1) double
            end

            dP0 = obj.computeLinkPressureDrop(mdot, fluid, P, T);

            eps_mdot = max(abs(mdot) * 1e-6, 1e-10);
            dP_plus  = obj.computeLinkPressureDrop(mdot + eps_mdot, fluid, P, T);

            a = (dP_plus - dP0) / eps_mdot;
            if a < 1e-12
                a = 1e-6;
            end

            b = dP0 - a * mdot;
            obj.pressureDrop = dP0;
        end

        function s = toStruct(obj)
            % toStruct  Serialize including card geometry.

            s = toStruct@FlowLink(obj);
            s.cardWidth   = obj.cardWidth;
            s.cardHeight  = obj.cardHeight;
            s.cardSpacing = obj.cardSpacing;
            s.numCards    = obj.numCards;
        end
    end
end
