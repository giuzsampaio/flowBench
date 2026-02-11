classdef SpecifiedFlowLink < FlowLink
    % SpecifiedFlowLink  Link with a user-specified fixed mass flow rate.
    %
    %   The mass flow rate through this link is held constant at the
    %   specified value.  The pressure drop is whatever is required to
    %   maintain that flow rate and is back-calculated by the solver
    %   (it acts as a dependent variable).
    %
    %   This link type is useful for modeling known flow injections/
    %   extractions, calibrated flow sources, or imposed boundary
    %   conditions on flow rate rather than pressure.
    %
    %   Example:
    %       lnk = SpecifiedFlowLink('Cooling-Supply');
    %       lnk.specifiedMassFlowRate = 0.05;  % kg/s
    %       % Solver will determine the pressure drop

    properties
        specifiedMassFlowRate   (1,1) double = 0    % Fixed mass flow rate (kg/s)
    end

    methods
        function obj = SpecifiedFlowLink(name)
            % SpecifiedFlowLink  Construct a specified-flow link.

            obj@FlowLink();
            obj.type = 'SpecifiedFlow';
            if nargin >= 1 && ~isempty(name)
                obj.name = name;
            end
        end

        function dP = computeLinkPressureDrop(obj, mdot, fluid, P, T)
            % computeLinkPressureDrop  Returns a residual-based pseudo pressure drop.
            %
            %   For a specified-flow link the actual mdot is forced to equal
            %   specifiedMassFlowRate.  This method computes the "pressure
            %   drop" as the residual penalty that drives the solver toward
            %   the target flow rate.
            %
            %   dP = K_penalty * (mdot - specifiedMassFlowRate)
            %
            %   where K_penalty is a large stiffness that acts as a
            %   Lagrange-multiplier-like enforcement.  The actual pressure
            %   drop across this link is determined by the network solution.

            arguments
                obj
                mdot    (1,1) double
                fluid
                P       (1,1) double
                T       (1,1) double
            end

            obj.computeArea();

            % Fluid properties for bookkeeping
            rho = fluid.density(P, T);
            mu  = fluid.viscosity(P, T);

            mdotSpec = obj.specifiedMassFlowRate;
            mdotEff  = abs(mdotSpec) / max(obj.multiplier, 1);

            if obj.area > 0 && rho > 0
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
            obj.massFlowRate = mdotSpec;

            % Component losses at specified flow rate (informational)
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

            % Penalty stiffness: large coefficient to enforce mdot = mdotSpec
            % Scaled relative to typical system pressures
            K_penalty = 1e6;

            % Residual: drives mdot toward specifiedMassFlowRate
            dP = K_penalty * (mdot - mdotSpec) + sign(mdotSpec) * dP_component;
            obj.pressureDrop = dP;
        end

        function [a, b] = getLinearizedCoefficients(obj, mdot, fluid, P, T) %#ok<INUSD>
            % getLinearizedCoefficients  Linearized form for the solver.
            %
            %   The specified-flow link behaves as:
            %     dP = K_penalty * mdot - K_penalty * mdotSpec
            %   so a = K_penalty, b = -K_penalty * mdotSpec + component_dP

            arguments
                obj
                mdot    (1,1) double
                fluid
                P       (1,1) double
                T       (1,1) double
            end

            K_penalty = 1e6;
            mdotSpec  = obj.specifiedMassFlowRate;

            % Component loss at specified flow (constant offset)
            dP_component = 0;
            if ~isempty(obj.component) && isvalid(obj.component)
                obj.computeArea();
                rho = fluid.density(P, T);
                mu  = fluid.viscosity(P, T);
                mdotEff = abs(mdotSpec) / max(obj.multiplier, 1);
                if obj.area > 0 && rho > 0
                    V = mdotEff / (rho * obj.area);
                else
                    V = 0;
                end
                Re = 0;
                if obj.diameter > 0 && mu > 0
                    Re = rho * V * obj.diameter / mu;
                end

                if ismethod(obj.component, 'pressureLoss')
                    dP_component = obj.component.pressureLoss(mdotEff, rho, V, ...
                        obj.diameter, obj.area, Re, P, T, fluid);
                elseif ismethod(obj.component, 'getLossFactor')
                    K = obj.component.getLossFactor(Re, obj.diameter, ...
                        obj.area, mdotEff, rho, mu);
                    dP_component = K * 0.5 * rho * V^2;
                end
            end

            a = K_penalty;
            b = -K_penalty * mdotSpec + sign(mdotSpec) * dP_component;
        end

        function s = toStruct(obj)
            % toStruct  Serialize including the specified flow rate.

            s = toStruct@FlowLink(obj);
            s.specifiedMassFlowRate = obj.specifiedMassFlowRate;
        end
    end
end
