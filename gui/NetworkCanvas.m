classdef NetworkCanvas < handle
    % NetworkCanvas  Interactive drawing canvas for the flow network.
    %
    %   Renders nodes, links, component shapes, labels, rulers, gridlines,
    %   and page breaks onto a UIAxes.  Handles mouse and keyboard interaction
    %   through the currently active tool (MultiTool or ResultsProbe).
    %
    %   Example:
    %       canvas = NetworkCanvas(parentContainer, appHandle);
    %       canvas.refresh();
    %       canvas.setZoom(1.5);
    %       canvas.fitToWindow();

    % -----------------------------------------------------------------
    %  Properties
    % -----------------------------------------------------------------
    properties
        ax                              % uiaxes handle
        parentApp                       % FlowBenchApp handle
        network                         % FlowNetwork handle

        componentPatches                % containers.Map: nodeID -> struct of graphics handles
        linkLines                       % containers.Map: linkID -> struct of graphics handles

        selectedIDs     string = string.empty   % IDs of currently selected elements

        showRulers          (1,1) logical = true
        showGridlines       (1,1) logical = true
        showPagebreaks      (1,1) logical = false
        showResults         (1,1) logical = false
        showNames           (1,1) logical = true
        showFlowDirection   (1,1) logical = true
        showNetwork         (1,1) logical = true
        showWallpaper       (1,1) logical = false

        zoomLevel   (1,1) double = 1.0
        panOffset   (1,2) double = [0 0]

        gridSpacing (1,1) double = 0.5      % World units between grid lines
        pageSize    (1,2) double = [11 8.5]  % Page dimensions in inches
    end

    properties (Access = private)
        isConnecting        (1,1) logical = false
        connectionStartPort struct = struct('nodeID', '', 'portIdx', 0)
        isDragging          (1,1) logical = false
        dragStart           (1,2) double = [0 0]
        selectionBox                    % Rectangle graphics handle or []
        gridLines           cell = {}   % Cell of line handles for grid
        rulerLines          cell = {}   % Cell of graphics handles for rulers
        pagebreakLines      cell = {}   % Cell of line handles for pagebreaks
        splashMarkers       cell = {}   % Cell of graphics handles for splash indicators
    end

    % -----------------------------------------------------------------
    %  Constructor
    % -----------------------------------------------------------------
    methods
        function obj = NetworkCanvas(parentContainer, appHandle)
            % NetworkCanvas  Create the canvas inside parentContainer.
            %
            %   canvas = NetworkCanvas(parentPanel, appHandle)

            obj.parentApp = appHandle;
            obj.componentPatches = containers.Map('KeyType', 'char', 'ValueType', 'any');
            obj.linkLines        = containers.Map('KeyType', 'char', 'ValueType', 'any');

            % Create UIAxes filling the parent
            obj.ax = uiaxes(parentContainer, ...
                'XTick', [], 'YTick', [], ...
                'XColor', 'none', 'YColor', 'none', ...
                'Color', [1 1 1], ...
                'Box', 'on');
            obj.ax.Layout.Row = 1;
            obj.ax.Layout.Column = 1;
            obj.ax.Toolbar.Visible = 'off';

            % Set axis properties
            obj.ax.XLim = [-1 20];
            obj.ax.YLim = [-1 15];
            axis(obj.ax, 'equal');
            hold(obj.ax, 'on');

            % Set up interaction callbacks on the parent figure
            obj.setupCallbacks();
        end
    end

    % -----------------------------------------------------------------
    %  Public Drawing Methods
    % -----------------------------------------------------------------
    methods
        function refresh(obj)
            % refresh  Clear and redraw the entire network.

            % Clear all existing drawn objects
            obj.clearAllGraphics();

            % Draw background layers
            if obj.showGridlines
                obj.drawGrid();
            end
            if obj.showRulers
                obj.drawRulers();
            end
            if obj.showPagebreaks
                obj.drawPagebreaks();
            end

            if ~obj.showNetwork
                return
            end

            net = obj.network;
            if isempty(net) || ~isvalid(net)
                return
            end

            % Draw links first (so nodes appear on top)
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
                        obj.drawLink(lnk, fromNode.position, toNode.position);
                    end
                catch
                end
            end

            % Draw nodes / components
            try
                nodeIDs = net.getNodeIDs();
            catch
                nodeIDs = {};
            end
            for k = 1:numel(nodeIDs)
                try
                    node = net.getNode(nodeIDs{k});
                    rotation = 0;
                    % Find first link with a component to get rotation
                    for j = 1:numel(node.connectedLinkIDs)
                        try
                            lnk = net.getLink(char(node.connectedLinkIDs(j)));
                            if ~isempty(lnk.component) && isvalid(lnk.component)
                                rotation = lnk.component.rotation;
                                break
                            end
                        catch
                        end
                    end
                    obj.drawComponent(node, node.position, rotation);
                catch
                end
            end

            % Draw splash (unconnected port) indicators
            obj.drawAllSplashes();

            % Highlight selection
            obj.highlightSelection();

            % Overlay results if requested
            if obj.showResults
                obj.showResultsOverlay();
            end

            % Apply zoom
            obj.applyZoom();
        end

        function drawComponent(obj, node, position, rotation)
            % drawComponent  Draw a node/component at the given position.
            %
            %   canvas.drawComponent(nodeObj, [x,y], rotationDeg)

            ax = obj.ax;
            nodeID = node.id;

            % Determine component type for shape selection
            compType = '';
            compCategory = '';
            comp = [];
            net = obj.network;
            if ~isempty(net) && isvalid(net)
                for j = 1:numel(node.connectedLinkIDs)
                    try
                        lnk = net.getLink(char(node.connectedLinkIDs(j)));
                        if ~isempty(lnk.component) && isvalid(lnk.component)
                            comp = lnk.component;
                            compType = comp.type;
                            compCategory = comp.category;
                            break
                        end
                    catch
                    end
                end
            end

            % Size of the component shape
            halfW = 0.35;
            halfH = 0.25;
            cx = position(1);
            cy = position(2);

            handles = struct();

            % Draw shape based on component category/type
            if node.isBoundary
                % Boundary node: circle with 'B'
                theta = linspace(0, 2*pi, 30);
                r = 0.3;
                xc = cx + r * cos(theta);
                yc = cy + r * sin(theta);
                handles.body = patch(ax, xc, yc, [0.85 0.95 0.85], ...
                    'EdgeColor', [0 0.5 0], 'LineWidth', 1.5, ...
                    'HitTest', 'off', 'PickableParts', 'none');
                handles.label = text(ax, cx, cy, 'B', ...
                    'HorizontalAlignment', 'center', ...
                    'VerticalAlignment', 'middle', ...
                    'FontWeight', 'bold', 'FontSize', 11, ...
                    'Color', [0 0.4 0], ...
                    'HitTest', 'off', 'PickableParts', 'none');

            elseif strcmp(compCategory, 'Junction') || ...
                   any(strcmp(compType, {'Tee', 'Cross', 'WyeSymmetric', 'WyeAsymmetric'}))
                % Junction: T or + shape
                if strcmp(compType, 'Cross')
                    % Plus shape
                    xp = cx + [-0.1 0.1 0.1 0.1 0.35 0.35 0.1 0.1 -0.1 -0.1 -0.35 -0.35 -0.1];
                    yp = cy + [0.35 0.35 0.1 0.1 0.1 -0.1 -0.1 -0.1 -0.35 -0.35 -0.35 0.1 0.1];
                    xp = [xp xp(1)]; yp = [yp yp(1)]; % close polygon
                    handles.body = patch(ax, xp, yp, [0.9 0.9 1.0], ...
                        'EdgeColor', [0.3 0.3 0.7], 'LineWidth', 1.5, ...
                        'HitTest', 'off', 'PickableParts', 'none');
                else
                    % T shape
                    xp = cx + [-halfW halfW halfW  0.1  0.1 -0.1 -0.1 -halfW];
                    yp = cy + [ halfH halfH -0.05 -0.05 -halfH -halfH -0.05  -0.05];
                    handles.body = patch(ax, xp, yp, [0.9 0.9 1.0], ...
                        'EdgeColor', [0.3 0.3 0.7], 'LineWidth', 1.5, ...
                        'HitTest', 'off', 'PickableParts', 'none');
                end

            elseif any(strcmp(compCategory, {'FlowDriving', 'Flow Driving'})) || ...
                   any(strcmp(compType, {'Fan', 'Pump', 'VacuumPump'}))
                % Fan/Pump: circle with triangle
                theta = linspace(0, 2*pi, 40);
                r = 0.32;
                xc = cx + r * cos(theta);
                yc = cy + r * sin(theta);
                handles.body = patch(ax, xc, yc, [1.0 0.92 0.85], ...
                    'EdgeColor', [0.7 0.3 0.0], 'LineWidth', 1.5, ...
                    'HitTest', 'off', 'PickableParts', 'none');
                % Inner triangle (arrow pointing right)
                triX = cx + [-0.12 0.18 -0.12];
                triY = cy + [0.14  0.0  -0.14];
                handles.arrow = patch(ax, triX, triY, [0.7 0.3 0.0], ...
                    'EdgeColor', 'none', ...
                    'HitTest', 'off', 'PickableParts', 'none');

            elseif any(strcmp(compType, {'Valve'}))
                % Valve: bowtie shape
                xp = cx + [-halfW 0 halfW 0];
                yp = cy + [-halfH 0.15*halfH -halfH 0.15*halfH];
                % Draw as two triangles forming a bowtie
                xBow = cx + [-halfW 0 0 -halfW; 0 halfW halfW 0]';
                yBow = cy + [-halfH halfH -halfH halfH; -halfH halfH -halfH halfH]';
                triL_x = cx + [-halfW 0 0 -halfW];
                triL_y = cy + [-halfH halfH -halfH -halfH];
                triR_x = cx + [0 halfW 0 0];
                triR_y = cy + [halfH -halfH halfH halfH];
                handles.bodyL = patch(ax, triL_x, triL_y, [1 0.85 0.85], ...
                    'EdgeColor', [0.7 0.0 0.0], 'LineWidth', 1.5, ...
                    'HitTest', 'off', 'PickableParts', 'none');
                handles.bodyR = patch(ax, triR_x, triR_y, [1 0.85 0.85], ...
                    'EdgeColor', [0.7 0.0 0.0], 'LineWidth', 1.5, ...
                    'HitTest', 'off', 'PickableParts', 'none');

            elseif strcmp(compCategory, 'Resistive')
                % Resistive: rectangle with zigzag pattern
                xp = cx + [-halfW halfW halfW -halfW -halfW];
                yp = cy + [-halfH -halfH halfH halfH -halfH];
                handles.body = patch(ax, xp(1:4), yp(1:4), [0.95 0.95 0.88], ...
                    'EdgeColor', [0.4 0.4 0.2], 'LineWidth', 1.5, ...
                    'HitTest', 'off', 'PickableParts', 'none');
                % Zigzag inside
                nZ = 4;
                zx = linspace(-halfW*0.7, halfW*0.7, nZ*2+1);
                zy = zeros(size(zx));
                for i = 1:numel(zy)
                    if mod(i,2) == 0
                        zy(i) = halfH * 0.4 * (-1)^(floor(i/2));
                    end
                end
                handles.zigzag = line(ax, cx + zx, cy + zy, ...
                    'Color', [0.4 0.4 0.2], 'LineWidth', 1.0, ...
                    'HitTest', 'off', 'PickableParts', 'none');

            elseif strcmp(compCategory, 'Advanced')
                % Advanced: rounded rectangle
                xp = cx + [-halfW halfW halfW -halfW -halfW];
                yp = cy + [-halfH -halfH halfH halfH -halfH];
                handles.body = patch(ax, xp(1:4), yp(1:4), [0.92 0.92 0.96], ...
                    'EdgeColor', [0.4 0.4 0.6], 'LineWidth', 1.5, ...
                    'LineStyle', '-.', ...
                    'HitTest', 'off', 'PickableParts', 'none');

            else
                % Default: simple rectangle
                xp = cx + [-halfW halfW halfW -halfW];
                yp = cy + [-halfH -halfH halfH halfH];
                handles.body = patch(ax, xp, yp, [0.93 0.93 0.93], ...
                    'EdgeColor', [0.3 0.3 0.3], 'LineWidth', 1.5, ...
                    'HitTest', 'off', 'PickableParts', 'none');
            end

            % Apply rotation to component shape
            if rotation ~= 0
                obj.rotateGraphics(handles, cx, cy, rotation);
            end

            % Draw port indicators (small circles at port positions)
            if ~isempty(comp) && isvalid(comp)
                for p = 1:comp.numPorts
                    ppos = position + comp.portPositions(p,:);
                    theta = linspace(0, 2*pi, 12);
                    pr = 0.06;
                    px = ppos(1) + pr * cos(theta);
                    py = ppos(2) + pr * sin(theta);
                    handles.(['port' num2str(p)]) = patch(ax, px, py, [0.2 0.2 0.8], ...
                        'EdgeColor', [0.1 0.1 0.5], 'LineWidth', 0.5, ...
                        'HitTest', 'off', 'PickableParts', 'none');
                end
            else
                % Default: single port at node position
                theta = linspace(0, 2*pi, 12);
                pr = 0.06;
                px = cx + pr * cos(theta);
                py = cy + pr * sin(theta);
                handles.port1 = patch(ax, px, py, [0.2 0.2 0.8], ...
                    'EdgeColor', [0.1 0.1 0.5], 'LineWidth', 0.5, ...
                    'HitTest', 'off', 'PickableParts', 'none');
            end

            % Draw name label
            if obj.showNames && ~isempty(node.name)
                handles.nameText = text(ax, cx, cy - halfH - 0.15, node.name, ...
                    'HorizontalAlignment', 'center', ...
                    'VerticalAlignment', 'top', ...
                    'FontSize', 8, 'Color', [0.2 0.2 0.2], ...
                    'HitTest', 'off', 'PickableParts', 'none');
            end

            % Store handles
            obj.componentPatches(nodeID) = handles;
        end

        function drawLink(obj, lnk, fromPos, toPos)
            % drawLink  Draw a connection line between two node positions.
            %
            %   canvas.drawLink(linkObj, [x1,y1], [x2,y2])

            ax = obj.ax;
            linkID = lnk.id;
            handles = struct();

            % Line color based on state
            if lnk.massFlowRate ~= 0 && obj.showResults
                lineColor = [0.0 0.5 0.8];
                lineWidth = 2.0;
            else
                lineColor = [0.3 0.3 0.3];
                lineWidth = 1.5;
            end

            handles.line = line(ax, ...
                [fromPos(1) toPos(1)], [fromPos(2) toPos(2)], ...
                'Color', lineColor, 'LineWidth', lineWidth, ...
                'HitTest', 'off', 'PickableParts', 'none');

            % Flow direction arrow (midpoint arrow)
            if obj.showFlowDirection && lnk.massFlowRate ~= 0
                mid = (fromPos + toPos) / 2;
                dir = lnk.getFlowDirection();
                vec = toPos - fromPos;
                vecLen = norm(vec);
                if vecLen > 0.01
                    unitVec = vec / vecLen * dir;
                    % Arrow head
                    perpVec = [-unitVec(2), unitVec(1)] * 0.08;
                    arrowLen = 0.12;
                    tip = mid + unitVec * arrowLen;
                    base1 = mid - unitVec * arrowLen * 0.3 + perpVec;
                    base2 = mid - unitVec * arrowLen * 0.3 - perpVec;
                    handles.arrow = patch(ax, ...
                        [tip(1) base1(1) base2(1)], ...
                        [tip(2) base1(2) base2(2)], ...
                        lineColor, 'EdgeColor', lineColor, ...
                        'HitTest', 'off', 'PickableParts', 'none');
                end
            end

            % Link name label
            if obj.showNames && ~isempty(lnk.name)
                mid = (fromPos + toPos) / 2;
                handles.nameText = text(ax, mid(1), mid(2) + 0.15, lnk.name, ...
                    'HorizontalAlignment', 'center', ...
                    'FontSize', 7, 'Color', [0.4 0.4 0.4], ...
                    'HitTest', 'off', 'PickableParts', 'none');
            end

            % Results overlay on link
            if obj.showResults && lnk.massFlowRate ~= 0
                mid = (fromPos + toPos) / 2;
                resStr = sprintf('%.3g kg/s', lnk.massFlowRate);
                handles.resultText = text(ax, mid(1), mid(2) - 0.15, resStr, ...
                    'HorizontalAlignment', 'center', ...
                    'FontSize', 7, 'FontWeight', 'bold', ...
                    'Color', [0.0 0.3 0.6], ...
                    'BackgroundColor', [1 1 1 0.7], ...
                    'HitTest', 'off', 'PickableParts', 'none');
            end

            obj.linkLines(linkID) = handles;
        end

        function drawSplash(obj, node, portIdx)
            % drawSplash  Draw an unfulfilled connection indicator.
            %
            %   canvas.drawSplash(nodeObj, portIndex)

            ax = obj.ax;
            pos = node.position;

            % Draw a small red 'X' near the port
            comp = [];
            net = obj.network;
            if ~isempty(net) && isvalid(net)
                for j = 1:numel(node.connectedLinkIDs)
                    try
                        lnk = net.getLink(char(node.connectedLinkIDs(j)));
                        if ~isempty(lnk.component) && isvalid(lnk.component)
                            comp = lnk.component;
                            break
                        end
                    catch
                    end
                end
            end

            if ~isempty(comp) && portIdx <= size(comp.portPositions, 1)
                ppos = pos + comp.portPositions(portIdx, :);
            else
                ppos = pos;
            end

            s = 0.08;
            h1 = line(ax, ppos(1) + [-s s], ppos(2) + [-s s], ...
                'Color', [0.9 0.0 0.0], 'LineWidth', 2, ...
                'HitTest', 'off', 'PickableParts', 'none');
            h2 = line(ax, ppos(1) + [-s s], ppos(2) + [s -s], ...
                'Color', [0.9 0.0 0.0], 'LineWidth', 2, ...
                'HitTest', 'off', 'PickableParts', 'none');
            obj.splashMarkers{end+1} = h1;
            obj.splashMarkers{end+1} = h2;
        end

        function drawGrid(obj)
            % drawGrid  Draw gridlines on the canvas.

            ax = obj.ax;
            xlims = ax.XLim;
            ylims = ax.YLim;
            gs = obj.gridSpacing;

            xStart = floor(xlims(1) / gs) * gs;
            xEnd   = ceil(xlims(2) / gs) * gs;
            yStart = floor(ylims(1) / gs) * gs;
            yEnd   = ceil(ylims(2) / gs) * gs;

            gridColor = [0.9 0.9 0.9];

            % Vertical lines
            for x = xStart:gs:xEnd
                h = line(ax, [x x], ylims, ...
                    'Color', gridColor, 'LineWidth', 0.5, ...
                    'HitTest', 'off', 'PickableParts', 'none');
                obj.gridLines{end+1} = h;
            end

            % Horizontal lines
            for y = yStart:gs:yEnd
                h = line(ax, xlims, [y y], ...
                    'Color', gridColor, 'LineWidth', 0.5, ...
                    'HitTest', 'off', 'PickableParts', 'none');
                obj.gridLines{end+1} = h;
            end
        end

        function drawRulers(obj)
            % drawRulers  Draw ruler markings along the top and left edges.

            ax = obj.ax;
            xlims = ax.XLim;
            ylims = ax.YLim;

            rulerColor = [0.6 0.6 0.6];
            tickLen = (ylims(2) - ylims(1)) * 0.015;

            % Bottom ruler (X axis)
            xStart = ceil(xlims(1));
            xEnd   = floor(xlims(2));
            for x = xStart:xEnd
                h = line(ax, [x x], [ylims(1) ylims(1) + tickLen], ...
                    'Color', rulerColor, 'LineWidth', 0.5, ...
                    'HitTest', 'off', 'PickableParts', 'none');
                obj.rulerLines{end+1} = h;
                if mod(x, 2) == 0
                    ht = text(ax, x, ylims(1) + tickLen * 1.5, num2str(x), ...
                        'FontSize', 7, 'Color', rulerColor, ...
                        'HorizontalAlignment', 'center', ...
                        'HitTest', 'off', 'PickableParts', 'none');
                    obj.rulerLines{end+1} = ht;
                end
            end

            % Left ruler (Y axis)
            tickLenX = (xlims(2) - xlims(1)) * 0.015;
            yStart = ceil(ylims(1));
            yEnd   = floor(ylims(2));
            for y = yStart:yEnd
                h = line(ax, [xlims(1) xlims(1) + tickLenX], [y y], ...
                    'Color', rulerColor, 'LineWidth', 0.5, ...
                    'HitTest', 'off', 'PickableParts', 'none');
                obj.rulerLines{end+1} = h;
                if mod(y, 2) == 0
                    ht = text(ax, xlims(1) + tickLenX * 1.5, y, num2str(y), ...
                        'FontSize', 7, 'Color', rulerColor, ...
                        'VerticalAlignment', 'middle', ...
                        'HitTest', 'off', 'PickableParts', 'none');
                    obj.rulerLines{end+1} = ht;
                end
            end
        end

        function drawPagebreaks(obj)
            % drawPagebreaks  Draw page boundary lines.

            ax = obj.ax;
            xlims = ax.XLim;
            ylims = ax.YLim;

            pw = obj.pageSize(1);
            ph = obj.pageSize(2);
            pageColor = [0.7 0.7 1.0];

            % Vertical page breaks
            for x = pw:pw:xlims(2)
                h = line(ax, [x x], ylims, ...
                    'Color', pageColor, 'LineWidth', 1, ...
                    'LineStyle', '-.', ...
                    'HitTest', 'off', 'PickableParts', 'none');
                obj.pagebreakLines{end+1} = h;
            end

            % Horizontal page breaks
            for y = ph:ph:ylims(2)
                h = line(ax, xlims, [y y], ...
                    'Color', pageColor, 'LineWidth', 1, ...
                    'LineStyle', '-.', ...
                    'HitTest', 'off', 'PickableParts', 'none');
                obj.pagebreakLines{end+1} = h;
            end
        end

        function highlightSelection(obj)
            % highlightSelection  Draw highlight boxes around selected elements.

            ax = obj.ax;
            net = obj.network;
            if isempty(net) || ~isvalid(net)
                return
            end

            for k = 1:numel(obj.selectedIDs)
                sid = char(obj.selectedIDs(k));
                try
                    node = net.getNode(sid);
                    pos = node.position;
                    hs = 0.42;
                    rectangle(ax, ...
                        'Position', [pos(1)-hs, pos(2)-hs, 2*hs, 2*hs], ...
                        'EdgeColor', [0.0 0.5 1.0], ...
                        'LineWidth', 2.0, ...
                        'LineStyle', '-', ...
                        'FaceColor', [0.7 0.85 1.0 0.15], ...
                        'HitTest', 'off', 'PickableParts', 'none');
                catch
                    % Might be a link -- highlight the line
                    try
                        if obj.linkLines.isKey(sid)
                            lh = obj.linkLines(sid);
                            if isfield(lh, 'line') && isvalid(lh.line)
                                lh.line.Color = [0.0 0.5 1.0];
                                lh.line.LineWidth = 3.0;
                            end
                        end
                    catch
                    end
                end
            end
        end

        function showResultsOverlay(obj)
            % showResultsOverlay  Display numerical results on components/links.

            net = obj.network;
            if isempty(net) || ~isvalid(net)
                return
            end
            ax = obj.ax;

            % Overlay on nodes
            try
                nodeIDs = net.getNodeIDs();
            catch
                nodeIDs = {};
            end
            for k = 1:numel(nodeIDs)
                try
                    node = net.getNode(nodeIDs{k});
                    pos = node.position;
                    resStr = sprintf('P=%.0f\nT=%.1f', node.pressure, node.temperature);
                    text(ax, pos(1) + 0.4, pos(2) + 0.3, resStr, ...
                        'FontSize', 7, 'Color', [0.0 0.4 0.0], ...
                        'FontWeight', 'bold', ...
                        'BackgroundColor', [1 1 0.9 0.8], ...
                        'EdgeColor', [0.5 0.5 0.5], ...
                        'HitTest', 'off', 'PickableParts', 'none');
                catch
                end
            end
        end
    end

    % -----------------------------------------------------------------
    %  Public Interaction Methods
    % -----------------------------------------------------------------
    methods
        function startConnection(obj, nodeID, portIdx)
            % startConnection  Begin an interactive connection drag.

            obj.isConnecting = true;
            obj.connectionStartPort.nodeID  = nodeID;
            obj.connectionStartPort.portIdx = portIdx;
        end

        function finishConnection(obj, nodeID, portIdx)
            % finishConnection  Complete a connection to the given port.

            obj.isConnecting = false;
            if isempty(obj.connectionStartPort.nodeID)
                return
            end

            fromNodeID = obj.connectionStartPort.nodeID;
            toNodeID   = nodeID;

            if strcmp(fromNodeID, toNodeID)
                return  % No self-connection
            end

            obj.createConnection(fromNodeID, obj.connectionStartPort.portIdx, ...
                                 toNodeID, portIdx);
        end

        function createConnection(obj, fromNodeID, ~, toNodeID, ~)
            % createConnection  Create a link between two nodes in the network.
            %   If either node has an orphaned component link (created at
            %   placement time), reuse it instead of creating a bare link.

            net = obj.network;
            if isempty(net) || ~isvalid(net)
                return
            end

            try
                % Look for an orphaned (half-connected) component link
                lnk = obj.findOrphanedComponentLink(net, fromNodeID);
                if isempty(lnk)
                    lnk = obj.findOrphanedComponentLink(net, toNodeID);
                end

                if isempty(lnk)
                    % No component link to reuse; create a plain link
                    lnk = StandardLink();
                    lnk.nodeFromID = fromNodeID;
                    lnk.nodeToID   = toNodeID;
                    net.addLink(lnk);
                else
                    % Reuse existing link: set the missing end
                    if strcmp(lnk.nodeFromID, fromNodeID)
                        lnk.nodeToID = toNodeID;
                    elseif strcmp(lnk.nodeFromID, toNodeID)
                        lnk.nodeToID = fromNodeID;
                    else
                        lnk.nodeFromID = fromNodeID;
                        lnk.nodeToID   = toNodeID;
                    end
                    % Register the newly connected node
                    if net.nodes.isKey(fromNodeID)
                        net.nodes(fromNodeID).addLink(lnk.id);
                    end
                    if net.nodes.isKey(toNodeID)
                        net.nodes(toNodeID).addLink(lnk.id);
                    end
                end

                % Create undo command
                app = obj.parentApp;
                if ~isempty(app) && isvalid(app) && ...
                        ~isempty(app.undoManager) && isvalid(app.undoManager)
                    cmd = app.undoManager.makeAddLinkCommand(lnk.toStruct());
                    app.undoManager.undoStack{end+1} = cmd;
                    app.undoManager.redoStack = {};
                end

                obj.refresh();
            catch me
                warning('NetworkCanvas:ConnectionFailed', ...
                    'Failed to create connection: %s', me.message);
            end
        end

        function lnk = findOrphanedComponentLink(~, net, nodeID)
            % findOrphanedComponentLink  Find a half-connected link with a
            %   component on this node (only one end connected).
            lnk = [];
            try
                node = net.getNode(nodeID);
            catch
                return
            end
            for j = 1:numel(node.connectedLinkIDs)
                try
                    candidate = net.getLink(char(node.connectedLinkIDs(j)));
                    if ~isempty(candidate.component) && ~candidate.isConnected
                        lnk = candidate;
                        return
                    end
                catch
                end
            end
        end

        function placeComponent(obj, componentType, position)
            % placeComponent  Add a new component to the network and draw it.
            %
            %   canvas.placeComponent('Bend', [5, 3])

            net = obj.network;
            if isempty(net) || ~isvalid(net)
                return
            end

            % Snap position to grid
            gs = obj.gridSpacing;
            position = round(position / gs) * gs;

            % Handle template placement
            if startsWith(componentType, 'TMPL:')
                templateName = extractAfter(componentType, 'TMPL:');
                obj.placeTemplate(templateName, position);
                return
            end

            % Create the node
            node = FlowNode(componentType);
            node.position = position;

            % Determine if this is a boundary node
            if strcmp(componentType, 'BoundaryNode')
                node.isBoundary = true;
                node.boundaryP = 101325;  % 1 atm
                node.boundaryT = 293.15;  % 20 C
            end

            % Add node to network first so addLink can find it
            net.addNode(node);

            % Create the link with component (if applicable)
            linkStructs = {};
            if ~strcmp(componentType, 'BoundaryNode') && ~strcmp(componentType, 'GenericNode')
                lnk = StandardLink(componentType);

                % Create the component if the class exists
                try
                    compObj = feval(componentType);
                    lnk.component = compObj;
                catch
                    % Component class not available; use generic
                end

                % Attach one end to this node so the canvas can find the
                % component for drawing and port detection
                lnk.nodeFromID = node.id;
                net.addLink(lnk);
                linkStructs = {lnk.toStruct()};
            end

            % Create undo command
            app = obj.parentApp;
            if ~isempty(app) && isvalid(app) && ...
                    ~isempty(app.undoManager) && isvalid(app.undoManager)
                cmd = app.undoManager.makeAddComponentCommand(...
                    node.toStruct(), linkStructs);
                app.undoManager.execute(cmd);
            end

            % Open Component Wizard if a component was created and auto-open is enabled
            if exist('lnk', 'var') && ~isempty(lnk) && ~isempty(lnk.component)
                wizAutoVal = true;
                if ispref('FlowBench', 'wizardAutoOpen')
                    wizAutoVal = getpref('FlowBench', 'wizardAutoOpen');
                end
                if wizAutoVal
                    try
                        wizard = ComponentWizard(lnk.component, lnk, net);
                        uiwait(wizard.fig);
                    catch
                    end
                end
            end

            obj.refresh();
        end

        function placeTemplate(obj, templateName, position)
            % placeTemplate  Place a template sub-network at the given position.

            if ispref('FlowBench', 'templateFolder')
                tm = TemplateManager(getpref('FlowBench', 'templateFolder'));
            else
                tm = TemplateManager();
            end
            templates = tm.listTemplates();
            filename = '';
            for k = 1:numel(templates)
                if strcmp(templates{k}.name, templateName)
                    filename = templates{k}.filename;
                    break
                end
            end
            if isempty(filename)
                return
            end

            tmplData = tm.loadTemplate(filename);
            net = obj.network;

            % Compute offset from first node to target position
            firstNodePos = [0 0];
            if ~isempty(tmplData.nodes)
                firstNodePos = tmplData.nodes{1}.position;
            end
            offset = position - firstNodePos;

            % ID remapping
            oldToNewNode = containers.Map();

            % Create nodes with new IDs
            for k = 1:numel(tmplData.nodes)
                ns = tmplData.nodes{k};
                node = FlowNode(ns.name);
                oldToNewNode(ns.id) = node.id;
                node.position = ns.position + offset;
                if isfield(ns, 'isBoundary'), node.isBoundary = ns.isBoundary; end
                if isfield(ns, 'boundaryP'), node.boundaryP = ns.boundaryP; end
                if isfield(ns, 'boundaryT'), node.boundaryT = ns.boundaryT; end
                net.addNode(node);
            end

            % Create links with remapped node IDs
            for k = 1:numel(tmplData.links)
                ls = tmplData.links{k};
                lnk = FlowLink.fromStruct(ls);
                % Generate new ID
                newLnk = StandardLink();
                lnk.id = newLnk.id;

                if ~isempty(ls.nodeFromID) && oldToNewNode.isKey(ls.nodeFromID)
                    lnk.nodeFromID = oldToNewNode(ls.nodeFromID);
                end
                if ~isempty(ls.nodeToID) && oldToNewNode.isKey(ls.nodeToID)
                    lnk.nodeToID = oldToNewNode(ls.nodeToID);
                end
                net.addLink(lnk);
            end

            obj.refresh();
        end

        function deleteSelected(obj)
            % deleteSelected  Remove all selected elements from the network.

            net = obj.network;
            if isempty(net) || ~isvalid(net)
                return
            end
            if isempty(obj.selectedIDs)
                return
            end

            app = obj.parentApp;

            for k = numel(obj.selectedIDs):-1:1
                sid = char(obj.selectedIDs(k));
                try
                    % Try as a node
                    node = net.getNode(sid);
                    nodeStruct = node.toStruct();
                    % Gather connected links
                    connLinkStructs = {};
                    for j = 1:numel(node.connectedLinkIDs)
                        try
                            lid = char(node.connectedLinkIDs(j));
                            lnk = net.getLink(lid);
                            connLinkStructs{end+1} = lnk.toStruct(); %#ok<AGROW>
                        catch
                        end
                    end

                    % Create undo command
                    if ~isempty(app) && isvalid(app) && ...
                            ~isempty(app.undoManager) && isvalid(app.undoManager)
                        cmd = app.undoManager.makeDeleteComponentCommand(...
                            nodeStruct, connLinkStructs);
                        app.undoManager.undoStack{end+1} = cmd;
                        app.undoManager.redoStack = {};
                    end

                    % Remove connected links first
                    for j = 1:numel(node.connectedLinkIDs)
                        try
                            net.removeLink(char(node.connectedLinkIDs(j)));
                        catch
                        end
                    end
                    net.removeNode(sid);
                catch
                    % Try as a link
                    try
                        lnk = net.getLink(sid);
                        if ~isempty(app) && isvalid(app) && ...
                                ~isempty(app.undoManager) && isvalid(app.undoManager)
                            cmd = app.undoManager.makeDeleteLinkCommand(lnk.toStruct());
                            app.undoManager.undoStack{end+1} = cmd;
                            app.undoManager.redoStack = {};
                        end
                        net.removeLink(sid);
                    catch
                    end
                end
            end

            obj.selectedIDs = string.empty;
            obj.refresh();
        end

        function rotateSelected(obj)
            % rotateSelected  Rotate selected components 90 degrees CCW.

            net = obj.network;
            if isempty(net) || ~isvalid(net)
                return
            end

            app = obj.parentApp;

            for k = 1:numel(obj.selectedIDs)
                sid = char(obj.selectedIDs(k));
                try
                    node = net.getNode(sid);
                    for j = 1:numel(node.connectedLinkIDs)
                        try
                            lnk = net.getLink(char(node.connectedLinkIDs(j)));
                            if ~isempty(lnk.component) && isvalid(lnk.component)
                                oldRot = lnk.component.rotation;
                                newRot = mod(oldRot + 90, 360);
                                lnk.component.rotation = newRot;

                                if ~isempty(app) && isvalid(app) && ...
                                        ~isempty(app.undoManager) && isvalid(app.undoManager)
                                    cmd = app.undoManager.makeRotateCommand(sid, oldRot, newRot);
                                    app.undoManager.undoStack{end+1} = cmd;
                                    app.undoManager.redoStack = {};
                                end
                                break
                            end
                        catch
                        end
                    end
                catch
                end
            end

            obj.refresh();
        end

        function alignSelected(obj, direction)
            % alignSelected  Align selected nodes along specified direction.
            %
            %   canvas.alignSelected('Left')
            %   Valid: 'Left','Center','Right','Top','Middle','Bottom'

            net = obj.network;
            if isempty(net) || ~isvalid(net) || numel(obj.selectedIDs) < 2
                return
            end

            % Gather positions
            positions = zeros(numel(obj.selectedIDs), 2);
            validIDs = {};
            idx = 0;
            for k = 1:numel(obj.selectedIDs)
                try
                    node = net.getNode(char(obj.selectedIDs(k)));
                    idx = idx + 1;
                    positions(idx, :) = node.position;
                    validIDs{idx} = node.id; %#ok<AGROW>
                catch
                end
            end
            positions = positions(1:idx, :);
            if idx < 2
                return
            end

            app = obj.parentApp;

            switch direction
                case 'Left'
                    targetX = min(positions(:,1));
                    for k = 1:idx
                        obj.moveNodeTo(net, validIDs{k}, [targetX, positions(k,2)], app);
                    end
                case 'Center'
                    targetX = mean(positions(:,1));
                    for k = 1:idx
                        obj.moveNodeTo(net, validIDs{k}, [targetX, positions(k,2)], app);
                    end
                case 'Right'
                    targetX = max(positions(:,1));
                    for k = 1:idx
                        obj.moveNodeTo(net, validIDs{k}, [targetX, positions(k,2)], app);
                    end
                case 'Top'
                    targetY = max(positions(:,2));
                    for k = 1:idx
                        obj.moveNodeTo(net, validIDs{k}, [positions(k,1), targetY], app);
                    end
                case 'Middle'
                    targetY = mean(positions(:,2));
                    for k = 1:idx
                        obj.moveNodeTo(net, validIDs{k}, [positions(k,1), targetY], app);
                    end
                case 'Bottom'
                    targetY = min(positions(:,2));
                    for k = 1:idx
                        obj.moveNodeTo(net, validIDs{k}, [positions(k,1), targetY], app);
                    end
            end

            obj.refresh();
        end

        function setZoom(obj, level)
            % setZoom  Set the zoom level and refresh the view.

            obj.zoomLevel = max(0.1, min(5.0, level));
            obj.applyZoom();
        end

        function fitToWindow(obj)
            % fitToWindow  Auto-zoom to show all content.

            net = obj.network;
            if isempty(net) || ~isvalid(net)
                return
            end

            try
                nodeIDs = net.getNodeIDs();
            catch
                nodeIDs = {};
            end
            if isempty(nodeIDs)
                return
            end

            xMin = Inf; xMax = -Inf;
            yMin = Inf; yMax = -Inf;
            for k = 1:numel(nodeIDs)
                try
                    node = net.getNode(nodeIDs{k});
                    pos = node.position;
                    xMin = min(xMin, pos(1));
                    xMax = max(xMax, pos(1));
                    yMin = min(yMin, pos(2));
                    yMax = max(yMax, pos(2));
                catch
                end
            end

            if ~isfinite(xMin)
                return
            end

            margin = 2.0;
            obj.ax.XLim = [xMin - margin, xMax + margin];
            obj.ax.YLim = [yMin - margin, yMax + margin];
            obj.zoomLevel = 1.0;
            obj.refresh();
        end

        function worldPos = getWorldPosition(obj, screenPos)
            % getWorldPosition  Convert screen pixel position to world coordinates.
            %
            %   worldPos = canvas.getWorldPosition([pixelX, pixelY])

            try
                ax = obj.ax;
                % Get axes position in pixels
                axPos = getpixelposition(ax, true);
                % Normalize position within axes
                normX = (screenPos(1) - axPos(1)) / axPos(3);
                normY = (screenPos(2) - axPos(2)) / axPos(4);
                % Clamp to [0,1]
                normX = max(0, min(1, normX));
                normY = max(0, min(1, normY));
                % Map to world coordinates
                worldPos(1) = ax.XLim(1) + normX * (ax.XLim(2) - ax.XLim(1));
                worldPos(2) = ax.YLim(1) + normY * (ax.YLim(2) - ax.YLim(1));
            catch
                worldPos = screenPos;
            end
        end

        function selectAt(obj, worldPos)
            % selectAt  Select the component/link at the given world position.

            hitID = obj.hitTestAt(worldPos);
            if ~isempty(hitID)
                obj.selectedIDs = string(hitID);
            else
                obj.selectedIDs = string.empty;
            end
            obj.refresh();
        end

        function selectInBox(obj, rect)
            % selectInBox  Select all elements within the rectangle.
            %
            %   canvas.selectInBox([x0, y0, width, height])

            net = obj.network;
            if isempty(net) || ~isvalid(net)
                return
            end

            x0 = rect(1); y0 = rect(2);
            x1 = x0 + rect(3); y1 = y0 + rect(4);

            newSelection = string.empty;
            try
                nodeIDs = net.getNodeIDs();
            catch
                nodeIDs = {};
            end
            for k = 1:numel(nodeIDs)
                try
                    node = net.getNode(nodeIDs{k});
                    pos = node.position;
                    if pos(1) >= x0 && pos(1) <= x1 && pos(2) >= y0 && pos(2) <= y1
                        newSelection(end+1) = string(node.id); %#ok<AGROW>
                    end
                catch
                end
            end

            obj.selectedIDs = newSelection;
            obj.refresh();
        end

        function selectAll(obj)
            % selectAll  Select all nodes in the network.

            net = obj.network;
            if isempty(net) || ~isvalid(net)
                return
            end

            try
                nodeIDs = net.getNodeIDs();
            catch
                nodeIDs = {};
            end
            obj.selectedIDs = string(nodeIDs);
            obj.refresh();
        end

        function moveSelected(obj, delta)
            % moveSelected  Move selected elements by the given offset.
            %
            %   canvas.moveSelected([dx, dy])

            net = obj.network;
            if isempty(net) || ~isvalid(net)
                return
            end

            for k = 1:numel(obj.selectedIDs)
                try
                    node = net.getNode(char(obj.selectedIDs(k)));
                    node.position = node.position + delta;
                catch
                end
            end
            obj.refresh();
        end

        % -----------------------------------------------------------------
        %  Selection helpers
        % -----------------------------------------------------------------
        function tf = isSelected(obj, id)
            % isSelected  Check if the given ID is in the selection.
            tf = any(obj.selectedIDs == string(id));
        end

        function addToSelection(obj, id)
            % addToSelection  Add an ID to the selection.
            if ~obj.isSelected(id)
                obj.selectedIDs(end+1) = string(id);
            end
            obj.refresh();
        end

        function deselectID(obj, id)
            % deselectID  Remove an ID from the selection.
            obj.selectedIDs(obj.selectedIDs == string(id)) = [];
            obj.refresh();
        end

        function clearSelection(obj)
            % clearSelection  Clear all selections.
            obj.selectedIDs = string.empty;
            obj.refresh();
        end
    end

    % -----------------------------------------------------------------
    %  Private Helpers
    % -----------------------------------------------------------------
    methods (Access = private)
        function setupCallbacks(obj)
            % setupCallbacks  Set up figure-level mouse and key callbacks.

            fig = ancestor(obj.ax, 'figure');
            if isempty(fig)
                return
            end

            fig.WindowButtonDownFcn   = @(src, evt) obj.onFigureMouseDown(src, evt);
            fig.WindowButtonMotionFcn = @(src, evt) obj.onFigureMouseMove(src, evt);
            fig.WindowButtonUpFcn     = @(src, evt) obj.onFigureMouseUp(src, evt);
            fig.KeyPressFcn           = @(src, evt) obj.onFigureKeyPress(src, evt);
        end

        function onFigureMouseDown(obj, src, ~)
            % onFigureMouseDown  Dispatch click to active tool.

            screenPos = src.CurrentPoint;
            worldPos = obj.getWorldPosition(screenPos);

            app = obj.parentApp;
            if isempty(app) || ~isvalid(app)
                return
            end

            % Check if toolbox has a component selected for placement
            if ~isempty(app.toolbox) && isvalid(app.toolbox)
                selType = app.toolbox.getSelectedType();
                if ~isempty(selType)
                    obj.placeComponent(selType, worldPos);
                    if ~app.toolbox.multiPlace
                        app.toolbox.clearSelection();
                    end
                    return
                end
            end

            % Determine active tool
            if strcmp(app.currentTool, 'probe')
                if ~isempty(app.resultsProbe) && isvalid(app.resultsProbe)
                    app.resultsProbe.onMouseDown(screenPos);
                end
            else
                if ~isempty(app.multiTool) && isvalid(app.multiTool)
                    % Parse selection type and modifiers
                    button = src.SelectionType;
                    mods = struct('Shift', false, 'Control', false, 'Alt', false);
                    modKeys = src.CurrentModifier;
                    if iscell(modKeys)
                        mods.Shift   = any(strcmp(modKeys, 'shift'));
                        mods.Control = any(strcmp(modKeys, 'control'));
                        mods.Alt     = any(strcmp(modKeys, 'alt'));
                    end
                    app.multiTool.onMouseDown(worldPos, button, mods);
                end
            end
        end

        function onFigureMouseMove(obj, src, ~)
            % onFigureMouseMove  Dispatch motion to active tool.

            screenPos = src.CurrentPoint;
            worldPos = obj.getWorldPosition(screenPos);

            app = obj.parentApp;
            if isempty(app) || ~isvalid(app)
                return
            end

            if strcmp(app.currentTool, 'probe')
                if ~isempty(app.resultsProbe) && isvalid(app.resultsProbe)
                    app.resultsProbe.onMouseMove(screenPos);
                end
            else
                if ~isempty(app.multiTool) && isvalid(app.multiTool)
                    app.multiTool.onMouseMove(worldPos);
                end
            end
        end

        function onFigureMouseUp(obj, src, ~)
            % onFigureMouseUp  Dispatch release to active tool.

            screenPos = src.CurrentPoint;
            worldPos = obj.getWorldPosition(screenPos);

            app = obj.parentApp;
            if isempty(app) || ~isvalid(app)
                return
            end

            if ~strcmp(app.currentTool, 'probe')
                if ~isempty(app.multiTool) && isvalid(app.multiTool)
                    app.multiTool.onMouseUp(worldPos);
                end
            end
        end

        function onFigureKeyPress(obj, ~, evt)
            % onFigureKeyPress  Dispatch keypress to active tool.

            app = obj.parentApp;
            if isempty(app) || ~isvalid(app)
                return
            end

            if ~strcmp(app.currentTool, 'probe')
                if ~isempty(app.multiTool) && isvalid(app.multiTool)
                    mods = struct('Control', false, 'Shift', false);
                    if iscell(evt.Modifier)
                        mods.Control = any(strcmp(evt.Modifier, 'control'));
                        mods.Shift   = any(strcmp(evt.Modifier, 'shift'));
                    end
                    app.multiTool.onKeyPress(evt.Key, mods);
                end
            end
        end

        function clearAllGraphics(obj)
            % clearAllGraphics  Delete all drawn graphics objects.

            % Clear component patches
            keys = obj.componentPatches.keys;
            for k = 1:numel(keys)
                handles = obj.componentPatches(keys{k});
                fnames = fieldnames(handles);
                for f = 1:numel(fnames)
                    try
                        if isvalid(handles.(fnames{f}))
                            delete(handles.(fnames{f}));
                        end
                    catch
                    end
                end
            end
            obj.componentPatches = containers.Map('KeyType', 'char', 'ValueType', 'any');

            % Clear link lines
            keys = obj.linkLines.keys;
            for k = 1:numel(keys)
                handles = obj.linkLines(keys{k});
                fnames = fieldnames(handles);
                for f = 1:numel(fnames)
                    try
                        if isvalid(handles.(fnames{f}))
                            delete(handles.(fnames{f}));
                        end
                    catch
                    end
                end
            end
            obj.linkLines = containers.Map('KeyType', 'char', 'ValueType', 'any');

            % Clear grid lines
            for k = 1:numel(obj.gridLines)
                try delete(obj.gridLines{k}); catch; end
            end
            obj.gridLines = {};

            % Clear ruler lines
            for k = 1:numel(obj.rulerLines)
                try delete(obj.rulerLines{k}); catch; end
            end
            obj.rulerLines = {};

            % Clear pagebreak lines
            for k = 1:numel(obj.pagebreakLines)
                try delete(obj.pagebreakLines{k}); catch; end
            end
            obj.pagebreakLines = {};

            % Clear splash markers
            for k = 1:numel(obj.splashMarkers)
                try delete(obj.splashMarkers{k}); catch; end
            end
            obj.splashMarkers = {};

            % Clear any remaining children that are not the axes background
            children = obj.ax.Children;
            for k = 1:numel(children)
                try delete(children(k)); catch; end
            end
        end

        function applyZoom(obj)
            % applyZoom  Apply the current zoom level to the axes.

            baseRange = 21;  % Default visible range in world units
            visibleRange = baseRange / obj.zoomLevel;
            centerX = mean(obj.ax.XLim) + obj.panOffset(1);
            centerY = mean(obj.ax.YLim) + obj.panOffset(2);
            obj.ax.XLim = [centerX - visibleRange/2, centerX + visibleRange/2];
            obj.ax.YLim = [centerY - visibleRange/2 * 0.75, centerY + visibleRange/2 * 0.75];
        end

        function hitID = hitTestAt(obj, worldPos)
            % hitTestAt  Find element at the given world position.

            hitID = '';
            hitThreshold = 0.35;

            net = obj.network;
            if isempty(net) || ~isvalid(net)
                return
            end

            % Nodes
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

            % Links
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

        function drawAllSplashes(obj)
            % drawAllSplashes  Draw splash indicators for unfulfilled ports.

            net = obj.network;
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
                    numConn = node.getNumConnections();
                    % Check if a component expects more ports
                    for j = 1:numel(node.connectedLinkIDs)
                        try
                            lnk = net.getLink(char(node.connectedLinkIDs(j)));
                            if ~isempty(lnk.component) && isvalid(lnk.component)
                                if lnk.component.numPorts > numConn
                                    for p = numConn+1:lnk.component.numPorts
                                        obj.drawSplash(node, p);
                                    end
                                end
                                break
                            end
                        catch
                        end
                    end
                catch
                end
            end
        end

        function rotateGraphics(~, handles, cx, cy, angleDeg)
            % rotateGraphics  Rotate patch/line graphics around (cx,cy).

            angleRad = angleDeg * pi / 180;
            cosA = cos(angleRad);
            sinA = sin(angleRad);
            fnames = fieldnames(handles);
            for f = 1:numel(fnames)
                h = handles.(fnames{f});
                try
                    if isprop(h, 'XData') && isprop(h, 'YData')
                        xd = h.XData - cx;
                        yd = h.YData - cy;
                        h.XData = cx + xd * cosA - yd * sinA;
                        h.YData = cy + xd * sinA + yd * cosA;
                    end
                catch
                end
            end
        end

        function moveNodeTo(~, net, nodeID, newPos, app)
            % moveNodeTo  Move a node and record undo.

            try
                node = net.getNode(nodeID);
                oldPos = node.position;
                node.position = newPos;
                if ~isempty(app) && isvalid(app) && ...
                        ~isempty(app.undoManager) && isvalid(app.undoManager)
                    cmd = app.undoManager.makeMoveCommand(nodeID, oldPos, newPos);
                    app.undoManager.undoStack{end+1} = cmd;
                    app.undoManager.redoStack = {};
                end
            catch
            end
        end

        function d = pointToSegmentDist(~, p, a, b)
            % pointToSegmentDist  Minimum distance from point p to segment [a,b].

            ab = b - a;
            ap = p - a;
            t = dot(ap, ab) / (dot(ab, ab) + eps);
            t = max(0, min(1, t));
            closest = a + t * ab;
            d = norm(p - closest);
        end
    end
end
