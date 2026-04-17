classdef SteadySolver < handle
    % SteadySolver  Steady-state SIMPLE solver driver for flowBench.
    %
    %   Iteratively solves the coupled pressure-velocity-temperature
    %   system for a FlowNetwork using the SIMPLE pressure-correction
    %   algorithm with optional energy equation coupling.
    %
    %   Example:
    %       solver = SteadySolver(network);
    %       solver = SteadySolver(network, settings);
    %       results = solver.solve();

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
        residualHistory           % struct array: one entry per iteration
    end

    % -----------------------------------------------------------------
    %  Constructor
    % -----------------------------------------------------------------
    methods
        function obj = SteadySolver(network, settings)
            % SteadySolver  Construct with a FlowNetwork and optional settings.
            %
            %   solver = SteadySolver(network)
            %   solver = SteadySolver(network, settings)

            obj.network = network;
            if nargin < 2 || isempty(settings)
                obj.settings = SolverSettings();
            else
                obj.settings = settings;
            end

            obj.pressureCorrector = PressureCorrection(obj.network, obj.settings);
            obj.energySolver      = EnergyEquation();
            obj.residualHistory   = [];
        end
    end

    % -----------------------------------------------------------------
    %  Solve
    % -----------------------------------------------------------------
    methods
        function results = solve(obj)
            % SOLVE  Execute the steady-state SIMPLE iteration loop.
            %
            %   results = solver.solve()
            %
            %   Returns a struct with:
            %     nodeP, nodeT           - containers.Map  (nodeID -> value)
            %     linkMdot, linkVelocity - containers.Map  (linkID -> value)
            %     linkRe, linkDP         - containers.Map  (linkID -> value)
            %     linkMach               - containers.Map  (linkID -> value)
            %     converged, iterations  - scalar
            %     residualHistory        - struct array

            s    = obj.settings;
            net  = obj.network;
            fluid = net.fluid;

            if isempty(fluid)
                error('SteadySolver:NoFluid', ...
                    'Network has no fluid defined. Set net.fluid = FluidDatabase.get(''Air'') or another fluid.');
            end

            nodeIDs = net.getNodeIDs();
            allLinkIDs = net.getLinkIDs();

            % Exclude half-connected links (e.g. orphaned component links)
            linkIDs = {};
            for kk = 1:numel(allLinkIDs)
                lnk = net.getLink(allLinkIDs{kk});
                if lnk.isConnected
                    linkIDs{end+1} = allLinkIDs{kk}; %#ok<AGROW>
                end
            end

            nNodes  = numel(nodeIDs);
            nLinks  = numel(linkIDs);

            % Map node IDs -> sequential indices
            nodeIdx = containers.Map(nodeIDs, num2cell(1:nNodes));

            % =============================================================
            %  1. INITIALISE
            % =============================================================
            P_vec    = zeros(nNodes, 1);
            T_vec    = zeros(nNodes, 1);
            mdot_vec = zeros(nLinks, 1);

            % Pressures and temperatures from node data
            for k = 1:nNodes
                node = net.getNode(nodeIDs{k});
                if node.isBoundary && ~isnan(node.boundaryP)
                    P_vec(k) = node.boundaryP;
                elseif node.pressure > 0
                    P_vec(k) = node.pressure;
                else
                    P_vec(k) = 101325;  % default ambient
                end
                if node.isBoundary && ~isnan(node.boundaryT)
                    T_vec(k) = node.boundaryT;
                elseif node.temperature > 0
                    T_vec(k) = node.temperature;
                else
                    T_vec(k) = 293.15;  % default ambient
                end
            end

            % Propagate boundary pressures to internal nodes via simple average
            isBnd = false(nNodes, 1);
            for k = 1:nNodes
                node = net.getNode(nodeIDs{k});
                isBnd(k) = node.isBoundary;
            end
            if any(isBnd) && any(~isBnd)
                meanBndP = mean(P_vec(isBnd));
                meanBndT = mean(T_vec(isBnd));
                for k = 1:nNodes
                    if ~isBnd(k)
                        if P_vec(k) == 0 || P_vec(k) == 101325
                            P_vec(k) = meanBndP;
                        end
                        if T_vec(k) == 0 || T_vec(k) == 293.15
                            T_vec(k) = meanBndT;
                        end
                    end
                end
            end

            % Initial mass flow rates: small guess based on pressure differences
            for k = 1:nLinks
                link = net.getLink(linkIDs{k});
                fi = nodeIdx(link.fromNodeID);
                ti = nodeIdx(link.toNodeID);
                dP_init = P_vec(fi) - P_vec(ti);
                % Use a rough linearisation to initialise
                if abs(dP_init) > 0
                    mdot_vec(k) = sign(dP_init) * 0.001;
                else
                    mdot_vec(k) = 0.001;
                end
                % If the link has a current mass flow rate, use it
                if isprop(link, 'massFlowRate') && abs(link.massFlowRate) > 1e-15
                    mdot_vec(k) = link.massFlowRate;
                end
            end

            % Determine if energy equation is needed
            heatTransferEnabled = false;
            for k = 1:nLinks
                link = net.getLink(linkIDs{k});
                if ~isempty(link.component)
                    tp = link.component.thermalProps;
                    if isstruct(tp) && isfield(tp, 'wallTemp') && ~isnan(tp.wallTemp)
                        heatTransferEnabled = true;
                        break
                    end
                end
            end
            % Also check if any node has heat generation
            if ~heatTransferEnabled
                for k = 1:nNodes
                    node = net.getNode(nodeIDs{k});
                    if node.heatGeneration ~= 0
                        heatTransferEnabled = true;
                        break
                    end
                end
            end

            obj.residualHistory = [];
            obj.converged = false;
            obj.iterations = 0;

            if s.verbosity > 0
                fprintf('SteadySolver: starting SIMPLE iterations (maxIter=%d, tol=%.2e)\n', ...
                    s.maxIterations, s.convergenceTol);
                fprintf('  Nodes: %d  Links: %d  HeatTransfer: %s\n', ...
                    nNodes, nLinks, string(heatTransferEnabled));
                fprintf('  %-6s  %-12s  %-12s  %-12s\n', 'Iter', 'MassRes', 'MomRes', 'MaxMass');
                fprintf('  %s\n', repmat('-', 1, 48));
            end

            % =============================================================
            %  2. OUTER ITERATION LOOP
            % =============================================================
            for iter = 1:s.maxIterations
                % (a) Pressure correction
                [P_corr, mdot_corr] = obj.pressureCorrector.computeCorrection(P_vec, mdot_vec);

                % (b) Update pressures with relaxation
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

                % (c) Update mass flow rates with relaxation
                mdot_vec = mdot_vec + s.relaxationMdot * mdot_corr;

                % (d) Apply multipliers to links (e.g. valve position)
                for k = 1:nLinks
                    link = net.getLink(linkIDs{k});
                    if isprop(link, 'multiplier')
                        mdot_vec(k) = mdot_vec(k) * link.multiplier;
                    end
                end

                % (e) Energy equation
                if heatTransferEnabled
                    % Build mdot map for energy solver
                    mdot_map = containers.Map();
                    for k = 1:nLinks
                        mdot_map(linkIDs{k}) = mdot_vec(k);
                    end

                    % Sync pressures and temperatures to network nodes
                    for k = 1:nNodes
                        node = net.getNode(nodeIDs{k});
                        node.pressure    = P_vec(k);
                        node.temperature = T_vec(k);
                    end

                    T_solved = obj.energySolver.solve(net, mdot_map);

                    % Under-relax temperature update
                    for k = 1:nNodes
                        T_new = T_solved(nodeIDs{k});
                        T_vec(k) = T_vec(k) + s.relaxationT * (T_new - T_vec(k));
                    end
                end

                % (f) Compute residuals
                res = obj.pressureCorrector.computeResidual(P_vec, mdot_vec);

                % (g) Store residual history
                resEntry.iteration        = iter;
                resEntry.massResidual     = res.massResidual;
                resEntry.momentumResidual = res.momentumResidual;
                resEntry.energyResidual   = res.energyResidual;
                resEntry.maxMassResidual  = res.maxMassResidual;

                if isempty(obj.residualHistory)
                    obj.residualHistory = resEntry;
                else
                    obj.residualHistory(end+1) = resEntry; %#ok<AGROW>
                end

                % (h) Print iteration info
                if s.verbosity > 0
                    fprintf('  %-6d  %-12.4e  %-12.4e  %-12.4e\n', ...
                        iter, res.massResidual, res.momentumResidual, res.maxMassResidual);
                end
                if s.verbosity >= 2
                    fprintf('         P_range=[%.1f, %.1f] Pa   mdot_range=[%.4e, %.4e] kg/s\n', ...
                        min(P_vec), max(P_vec), min(mdot_vec), max(mdot_vec));
                end

                % (i) Check convergence
                if res.massResidual     < s.convergenceTol && ...
                   res.momentumResidual < s.convergenceTol
                    obj.converged  = true;
                    obj.iterations = iter;
                    if s.verbosity > 0
                        fprintf('  Converged in %d iterations.\n', iter);
                    end
                    break
                end

                obj.iterations = iter;
            end

            if ~obj.converged && s.verbosity > 0
                fprintf('  WARNING: Did not converge in %d iterations. Final mass residual = %.4e\n', ...
                    s.maxIterations, res.massResidual);
            end

            % =============================================================
            %  3. POST-PROCESS
            % =============================================================
            nodeP   = containers.Map();
            nodeT   = containers.Map();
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

                P_up = P_vec(fi);
                T_up = T_vec(fi);

                linkMdot(lid) = mdot_k;
                linkDP(lid)   = P_vec(fi) - P_vec(ti);

                % Velocity, Re, Mach
                D = link.diameter;
                if ~isempty(link.component) && isstruct(link.component.geometry) ...
                        && isfield(link.component.geometry, 'diameter') ...
                        && link.component.geometry.diameter > 0
                    D = link.component.geometry.diameter;
                end
                if D <= 0
                    D = 0.01;
                end

                A_cross = pi / 4 * D^2;
                rho = fluid.density(P_up, T_up);
                mu  = fluid.viscosity(T_up);

                vel = mdot_k / (rho * A_cross);
                Re  = abs(mdot_k) * D / (A_cross * mu);
                a   = fluid.speedOfSound(P_up, T_up);
                M   = abs(vel) / a;

                linkVelocity(lid) = vel;
                linkRe(lid)       = Re;
                linkMach(lid)     = M;
            end

            % =============================================================
            %  4. STORE RESULTS IN NETWORK
            % =============================================================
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

            % Store in network results struct
            results.nodeP           = nodeP;
            results.nodeT           = nodeT;
            results.linkMdot        = linkMdot;
            results.linkVelocity    = linkVelocity;
            results.linkRe          = linkRe;
            results.linkDP          = linkDP;
            results.linkMach        = linkMach;
            results.converged       = obj.converged;
            results.iterations      = obj.iterations;
            results.residualHistory = obj.residualHistory;

            if isprop(net, 'results')
                net.results = results;
            end
            if isprop(net, 'isSolved')
                net.isSolved = true;
            end

            % =============================================================
            %  5. RETURN
            % =============================================================
        end
    end
end
