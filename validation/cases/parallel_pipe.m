function result = parallel_pipe()
% PARALLEL_PIPE  Validation case: two parallel paths with different diameters.
%
%   Builds a network with two parallel paths between two junction nodes.
%   Path A: diameter = 0.04 m, length = 5 m
%   Path B: diameter = 0.06 m, length = 5 m
%   Boundary conditions: P1 = 101500 Pa, P4 = 101000 Pa.
%
%   Verifications:
%     1. Total mass flow = sum of path A and path B mass flows.
%     2. Pressure drop across path A equals pressure drop across path B
%        (parallel paths must have identical dP).
%     3. Flow split ratio approximates analytical scaling:
%        mdot_A/mdot_B ~ (D_A/D_B)^(5/2) for fully turbulent flow.
%
%   Returns a struct with fields:
%     name, passed, maxErr, details

    result.name    = 'parallel_pipe';
    result.passed  = false;
    result.maxErr  = NaN;
    result.details = '';

    tolerance = 0.05;  % 5% relative tolerance

    try
        % ================================================================
        %  Build the network
        % ================================================================
        net = FlowNetwork();
        net.fluid = FluidDatabase.get('Air');

        % --- Nodes ---
        n1 = FlowNode('N1-Source');
        n1.isBoundary = true;
        n1.boundaryP  = 101500;
        n1.boundaryT  = 300;
        n1.pressure   = 101500;
        n1.temperature = 300;
        net.addNode(n1);

        n2 = FlowNode('N2-JunctionIn');
        n2.pressure    = 101400;
        n2.temperature = 300;
        net.addNode(n2);

        n3 = FlowNode('N3-JunctionOut');
        n3.pressure    = 101100;
        n3.temperature = 300;
        net.addNode(n3);

        n4 = FlowNode('N4-Sink');
        n4.isBoundary = true;
        n4.boundaryP  = 101000;
        n4.boundaryT  = 300;
        n4.pressure   = 101000;
        n4.temperature = 300;
        net.addNode(n4);

        % --- Links ---
        % Link 1: short connector (zero resistance) N1 -> N2
        Lc1 = ZeroResistanceLink('Connector1');
        Lc1.diameter = 0.08;
        net.addLink(Lc1);
        net.connectPorts(Lc1.id, n1.id, n2.id);

        % Link A: N2 -> N3 (path A, smaller diameter)
        LA = StandardLink('PathA');
        LA.diameter  = 0.04;
        LA.length    = 5.0;
        LA.roughness = 1.5e-6;
        net.addLink(LA);
        net.connectPorts(LA.id, n2.id, n3.id);

        % Link B: N2 -> N3 (path B, larger diameter)
        LB = StandardLink('PathB');
        LB.diameter  = 0.06;
        LB.length    = 5.0;
        LB.roughness = 1.5e-6;
        net.addLink(LB);
        net.connectPorts(LB.id, n2.id, n3.id);

        % Link 4: short connector (zero resistance) N3 -> N4
        Lc2 = ZeroResistanceLink('Connector2');
        Lc2.diameter = 0.08;
        net.addLink(Lc2);
        net.connectPorts(Lc2.id, n3.id, n4.id);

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
        mdot_total_in  = results.linkMdot(Lc1.id);
        mdot_total_out = results.linkMdot(Lc2.id);
        mdot_A = results.linkMdot(LA.id);
        mdot_B = results.linkMdot(LB.id);

        P_n2 = results.nodeP(n2.id);
        P_n3 = results.nodeP(n3.id);
        dP_A = results.linkDP(LA.id);
        dP_B = results.linkDP(LB.id);
        dP_parallel = P_n2 - P_n3;

        % ================================================================
        %  Verify
        % ================================================================
        errors = [];

        % Check 1: mass conservation
        % Total mdot through connector = sum of parallel paths
        mdotSum = abs(mdot_A) + abs(mdot_B);
        if mdotSum > 1e-15
            errCont = abs(abs(mdot_total_in) - mdotSum) / mdotSum;
            errors(end+1) = errCont;
        else
            errors(end+1) = 1.0;
        end

        % Check 2: equal dP across parallel paths
        if abs(dP_parallel) > 0
            errDPmatch = abs(dP_A - dP_B) / abs(dP_parallel);
            errors(end+1) = errDPmatch;
        else
            errors(end+1) = 1.0;
        end

        % Check 3: flow split ratio
        % For fully turbulent Darcy-Weisbach in pipes of equal length and
        % roughness: dP ~ f * L/D * rho*V^2/2 ~ mdot^2 / (D^5)
        % (using V = mdot/(rho*A), A ~ D^2, and f ~ const for fully turbulent)
        % So mdot ~ D^(5/2) for equal dP.
        % Expected ratio: mdot_A / mdot_B = (D_A / D_B)^(5/2)
        D_A = 0.04;
        D_B = 0.06;
        expectedRatio = (D_A / D_B)^(5/2);
        if abs(mdot_B) > 1e-15
            actualRatio = abs(mdot_A) / abs(mdot_B);
            errRatio = abs(actualRatio - expectedRatio) / expectedRatio;
            errors(end+1) = errRatio;
        else
            errors(end+1) = 1.0;
        end

        maxErr = max(errors);
        result.maxErr  = maxErr;
        result.passed  = (maxErr < tolerance) && solver.converged;
        result.details = sprintf(['mdot_A=%.6f, mdot_B=%.6f kg/s, ' ...
            'ratio=%.4f (expected %.4f), ' ...
            'dP_A=%.2f, dP_B=%.2f Pa, ' ...
            'converged=%d'], ...
            abs(mdot_A), abs(mdot_B), ...
            abs(mdot_A)/max(abs(mdot_B), 1e-15), expectedRatio, ...
            dP_A, dP_B, solver.converged);

    catch ME
        result.maxErr  = NaN;
        result.passed  = false;
        result.details = sprintf('ERROR: %s', ME.message);
    end
end
