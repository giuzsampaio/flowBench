classdef FindDialog < handle
    % FindDialog  Find component or link by name in the network.
    %
    %   Searches the network for nodes/links matching a query string, and
    %   allows the user to center the canvas on the found item.
    %
    %   Example:
    %       dlg = FindDialog(myNetwork, myCanvas);

    properties
        fig         % uifigure handle
        network     % FlowNetwork handle
        canvas      % NetworkCanvas handle (for centering)
    end

    properties (Access = private)
        searchField
        resultsList
        goToButton
        matchedItems    % cell array of structs: {type, id, name, handle}
    end

    methods
        function obj = FindDialog(network, canvas)
            % FindDialog  Construct and display the dialog.

            if nargin < 1
                error('FindDialog:InvalidArgs', 'network is required.');
            end

            obj.network = network;
            if nargin >= 2
                obj.canvas = canvas;
            else
                obj.canvas = [];
            end
            obj.matchedItems = {};

            obj.fig = uifigure('Name', 'Find Component', ...
                'Position', [300 300 400 200], ...
                'Resize', 'off', ...
                'CloseRequestFcn', @(~,~) obj.onClose());

            % --- Search Field ---
            uilabel(obj.fig, 'Text', 'Search:', ...
                'Position', [20 160 60 22]);
            obj.searchField = uieditfield(obj.fig, 'text', ...
                'Position', [80 160 210 22], ...
                'ValueChangedFcn', @(~,~) obj.onSearch());

            uibutton(obj.fig, 'push', ...
                'Text', 'Find', ...
                'Position', [300 160 80 22], ...
                'ButtonPushedFcn', @(~,~) obj.onSearch());

            % --- Results List ---
            uilabel(obj.fig, 'Text', 'Results:', ...
                'Position', [20 130 80 22]);
            obj.resultsList = uilistbox(obj.fig, ...
                'Position', [20 40 360 90], ...
                'Items', {}, ...
                'ValueChangedFcn', @(~,~) obj.onResultSelect());

            % --- Buttons ---
            obj.goToButton = uibutton(obj.fig, 'push', ...
                'Text', 'Go To', ...
                'Position', [20 5 80 28], ...
                'Enable', 'off', ...
                'ButtonPushedFcn', @(~,~) obj.onGoTo());

            uibutton(obj.fig, 'push', ...
                'Text', 'Close', ...
                'Position', [300 5 80 28], ...
                'ButtonPushedFcn', @(~,~) obj.onClose());
        end
    end

    methods (Access = private)
        function onSearch(obj)
            query = lower(strtrim(obj.searchField.Value));
            if isempty(query)
                obj.resultsList.Items = {};
                obj.matchedItems = {};
                obj.goToButton.Enable = 'off';
                return
            end

            obj.matchedItems = {};
            displayItems = {};

            % Search nodes
            if isprop(obj.network, 'nodes') && ~isempty(obj.network.nodes)
                nodes = obj.network.nodes;
                if iscell(nodes)
                    allNodes = nodes;
                else
                    allNodes = num2cell(nodes);
                end
                for k = 1:numel(allNodes)
                    n = allNodes{k};
                    if contains(lower(n.name), query) || contains(lower(n.id), query)
                        item.type = 'node';
                        item.id = n.id;
                        item.name = n.name;
                        item.handle = n;
                        obj.matchedItems{end+1} = item; %#ok<AGROW>
                        displayItems{end+1} = sprintf('[Node] %s (%s)', n.name, n.id(1:min(8,end))); %#ok<AGROW>
                    end
                end
            end

            % Search links
            if isprop(obj.network, 'links') && ~isempty(obj.network.links)
                links = obj.network.links;
                if iscell(links)
                    allLinks = links;
                else
                    allLinks = num2cell(links);
                end
                for k = 1:numel(allLinks)
                    lnk = allLinks{k};
                    nameMatch = contains(lower(lnk.name), query);
                    idMatch = contains(lower(lnk.id), query);

                    compMatch = false;
                    compName = '';
                    if ~isempty(lnk.component) && isobject(lnk.component)
                        compName = lnk.component.name;
                        compMatch = contains(lower(compName), query);
                    end

                    if nameMatch || idMatch || compMatch
                        item.type = 'link';
                        item.id = lnk.id;
                        item.name = lnk.name;
                        item.handle = lnk;
                        obj.matchedItems{end+1} = item; %#ok<AGROW>
                        label = lnk.name;
                        if ~isempty(compName)
                            label = sprintf('%s [%s]', label, compName);
                        end
                        displayItems{end+1} = sprintf('[Link] %s', label); %#ok<AGROW>
                    end
                end
            end

            obj.resultsList.Items = displayItems;
            if ~isempty(displayItems)
                obj.resultsList.Value = displayItems{1};
                obj.goToButton.Enable = 'on';
            else
                obj.goToButton.Enable = 'off';
            end
        end

        function onResultSelect(obj)
            if ~isempty(obj.resultsList.Value)
                obj.goToButton.Enable = 'on';
            end
        end

        function onGoTo(obj)
            if isempty(obj.matchedItems) || isempty(obj.resultsList.Value)
                return
            end

            % Find the selected index
            selectedStr = obj.resultsList.Value;
            allItems = obj.resultsList.Items;
            idx = find(strcmp(allItems, selectedStr), 1);
            if isempty(idx) || idx > numel(obj.matchedItems)
                return
            end

            item = obj.matchedItems{idx};

            % Center canvas on the found item
            if ~isempty(obj.canvas) && isobject(obj.canvas) && isvalid(obj.canvas)
                % Select the item
                if ismethod(obj.canvas, 'selectItem')
                    obj.canvas.selectItem(item.id);
                end
                % Center on item
                if ismethod(obj.canvas, 'centerOn')
                    if strcmp(item.type, 'node') && isprop(item.handle, 'position')
                        obj.canvas.centerOn(item.handle.position);
                    elseif strcmp(item.type, 'link')
                        % Center on the midpoint between from/to nodes
                        obj.canvas.centerOn(item.id);
                    end
                end
                % Alternatively, try panTo or scrollTo
                if ismethod(obj.canvas, 'panTo')
                    if strcmp(item.type, 'node') && isprop(item.handle, 'position')
                        obj.canvas.panTo(item.handle.position);
                    end
                end
            end
        end

        function onClose(obj)
            delete(obj.fig);
        end
    end
end
