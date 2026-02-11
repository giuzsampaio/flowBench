classdef UnsteadySolver < handle
    % UnsteadySolver  Transient solver for flowBench networks.
    %
    %   Performs time-marching with inner SIMPLE pressure-correction
    %   iterations at each time step, optional mass and energy storage
    %   terms, and adaptive time stepping.
    %
    %   Example:
    %       solver = UnsteadySolver(network, settings);
    %       results = solver.solve();
    %       % Access time history:
    %       for n = 1:numel(solver.timeHistory)
    %           P_at_n = solver.timeHistory{n}.nodeP;
    %       end

    % -----------------------------------------------------------------
    %  Properties
    % -----------------------------------------------------------------
    properties
        network                 % FlowNetwork handle
        settings                % SolverSettings handle
        pressureCorrector       % PressureCorrection handle
        energySolver            % EnergyEquation instance
        converged   (1,1) logical = false
        iterations  (1,1) double  = 0
        residualHistory           % struct array
        timeHistory               % cell array of results at each time step
    end

    % -----------------------------------------------------------------
    %  Constructor
    % -----------------------------------------------------------------
    methods
        function obj = UnsteadySolver(network, settings)
            % UnsteadySolver  Construct with a FlowNetwork and optional settings.

            obj.network = network;
            if nargin < 2 || isempty(settings)
                obj.settings = SolverSettings();
            else
                obj.settings = settings;
            end

            obj.pressureCorrector = PressureCorrection(obj.network, obj.settings);
            obj.energySolver      = EnergyEquation();
            obj.residualHistory   = [];
            obj.timeHistory       = {};
        end
    end

    % -----------------------------------------------------------------
    %  Solve
    % -----------------------------------------------------------------
    methods
        function results = solve(obj)
            % SOLVE  Execute the time-marching transient solver.
            %
            %   results = solver.solve()
            %
            %   Returns a struct with:
            %     timeHistory - cell array, each cell is a results struct
            %                   identical to SteadySolver output plus a
            %                   'time' field.
            %     converged   - true if the final time step converged
            %     totalTime   - final simulation time (s)

            s    = obj.settings;
            net  = obj.network;
            fluid = net.fluid;

            nodeIDs = net.getNodeIDs();
            linkIDs = net.getLinkIDs();
            nNodes  = numel(nodeIDs);
            nLinks  = numel(linkIDs);

            nodeIdx = containers.Map(nodeIDs, num2cell(1:nNodes));

            % =============================================================
            %  1. INITIALISE from steady state or current network state
            % =============================================================
            P_vec    = zeros(nNodes, 1);
            T_vec    = zeros(nNodes, 1);
            mdot_vec = zeros(nLinks, 1);

            isBnd = false(nNodes, 1);
            nodeVolume = zeros(nNodes, 1);

            for k = 1:nNodes
                node = net.getNode(nodeIDs{k});
                isBnd(k) = node.isBoundary;
                nodeVolume(k) = node.volume;
                if node.isBoundary && ~isnan(node.boundaryP)
                    P_vec(k) = node.boundaryP;
                elseif node.pressure > 0
                    P_vec(k) = node.pressure;
                else
                    P_vec(k) = 101325;
                end
                if node.isBoundary && ~isnan(node.boundaryT)
                    T_vec(k) = node.boundaryT;
                elseif node.temperature > 0
                    T_vec(k) = node.temperature;
                else
                    T_vec(k) = 293.15;
                end
            end

            for k = 1:nLinks
                link = net.getLink(linkIDs{k});
                if isprop(link, 'massFlowRate') && abs(link.massFlowRate) > 1e-15
                    mdot_vec(k) = link.massFlowRate;
                else
                    mdot_vec(k) = 0.001;
                end
            end

            % Check whether to try a steady-state initialisation
            if isprop(net, 'isSolved') && net.isSolved
                % Use current network state (already solved steady)
                for k = 1:nNodes
                    node = net.getNode(nodeIDs{k});
                    P_vec(k) = node.pressure;
                    T_vec(k) = node.temperature;
                end
                for k = 1:nLinks
                    link = net.getLink(linkIDs{k});
                    if isprop(link, 'massFlowRate')
                        mdot_vec(k) = link.massFlowRate;
                    end
                end
            end

            % Previous time level storage
            P_old    = P_vec;
            T_old    = T_vec;
            mdot_old = mdot_vec;
            rho_old  = zeros(nNodes, 1);
            for k = 1:nNodes
                rho_old(k) = fluid.density(P_vec(k), T_vec(k));
            end

            % Time stepping
            dt   = s.timeStepSize;
            time = 0;
            obj.timeHistory = cell(1, s.numTimeSteps);
            obj.residualHistory = [];
            obj.converged = false;

            if s.verbosity > 0
                fprintf('UnsteadySolver: starting time marching (nSteps=%d, dt=%.4e)\n', ...
                    s.numTimeSteps, dt);
                fprintf('  %-6s  %-10s  %-10s  %-10s  %-10s  %-6s\n', ...
                    'Step', 'Time', 'dt', 'MassRes', 'SubIter', 'Conv');
                fprintf('  %s\n', repmat('-', 1, 62));
            end

            % =============================================================
            %  2. TIME LOOP
            % =============================================================
            for step = 1:s.numTimeSteps
                time = time + dt;

                % (a) Update time-varying boundary conditions
                obj.updateBoundaryConditions(net, nodeIDs, time);

                % Re-read boundary values after update
                for k = 1:nNodes
                    if isBnd(k)
                        node = net.getNode(nodeIDs{k});
                        if ~isnan(node.boundaryP)
                            P_vec(k) = node.boundaryP;
                        end
                        if ~isnan(node.boundaryT)
                            T_vec(k) = node.boundaryT;
                        end
                    end
                end

                % Store state at beginning of time step
                P_n    = P_vec;
                T_n    = T_vec;
                mdot_n = mdot_vec;

                innerConverged = false;
                subIter = 0;

                % (c) Inner iterations (pressure correction at this time step)
                for sub = 1:s.maxSubIterations
                    subIter = sub;

                    % Compute pressure correction
                    [P_corr, mdot_corr] = obj.pressureCorrector.computeCorrection(P_vec, mdot_vec);

                    % Update pressure with relaxation
                    P_vec = P_vec + s.relaxationP * P_corr;

                    % Re-enforce boundary pressures
                    for k = 1:nNodes
                        if isBnd(k)
                            node = net.getNode(nodeIDs{k});
                            if ~isnan(node.boundaryP)
                                P_vec(k) = node.boundaryP;
                            end
                        end
                    end

                    % Update mass flow rates
                    mdot_vec = mdot_vec + s.relaxationMdot * mdot_corr;

                    % (b) Add mass storage terms if enabled
                    if s.massStorageEnabled
                        for k = 1:nNodes
                            if ~isBnd(k) && nodeVolume(k) > 0
                                rho_new = fluid.density(P_vec(k), T_vec(k));
                                % Mass storage: dm/dt = (rho_new * V - rho_old * V) / dt
                                massStorage = (rho_new * nodeVolume(k) - rho_old(k) * nodeVolume(k)) / dt;
                                % This acts as an additional mass source/sink
                                % Modify the pressure correction RHS implicitly by
                                % adjusting the node pressure to account for storage
                                % dP_storage = massStorage / (drho/dP * V / dt)
                                % For ideal gas: drho/dP = 1/(R*T)
                                R_s = fluid.specificGasConstant;
                                drho_dP = 1.0 / (R_s * T_vec(k));
                                if drho_dP * nodeVolume(k) / dt > 1e-20
                                    P_storage_corr = massStorage / (drho_dP * nodeVolume(k) / dt);
                                    P_vec(k) = P_vec(k) - 0.1 * P_storage_corr;
                                end
                            end
                        end
                    end

                    % Energy equation (if any heat transfer present)
                    % Sync nodes
                    for k = 1:nNodes
                        node = net.getNode(nodeIDs{k});
                        node.pressure    = P_vec(k);
                        node.temperature = T_vec(k);
                    end

                    mdot_map = containers.Map();
                    for k = 1:nLinks
                        mdot_map(linkIDs{k}) = mdot_vec(k);
                    end
                    T_solved = obj.energySolver.solve(net, mdot_map);

                    for k = 1:nNodes
                        if ~isBnd(k)
                            T_new = T_solved(nodeIDs{k});
                            T_vec(k) = T_vec(k) + s.relaxationT * (T_new - T_vec(k));
                        end
                    end

                    % Energy storage terms
                    if s.massStorageEnabled
                        for k = 1:nNodes
                            if ~isBnd(k) && nodeVolume(k) > 0
                                rho_new = fluid.density(P_vec(k), T_vec(k));
                                cp      = fluid.specificHeat(P_vec(k), T_vec(k));
                                % Energy storage: (rho*V*cp*T)^(n+1) - (rho*V*cp*T)^n) / dt
                                eStore_new = rho_new * nodeVolume(k) * cp * T_vec(k);
                                eStore_old = rho_old(k) * nodeVolume(k) * cp * T_old(k);
                                Q_storage  = (eStore_new - eStore_old) / dt;
                                % Adjust temperature to partially account for storage
                                if abs(rho_new * nodeVolume(k) * cp / dt) > 1e-20
                                    dT_storage = Q_storage / (rho_new * nodeVolume(k) * cp / dt);
                                    T_vec(k) = T_vec(k) - 0.1 * dT_storage;
                                end
                            end
                        end
                    end

                    % Check inner convergence
                    res = obj.pressureCorrector.computeResidual(P_vec, mdot_vec);
                    if res.massResidual < s.convergenceTol && ...
                       res.momentumResidual < s.convergenceTol
                        innerConverged = true;
                        break
                    end
                end

                % Store residual entry
                resEntry.timeStep  = step;
                resEntry.time      = time;
                resEntry.dt        = dt;
                resEntry.subIter   = subIter;
                resEntry.converged = innerConverged;
                resEntry.massResidual     = res.massResidual;
                resEntry.momentumResidual = res.momentumResidual;
                if isempty(obj.residualHistory)
                    obj.residualHistory = resEntry;
                else
                    obj.residualHistory(end+1) = resEntry; %#ok<AGROW>
                end

                if s.verbosity > 0
                    fprintf('  %-6d  %-10.4e  %-10.4e  %-10.4e  %-10d  %-6s\n', ...
                        step, time, dt, res.massResidual, subIter, string(innerConverged));
                end

                % (d) Adaptive time stepping
                if s.adaptiveTimeStep
                    subThreshold = s.maxSubIterations * 0.6;
                    if ~innerConverged || subIter > subThreshold
                        % Convergence was slow or failed: halve dt
                        dt = max(dt * 0.5, s.minTimeStep);
                    elseif subIter < s.maxSubIterations * 0.2
                        % Converged quickly: try doubling dt
                        dt = min(dt * 2.0, s.maxTimeStep);
                    end
                    % Also check CFL-like heuristic: if mass residual jumped
                    if res.massResidual > 1e2 * s.convergenceTol
                        dt = max(dt * 0.5, s.minTimeStep);
                    end
                end

                % (e) Store time step results
                stepResult = obj.buildStepResult(net, nodeIDs, linkIDs, nodeIdx, ...
                    P_vec, T_vec, mdot_vec, fluid, time, innerConverged, subIter);
                obj.timeHistory{step} = stepResult;

                % Update "old" values for next time step
                P_old    = P_vec;
                T_old    = T_vec;
                mdot_old = mdot_vec;
                for k = 1:nNodes
                    rho_old(k) = fluid.density(P_vec(k), T_vec(k));
                end

                % Sync final state to network nodes
                for k = 1:nNodes
                    node = net.getNode(nodeIDs{k});
                    node.pressure    = P_vec(k);
                    node.temperature = T_vec(k);
                end
                for k = 1:nLinks
                    link = net.getLink(linkIDs{k});
                    if isprop(link, 'massFlowRate')
                        link.massFlowRate = mdot_vec(k);
                    end
                end
            end

            % Trim timeHistory if fewer steps were completed
            obj.timeHistory = obj.timeHistory(~cellfun(@isempty, obj.timeHistory));

            obj.converged  = innerConverged;
            obj.iterations = s.numTimeSteps;

            % =============================================================
            %  3. RETURN
            % =============================================================
            results.timeHistory     = obj.timeHistory;
            results.converged       = obj.converged;
            results.totalTime       = time;
            results.residualHistory = obj.residualHistory;

            if isprop(net, 'results')
                net.results = results;
            end
            if isprop(net, 'isSolved')
                net.isSolved = true;
            end
        end
    end

    % -----------------------------------------------------------------
    %  Private helpers
    % -----------------------------------------------------------------
    methods (Access = private)
        function updateBoundaryConditions(~, net, nodeIDs, time) %#ok<INUSD>
            % UPDATEBOUNDARYCONDITIONS  Update time-varying BCs on boundary nodes.
            %
            %   If a node has a 'bcFunction' property (function handle of time),
            %   call it to update boundaryP and boundaryT.  Otherwise do nothing.
            %   Also check links for time-varying valve openings.

            for k = 1:numel(nodeIDs)
                node = net.getNode(nodeIDs{k});
                if ~node.isBoundary
                    continue
                end
                % Check for time-varying BC function
                if isprop(node, 'bcFunction') && ~isempty(node.bcFunction) && isa(node.bcFunction, 'function_handle')
                    [P_bc, T_bc] = node.bcFunction(time);
                    if ~isnan(P_bc)
                        node.boundaryP = P_bc;
                    end
                    if ~isnan(T_bc)
                        node.boundaryT = T_bc;
                    end
                end
            end

            % Update valve positions if links have time-varying schedules
            linkIDs = net.getLinkIDs();
            for k = 1:numel(linkIDs)
                link = net.getLink(linkIDs{k});
                if isprop(link, 'scheduleFunction') && ~isempty(link.scheduleFunction) && ...
                        isa(link.scheduleFunction, 'function_handle')
                    newMultiplier = link.scheduleFunction(time);
                    if isprop(link, 'multiplier')
                        link.multiplier = newMultiplier;
                    end
                end
            end
        end

        function stepResult = buildStepResult(~, net, nodeIDs, linkIDs, nodeIdx, ...
                P_vec, T_vec, mdot_vec, fluid, time, innerConverged, subIter)
            % BUILDSTEPRESULT  Build a results struct for a single time step.

            nNodes = numel(nodeIDs);
            nLinks = numel(linkIDs);

            nodeP = containers.Map();
            nodeT = containers.Map();
            linkMdot     = containers.Map();
            linkVelocity = containers.Map();
            linkRe       = containers.Map();
            linkDP       = containers.Map();
            linkMach     = containers.Map();

            for k = 1:nNodes
                nodeP(nodeIDs{k}) = P_vec(k);
                nodeT(nodeIDs{k}) = T_vec(k);
            end

            for k = 1:nLinks
                lid  = linkIDs{k};
                link = net.getLink(lid);
                mdot_k = mdot_vec(k);
                fi = nodeIdx(link.fromNodeID);
                ti = nodeIdx(link.toNodeID);

                linkMdot(lid) = mdot_k;
                linkDP(lid)   = P_vec(fi) - P_vec(ti);

                D = 0.01;
                geom = [];
                if ~isempty(link.component)
                    geom = link.component.geometry;
                elseif isprop(link, 'geometry')
                    geom = link.geometry;
                end
                if isstruct(geom) && isfield(geom, 'diameter') && ~isnan(geom.diameter) && geom.diameter > 0
                    D = geom.diameter;
                end

                A_cross = pi / 4 * D^2;
                P_up = P_vec(fi);
                T_up = T_vec(fi);
                rho  = fluid.density(P_up, T_up);
                mu   = fluid.viscosity(T_up);
                vel  = mdot_k / (rho * A_cross);
                Re   = abs(mdot_k) * D / (A_cross * mu);
                a    = fluid.speedOfSound(P_up, T_up);
                M    = abs(vel) / a;

                linkVelocity(lid) = vel;
                linkRe(lid)       = Re;
                linkMach(lid)     = M;
            end

            stepResult.time           = time;
            stepResult.nodeP          = nodeP;
            stepResult.nodeT          = nodeT;
            stepResult.linkMdot       = linkMdot;
            stepResult.linkVelocity   = linkVelocity;
            stepResult.linkRe         = linkRe;
            stepResult.linkDP         = linkDP;
            stepResult.linkMach       = linkMach;
            stepResult.converged      = innerConverged;
            stepResult.subIterations  = subIter;
        end
    end
end
