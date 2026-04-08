classdef ComponentWizard < handle
    % ComponentWizard  Guided component setup dialog.
    %
    %   wizard = ComponentWizard(component, link, network);
    %   uiwait(wizard.fig);
    %   if wizard.confirmed
    %       % component and link have been updated
    %   end

    properties
        fig                     % uifigure handle
        confirmed (1,1) logical = false
        component               % ComponentBase handle (or [])
        link                    % FlowLink handle
        network                 % FlowNetwork handle
    end

    properties (Access = private)
        advisor                 % ComponentAdvisor instance
        catalog                 % ManufacturerCatalog instance
        tabGroup                % uitabgroup for wizard steps

        % Step 1 widgets
        searchField
        searchResultsList
        browseTree

        % Step 2 widgets
        nominalSizeDropdown
        scheduleDropdown
        materialDropdown
        pipePreviewLabel

        % Step 3 widgets
        catalogCategoryDropdown
        catalogMfrDropdown
        catalogModelDropdown
        catalogPreviewTable

        % Step 4 widgets
        reviewTable

        % Tasha character
        tashaPanel
        tasha                   % TashaCharacter instance

        llmClient               % LLMClient instance
        llmButton               % "Ask AI" button (shown on no-match)
    end

    methods
        function obj = ComponentWizard(component, link, network)
            obj.component = component;
            obj.link      = link;
            obj.network   = network;
            obj.advisor   = ComponentAdvisor();
            obj.catalog   = ManufacturerCatalog();
            obj.llmClient = LLMClient();
            % Apply LLM preferences
            if ispref('FlowBench', 'aiBackend')
                backend = getpref('FlowBench', 'aiBackend');
                obj.llmClient.setBackend(backend);
                if strcmp(backend, 'azure')
                    if ispref('FlowBench', 'azureEndpoint')
                        obj.llmClient.setAzureEndpoint(getpref('FlowBench', 'azureEndpoint'));
                    end
                    if ispref('FlowBench', 'azureApiKey')
                        obj.llmClient.setAzureApiKey(getpref('FlowBench', 'azureApiKey'));
                    end
                end
            end

            obj.buildUI();
            obj.populateReview();
        end
    end

    methods (Access = private)
        function buildUI(obj)
            compName = '';
            if ~isempty(obj.component)
                compName = obj.component.type;
            end

            obj.fig = uifigure('Name', sprintf('Component Wizard: %s', compName), ...
                'Position', [150 100 620 550], ...
                'WindowStyle', 'modal', ...
                'CloseRequestFcn', @(~,~) obj.onCancel());

            mainGrid = uigridlayout(obj.fig, ...
                'RowHeight', {'1x', 60, 35}, ...
                'ColumnWidth', {'1x'}, ...
                'Padding', [10 10 10 10], ...
                'RowSpacing', 5);

            % --- Tab group for wizard steps ---
            obj.tabGroup = uitabgroup(mainGrid);
            obj.tabGroup.Layout.Row = 1;

            obj.buildStep1();
            obj.buildStep2();
            obj.buildStep3();
            obj.buildStep4();
            obj.tabGroup.SelectionChangedFcn = @(~,evt) obj.onTabChanged(evt);

            % --- Tasha character ---
            obj.tashaPanel = uipanel(mainGrid, 'BorderType', 'line');
            obj.tashaPanel.Layout.Row = 2;
            obj.tasha = TashaCharacter(obj.tashaPanel);
            if ispref('FlowBench', 'curiositiesEnabled')
                obj.tasha.setCuriositiesEnabled(getpref('FlowBench', 'curiositiesEnabled'));
            end
            obj.tasha.say('Welcome! Let me help you set up this component.');

            % --- Buttons ---
            btnGrid = uigridlayout(mainGrid, ...
                'RowHeight', {30}, ...
                'ColumnWidth', {'1x', 80, 80, 80}, ...
                'Padding', [0 0 0 0]);
            btnGrid.Layout.Row = 3;

            uilabel(btnGrid);  % spacer

            uibutton(btnGrid, 'Text', 'OK', ...
                'ButtonPushedFcn', @(~,~) obj.onOK());
            uibutton(btnGrid, 'Text', 'Skip', ...
                'ButtonPushedFcn', @(~,~) obj.onCancel());
            uibutton(btnGrid, 'Text', 'Cancel', ...
                'ButtonPushedFcn', @(~,~) obj.onCancel());
        end

        % =============================================================
        %  Step 1: Component Advisor
        % =============================================================
        function buildStep1(obj)
            tab = uitab(obj.tabGroup, 'Title', '1. What is this?');

            gl = uigridlayout(tab, ...
                'RowHeight', {30, '1x', 30}, ...
                'ColumnWidth', {'1x', '1x'}, ...
                'Padding', [10 10 10 10], ...
                'RowSpacing', 8);

            % Search bar
            obj.searchField = uieditfield(gl, 'text', ...
                'Placeholder', 'Search: e.g. "gate valve", "90 elbow", "centrifugal pump"...', ...
                'ValueChangedFcn', @(~,~) obj.onSearchChanged());
            obj.searchField.Layout.Row = 1;
            obj.searchField.Layout.Column = [1 2];

            % Search results list
            obj.searchResultsList = uilistbox(gl, ...
                'Items', {}, ...
                'ValueChangedFcn', @(~,~) obj.onAdvisorSelected());
            obj.searchResultsList.Layout.Row = 2;
            obj.searchResultsList.Layout.Column = 1;

            % Category browse tree (simple listbox grouped by category)
            cats = obj.advisor.getCategories();
            browseItems = {};
            browseData  = {};
            for c = 1:numel(cats)
                browseItems{end+1} = sprintf('--- %s ---', cats{c}); %#ok<AGROW>
                browseData{end+1}  = ''; %#ok<AGROW>
                entries = obj.advisor.getByCategory(cats{c});
                for e = 1:numel(entries)
                    browseItems{end+1} = sprintf('  %s', entries(e).description); %#ok<AGROW>
                    browseData{end+1}  = jsonencode(entries(e)); %#ok<AGROW>
                end
            end
            obj.browseTree = uilistbox(gl, ...
                'Items', browseItems, ...
                'ItemsData', browseData, ...
                'ValueChangedFcn', @(~,~) obj.onBrowseSelected());
            obj.browseTree.Layout.Row = 2;
            obj.browseTree.Layout.Column = 2;

            % Ask AI button (hidden by default)
            obj.llmButton = uibutton(gl, ...
                'Text', 'Ask AI Assistant...', ...
                'Visible', 'off', ...
                'ButtonPushedFcn', @(~,~) obj.onAskLLM());
            obj.llmButton.Layout.Row = 3;
            obj.llmButton.Layout.Column = [1 2];
        end

        % =============================================================
        %  Step 2: Pipe Schedule
        % =============================================================
        function buildStep2(obj)
            tab = uitab(obj.tabGroup, 'Title', '2. What size?');

            gl = uigridlayout(tab, ...
                'RowHeight', {30, 30, 30, 30, '1x'}, ...
                'ColumnWidth', {120, '1x'}, ...
                'Padding', [10 10 10 10], ...
                'RowSpacing', 8);

            % Nominal size
            uilabel(gl, 'Text', 'Nominal Size:');
            sizes = PipeScheduleDatabase.list();
            sizeStrs = arrayfun(@(s) sprintf('%.3g"', s), sizes, 'UniformOutput', false);
            obj.nominalSizeDropdown = uidropdown(gl, ...
                'Items', sizeStrs, ...
                'ItemsData', sizes, ...
                'ValueChangedFcn', @(~,~) obj.onNominalSizeChanged());
            if any(sizes == 2)
                obj.nominalSizeDropdown.Value = 2;
            end

            % Schedule
            uilabel(gl, 'Text', 'Schedule:');
            obj.scheduleDropdown = uidropdown(gl, ...
                'Items', {}, ...
                'ValueChangedFcn', @(~,~) obj.onScheduleChanged());

            % Material
            uilabel(gl, 'Text', 'Material:');
            materials = PipeScheduleDatabase.listMaterials();
            obj.materialDropdown = uidropdown(gl, ...
                'Items', materials, ...
                'Value', materials{1});

            % Preview
            uilabel(gl, 'Text', 'Dimensions:');
            obj.pipePreviewLabel = uilabel(gl, ...
                'Text', 'Select size and schedule above', ...
                'FontWeight', 'bold');

            % Trigger initial population
            obj.onNominalSizeChanged();
        end

        % =============================================================
        %  Step 3: Manufacturer Catalog
        % =============================================================
        function buildStep3(obj)
            tab = uitab(obj.tabGroup, 'Title', '3. Which product?');

            gl = uigridlayout(tab, ...
                'RowHeight', {30, 30, 30, '1x'}, ...
                'ColumnWidth', {120, '1x'}, ...
                'Padding', [10 10 10 10], ...
                'RowSpacing', 8);

            % Category
            uilabel(gl, 'Text', 'Category:');
            cats = obj.catalog.listCategories();
            obj.catalogCategoryDropdown = uidropdown(gl, ...
                'Items', cats, ...
                'ValueChangedFcn', @(~,~) obj.onCatalogCategoryChanged());

            % Manufacturer
            uilabel(gl, 'Text', 'Manufacturer:');
            obj.catalogMfrDropdown = uidropdown(gl, ...
                'Items', {}, ...
                'ValueChangedFcn', @(~,~) obj.onCatalogMfrChanged());

            % Model
            uilabel(gl, 'Text', 'Model:');
            obj.catalogModelDropdown = uidropdown(gl, ...
                'Items', {}, ...
                'ValueChangedFcn', @(~,~) obj.onCatalogModelChanged());

            % Preview table
            obj.catalogPreviewTable = uitable(gl, ...
                'ColumnName', {});
            obj.catalogPreviewTable.Layout.Row = 4;
            obj.catalogPreviewTable.Layout.Column = [1 2];

            if ~isempty(cats)
                obj.onCatalogCategoryChanged();
            end
        end

        % =============================================================
        %  Step 4: Review & Confirm
        % =============================================================
        function buildStep4(obj)
            tab = uitab(obj.tabGroup, 'Title', '4. Review');

            gl = uigridlayout(tab, ...
                'RowHeight', {'1x'}, ...
                'ColumnWidth', {'1x'}, ...
                'Padding', [10 10 10 10]);

            obj.reviewTable = uitable(gl, ...
                'ColumnName', {'Property', 'Value'}, ...
                'ColumnEditable', [false, true], ...
                'ColumnWidth', {180, 300});
        end

        % =============================================================
        %  Callbacks
        % =============================================================
        function onTabChanged(obj, evt)
            tabTitle = evt.NewValue.Title;
            switch tabTitle
                case '1. What is this?'
                    obj.tasha.setPose('thinking');
                    obj.tasha.say('Search for your component or browse the categories.');
                case '2. What size?'
                    obj.tasha.setPose('pointing');
                    obj.tasha.say('Pick a pipe size and schedule. I''ll fill in the dimensions.');
                case '3. Which product?'
                    obj.tasha.setPose('pointing');
                    obj.tasha.say('Browse manufacturer catalogs to import product data.');
                case '4. Review'
                    obj.tasha.setPose('neutral');
                    obj.tasha.say('Review the settings below. Edit anything that needs adjusting.');
            end
            if obj.tasha.isCuriositiesEnabled()
                obj.tasha.showFact();
            end
        end

        function onSearchChanged(obj)
            query = obj.searchField.Value;
            if strlength(query) < 2
                obj.searchResultsList.Items = {};
                return
            end
            hits = obj.advisor.search(query);
            if isempty(hits)
                obj.searchResultsList.Items     = {'No matches found'};
                obj.searchResultsList.ItemsData = {''};
                if obj.llmClient.isConfigured()
                    obj.llmButton.Visible = 'on';
                end
                return
            end
            obj.llmButton.Visible = 'off';
            items = cell(1, numel(hits));
            data  = cell(1, numel(hits));
            for k = 1:numel(hits)
                items{k} = sprintf('[%s] %s', hits(k).component, hits(k).description);
                data{k}  = jsonencode(hits(k));
            end
            obj.searchResultsList.Items     = items;
            obj.searchResultsList.ItemsData = data;
        end

        function onAdvisorSelected(obj)
            val = obj.searchResultsList.Value;
            if isempty(val) || isempty(val{1})
                return
            end
            obj.applyAdvisorEntry(val{1});
        end

        function onBrowseSelected(obj)
            val = obj.browseTree.Value;
            if isempty(val) || isempty(val{1})
                return
            end
            obj.applyAdvisorEntry(val{1});
        end

        function applyAdvisorEntry(obj, jsonStr)
            try
                entry = jsondecode(jsonStr);
            catch
                return
            end

            msg = sprintf('Tasha: "%s"', entry.description);
            if isfield(entry, 'notes') && ~isempty(entry.notes)
                msg = sprintf('%s\nTip: %s', msg, entry.notes);
            end
            obj.tasha.setPose('excited');
            obj.tasha.say(msg);

            if ~isempty(obj.component) && isfield(entry, 'presets') && isstruct(entry.presets)
                fnames = fieldnames(entry.presets);
                for k = 1:numel(fnames)
                    fn = fnames{k};
                    try
                        if isprop(obj.component, fn)
                            obj.component.(fn) = entry.presets.(fn);
                        end
                        if isstruct(obj.component.geometry) && isfield(obj.component.geometry, fn)
                            geom = obj.component.geometry;
                            geom.(fn) = entry.presets.(fn);
                            obj.component.geometry = geom;
                        end
                    catch
                    end
                end
            end

            obj.populateReview();
        end

        function onNominalSizeChanged(obj)
            nomSize = obj.nominalSizeDropdown.Value;
            schedules = PipeScheduleDatabase.getSchedules(nomSize);
            obj.scheduleDropdown.Items     = schedules;
            obj.scheduleDropdown.ItemsData = schedules;
            if ~isempty(schedules)
                if any(strcmp(schedules, '40'))
                    obj.scheduleDropdown.Value = '40';
                else
                    obj.scheduleDropdown.Value = schedules{1};
                end
                obj.onScheduleChanged();
            end
        end

        function onScheduleChanged(obj)
            nomSize  = obj.nominalSizeDropdown.Value;
            schedule = obj.scheduleDropdown.Value;
            material = obj.materialDropdown.Value;

            dims = PipeScheduleDatabase.getDimensions(nomSize, schedule);
            if isempty(dims)
                obj.pipePreviewLabel.Text = 'No data for this combination';
                return
            end

            obj.pipePreviewLabel.Text = sprintf( ...
                'OD = %.1f mm | Wall = %.2f mm | ID = %.2f mm | Area = %.0f mm²', ...
                dims.OD_mm, dims.wall_mm, dims.ID_mm, dims.area_mm2);

            if ~isempty(obj.link)
                obj.link.diameter  = dims.ID_mm / 1000;
                obj.link.roughness = PipeScheduleDatabase.getRoughness(material);
                obj.link.computeArea();
            end

            if ~isempty(obj.component) && isstruct(obj.component.geometry) ...
                    && isfield(obj.component.geometry, 'diameter')
                geom = obj.component.geometry;
                geom.diameter = dims.ID_mm / 1000;
                obj.component.geometry = geom;
            end

            obj.populateReview();
        end

        function populateReview(obj)
            data = {};

            if ~isempty(obj.link)
                data(end+1, :) = {'Link: diameter (m)',    sprintf('%.4f', obj.link.diameter)};
                data(end+1, :) = {'Link: length (m)',      sprintf('%.2f', obj.link.length)};
                data(end+1, :) = {'Link: roughness (m)',   sprintf('%.2e', obj.link.roughness)};
                data(end+1, :) = {'Link: multiplier',      sprintf('%d', obj.link.multiplier)};
            end

            if ~isempty(obj.component)
                data(end+1, :) = {'Component: type',     obj.component.type};
                data(end+1, :) = {'Component: name',     obj.component.name};
                if isstruct(obj.component.geometry)
                    gf = fieldnames(obj.component.geometry);
                    for k = 1:numel(gf)
                        val = obj.component.geometry.(gf{k});
                        if isnumeric(val) && isscalar(val)
                            data(end+1, :) = {sprintf('Geometry: %s', gf{k}), sprintf('%.6g', val)}; %#ok<AGROW>
                        end
                    end
                end
            end

            if isempty(data)
                data = {'(no component)', ''};
            end
            obj.reviewTable.Data = data;
        end

        function onOK(obj)
            data = obj.reviewTable.Data;
            for k = 1:size(data, 1)
                propLabel = data{k, 1};
                valStr    = data{k, 2};
                try
                    if startsWith(propLabel, 'Link: ')
                        fn = strtrim(extractAfter(propLabel, 'Link: '));
                        fn = regexprep(fn, '\s*\(.*\)', '');
                        if isprop(obj.link, fn)
                            obj.link.(fn) = str2double(valStr);
                        end
                    elseif startsWith(propLabel, 'Component: ')
                        fn = strtrim(extractAfter(propLabel, 'Component: '));
                        if isprop(obj.component, fn)
                            if isnumeric(obj.component.(fn))
                                obj.component.(fn) = str2double(valStr);
                            else
                                obj.component.(fn) = valStr;
                            end
                        end
                    elseif startsWith(propLabel, 'Geometry: ')
                        fn = strtrim(extractAfter(propLabel, 'Geometry: '));
                        geom = obj.component.geometry;
                        if isfield(geom, fn)
                            geom.(fn) = str2double(valStr);
                            obj.component.geometry = geom;
                        end
                    end
                catch
                end
            end

            obj.confirmed = true;
            delete(obj.fig);
        end

        function onCancel(obj)
            obj.confirmed = false;
            delete(obj.fig);
        end

        function onCatalogCategoryChanged(obj)
            cat = obj.catalogCategoryDropdown.Value;
            mfrs = obj.catalog.listManufacturers(cat);
            obj.catalogMfrDropdown.Items = mfrs;
            if ~isempty(mfrs)
                obj.onCatalogMfrChanged();
            end
        end

        function onCatalogMfrChanged(obj)
            cat = obj.catalogCategoryDropdown.Value;
            mfr = obj.catalogMfrDropdown.Value;
            models = obj.catalog.getModels(cat, mfr);
            obj.catalogModelDropdown.Items = models;
            if ~isempty(models)
                obj.onCatalogModelChanged();
            end
        end

        function onCatalogModelChanged(obj)
            cat   = obj.catalogCategoryDropdown.Value;
            mfr   = obj.catalogMfrDropdown.Value;
            model = obj.catalogModelDropdown.Value;
            data  = obj.catalog.getData(cat, mfr, model);
            if ~isempty(data) && istable(data)
                obj.catalogPreviewTable.Data = data;
                obj.catalogPreviewTable.ColumnName = data.Properties.VariableNames;
                obj.tasha.setPose('excited');
                obj.tasha.say(sprintf('Found %d data points for %s %s.', height(data), mfr, model));
            end
        end

        function onAskLLM(obj)
            query = obj.searchField.Value;
            if isempty(query)
                return
            end

            obj.tasha.setPose('thinking');
            obj.tasha.say('Let me ask the AI assistant...');
            drawnow;

            response = obj.llmClient.ask(query);
            if isempty(response)
                obj.tasha.say('Sorry, the AI assistant didn''t respond. Try different keywords.');
                return
            end

            % Try to parse as JSON
            try
                entry = jsondecode(response);
                if isfield(entry, 'component') && isfield(entry, 'description')
                    item = sprintf('[%s] %s (AI suggestion)', entry.component, entry.description);
                    if ~isfield(entry, 'keywords'), entry.keywords = {}; end
                    if ~isfield(entry, 'notes'), entry.notes = ''; end
                    if ~isfield(entry, 'category'), entry.category = ''; end
                    if ~isfield(entry, 'presets'), entry.presets = struct(); end
                    obj.searchResultsList.Items     = {item};
                    obj.searchResultsList.ItemsData = {jsonencode(entry)};
                    obj.tasha.setPose('excited');
                    obj.tasha.say(sprintf('The AI suggests: %s', entry.description));
                else
                    obj.tasha.say(sprintf('AI response: %s', response));
                end
            catch
                obj.tasha.say(sprintf('AI suggestion: %s', response));
            end

            obj.llmButton.Visible = 'off';
        end
    end
end
