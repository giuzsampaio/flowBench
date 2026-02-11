classdef NetworkProxy < handle
    % NetworkProxy  Lightweight network data model for the GUI.
    %
    %   Provides the same interface as the eventual FlowNetwork class,
    %   storing FlowNode and FlowLink objects in containers.Map collections.
    %   This class is used by the GUI when FlowNetwork is not yet available.
    %
    %   Interface contract (matches NetworkChecker expectations):
    %       getNodeIDs()   -> cell array of char
    %       getLinkIDs()   -> cell array of char
    %       getNode(id)    -> FlowNode handle
    %       getLink(id)    -> FlowLink handle
    %       addNode(node)
    %       addLink(link)
    %       removeNode(id)
    %       removeLink(id)
    %       .fluid         -> Fluid handle or []

    properties
        fluid                   % Fluid object (handle or [])
        unitSystem              % UnitSystem handle
        solverSettings          % SolverSettings handle
        name        (1,:) char = 'Untitled'
    end

    properties (Access = private)
        nodes       % containers.Map: id -> FlowNode
        links       % containers.Map: id -> FlowLink
    end

    methods
        function obj = NetworkProxy()
            % NetworkProxy  Construct an empty network.

            obj.nodes = containers.Map('KeyType', 'char', 'ValueType', 'any');
            obj.links = containers.Map('KeyType', 'char', 'ValueType', 'any');
            obj.fluid = [];
            obj.unitSystem = UnitSystem();
            obj.solverSettings = SolverSettings();
        end

        % --- Node operations ---

        function ids = getNodeIDs(obj)
            % getNodeIDs  Return cell array of all node ID strings.
            ids = obj.nodes.keys;
        end

        function node = getNode(obj, id)
            % getNode  Return the FlowNode with the given ID.
            if ~obj.nodes.isKey(id)
                error('NetworkProxy:NodeNotFound', ...
                    'No node with ID ''%s'' exists.', id);
            end
            node = obj.nodes(id);
        end

        function addNode(obj, node)
            % addNode  Add a FlowNode to the network.
            arguments
                obj
                node FlowNode
            end
            obj.nodes(node.id) = node;
        end

        function removeNode(obj, id)
            % removeNode  Remove the node with the given ID.
            if obj.nodes.isKey(id)
                obj.nodes.remove(id);
            end
        end

        function tf = hasNode(obj, id)
            % hasNode  Check if a node with the given ID exists.
            tf = obj.nodes.isKey(id);
        end

        % --- Link operations ---

        function ids = getLinkIDs(obj)
            % getLinkIDs  Return cell array of all link ID strings.
            ids = obj.links.keys;
        end

        function link = getLink(obj, id)
            % getLink  Return the FlowLink with the given ID.
            if ~obj.links.isKey(id)
                error('NetworkProxy:LinkNotFound', ...
                    'No link with ID ''%s'' exists.', id);
            end
            link = obj.links(id);
        end

        function addLink(obj, link)
            % addLink  Add a FlowLink to the network.
            obj.links(link.id) = link;
        end

        function removeLink(obj, id)
            % removeLink  Remove the link with the given ID.
            %   Also unregisters the link from its connected nodes.
            if obj.links.isKey(id)
                lnk = obj.links(id);
                % Unregister from nodes
                if ~isempty(lnk.nodeFromID) && obj.nodes.isKey(lnk.nodeFromID)
                    obj.nodes(lnk.nodeFromID).removeLink(id);
                end
                if ~isempty(lnk.nodeToID) && obj.nodes.isKey(lnk.nodeToID)
                    obj.nodes(lnk.nodeToID).removeLink(id);
                end
                obj.links.remove(id);
            end
        end

        function tf = hasLink(obj, id)
            % hasLink  Check if a link with the given ID exists.
            tf = obj.links.isKey(id);
        end

        % --- Query ---

        function n = numNodes(obj)
            n = obj.nodes.Count;
        end

        function n = numLinks(obj)
            n = obj.links.Count;
        end

        % --- Serialization ---

        function s = toStruct(obj)
            % toStruct  Serialize the entire network.
            nodeIDs = obj.getNodeIDs();
            s.nodes = cell(1, numel(nodeIDs));
            for k = 1:numel(nodeIDs)
                s.nodes{k} = obj.getNode(nodeIDs{k}).toStruct();
            end
            linkIDs = obj.getLinkIDs();
            s.links = cell(1, numel(linkIDs));
            for k = 1:numel(linkIDs)
                s.links{k} = obj.getLink(linkIDs{k}).toStruct();
            end
            s.name = obj.name;
            if ~isempty(obj.unitSystem) && isvalid(obj.unitSystem)
                s.unitSystem = obj.unitSystem.toStruct();
            end
            if ~isempty(obj.solverSettings) && isvalid(obj.solverSettings)
                s.solverSettings = obj.solverSettings.toStruct();
            end
        end
    end

    methods (Static)
        function obj = fromStruct(s)
            % fromStruct  Reconstruct a NetworkProxy from a struct.
            obj = NetworkProxy();
            if isfield(s, 'name'), obj.name = s.name; end
            if isfield(s, 'nodes')
                for k = 1:numel(s.nodes)
                    node = FlowNode.fromStruct(s.nodes{k});
                    obj.addNode(node);
                end
            end
            if isfield(s, 'links')
                for k = 1:numel(s.links)
                    lnk = FlowLink.fromStruct(s.links{k});
                    obj.addLink(lnk);
                end
            end
            if isfield(s, 'unitSystem') && isstruct(s.unitSystem)
                obj.unitSystem = UnitSystem.fromStruct(s.unitSystem);
            end
            if isfield(s, 'solverSettings') && isstruct(s.solverSettings)
                obj.solverSettings = SolverSettings.fromStruct(s.solverSettings);
            end
        end
    end
end
