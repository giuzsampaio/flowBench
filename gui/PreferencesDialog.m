classdef PreferencesDialog < handle
    % PreferencesDialog  Application preferences for display, grid, and page.
    %
    %   Provides tabbed interface for configuring font, colors, grid, and
    %   page layout preferences.
    %
    %   Example:
    %       dlg = PreferencesDialog();

    properties
        fig         % uifigure handle
    end

    properties (Access = private)
        tabGroup

        % Display tab
        fontNameDropdown
        fontSizeSpinner
        componentColorDropdown
        backgroundColorDropdown
        linkColorDropdown
        selectionColorDropdown

        % Grid tab
        gridSpacingSpinner
        gridUnitDropdown
        snapToGridCheckbox

        % Page tab
        pageSizeDropdown
        orientationDropdown

        % Wizard tab widgets
        wizardAutoOpen
        curiositiesToggle
        aiBackendDropdown
        azureEndpointField
        azureApiKeyField
        templateFolderField
        canvasScaleField

        confirmed (1,1) logical = false
    end

    methods
        function obj = PreferencesDialog()
            % PreferencesDialog  Construct and display the dialog.

            obj.fig = uifigure('Name', 'Preferences', ...
                'Position', [200 100 500 450], ...
                'Resize', 'off', ...
                'CloseRequestFcn', @(~,~) obj.onCancel());

            obj.tabGroup = uitabgroup(obj.fig, ...
                'Position', [10 50 480 390]);

            obj.buildDisplayTab();
            obj.buildGridTab();
            obj.buildPageTab();
            obj.buildWizardTab();

            % --- Buttons ---
            uibutton(obj.fig, 'push', ...
                'Text', 'OK', ...
                'Position', [10 10 80 30], ...
                'ButtonPushedFcn', @(~,~) obj.onOK());

            uibutton(obj.fig, 'push', ...
                'Text', 'Cancel', ...
                'Position', [100 10 80 30], ...
                'ButtonPushedFcn', @(~,~) obj.onCancel());

            uibutton(obj.fig, 'push', ...
                'Text', 'Apply', ...
                'Position', [190 10 80 30], ...
                'ButtonPushedFcn', @(~,~) obj.onApply());

            uibutton(obj.fig, 'push', ...
                'Text', 'Reset Defaults', ...
                'Position', [290 10 110 30], ...
                'ButtonPushedFcn', @(~,~) obj.onResetDefaults());
        end
    end

    methods (Access = private)
        function buildDisplayTab(obj)
            tab = uitab(obj.tabGroup, 'Title', 'Display');

            y = 320;

            uilabel(tab, 'Text', 'Font Name:', ...
                'Position', [20 y 120 22]);
            fontList = {'Arial', 'Courier New', 'Helvetica', 'Times New Roman', ...
                'Calibri', 'Consolas', 'Verdana', 'Tahoma', 'Segoe UI'};
            obj.fontNameDropdown = uidropdown(tab, ...
                'Items', fontList, ...
                'Value', 'Arial', ...
                'Position', [160 y 280 22]);
            y = y - 40;

            uilabel(tab, 'Text', 'Font Size:', ...
                'Position', [20 y 120 22]);
            obj.fontSizeSpinner = uispinner(tab, ...
                'Value', 10, ...
                'Limits', [6 24], ...
                'Step', 1, ...
                'Position', [160 y 100 22]);
            y = y - 40;

            colorItems = {'Black', 'White', 'Red', 'Blue', 'Green', ...
                'Yellow', 'Cyan', 'Magenta', 'Gray', 'Dark Gray', ...
                'Light Blue', 'Light Green', 'Orange', 'Navy'};

            uilabel(tab, 'Text', 'Component Color:', ...
                'Position', [20 y 120 22]);
            obj.componentColorDropdown = uidropdown(tab, ...
                'Items', colorItems, ...
                'Value', 'Blue', ...
                'Position', [160 y 280 22]);
            y = y - 40;

            uilabel(tab, 'Text', 'Background Color:', ...
                'Position', [20 y 120 22]);
            obj.backgroundColorDropdown = uidropdown(tab, ...
                'Items', colorItems, ...
                'Value', 'White', ...
                'Position', [160 y 280 22]);
            y = y - 40;

            uilabel(tab, 'Text', 'Link Color:', ...
                'Position', [20 y 120 22]);
            obj.linkColorDropdown = uidropdown(tab, ...
                'Items', colorItems, ...
                'Value', 'Black', ...
                'Position', [160 y 280 22]);
            y = y - 40;

            uilabel(tab, 'Text', 'Selection Highlight:', ...
                'Position', [20 y 120 22]);
            obj.selectionColorDropdown = uidropdown(tab, ...
                'Items', colorItems, ...
                'Value', 'Orange', ...
                'Position', [160 y 280 22]);
        end

        function buildGridTab(obj)
            tab = uitab(obj.tabGroup, 'Title', 'Grid');

            y = 320;

            uilabel(tab, 'Text', 'Grid Spacing:', ...
                'Position', [20 y 120 22]);
            obj.gridSpacingSpinner = uispinner(tab, ...
                'Value', 10, ...
                'Limits', [1 200], ...
                'Step', 1, ...
                'Position', [160 y 100 22]);
            y = y - 40;

            uilabel(tab, 'Text', 'Grid Unit:', ...
                'Position', [20 y 120 22]);
            obj.gridUnitDropdown = uidropdown(tab, ...
                'Items', {'inches', 'cm', 'mm'}, ...
                'Value', 'inches', ...
                'Position', [160 y 140 22]);
            y = y - 40;

            obj.snapToGridCheckbox = uicheckbox(tab, ...
                'Text', 'Snap to Grid', ...
                'Value', true, ...
                'Position', [20 y 160 22]);
        end

        function buildWizardTab(obj)
            tab = uitab(obj.tabGroup, 'Title', 'Wizard');
            yPos = 420;

            % Auto-open wizard on placement
            uilabel(tab, 'Text', 'Open wizard on component placement:', ...
                'Position', [20 yPos 250 22]);
            wizAutoVal = true;
            if ispref('FlowBench', 'wizardAutoOpen')
                wizAutoVal = getpref('FlowBench', 'wizardAutoOpen');
            end
            obj.wizardAutoOpen = uicheckbox(tab, ...
                'Text', '', 'Value', wizAutoVal, ...
                'Position', [280 yPos 30 22]);
            yPos = yPos - 40;

            % Curiosities toggle
            uilabel(tab, 'Text', 'Show Tasha''s Curiosities:', ...
                'Position', [20 yPos 250 22]);
            curVal = true;
            if ispref('FlowBench', 'curiositiesEnabled')
                curVal = getpref('FlowBench', 'curiositiesEnabled');
            end
            obj.curiositiesToggle = uicheckbox(tab, ...
                'Text', '', 'Value', curVal, ...
                'Position', [280 yPos 30 22]);
            yPos = yPos - 40;

            % AI Backend
            uilabel(tab, 'Text', 'AI Backend:', ...
                'Position', [20 yPos 250 22]);
            backendVal = 'none';
            if ispref('FlowBench', 'aiBackend')
                backendVal = getpref('FlowBench', 'aiBackend');
            end
            obj.aiBackendDropdown = uidropdown(tab, ...
                'Items', {'None (TF-IDF only)', 'Ollama (local)', 'Azure OpenAI'}, ...
                'ItemsData', {'none', 'ollama', 'azure'}, ...
                'Value', backendVal, ...
                'Position', [280 yPos 180 22]);
            yPos = yPos - 40;

            % Azure endpoint
            uilabel(tab, 'Text', 'Azure Endpoint URL:', ...
                'Position', [20 yPos 250 22]);
            azEndVal = '';
            if ispref('FlowBench', 'azureEndpoint')
                azEndVal = getpref('FlowBench', 'azureEndpoint');
            end
            obj.azureEndpointField = uieditfield(tab, 'text', ...
                'Value', azEndVal, ...
                'Position', [280 yPos 180 22]);
            yPos = yPos - 40;

            % Azure API Key
            uilabel(tab, 'Text', 'Azure API Key:', ...
                'Position', [20 yPos 250 22]);
            azKeyVal = '';
            if ispref('FlowBench', 'azureApiKey')
                azKeyVal = getpref('FlowBench', 'azureApiKey');
            end
            obj.azureApiKeyField = uieditfield(tab, 'text', ...
                'Value', azKeyVal, ...
                'Position', [280 yPos 180 22]);
            yPos = yPos - 40;

            % Template folder
            uilabel(tab, 'Text', 'Template Library Folder:', ...
                'Position', [20 yPos 250 22]);
            tmplVal = '';
            if ispref('FlowBench', 'templateFolder')
                tmplVal = getpref('FlowBench', 'templateFolder');
            end
            obj.templateFolderField = uieditfield(tab, 'text', ...
                'Value', tmplVal, ...
                'Position', [280 yPos 140 22]);
            uibutton(tab, 'Text', '...', ...
                'Position', [425 yPos 35 22], ...
                'ButtonPushedFcn', @(~,~) obj.browseTemplateFolder());
            yPos = yPos - 40;

            % Canvas scale
            uilabel(tab, 'Text', 'Canvas Scale (grid units to meters):', ...
                'Position', [20 yPos 250 22]);
            scaleVal = 1.0;
            if ispref('FlowBench', 'canvasScale')
                scaleVal = getpref('FlowBench', 'canvasScale');
            end
            obj.canvasScaleField = uieditfield(tab, 'numeric', ...
                'Value', scaleVal, ...
                'Position', [280 yPos 80 22]);
        end

        function browseTemplateFolder(obj)
            folder = uigetdir('', 'Select Template Library Folder');
            if folder ~= 0
                obj.templateFolderField.Value = folder;
            end
        end

        function buildPageTab(obj)
            tab = uitab(obj.tabGroup, 'Title', 'Page');

            y = 320;

            uilabel(tab, 'Text', 'Page Size:', ...
                'Position', [20 y 120 22]);
            obj.pageSizeDropdown = uidropdown(tab, ...
                'Items', {'Letter', 'Legal', 'A4', 'Tabloid'}, ...
                'Value', 'Letter', ...
                'Position', [160 y 200 22]);
            y = y - 40;

            uilabel(tab, 'Text', 'Orientation:', ...
                'Position', [20 y 120 22]);
            obj.orientationDropdown = uidropdown(tab, ...
                'Items', {'Portrait', 'Landscape'}, ...
                'Value', 'Landscape', ...
                'Position', [160 y 200 22]);
        end

        function prefs = gatherPreferences(obj)
            % Collect current widget values into a struct.
            prefs.fontName       = obj.fontNameDropdown.Value;
            prefs.fontSize       = obj.fontSizeSpinner.Value;
            prefs.componentColor = obj.componentColorDropdown.Value;
            prefs.backgroundColor = obj.backgroundColorDropdown.Value;
            prefs.linkColor      = obj.linkColorDropdown.Value;
            prefs.selectionColor = obj.selectionColorDropdown.Value;
            prefs.gridSpacing    = obj.gridSpacingSpinner.Value;
            prefs.gridUnit       = obj.gridUnitDropdown.Value;
            prefs.snapToGrid     = obj.snapToGridCheckbox.Value;
            prefs.pageSize       = obj.pageSizeDropdown.Value;
            prefs.orientation    = obj.orientationDropdown.Value;
        end

        function savePreferences(obj)
            prefs = obj.gatherPreferences(); %#ok<NASGU>
            prefFile = fullfile(fileparts(mfilename('fullpath')), ...
                '..', 'preferences.mat');
            save(prefFile, 'prefs');

            % Save wizard preferences
            setpref('FlowBench', 'wizardAutoOpen', obj.wizardAutoOpen.Value);
            setpref('FlowBench', 'curiositiesEnabled', obj.curiositiesToggle.Value);
            setpref('FlowBench', 'aiBackend', obj.aiBackendDropdown.Value);
            setpref('FlowBench', 'azureEndpoint', obj.azureEndpointField.Value);
            setpref('FlowBench', 'azureApiKey', obj.azureApiKeyField.Value);
            setpref('FlowBench', 'templateFolder', obj.templateFolderField.Value);
            setpref('FlowBench', 'canvasScale', obj.canvasScaleField.Value);
        end

        function onOK(obj)
            obj.savePreferences();
            obj.confirmed = true;
            delete(obj.fig);
        end

        function onCancel(obj)
            obj.confirmed = false;
            delete(obj.fig);
        end

        function onApply(obj)
            obj.savePreferences();
        end

        function onResetDefaults(obj)
            obj.fontNameDropdown.Value = 'Arial';
            obj.fontSizeSpinner.Value = 10;
            obj.componentColorDropdown.Value = 'Blue';
            obj.backgroundColorDropdown.Value = 'White';
            obj.linkColorDropdown.Value = 'Black';
            obj.selectionColorDropdown.Value = 'Orange';
            obj.gridSpacingSpinner.Value = 10;
            obj.gridUnitDropdown.Value = 'inches';
            obj.snapToGridCheckbox.Value = true;
            obj.pageSizeDropdown.Value = 'Letter';
            obj.orientationDropdown.Value = 'Landscape';
        end
    end
end
