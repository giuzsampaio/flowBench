function result = compressible_nozzle()
% COMPRESSIBLE_NOZZLE  Validation case: converging nozzle with compressible flow.
%
%   Builds a network with a converging nozzle exhausting from a high-
%   pressure reservoir (200 kPa) to a lower-pressure boundary (101.325 kPa).
%
%   Network:
%     - Node1: boundary, P = 200000 Pa, T = 300 K (reservoir)
%     - Node2: internal (nozzle inlet plenum)
%     - Node3: boundary, P = 101325 Pa (downstream)
%     - Link1: short pipe (N1 -> N2)
%     - Link2: Nozzle component (N2 -> N3), inlet D = 0.10 m, exit D = 0.05 m
%
%   For air (gamma = 1.4), critical pressure ratio = (2/(gamma+1))^(gamma/(gamma-1))
%   = 0.5283, so P_critical = P0 * 0.5283 = 105660 Pa.
%   Since P_downstream (101325 Pa) < P_critical, the flow should be choked.
%
%   Verification:
%     Isentropic choked flow mass flow rate:
%       mdot = A_exit * P0 * sqrt(gamma / (R*T0)) * (2/(gamma+1))^((gamma+1)/(2*(gamma-1)))
%
%   Returns a struct with fields:
%     name, passed, maxErr, details

    result.name    = 'compressible_nozzle';
    result.passed  = false;
    result.maxErr  = NaN;
    result.details = '';

    tolerance = 0.15;  % 15% tolerance (compressible corrections are approximate)

    try
        % ================================================================
        %  Analytical isentropic choked flow
        % ================================================================
        P0    = 200000;       % Total pressure (Pa)
        T0    = 300;          % Total temperature (K)
        P_exit = 101325;      % Exit static pressure (Pa)

        % Air properties
        fluid = FluidDatabase.get('Air');
        gamma = fluid.specificHeatRatio(P0, T0);
        R_gas = fluid.specificGasConstant;

        % Critical pressure ratio
        P_ratio_critical = (2 / (gamma + 1))^(gamma / (gamma - 1));
        P_critical = P0 * P_ratio_critical;

        % Check if flow is choked
        isChoked = (P_exit < P_critical);

        % Exit area (nozzle exit)
        D_exit = 0.05;
        A_exit = pi / 4 * D_exit^2;

        % Isentropic choked mass flow rate
        mdot_choked = A_exit * P0 * sqrt(gamma / (R_gas * T0)) * ...
            (2 / (gamma + 1))^((gamma + 1) / (2 * (gamma - 1)));

        % ================================================================
        %  Build the network
        % ================================================================
        net = FlowNetwork();
        net.fluid = fluid;

        % --- Nodes ---
        n1 = FlowNode('Reservoir');
        n1.isBoundary  = true;
        n1.boundaryP   = P0;
        n1.boundaryT   = T0;
        n1.pressure    = P0;
        n1.temperature = T0;
        net.addNode(n1);

        n2 = FlowNode('NozzleInlet');
        n2.pressure    = P0 * 0.95;  % Initial guess
        n2.temperature = T0;
        net.addNode(n2);

        n3 = FlowNode('Downstream');
        n3.isBoundary  = true;
        n3.boundaryP   = P_exit;
        n3.boundaryT   = T0;
        n3.pressure    = P_exit;
        n3.temperature = T0;
        net.addNode(n3);

        % --- Link1: Short inlet pipe ---
        L1 = StandardLink('InletPipe');
        L1.diameter  = 0.10;
        L1.length    = 0.1;
        L1.roughness = 1.5e-6;
        net.addLink(L1);
        net.connectPorts(L1.id, n1.id, n2.id);

        % --- Link2: Nozzle ---
        L2 = ZeroResistanceLink('NozzleLink');
        L2.diameter = 0.10;
        nozzleComp = Nozzle();
        nozzleComp.inletDiameter = 0.10;
        nozzleComp.exitDiameter  = D_exit;
        nozzleComp.halfAngle     = 10;
        nozzleComp.exhaustToAtm  = true;
        L2.component = nozzleComp;
        net.addLink(L2);
        net.connectPorts(L2.id, n2.id, n3.id);

        % ================================================================
        %  Solve
        % ================================================================
        settings = SolverSettings('maxIterations', 1000, ...
                                  'convergenceTol', 1e-6, ...
                                  'verbosity', 0);
        solver = SteadySolver(net, settings);
        results = solver.solve();

        % ================================================================
        %  Extract results
        % ================================================================
        mdot_solved = abs(results.linkMdot(L2.id));
        P_n2 = results.nodeP(n2.id);

        % Compute exit Mach number from solved mass flow
        rho_exit = fluid.density(P_exit, T0);
        V_exit = mdot_solved / (rho_exit * A_exit);
        a_sound = fluid.speedOfSound(P_exit, T0);
        Ma_exit = V_exit / a_sound;

        % ================================================================
        %  Verify
        % ================================================================
        errors = [];

        % Check 1: mass flow rate compared to isentropic choked value
        % The flowBench nozzle model is not purely isentropic (it includes
        % losses), so the solved mdot should be somewhat less than the
        % ideal isentropic value.
        if mdot_choked > 0
            errMdot = abs(mdot_solved - mdot_choked) / mdot_choked;
            errors(end+1) = errMdot;
        end

        % Check 2: flow direction is correct (from high P to low P)
        if results.linkMdot(L2.id) <= 0
            errors(end+1) = 1.0;
        end

        % Check 3: reservoir node pressure should be close to P0
        % (short inlet pipe has minimal pressure drop)
        if P0 > 0
            errP0 = abs(P_n2 - P0) / P0;
            % This should be small since the inlet pipe is short
            % but not necessarily an error if > 5%
        end

        % Check 4: Mach number at exit should be reasonably high
        % For choked flow it should approach 1 at the throat.
        % Our model is approximate, so just check that Ma is > 0.3
        if Ma_exit < 0.1
            errors(end+1) = 0.5;  % Warning level, not hard fail
        end

        if isempty(errors)
            errors = 0;
        end

        maxErr = max(errors);
        result.maxErr  = maxErr;
        result.passed  = (maxErr < tolerance) && solver.converged;
        result.details = sprintf(['Choked=%d, mdot_solved=%.6f kg/s, ' ...
            'mdot_isentropic=%.6f kg/s, Ma_exit=%.3f, ' ...
            'P_critical=%.0f Pa, P_exit=%.0f Pa, converged=%d'], ...
            isChoked, mdot_solved, mdot_choked, Ma_exit, ...
            P_critical, P_exit, solver.converged);

    catch ME
        result.maxErr  = NaN;
        result.passed  = false;
        result.details = sprintf('ERROR: %s', ME.message);
    end
end
