classdef NetworkChecker
    % NetworkChecker  Pre-solve validation of a FlowNetwork.
    %
    %   NetworkChecker performs structural and physical integrity checks on a
    %   FlowNetwork before the solver is invoked.  All methods are static;
    %   the class is never instantiated.
    %
    %   Example:
    %       [isValid, msgs] = NetworkChecker.check(myNetwork);
    %       if ~isValid
    %           cellfun(@disp, msgs);
    %       end

    methods (Static)
        function [isValid, messages] = check(network)
            % CHECK  Run all validation checks on the given FlowNetwork.
            %
            %   [isValid, messages] = NetworkChecker.check(network)
            %
            %   Returns:
            %     isValid  - true if no ERROR-level messages were generated
            %     messages - cell array of strings with severity prefixes
            %                ('ERROR:', 'WARNING:', 'INFO:')

            messages = {};

            % Retrieve topology
            nodeIDs = network.getNodeIDs();
            linkIDs = network.getLinkIDs();
            nNodes  = numel(nodeIDs);
            nLinks  = numel(linkIDs);

            % Build fast lookup sets
            nodeSet = containers.Map(nodeIDs, ones(1, nNodes));

            % -------------------------------------------------------
            %  1. Duplicate node / link IDs
            % -------------------------------------------------------
            if numel(unique(nodeIDs)) < nNodes
                messages{end+1} = 'ERROR: Duplicate node IDs detected.';
            end
            if numel(unique(linkIDs)) < nLinks
                messages{end+1} = 'ERROR: Duplicate link IDs detected.';
            end

            % -------------------------------------------------------
            %  2. All link endpoints connected to existing nodes
            % -------------------------------------------------------
            for k = 1:nLinks
                lid  = linkIDs{k};
                link = network.getLink(lid);
                if ~link.isConnected
                    messages{end+1} = sprintf( ...
                        'WARNING: Link ''%s'' is not fully connected (will be excluded from solve).', ...
                        lid); %#ok<AGROW>
                    continue
                end
                if ~nodeSet.isKey(link.fromNodeID)
                    messages{end+1} = sprintf( ...
                        'ERROR: Link ''%s'' fromNodeID ''%s'' does not exist in the network.', ...
                        lid, link.fromNodeID); %#ok<AGROW>
                end
                if ~nodeSet.isKey(link.toNodeID)
                    messages{end+1} = sprintf( ...
                        'ERROR: Link ''%s'' toNodeID ''%s'' does not exist in the network.', ...
                        lid, link.toNodeID); %#ok<AGROW>
                end
            end

            % -------------------------------------------------------
            %  3. At least one boundary node exists
            % -------------------------------------------------------
            hasBoundary = false;
            for k = 1:nNodes
                node = network.getNode(nodeIDs{k});
                if node.isBoundary
                    hasBoundary = true;
                    break
                end
            end
            if ~hasBoundary
                messages{end+1} = 'ERROR: Network has no boundary nodes. At least one is required.';
            end

            % -------------------------------------------------------
            %  4. No isolated subnetworks (graph connectivity via BFS)
            % -------------------------------------------------------
            if nNodes > 0
                messages = NetworkChecker.checkConnectivity( ...
                    network, nodeIDs, linkIDs, nodeSet, messages);
            end

            % -------------------------------------------------------
            %  5. All components have required geometry parameters set
            % -------------------------------------------------------
            for k = 1:nLinks
                lid  = linkIDs{k};
                link = network.getLink(lid);
                if ~isempty(link.component)
                    geom = link.component.geometry;
                    if isstruct(geom)
                        fnames = fieldnames(geom);
                        for f = 1:numel(fnames)
                            val = geom.(fnames{f});
                            if isnumeric(val) && isscalar(val) && (isnan(val) || isempty(val))
                                messages{end+1} = sprintf( ...
                                    'WARNING: Link ''%s'' component geometry.%s is not set.', ...
                                    lid, fnames{f}); %#ok<AGROW>
                            end
                        end
                        if isempty(fnames)
                            messages{end+1} = sprintf( ...
                                'WARNING: Link ''%s'' component has empty geometry struct.', lid); %#ok<AGROW>
                        end
                    end
                end
            end

            % -------------------------------------------------------
            %  6. Fluid is specified
            % -------------------------------------------------------
            fluidOK = true;
            try
                fluid = network.fluid;
                if isempty(fluid)
                    fluidOK = false;
                end
            catch
                fluidOK = false;
            end
            if ~fluidOK
                messages{end+1} = 'ERROR: No fluid specified for the network.';
            end

            % -------------------------------------------------------
            %  7. SpecifiedFlow links don't over-determine the system
            % -------------------------------------------------------
            nSpecifiedFlow = 0;
            nBoundaryNodes = 0;
            for k = 1:nLinks
                link = network.getLink(linkIDs{k});
                if isprop(link, 'isSpecifiedFlow') && link.isSpecifiedFlow
                    nSpecifiedFlow = nSpecifiedFlow + 1;
                end
            end
            for k = 1:nNodes
                node = network.getNode(nodeIDs{k});
                if node.isBoundary
                    nBoundaryNodes = nBoundaryNodes + 1;
                end
            end
            % Degrees of freedom = nLinks (flow rates) + nInternalNodes (pressures)
            % Equations: nInternalNodes mass balance + nLinks momentum
            % Each SpecifiedFlow replaces a momentum equation but fixes a flow,
            % so net DOF is unchanged.  However, if all links to a non-boundary
            % node are SpecifiedFlow, the mass balance at that node is
            % over-determined unless the flows sum to zero.
            nInternalNodes = nNodes - nBoundaryNodes;
            if nSpecifiedFlow > nLinks
                messages{end+1} = 'ERROR: More specified-flow links than total links.'; %#ok<AGROW>
            end
            % Check individual nodes for over-determination
            for k = 1:nNodes
                node = network.getNode(nodeIDs{k});
                if node.isBoundary
                    continue
                end
                % Count specified-flow links attached to this node
                nSpecAtNode = 0;
                nTotalAtNode = 0;
                cLinks = node.connectedLinkIDs;
                for j = 1:numel(cLinks)
                    try
                        lk = network.getLink(char(cLinks(j)));
                        nTotalAtNode = nTotalAtNode + 1;
                        if isprop(lk, 'isSpecifiedFlow') && lk.isSpecifiedFlow
                            nSpecAtNode = nSpecAtNode + 1;
                        end
                    catch
                        % Link may not exist yet
                    end
                end
                if nTotalAtNode > 0 && nSpecAtNode == nTotalAtNode
                    messages{end+1} = sprintf( ...
                        'WARNING: All links at internal node ''%s'' have specified flow. Mass balance may be over-determined.', ...
                        nodeIDs{k}); %#ok<AGROW>
                end
            end

            % -------------------------------------------------------
            %  8. Consistent units (basic sanity checks on state values)
            % -------------------------------------------------------
            for k = 1:nNodes
                node = network.getNode(nodeIDs{k});
                if node.isBoundary
                    if ~isnan(node.boundaryP) && node.boundaryP <= 0
                        messages{end+1} = sprintf( ...
                            'WARNING: Boundary node ''%s'' has non-positive pressure (%.4g Pa). Check units.', ...
                            nodeIDs{k}, node.boundaryP); %#ok<AGROW>
                    end
                    if ~isnan(node.boundaryT) && node.boundaryT <= 0
                        messages{end+1} = sprintf( ...
                            'WARNING: Boundary node ''%s'' has non-positive temperature (%.4g K). Check units.', ...
                            nodeIDs{k}, node.boundaryT); %#ok<AGROW>
                    end
                end
            end

            % -------------------------------------------------------
            %  Determine overall validity
            % -------------------------------------------------------
            hasError = false;
            for k = 1:numel(messages)
                if startsWith(messages{k}, 'ERROR')
                    hasError = true;
                    break
                end
            end
            isValid = ~hasError;
        end
    end

    % -----------------------------------------------------------------
    %  Private helpers
    % -----------------------------------------------------------------
    methods (Static, Access = private)
        function messages = checkConnectivity(network, nodeIDs, linkIDs, nodeSet, messages)
            % CHECKCONNECTIVITY  BFS-based graph connectivity check.
            %
            %   Builds an adjacency list from the links, then runs BFS from
            %   the first node.  If any node is unreachable, reports an error.

            nNodes = numel(nodeIDs);
            if nNodes <= 1
                return
            end

            % Map node IDs to sequential indices
            nodeIdx = containers.Map(nodeIDs, 1:nNodes);

            % Build adjacency list
            adj = cell(nNodes, 1);
            for k = 1:numel(linkIDs)
                link = network.getLink(linkIDs{k});
                fromID = link.fromNodeID;
                toID   = link.toNodeID;
                if nodeSet.isKey(fromID) && nodeSet.isKey(toID)
                    iFrom = nodeIdx(fromID);
                    iTo   = nodeIdx(toID);
                    adj{iFrom} = [adj{iFrom}, iTo];
                    adj{iTo}   = [adj{iTo},   iFrom];
                end
            end

            % BFS from node 1
            visited = false(nNodes, 1);
            queue   = zeros(nNodes, 1);
            head    = 1;
            tail    = 1;
            queue(tail) = 1;
            visited(1)  = true;

            while head <= tail
                current = queue(head);
                head    = head + 1;
                neighbours = adj{current};
                for j = 1:numel(neighbours)
                    nb = neighbours(j);
                    if ~visited(nb)
                        visited(nb) = true;
                        tail = tail + 1;
                        queue(tail) = nb;
                    end
                end
            end

            nVisited = sum(visited);
            if nVisited < nNodes
                % Find the isolated nodes
                isolatedIdx = find(~visited);
                isolatedIDs = nodeIDs(isolatedIdx);
                messages{end+1} = sprintf( ...
                    'ERROR: Network has %d isolated subnetwork(s). Unreachable nodes: %s', ...
                    nNodes - nVisited, strjoin(isolatedIDs, ', '));
            end
        end
    end
end
