classdef AdvisorEditorDialog < handle
    % AdvisorEditorDialog  Table-based editor for component advisor entries.

    properties (Access = private)
        fig
        advisor
        dataTable
        searchTestField
        searchResultLabel
    end

    methods
        function obj = AdvisorEditorDialog(advisor)
            obj.advisor = advisor;
            obj.buildUI();
            obj.populateTable();
        end
    end

    methods (Access = private)
        function buildUI(obj)
            obj.fig = uifigure('Name', 'Component Advisor Editor', ...
                'Position', [100 100 750 500]);

            gl = uigridlayout(obj.fig, ...
                'RowHeight', {30, '1x', 30, 35}, ...
                'ColumnWidth', {'1x'}, ...
                'Padding', [10 10 10 10], ...
                'RowSpacing', 5);

            % Test search bar
            searchGrid = uigridlayout(gl, ...
                'RowHeight', {25}, ...
                'ColumnWidth', {80, '1x', '1x'}, ...
                'Padding', [0 0 0 0]);
            searchGrid.Layout.Row = 1;
            uilabel(searchGrid, 'Text', 'Test Search:');
            obj.searchTestField = uieditfield(searchGrid, 'text', ...
                'Placeholder', 'Type a query to test matching...', ...
                'ValueChangedFcn', @(~,~) obj.onTestSearch());
            obj.searchResultLabel = uilabel(searchGrid, 'Text', '', ...
                'FontAngle', 'italic');

            % Data table
            obj.dataTable = uitable(gl, ...
                'ColumnName', {'Keywords', 'Component', 'Description', 'Category', 'Notes'}, ...
                'ColumnEditable', true(1, 5), ...
                'ColumnWidth', {200, 100, 200, 80, 120});
            obj.dataTable.Layout.Row = 2;

            % Action buttons
            btnGrid = uigridlayout(gl, ...
                'RowHeight', {25}, ...
                'ColumnWidth', {80, 80, 80, '1x'}, ...
                'Padding', [0 0 0 0]);
            btnGrid.Layout.Row = 3;
            uibutton(btnGrid, 'Text', 'Add Row', ...
                'ButtonPushedFcn', @(~,~) obj.addRow());
            uibutton(btnGrid, 'Text', 'Delete Row', ...
                'ButtonPushedFcn', @(~,~) obj.deleteRow());
            uibutton(btnGrid, 'Text', 'Duplicate', ...
                'ButtonPushedFcn', @(~,~) obj.duplicateRow());

            % Save/Close
            saveBtnGrid = uigridlayout(gl, ...
                'RowHeight', {30}, ...
                'ColumnWidth', {'1x', 80, 80}, ...
                'Padding', [0 0 0 0]);
            saveBtnGrid.Layout.Row = 4;
            uilabel(saveBtnGrid);
            uibutton(saveBtnGrid, 'Text', 'Save', ...
                'ButtonPushedFcn', @(~,~) obj.onSave());
            uibutton(saveBtnGrid, 'Text', 'Close', ...
                'ButtonPushedFcn', @(~,~) delete(obj.fig));
        end

        function populateTable(obj)
            entries = obj.advisor.getAllEntries();
            n = numel(entries);
            data = cell(n, 5);
            for k = 1:n
                data{k, 1} = strjoin(entries(k).keywords, ', ');
                data{k, 2} = entries(k).component;
                data{k, 3} = entries(k).description;
                data{k, 4} = entries(k).category;
                data{k, 5} = entries(k).notes;
            end
            obj.dataTable.Data = data;
        end

        function addRow(obj)
            obj.dataTable.Data(end+1, :) = {'', '', '', '', ''};
        end

        function deleteRow(obj)
            data = obj.dataTable.Data;
            if size(data, 1) > 0
                data(end, :) = [];
                obj.dataTable.Data = data;
            end
        end

        function duplicateRow(obj)
            data = obj.dataTable.Data;
            if size(data, 1) > 0
                obj.dataTable.Data(end+1, :) = data(end, :);
            end
        end

        function onTestSearch(obj)
            query = obj.searchTestField.Value;
            if strlength(query) < 2
                obj.searchResultLabel.Text = '';
                return
            end
            hits = obj.advisor.search(query);
            if isempty(hits)
                obj.searchResultLabel.Text = 'No matches';
            else
                obj.searchResultLabel.Text = sprintf('Top match: [%s] %s', ...
                    hits(1).component, hits(1).description);
            end
        end

        function onSave(obj)
            data = obj.dataTable.Data;
            entries = repmat(struct('keywords',{{}},'component','','presets',struct(),...
                'description','','notes','','category',''), size(data, 1), 1);
            for k = 1:size(data, 1)
                keywords = strtrim(strsplit(data{k, 1}, ','));
                entries(k).keywords    = keywords(~cellfun('isempty', keywords));
                entries(k).component   = data{k, 2};
                entries(k).description = data{k, 3};
                entries(k).category    = data{k, 4};
                entries(k).notes       = data{k, 5};
                entries(k).presets     = struct();
            end

            jsonPath = fullfile(fileparts(fileparts(mfilename('fullpath'))), ...
                'data', 'component_advisor.json');
            jsonStr = jsonencode(entries);
            try
                fid = fopen(jsonPath, 'w');
                if fid == -1
                    uialert(obj.fig, 'Could not write to file.', 'Save Failed');
                    return
                end
                fwrite(fid, jsonStr);
                fclose(fid);
            catch e
                uialert(obj.fig, sprintf('Save failed: %s', e.message), 'Error');
                return
            end

            obj.advisor.reload();

            uialert(obj.fig, 'Advisor library saved and reloaded.', 'Saved', 'Icon', 'success');
        end
    end
end
