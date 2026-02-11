classdef GlobalEditingDialog < handle
    % GlobalEditingDialog  Bulk-edit selected component properties.
    %
    %   Opens a dialog allowing the user to change a property value across
    %   all selected components of a given type.
    %
    %   Example:
    %       dlg = GlobalEditingDialog(myNetwork, selectedComponentIDs);

    properties
        fig         % uifigure handle
        network     % FlowNetwork handle
        selectedIDs % cell array of selected component/link IDs
    end

    properties (Access = private)
        typeFilterDropdown
        propertyTable
        previewList
        statusLabel
    end

    methods
        function obj = GlobalEditingDialog(network, selectedIDs)
            % GlobalEditingDialog  Construct and display the dialog.

            if nargin < 2
                error('GlobalEditingDialog:InvalidArgs', ...
                    'Both network and selectedIDs are required.');
            end

            obj.network     = network;
            obj.selectedIDs = selectedIDs;

            obj.fig = uifigure('Name', 'Global Editing', ...
                'Position', [150 100 600 500], ...
                'Resize', 'off', ...
                'CloseRequestFcn', @(~,~) obj.onClose());

            % --- Component Type Filter ---
            uilabel(obj.fig, 'Text', 'Component Type:', ...
                'Position', [20 460 110 22]);

            typeList = obj.getSelectedTypes();
            if isempty(typeList)
                typeList = {'(none)'};
            end

            obj.typeFilterDropdown = uidropdown(obj.fig, ...
                'Items', typeList, ...
                'Value', typeList{1}, ...
                'Position', [140 460 200 22], ...
                'ValueChangedFcn', @(~,~) obj.refreshPropertyTable());

            % --- Property Table ---
            propPanel = uipanel(obj.fig, 'Title', 'Properties', ...
                'Position', [20 180 560 270]);

            obj.propertyTable = uitable(propPanel, ...
                'Position', [10 10 540 230], ...
                'ColumnName', {'Property', 'Current (first)', 'New Value'}, ...
                'ColumnWidth', {180, 150, 180}, ...
                'ColumnEditable', [false, false, true], ...
                'RowName', {});

            % --- Preview: affected components ---
            previewPanel = uipanel(obj.fig, 'Title', 'Affected Components', ...
                'Position', [20 70 560 100]);

            obj.previewList = uilistbox(previewPanel, ...
                'Position', [10 10 540 70], ...
                'Items', {});

            % --- Buttons ---
            uibutton(obj.fig, 'push', ...
                'Text', 'Apply to All Selected', ...
                'Position', [20 25 160 30], ...
                'ButtonPushedFcn', @(~,~) obj.onApply());

            uibutton(obj.fig, 'push', ...
                'Text', 'Close', ...
                'Position', [200 25 80 30], ...
                'ButtonPushedFcn', @(~,~) obj.onClose());

            obj.statusLabel = uilabel(obj.fig, ...
                'Text', '', ...
                'Position', [300 25 280 30], ...
                'FontColor', [0.2 0.5 0.2]);

            % Initial populate
            obj.refreshPropertyTable();
        end
    end

    methods (Access = private)
        function types = getSelectedTypes(obj)
            % Scan selected IDs and gather unique component types.
            types = {};
            comps = obj.getSelectedComponents();
            for k = 1:numel(comps)
                c = comps{k};
                if ~isempty(c) && isprop(c, 'type')
                    t = c.type;
                    if ~ismember(t, types)
                        types{end+1} = t; %#ok<AGROW>
                    end
                end
            end
            if isempty(types)
                types = {'(none)'};
            end
        end

        function comps = getSelectedComponents(obj)
            % Retrieve component handles matching selectedIDs from the network.
            comps = {};
            if isprop(obj.network, 'links')
                links = obj.network.links;
                if iscell(links)
                    allLinks = links;
                else
                    allLinks = num2cell(links);
                end
                for k = 1:numel(allLinks)
                    lnk = allLinks{k};
                    if ~isempty(lnk) && isprop(lnk, 'id')
                        if ismember(lnk.id, obj.selectedIDs)
                            if ~isempty(lnk.component) && isobject(lnk.component)
                                comps{end+1} = lnk.component; %#ok<AGROW>
                            end
                        end
                    end
                end
            end
        end

        function refreshPropertyTable(obj)
            selectedType = obj.typeFilterDropdown.Value;
            if strcmp(selectedType, '(none)')
                obj.propertyTable.Data = {};
                obj.previewList.Items = {};
                return
            end

            comps = obj.getSelectedComponents();
            filteredComps = {};
            filteredNames = {};
            for k = 1:numel(comps)
                c = comps{k};
                if strcmp(c.type, selectedType)
                    filteredComps{end+1} = c; %#ok<AGROW>
                    filteredNames{end+1} = c.name; %#ok<AGROW>
                end
            end

            obj.previewList.Items = filteredNames;

            if isempty(filteredComps)
                obj.propertyTable.Data = {};
                return
            end

            % Build property list from first component
            refComp = filteredComps{1};
            propNames = properties(refComp);

            data = cell(numel(propNames), 3);
            for k = 1:numel(propNames)
                pn = propNames{k};
                data{k, 1} = pn;
                try
                    val = refComp.(pn);
                    if isnumeric(val) && isscalar(val)
                        data{k, 2} = sprintf('%.6g', val);
                    elseif ischar(val)
                        data{k, 2} = val;
                    elseif islogical(val)
                        data{k, 2} = mat2str(val);
                    else
                        data{k, 2} = class(val);
                    end
                catch
                    data{k, 2} = '(error)';
                end
                data{k, 3} = '';
            end

            obj.propertyTable.Data = data;
        end

        function onApply(obj)
            data = obj.propertyTable.Data;
            if isempty(data)
                return
            end

            selectedType = obj.typeFilterDropdown.Value;
            comps = obj.getSelectedComponents();
            nChanged = 0;

            for row = 1:size(data, 1)
                propName = data{row, 1};
                newValStr = data{row, 3};
                if isempty(newValStr)
                    continue
                end

                for k = 1:numel(comps)
                    c = comps{k};
                    if ~strcmp(c.type, selectedType)
                        continue
                    end
                    try
                        oldVal = c.(propName);
                        if isnumeric(oldVal)
                            newVal = str2double(newValStr);
                            if ~isnan(newVal)
                                c.(propName) = newVal;
                                nChanged = nChanged + 1;
                            end
                        elseif islogical(oldVal)
                            if ismember(lower(newValStr), {'true', '1'})
                                c.(propName) = true;
                            else
                                c.(propName) = false;
                            end
                            nChanged = nChanged + 1;
                        elseif ischar(oldVal)
                            c.(propName) = newValStr;
                            nChanged = nChanged + 1;
                        end
                    catch
                        % Skip properties that cannot be set
                    end
                end
            end

            obj.statusLabel.Text = sprintf('Applied %d changes.', nChanged);
            obj.refreshPropertyTable();
        end

        function onClose(obj)
            delete(obj.fig);
        end
    end
end
