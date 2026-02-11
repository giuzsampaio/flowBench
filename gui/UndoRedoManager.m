classdef UndoRedoManager < handle
    % UndoRedoManager  Undo/redo command stack for flow network editing.
    %
    %   Maintains two stacks (undo and redo) of command structs.  Each
    %   command encodes enough information to apply and reverse a single
    %   editing operation on the network.
    %
    %   Supported command types:
    %       'add_component'    - add a node + optional link/component
    %       'delete_component' - remove a node + its connected links
    %       'move_component'   - change node position
    %       'edit_property'    - change a property on node/link/component
    %       'add_link'         - add a link between two nodes
    %       'delete_link'      - remove a link
    %       'connect'          - wire a link to nodes
    %       'disconnect'       - unwire a link from nodes
    %       'rotate'           - change component rotation
    %       'set_multiplier'   - change link multiplier
    %
    %   Example:
    %       mgr = UndoRedoManager(network);
    %       cmd = mgr.makeMoveCommand(nodeID, oldPos, newPos);
    %       mgr.execute(cmd);
    %       mgr.undo();
    %       mgr.redo();

    properties (SetAccess = private)
        undoStack   cell = {}   % Cell array of command structs (max 50)
        redoStack   cell = {}   % Cell array of command structs (max 50)
    end

    properties
        network             % FlowNetwork handle
    end

    properties (Constant, Hidden)
        MAX_STACK_SIZE = 50
    end

    events
        StackChanged        % Fired when undo/redo availability changes
    end

    methods
        function obj = UndoRedoManager(network)
            % UndoRedoManager  Construct with a reference to the network.
            %
            %   mgr = UndoRedoManager(net)

            if nargin >= 1 && ~isempty(network)
                obj.network = network;
            end
        end

        % ---------------------------------------------------------
        %  Execute / Undo / Redo
        % ---------------------------------------------------------

        function execute(obj, command)
            % execute  Apply a command, push it onto the undo stack,
            %          and clear the redo stack.
            %
            %   mgr.execute(cmd)

            obj.applyCommand(command, 'do');

            % Push to undo stack
            obj.undoStack{end+1} = command;
            if numel(obj.undoStack) > obj.MAX_STACK_SIZE
                obj.undoStack(1) = [];
            end

            % Clear redo stack (new action invalidates redo history)
            obj.redoStack = {};

            notify(obj, 'StackChanged');
        end

        function undo(obj)
            % undo  Reverse the most recent command.

            if isempty(obj.undoStack)
                return
            end

            command = obj.undoStack{end};
            obj.undoStack(end) = [];

            obj.applyCommand(command, 'undo');

            obj.redoStack{end+1} = command;
            if numel(obj.redoStack) > obj.MAX_STACK_SIZE
                obj.redoStack(1) = [];
            end

            notify(obj, 'StackChanged');
        end

        function redo(obj)
            % redo  Re-apply the most recently undone command.

            if isempty(obj.redoStack)
                return
            end

            command = obj.redoStack{end};
            obj.redoStack(end) = [];

            obj.applyCommand(command, 'do');

            obj.undoStack{end+1} = command;
            if numel(obj.undoStack) > obj.MAX_STACK_SIZE
                obj.undoStack(1) = [];
            end

            notify(obj, 'StackChanged');
        end

        % ---------------------------------------------------------
        %  Query
        % ---------------------------------------------------------

        function tf = canUndo(obj)
            % canUndo  True if the undo stack is non-empty.
            tf = ~isempty(obj.undoStack);
        end

        function tf = canRedo(obj)
            % canRedo  True if the redo stack is non-empty.
            tf = ~isempty(obj.redoStack);
        end

        function clear(obj)
            % clear  Empty both undo and redo stacks.
            obj.undoStack = {};
            obj.redoStack = {};
            notify(obj, 'StackChanged');
        end

        % ---------------------------------------------------------
        %  Command Factory Helpers
        % ---------------------------------------------------------

        function cmd = makeMoveCommand(~, nodeID, oldPos, newPos)
            % makeMoveCommand  Create a move_component command struct.
            cmd.type = 'move_component';
            cmd.doData.nodeID   = nodeID;
            cmd.doData.position = newPos;
            cmd.undoData.nodeID   = nodeID;
            cmd.undoData.position = oldPos;
        end

        function cmd = makeAddComponentCommand(~, nodeStruct, linkStructs)
            % makeAddComponentCommand  Create an add_component command.
            %   nodeStruct  - struct from FlowNode.toStruct()
            %   linkStructs - cell array of link structs (may be empty)
            if nargin < 3
                linkStructs = {};
            end
            cmd.type = 'add_component';
            cmd.doData.nodeStruct   = nodeStruct;
            cmd.doData.linkStructs  = linkStructs;
            cmd.undoData.nodeID     = nodeStruct.id;
            cmd.undoData.linkIDs    = cellfun(@(s) s.id, linkStructs, ...
                                              'UniformOutput', false);
        end

        function cmd = makeDeleteComponentCommand(~, nodeStruct, linkStructs)
            % makeDeleteComponentCommand  Create a delete_component command.
            cmd.type = 'delete_component';
            cmd.doData.nodeID      = nodeStruct.id;
            cmd.doData.linkIDs     = cellfun(@(s) s.id, linkStructs, ...
                                             'UniformOutput', false);
            cmd.undoData.nodeStruct  = nodeStruct;
            cmd.undoData.linkStructs = linkStructs;
        end

        function cmd = makeEditPropertyCommand(~, targetType, targetID, ...
                                               propName, oldValue, newValue)
            % makeEditPropertyCommand  Create an edit_property command.
            %   targetType - 'node' or 'link'
            cmd.type = 'edit_property';
            cmd.doData.targetType  = targetType;
            cmd.doData.targetID    = targetID;
            cmd.doData.propName    = propName;
            cmd.doData.value       = newValue;
            cmd.undoData.targetType = targetType;
            cmd.undoData.targetID   = targetID;
            cmd.undoData.propName   = propName;
            cmd.undoData.value      = oldValue;
        end

        function cmd = makeAddLinkCommand(~, linkStruct)
            % makeAddLinkCommand  Create an add_link command.
            cmd.type = 'add_link';
            cmd.doData.linkStruct = linkStruct;
            cmd.undoData.linkID   = linkStruct.id;
        end

        function cmd = makeDeleteLinkCommand(~, linkStruct)
            % makeDeleteLinkCommand  Create a delete_link command.
            cmd.type = 'delete_link';
            cmd.doData.linkID      = linkStruct.id;
            cmd.undoData.linkStruct = linkStruct;
        end

        function cmd = makeConnectCommand(~, linkID, fromNodeID, toNodeID)
            % makeConnectCommand  Create a connect command.
            cmd.type = 'connect';
            cmd.doData.linkID     = linkID;
            cmd.doData.fromNodeID = fromNodeID;
            cmd.doData.toNodeID   = toNodeID;
            cmd.undoData.linkID   = linkID;
        end

        function cmd = makeDisconnectCommand(~, linkID, fromNodeID, toNodeID)
            % makeDisconnectCommand  Create a disconnect command.
            cmd.type = 'disconnect';
            cmd.doData.linkID      = linkID;
            cmd.undoData.linkID     = linkID;
            cmd.undoData.fromNodeID = fromNodeID;
            cmd.undoData.toNodeID   = toNodeID;
        end

        function cmd = makeRotateCommand(~, nodeID, oldRotation, newRotation)
            % makeRotateCommand  Create a rotate command.
            cmd.type = 'rotate';
            cmd.doData.nodeID    = nodeID;
            cmd.doData.rotation  = newRotation;
            cmd.undoData.nodeID   = nodeID;
            cmd.undoData.rotation = oldRotation;
        end

        function cmd = makeSetMultiplierCommand(~, linkID, oldMult, newMult)
            % makeSetMultiplierCommand  Create a set_multiplier command.
            cmd.type = 'set_multiplier';
            cmd.doData.linkID     = linkID;
            cmd.doData.multiplier = newMult;
            cmd.undoData.linkID     = linkID;
            cmd.undoData.multiplier = oldMult;
        end
    end

    % ---------------------------------------------------------
    %  Private command dispatch
    % ---------------------------------------------------------
    methods (Access = private)
        function applyCommand(obj, command, direction)
            % applyCommand  Dispatch a command to the network.
            %   direction is 'do' or 'undo'.

            if strcmp(direction, 'do')
                data = command.doData;
            else
                data = command.undoData;
            end

            net = obj.network;
            if isempty(net) || ~isvalid(net)
                return
            end

            switch command.type
                case 'add_component'
                    if strcmp(direction, 'do')
                        % Add the node
                        node = FlowNode.fromStruct(data.nodeStruct);
                        net.addNode(node);
                        % Add associated links
                        for k = 1:numel(data.linkStructs)
                            lnk = FlowLink.fromStruct(data.linkStructs{k});
                            net.addLink(lnk);
                        end
                    else
                        % Undo: remove the node and its links
                        for k = 1:numel(data.linkIDs)
                            try net.removeLink(data.linkIDs{k}); catch; end
                        end
                        try net.removeNode(data.nodeID); catch; end
                    end

                case 'delete_component'
                    if strcmp(direction, 'do')
                        % Delete links then node
                        for k = 1:numel(data.linkIDs)
                            try net.removeLink(data.linkIDs{k}); catch; end
                        end
                        try net.removeNode(data.nodeID); catch; end
                    else
                        % Undo: restore node and links
                        node = FlowNode.fromStruct(data.nodeStruct);
                        net.addNode(node);
                        for k = 1:numel(data.linkStructs)
                            lnk = FlowLink.fromStruct(data.linkStructs{k});
                            net.addLink(lnk);
                        end
                    end

                case 'move_component'
                    try
                        node = net.getNode(data.nodeID);
                        node.position = data.position;
                    catch
                    end

                case 'edit_property'
                    try
                        if strcmp(data.targetType, 'node')
                            target = net.getNode(data.targetID);
                        else
                            target = net.getLink(data.targetID);
                        end
                        target.(data.propName) = data.value;
                    catch
                    end

                case 'add_link'
                    if strcmp(direction, 'do')
                        lnk = FlowLink.fromStruct(data.linkStruct);
                        net.addLink(lnk);
                    else
                        try net.removeLink(data.linkID); catch; end
                    end

                case 'delete_link'
                    if strcmp(direction, 'do')
                        try net.removeLink(data.linkID); catch; end
                    else
                        lnk = FlowLink.fromStruct(data.linkStruct);
                        net.addLink(lnk);
                    end

                case 'connect'
                    if strcmp(direction, 'do')
                        try
                            lnk = net.getLink(data.linkID);
                            lnk.nodeFromID = data.fromNodeID;
                            lnk.nodeToID   = data.toNodeID;
                            fromNode = net.getNode(data.fromNodeID);
                            toNode   = net.getNode(data.toNodeID);
                            fromNode.addLink(data.linkID);
                            toNode.addLink(data.linkID);
                        catch
                        end
                    else
                        try
                            lnk = net.getLink(data.linkID);
                            oldFrom = lnk.nodeFromID;
                            oldTo   = lnk.nodeToID;
                            if ~isempty(oldFrom)
                                fromNode = net.getNode(oldFrom);
                                fromNode.removeLink(data.linkID);
                            end
                            if ~isempty(oldTo)
                                toNode = net.getNode(oldTo);
                                toNode.removeLink(data.linkID);
                            end
                            lnk.nodeFromID = '';
                            lnk.nodeToID   = '';
                        catch
                        end
                    end

                case 'disconnect'
                    if strcmp(direction, 'do')
                        try
                            lnk = net.getLink(data.linkID);
                            oldFrom = lnk.nodeFromID;
                            oldTo   = lnk.nodeToID;
                            if ~isempty(oldFrom)
                                fromNode = net.getNode(oldFrom);
                                fromNode.removeLink(data.linkID);
                            end
                            if ~isempty(oldTo)
                                toNode = net.getNode(oldTo);
                                toNode.removeLink(data.linkID);
                            end
                            lnk.nodeFromID = '';
                            lnk.nodeToID   = '';
                        catch
                        end
                    else
                        try
                            lnk = net.getLink(data.linkID);
                            lnk.nodeFromID = data.fromNodeID;
                            lnk.nodeToID   = data.toNodeID;
                            fromNode = net.getNode(data.fromNodeID);
                            toNode   = net.getNode(data.toNodeID);
                            fromNode.addLink(data.linkID);
                            toNode.addLink(data.linkID);
                        catch
                        end
                    end

                case 'rotate'
                    try
                        node = net.getNode(data.nodeID);
                        % Find attached link with component and set rotation
                        cLinks = node.connectedLinkIDs;
                        for k = 1:numel(cLinks)
                            lnk = net.getLink(char(cLinks(k)));
                            if ~isempty(lnk.component) && isvalid(lnk.component)
                                lnk.component.rotation = data.rotation;
                                break
                            end
                        end
                    catch
                    end

                case 'set_multiplier'
                    try
                        lnk = net.getLink(data.linkID);
                        lnk.multiplier = data.multiplier;
                    catch
                    end

                otherwise
                    warning('UndoRedoManager:UnknownCommand', ...
                        'Unknown command type: %s', command.type);
            end
        end
    end
end
