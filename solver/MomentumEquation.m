classdef MomentumEquation
    % MomentumEquation  Momentum balance for individual links in a flow network.
    %
    %   Provides methods to compute the total pressure drop across a link,
    %   linearise the pressure-drop vs mass-flow relationship for iterative
    %   solvers, and invert the relationship (find mass flow from a given
    %   pressure drop).
    %
    %   All methods are ordinary (non-static) but carry no persistent state;
    %   the class can be instantiated once and reused for every link.
    %
    %   Example:
    %       meq = MomentumEquation();
    %       dP  = meq.computePressureDrop(link, fluid, P_up, T);
    %       [a, b] = meq.linearize(link, mdot, fluid, P, T);
    %       mdot   = meq.computeFlowRate(link, dP, fluid, P, T);

    methods
        function dP = computePressureDrop(obj, link, fluid, P_upstream, T) %#ok<INUSL>
            % COMPUTEPRESSUREDROP  Total pressure drop across a link.
            %
            %   dP = meq.computePressureDrop(link, fluid, P_upstream, T)
            %
            %   If the link carries a component, the component's own
            %   computePressureDrop method is called.  Otherwise a simple
            %   friction-based pipe loss is computed from the link geometry.
            %
            %   Inputs:
            %     link        - FlowLink handle
            %     fluid       - Fluid handle (or subclass)
            %     P_upstream  - upstream static pressure (Pa)
            %     T           - representative temperature (K)
            %
            %   Output:
            %     dP  - pressure drop (Pa), positive in the flow direction

            mdot = link.massFlowRate;   % current iterate

            if ~isempty(link.component)
                % Delegate to the component
                dP = link.component.computePressureDrop(mdot, fluid, P_upstream, T);
            else
                % Bare link: treat as a straight duct with Darcy friction
                dP = obj.bareLinkPressureDrop(link, mdot, fluid, P_upstream, T);
            end
        end

        function [a_coeff, b_coeff] = linearize(obj, link, mdot, fluid, P, T)
            % LINEARIZE  Return linearised momentum coefficients.
            %
            %   [a, b] = meq.linearize(link, mdot, fluid, P, T)
            %
            %   The pressure drop is approximated as:
            %       dP  ~=  a * mdot  +  b
            %
            %   Strategy:
            %     1. If the component provides getLinearizedCoefficients, use it.
            %     2. Otherwise, for turbulent-like dP (proportional to mdot^2)
            %        use the analytical derivative  d(dP)/d(mdot) = 2*dP/mdot.
            %     3. Fallback to central finite differences.
            %
            %   A minimum conductance clamp prevents singular matrices.

            if ~isempty(link.component) && ismethod(link.component, 'getLinearizedCoefficients')
                % --- Use component's own linearisation ---
                [a_coeff, b_coeff] = link.component.getLinearizedCoefficients(mdot, fluid, P, T);
            else
                % --- Analytical or finite-difference linearisation ---
                mdot0 = mdot;
                % Guard against zero flow
                mdot_safe = max(abs(mdot0), 1e-12) * sign(mdot0 + (mdot0 == 0) * 1e-12);

                if ~isempty(link.component)
                    dP0 = link.component.computePressureDrop(mdot_safe, fluid, P, T);
                else
                    dP0 = obj.bareLinkPressureDrop(link, mdot_safe, fluid, P, T);
                end

                % Try analytical derivative for quadratic-law (turbulent) losses
                % dP = K * mdot * |mdot|  =>  d(dP)/d(mdot) = 2*K*|mdot| = 2*dP/mdot
                if abs(mdot_safe) > 1e-10
                    a_analytical = 2.0 * dP0 / mdot_safe;

                    % Verify with a finite-difference check
                    delta = max(abs(mdot_safe) * 1e-5, 1e-10);
                    if ~isempty(link.component)
                        dP_plus  = link.component.computePressureDrop(mdot_safe + delta, fluid, P, T);
                        dP_minus = link.component.computePressureDrop(mdot_safe - delta, fluid, P, T);
                    else
                        dP_plus  = obj.bareLinkPressureDrop(link, mdot_safe + delta, fluid, P, T);
                        dP_minus = obj.bareLinkPressureDrop(link, mdot_safe - delta, fluid, P, T);
                    end
                    a_fd = (dP_plus - dP_minus) / (2 * delta);

                    % Use analytical if it agrees within 50 %, else use FD
                    if abs(a_analytical) > 0 && abs(a_fd - a_analytical) / abs(a_analytical) < 0.5
                        a_coeff = a_analytical;
                    else
                        a_coeff = a_fd;
                    end
                else
                    % Very low flow: pure finite difference
                    delta = 1e-8;
                    if ~isempty(link.component)
                        dP_plus  = link.component.computePressureDrop(delta, fluid, P, T);
                        dP_minus = link.component.computePressureDrop(-delta, fluid, P, T);
                    else
                        dP_plus  = obj.bareLinkPressureDrop(link, delta, fluid, P, T);
                        dP_minus = obj.bareLinkPressureDrop(link, -delta, fluid, P, T);
                    end
                    a_coeff = (dP_plus - dP_minus) / (2 * delta);
                    dP0 = 0;
                    mdot_safe = 0;
                end

                b_coeff = dP0 - a_coeff * mdot_safe;
            end

            % Clamp minimum |a| to prevent near-singular conductance
            minA = 1e-6;
            if abs(a_coeff) < minA
                a_coeff = minA * sign(a_coeff + (a_coeff == 0));
            end
        end

        function mdot = computeFlowRate(obj, link, dP, fluid, P, T)
            % COMPUTEFLOWRATE  Inverse momentum: find mdot given dP.
            %
            %   mdot = meq.computeFlowRate(link, dP, fluid, P, T)
            %
            %   Uses Newton-Raphson iteration to solve:
            %       F(mdot) = computePressureDrop(link, ..., mdot) - dP = 0
            %
            %   with the linearised coefficients as the Jacobian.

            % Initial guess from linearisation at a small flow rate
            mdot_init = 1e-3;
            [a0, b0] = obj.linearize(link, mdot_init, fluid, P, T);
            if abs(a0) > 1e-15
                mdot = (dP - b0) / a0;
            else
                mdot = mdot_init;
            end

            % Newton-Raphson iteration
            maxIter   = 30;
            tol       = 1e-8;
            for iter = 1:maxIter
                % Evaluate residual F = dP_computed - dP_target
                if ~isempty(link.component)
                    dP_cur = link.component.computePressureDrop(mdot, fluid, P, T);
                else
                    dP_cur = obj.bareLinkPressureDrop(link, mdot, fluid, P, T);
                end
                F = dP_cur - dP;

                if abs(F) < tol * max(abs(dP), 1)
                    return
                end

                % Jacobian from linearisation
                [a, ~] = obj.linearize(link, mdot, fluid, P, T);
                if abs(a) < 1e-15
                    a = 1e-6;
                end

                % Newton update
                mdot_new = mdot - F / a;

                % Damped update to prevent overshoot
                change = mdot_new - mdot;
                if abs(change) > 2 * abs(mdot) + 1e-6
                    change = sign(change) * (2 * abs(mdot) + 1e-6);
                end
                mdot = mdot + 0.8 * change;
            end

            % If we didn't converge, issue a warning
            warning('MomentumEquation:NotConverged', ...
                'computeFlowRate did not converge in %d iterations. Residual = %.4e', ...
                maxIter, abs(F));
        end
    end

    % -----------------------------------------------------------------
    %  Private helpers
    % -----------------------------------------------------------------
    methods (Access = private)
        function dP = bareLinkPressureDrop(~, link, mdot, fluid, P, T)
            % BARELINKPRESSUREDROP  Friction-based pressure drop for a bare link.
            %
            %   Models the link as a straight duct with diameter D and
            %   length L drawn from the link geometry.  Uses the Churchill
            %   (1977) friction factor for all flow regimes.

            % Extract geometry
            geom = link.geometry;
            D = 0.01;   % default 10 mm
            L = 1.0;    % default 1 m
            roughness = 0;

            if isstruct(geom)
                if isfield(geom, 'diameter') && ~isnan(geom.diameter) && geom.diameter > 0
                    D = geom.diameter;
                end
                if isfield(geom, 'length') && ~isnan(geom.length) && geom.length > 0
                    L = geom.length;
                end
                if isfield(geom, 'roughness') && ~isnan(geom.roughness) && geom.roughness >= 0
                    roughness = geom.roughness;
                end
            end

            A   = pi / 4 * D^2;
            rho = fluid.density(P, T);
            mu  = fluid.viscosity(T);

            % Reynolds number from mass flow
            Re = 4 * abs(mdot) / (pi * D * mu);
            Re = max(Re, 1e-6);  % avoid division by zero

            % Relative roughness
            eD = roughness / D;

            % Churchill friction factor (Darcy)
            f = MomentumEquation.churchillFriction(Re, eD);

            % Darcy-Weisbach:  dP = f * (L/D) * (rho * V^2 / 2)
            %                     = f * (L/D) * mdot^2 / (2 * rho * A^2)
            % Sign convention: positive dP means pressure drops in the flow direction
            dP = f * (L / D) * mdot * abs(mdot) / (2 * rho * A^2);
        end
    end

    % -----------------------------------------------------------------
    %  Static utilities
    % -----------------------------------------------------------------
    methods (Static, Access = private)
        function f = churchillFriction(Re, eD)
            % CHURCHILLFRICTION  Churchill (1977) Darcy friction factor.
            %   Valid across laminar, transitional, and turbulent regimes.

            if Re < 1
                f = 64;
                return
            end

            if Re <= 2300
                % Laminar
                f = 64 / Re;
                return
            end

            % Churchill correlation
            A_ch = (-2.457 * log((7/Re)^0.9 + 0.27 * eD))^16;
            B_ch = (37530 / Re)^16;
            f = 8 * ((8/Re)^12 + 1 / (A_ch + B_ch)^1.5)^(1/12);
        end
    end
end
