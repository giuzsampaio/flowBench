classdef MultiTool < handle
    % MultiTool  Default interaction tool for the network canvas.
    %
    %   Handles selection (single click, shift-click, box selection),
    %   dragging/moving of selected components, connection initiation
    %   from ports, double-click property editing, and keyboard shortcuts.
    %
    %   Example:
    %       mt = MultiTool(canvasHandle);
    %       mt.onMouseDown([5.2, 3.1], 'normal', struct());
    %       mt.onMouseMove([5.4, 3.3]);
    %       mt.onMouseUp([5.4, 3.3]);

    % -----------------------------------------------------------------
    %  Properties
    % -----------------------------------------------------------------
    properties
        canvas                          % NetworkCanvas handle
        mode    (1,:) char = 'idle'     % 'idle','selecting','moving','connecting','boxing'
        startPos (1,2) double = [0 0]   % World position where the action started
    end

    properties (Access = private)
        rubberBandLine                  % Graphics line for connection rubber-band
        selectionRect                   % Graphics rectangle for box selection
        connectionStartNodeID (1,:) char = ''  % Node ID where connection began
        connectionStartPortIdx (1,1) double = 0 % Port index on that node
        moveStartPositions    cell = {} % Cell of {nodeID, [x,y]} at move start
        lastClickTime         (1,1) double = 0  % tic value of last click
        lastClickPos          (1,2) double = [0 0]
    end

    % -----------------------------------------------------------------
    %  Constructor
    % -----------------------------------------------------------------
    methods
        function obj = MultiTool(canvasHandle)
            % MultiTool  Construct with a canvas reference.
            %
            %   mt = MultiTool(canvas)

            obj.canvas = canvasHandle;
        end
    end

    % -----------------------------------------------------------------
    %  Public Event Handlers
    % -----------------------------------------------------------------
    methods
        function onMouseDown(obj, worldPos, button, modifiers)
            % onMouseDown  Handle mouse button press in world coordinates.
            %
            %   mt.onMouseDown([x,y], 'normal', struct('Shift', false))
            %
            %   button: 'normal' (left), 'alt' (right), 'extend' (middle)
            %   modifiers: struct with logical fields Shift, Control, Alt

            if nargin < 4
                modifiers = struct('Shift', false, 'Control', false, 'Alt', false);
            end
            if ~isstruct(modifiers)
                modifiers = struct('Shift', false, 'Control', false, 'Alt', false);
            end
            if ~isfield(modifiers, 'Shift'), modifiers.Shift = false; end
            if ~isfield(modifiers, 'Control'), modifiers.Control = false; end

            obj.startPos = worldPos;

            % Detect double-click (within 0.4 seconds and 0.3 world units)
            currentTime = now * 86400;  % seconds since midnight
            isDoubleClick = (currentTime - obj.lastClickTime < 0.4) && ...
                            (norm(worldPos - obj.lastClickPos) < 0.3);
            obj.lastClickTime = currentTime;
            obj.lastClickPos  = worldPos;

            % Check if we clicked on a port
            [portNodeID, portIdx] = obj.findPortAt(worldPos);
            if ~isempty(portNodeID)
                % Start connection mode
                obj.mode = 'connecting';
                obj.connectionStartNodeID  = portNodeID;
                obj.connectionStartPortIdx = portIdx;
                obj.startConnection(worldPos);
                return
            end

            % Check if we clicked on a component or link
            hitID = obj.findElementAt(worldPos);

            if isDoubleClick && ~isempty(hitID)
                % Double-click: open property dialog
                obj.openPropertyDialog(hitID);
                obj.mode = 'idle';
                return
            end

            % Right-click context menu
            if strcmp(button, 'alt')
                hitID = obj.findElementAt(worldPos);
                if ~isempty(hitID) || ~isempty(obj.canvas.selectedIDs)
                    obj.showContextMenu(worldPos, hitID);
                end
                return
            end

            if ~isempty(hitID)
                % Clicked on an element
                if modifiers.Shift
                    % Shift-click: toggle in selection
                    if obj.canvas.isSelected(hitID)
                        obj.canvas.deselectID(hitID);
                    else
                        obj.canvas.addToSelection(hitID);
                    end
                else
                    % If not already selected, replace selection
                    if ~obj.canvas.isSelected(hitID)
                        obj.canvas.clearSelection();
                        obj.canvas.addToSelection(hitID);
                    end
                end

                % Begin move mode
                obj.mode = 'moving';
                obj.recordMoveStart();
            else
                % Clicked on empty space
                if ~modifiers.Shift
                    obj.canvas.clearSelection();
                end
                % Begin box selection
                obj.mode = 'boxing';
                obj.startBoxSelection(worldPos);
            end
        end

        function onMouseMove(obj, worldPos)
            % onMouseMove  Handle mouse motion in world coordinates.
            %
            %   mt.onMouseMove([x,y])

            switch obj.mode
                case 'moving'
                    delta = worldPos - obj.startPos;
                    obj.moveSelectedPreview(delta);

                case 'connecting'
                    obj.updateRubberBand(worldPos);

                case 'boxing'
                    obj.updateSelectionRect(worldPos);

                case 'idle'
                    % Optionally update cursor based on hover
                    obj.updateHoverCursor(worldPos);
            end
        end

        function onMouseUp(obj, worldPos)
            % onMouseUp  Handle mouse button release in world coordinates.
            %
            %   mt.onMouseUp([x,y])

            switch obj.mode
                case 'moving'
                    obj.finishMove(worldPos);

                case 'connecting'
                    obj.finishConnection(worldPos);

                case 'boxing'
                    obj.finishBoxSelection(worldPos);
            end

            obj.mode = 'idle';
        end

        function onKeyPress(obj, key, modifiers)
            % onKeyPress  Handle keyboard input.
            %
            %   mt.onKeyPress('delete', struct('Control', false))

            if nargin < 3
                modifiers = struct('Control', false, 'Shift', false);
            end
            if ~isstruct(modifiers)
                modifiers = struct('Control', false, 'Shift', false);
            end
            if ~isfield(modifiers, 'Control'), modifiers.Control = false; end
            if ~isfield(modifiers, 'Shift'), modifiers.Shift = false; end

            switch lower(key)
                case {'delete', 'backspace'}
                    obj.canvas.deleteSelected();

                case 'r'
                    obj.canvas.rotateSelected();

                case 'a'
                    if modifiers.Control
                        obj.canvas.selectAll();
                    end

                case 'z'
                    if modifiers.Control
                        if modifiers.Shift
                            % Ctrl+Shift+Z = Redo
                            obj.triggerRedo();
                        else
                            % Ctrl+Z = Undo
                            obj.triggerUndo();
                        end
                    end

                case 'y'
                    if modifiers.Control
                        obj.triggerRedo();
                    end

                case 'c'
                    if modifiers.Control
                        obj.triggerCopy();
                    end

                case 'v'
                    if modifiers.Control
                        obj.triggerPaste();
                    end

                case 'x'
                    if modifiers.Control
                        obj.triggerCut();
                    end

                case 'escape'
                    obj.canvas.clearSelection();
                    if ~isempty(obj.canvas.parentApp) && isvalid(obj.canvas.parentApp)
                        if ~isempty(obj.canvas.parentApp.toolbox) && ...
                                isvalid(obj.canvas.parentApp.toolbox)
                            obj.canvas.parentApp.toolbox.clearSelection();
                        end
                    end
                    obj.mode = 'idle';
                    obj.cleanupGraphics();
            end
        end
    end

    % -----------------------------------------------------------------
    %  Private: Connection Logic
    % -----------------------------------------------------------------
    methods (Access = private)
        function startConnection(obj, worldPos)
            % startConnection  Begin drawing a rubber-band connection line.

            try
                ax = obj.canvas.ax;
                hold(ax, 'on');
                obj.rubberBandLine = line(ax, ...
                    [worldPos(1) worldPos(1)], ...
                    [worldPos(2) worldPos(2)], ...
                    'Color', [0.2 0.6 1.0], ...
                    'LineWidth', 2, ...
                    'LineStyle', '--', ...
                    'HitTest', 'off', ...
                    'PickableParts', 'none');
            catch
            end
        end

        function updateRubberBand(obj, worldPos)
            % updateRubberBand  Update the rubber-band line endpoint.

            if ~isempty(obj.rubberBandLine) && isvalid(obj.rubberBandLine)
                obj.rubberBandLine.XData(2) = worldPos(1);
                obj.rubberBandLine.YData(2) = worldPos(2);
            end
        end

        function finishConnection(obj, worldPos)
            % finishConnection  Complete or cancel the connection.

            % Clean up rubber band
            if ~isempty(obj.rubberBandLine) && isvalid(obj.rubberBandLine)
                delete(obj.rubberBandLine);
                obj.rubberBandLine = [];
            end

            % Find target port
            [targetNodeID, targetPortIdx] = obj.findPortAt(worldPos);

            if isempty(targetNodeID) || strcmp(targetNodeID, obj.connectionStartNodeID)
                % No valid target or self-connection: cancel
                return
            end

            % Create the connection via the canvas
            try
                obj.canvas.createConnection(...
                    obj.connectionStartNodeID, obj.connectionStartPortIdx, ...
                    targetNodeID, targetPortIdx);
            catch me
                warning('MultiTool:ConnectionFailed', ...
                    'Could not create connection: %s', me.message);
            end

            obj.connectionStartNodeID  = '';
            obj.connectionStartPortIdx = 0;
        end
    end

    % -----------------------------------------------------------------
    %  Private: Selection Box Logic
    % -----------------------------------------------------------------
    methods (Access = private)
        function startBoxSelection(obj, worldPos)
            % startBoxSelection  Begin drawing a selection rectangle.

            try
                ax = obj.canvas.ax;
                hold(ax, 'on');
                obj.selectionRect = rectangle(ax, ...
                    'Position', [worldPos(1), worldPos(2), 0.001, 0.001], ...
                    'EdgeColor', [0.2 0.4 0.8], ...
                    'FaceColor', [0.7 0.85 1.0 0.2], ...
                    'LineWidth', 1, ...
                    'LineStyle', '--', ...
                    'HitTest', 'off', ...
                    'PickableParts', 'none');
            catch
            end
        end

        function updateSelectionRect(obj, worldPos)
            % updateSelectionRect  Update the box selection rectangle.

            if isempty(obj.selectionRect) || ~isvalid(obj.selectionRect)
                return
            end
            x0 = min(obj.startPos(1), worldPos(1));
            y0 = min(obj.startPos(2), worldPos(2));
            w  = abs(worldPos(1) - obj.startPos(1));
            h  = abs(worldPos(2) - obj.startPos(2));
            w  = max(w, 0.001);
            h  = max(h, 0.001);
            obj.selectionRect.Position = [x0, y0, w, h];
        end

        function finishBoxSelection(obj, worldPos)
            % finishBoxSelection  Select all elements inside the box.

            if ~isempty(obj.selectionRect) && isvalid(obj.selectionRect)
                delete(obj.selectionRect);
                obj.selectionRect = [];
            end

            x0 = min(obj.startPos(1), worldPos(1));
            y0 = min(obj.startPos(2), worldPos(2));
            x1 = max(obj.startPos(1), worldPos(1));
            y1 = max(obj.startPos(2), worldPos(2));

            rect = [x0, y0, x1 - x0, y1 - y0];

            % Only perform box selection if the rectangle has meaningful size
            if rect(3) > 0.05 && rect(4) > 0.05
                obj.canvas.selectInBox(rect);
            end
        end
    end

    % -----------------------------------------------------------------
    %  Private: Move Logic
    % -----------------------------------------------------------------
    methods (Access = private)
        function recordMoveStart(obj)
            % recordMoveStart  Snapshot the positions of all selected elements.

            obj.moveStartPositions = {};
            net = obj.canvas.network;
            if isempty(net) || ~isvalid(net)
                return
            end

            selectedIDs = obj.canvas.selectedIDs;
            for k = 1:numel(selectedIDs)
                try
                    node = net.getNode(char(selectedIDs(k)));
                    obj.moveStartPositions{end+1} = {char(selectedIDs(k)), node.position};
                catch
                    % Not a node (might be a link), skip
                end
            end
        end

        function moveSelectedPreview(obj, delta)
            % moveSelectedPreview  Preview the move by offsetting selected nodes.

            net = obj.canvas.network;
            if isempty(net) || ~isvalid(net)
                return
            end

            for k = 1:numel(obj.moveStartPositions)
                entry = obj.moveStartPositions{k};
                nodeID = entry{1};
                origPos = entry{2};
                try
                    node = net.getNode(nodeID);
                    node.position = origPos + delta;
                catch
                end
            end

            % Refresh canvas display
            obj.canvas.refresh();
        end

        function finishMove(obj, worldPos)
            % finishMove  Finalize the move and create an undo command.

            delta = worldPos - obj.startPos;

            % Only register if significant movement
            if norm(delta) < 0.01
                % Restore original positions
                obj.restoreOriginalPositions();
                return
            end

            % Create undo commands for each moved node
            app = obj.canvas.parentApp;
            if ~isempty(app) && isvalid(app) && ...
                    ~isempty(app.undoManager) && isvalid(app.undoManager)
                for k = 1:numel(obj.moveStartPositions)
                    entry = obj.moveStartPositions{k};
                    nodeID  = entry{1};
                    origPos = entry{2};
                    newPos  = origPos + delta;
                    cmd = app.undoManager.makeMoveCommand(nodeID, origPos, newPos);
                    % Push directly to the stack (command already applied)
                    app.undoManager.undoStack{end+1} = cmd;
                    if numel(app.undoManager.undoStack) > app.undoManager.MAX_STACK_SIZE
                        app.undoManager.undoStack(1) = [];
                    end
                end
                app.undoManager.redoStack = {};
            end

            obj.canvas.refresh();
            obj.moveStartPositions = {};
        end

        function restoreOriginalPositions(obj)
            % restoreOriginalPositions  Revert nodes to their positions
            %   at the start of the move.

            net = obj.canvas.network;
            if isempty(net) || ~isvalid(net)
                return
            end
            for k = 1:numel(obj.moveStartPositions)
                entry = obj.moveStartPositions{k};
                try
                    node = net.getNode(entry{1});
                    node.position = entry{2};
                catch
                end
            end
            obj.canvas.refresh();
        end
    end

    % -----------------------------------------------------------------
    %  Private: Hit-Testing
    % -----------------------------------------------------------------
    methods (Access = private)
        function [nodeID, portIdx] = findPortAt(obj, worldPos)
            % findPortAt  Find a port at the given world position.
            %   Returns nodeID and portIdx, or '' and 0 if no port found.

            nodeID  = '';
            portIdx = 0;
            portRadius = 0.15;  % world units

            net = obj.canvas.network;
            if isempty(net) || ~isvalid(net)
                return
            end

            try
                nodeIDs = net.getNodeIDs();
            catch
                return
            end

            for k = 1:numel(nodeIDs)
                try
                    node = net.getNode(nodeIDs{k});
                    % Get port positions (offset from node position)
                    cLinks = node.connectedLinkIDs;
                    % Check for component with port definitions
                    for j = 1:numel(cLinks)
                        try
                            lnk = net.getLink(char(cLinks(j)));
                            if ~isempty(lnk.component) && isvalid(lnk.component)
                                comp = lnk.component;
                                for p = 1:comp.numPorts
                                    ppos = node.position + comp.portPositions(p,:);
                                    if norm(worldPos - ppos) < portRadius
                                        nodeID = node.id;
                                        portIdx = p;
                                        return
                                    end
                                end
                            end
                        catch
                        end
                    end

                    % Default: treat node position itself as a port
                    if norm(worldPos - node.position) < portRadius
                        nodeID = node.id;
                        portIdx = 1;
                        return
                    end
                catch
                end
            end
        end

        function hitID = findElementAt(obj, worldPos)
            % findElementAt  Find a node or link at the given position.

            hitID = '';
            hitThreshold = 0.3;

            net = obj.canvas.network;
            if isempty(net) || ~isvalid(net)
                return
            end

            % Check nodes
            try
                nodeIDs = net.getNodeIDs();
            catch
                nodeIDs = {};
            end
            for k = 1:numel(nodeIDs)
                try
                    node = net.getNode(nodeIDs{k});
                    if norm(worldPos - node.position) < hitThreshold
                        hitID = node.id;
                        return
                    end
                catch
                end
            end

            % Check links
            try
                linkIDs = net.getLinkIDs();
            catch
                linkIDs = {};
            end
            for k = 1:numel(linkIDs)
                try
                    lnk = net.getLink(linkIDs{k});
                    if ~isempty(lnk.nodeFromID) && ~isempty(lnk.nodeToID)
                        fromNode = net.getNode(lnk.nodeFromID);
                        toNode   = net.getNode(lnk.nodeToID);
                        d = obj.pointToSegmentDist(worldPos, fromNode.position, toNode.position);
                        if d < hitThreshold * 0.7
                            hitID = lnk.id;
                            return
                        end
                    end
                catch
                end
            end
        end

        function updateHoverCursor(obj, worldPos)
            % updateHoverCursor  Change cursor based on what is under the mouse.

            try
                fig = ancestor(obj.canvas.ax, 'figure');
            catch
                return
            end

            [portNodeID, ~] = obj.findPortAt(worldPos);
            if ~isempty(portNodeID)
                fig.Pointer = 'cross';
                return
            end

            hitID = obj.findElementAt(worldPos);
            if ~isempty(hitID)
                fig.Pointer = 'fleur';  % move cursor
            else
                fig.Pointer = 'arrow';
            end
        end

        function d = pointToSegmentDist(~, p, a, b)
            % pointToSegmentDist  Distance from point p to line segment [a,b].

            ab = b - a;
            ap = p - a;
            t = dot(ap, ab) / (dot(ab, ab) + eps);
            t = max(0, min(1, t));
            closest = a + t * ab;
            d = norm(p - closest);
        end
    end

    % -----------------------------------------------------------------
    %  Private: Property Dialog
    % -----------------------------------------------------------------
    methods (Access = private)
        function openPropertyDialog(obj, elementID)
            % openPropertyDialog  Open a property editing dialog for an element.

            net = obj.canvas.network;
            if isempty(net) || ~isvalid(net)
                return
            end

            % Try to get element as link first (links have components)
            isLink = false;
            try
                element = net.getLink(elementID);
                isLink = true;
            catch
                try
                    element = net.getNode(elementID);
                catch
                    return
                end
            end

            % For links with a component, use the tabbed PropertyDialog
            if isLink && ~isempty(element.component) && isvalid(element.component)
                PropertyDialog(element.component, net);
                return
            end

            % For nodes (or links without components), show editable properties
            editableProps = obj.getEditableProps(element, isLink);

            dlgFig = uifigure('Name', sprintf('Properties: %s', element.name), ...
                'Position', [200 200 420 500], ...
                'Resize', 'on');

            gl = uigridlayout(dlgFig, ...
                'ColumnWidth', {'1x'}, ...
                'RowHeight', {'1x', 35}, ...
                'Padding', [10 10 10 10]);

            nProps = numel(editableProps);
            tableData = cell(nProps, 2);
            for k = 1:nProps
                pn = editableProps{k};
                tableData{k, 1} = pn;
                try
                    val = element.(pn);
                    if isnumeric(val) && isscalar(val)
                        tableData{k, 2} = num2str(val, '%.6g');
                    elseif isnumeric(val)
                        tableData{k, 2} = mat2str(val);
                    elseif ischar(val)
                        tableData{k, 2} = val;
                    elseif islogical(val)
                        if val, tableData{k, 2} = 'true';
                        else,   tableData{k, 2} = 'false'; end
                    else
                        tableData{k, 2} = '';
                    end
                catch
                    tableData{k, 2} = '';
                end
            end

            tbl = uitable(gl, ...
                'Data', tableData, ...
                'ColumnName', {'Property', 'Value'}, ...
                'ColumnEditable', [false, true], ...
                'ColumnWidth', {170, 200});
            tbl.Layout.Row = 1;

            applyBtn = uibutton(gl, ...
                'Text', 'Apply', ...
                'ButtonPushedFcn', @(~,~) obj.applyPropertyChanges(...
                    element, ~isLink, tbl, editableProps, dlgFig));
            applyBtn.Layout.Row = 2;
        end

        function props = getEditableProps(~, element, isLink)
            % getEditableProps  Return user-facing property names for an element.

            if isLink
                props = {'name', 'diameter', 'length', 'roughness', 'multiplier'};
            else
                % Node
                props = {'name', 'isBoundary', 'boundaryP', 'boundaryT', ...
                         'pressure', 'temperature', 'heatGeneration', 'massGeneration'};
            end
            % Filter to only properties that actually exist on the object
            allProps = properties(element);
            props = props(ismember(props, allProps));
        end

        function applyPropertyChanges(obj, element, isNode, tbl, propNames, dlgFig)
            % applyPropertyChanges  Write edited values back to the element.

            data = tbl.Data;
            app = obj.canvas.parentApp;

            for k = 1:size(data, 1)
                propName = data{k, 1};
                newValStr = data{k, 2};

                try
                    oldVal = element.(propName);
                catch
                    continue
                end

                try
                    if isnumeric(oldVal)
                        newVal = str2double(newValStr);
                        if isnan(newVal), continue; end
                    elseif islogical(oldVal)
                        newVal = strcmpi(newValStr, 'true') || strcmp(newValStr, '1');
                    elseif ischar(oldVal)
                        newVal = newValStr;
                    else
                        continue
                    end
                catch
                    continue
                end

                if isequal(oldVal, newVal)
                    continue
                end

                if ~isempty(app) && isvalid(app) && ...
                        ~isempty(app.undoManager) && isvalid(app.undoManager)
                    if isNode
                        targetType = 'node';
                    else
                        targetType = 'link';
                    end
                    cmd = app.undoManager.makeEditPropertyCommand(...
                        targetType, element.id, propName, oldVal, newVal);
                    app.undoManager.execute(cmd);
                else
                    element.(propName) = newVal;
                end
            end

            obj.canvas.refresh();

            if isvalid(dlgFig)
                close(dlgFig);
            end
        end
    end

    % -----------------------------------------------------------------
    %  Private: Clipboard / Undo Triggers
    % -----------------------------------------------------------------
    methods (Access = private)
        function triggerUndo(obj)
            app = obj.canvas.parentApp;
            if ~isempty(app) && isvalid(app) && ...
                    ~isempty(app.undoManager) && isvalid(app.undoManager)
                app.undoManager.undo();
                obj.canvas.refresh();
            end
        end

        function triggerRedo(obj)
            app = obj.canvas.parentApp;
            if ~isempty(app) && isvalid(app) && ...
                    ~isempty(app.undoManager) && isvalid(app.undoManager)
                app.undoManager.redo();
                obj.canvas.refresh();
            end
        end

        function triggerCopy(obj)
            % Placeholder for clipboard copy
            app = obj.canvas.parentApp;
            if ~isempty(app) && isvalid(app)
                try
                    app.copyToClipboard();
                catch
                end
            end
        end

        function triggerPaste(obj)
            % Placeholder for clipboard paste
            % (Full implementation requires clipboard serialization)
        end

        function triggerCut(obj)
            obj.triggerCopy();
            obj.canvas.deleteSelected();
        end

        function cleanupGraphics(obj)
            % cleanupGraphics  Remove any temporary graphics objects.

            if ~isempty(obj.rubberBandLine) && isvalid(obj.rubberBandLine)
                delete(obj.rubberBandLine);
                obj.rubberBandLine = [];
            end
            if ~isempty(obj.selectionRect) && isvalid(obj.selectionRect)
                delete(obj.selectionRect);
                obj.selectionRect = [];
            end
        end
    end

    % -----------------------------------------------------------------
    %  Private: Context Menu
    % -----------------------------------------------------------------
    methods (Access = private)
        function showContextMenu(obj, worldPos, hitID)
            fig = ancestor(obj.canvas.ax, 'figure');

            % Build menu items
            menuItems = {};

            if ~isempty(hitID)
                menuItems{end+1} = struct('text', 'Properties...', ...
                    'callback', @(~,~) obj.openPropertyDialog(hitID));
            end

            if numel(obj.canvas.selectedIDs) > 0
                menuItems{end+1} = struct('text', 'Save as Template...', ...
                    'callback', @(~,~) obj.saveSelectionAsTemplate());
            end

            if ~isempty(hitID)
                menuItems{end+1} = struct('text', 'Save to Component Advisor...', ...
                    'callback', @(~,~) obj.saveToAdvisor(hitID));
            end

            menuItems{end+1} = struct('text', 'Delete Selected', ...
                'callback', @(~,~) obj.canvas.deleteSelected());

            % Create context menu
            cm = uicontextmenu(fig);
            for k = 1:numel(menuItems)
                uimenu(cm, 'Text', menuItems{k}.text, ...
                    'MenuSelectedFcn', menuItems{k}.callback);
            end

            % Show at current position
            cm.ContextMenuOpeningFcn = @(~,~) [];
            obj.canvas.ax.ContextMenu = cm;
        end

        function saveSelectionAsTemplate(obj)
            net = obj.canvas.network;
            selectedIDs = obj.canvas.selectedIDs;

            % Separate into node IDs and link IDs
            nodeIDs = {};
            linkIDs = {};
            for k = 1:numel(selectedIDs)
                sid = char(selectedIDs(k));
                if net.nodes.isKey(sid)
                    nodeIDs{end+1} = sid; %#ok<AGROW>
                elseif net.links.isKey(sid)
                    linkIDs{end+1} = sid; %#ok<AGROW>
                end
            end

            % Also include links connecting selected nodes
            allLinkIDs = net.getLinkIDs();
            nodeSet = containers.Map(nodeIDs, ones(1, numel(nodeIDs)));
            for k = 1:numel(allLinkIDs)
                lnk = net.getLink(allLinkIDs{k});
                if lnk.isConnected && nodeSet.isKey(lnk.fromNodeID) && nodeSet.isKey(lnk.toNodeID)
                    if ~any(strcmp(linkIDs, allLinkIDs{k}))
                        linkIDs{end+1} = allLinkIDs{k}; %#ok<AGROW>
                    end
                end
            end

            if isempty(nodeIDs)
                return
            end

            % Prompt for metadata
            answer = inputdlg({'Template Name:', 'Description:', 'Category:'}, ...
                'Save as Template', 1, {'', '', 'Custom'});
            if isempty(answer) || isempty(answer{1})
                return
            end

            meta = struct('name', answer{1}, 'description', answer{2}, ...
                'author', '', 'category', answer{3});

            % Boundary nodes become interface ports
            interfaceNodeIDs = {};
            for k = 1:numel(nodeIDs)
                node = net.getNode(nodeIDs{k});
                if node.isBoundary
                    interfaceNodeIDs{end+1} = nodeIDs{k}; %#ok<AGROW>
                end
            end

            if ispref('FlowBench', 'templateFolder')
                tm = TemplateManager(getpref('FlowBench', 'templateFolder'));
            else
                tm = TemplateManager();
            end
            tm.saveTemplate(net, nodeIDs, linkIDs, interfaceNodeIDs, meta);
        end

        function saveToAdvisor(obj, elementID)
            net = obj.canvas.network;

            comp = [];
            try
                lnk = net.getLink(elementID);
                comp = lnk.component;
            catch
                try
                    node = net.getNode(elementID);
                    for j = 1:numel(node.connectedLinkIDs)
                        l = net.getLink(char(node.connectedLinkIDs(j)));
                        if ~isempty(l.component)
                            comp = l.component;
                            break
                        end
                    end
                catch
                end
            end

            if isempty(comp)
                return
            end

            answer = inputdlg({'Keywords (comma-separated):', 'Description:', 'Notes:'}, ...
                'Save to Component Advisor', 1, ...
                {'', comp.type, ''});
            if isempty(answer) || isempty(answer{1})
                return
            end

            keywords = strtrim(strsplit(answer{1}, ','));

            entry.keywords    = keywords;
            entry.component   = comp.type;
            entry.presets     = comp.geometry;
            entry.description = answer{2};
            entry.notes       = answer{3};
            entry.category    = comp.category;

            advisor = ComponentAdvisor();
            advisor.addEntry(entry);
            advisor.saveToFile();
        end
    end
end
