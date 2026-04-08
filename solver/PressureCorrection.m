classdef PressureCorrection < handle
    % PressureCorrection  SIMPLE-type pressure correction with Newton-Raphson.
    %
    %   Implements one iteration of the pressure-correction algorithm:
    %     1. Linearise momentum on every link to obtain conductance.
    %     2. Build a node conductance matrix (sparse).
    %     3. Solve for pressure corrections at internal nodes.
    %     4. Correct link mass-flow rates.
    %
    %   This class is a handle so that it can cache index maps between
    %   iterations when the topology does not change.
    %
    %   Example:
    %       pc = PressureCorrection(network, settings);
    %       [P_corr, mdot_corr] = pc.computeCorrection(P_nodes, mdot_links);
    %       res = pc.computeResidual(P_nodes, mdot_links);

    % -----------------------------------------------------------------
    %  Properties
    % -----------------------------------------------------------------
    properties
        network             % FlowNetwork handle
        settings            % SolverSettings handle
    end

    properties (Access = private)
        momentumEq          % MomentumEquation instance
        nodeIDs_            % cell array of node IDs (cached)
        linkIDs_            % cell array of link IDs (cached)
        nodeIdx_            % containers.Map: nodeID -> sequential index
        nNodes_             % total number of nodes
        nLinks_             % total number of links
        isBnd_              % logical vector: boundary flag per node
    end

    % -----------------------------------------------------------------
    %  Constructor
    % -----------------------------------------------------------------
    methods
        function obj = PressureCorrection(network, settings)
            % PressureCorrection  Construct with network and settings.
            %
            %   pc = PressureCorrection(network, settings)

            obj.network    = network;
            obj.settings   = settings;
            obj.momentumEq = MomentumEquation();

            % Cache topology maps
            obj.rebuildTopology();
        end
    end

    % -----------------------------------------------------------------
    %  Public methods
    % -----------------------------------------------------------------
    methods
        function [P_corr, mdot_corr] = computeCorrection(obj, P_nodes, mdot_links)
            % COMPUTECORRECTION  One iteration of SIMPLE pressure correction.
            %
            %   [P_corr, mdot_corr] = pc.computeCorrection(P_nodes, mdot_links)
            %
            %   Inputs:
            %     P_nodes    - double vector (nNodes x 1), nodal pressures (Pa)
            %     mdot_links - double vector (nLinks x 1), link mass flows (kg/s)
            %
            %   Outputs:
            %     P_corr    - double vector (nNodes x 1), pressure corrections (Pa)
            %     mdot_corr - double vector (nLinks x 1), mass-flow corrections (kg/s)
            %
            %   Both vectors use the same ordering as getNodeIDs / getLinkIDs.

            nN = obj.nNodes_;
            nL = obj.nLinks_;
            fluid = obj.network.fluid;

            % --------------------------------------------------------
            %  (a) Linearise momentum on each link
            %      dP_i = a_i * mdot_i + b_i
            %  (b) Conductance d_i = 1 / a_i
            % --------------------------------------------------------
            a_vec = zeros(nL, 1);
            b_vec = zeros(nL, 1);
            d_vec = zeros(nL, 1);   % conductance

            fromIdx = zeros(nL, 1);
            toIdx   = zeros(nL, 1);

            for k = 1:nL
                lid  = obj.linkIDs_{k};
                link = obj.network.getLink(lid);
                mdot_k = mdot_links(k);

                % Upstream pressure and temperature for linearisation
                fi = obj.nodeIdx_(link.fromNodeID);
                ti = obj.nodeIdx_(link.toNodeID);
                fromIdx(k) = fi;
                toIdx(k)   = ti;

                P_up = P_nodes(fi);
                T_up = obj.getNodeTemperature(link.fromNodeID);

                [a_k, b_k] = obj.momentumEq.linearize(link, mdot_k, fluid, P_up, T_up);
                a_vec(k) = a_k;
                b_vec(k) = b_k;

                % Conductance: inverse of the slope (clamp away from zero)
                if abs(a_k) > 1e-15
                    d_vec(k) = 1.0 / abs(a_k);
                else
                    d_vec(k) = 1e12;  % very large conductance if nearly zero resistance
                end
            end

            % --------------------------------------------------------
            %  (c) Build node conductance matrix  A  (sparse)
            %      A_jj = sum of d for links at node j
            %      A_jk = -d for link connecting j and k
            %
            %  (d) Build RHS: mass imbalance at each node
            %      b_j = sum(mdot_in) - sum(mdot_out) + massGeneration
            % --------------------------------------------------------
            % Estimate non-zeros: 2 off-diagonal per link + nN diagonal
            estNNZ = 2 * nL + nN;
            rowA = zeros(estNNZ, 1);
            colA = zeros(estNNZ, 1);
            valA = zeros(estNNZ, 1);
            cnt  = 0;
            rhs  = zeros(nN, 1);

            % Mass imbalance: convention positive mdot flows from -> to
            for k = 1:nL
                fi = fromIdx(k);
                ti = toIdx(k);
                mdot_k = mdot_links(k);

                % Mass leaving "from" node, entering "to" node
                rhs(fi) = rhs(fi) - mdot_k;   % outflow from "from"
                rhs(ti) = rhs(ti) + mdot_k;   % inflow to "to"

                % Conductance contributions
                dk = d_vec(k);

                % Diagonal entries  A(fi, fi) += d_k,  A(ti, ti) += d_k
                cnt = cnt + 1;
                rowA(cnt) = fi; colA(cnt) = fi; valA(cnt) = dk;
                cnt = cnt + 1;
                rowA(cnt) = ti; colA(cnt) = ti; valA(cnt) = dk;

                % Off-diagonal  A(fi, ti) -= d_k,  A(ti, fi) -= d_k
                cnt = cnt + 1;
                rowA(cnt) = fi; colA(cnt) = ti; valA(cnt) = -dk;
                cnt = cnt + 1;
                rowA(cnt) = ti; colA(cnt) = fi; valA(cnt) = -dk;
            end

            % Add mass generation (source terms)
            for k = 1:nN
                node = obj.network.getNode(obj.nodeIDs_{k});
                if node.massGeneration ~= 0
                    rhs(k) = rhs(k) + node.massGeneration;
                end
            end

            % Trim and assemble
            rowA = rowA(1:cnt);
            colA = colA(1:cnt);
            valA = valA(1:cnt);
            A = sparse(rowA, colA, valA, nN, nN);

            % --------------------------------------------------------
            %  (e) Handle boundary nodes: set row to identity, RHS = 0
            %      (pressure is known, so correction must be zero)
            % --------------------------------------------------------
            for k = 1:nN
                if obj.isBnd_(k)
                    % Zero out row
                    A(k, :) = 0; %#ok<SPRIX>
                    A(k, k) = 1; %#ok<SPRIX>
                    rhs(k)  = 0;
                end
            end

            % --------------------------------------------------------
            %  (f) Solve  A * P' = rhs  using sparse direct solver
            % --------------------------------------------------------
            P_corr = A \ rhs;

            % --------------------------------------------------------
            %  (g) Flow corrections: mdot'_i = d_i * (P'_from - P'_to)
            % --------------------------------------------------------
            mdot_corr = zeros(nL, 1);
            for k = 1:nL
                fi = fromIdx(k);
                ti = toIdx(k);
                mdot_corr(k) = d_vec(k) * (P_corr(fi) - P_corr(ti));
            end
        end

        function residual = computeResidual(obj, P_nodes, mdot_links)
            % COMPUTERESIDUAL  Compute residuals for convergence monitoring.
            %
            %   residual = pc.computeResidual(P_nodes, mdot_links)
            %
            %   Returns a struct with:
            %     massResidual     - L2 norm of mass imbalance at all nodes
            %     momentumResidual - L2 norm of momentum imbalance on all links
            %     energyResidual   - L2 norm of energy imbalance (0 if no
            %                        temperature solve)
            %     maxMassResidual  - max absolute mass imbalance at any node

            nN = obj.nNodes_;
            nL = obj.nLinks_;
            fluid = obj.network.fluid;

            % --- Mass residual at each node ---
            massImbal = zeros(nN, 1);
            for k = 1:nL
                lid  = obj.linkIDs_{k};
                link = obj.network.getLink(lid);
                fi   = obj.nodeIdx_(link.fromNodeID);
                ti   = obj.nodeIdx_(link.toNodeID);
                mdot_k = mdot_links(k);
                massImbal(fi) = massImbal(fi) - mdot_k;
                massImbal(ti) = massImbal(ti) + mdot_k;
            end
            % Add mass generation
            for k = 1:nN
                node = obj.network.getNode(obj.nodeIDs_{k});
                massImbal(k) = massImbal(k) + node.massGeneration;
            end
            % Exclude boundary nodes from mass residual
            massImbal(obj.isBnd_) = 0;

            % --- Momentum residual on each link ---
            momImbal = zeros(nL, 1);
            for k = 1:nL
                lid  = obj.linkIDs_{k};
                link = obj.network.getLink(lid);
                fi = obj.nodeIdx_(link.fromNodeID);
                ti = obj.nodeIdx_(link.toNodeID);

                P_up = P_nodes(fi);
                T_up = obj.getNodeTemperature(link.fromNodeID);
                mdot_k = mdot_links(k);

                % Momentum equation: P_from - P_to = dP(mdot)
                if ~isempty(link.component)
                    dP_calc = link.component.computePressureDrop(mdot_k, fluid, P_up, T_up);
                else
                    dP_calc = obj.momentumEq.computePressureDrop(link, fluid, P_up, T_up);
                end
                dP_actual = P_nodes(fi) - P_nodes(ti);
                momImbal(k) = dP_actual - dP_calc;
            end

            % --- Energy residual (placeholder - computed if energy solve active) ---
            energyImbal = 0;

            % --- Assemble output ---
            residual.massResidual     = norm(massImbal);
            residual.momentumResidual = norm(momImbal);
            residual.energyResidual   = energyImbal;
            residual.maxMassResidual  = max(abs(massImbal));
        end
    end

    % -----------------------------------------------------------------
    %  Private helpers
    % -----------------------------------------------------------------
    methods (Access = private)
        function rebuildTopology(obj)
            % REBUILDTOPOLOGY  Cache node/link IDs and boundary flags.

            obj.nodeIDs_ = obj.network.getNodeIDs();

            % Filter to only fully connected links
            allLinkIDs = obj.network.getLinkIDs();
            obj.linkIDs_ = {};
            for kk = 1:numel(allLinkIDs)
                lnk = obj.network.getLink(allLinkIDs{kk});
                if lnk.isConnected
                    obj.linkIDs_{end+1} = allLinkIDs{kk};
                end
            end

            obj.nNodes_  = numel(obj.nodeIDs_);
            obj.nLinks_  = numel(obj.linkIDs_);
            obj.nodeIdx_ = containers.Map(obj.nodeIDs_, num2cell(1:obj.nNodes_));

            obj.isBnd_ = false(obj.nNodes_, 1);
            for k = 1:obj.nNodes_
                node = obj.network.getNode(obj.nodeIDs_{k});
                obj.isBnd_(k) = node.isBoundary;
            end
        end

        function T = getNodeTemperature(obj, nodeID)
            % GETNODETEMPERATURE  Return the current temperature for a node.

            node = obj.network.getNode(nodeID);
            if node.isBoundary && ~isnan(node.boundaryT)
                T = node.boundaryT;
            else
                T = node.temperature;
            end
        end
    end
end
