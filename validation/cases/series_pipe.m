function result = series_pipe()
% SERIES_PIPE  Validation case: three pipes in series.
%
%   Builds a network of 3 standard links in series connecting two boundary
%   nodes (P1 = 102000 Pa, P4 = 101000 Pa) through two internal nodes.
%   All pipes have the same diameter (0.05 m) and roughness (1.5e-6 m).
%
%   Verifications:
%     1. Total pressure drop across all links equals the boundary
%        difference (1000 Pa).
%     2. Mass flow rate is equal in all three links (continuity).
%     3. Sum of individual link dP values equals the total dP.
%
%   Returns a struct with fields:
%     name    - 'series_pipe'
%     passed  - logical, true if all checks pass
%     maxErr  - maximum relative error across all checks
%     details - char, descriptive message

    result.name    = 'series_pipe';
    result.passed  = false;
    result.maxErr  = NaN;
    result.details = '';

    tolerance = 0.02;  % 2% relative tolerance

    try
        % ================================================================
        %  Build the network
        % ================================================================
        net = FlowNetwork();
        net.fluid = FluidDatabase.get('Air');

        % --- Nodes ---
        n1 = FlowNode('N1-Inlet');
        n1.isBoundary = true;
        n1.boundaryP  = 102000;
        n1.boundaryT  = 300;
        n1.pressure   = 102000;
        n1.temperature = 300;
        net.addNode(n1);

        n2 = FlowNode('N2-Mid1');
        n2.pressure    = 101667;
        n2.temperature = 300;
        net.addNode(n2);

        n3 = FlowNode('N3-Mid2');
        n3.pressure    = 101333;
        n3.temperature = 300;
        net.addNode(n3);

        n4 = FlowNode('N4-Outlet');
        n4.isBoundary = true;
        n4.boundaryP  = 101000;
        n4.boundaryT  = 300;
        n4.pressure   = 101000;
        n4.temperature = 300;
        net.addNode(n4);

        % --- Links ---
        L1 = StandardLink('Pipe1');
        L1.diameter  = 0.05;
        L1.length    = 2.0;
        L1.roughness = 1.5e-6;
        net.addLink(L1);
        net.connectPorts(L1.id, n1.id, n2.id);

        L2 = StandardLink('Pipe2');
        L2.diameter  = 0.05;
        L2.length    = 3.0;
        L2.roughness = 1.5e-6;
        net.addLink(L2);
        net.connectPorts(L2.id, n2.id, n3.id);

        L3 = StandardLink('Pipe3');
        L3.diameter  = 0.05;
        L3.length    = 2.0;
        L3.roughness = 1.5e-6;
        net.addLink(L3);
        net.connectPorts(L3.id, n3.id, n4.id);

        % ================================================================
        %  Solve
        % ================================================================
        settings = SolverSettings('maxIterations', 500, ...
                                  'convergenceTol', 1e-8, ...
                                  'verbosity', 0);
        solver = SteadySolver(net, settings);
        results = solver.solve();

        % ================================================================
        %  Extract results
        % ================================================================
        P1_solved = results.nodeP(n1.id);
        P4_solved = results.nodeP(n4.id);
        totalDP_boundary = P1_solved - P4_solved;

        mdot1 = results.linkMdot(L1.id);
        mdot2 = results.linkMdot(L2.id);
        mdot3 = results.linkMdot(L3.id);

        dP1 = results.linkDP(L1.id);
        dP2 = results.linkDP(L2.id);
        dP3 = results.linkDP(L3.id);
        sumDP = dP1 + dP2 + dP3;

        % ================================================================
        %  Verify
        % ================================================================
        errors = [];

        % Check 1: total dP = boundary difference (1000 Pa)
        expectedDP = 1000;
        errDP = abs(totalDP_boundary - expectedDP) / expectedDP;
        errors(end+1) = errDP;

        % Check 2: mass flow continuity (all links have equal mdot)
        mdotAvg = (abs(mdot1) + abs(mdot2) + abs(mdot3)) / 3;
        if mdotAvg > 1e-15
            errMdot12 = abs(abs(mdot1) - abs(mdot2)) / mdotAvg;
            errMdot23 = abs(abs(mdot2) - abs(mdot3)) / mdotAvg;
            errors(end+1) = errMdot12;
            errors(end+1) = errMdot23;
        else
            errors(end+1) = 1.0;
            errors(end+1) = 1.0;
        end

        % Check 3: sum of individual dP = total dP
        if abs(totalDP_boundary) > 0
            errSum = abs(sumDP - totalDP_boundary) / abs(totalDP_boundary);
            errors(end+1) = errSum;
        else
            errors(end+1) = 1.0;
        end

        % Check 4: mass flow is positive (flow goes from high P to low P)
        if mdot1 <= 0 || mdot2 <= 0 || mdot3 <= 0
            errors(end+1) = 1.0;
        end

        maxErr = max(errors);
        result.maxErr  = maxErr;
        result.passed  = (maxErr < tolerance) && solver.converged;
        result.details = sprintf(['dP_total=%.2f Pa (expected 1000), ' ...
            'mdot=[%.6f, %.6f, %.6f] kg/s, ' ...
            'link_dP=[%.2f, %.2f, %.2f] Pa, sum=%.2f Pa, ' ...
            'converged=%d'], ...
            totalDP_boundary, mdot1, mdot2, mdot3, ...
            dP1, dP2, dP3, sumDP, solver.converged);

    catch ME
        result.maxErr  = NaN;
        result.passed  = false;
        result.details = sprintf('ERROR: %s', ME.message);
    end
end
