classdef QuickPipeRunTool < handle
    % QuickPipeRunTool  Click-click pipe creation with sticky pipe size.
    %
    %   tool = QuickPipeRunTool(canvasHandle);

    properties
        canvas                          % NetworkCanvas handle
        mode    (1,:) char = 'idle'     % 'idle', 'waitingForEnd'
    end

    properties (Access = private)
        startNodeID     (1,:) char = ''
        rubberBandLine                  % Graphics line handle

        % Sticky defaults
        nominalSize     (1,1) double = 2
        schedule        (1,:) char = '40'
        material        (1,:) char = 'Carbon Steel'
        canvasScale     (1,1) double = 1.0

        % Inline panel
        inlinePanel
        inlineLengthField
        inlineSizeDropdown
        inlineScheduleDropdown
    end

    methods
        function obj = QuickPipeRunTool(canvasHandle)
            obj.canvas = canvasHandle;
            if ispref('FlowBench', 'canvasScale')
                obj.canvasScale = getpref('FlowBench', 'canvasScale');
            end
        end

        function onMouseDown(obj, worldPos, button, ~)
            if ~strcmp(button, 'normal')
                return
            end

            net = obj.canvas.network;
            if isempty(net) || ~isvalid(net)
                return
            end

            nodeID = obj.findNodeAt(worldPos);

            switch obj.mode
                case 'idle'
                    if ~isempty(nodeID)
                        obj.startNodeID = nodeID;
                        obj.mode = 'waitingForEnd';
                        obj.startRubberBand(worldPos);
                    end

                case 'waitingForEnd'
                    if ~isempty(nodeID) && ~strcmp(nodeID, obj.startNodeID)
                        obj.clearRubberBand();
                        obj.showInlinePanel(worldPos, nodeID);
                    elseif isempty(nodeID)
                        obj.cancel();
                    end
            end
        end

        function onMouseMove(obj, worldPos)
            if strcmp(obj.mode, 'waitingForEnd') && ...
                    ~isempty(obj.rubberBandLine) && isvalid(obj.rubberBandLine)
                node = obj.canvas.network.getNode(obj.startNodeID);
                obj.rubberBandLine.XData = [node.position(1), worldPos(1)];
                obj.rubberBandLine.YData = [node.position(2), worldPos(2)];
            end
        end

        function onMouseUp(~, ~)
        end

        function onKeyPress(obj, key)
            if strcmp(key, 'escape')
                obj.cancel();
            end
        end

        function cancel(obj)
            obj.clearRubberBand();
            obj.clearInlinePanel();
            obj.startNodeID = '';
            obj.mode = 'idle';
        end

        function activate(obj)
            obj.mode = 'idle';
        end

        function deactivate(obj)
            obj.cancel();
        end
    end

    methods (Access = private)
        function nodeID = findNodeAt(obj, worldPos)
            nodeID = '';
            net = obj.canvas.network;
            nodeIDs = net.getNodeIDs();
            for k = 1:numel(nodeIDs)
                node = net.getNode(nodeIDs{k});
                if norm(worldPos - node.position) < 0.3
                    nodeID = nodeIDs{k};
                    return
                end
            end
        end

        function startRubberBand(obj, worldPos)
            ax = obj.canvas.ax;
            node = obj.canvas.network.getNode(obj.startNodeID);
            obj.rubberBandLine = line(ax, ...
                [node.position(1), worldPos(1)], ...
                [node.position(2), worldPos(2)], ...
                'Color', [0.2 0.6 0.2], 'LineWidth', 2, ...
                'LineStyle', '--', 'HitTest', 'off');
        end

        function clearRubberBand(obj)
            if ~isempty(obj.rubberBandLine) && isvalid(obj.rubberBandLine)
                delete(obj.rubberBandLine);
            end
            obj.rubberBandLine = [];
        end

        function showInlinePanel(obj, ~, endNodeID)
            fig = ancestor(obj.canvas.ax, 'figure');

            startNode = obj.canvas.network.getNode(obj.startNodeID);
            endNode   = obj.canvas.network.getNode(endNodeID);
            estimatedLength = norm(endNode.position - startNode.position) * obj.canvasScale;

            obj.clearInlinePanel();
            obj.inlinePanel = uipanel(fig, ...
                'Position', [200 200 320 180], ...
                'Title', 'Quick Pipe Run');

            gl = uigridlayout(obj.inlinePanel, ...
                'RowHeight', {25, 25, 25, 25, 30}, ...
                'ColumnWidth', {100, '1x'}, ...
                'Padding', [8 8 8 8], ...
                'RowSpacing', 4);

            % Nominal size
            uilabel(gl, 'Text', 'Nominal Size:');
            sizes = PipeScheduleDatabase.list();
            sizeStrs = arrayfun(@(s) sprintf('%.3g"', s), sizes, 'UniformOutput', false);
            obj.inlineSizeDropdown = uidropdown(gl, ...
                'Items', sizeStrs, 'ItemsData', sizes);
            if any(sizes == obj.nominalSize)
                obj.inlineSizeDropdown.Value = obj.nominalSize;
            end

            % Schedule
            uilabel(gl, 'Text', 'Schedule:');
            schedules = PipeScheduleDatabase.getSchedules(obj.nominalSize);
            obj.inlineScheduleDropdown = uidropdown(gl, ...
                'Items', schedules, 'ItemsData', schedules);
            if any(strcmp(schedules, obj.schedule))
                obj.inlineScheduleDropdown.Value = obj.schedule;
            end

            % Length
            uilabel(gl, 'Text', 'Length (m):');
            obj.inlineLengthField = uieditfield(gl, 'numeric', ...
                'Value', round(estimatedLength, 2), ...
                'Limits', [0.001 Inf]);

            % Material
            uilabel(gl, 'Text', 'Material:');
            materials = PipeScheduleDatabase.listMaterials();
            matDd = uidropdown(gl, 'Items', materials, 'Value', obj.material);

            % OK button
            uilabel(gl);
            uibutton(gl, 'Text', 'Create Pipe', ...
                'ButtonPushedFcn', @(~,~) obj.createPipeRun(endNodeID, matDd));
        end

        function createPipeRun(obj, endNodeID, materialDropdown)
            nomSize  = obj.inlineSizeDropdown.Value;
            schedule = obj.inlineScheduleDropdown.Value;
            pipeLen  = obj.inlineLengthField.Value;
            material = materialDropdown.Value;

            obj.nominalSize = nomSize;
            obj.schedule    = schedule;
            obj.material    = material;

            dims = PipeScheduleDatabase.getDimensions(nomSize, schedule);
            roughness = PipeScheduleDatabase.getRoughness(material);

            net = obj.canvas.network;
            lnk = StandardLink(sprintf('Pipe %.3g" Sch %s', nomSize, schedule));
            lnk.nodeFromID = obj.startNodeID;
            lnk.nodeToID   = endNodeID;
            lnk.length     = pipeLen;
            if ~isempty(dims)
                lnk.diameter  = dims.ID_mm / 1000;
            end
            lnk.roughness = roughness;
            lnk.computeArea();
            net.addLink(lnk);

            obj.clearInlinePanel();
            obj.startNodeID = endNodeID;
            obj.mode = 'waitingForEnd';

            endNode = net.getNode(endNodeID);
            obj.startRubberBand(endNode.position);

            obj.canvas.refresh();
        end

        function clearInlinePanel(obj)
            if ~isempty(obj.inlinePanel) && isvalid(obj.inlinePanel)
                delete(obj.inlinePanel);
            end
            obj.inlinePanel = [];
        end
    end
end
