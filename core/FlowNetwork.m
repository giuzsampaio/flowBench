classdef FlowNetwork < handle
    % FlowNetwork  Main container for a flow network model.
    %
    %   A FlowNetwork holds all nodes, links, fluid definition, boundary
    %   conditions, solver settings, and results.  It provides methods for
    %   building, validating, and serializing the network, as well as
    %   constructing the system matrices needed by the pressure-correction
    %   solver.
    %
    %   Example:
    %       net = FlowNetwork();
    %       net.fluid = FluidDatabase.get('Air');
    %       n1 = FlowNode('Inlet');  n1.isBoundary = true;
    %       n1.boundaryP = 101325;   n1.boundaryT = 300;
    %       net.addNode(n1);
    %       lnk = StandardLink('Pipe');
    %       net.addLink(lnk);
    %       net.connectPorts(lnk.id, n1.id, n2.id);

    properties
        nodes           % containers.Map: nodeID -> FlowNode handle
        links           % containers.Map: linkID -> FlowLink handle
        fluid                   = []            % Fluid handle
        ambientP        (1,1) double = 101325   % Ambient pressure (Pa)
        ambientT        (1,1) double = 293.15   % Ambient temperature (K)

        heatTransferEnabled (1,1) logical = true

        results         (1,1) struct = struct() % Solver results
        notes           (:,1) cell   = {}       % User notes / annotations

        unitSystem                              % UnitSystem handle
        fileName        (1,:) char   = ''       % File path for save/load
        isSolved        (1,1) logical = false    % True after successful solve

        solverSettings                  = []    % SolverSettings handle (or [])
    end

    events
        NetworkModified     % Fired when topology changes
        NetworkSolved       % Fired after solve completes
    end

    methods
        function obj = FlowNetwork()
            % FlowNetwork  Construct an empty flow network.

            obj.nodes = containers.Map('KeyType', 'char', 'ValueType', 'any');
            obj.links = containers.Map('KeyType', 'char', 'ValueType', 'any');
            obj.unitSystem = UnitSystem();
        end

        % ================================================================
        %   Node operations
        % ================================================================

        function addNode(obj, node)
            % addNode  Add a FlowNode to the network.
            %
            %   net.addNode(node)

            arguments
                obj
                node (1,1) FlowNode
            end

            if obj.nodes.isKey(node.id)
                error('FlowNetwork:DuplicateNode', ...
                    'A node with ID ''%s'' already exists in the network.', node.id);
            end

            obj.nodes(node.id) = node;
            obj.isSolved = false;
            notify(obj, 'NetworkModified');
        end

        function removeNode(obj, nodeID)
            % removeNode  Remove a node and disconnect all its links.
            %
            %   net.removeNode(nodeID)

            arguments
                obj
                nodeID (1,:) char
            end

            if ~obj.nodes.isKey(nodeID)
                error('FlowNetwork:NodeNotFound', ...
                    'Node ''%s'' not found in the network.', nodeID);
            end

            node = obj.nodes(nodeID);

            % Disconnect all links that reference this node
            linkIDs = node.connectedLinkIDs;
            for i = 1:numel(linkIDs)
                lid = char(linkIDs(i));
                if obj.links.isKey(lid)
                    link = obj.links(lid);
                    if strcmp(link.nodeFromID, nodeID)
                        link.nodeFromID = '';
                    end
                    if strcmp(link.nodeToID, nodeID)
                        link.nodeToID = '';
                    end
                end
            end

            obj.nodes.remove(nodeID);
            obj.isSolved = false;
            notify(obj, 'NetworkModified');
        end

        function node = getNode(obj, nodeID)
            % getNode  Retrieve a node by ID.

            arguments
                obj
                nodeID (1,:) char
            end

            if ~obj.nodes.isKey(nodeID)
                error('FlowNetwork:NodeNotFound', ...
                    'Node ''%s'' not found in the network.', nodeID);
            end
            node = obj.nodes(nodeID);
        end

        % ================================================================
        %   Link operations
        % ================================================================

        function addLink(obj, link)
            % addLink  Add a FlowLink to the network.
            %
            %   net.addLink(link)

            arguments
                obj
                link (1,1) FlowLink
            end

            if obj.links.isKey(link.id)
                error('FlowNetwork:DuplicateLink', ...
                    'A link with ID ''%s'' already exists in the network.', link.id);
            end

            obj.links(link.id) = link;

            % Register link with connected nodes
            if ~isempty(link.nodeFromID) && obj.nodes.isKey(link.nodeFromID)
                obj.nodes(link.nodeFromID).addLink(link.id);
            end
            if ~isempty(link.nodeToID) && obj.nodes.isKey(link.nodeToID)
                obj.nodes(link.nodeToID).addLink(link.id);
            end

            obj.isSolved = false;
            notify(obj, 'NetworkModified');
        end

        function removeLink(obj, linkID)
            % removeLink  Remove a link and unregister from connected nodes.
            %
            %   net.removeLink(linkID)

            arguments
                obj
                linkID (1,:) char
            end

            if ~obj.links.isKey(linkID)
                error('FlowNetwork:LinkNotFound', ...
                    'Link ''%s'' not found in the network.', linkID);
            end

            link = obj.links(linkID);

            % Unregister from nodes
            if ~isempty(link.nodeFromID) && obj.nodes.isKey(link.nodeFromID)
                obj.nodes(link.nodeFromID).removeLink(linkID);
            end
            if ~isempty(link.nodeToID) && obj.nodes.isKey(link.nodeToID)
                obj.nodes(link.nodeToID).removeLink(linkID);
            end

            obj.links.remove(linkID);
            obj.isSolved = false;
            notify(obj, 'NetworkModified');
        end

        function link = getLink(obj, linkID)
            % getLink  Retrieve a link by ID.

            arguments
                obj
                linkID (1,:) char
            end

            if ~obj.links.isKey(linkID)
                error('FlowNetwork:LinkNotFound', ...
                    'Link ''%s'' not found in the network.', linkID);
            end
            link = obj.links(linkID);
        end

        % ================================================================
        %   Connection management
        % ================================================================

        function connectPorts(obj, linkID, fromNodeID, toNodeID)
            % connectPorts  Connect a link between two nodes.
            %
            %   net.connectPorts(linkID, fromNodeID, toNodeID)

            arguments
                obj
                linkID      (1,:) char
                fromNodeID  (1,:) char
                toNodeID    (1,:) char
            end

            link = obj.getLink(linkID);

            % Validate that nodes exist
            if ~obj.nodes.isKey(fromNodeID)
                error('FlowNetwork:NodeNotFound', ...
                    'From-node ''%s'' not found.', fromNodeID);
            end
            if ~obj.nodes.isKey(toNodeID)
                error('FlowNetwork:NodeNotFound', ...
                    'To-node ''%s'' not found.', toNodeID);
            end

            % Disconnect old connections if any
            obj.disconnectPortsInternal(link);

            % Set new connections
            link.nodeFromID = fromNodeID;
            link.nodeToID   = toNodeID;

            obj.nodes(fromNodeID).addLink(linkID);
            obj.nodes(toNodeID).addLink(linkID);

            obj.isSolved = false;
            notify(obj, 'NetworkModified');
        end

        function disconnectPorts(obj, linkID)
            % disconnectPorts  Disconnect a link from its nodes.
            %
            %   net.disconnectPorts(linkID)

            arguments
                obj
                linkID (1,:) char
            end

            link = obj.getLink(linkID);
            obj.disconnectPortsInternal(link);

            obj.isSolved = false;
            notify(obj, 'NetworkModified');
        end

        function setMultiplier(obj, linkID, mult)
            % setMultiplier  Set the parallel-path multiplier for a link.
            %
            %   net.setMultiplier(linkID, 3)  % 3 parallel paths

            arguments
                obj
                linkID  (1,:) char
                mult    (1,1) double {mustBePositive}
            end

            link = obj.getLink(linkID);
            link.multiplier = mult;
            obj.isSolved = false;
        end

        % ================================================================
        %   Validation
        % ================================================================

        function [isValid, messages] = validate(obj)
            % validate  Check network completeness and consistency.
            %
            %   [isValid, messages] = net.validate()
            %
            %   Returns true if the network is ready to solve.
            %   messages is a cell array of warning/error strings.

            messages = {};

            % Check that fluid is defined
            if isempty(obj.fluid)
                messages{end+1} = 'ERROR: No fluid defined. Set net.fluid.';
            end

            % Check for at least one node
            if obj.nodes.Count == 0
                messages{end+1} = 'ERROR: Network has no nodes.';
            end

            % Check for at least one link
            if obj.links.Count == 0
                messages{end+1} = 'ERROR: Network has no links.';
            end

            % Check that at least one boundary node exists
            nodeIDs = obj.getNodeIDs();
            hasBoundary = false;
            for i = 1:numel(nodeIDs)
                node = obj.nodes(nodeIDs{i});
                if node.isBoundary
                    hasBoundary = true;
                    % Check that boundary node has valid conditions
                    if isnan(node.boundaryP) && isnan(node.boundaryT)
                        messages{end+1} = sprintf( ...
                            'WARNING: Boundary node ''%s'' (%s) has no prescribed P or T.', ...
                            node.name, node.id); %#ok<AGROW>
                    end
                end
            end
            if ~hasBoundary
                messages{end+1} = 'ERROR: No boundary nodes defined. At least one is required.';
            end

            % Check that all links are connected
            linkIDs = obj.getLinkIDs();
            for i = 1:numel(linkIDs)
                link = obj.links(linkIDs{i});
                if isempty(link.nodeFromID) || isempty(link.nodeToID)
                    messages{end+1} = sprintf( ...
                        'ERROR: Link ''%s'' (%s) is not fully connected.', ...
                        link.name, link.id); %#ok<AGROW>
                elseif ~obj.nodes.isKey(link.nodeFromID)
                    messages{end+1} = sprintf( ...
                        'ERROR: Link ''%s'' references non-existent from-node ''%s''.', ...
                        link.name, link.nodeFromID); %#ok<AGROW>
                elseif ~obj.nodes.isKey(link.nodeToID)
                    messages{end+1} = sprintf( ...
                        'ERROR: Link ''%s'' references non-existent to-node ''%s''.', ...
                        link.name, link.nodeToID); %#ok<AGROW>
                end

                % Check geometry
                if link.diameter <= 0
                    messages{end+1} = sprintf( ...
                        'WARNING: Link ''%s'' (%s) has diameter <= 0.', ...
                        link.name, link.id); %#ok<AGROW>
                end
            end

            % Check for isolated nodes (no connections)
            for i = 1:numel(nodeIDs)
                node = obj.nodes(nodeIDs{i});
                if node.getNumConnections() == 0
                    messages{end+1} = sprintf( ...
                        'WARNING: Node ''%s'' (%s) has no connections.', ...
                        node.name, node.id); %#ok<AGROW>
                end
            end

            % Check for self-loops
            for i = 1:numel(linkIDs)
                link = obj.links(linkIDs{i});
                if ~isempty(link.nodeFromID) && strcmp(link.nodeFromID, link.nodeToID)
                    messages{end+1} = sprintf( ...
                        'ERROR: Link ''%s'' (%s) is a self-loop (same from/to node).', ...
                        link.name, link.id); %#ok<AGROW>
                end
            end

            % Determine validity: no ERROR messages
            hasError = false;
            for i = 1:numel(messages)
                if startsWith(messages{i}, 'ERROR')
                    hasError = true;
                    break
                end
            end
            isValid = ~hasError;
        end

        % ================================================================
        %   Topology and matrix construction
        % ================================================================

        function A = getIncidenceMatrix(obj)
            % getIncidenceMatrix  Build the node-link incidence matrix.
            %
            %   A = net.getIncidenceMatrix()
            %
            %   Returns a sparse matrix of size (nNodes x nLinks).
            %   A(i,j) = +1 if link j leaves node i (from)
            %   A(i,j) = -1 if link j enters node i (to)

            nodeIDs = obj.getNodeIDs();
            linkIDs = obj.getLinkIDs();
            nNodes = numel(nodeIDs);
            nLinks = numel(linkIDs);

            % Create node-index map
            nodeIdx = containers.Map('KeyType', 'char', 'ValueType', 'double');
            for i = 1:nNodes
                nodeIdx(nodeIDs{i}) = i;
            end

            rowIdx = [];
            colIdx = [];
            vals   = [];

            for j = 1:nLinks
                link = obj.links(linkIDs{j});

                if ~isempty(link.nodeFromID) && nodeIdx.isKey(link.nodeFromID)
                    iFrom = nodeIdx(link.nodeFromID);
                    rowIdx(end+1) = iFrom; %#ok<AGROW>
                    colIdx(end+1) = j;     %#ok<AGROW>
                    vals(end+1)   = +1;    %#ok<AGROW>
                end

                if ~isempty(link.nodeToID) && nodeIdx.isKey(link.nodeToID)
                    iTo = nodeIdx(link.nodeToID);
                    rowIdx(end+1) = iTo;   %#ok<AGROW>
                    colIdx(end+1) = j;     %#ok<AGROW>
                    vals(end+1)   = -1;    %#ok<AGROW>
                end
            end

            A = sparse(rowIdx, colIdx, vals, nNodes, nLinks);
        end

        function ids = getNodeIDs(obj)
            % getNodeIDs  Return cell array of all node IDs.

            ids = keys(obj.nodes);
        end

        function ids = getLinkIDs(obj)
            % getLinkIDs  Return cell array of all link IDs.

            ids = keys(obj.links);
        end

        function nodeList = getNodeList(obj)
            % getNodeList  Return cell array of all FlowNode handles.

            nodeList = values(obj.nodes);
        end

        function linkList = getLinkList(obj)
            % getLinkList  Return cell array of all FlowLink handles.

            linkList = values(obj.links);
        end

        function [G, rhs, nodeIDs, linkIDs, nodeIdxMap] = buildSystemMatrices(obj)
            % buildSystemMatrices  Build conductance matrix for pressure correction.
            %
            %   [G, rhs, nodeIDs, linkIDs, nodeIdxMap] = net.buildSystemMatrices()
            %
            %   Constructs the conductance matrix G and right-hand-side
            %   vector rhs for the linearized pressure-correction system:
            %
            %       G * P' = rhs
            %
            %   where P' is the pressure correction vector.
            %
            %   For each link: dP = a * mdot + b  (linearized)
            %   Rearranged:    mdot = (dP - b) / a = (1/a)*dP - b/a
            %
            %   Mass conservation at each internal node:
            %       sum(mdot_in) - sum(mdot_out) + massGeneration = 0
            %
            %   Boundary nodes have their pressure fixed, so they are
            %   eliminated from the system and their contributions moved
            %   to the RHS.
            %
            %   Returns:
            %     G          - sparse conductance matrix (nInternal x nInternal)
            %     rhs        - right-hand-side vector (nInternal x 1)
            %     nodeIDs    - cell array of all node IDs
            %     linkIDs    - cell array of all link IDs
            %     nodeIdxMap - containers.Map from nodeID -> index in nodeIDs

            nodeIDs = obj.getNodeIDs();
            linkIDs = obj.getLinkIDs();
            nNodes  = numel(nodeIDs);
            nLinks  = numel(linkIDs);

            % Build node index map
            nodeIdxMap = containers.Map('KeyType', 'char', 'ValueType', 'double');
            for i = 1:nNodes
                nodeIdxMap(nodeIDs{i}) = i;
            end

            % Identify boundary vs internal nodes
            isBnd = false(nNodes, 1);
            Pvals = zeros(nNodes, 1);
            for i = 1:nNodes
                node = obj.nodes(nodeIDs{i});
                if node.isBoundary && ~isnan(node.boundaryP)
                    isBnd(i) = true;
                    Pvals(i) = node.boundaryP;
                else
                    Pvals(i) = node.pressure;
                end
            end

            internalIdx = find(~isBnd);
            nInternal   = numel(internalIdx);

            % Map from full index to internal index
            fullToInternal = zeros(nNodes, 1);
            for k = 1:nInternal
                fullToInternal(internalIdx(k)) = k;
            end

            % Build G and rhs
            G   = sparse(nInternal, nInternal);
            rhs = zeros(nInternal, 1);

            for j = 1:nLinks
                link = obj.links(linkIDs{j});

                if isempty(link.nodeFromID) || isempty(link.nodeToID)
                    continue
                end
                if ~nodeIdxMap.isKey(link.nodeFromID) || ~nodeIdxMap.isKey(link.nodeToID)
                    continue
                end

                iFrom = nodeIdxMap(link.nodeFromID);
                iTo   = nodeIdxMap(link.nodeToID);

                % Get linearized coefficients
                P_up = Pvals(iFrom);
                T_up = obj.nodes(nodeIDs{iFrom}).temperature;

                try
                    [a_coeff, b_coeff] = link.getLinearizedCoefficients( ...
                        link.massFlowRate, obj.fluid, P_up, T_up);
                catch
                    % If linearization fails, use a default small conductance
                    a_coeff = 1e-6;
                    b_coeff = 0;
                end

                % Conductance: C = 1/a  (mdot per unit dP)
                if abs(a_coeff) < 1e-30
                    conductance = 1e10;  % Very large for near-zero resistance
                else
                    conductance = 1 / abs(a_coeff);
                end

                % Source term from b: mdot_source = -b/a
                if abs(a_coeff) > 1e-30
                    mdot_source = -b_coeff / a_coeff;
                else
                    mdot_source = 0;
                end

                iF_int = fullToInternal(iFrom);
                iT_int = fullToInternal(iTo);
                iF_bnd = isBnd(iFrom);
                iT_bnd = isBnd(iTo);

                % Assemble into G matrix (like electrical conductance network)
                if ~iF_bnd && ~iT_bnd
                    % Both internal
                    G(iF_int, iF_int) = G(iF_int, iF_int) + conductance;
                    G(iF_int, iT_int) = G(iF_int, iT_int) - conductance;
                    G(iT_int, iT_int) = G(iT_int, iT_int) + conductance;
                    G(iT_int, iF_int) = G(iT_int, iF_int) - conductance;

                    rhs(iF_int) = rhs(iF_int) - mdot_source;
                    rhs(iT_int) = rhs(iT_int) + mdot_source;

                elseif iF_bnd && ~iT_bnd
                    % From is boundary, To is internal
                    G(iT_int, iT_int) = G(iT_int, iT_int) + conductance;
                    rhs(iT_int) = rhs(iT_int) + conductance * Pvals(iFrom) + mdot_source;

                elseif ~iF_bnd && iT_bnd
                    % From is internal, To is boundary
                    G(iF_int, iF_int) = G(iF_int, iF_int) + conductance;
                    rhs(iF_int) = rhs(iF_int) + conductance * Pvals(iTo) - mdot_source;

                else
                    % Both boundary: no contribution to the system
                end
            end

            % Add mass generation sources
            for i = 1:nNodes
                node = obj.nodes(nodeIDs{i});
                k = fullToInternal(i);
                if k > 0 && node.massGeneration ~= 0
                    rhs(k) = rhs(k) + node.massGeneration;
                end
            end
        end

        % ================================================================
        %   Save / Load
        % ================================================================

        function save(obj, filepath)
            % save  Save the network to an .mfp file (MAT format).
            %
            %   net.save('mynetwork.mfp')

            arguments
                obj
                filepath (1,:) char
            end

            networkData = obj.toStruct(); %#ok<NASGU>

            % Ensure .mfp extension
            [fpath, fname, fext] = fileparts(filepath);
            if isempty(fext)
                fext = '.mfp';
            end
            fullPath = fullfile(fpath, [fname, fext]);

            save(fullPath, 'networkData', '-v7.3');
            obj.fileName = fullPath;
        end

        function clearResults(obj)
            % clearResults  Clear solution results and reset solved flag.

            obj.results = struct();
            obj.isSolved = false;

            % Reset link solution variables
            linkIDs = obj.getLinkIDs();
            for i = 1:numel(linkIDs)
                link = obj.links(linkIDs{i});
                link.massFlowRate    = 0;
                link.velocity        = 0;
                link.reynoldsNumber  = 0;
                link.pressureDrop    = 0;
                link.heatTransferRate = 0;
            end

            % Reset node pressures/temperatures to boundary or ambient
            nodeIDs = obj.getNodeIDs();
            for i = 1:numel(nodeIDs)
                node = obj.nodes(nodeIDs{i});
                if node.isBoundary
                    if ~isnan(node.boundaryP)
                        node.pressure = node.boundaryP;
                    end
                    if ~isnan(node.boundaryT)
                        node.temperature = node.boundaryT;
                    end
                else
                    node.pressure    = obj.ambientP;
                    node.temperature = obj.ambientT;
                end
            end
        end

        % ================================================================
        %   Serialization
        % ================================================================

        function s = toStruct(obj)
            % toStruct  Serialize the entire network to a struct.

            s = struct();
            s.ambientP = obj.ambientP;
            s.ambientT = obj.ambientT;
            s.heatTransferEnabled = obj.heatTransferEnabled;
            s.fileName = obj.fileName;
            s.isSolved = obj.isSolved;
            s.notes    = obj.notes;
            s.results  = obj.results;

            % Serialize nodes
            nodeIDs = obj.getNodeIDs();
            nodeStructs = cell(1, numel(nodeIDs));
            for i = 1:numel(nodeIDs)
                nodeStructs{i} = obj.nodes(nodeIDs{i}).toStruct();
            end
            s.nodes = nodeStructs;

            % Serialize links
            linkIDs = obj.getLinkIDs();
            linkStructs = cell(1, numel(linkIDs));
            for i = 1:numel(linkIDs)
                linkStructs{i} = obj.links(linkIDs{i}).toStruct();
            end
            s.links = linkStructs;

            % Serialize fluid
            if ~isempty(obj.fluid) && ismethod(obj.fluid, 'toStruct')
                s.fluid = obj.fluid.toStruct();
            else
                s.fluid = [];
            end

            % Serialize unit system
            s.unitSystem = obj.unitSystem.toStruct();

            % Serialize solver settings
            if ~isempty(obj.solverSettings) && ismethod(obj.solverSettings, 'toStruct')
                s.solverSettings = obj.solverSettings.toStruct();
            else
                s.solverSettings = [];
            end
        end
    end

    methods (Static)
        function obj = fromStruct(s)
            % fromStruct  Reconstruct a FlowNetwork from a struct.

            obj = FlowNetwork();

            if isfield(s, 'ambientP'),              obj.ambientP = s.ambientP; end
            if isfield(s, 'ambientT'),              obj.ambientT = s.ambientT; end
            if isfield(s, 'heatTransferEnabled'),   obj.heatTransferEnabled = s.heatTransferEnabled; end
            if isfield(s, 'fileName'),              obj.fileName = s.fileName; end
            if isfield(s, 'isSolved'),              obj.isSolved = s.isSolved; end
            if isfield(s, 'notes'),                 obj.notes = s.notes; end
            if isfield(s, 'results'),               obj.results = s.results; end

            % Reconstruct nodes
            if isfield(s, 'nodes') && iscell(s.nodes)
                for i = 1:numel(s.nodes)
                    node = FlowNode.fromStruct(s.nodes{i});
                    obj.nodes(node.id) = node;
                end
            end

            % Reconstruct links
            if isfield(s, 'links') && iscell(s.links)
                for i = 1:numel(s.links)
                    link = FlowLink.fromStruct(s.links{i});
                    obj.links(link.id) = link;
                end
            end

            % Reconstruct fluid
            if isfield(s, 'fluid') && isstruct(s.fluid)
                if isfield(s.fluid, 'className')
                    try
                        fluidClass = s.fluid.className;
                        if exist(fluidClass, 'class') == 8 %#ok<EXIST>
                            obj.fluid = feval([fluidClass '.fromStruct'], s.fluid);
                        end
                    catch
                        % Fluid class not on path; leave empty
                    end
                end
            end

            % Reconstruct unit system
            if isfield(s, 'unitSystem') && isstruct(s.unitSystem)
                obj.unitSystem = UnitSystem.fromStruct(s.unitSystem);
            end

            % Reconstruct solver settings
            if isfield(s, 'solverSettings') && isstruct(s.solverSettings)
                if isfield(s.solverSettings, 'className')
                    try
                        ssClass = s.solverSettings.className;
                        if exist(ssClass, 'class') == 8 %#ok<EXIST>
                            obj.solverSettings = feval([ssClass '.fromStruct'], s.solverSettings);
                        end
                    catch
                        % SolverSettings class not on path; leave empty
                    end
                end
            end
        end

        function obj = load(filepath)
            % load  Load a FlowNetwork from an .mfp file.
            %
            %   net = FlowNetwork.load('mynetwork.mfp')

            arguments
                filepath (1,:) char
            end

            if ~isfile(filepath)
                error('FlowNetwork:FileNotFound', ...
                    'File ''%s'' not found.', filepath);
            end

            data = load(filepath, '-mat');

            if isfield(data, 'networkData')
                obj = FlowNetwork.fromStruct(data.networkData);
                obj.fileName = filepath;
            else
                error('FlowNetwork:InvalidFile', ...
                    'File ''%s'' does not contain a valid flowBench network.', filepath);
            end
        end
    end

    methods (Access = private)
        function disconnectPortsInternal(obj, link)
            % disconnectPortsInternal  Remove link from its current nodes.

            if ~isempty(link.nodeFromID) && obj.nodes.isKey(link.nodeFromID)
                obj.nodes(link.nodeFromID).removeLink(link.id);
            end
            if ~isempty(link.nodeToID) && obj.nodes.isKey(link.nodeToID)
                obj.nodes(link.nodeToID).removeLink(link.id);
            end

            link.nodeFromID = '';
            link.nodeToID   = '';
        end
    end
end
