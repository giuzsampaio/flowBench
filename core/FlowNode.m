classdef FlowNode < handle
    % FlowNode  Junction node in a flow network.
    %
    %   A FlowNode represents a point in the network where links connect.
    %   Each node carries thermodynamic state (pressure, temperature) and
    %   can optionally be a boundary node with fixed conditions.
    %
    %   Example:
    %       n = FlowNode();
    %       n.name = 'Inlet';
    %       n.isBoundary = true;
    %       n.boundaryP = 101325;
    %       n.boundaryT = 300;

    properties
        id          (1,:) char                          % Unique identifier (UUID)
        name        (1,:) char      = ''                % Display name
        position    (1,2) double    = [0, 0]            % Canvas position [x, y]
        pressure    (1,1) double    = 0                 % Pressure (Pa)
        temperature (1,1) double    = 293.15            % Temperature (K)
        volume      (1,1) double    = 0                 % Lumped volume (m^3)

        connectedLinkIDs  (1,:) string = string.empty   % IDs of connected links

        isBoundary      (1,1) logical = false           % True if boundary node
        boundaryP       (1,1) double  = NaN             % Prescribed pressure (Pa)
        boundaryT       (1,1) double  = NaN             % Prescribed temperature (K)

        heatGeneration  (1,1) double  = 0               % Internal heat generation (W)
        massGeneration  (1,1) double  = 0               % Mass source/sink (kg/s)
    end

    events
        NodeModified        % Fired when properties change
    end

    methods
        function obj = FlowNode(name)
            % FlowNode  Construct a new FlowNode with a unique UUID.
            %
            %   n = FlowNode()          creates a node with empty name
            %   n = FlowNode('Inlet')   creates a node named 'Inlet'

            obj.id = FlowNode.generateUUID();
            if nargin >= 1 && ~isempty(name)
                obj.name = name;
            end
        end

        function addLink(obj, linkID)
            % addLink  Register a link ID as connected to this node.
            %
            %   node.addLink('some-link-uuid')

            arguments
                obj
                linkID (1,:) char
            end

            linkStr = string(linkID);
            if ~any(obj.connectedLinkIDs == linkStr)
                obj.connectedLinkIDs(end+1) = linkStr;
            end
        end

        function removeLink(obj, linkID)
            % removeLink  Unregister a link ID from this node.
            %
            %   node.removeLink('some-link-uuid')

            arguments
                obj
                linkID (1,:) char
            end

            linkStr = string(linkID);
            mask = obj.connectedLinkIDs == linkStr;
            obj.connectedLinkIDs(mask) = [];
        end

        function n = getNumConnections(obj)
            % getNumConnections  Return the number of links connected to this node.

            n = numel(obj.connectedLinkIDs);
        end

        function s = toStruct(obj)
            % toStruct  Serialize the node to a plain struct for saving.

            s.id                = obj.id;
            s.name              = obj.name;
            s.position          = obj.position;
            s.pressure          = obj.pressure;
            s.temperature       = obj.temperature;
            s.volume            = obj.volume;
            s.connectedLinkIDs  = obj.connectedLinkIDs;
            s.isBoundary        = obj.isBoundary;
            s.boundaryP         = obj.boundaryP;
            s.boundaryT         = obj.boundaryT;
            s.heatGeneration    = obj.heatGeneration;
            s.massGeneration    = obj.massGeneration;
        end
    end

    methods (Static)
        function obj = fromStruct(s)
            % fromStruct  Reconstruct a FlowNode from a struct.
            %
            %   n = FlowNode.fromStruct(s)

            obj = FlowNode();
            obj.id              = s.id;
            if isfield(s, 'name'),              obj.name = s.name; end
            if isfield(s, 'position'),          obj.position = s.position; end
            if isfield(s, 'pressure'),          obj.pressure = s.pressure; end
            if isfield(s, 'temperature'),       obj.temperature = s.temperature; end
            if isfield(s, 'volume'),            obj.volume = s.volume; end
            if isfield(s, 'connectedLinkIDs'),  obj.connectedLinkIDs = string(s.connectedLinkIDs); end
            if isfield(s, 'isBoundary'),        obj.isBoundary = s.isBoundary; end
            if isfield(s, 'boundaryP'),         obj.boundaryP = s.boundaryP; end
            if isfield(s, 'boundaryT'),         obj.boundaryT = s.boundaryT; end
            if isfield(s, 'heatGeneration'),    obj.heatGeneration = s.heatGeneration; end
            if isfield(s, 'massGeneration'),    obj.massGeneration = s.massGeneration; end
        end
    end

    methods (Static, Access = private)
        function uuid = generateUUID()
            % generateUUID  Create a UUID string.
            %   Uses Java UUID if available, otherwise a random hex string.

            try
                uuid = char(java.util.UUID.randomUUID());
            catch
                % Fallback: generate a random hex UUID-like string
                hexChars = '0123456789abcdef';
                sections = [8, 4, 4, 4, 12];
                parts = cell(1, numel(sections));
                for k = 1:numel(sections)
                    idx = randi(16, 1, sections(k));
                    parts{k} = hexChars(idx);
                end
                uuid = strjoin(parts, '-');
            end
        end
    end
end
