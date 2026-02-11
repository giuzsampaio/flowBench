classdef ResultsProbe < handle
    % ResultsProbe  Interactive results inspection tool for the canvas.
    %
    %   When active, hovering over components and links shows a tooltip
    %   with computed results (pressure, temperature, flow rate, etc.).
    %   Clicking on an element opens a detailed results panel.
    %
    %   Example:
    %       probe = ResultsProbe(canvasHandle);
    %       probe.activate();
    %       % ... user interacts ...
    %       probe.deactivate();

    % -----------------------------------------------------------------
    %  Properties
    % -----------------------------------------------------------------
    properties
        canvas                      % NetworkCanvas handle
        tooltipLabel                % uilabel for hover tooltip (or [])
        isActive    (1,1) logical = false   % True when probe mode is on
    end

    properties (Access = private)
        detailPanel                 % uipanel for detailed results (or [])
        detailTextArea              % uitextarea inside detailPanel (or [])
        lastHoverID (1,:) char = '' % ID of element currently under cursor
    end

    % -----------------------------------------------------------------
    %  Constructor
    % -----------------------------------------------------------------
    methods
        function obj = ResultsProbe(canvasHandle)
            % ResultsProbe  Construct with a reference to the canvas.
            %
            %   probe = ResultsProbe(canvas)

            obj.canvas = canvasHandle;
            obj.tooltipLabel = [];
            obj.detailPanel  = [];
        end
    end

    % -----------------------------------------------------------------
    %  Public Methods
    % -----------------------------------------------------------------
    methods
        function activate(obj)
            % activate  Enable probe mode. Changes the cursor and sets up
            %           hover behaviour.

            obj.isActive = true;

            % Create the floating tooltip label if it does not exist
            if isempty(obj.tooltipLabel) || ~isvalid(obj.tooltipLabel)
                fig = obj.canvas.ax.Parent;
                % Walk up to the uifigure
                while ~isa(fig, 'matlab.ui.Figure')
                    fig = fig.Parent;
                end
                obj.tooltipLabel = uilabel(fig, ...
                    'Text', '', ...
                    'Position', [0 0 260 80], ...
                    'BackgroundColor', [1 1 0.88], ...
                    'FontSize', 10, ...
                    'FontName', 'Consolas', ...
                    'VerticalAlignment', 'top', ...
                    'WordWrap', 'on', ...
                    'Visible', 'off');
            end

            % Change cursor to crosshair
            try
                fig = ancestor(obj.canvas.ax, 'figure');
                fig.Pointer = 'crosshair';
            catch
            end
        end

        function deactivate(obj)
            % deactivate  Disable probe mode. Restores normal cursor.

            obj.isActive = false;

            % Hide tooltip
            if ~isempty(obj.tooltipLabel) && isvalid(obj.tooltipLabel)
                obj.tooltipLabel.Visible = 'off';
            end

            % Hide detail panel
            if ~isempty(obj.detailPanel) && isvalid(obj.detailPanel)
                obj.detailPanel.Visible = 'off';
            end

            % Restore cursor
            try
                fig = ancestor(obj.canvas.ax, 'figure');
                fig.Pointer = 'arrow';
            catch
            end

            obj.lastHoverID = '';
        end

        function onMouseMove(obj, screenPos)
            % onMouseMove  Called during mouse motion to show hover results.
            %
            %   probe.onMouseMove([pixelX, pixelY])

            if ~obj.isActive
                return
            end
            if isempty(obj.canvas) || ~isvalid(obj.canvas)
                return
            end

            worldPos = obj.canvas.getWorldPosition(screenPos);
            hitID = obj.findElementAt(worldPos);

            if isempty(hitID)
                % Not hovering over anything
                if ~isempty(obj.tooltipLabel) && isvalid(obj.tooltipLabel)
                    obj.tooltipLabel.Visible = 'off';
                end
                obj.lastHoverID = '';
                return
            end

            % Only update tooltip if the element changed
            if ~strcmp(hitID, obj.lastHoverID)
                obj.lastHoverID = hitID;
                resultText = obj.formatResults(hitID);
                if ~isempty(obj.tooltipLabel) && isvalid(obj.tooltipLabel)
                    obj.tooltipLabel.Text = resultText;
                    % Position tooltip near cursor
                    obj.tooltipLabel.Position(1) = screenPos(1) + 15;
                    obj.tooltipLabel.Position(2) = screenPos(2) - 90;
                    % Adjust height based on content lines
                    nLines = numel(strsplit(resultText, newline));
                    obj.tooltipLabel.Position(4) = max(40, nLines * 16 + 8);
                    obj.tooltipLabel.Visible = 'on';
                end
            else
                % Same element, just update position
                if ~isempty(obj.tooltipLabel) && isvalid(obj.tooltipLabel)
                    obj.tooltipLabel.Position(1) = screenPos(1) + 15;
                    obj.tooltipLabel.Position(2) = screenPos(2) - 90;
                end
            end
        end

        function onMouseDown(obj, screenPos)
            % onMouseDown  Called on click to show detailed results panel.
            %
            %   probe.onMouseDown([pixelX, pixelY])

            if ~obj.isActive
                return
            end
            if isempty(obj.canvas) || ~isvalid(obj.canvas)
                return
            end

            worldPos = obj.canvas.getWorldPosition(screenPos);
            hitID = obj.findElementAt(worldPos);

            if isempty(hitID)
                % Click on empty space: hide detail panel
                if ~isempty(obj.detailPanel) && isvalid(obj.detailPanel)
                    obj.detailPanel.Visible = 'off';
                end
                return
            end

            obj.showResults(hitID);
        end

        function showResults(obj, id)
            % showResults  Display a detailed results panel for a component or link.
            %
            %   probe.showResults(elementID)

            resultText = obj.formatDetailedResults(id);

            fig = ancestor(obj.canvas.ax, 'figure');

            % Create or reuse detail panel
            if isempty(obj.detailPanel) || ~isvalid(obj.detailPanel)
                obj.detailPanel = uipanel(fig, ...
                    'Title', 'Results Detail', ...
                    'FontWeight', 'bold', ...
                    'Position', [50 50 340 300], ...
                    'BackgroundColor', [1 1 1]);
                obj.detailTextArea = uitextarea(obj.detailPanel, ...
                    'Position', [5 5 325 270], ...
                    'Editable', 'off', ...
                    'FontName', 'Consolas', ...
                    'FontSize', 10);
            end

            obj.detailTextArea.Value = strsplit(resultText, newline);
            obj.detailPanel.Title = sprintf('Results: %s', id);
            obj.detailPanel.Visible = 'on';
        end
    end

    % -----------------------------------------------------------------
    %  Private Helpers
    % -----------------------------------------------------------------
    methods (Access = private)
        function hitID = findElementAt(obj, worldPos)
            % findElementAt  Determine which element (node/link) is at worldPos.
            %   Returns the element ID, or '' if nothing found.

            hitID = '';
            if isempty(obj.canvas) || ~isvalid(obj.canvas)
                return
            end
            net = obj.canvas.network;
            if isempty(net) || ~isvalid(net)
                return
            end

            hitThreshold = 0.3;  % world units

            % Check nodes first (they have priority)
            try
                nodeIDs = net.getNodeIDs();
            catch
                nodeIDs = {};
            end
            for k = 1:numel(nodeIDs)
                try
                    node = net.getNode(nodeIDs{k});
                    dist = norm(worldPos - node.position);
                    if dist < hitThreshold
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
                        p1 = fromNode.position;
                        p2 = toNode.position;
                        d = obj.pointToSegmentDist(worldPos, p1, p2);
                        if d < hitThreshold * 0.7
                            hitID = lnk.id;
                            return
                        end
                    end
                catch
                end
            end
        end

        function txt = formatResults(obj, id)
            % formatResults  Brief results string for tooltip display.

            txt = '';
            net = obj.canvas.network;
            if isempty(net) || ~isvalid(net)
                return
            end

            % Try as a node first
            try
                node = net.getNode(id);
                txt = obj.formatNodeResults(node);
                return
            catch
            end

            % Try as a link
            try
                lnk = net.getLink(id);
                txt = obj.formatLinkResults(lnk);
                return
            catch
            end

            txt = sprintf('ID: %s\n(no data)', id);
        end

        function txt = formatDetailedResults(obj, id)
            % formatDetailedResults  Detailed multi-line results string.

            txt = '';
            net = obj.canvas.network;
            if isempty(net) || ~isvalid(net)
                return
            end

            % Retrieve UnitSystem if available
            try
                us = net.unitSystem;
            catch
                us = [];
            end

            % Try node
            try
                node = net.getNode(id);
                txt = obj.formatNodeDetailed(node, us);
                return
            catch
            end

            % Try link
            try
                lnk = net.getLink(id);
                txt = obj.formatLinkDetailed(lnk, us);
                return
            catch
            end

            txt = sprintf('Element ID: %s\nNo results available.', id);
        end

        function txt = formatNodeResults(~, node)
            % formatNodeResults  Brief node results for tooltip.

            lines = {};
            if ~isempty(node.name)
                lines{end+1} = sprintf('Node: %s', node.name);
            else
                lines{end+1} = sprintf('Node: %s', node.id(1:min(8,end)));
            end
            lines{end+1} = sprintf('P = %.1f Pa', node.pressure);
            lines{end+1} = sprintf('T = %.2f K', node.temperature);
            if node.isBoundary
                lines{end+1} = 'Type: Boundary';
            end
            txt = strjoin(lines, newline);
        end

        function txt = formatLinkResults(~, lnk)
            % formatLinkResults  Brief link results for tooltip.

            lines = {};
            if ~isempty(lnk.name)
                lines{end+1} = sprintf('Link: %s', lnk.name);
            else
                lines{end+1} = sprintf('Link: %s', lnk.id(1:min(8,end)));
            end
            lines{end+1} = sprintf('mdot = %.4g kg/s', lnk.massFlowRate);
            lines{end+1} = sprintf('dP   = %.2f Pa', lnk.pressureDrop);
            lines{end+1} = sprintf('V    = %.3f m/s', lnk.velocity);
            lines{end+1} = sprintf('Re   = %.0f', lnk.reynoldsNumber);
            txt = strjoin(lines, newline);
        end

        function txt = formatNodeDetailed(~, node, us)
            % formatNodeDetailed  Full node results for detail panel.

            lines = {};
            lines{end+1} = '=== NODE RESULTS ===';
            lines{end+1} = '';
            if ~isempty(node.name)
                lines{end+1} = sprintf('Name:          %s', node.name);
            end
            lines{end+1} = sprintf('ID:            %s', node.id);
            lines{end+1} = sprintf('Position:      [%.2f, %.2f]', ...
                                   node.position(1), node.position(2));
            lines{end+1} = '';

            if ~isempty(us) && isvalid(us)
                try
                    lines{end+1} = sprintf('Pressure:      %s', ...
                        us.formatValue(node.pressure, 'pressure', 2));
                    lines{end+1} = sprintf('Temperature:   %s', ...
                        us.formatValue(node.temperature, 'temperature', 2));
                catch
                    lines{end+1} = sprintf('Pressure:      %.4g Pa', node.pressure);
                    lines{end+1} = sprintf('Temperature:   %.4g K', node.temperature);
                end
            else
                lines{end+1} = sprintf('Pressure:      %.4g Pa', node.pressure);
                lines{end+1} = sprintf('Temperature:   %.4g K', node.temperature);
            end

            lines{end+1} = '';
            if node.isBoundary
                lines{end+1} = 'Type:          Boundary';
                lines{end+1} = sprintf('Boundary P:    %.4g Pa', node.boundaryP);
                lines{end+1} = sprintf('Boundary T:    %.4g K', node.boundaryT);
            else
                lines{end+1} = 'Type:          Internal';
            end

            lines{end+1} = '';
            lines{end+1} = sprintf('Volume:        %.4g m3', node.volume);
            lines{end+1} = sprintf('Heat Gen:      %.4g W', node.heatGeneration);
            lines{end+1} = sprintf('Mass Gen:      %.4g kg/s', node.massGeneration);
            lines{end+1} = sprintf('Connections:   %d', node.getNumConnections());

            txt = strjoin(lines, newline);
        end

        function txt = formatLinkDetailed(~, lnk, us)
            % formatLinkDetailed  Full link results for detail panel.

            lines = {};
            lines{end+1} = '=== LINK RESULTS ===';
            lines{end+1} = '';
            if ~isempty(lnk.name)
                lines{end+1} = sprintf('Name:          %s', lnk.name);
            end
            lines{end+1} = sprintf('ID:            %s', lnk.id);
            lines{end+1} = sprintf('Type:          %s', lnk.type);
            lines{end+1} = sprintf('Multiplier:    %d', lnk.multiplier);
            lines{end+1} = '';

            if ~isempty(us) && isvalid(us)
                try
                    lines{end+1} = sprintf('Mass Flow:     %s', ...
                        us.formatValue(lnk.massFlowRate, 'massFlowRate', 4));
                    lines{end+1} = sprintf('Pressure Drop: %s', ...
                        us.formatValue(lnk.pressureDrop, 'pressure', 2));
                    lines{end+1} = sprintf('Velocity:      %s', ...
                        us.formatValue(lnk.velocity, 'velocity', 3));
                    lines{end+1} = sprintf('Heat Transfer: %s', ...
                        us.formatValue(lnk.heatTransferRate, 'heatRate', 2));
                catch
                    lines{end+1} = sprintf('Mass Flow:     %.4g kg/s', lnk.massFlowRate);
                    lines{end+1} = sprintf('Pressure Drop: %.4g Pa', lnk.pressureDrop);
                    lines{end+1} = sprintf('Velocity:      %.4g m/s', lnk.velocity);
                    lines{end+1} = sprintf('Heat Transfer: %.4g W', lnk.heatTransferRate);
                end
            else
                lines{end+1} = sprintf('Mass Flow:     %.4g kg/s', lnk.massFlowRate);
                lines{end+1} = sprintf('Pressure Drop: %.4g Pa', lnk.pressureDrop);
                lines{end+1} = sprintf('Velocity:      %.4g m/s', lnk.velocity);
                lines{end+1} = sprintf('Heat Transfer: %.4g W', lnk.heatTransferRate);
            end

            lines{end+1} = '';
            lines{end+1} = sprintf('Reynolds No:   %.0f', lnk.reynoldsNumber);

            % Mach number estimate (if velocity > 0)
            if lnk.velocity > 0
                % Rough estimate: Mach = V / 343  (air at 20C)
                machEst = lnk.velocity / 343;
                lines{end+1} = sprintf('Mach (est):    %.4f', machEst);
            end

            lines{end+1} = '';
            lines{end+1} = '--- Geometry ---';
            lines{end+1} = sprintf('Diameter:      %.4g m', lnk.diameter);
            lines{end+1} = sprintf('Length:        %.4g m', lnk.length);
            lines{end+1} = sprintf('Roughness:     %.4g m', lnk.roughness);
            lines{end+1} = sprintf('Area:          %.4g m2', lnk.area);

            if ~isempty(lnk.component) && isvalid(lnk.component)
                lines{end+1} = '';
                lines{end+1} = '--- Component ---';
                lines{end+1} = sprintf('Component:     %s', class(lnk.component));
                try
                    lines{end+1} = sprintf('Description:   %s', lnk.component.describe());
                catch
                end
            end

            dir = lnk.getFlowDirection();
            lines{end+1} = '';
            if dir > 0
                lines{end+1} = 'Flow direction: From -> To';
            elseif dir < 0
                lines{end+1} = 'Flow direction: To -> From';
            else
                lines{end+1} = 'Flow direction: None (zero flow)';
            end

            txt = strjoin(lines, newline);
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
