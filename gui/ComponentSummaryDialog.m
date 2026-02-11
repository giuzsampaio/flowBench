classdef ComponentSummaryDialog < handle
    % ComponentSummaryDialog  Master spreadsheet of all network components.
    %
    %   Displays a uitable with all components, their key parameters, and
    %   solution results.  Supports filtering, sorting, CSV export, and
    %   double-click to open PropertyDialog.
    %
    %   Example:
    %       dlg = ComponentSummaryDialog(myNetwork);

    properties
        fig         % uifigure handle
        network     % FlowNetwork handle
    end

    properties (Access = private)
        summaryTable    % uitable handle
        typeFilter      % uidropdown for type filtering
        categoryFilter  % uidropdown for category filtering
        allData         % full data cell array (unfiltered)
        allComponents   % cell array of component handles (parallel to rows)
        sortColumn (1,1) double = 0
        sortAscend (1,1) logical = true
    end

    methods
        function obj = ComponentSummaryDialog(network)
            % ComponentSummaryDialog  Construct and display the dialog.

            obj.network = network;

            obj.fig = uifigure('Name', 'Component Summary', ...
                'Position', [50 50 900 600], ...
                'Resize', 'on', ...
                'CloseRequestFcn', @(~,~) obj.onClose());

            % --- Filters ---
            uilabel(obj.fig, 'Text', 'Type:', ...
                'Position', [20 565 40 22]);
            obj.typeFilter = uidropdown(obj.fig, ...
                'Items', {'All'}, ...
                'Value', 'All', ...
                'Position', [65 565 140 22], ...
                'ValueChangedFcn', @(~,~) obj.applyFilters());

            uilabel(obj.fig, 'Text', 'Category:', ...
                'Position', [220 565 60 22]);
            obj.categoryFilter = uidropdown(obj.fig, ...
                'Items', {'All'}, ...
                'Value', 'All', ...
                'Position', [285 565 140 22], ...
                'ValueChangedFcn', @(~,~) obj.applyFilters());

            % --- Table ---
            colNames = {'Name', 'Type', 'Category', 'Diameter [m]', ...
                'Length [m]', 'dP [Pa]', 'mdot [kg/s]', ...
                'Velocity [m/s]', 'Re'};

            obj.summaryTable = uitable(obj.fig, ...
                'Position', [20 50 860 510], ...
                'ColumnName', colNames, ...
                'ColumnWidth', {120, 80, 90, 80, 80, 90, 90, 90, 80}, ...
                'RowName', {}, ...
                'ColumnSortable', true(1, numel(colNames)), ...
                'CellSelectionCallback', @(src, evt) obj.onCellSelect(src, evt), ...
                'DoubleClickedFcn', @(src, evt) obj.onDoubleClick(src, evt));

            % --- Buttons ---
            uibutton(obj.fig, 'push', ...
                'Text', 'Close', ...
                'Position', [20 10 80 30], ...
                'ButtonPushedFcn', @(~,~) obj.onClose());

            uibutton(obj.fig, 'push', ...
                'Text', 'Export CSV', ...
                'Position', [110 10 100 30], ...
                'ButtonPushedFcn', @(~,~) obj.onExportCSV());

            uibutton(obj.fig, 'push', ...
                'Text', 'Refresh', ...
                'Position', [220 10 80 30], ...
                'ButtonPushedFcn', @(~,~) obj.refreshData());

            % Load initial data
            obj.refreshData();
        end
    end

    methods (Access = private)
        function refreshData(obj)
            obj.allData = {};
            obj.allComponents = {};

            types = {'All'};
            categories = {'All'};

            if isprop(obj.network, 'links')
                links = obj.network.links;
                if iscell(links)
                    allLinks = links;
                else
                    allLinks = num2cell(links);
                end

                for k = 1:numel(allLinks)
                    lnk = allLinks{k};
                    comp = lnk.component;

                    if isempty(comp) || ~isobject(comp)
                        % Link without component: show basic link data
                        row = {lnk.name, lnk.type, '-', ...
                            lnk.diameter, lnk.length, ...
                            lnk.pressureDrop, lnk.massFlowRate, ...
                            lnk.velocity, lnk.reynoldsNumber};
                        obj.allData = [obj.allData; row];
                        obj.allComponents{end+1} = [];
                    else
                        compType = comp.type;
                        compCat  = comp.category;

                        if ~ismember(compType, types)
                            types{end+1} = compType; %#ok<AGROW>
                        end
                        if ~ismember(compCat, categories)
                            categories{end+1} = compCat; %#ok<AGROW>
                        end

                        % Extract diameter if available
                        diam = NaN;
                        if isprop(comp, 'diameter')
                            diam = comp.diameter;
                        elseif isfield(comp.geometry, 'diameter')
                            diam = comp.geometry.diameter;
                        end

                        len = NaN;
                        if isprop(comp, 'length')
                            len = comp.length;
                        elseif isfield(comp.geometry, 'length')
                            len = comp.geometry.length;
                        end

                        row = {comp.name, compType, compCat, ...
                            diam, len, ...
                            lnk.pressureDrop, lnk.massFlowRate, ...
                            lnk.velocity, lnk.reynoldsNumber};
                        obj.allData = [obj.allData; row];
                        obj.allComponents{end+1} = comp;
                    end
                end
            end

            obj.typeFilter.Items = types;
            obj.categoryFilter.Items = categories;

            obj.applyFilters();
        end

        function applyFilters(obj)
            if isempty(obj.allData)
                obj.summaryTable.Data = {};
                return
            end

            selType = obj.typeFilter.Value;
            selCat  = obj.categoryFilter.Value;

            mask = true(size(obj.allData, 1), 1);

            if ~strcmp(selType, 'All')
                for k = 1:size(obj.allData, 1)
                    if ~strcmp(obj.allData{k, 2}, selType)
                        mask(k) = false;
                    end
                end
            end

            if ~strcmp(selCat, 'All')
                for k = 1:size(obj.allData, 1)
                    if ~strcmp(obj.allData{k, 3}, selCat)
                        mask(k) = false;
                    end
                end
            end

            filteredData = obj.allData(mask, :);

            % Format numeric values for display
            displayData = cell(size(filteredData));
            for r = 1:size(filteredData, 1)
                for c = 1:size(filteredData, 2)
                    val = filteredData{r, c};
                    if isnumeric(val) && isscalar(val)
                        if isnan(val)
                            displayData{r, c} = '-';
                        else
                            displayData{r, c} = sprintf('%.4g', val);
                        end
                    else
                        displayData{r, c} = val;
                    end
                end
            end

            obj.summaryTable.Data = displayData;
        end

        function onCellSelect(~, ~, ~)
            % Placeholder for future selection handling
        end

        function onDoubleClick(obj, ~, evt)
            if isprop(evt, 'InteractionInformation')
                row = evt.InteractionInformation.Row;
            elseif isfield(evt, 'Indices') && ~isempty(evt.Indices)
                row = evt.Indices(1);
            else
                return
            end

            if row > 0 && row <= numel(obj.allComponents)
                comp = obj.allComponents{row};
                if ~isempty(comp) && isobject(comp)
                    PropertyDialog(comp, obj.network);
                end
            end
        end

        function onExportCSV(obj)
            [file, path] = uiputfile('*.csv', 'Export Component Summary');
            if isequal(file, 0)
                return
            end
            filepath = fullfile(path, file);

            colNames = {'Name', 'Type', 'Category', 'Diameter_m', ...
                'Length_m', 'dP_Pa', 'mdot_kgs', 'Velocity_ms', 'Re'};

            try
                fid = fopen(filepath, 'w');
                fprintf(fid, '%s\n', strjoin(colNames, ','));

                data = obj.allData;
                for r = 1:size(data, 1)
                    vals = cell(1, size(data, 2));
                    for c = 1:size(data, 2)
                        v = data{r, c};
                        if isnumeric(v) && isscalar(v)
                            vals{c} = sprintf('%.6g', v);
                        elseif ischar(v) || isstring(v)
                            vals{c} = char(v);
                        else
                            vals{c} = '';
                        end
                    end
                    fprintf(fid, '%s\n', strjoin(vals, ','));
                end
                fclose(fid);
                uialert(obj.fig, sprintf('Exported to:\n%s', filepath), ...
                    'Export CSV', 'Icon', 'info');
            catch ME
                uialert(obj.fig, sprintf('Export failed: %s', ME.message), ...
                    'Export Error');
            end
        end

        function onClose(obj)
            delete(obj.fig);
        end
    end
end
