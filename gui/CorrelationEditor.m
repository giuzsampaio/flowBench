classdef CorrelationEditor < handle
    % CorrelationEditor  Editor for Correlation objects.
    %
    %   Supports polynomial, power law, and X-Y table correlation types
    %   with live preview plotting.
    %
    %   Example:
    %       editor = CorrelationEditor([]);           % new correlation
    %       editor = CorrelationEditor(existingCorr); % edit existing

    properties
        fig             % uifigure handle
        correlation     % Correlation object (output)
        confirmed (1,1) logical = false
    end

    properties (Access = private)
        typeGroup
        polyRadio
        powerRadio
        xyRadio

        % Polynomial panel
        polyPanel
        polyFields      % cell array of coefficient edit fields
        addCoeffButton
        removeCoeffButton

        % Power Law panel
        powerPanel
        coeffAField
        exponentNField

        % X-Y Table panel
        xyPanel
        xyTable
        interpDropdown
        addRowButton
        deleteRowButton

        % Preview
        previewAxes
        xMinField
        xMaxField

        % Internal state
        currentType
        polyCoeffs
        xyData
    end

    methods
        function obj = CorrelationEditor(corrIn)
            % CorrelationEditor  Construct and display the editor.

            obj.fig = uifigure('Name', 'Correlation Editor', ...
                'Position', [150 80 550 500], ...
                'Resize', 'off', ...
                'CloseRequestFcn', @(~,~) obj.onCancel());

            % Determine initial state from input
            if nargin < 1 || isempty(corrIn)
                obj.currentType = 'polynomial';
                initCoeffs = [0, 1];
                initA = 1;
                initN = 1;
                initX = [0; 1; 2; 3];
                initY = [0; 1; 4; 9];
                initInterp = 'linear';
            else
                obj.currentType = corrIn.type;
                switch corrIn.type
                    case 'polynomial'
                        initCoeffs = corrIn.coefficients;
                        initA = 1; initN = 1;
                        initX = [0;1;2;3]; initY = [0;1;4;9];
                    case 'powerlaw'
                        initCoeffs = [0, 1];
                        initA = corrIn.coefficients(1);
                        initN = corrIn.coefficients(2);
                        initX = [0;1;2;3]; initY = [0;1;4;9];
                    case 'xytable'
                        initCoeffs = [0, 1];
                        initA = 1; initN = 1;
                        initX = corrIn.xData(:);
                        initY = corrIn.yData(:);
                end
                initInterp = corrIn.interpMethod;
            end

            obj.polyCoeffs = initCoeffs;

            % =============================================================
            %  Type Selector
            % =============================================================
            obj.typeGroup = uibuttongroup(obj.fig, ...
                'Title', 'Correlation Type', ...
                'Position', [10 440 530 50], ...
                'SelectionChangedFcn', @(~,evt) obj.onTypeChange(evt));

            obj.polyRadio = uiradiobutton(obj.typeGroup, ...
                'Text', 'Polynomial', ...
                'Position', [10 5 120 22], ...
                'Value', strcmp(obj.currentType, 'polynomial'));

            obj.powerRadio = uiradiobutton(obj.typeGroup, ...
                'Text', 'Power Law', ...
                'Position', [150 5 120 22], ...
                'Value', strcmp(obj.currentType, 'powerlaw'));

            obj.xyRadio = uiradiobutton(obj.typeGroup, ...
                'Text', 'X-Y Table', ...
                'Position', [300 5 120 22], ...
                'Value', strcmp(obj.currentType, 'xytable'));

            % =============================================================
            %  Polynomial Panel
            % =============================================================
            obj.polyPanel = uipanel(obj.fig, 'Title', 'Polynomial Coefficients', ...
                'Position', [10 290 260 145]);

            obj.polyFields = {};
            yp = 95;
            nCoeffs = numel(initCoeffs);
            maxShow = min(nCoeffs, 5);
            for k = 1:maxShow
                uilabel(obj.polyPanel, 'Text', sprintf('a%d:', k-1), ...
                    'Position', [10 yp 30 22]);
                ef = uieditfield(obj.polyPanel, 'numeric', ...
                    'Value', initCoeffs(k), ...
                    'Position', [45 yp 80 22], ...
                    'ValueDisplayFormat', '%.6g', ...
                    'ValueChangedFcn', @(~,~) obj.updatePreview());
                obj.polyFields{end+1} = ef; %#ok<AGROW>
                yp = yp - 25;
            end

            obj.addCoeffButton = uibutton(obj.polyPanel, 'push', ...
                'Text', '+', ...
                'Position', [140 95 30 22], ...
                'ButtonPushedFcn', @(~,~) obj.addCoefficient());

            obj.removeCoeffButton = uibutton(obj.polyPanel, 'push', ...
                'Text', '-', ...
                'Position', [175 95 30 22], ...
                'ButtonPushedFcn', @(~,~) obj.removeCoefficient());

            % =============================================================
            %  Power Law Panel
            % =============================================================
            obj.powerPanel = uipanel(obj.fig, 'Title', 'Power Law: y = A * x^n', ...
                'Position', [280 350 260 85]);

            uilabel(obj.powerPanel, 'Text', 'A:', ...
                'Position', [10 35 30 22]);
            obj.coeffAField = uieditfield(obj.powerPanel, 'numeric', ...
                'Value', initA, ...
                'Position', [45 35 80 22], ...
                'ValueDisplayFormat', '%.6g', ...
                'ValueChangedFcn', @(~,~) obj.updatePreview());

            uilabel(obj.powerPanel, 'Text', 'n:', ...
                'Position', [140 35 30 22]);
            obj.exponentNField = uieditfield(obj.powerPanel, 'numeric', ...
                'Value', initN, ...
                'Position', [175 35 75 22], ...
                'ValueDisplayFormat', '%.6g', ...
                'ValueChangedFcn', @(~,~) obj.updatePreview());

            % =============================================================
            %  X-Y Table Panel
            % =============================================================
            obj.xyPanel = uipanel(obj.fig, 'Title', 'X-Y Table', ...
                'Position', [280 150 260 195]);

            obj.xyTable = uitable(obj.xyPanel, ...
                'Position', [10 45 240 110], ...
                'ColumnName', {'X', 'Y'}, ...
                'ColumnEditable', [true, true], ...
                'ColumnWidth', {100, 100}, ...
                'Data', [initX, initY], ...
                'CellEditCallback', @(~,~) obj.updatePreview());

            obj.addRowButton = uibutton(obj.xyPanel, 'push', ...
                'Text', 'Add Row', ...
                'Position', [10 10 70 25], ...
                'ButtonPushedFcn', @(~,~) obj.addTableRow());

            obj.deleteRowButton = uibutton(obj.xyPanel, 'push', ...
                'Text', 'Delete Row', ...
                'Position', [90 10 80 25], ...
                'ButtonPushedFcn', @(~,~) obj.deleteTableRow());

            uilabel(obj.xyPanel, 'Text', 'Interp:', ...
                'Position', [175 10 40 22]);
            obj.interpDropdown = uidropdown(obj.xyPanel, ...
                'Items', {'linear', 'spline', 'pchip'}, ...
                'Value', initInterp, ...
                'Position', [215 10 35 22], ...
                'ValueChangedFcn', @(~,~) obj.updatePreview());
            % Widen the dropdown a bit
            obj.interpDropdown.Position(3) = 35;

            % =============================================================
            %  Preview Axes
            % =============================================================
            previewPanel = uipanel(obj.fig, 'Title', 'Preview', ...
                'Position', [10 50 260 235]);

            obj.previewAxes = uiaxes(previewPanel, ...
                'Position', [10 40 240 165]);
            grid(obj.previewAxes, 'on');
            title(obj.previewAxes, 'Correlation Preview');

            uilabel(previewPanel, 'Text', 'xMin:', ...
                'Position', [10 10 35 22]);
            obj.xMinField = uieditfield(previewPanel, 'numeric', ...
                'Value', 0, ...
                'Position', [50 10 60 22], ...
                'ValueChangedFcn', @(~,~) obj.updatePreview());

            uilabel(previewPanel, 'Text', 'xMax:', ...
                'Position', [120 10 35 22]);
            obj.xMaxField = uieditfield(previewPanel, 'numeric', ...
                'Value', 10, ...
                'Position', [160 10 60 22], ...
                'ValueChangedFcn', @(~,~) obj.updatePreview());

            % =============================================================
            %  Buttons
            % =============================================================
            uibutton(obj.fig, 'push', ...
                'Text', 'OK', ...
                'Position', [10 10 80 30], ...
                'ButtonPushedFcn', @(~,~) obj.onOK());

            uibutton(obj.fig, 'push', ...
                'Text', 'Cancel', ...
                'Position', [100 10 80 30], ...
                'ButtonPushedFcn', @(~,~) obj.onCancel());

            % Show/hide panels based on current type
            obj.switchPanelVisibility();
            obj.updatePreview();
        end
    end

    methods (Access = private)
        function onTypeChange(obj, evt)
            selected = evt.NewValue.Text;
            switch selected
                case 'Polynomial'
                    obj.currentType = 'polynomial';
                case 'Power Law'
                    obj.currentType = 'powerlaw';
                case 'X-Y Table'
                    obj.currentType = 'xytable';
            end
            obj.switchPanelVisibility();
            obj.updatePreview();
        end

        function switchPanelVisibility(obj)
            switch obj.currentType
                case 'polynomial'
                    obj.polyPanel.Visible = 'on';
                    obj.powerPanel.Visible = 'off';
                    obj.xyPanel.Visible = 'off';
                case 'powerlaw'
                    obj.polyPanel.Visible = 'off';
                    obj.powerPanel.Visible = 'on';
                    obj.xyPanel.Visible = 'off';
                case 'xytable'
                    obj.polyPanel.Visible = 'off';
                    obj.powerPanel.Visible = 'off';
                    obj.xyPanel.Visible = 'on';
            end
        end

        function addCoefficient(obj)
            n = numel(obj.polyFields);
            if n >= 10
                return
            end
            yp = 95 - n * 25;
            uilabel(obj.polyPanel, 'Text', sprintf('a%d:', n), ...
                'Position', [10 yp 30 22]);
            ef = uieditfield(obj.polyPanel, 'numeric', ...
                'Value', 0, ...
                'Position', [45 yp 80 22], ...
                'ValueDisplayFormat', '%.6g', ...
                'ValueChangedFcn', @(~,~) obj.updatePreview());
            obj.polyFields{end+1} = ef;
            obj.updatePreview();
        end

        function removeCoefficient(obj)
            n = numel(obj.polyFields);
            if n <= 1
                return
            end
            delete(obj.polyFields{n});
            obj.polyFields(n) = [];
            obj.updatePreview();
        end

        function addTableRow(obj)
            data = obj.xyTable.Data;
            if isempty(data)
                data = [0, 0];
            else
                newX = data(end, 1) + 1;
                data = [data; newX, 0];
            end
            obj.xyTable.Data = data;
            obj.updatePreview();
        end

        function deleteTableRow(obj)
            data = obj.xyTable.Data;
            if size(data, 1) > 1
                data(end, :) = [];
                obj.xyTable.Data = data;
                obj.updatePreview();
            end
        end

        function updatePreview(obj)
            xMin = obj.xMinField.Value;
            xMax = obj.xMaxField.Value;
            if xMax <= xMin
                xMax = xMin + 1;
            end
            xVec = linspace(xMin, xMax, 200);

            try
                switch obj.currentType
                    case 'polynomial'
                        coeffs = zeros(1, numel(obj.polyFields));
                        for k = 1:numel(obj.polyFields)
                            coeffs(k) = obj.polyFields{k}.Value;
                        end
                        yVec = zeros(size(xVec));
                        for k = 1:numel(coeffs)
                            yVec = yVec + coeffs(k) .* xVec.^(k-1);
                        end

                    case 'powerlaw'
                        A = obj.coeffAField.Value;
                        n = obj.exponentNField.Value;
                        xVecP = max(xVec, 0);
                        yVec = A .* xVecP.^n;

                    case 'xytable'
                        data = obj.xyTable.Data;
                        if size(data, 1) >= 2
                            xD = data(:, 1);
                            yD = data(:, 2);
                            method = obj.interpDropdown.Value;
                            yVec = interp1(xD, yD, xVec, method, 'extrap');
                        else
                            yVec = zeros(size(xVec));
                        end
                end

                cla(obj.previewAxes);
                plot(obj.previewAxes, xVec, yVec, 'b-', 'LineWidth', 1.5);

                if strcmp(obj.currentType, 'xytable')
                    hold(obj.previewAxes, 'on');
                    data = obj.xyTable.Data;
                    if ~isempty(data)
                        plot(obj.previewAxes, data(:,1), data(:,2), 'ro', ...
                            'MarkerSize', 6, 'MarkerFaceColor', 'r');
                    end
                    hold(obj.previewAxes, 'off');
                end

                grid(obj.previewAxes, 'on');
                xlabel(obj.previewAxes, 'x');
                ylabel(obj.previewAxes, 'y');
            catch
                % Silently ignore plot errors during editing
            end
        end

        function corr = buildCorrelation(obj)
            switch obj.currentType
                case 'polynomial'
                    coeffs = zeros(1, numel(obj.polyFields));
                    for k = 1:numel(obj.polyFields)
                        coeffs(k) = obj.polyFields{k}.Value;
                    end
                    corr = Correlation('polynomial', 'coefficients', coeffs);

                case 'powerlaw'
                    A = obj.coeffAField.Value;
                    n = obj.exponentNField.Value;
                    corr = Correlation('powerlaw', 'coefficients', [A, n]);

                case 'xytable'
                    data = obj.xyTable.Data;
                    xD = data(:, 1)';
                    yD = data(:, 2)';
                    method = obj.interpDropdown.Value;
                    corr = Correlation('xytable', ...
                        'xData', xD, 'yData', yD, ...
                        'interpMethod', method);
            end
        end

        function onOK(obj)
            obj.correlation = obj.buildCorrelation();
            obj.confirmed = true;
            delete(obj.fig);
        end

        function onCancel(obj)
            obj.confirmed = false;
            delete(obj.fig);
        end
    end
end
