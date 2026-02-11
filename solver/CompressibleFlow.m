classdef CompressibleFlow
    % CompressibleFlow  Static utility class for compressible-flow relations.
    %
    %   Provides isentropic relations, normal-shock relations, Fanno and
    %   Rayleigh flow parameters, choking detection, and Mach number
    %   computation.  All methods are static; the class is never instantiated.
    %
    %   Example:
    %       [T2, P2, rho2] = CompressibleFlow.isentropicRelations(T1, P1, rho1, gamma, M1, M2);
    %       M = CompressibleFlow.machNumber(mdot, A, P, T, fluid);
    %       choked = CompressibleFlow.isChoked(mdot, A, P, T, fluid);

    methods (Static)

        function [T2, P2, rho2] = isentropicRelations(T1, P1, rho1, gamma, M1, M2)
            % ISENTROPICRELATIONS  Compute state at Mach M2 from state at Mach M1.
            %
            %   [T2, P2, rho2] = CompressibleFlow.isentropicRelations(T1, P1, rho1, gamma, M1, M2)
            %
            %   Uses the isentropic total-condition relations:
            %     T0 / T = 1 + (gamma-1)/2 * M^2
            %     P0 / P = (T0/T)^(gamma/(gamma-1))
            %     rho0 / rho = (T0/T)^(1/(gamma-1))

            gm1 = gamma - 1;

            % Temperature ratios via total temperature
            T0_T1 = 1 + 0.5 * gm1 * M1^2;
            T0_T2 = 1 + 0.5 * gm1 * M2^2;
            T2 = T1 * T0_T1 / T0_T2;

            % Pressure
            P0_P1 = T0_T1^(gamma / gm1);
            P0_P2 = T0_T2^(gamma / gm1);
            P2 = P1 * P0_P1 / P0_P2;

            % Density
            rho0_rho1 = T0_T1^(1 / gm1);
            rho0_rho2 = T0_T2^(1 / gm1);
            rho2 = rho1 * rho0_rho1 / rho0_rho2;
        end

        function [P2_P1, T2_T1, rho2_rho1] = normalShock(M1, gamma)
            % NORMALSHOCK  Normal shock relations.
            %
            %   [P2_P1, T2_T1, rho2_rho1] = CompressibleFlow.normalShock(M1, gamma)
            %
            %   Computes the static-property ratios across a normal shock
            %   for an upstream Mach number M1 >= 1.

            if M1 < 1
                warning('CompressibleFlow:SubsonicShock', ...
                    'Normal shock requires M1 >= 1. Got M1 = %.4f.', M1);
            end

            gm1 = gamma - 1;
            gp1 = gamma + 1;

            % Pressure ratio: P2/P1 = 1 + 2*gamma/(gamma+1) * (M1^2 - 1)
            P2_P1 = 1 + 2 * gamma / gp1 * (M1^2 - 1);

            % Density ratio: rho2/rho1 = (gamma+1)*M1^2 / (2 + (gamma-1)*M1^2)
            rho2_rho1 = gp1 * M1^2 / (2 + gm1 * M1^2);

            % Temperature ratio: T2/T1 = P2/P1 * (1/rho2_rho1)
            T2_T1 = P2_P1 / rho2_rho1;
        end

        function M = machFromAreaRatio(A_Astar, gamma, subsonic)
            % MACHFROMAREARATIO  Mach number from area ratio A/A*.
            %
            %   M = CompressibleFlow.machFromAreaRatio(A_Astar, gamma, subsonic)
            %
            %   subsonic = true  -> returns the subsonic solution (M < 1)
            %   subsonic = false -> returns the supersonic solution (M > 1)
            %
            %   Solves the isentropic area-Mach relation using Newton-Raphson:
            %     (A/A*)^2 = (1/M^2) * [2/(gamma+1) * (1 + (gamma-1)/2 * M^2)]^((gamma+1)/(gamma-1))

            if nargin < 3
                subsonic = true;
            end

            if A_Astar < 1.0
                warning('CompressibleFlow:InvalidAreaRatio', ...
                    'Area ratio A/A* must be >= 1. Got %.6f.', A_Astar);
                M = 1.0;
                return
            end

            if abs(A_Astar - 1.0) < 1e-12
                M = 1.0;
                return
            end

            gm1 = gamma - 1;
            gp1 = gamma + 1;
            exponent = gp1 / gm1;

            % Target function: f(M) = (A/A*)^2 - g(M)
            %   where g(M) = (1/M^2) * [2/gp1 * (1 + gm1/2 * M^2)]^exponent
            targetSq = A_Astar^2;

            gFunc = @(M) (1/M^2) * (2/gp1 * (1 + 0.5*gm1*M^2))^exponent;

            % Initial guess
            if subsonic
                M = 0.5;
            else
                M = 1.5 + (A_Astar - 1.0);
            end

            % Newton-Raphson with numerical derivative
            for iter = 1:100
                gVal = gFunc(M);
                F = gVal - targetSq;

                if abs(F) < 1e-12 * targetSq
                    break
                end

                % Numerical derivative
                dM = max(abs(M) * 1e-7, 1e-10);
                dF = (gFunc(M + dM) - gFunc(M - dM)) / (2 * dM);

                if abs(dF) < 1e-30
                    break
                end

                delta = -F / dF;

                % Damping to keep M > 0 and on correct branch
                if subsonic
                    M_new = M + delta;
                    M_new = max(M_new, 1e-4);
                    M_new = min(M_new, 1.0 - 1e-10);
                else
                    M_new = M + delta;
                    M_new = max(M_new, 1.0 + 1e-10);
                end
                M = M_new;
            end
        end

        function fLstar_D = fannoParameter(M, gamma)
            % FANNOPARAMETER  Compute the Fanno-flow parameter 4fL*/D.
            %
            %   fLstar_D = CompressibleFlow.fannoParameter(M, gamma)
            %
            %   4fL*/D = (1 - M^2) / (gamma * M^2) + ...
            %            (gamma+1)/(2*gamma) * ln[(gamma+1)*M^2 / (2 + (gamma-1)*M^2)]

            if abs(M) < 1e-12
                fLstar_D = Inf;
                return
            end

            gm1 = gamma - 1;
            gp1 = gamma + 1;

            term1 = (1 - M^2) / (gamma * M^2);
            term2 = gp1 / (2 * gamma) * log(gp1 * M^2 / (2 + gm1 * M^2));

            fLstar_D = term1 + term2;
        end

        function M_exit = fannoFlow(M_inlet, fLD, gamma)
            % FANNOFLOW  Solve Fanno flow for exit Mach number.
            %
            %   M_exit = CompressibleFlow.fannoFlow(M_inlet, fLD, gamma)
            %
            %   Given inlet Mach and friction parameter 4fL/D, find exit Mach.
            %   Uses the relation:
            %     4fL/D = fannoParameter(M_inlet) - fannoParameter(M_exit)
            %
            %   For subsonic inlet, exit Mach is between M_inlet and 1.
            %   For supersonic inlet, exit Mach is between 1 and M_inlet.

            fLstar_inlet = CompressibleFlow.fannoParameter(M_inlet, gamma);
            fLstar_exit  = fLstar_inlet - fLD;

            if fLstar_exit < 0
                % Flow is choked: exit Mach = 1
                M_exit = 1.0;
                return
            end

            % Determine search bracket
            if M_inlet < 1.0
                % Subsonic: M_exit in (M_inlet, 1]
                M_lo = M_inlet;
                M_hi = 1.0 - 1e-10;
            else
                % Supersonic: M_exit in (1, M_inlet]
                M_lo = 1.0 + 1e-10;
                M_hi = M_inlet;
            end

            % Bisection to find M_exit such that fannoParameter(M_exit) = fLstar_exit
            for iter = 1:100
                M_mid = 0.5 * (M_lo + M_hi);
                fL_mid = CompressibleFlow.fannoParameter(M_mid, gamma);
                residual = fL_mid - fLstar_exit;

                if abs(residual) < 1e-10
                    M_exit = M_mid;
                    return
                end

                if M_inlet < 1.0
                    % Subsonic: fannoParameter decreases as M increases toward 1
                    if residual > 0
                        M_lo = M_mid;
                    else
                        M_hi = M_mid;
                    end
                else
                    % Supersonic: fannoParameter decreases as M decreases toward 1
                    if residual > 0
                        M_hi = M_mid;
                    else
                        M_lo = M_mid;
                    end
                end
            end

            M_exit = 0.5 * (M_lo + M_hi);
        end

        function T0_T0star = rayleighParameter(M, gamma)
            % RAYLEIGHPARAMETER  Compute the Rayleigh-flow temperature ratio T0/T0*.
            %
            %   T0_T0star = CompressibleFlow.rayleighParameter(M, gamma)
            %
            %   T0/T0* = 2*(gamma+1)*M^2 / (1+gamma*M^2)^2 * (1 + (gamma-1)/2 * M^2)

            gm1 = gamma - 1;
            gp1 = gamma + 1;

            numerator   = 2 * gp1 * M^2 * (1 + 0.5 * gm1 * M^2);
            denominator = (1 + gamma * M^2)^2;

            if denominator < 1e-30
                T0_T0star = 0;
                return
            end

            T0_T0star = numerator / denominator;
        end

        function choked = isChoked(mdot, A, P, T, fluid)
            % ISCHOKED  Return true if the flow is at or above sonic conditions.
            %
            %   choked = CompressibleFlow.isChoked(mdot, A, P, T, fluid)
            %
            %   Compares the actual mass flow to the maximum (choked) mass
            %   flow for the given stagnation conditions.

            mdot_max = CompressibleFlow.chokedMassFlow(A, P, T, fluid);
            choked = abs(mdot) >= (mdot_max * 0.999);
        end

        function mdot_max = chokedMassFlow(A, P0, T0, fluid)
            % CHOKEDMASSFLOW  Maximum mass flow rate for choked conditions.
            %
            %   mdot_max = CompressibleFlow.chokedMassFlow(A, P0, T0, fluid)
            %
            %   mdot_max = A * P0 * sqrt(gamma / (R * T0)) * ...
            %              [2 / (gamma+1)]^((gamma+1) / (2*(gamma-1)))
            %
            %   P0, T0 are stagnation (total) conditions.

            gamma = fluid.specificHeatRatio(P0, T0);
            R     = fluid.specificGasConstant;

            gm1 = gamma - 1;
            gp1 = gamma + 1;

            % Choked mass flow formula
            mdot_max = A * P0 * sqrt(gamma / (R * T0)) * ...
                       (2 / gp1)^(gp1 / (2 * gm1));
        end

        function M = machNumber(mdot, A, P, T, fluid)
            % MACHNUMBER  Compute Mach number from flow conditions.
            %
            %   M = CompressibleFlow.machNumber(mdot, A, P, T, fluid)
            %
            %   Computes the velocity from continuity (V = mdot / (rho*A))
            %   and divides by the speed of sound.

            rho = fluid.density(P, T);
            a   = fluid.speedOfSound(P, T);

            if A < 1e-30 || rho < 1e-30
                M = 0;
                return
            end

            V = abs(mdot) / (rho * A);
            M = V / a;
        end

    end
end
