classdef EnergyEquation
    % EnergyEquation  Energy transport equation for a flow network.
    %
    %   Solves the nodal enthalpy balance:
    %       sum(mdot_in * h_in) - sum(mdot_out * h_out) + Q_gen = 0
    %
    %   Builds a linear system [A]{h} = {b} where h are nodal enthalpies
    %   for internal (non-boundary) nodes, solves via sparse direct method,
    %   and converts enthalpies back to temperatures.
    %
    %   Example:
    %       eeq = EnergyEquation();
    %       T_nodes = eeq.solve(network, mdot_links);
    %       Q = eeq.computeLinkHeatTransfer(link, mdot, fluid, T_upstream);

    methods
        function T_nodes = solve(obj, network, mdot_links) %#ok<INUSL>
            % SOLVE  Solve the energy equation for nodal temperatures.
            %
            %   T_nodes = eeq.solve(network, mdot_links)
            %
            %   Inputs:
            %     network    - FlowNetwork handle
            %     mdot_links - containers.Map or struct mapping link IDs
            %                  to their current mass flow rates (kg/s)
            %
            %   Output:
            %     T_nodes - containers.Map mapping node IDs to temperatures (K)
            %
            %   Algorithm:
            %     For each internal node j, the enthalpy balance is:
            %       sum_over_incoming_links( mdot_i * h_upstream_i )
            %       - h_j * sum_over_outgoing_links( mdot_i )
            %       + Q_gen_j + sum( Q_link_heat_transfer ) = 0
            %
            %     This is expressed as:  A * h_vec = b_vec
            %     where h_vec contains the unknown enthalpies at internal
            %     nodes.  Boundary node enthalpies are known and moved to RHS.

            nodeIDs = network.getNodeIDs();
            linkIDs = network.getLinkIDs();
            fluid   = network.fluid;
            nNodes  = numel(nodeIDs);

            % Map node IDs -> sequential indices
            nodeIdx = containers.Map(nodeIDs, num2cell(1:nNodes));

            % Identify boundary vs internal nodes
            isBnd = false(nNodes, 1);
            for k = 1:nNodes
                node = network.getNode(nodeIDs{k});
                isBnd(k) = node.isBoundary;
            end
            internalMask = ~isBnd;
            nInternal    = sum(internalMask);
            internalIdx  = find(internalMask);

            % Map: global node index -> internal equation index
            globalToInternal = zeros(nNodes, 1);
            globalToInternal(internalIdx) = 1:nInternal;

            % Initialise sparse system
            % Estimate non-zeros: at most nLinks * 2 off-diag + nInternal diag
            estNNZ = numel(linkIDs) * 2 + nInternal;
            rowI = zeros(estNNZ, 1);
            colJ = zeros(estNNZ, 1);
            valA = zeros(estNNZ, 1);
            nnzCount = 0;
            bVec = zeros(nInternal, 1);

            % Pre-compute boundary enthalpies
            h_bnd = zeros(nNodes, 1);
            T_current = zeros(nNodes, 1);
            for k = 1:nNodes
                node = network.getNode(nodeIDs{k});
                if node.isBoundary && ~isnan(node.boundaryT)
                    T_current(k) = node.boundaryT;
                else
                    T_current(k) = node.temperature;
                end
                P_node = node.pressure;
                if node.isBoundary && ~isnan(node.boundaryP)
                    P_node = node.boundaryP;
                end
                h_bnd(k) = fluid.enthalpy(P_node, T_current(k));
            end

            % ---------------------------------------------------------
            %  Build system from link contributions
            % ---------------------------------------------------------
            for k = 1:numel(linkIDs)
                lid = linkIDs{k};
                link = network.getLink(lid);

                % Get mass flow rate for this link
                if isa(mdot_links, 'containers.Map')
                    mdot = mdot_links(lid);
                elseif isstruct(mdot_links)
                    mdot = mdot_links.(lid);
                else
                    % Assume it's a numeric array matching linkIDs order
                    mdot = mdot_links(k);
                end

                fromIdx = nodeIdx(link.fromNodeID);
                toIdx   = nodeIdx(link.toNodeID);

                % Determine upstream / downstream based on flow direction
                if mdot >= 0
                    upIdx   = fromIdx;
                    downIdx = toIdx;
                else
                    upIdx   = toIdx;
                    downIdx = fromIdx;
                end
                mdot_abs = abs(mdot);

                % Compute heat transfer along this link
                Q_link = 0;
                if ~isempty(link.component) && ismethod(link.component, 'computeHeatTransfer')
                    Q_link = link.component.computeHeatTransfer(mdot, fluid, T_current(upIdx));
                end

                % ------ Contribution to the downstream node ------
                % Enthalpy balance at downstream node j:
                %   mdot_abs * h_upstream - mdot_abs * h_j + Q_link = ...
                %
                % If downstream is internal, it becomes an equation row.
                if internalMask(downIdx)
                    eqRow = globalToInternal(downIdx);

                    % Diagonal: outgoing enthalpy flux (negative)
                    nnzCount = nnzCount + 1;
                    rowI(nnzCount) = eqRow;
                    colJ(nnzCount) = eqRow;          % same node
                    valA(nnzCount) = -mdot_abs;       % coefficient of h_j

                    % Source from upstream
                    if internalMask(upIdx)
                        % Upstream is also internal: off-diagonal entry
                        eqCol = globalToInternal(upIdx);
                        nnzCount = nnzCount + 1;
                        rowI(nnzCount) = eqRow;
                        colJ(nnzCount) = eqCol;
                        valA(nnzCount) = mdot_abs;
                    else
                        % Upstream is boundary: move to RHS
                        bVec(eqRow) = bVec(eqRow) - mdot_abs * h_bnd(upIdx);
                    end

                    % Heat transfer contribution to RHS
                    bVec(eqRow) = bVec(eqRow) - Q_link;
                end

                % ------ Contribution to the upstream node (if internal) ------
                % For conservation: the upstream node "sends" enthalpy out.
                % Energy leaving upstream = mdot_abs * h_upstream
                % This is accounted for only if upstream is internal.
                if internalMask(upIdx)
                    eqRow = globalToInternal(upIdx);

                    % Diagonal: enthalpy leaves the node
                    nnzCount = nnzCount + 1;
                    rowI(nnzCount) = eqRow;
                    colJ(nnzCount) = eqRow;
                    valA(nnzCount) = -mdot_abs;       % h_j exits
                end
            end

            % ---------------------------------------------------------
            %  Add heat generation at internal nodes
            % ---------------------------------------------------------
            for k = 1:nInternal
                gIdx = internalIdx(k);
                node = network.getNode(nodeIDs{gIdx});
                if node.heatGeneration ~= 0
                    bVec(k) = bVec(k) - node.heatGeneration;
                end
            end

            % ---------------------------------------------------------
            %  Assemble and solve
            % ---------------------------------------------------------
            if nInternal == 0
                % All nodes are boundary -- nothing to solve
                T_nodes = containers.Map();
                for k = 1:nNodes
                    T_nodes(nodeIDs{k}) = T_current(k);
                end
                return
            end

            % Trim pre-allocated arrays
            rowI = rowI(1:nnzCount);
            colJ = colJ(1:nnzCount);
            valA = valA(1:nnzCount);

            A = sparse(rowI, colJ, valA, nInternal, nInternal);

            % Regularise: if any diagonal is zero the node is isolated
            for k = 1:nInternal
                if A(k, k) == 0
                    A(k, k) = -1e-10; %#ok<SPRIX>
                    bVec(k) = -1e-10 * h_bnd(internalIdx(k));
                end
            end

            % Solve  A * h_internal = b
            h_internal = A \ bVec;

            % ---------------------------------------------------------
            %  Convert enthalpies to temperatures
            % ---------------------------------------------------------
            T_nodes = containers.Map();
            for k = 1:nNodes
                if isBnd(k)
                    T_nodes(nodeIDs{k}) = T_current(k);
                else
                    eqIdx = globalToInternal(k);
                    h_val = h_internal(eqIdx);
                    % Invert enthalpy -> temperature
                    % T = Tref + h / cp  (first-order approximation)
                    node = network.getNode(nodeIDs{k});
                    P_node = node.pressure;
                    T_est = T_current(k);  % starting guess
                    % Newton iteration to invert h(T)
                    for nIter = 1:20
                        h_est = fluid.enthalpy(P_node, T_est);
                        cp_est = fluid.specificHeat(P_node, T_est);
                        dT = (h_val - h_est) / cp_est;
                        T_est = T_est + dT;
                        if abs(dT) < 1e-6
                            break
                        end
                    end
                    % Clamp to physically reasonable range
                    T_est = max(T_est, 50);   % minimum 50 K
                    T_est = min(T_est, 5000);  % maximum 5000 K
                    T_nodes(nodeIDs{k}) = T_est;
                end
            end
        end

        function Q = computeLinkHeatTransfer(~, link, mdot, fluid, T_upstream)
            % COMPUTELINKHEATTRANSFER  Heat transfer in a single link.
            %
            %   Q = eeq.computeLinkHeatTransfer(link, mdot, fluid, T_upstream)
            %
            %   If the link has a component with thermal properties, delegate
            %   to it.  Otherwise compute convective heat transfer from wall
            %   temperature and surface area stored in the link or component.
            %
            %   Output:
            %     Q - heat transfer rate (W), positive = heat into fluid.

            Q = 0;

            % Try component method first
            if ~isempty(link.component) && ismethod(link.component, 'computeHeatTransfer')
                Q = link.component.computeHeatTransfer(mdot, fluid, T_upstream);
                return
            end

            % Fallback: use link-level thermal properties if available
            tp = [];
            if ~isempty(link.component)
                tp = link.component.thermalProps;
            end
            if isempty(tp) || ~isstruct(tp)
                return
            end

            hasSA  = isfield(tp, 'surfaceArea')       && ~isnan(tp.surfaceArea);
            hasHTC = isfield(tp, 'heatTransferCoeff')  && ~isnan(tp.heatTransferCoeff);
            hasTw  = isfield(tp, 'wallTemp')           && ~isnan(tp.wallTemp);
            hasRth = isfield(tp, 'thermalResistance')  && ~isnan(tp.thermalResistance);

            if hasTw
                if hasRth && tp.thermalResistance > 0
                    Q = (tp.wallTemp - T_upstream) / tp.thermalResistance;
                elseif hasSA && hasHTC
                    Q = tp.heatTransferCoeff * tp.surfaceArea * (tp.wallTemp - T_upstream);
                end
            end
        end
    end
end
