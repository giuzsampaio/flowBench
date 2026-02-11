classdef UserDefinedLink < FlowLink
    % UserDefinedLink  Link with a user-supplied dP = f(mdot) correlation.
    %
    %   Uses a Correlation object to compute pressure drop as a function
    %   of mass flow rate.  The correlation maps |mdot| -> |dP|, and the
    %   sign follows the flow direction.  Component losses are added on
    %   top if a component is attached.
    %
    %   Example:
    %       c = Correlation('polynomial', 'coefficients', [0, 100, 5000]);
    %       lnk = UserDefinedLink('Custom');
    %       lnk.correlation = c;
    %       dP = lnk.computeLinkPressureDrop(0.02, fluid, 101325, 300);

    properties
        correlation     % Correlation object (value class)
    end

    methods
        function obj = UserDefinedLink(name)
            % UserDefinedLink  Construct a user-defined link.

            obj@FlowLink();
            obj.type = 'UserDefined';
            obj.correlation = Correlation('polynomial', 'coefficients', 0);
            if nargin >= 1 && ~isempty(name)
                obj.name = name;
            end
        end

        function dP = computeLinkPressureDrop(obj, mdot, fluid, P, T)
            % computeLinkPressureDrop  Evaluate correlation + component losses.
            %
            %   dP = link.computeLinkPressureDrop(mdot, fluid, P, T)
            %
            %   The correlation is evaluated at |mdot| (or |mdot/multiplier|).
            %   The result is treated as |dP| (always positive for positive
            %   flow) and the sign is then applied.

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

            obj.computeArea();

            mdotEff = abs(mdot) / max(obj.multiplier, 1);

            % Evaluate user-defined correlation: dP = f(mdot)
            dP_corr = abs(obj.correlation.evaluate(mdotEff));

            % Fluid properties for velocity and Re
            rho = fluid.density(P, T);
            mu  = fluid.viscosity(P, T);

            if obj.area > 0
                V = mdotEff / (rho * obj.area);
            else
                V = 0;
            end

            Re = 0;
            if obj.diameter > 0 && mu > 0
                Re = rho * V * obj.diameter / mu;
            end

            obj.velocity = V;
            obj.reynoldsNumber = Re;

            % Component losses (if attached)
            dP_component = 0;
            if ~isempty(obj.component) && isvalid(obj.component)
                if ismethod(obj.component, 'pressureLoss')
                    dP_component = obj.component.pressureLoss(mdotEff, rho, V, ...
                        obj.diameter, obj.area, Re, P, T, fluid);
                elseif ismethod(obj.component, 'getLossFactor')
                    K = obj.component.getLossFactor(Re, obj.diameter, ...
                        obj.area, mdotEff, rho, mu);
                    dP_component = K * 0.5 * rho * V^2;
                end
            end

            dP_total = dP_corr + dP_component;
            dP = sign(mdot) * dP_total;
            obj.pressureDrop = dP;
        end

        function [a, b] = getLinearizedCoefficients(obj, mdot, fluid, P, T)
            % getLinearizedCoefficients  Numerical linearization dP = a*mdot + b.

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
            % toStruct  Serialize including the correlation.

            s = toStruct@FlowLink(obj);
            if ~isempty(obj.correlation)
                s.correlation = obj.correlation.toStruct();
            else
                s.correlation = [];
            end
        end
    end
end
