classdef StandardLink < FlowLink
    % StandardLink  Pipe/duct link with friction losses (Darcy-Weisbach).
    %
    %   Uses the Churchill correlation for the friction factor, which
    %   covers laminar, transitional, and fully turbulent regimes in a
    %   single equation.  Component losses (K-factors) from an attached
    %   component are added on top.
    %
    %   Example:
    %       lnk = StandardLink('Pipe-1');
    %       lnk.diameter  = 0.05;   % m
    %       lnk.length    = 2.0;    % m
    %       lnk.roughness = 4.5e-5; % m
    %       dP = lnk.computeLinkPressureDrop(0.05, fluid, 101325, 300);

    methods
        function obj = StandardLink(name)
            % StandardLink  Construct a standard (pipe/duct) link.

            obj@FlowLink();
            obj.type = 'Standard';
            if nargin >= 1 && ~isempty(name)
                obj.name = name;
            end
        end

        function dP = computeLinkPressureDrop(obj, mdot, fluid, P, T)
            % computeLinkPressureDrop  Friction + component losses.
            %
            %   dP = link.computeLinkPressureDrop(mdot, fluid, P, T)
            %
            %   Uses Darcy-Weisbach: dP_friction = f * (L/D) * (rho*V^2/2)
            %   Plus component K-losses:   dP_comp = K * (rho*V^2/2)
            %
            %   The friction factor f is computed using the Churchill (1977)
            %   correlation, valid for all flow regimes.

            arguments
                obj
                mdot    (1,1) double
                fluid                       % Fluid handle — must have density(), viscosity()
                P       (1,1) double
                T       (1,1) double
            end

            % Handle zero flow
            if abs(mdot) < 1e-30
                dP = 0;
                return
            end

            obj.computeArea();

            % Effective flow rate per parallel path
            mdotEff = abs(mdot) / max(obj.multiplier, 1);

            % Fluid properties at upstream conditions
            rho = fluid.density(P, T);
            mu  = fluid.viscosity(P, T);

            % Bulk velocity
            V = mdotEff / (rho * obj.area);

            % Reynolds number
            Re = rho * V * obj.diameter / mu;
            obj.reynoldsNumber = Re;
            obj.velocity = V;

            % Friction factor via Churchill correlation
            f = StandardLink.churchillFrictionFactor(Re, obj.roughness, obj.diameter);

            % Darcy-Weisbach friction pressure drop
            dynamicPressure = 0.5 * rho * V^2;
            dP_friction = f * (obj.length / obj.diameter) * dynamicPressure;

            % Component losses (if attached)
            dP_component = 0;
            if ~isempty(obj.component) && isvalid(obj.component)
                if ismethod(obj.component, 'pressureLoss')
                    dP_component = obj.component.pressureLoss(mdotEff, rho, V, ...
                        obj.diameter, obj.area, Re, P, T, fluid);
                elseif ismethod(obj.component, 'getLossFactor')
                    K = obj.component.getLossFactor(Re, obj.diameter, ...
                        obj.area, mdotEff, rho, mu);
                    dP_component = K * dynamicPressure;
                end
            end

            % Total pressure drop (positive means loss in flow direction)
            dP_total = dP_friction + dP_component;

            % Apply sign: positive mdot => positive dP (loss from->to)
            dP = sign(mdot) * dP_total;

            obj.pressureDrop = dP;
        end

        function [a, b] = getLinearizedCoefficients(obj, mdot, fluid, P, T)
            % getLinearizedCoefficients  Linearize dP = a*mdot + b.
            %
            %   [a, b] = link.getLinearizedCoefficients(mdot, fluid, P, T)
            %
            %   Uses numerical differentiation around the operating point.
            %   dP ~ dP0 + (d(dP)/d(mdot)) * (mdot - mdot0)
            %   Rearranged: dP ~ a*mdot + b
            %   where  a = d(dP)/d(mdot),  b = dP0 - a*mdot0

            arguments
                obj
                mdot    (1,1) double
                fluid
                P       (1,1) double
                T       (1,1) double
            end

            % Current operating point
            dP0 = obj.computeLinkPressureDrop(mdot, fluid, P, T);

            % Perturbation for numerical derivative
            eps_mdot = max(abs(mdot) * 1e-6, 1e-10);
            dP_plus  = obj.computeLinkPressureDrop(mdot + eps_mdot, fluid, P, T);

            % Derivative d(dP)/d(mdot)
            a = (dP_plus - dP0) / eps_mdot;

            % Ensure a is positive for stability (conductance must be > 0)
            if a < 1e-12
                % Use a minimum conductance to avoid singularity
                a = 1e-6;
            end

            % Intercept
            b = dP0 - a * mdot;

            % Restore pressureDrop to the value at the actual operating point
            obj.pressureDrop = dP0;
        end

        function s = toStruct(obj)
            % toStruct  Serialize (calls base class and adds nothing extra).

            s = toStruct@FlowLink(obj);
        end
    end

    methods (Static)
        function f = churchillFrictionFactor(Re, roughness, diameter)
            % churchillFrictionFactor  Churchill (1977) friction factor.
            %
            %   f = churchillFrictionFactor(Re, roughness, diameter)
            %
            %   Valid for all regimes: laminar, transitional, turbulent.
            %   Returns the Darcy friction factor.
            %
            %   Reference: S. W. Churchill, "Friction factor equation spans
            %   all fluid-flow regimes", Chemical Engineering, 1977.

            if Re < 1
                % Stokes flow limit
                f = 64;
                return
            end

            % Relative roughness
            epsD = roughness / diameter;

            % Churchill's sub-expressions
            A_term = (-2.457 * log( (7/Re)^0.9 + 0.27 * epsD ))^16;
            B_term = (37530 / Re)^16;

            % Churchill equation (Darcy friction factor)
            f = 8 * ( (8/Re)^12 + 1 / (A_term + B_term)^1.5 )^(1/12);

            % Clamp to reasonable range
            f = max(f, 1e-8);
            f = min(f, 10);
        end

        function f = colebrookWhite(Re, roughness, diameter)
            % colebrookWhite  Iterative Colebrook-White for turbulent flow.
            %
            %   f = colebrookWhite(Re, roughness, diameter)
            %
            %   Uses the Swamee-Jain initial guess followed by
            %   fixed-point iteration. Returns Darcy friction factor.

            epsD = roughness / diameter;

            if Re < 2300
                % Laminar
                f = 64 / Re;
                return
            end

            % Swamee-Jain initial guess
            f = 0.25 / ( log10(epsD/3.7 + 5.74/Re^0.9) )^2;

            % Fixed-point iteration (Colebrook-White)
            for iter = 1:50
                rhs = -2.0 * log10( epsD/3.7 + 2.51/(Re * sqrt(f)) );
                f_new = 1 / rhs^2;
                if abs(f_new - f) < 1e-10
                    break
                end
                f = f_new;
            end

            f = max(f, 1e-8);
        end
    end
end
