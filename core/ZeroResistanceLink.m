classdef ZeroResistanceLink < FlowLink
    % ZeroResistanceLink  Logical link with zero friction (dP = 0).
    %
    %   A ZeroResistanceLink connects two nodes with no inherent
    %   flow resistance.  If a component is attached, only the component
    %   losses are applied.  This is useful for logical connections,
    %   junctions, and places where a component (e.g., a valve, fan)
    %   sits without any associated duct.
    %
    %   Example:
    %       lnk = ZeroResistanceLink('Junction');
    %       lnk.component = myValve;
    %       dP = lnk.computeLinkPressureDrop(0.05, fluid, 101325, 300);

    methods
        function obj = ZeroResistanceLink(name)
            % ZeroResistanceLink  Construct a zero-resistance link.

            obj@FlowLink();
            obj.type = 'ZeroResistance';
            obj.length = 0;
            obj.roughness = 0;
            if nargin >= 1 && ~isempty(name)
                obj.name = name;
            end
        end

        function dP = computeLinkPressureDrop(obj, mdot, fluid, P, T)
            % computeLinkPressureDrop  Returns component loss only (zero friction).
            %
            %   dP = link.computeLinkPressureDrop(mdot, fluid, P, T)
            %
            %   Friction loss is identically zero.  Component losses are
            %   applied if a component is attached.

            arguments
                obj
                mdot    (1,1) double
                fluid
                P       (1,1) double
                T       (1,1) double
            end

            % Handle zero flow
            if abs(mdot) < 1e-30
                dP = 0;
                obj.pressureDrop = 0;
                obj.velocity = 0;
                obj.reynoldsNumber = 0;
                return
            end

            obj.computeArea();

            mdotEff = abs(mdot) / max(obj.multiplier, 1);

            % Fluid properties
            rho = fluid.density(P, T);
            mu  = fluid.viscosity(P, T);

            % Velocity (for component loss evaluation)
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

            % Component losses only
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

            dP = sign(mdot) * dP_component;
            obj.pressureDrop = dP;
        end

        function [a, b] = getLinearizedCoefficients(obj, mdot, fluid, P, T)
            % getLinearizedCoefficients  Linearize dP = a*mdot + b.
            %
            %   For a zero-resistance link with no component, a ~ 0 and
            %   b ~ 0.  With a component attached, numerical linearization
            %   is used.

            arguments
                obj
                mdot    (1,1) double
                fluid
                P       (1,1) double
                T       (1,1) double
            end

            if isempty(obj.component)
                % Pure zero resistance: dP = 0 for all mdot
                % Use a very small conductance to avoid singularity
                a = 1e-8;
                b = 0;
                return
            end

            % Numerical linearization (same approach as StandardLink)
            dP0 = obj.computeLinkPressureDrop(mdot, fluid, P, T);

            eps_mdot = max(abs(mdot) * 1e-6, 1e-10);
            dP_plus  = obj.computeLinkPressureDrop(mdot + eps_mdot, fluid, P, T);

            a = (dP_plus - dP0) / eps_mdot;
            if a < 1e-12
                a = 1e-8;
            end

            b = dP0 - a * mdot;
            obj.pressureDrop = dP0;
        end

        function s = toStruct(obj)
            s = toStruct@FlowLink(obj);
        end
    end
end
