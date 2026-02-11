function result = fan_operating_point()
% FAN_OPERATING_POINT  Validation case: fan operating point on system curve.
%
%   Builds a network with:
%     - Atmospheric boundary (Node1, P = 101325 Pa, T = 300 K)
%     - Internal node (Node2)
%     - Atmospheric boundary (Node3, P = 101325 Pa, T = 300 K)
%     - Link1: Node1 -> Node2 with Inlet component (bellmouth)
%     - Link2: Node2 -> Node3 with Fan component
%       Fan curve: dP_fan = 200 * (1 - (Q / 0.5)^2) Pa
%       maxFlowRate = 0.5 m^3/s, maxStaticPressure = 200 Pa
%
%   The system resistance comes from the inlet loss.  The operating point
%   is where the fan pressure rise equals the system resistance.
%
%   Verification:
%     The solved flow rate and pressure rise must be self-consistent:
%     fan curve pressure rise at solved Q = system dP at solved Q.
%
%   Returns a struct with fields:
%     name, passed, maxErr, details

    result.name    = 'fan_operating_point';
    result.passed  = false;
    result.maxErr  = NaN;
    result.details = '';

    tolerance = 0.10;  % 10% tolerance (fan cases have iterative uncertainty)

    try
        % ================================================================
        %  Build the network
        % ================================================================
        net = FlowNetwork();
        net.fluid = FluidDatabase.get('Air');

        % --- Nodes ---
        n1 = FlowNode('Atmosphere-In');
        n1.isBoundary = true;
        n1.boundaryP  = 101325;
        n1.boundaryT  = 300;
        n1.pressure   = 101325;
        n1.temperature = 300;
        net.addNode(n1);

        n2 = FlowNode('Fan-Inlet');
        n2.pressure    = 101325;
        n2.temperature = 300;
        net.addNode(n2);

        n3 = FlowNode('Atmosphere-Out');
        n3.isBoundary = true;
        n3.boundaryP  = 101325;
        n3.boundaryT  = 300;
        n3.pressure   = 101325;
        n3.temperature = 300;
        net.addNode(n3);

        % --- Link1: Inlet (bellmouth) ---
        L1 = ZeroResistanceLink('InletLink');
        L1.diameter = 0.30;  % Match fan diameter
        inletComp = Inlet();
        inletComp.diameter        = 0.30;
        inletComp.inletType       = 'bellmouth';
        inletComp.bellmouthRadius = 0.045;  % r/D = 0.15
        L1.component = inletComp;
        net.addLink(L1);
        net.connectPorts(L1.id, n1.id, n2.id);

        % --- Link2: Fan ---
        L2 = ZeroResistanceLink('FanLink');
        L2.diameter = 0.30;
        fanComp = Fan();
        fanComp.diameter          = 0.30;
        fanComp.maxFlowRate       = 0.5;
        fanComp.maxStaticPressure = 200;
        fanComp.ratedSpeed        = 3000;
        fanComp.currentSpeed      = 3000;
        fanComp.densityCorrection = false;  % Disable density correction for clean comparison
        L2.component = fanComp;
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
        P_n1 = results.nodeP(n1.id);
        P_n2 = results.nodeP(n2.id);
        P_n3 = results.nodeP(n3.id);

        % Volumetric flow rate at operating conditions
        fluid = net.fluid;
        rho = fluid.density(P_n2, 300);
        Q_solved = mdot_solved / rho;

        % Fan curve: dP_rise = 200 * (1 - (Q/0.5)^2)
        dP_fan_curve = 200 * (1 - (Q_solved / 0.5)^2);
        dP_fan_curve = max(0, dP_fan_curve);

        % System resistance: pressure drop from inlet
        % At the solved operating point, the system dP is what the fan
        % must overcome. Since both boundaries are at 101325, the fan
        % pressure rise must equal the total system loss.
        dP_system_actual = P_n1 - P_n2;  % Inlet loss (pressure drop)

        % The fan pressure rise (N2 -> N3 with fan, dP is negative = rise)
        dP_fan_actual = P_n3 - P_n2;  % This should be positive (rise)

        % ================================================================
        %  Verify
        % ================================================================
        errors = [];

        % Check 1: Fan pressure rise should match fan curve at solved Q
        if dP_fan_curve > 0
            errCurve = abs(abs(dP_fan_actual) - dP_fan_curve) / dP_fan_curve;
            errors(end+1) = errCurve;
        end

        % Check 2: Flow rate should be positive and between 0 and maxFlow
        if Q_solved <= 0 || Q_solved >= 0.5
            errors(end+1) = 1.0;
        end

        % Check 3: Continuity -- mass flow equal through both links
        mdot_inlet = abs(results.linkMdot(L1.id));
        if mdot_solved > 1e-15
            errCont = abs(mdot_inlet - mdot_solved) / mdot_solved;
            errors(end+1) = errCont;
        end

        % Check 4: Pressure balance consistency
        % Total system: P1 - P3 = 0 (both atmospheric)
        % So: dP_system (inlet loss) = dP_fan_rise
        % i.e., (P1 - P2) should approximately equal (P3 - P2) ... but
        % P1 = P3 = 101325, so this is automatic.
        % Instead check that solved dP_fan > 0
        if dP_fan_actual <= 0
            errors(end+1) = 1.0;
        end

        if isempty(errors)
            errors = 0;
        end

        maxErr = max(errors);
        result.maxErr  = maxErr;
        result.passed  = (maxErr < tolerance) && solver.converged;
        result.details = sprintf(['Q=%.4f m3/s, mdot=%.6f kg/s, ' ...
            'fan_dP_curve=%.2f Pa, fan_dP_actual=%.2f Pa, ' ...
            'system_dP=%.2f Pa, converged=%d'], ...
            Q_solved, mdot_solved, dP_fan_curve, dP_fan_actual, ...
            dP_system_actual, solver.converged);

    catch ME
        result.maxErr  = NaN;
        result.passed  = false;
        result.details = sprintf('ERROR: %s', ME.message);
    end
end
