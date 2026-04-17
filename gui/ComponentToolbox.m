classdef ComponentToolbox < handle
    % ComponentToolbox  Left-side component palette panel for flowBench.
    %
    %   Presents all available flow network component types organized into
    %   collapsible categories.  Clicking a component button selects it for
    %   single placement on the canvas; double-clicking enables repeated
    %   placement mode.
    %
    %   Example:
    %       tb = ComponentToolbox(parentPanel, appHandle);
    %       tb.selectComponent('Bend');
    %       typeName = tb.getSelectedType();
    %       tb.clearSelection();

    % -----------------------------------------------------------------
    %  Properties
    % -----------------------------------------------------------------
    properties (SetAccess = private)
        panel                       % uipanel — outer container
        parentApp                   % FlowBenchApp handle
        buttons     struct          % Struct array of button info
        categories  cell            % Cell of category definition structs
    end

    properties
        selectedType    (1,:) char = ''     % Currently selected component type
        multiPlace      (1,1) logical = false  % True = keep placing after each click
    end

    properties (Access = private)
        scrollPanel                 % Inner scrollable panel
        categoryPanels  cell = {}   % Cell of category panel handles
        categoryLabels  cell = {}   % Cell of category header label handles
        categoryOpen    logical     % Logical array of expanded states
        buttonHandles   cell = {}   % Cell of uibutton handles
        buttonTypes     cell = {}   % Cell of type name strings (parallel to buttonHandles)
    end

    % -----------------------------------------------------------------
    %  Constructor
    % -----------------------------------------------------------------
    methods
        function obj = ComponentToolbox(parentContainer, appHandle)
            % ComponentToolbox  Create the toolbox inside parentContainer.
            %
            %   tb = ComponentToolbox(parentPanel, appHandle)

            obj.parentApp = appHandle;

            % Outer panel
            obj.panel = uipanel(parentContainer, ...
                'Title', 'Components', ...
                'FontWeight', 'bold', ...
                'FontSize', 12, ...
                'BackgroundColor', [0.94 0.94 0.94], ...
                'Units', 'pixels');

            % Load templates
            if ispref('FlowBench', 'templateFolder')
                tm = TemplateManager(getpref('FlowBench', 'templateFolder'));
            else
                tm = TemplateManager();
            end
            templateList = tm.listTemplates();
            templateTypes = {};
            for k = 1:numel(templateList)
                templateTypes{end+1} = ['TMPL:' templateList{k}.name]; %#ok<AGROW>
            end

            % Define component categories and their members
            obj.categories = { ...
                struct('name', 'Templates', 'types', {templateTypes}); ...
                struct('name', 'Resistive', 'types', {{ ...
                    'Bend', 'Coil', 'AreaChange', 'Orifice', 'Screen', ...
                    'Valve', 'Inlet', 'Exhaust', 'Nozzle', 'Filter', ...
                    'HeatSink', 'HeatExchanger', 'FanHeatSink', ...
                    'CardPassage', 'PowerSupply', 'ColdPlate', ...
                    'QuickDisconnect', 'FlowMap', 'GasFilter', ...
                    'RotatingDuct', 'InletExhaustScreen'}}); ...
                struct('name', 'Junction', 'types', {{ ...
                    'Tee', 'Cross', 'WyeSymmetric', 'WyeAsymmetric'}}); ...
                struct('name', 'Flow Driving', 'types', {{ ...
                    'Fan', 'Pump', 'VacuumPump'}}); ...
                struct('name', 'Boundary', 'types', {{ ...
                    'BoundaryNode'}}); ...
                struct('name', 'Advanced', 'types', {{ ...
                    'GenericResistance', 'GenericNode'}}) ...
            };

            obj.categoryOpen = true(numel(obj.categories), 1);

            obj.buildToolbox();
        end
    end

    % -----------------------------------------------------------------
    %  Public Methods
    % -----------------------------------------------------------------
    methods
        function selectComponent(obj, typeName)
            % selectComponent  Set the active placement type.
            %
            %   tb.selectComponent('Bend')

            obj.selectedType = typeName;
            obj.multiPlace = false;
            obj.updateButtonHighlights();
        end

        function clearSelection(obj)
            % clearSelection  Deselect the current component type.

            obj.selectedType = '';
            obj.multiPlace = false;
            obj.updateButtonHighlights();
        end

        function typeName = getSelectedType(obj)
            % getSelectedType  Return the currently selected type string.
            typeName = obj.selectedType;
        end
    end

    % -----------------------------------------------------------------
    %  Build the Toolbox UI
    % -----------------------------------------------------------------
    methods (Access = private)
        function buildToolbox(obj)
            % buildToolbox  Create all category headers and component buttons.

            obj.buttonHandles = {};
            obj.buttonTypes   = {};
            obj.categoryPanels = {};
            obj.categoryLabels = {};

            % We use a grid layout inside the panel for vertical stacking
            gl = uigridlayout(obj.panel, ...
                'Scrollable', 'on', ...
                'ColumnWidth', {'1x'}, ...
                'RowSpacing', 2, ...
                'Padding', [4 4 4 4], ...
                'BackgroundColor', [0.94 0.94 0.94]);

            % Calculate total rows: for each category, 1 header + ceil(nTypes/3) rows
            totalRows = 0;
            for c = 1:numel(obj.categories)
                cat = obj.categories{c};
                nTypes = numel(cat.types);
                nButtonRows = ceil(nTypes / 3);
                totalRows = totalRows + 1 + nButtonRows;  % 1 header + button rows
            end

            rowHeights = cell(1, totalRows);
            rowIdx = 0;
            for c = 1:numel(obj.categories)
                cat = obj.categories{c};
                nTypes = numel(cat.types);
                nButtonRows = ceil(nTypes / 3);
                rowIdx = rowIdx + 1;
                rowHeights{rowIdx} = 26;  % Header row
                for r = 1:nButtonRows
                    rowIdx = rowIdx + 1;
                    rowHeights{rowIdx} = 54;  % Button row
                end
            end
            gl.RowHeight = rowHeights;

            rowIdx = 0;
            for c = 1:numel(obj.categories)
                cat = obj.categories{c};
                nTypes = numel(cat.types);
                nButtonRows = ceil(nTypes / 3);

                % --- Category header ---
                rowIdx = rowIdx + 1;
                headerBtn = uibutton(gl, ...
                    'Text', ['  \x25BC  ' cat.name], ...
                    'FontWeight', 'bold', ...
                    'FontSize', 11, ...
                    'BackgroundColor', [0.80 0.82 0.86], ...
                    'HorizontalAlignment', 'left', ...
                    'ButtonPushedFcn', @(~,~) obj.toggleCategory(c));
                % Fix the text to use a proper triangle character
                if obj.categoryOpen(c)
                    headerBtn.Text = [char(9660) '  ' cat.name];
                else
                    headerBtn.Text = [char(9654) '  ' cat.name];
                end
                headerBtn.Layout.Row = rowIdx;
                headerBtn.Layout.Column = 1;
                obj.categoryLabels{c} = headerBtn;

                % --- Button sub-grid for this category ---
                % We create a sub-panel with a 3-column grid
                catStartRow = rowIdx + 1;
                catEndRow   = rowIdx + nButtonRows;

                catPanel = uipanel(gl, ...
                    'BorderType', 'none', ...
                    'BackgroundColor', [0.94 0.94 0.94]);
                catPanel.Layout.Row = [catStartRow, catEndRow];
                catPanel.Layout.Column = 1;
                obj.categoryPanels{c} = catPanel;

                catGrid = uigridlayout(catPanel, ...
                    'ColumnWidth', {'1x', '1x', '1x'}, ...
                    'RowSpacing', 2, ...
                    'ColumnSpacing', 2, ...
                    'Padding', [2 2 2 2], ...
                    'BackgroundColor', [0.94 0.94 0.94]);
                catGridRowH = cell(1, nButtonRows);
                for r = 1:nButtonRows
                    catGridRowH{r} = 50;
                end
                catGrid.RowHeight = catGridRowH;

                for t = 1:nTypes
                    typeName = cat.types{t};
                    bRow = ceil(t / 3);
                    bCol = mod(t - 1, 3) + 1;

                    btn = uibutton(catGrid, ...
                        'Text', obj.abbreviateType(typeName), ...
                        'FontSize', 8, ...
                        'WordWrap', 'on', ...
                        'BackgroundColor', [1 1 1], ...
                        'Tooltip', typeName, ...
                        'ButtonPushedFcn', @(~,~) obj.onButtonClick(typeName));
                    btn.Layout.Row = bRow;
                    btn.Layout.Column = bCol;

                    obj.buttonHandles{end+1} = btn;
                    obj.buttonTypes{end+1}   = typeName;
                end

                rowIdx = catEndRow;

                % Set initial visibility
                catPanel.Visible = 'on';
            end
        end

        function toggleCategory(obj, catIdx)
            % toggleCategory  Expand or collapse a category.

            obj.categoryOpen(catIdx) = ~obj.categoryOpen(catIdx);

            cat = obj.categories{catIdx};
            headerBtn = obj.categoryLabels{catIdx};
            catPanel  = obj.categoryPanels{catIdx};

            if obj.categoryOpen(catIdx)
                headerBtn.Text = [char(9660) '  ' cat.name];
                catPanel.Visible = 'on';
            else
                headerBtn.Text = [char(9654) '  ' cat.name];
                catPanel.Visible = 'off';
            end
        end

        function onButtonClick(obj, typeName)
            % onButtonClick  Handle single-click on a component button.

            if strcmp(obj.selectedType, typeName)
                % Second click on already selected = toggle multi-place
                obj.multiPlace = ~obj.multiPlace;
            else
                obj.selectedType = typeName;
                obj.multiPlace = false;
            end
            obj.updateButtonHighlights();
        end

        function updateButtonHighlights(obj)
            % updateButtonHighlights  Update button colors based on selection.

            for k = 1:numel(obj.buttonHandles)
                btn = obj.buttonHandles{k};
                if ~isvalid(btn)
                    continue
                end
                if strcmp(obj.buttonTypes{k}, obj.selectedType)
                    if obj.multiPlace
                        btn.BackgroundColor = [0.6 0.85 0.6];  % Green for multi
                    else
                        btn.BackgroundColor = [0.7 0.85 1.0];  % Blue for single
                    end
                else
                    btn.BackgroundColor = [1 1 1];
                end
            end
        end

        function abbr = abbreviateType(~, typeName)
            % abbreviateType  Shorten long type names for button display.

            if length(typeName) > 10
                % Insert line break at camelCase boundaries
                abbr = regexprep(typeName, '([a-z])([A-Z])', '$1\n$2');
            else
                abbr = typeName;
            end
        end
    end
end
