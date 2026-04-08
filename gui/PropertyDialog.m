classdef PropertyDialog < handle
    % PropertyDialog  Tabbed component property editor.
    %
    %   Opens a modal dialog for editing properties of a specific
    %   ComponentBase instance within a FlowNetwork.
    %
    %   Example:
    %       dlg = PropertyDialog(myComponent, myNetwork);

    properties
        fig             % uifigure handle
        component       % ComponentBase handle
        network         % FlowNetwork handle
        tabGroup        % uitabgroup handle
        modified  (1,1) logical = false
    end

    properties (Access = private)
        % General tab widgets
        nameField
        typeLabel
        categoryLabel
        multiplierSpinner
        rotationDropdown

        % Properties tab widgets
        propsTab
        geomFields          % struct array: field name -> uieditfield

        % Heat Transfer tab widgets
        surfaceAreaField
        htcField
        wallTempField
        thermalResField
    end

    methods
        function obj = PropertyDialog(component, network)
            % PropertyDialog  Construct and display the dialog.
            %
            %   dlg = PropertyDialog(component, network)

            if nargin < 2
                error('PropertyDialog:InvalidArgs', ...
                    'Both component and network are required.');
            end

            obj.component = component;
            obj.network   = network;
            obj.modified  = false;

            % --- Create modal figure ---
            obj.fig = uifigure('Name', sprintf('Properties: %s', component.name), ...
                'Position', [200 150 500 600], ...
                'WindowStyle', 'modal', ...
                'Resize', 'off', ...
                'CloseRequestFcn', @(~,~) obj.onCancel());

            % --- Tab Group ---
            obj.tabGroup = uitabgroup(obj.fig, ...
                'Position', [10 60 480 530]);

            % Build tabs
            obj.buildGeneralTab();
            obj.buildPropertiesTab();
            obj.buildHeatTransferTab();

            % --- Bottom buttons ---
            uibutton(obj.fig, 'push', ...
                'Text', 'OK', ...
                'Position', [10 15 80 30], ...
                'ButtonPushedFcn', @(~,~) obj.onOK());

            uibutton(obj.fig, 'push', ...
                'Text', 'Cancel', ...
                'Position', [100 15 80 30], ...
                'ButtonPushedFcn', @(~,~) obj.onCancel());

            uibutton(obj.fig, 'push', ...
                'Text', 'Apply', ...
                'Position', [190 15 80 30], ...
                'ButtonPushedFcn', @(~,~) obj.applyChanges());

            uibutton(obj.fig, 'push', ...
                'Text', 'Save Default', ...
                'Position', [290 15 90 30], ...
                'ButtonPushedFcn', @(~,~) obj.saveDefaults());

            uibutton(obj.fig, 'push', ...
                'Text', 'Use Default', ...
                'Position', [390 15 90 30], ...
                'ButtonPushedFcn', @(~,~) obj.loadDefaults());

            % Wizard button - opens ComponentWizard for this component
            uibutton(obj.fig, 'push', ...
                'Text', 'Wizard...', ...
                'Position', [10 50 80 30], ...
                'ButtonPushedFcn', @(~,~) obj.openWizard());
        end
    end

    methods (Access = private)
        function openWizard(obj)
            % openWizard  Open ComponentWizard for this component.
            net = obj.network;
            linkIDs = net.getLinkIDs();
            targetLink = [];
            for k = 1:numel(linkIDs)
                lnk = net.getLink(linkIDs{k});
                if ~isempty(lnk.component) && lnk.component == obj.component
                    targetLink = lnk;
                    break
                end
            end
            if isempty(targetLink)
                return
            end
            delete(obj.fig);
            wizard = ComponentWizard(obj.component, targetLink, net);
            uiwait(wizard.fig);
        end

        % =============================================================
        %  General Tab
        % =============================================================
        function buildGeneralTab(obj)
            tab = uitab(obj.tabGroup, 'Title', 'General');

            yPos = 460;

            uilabel(tab, 'Text', 'Name:', ...
                'Position', [20 yPos 100 22]);
            obj.nameField = uieditfield(tab, 'text', ...
                'Value', obj.component.name, ...
                'Position', [130 yPos 320 22]);
            yPos = yPos - 40;

            uilabel(tab, 'Text', 'Type:', ...
                'Position', [20 yPos 100 22]);
            obj.typeLabel = uilabel(tab, ...
                'Text', obj.component.type, ...
                'Position', [130 yPos 320 22], ...
                'FontWeight', 'bold');
            yPos = yPos - 40;

            uilabel(tab, 'Text', 'Category:', ...
                'Position', [20 yPos 100 22]);
            obj.categoryLabel = uilabel(tab, ...
                'Text', obj.component.category, ...
                'Position', [130 yPos 320 22], ...
                'FontWeight', 'bold');
            yPos = yPos - 40;

            uilabel(tab, 'Text', 'Multiplier:', ...
                'Position', [20 yPos 100 22]);
            % Multiplier is stored on the FlowLink; provide a sensible default
            initMult = 1;
            obj.multiplierSpinner = uispinner(tab, ...
                'Value', initMult, ...
                'Limits', [1 100], ...
                'Step', 1, ...
                'Position', [130 yPos 120 22]);
            yPos = yPos - 40;

            uilabel(tab, 'Text', 'Rotation:', ...
                'Position', [20 yPos 100 22]);
            rotItems = {'0', '90', '180', '270'};
            currentRot = num2str(obj.component.rotation);
            if ~ismember(currentRot, rotItems)
                currentRot = '0';
            end
            obj.rotationDropdown = uidropdown(tab, ...
                'Items', rotItems, ...
                'Value', currentRot, ...
                'Position', [130 yPos 120 22]);
        end

        % =============================================================
        %  Properties Tab (dynamic)
        % =============================================================
        function buildPropertiesTab(obj)
            obj.propsTab = uitab(obj.tabGroup, 'Title', 'Properties');
            obj.geomFields = struct();

            geom = obj.component.geometry;
            fnames = fieldnames(geom);
            yPos = 460;

            for k = 1:numel(fnames)
                fn = fnames{k};
                val = geom.(fn);

                uilabel(obj.propsTab, 'Text', fn, ...
                    'Position', [20 yPos 180 22]);

                if isnumeric(val) && isscalar(val)
                    ef = uieditfield(obj.propsTab, 'numeric', ...
                        'Value', val, ...
                        'Position', [210 yPos 240 22], ...
                        'ValueDisplayFormat', '%.6g');
                    obj.geomFields.(fn) = ef;
                else
                    % Non-numeric: show as text
                    ef = uieditfield(obj.propsTab, 'text', ...
                        'Value', num2str(val), ...
                        'Position', [210 yPos 240 22]);
                    obj.geomFields.(fn) = ef;
                end
                yPos = yPos - 35;
            end

            % If component has a Correlation property, add button
            if ~isempty(obj.component.userCorrelation) || ...
                    isprop(obj.component, 'userCorrelation')
                yPos = yPos - 10;
                uibutton(obj.propsTab, 'push', ...
                    'Text', 'Edit Correlation...', ...
                    'Position', [20 yPos 200 30], ...
                    'ButtonPushedFcn', @(~,~) obj.openCorrelationEditor());
            end
        end

        % =============================================================
        %  Heat Transfer Tab
        % =============================================================
        function buildHeatTransferTab(obj)
            tab = uitab(obj.tabGroup, 'Title', 'Heat Transfer');

            tp = obj.component.thermalProps;
            yPos = 460;

            uilabel(tab, 'Text', 'Surface Area [m^2]:', ...
                'Position', [20 yPos 180 22]);
            saVal = tp.surfaceArea;
            if isnan(saVal); saVal = 0; end
            obj.surfaceAreaField = uieditfield(tab, 'numeric', ...
                'Value', saVal, ...
                'Position', [210 yPos 240 22], ...
                'ValueDisplayFormat', '%.6g');
            yPos = yPos - 40;

            uilabel(tab, 'Text', 'Heat Transfer Coeff [W/(m^2*K)]:', ...
                'Position', [20 yPos 180 22]);
            htcVal = tp.heatTransferCoeff;
            if isnan(htcVal); htcVal = 0; end
            obj.htcField = uieditfield(tab, 'numeric', ...
                'Value', htcVal, ...
                'Position', [210 yPos 240 22], ...
                'ValueDisplayFormat', '%.6g');
            yPos = yPos - 40;

            uilabel(tab, 'Text', 'Wall Temp [K]:', ...
                'Position', [20 yPos 180 22]);
            twVal = tp.wallTemp;
            if isnan(twVal); twVal = 0; end
            obj.wallTempField = uieditfield(tab, 'numeric', ...
                'Value', twVal, ...
                'Position', [210 yPos 240 22], ...
                'ValueDisplayFormat', '%.6g');
            yPos = yPos - 40;

            uilabel(tab, 'Text', 'Thermal Resistance [K/W]:', ...
                'Position', [20 yPos 180 22]);
            trVal = tp.thermalResistance;
            if isnan(trVal); trVal = 0; end
            obj.thermalResField = uieditfield(tab, 'numeric', ...
                'Value', trVal, ...
                'Position', [210 yPos 240 22], ...
                'ValueDisplayFormat', '%.6g');
        end

        % =============================================================
        %  Callbacks
        % =============================================================
        function onOK(obj)
            obj.applyChanges();
            delete(obj.fig);
        end

        function onCancel(obj)
            delete(obj.fig);
        end

        function openCorrelationEditor(obj)
            corr = obj.component.userCorrelation;
            if isempty(corr)
                editor = CorrelationEditor([]);
            else
                editor = CorrelationEditor(corr);
            end
            % Wait for editor to finish
            if isvalid(editor.fig)
                uiwait(editor.fig);
            end
            if editor.confirmed && ~isempty(editor.correlation)
                obj.component.userCorrelation = editor.correlation;
                obj.modified = true;
            end
        end
    end

    methods
        function applyChanges(obj)
            % applyChanges  Write widget values back to the component.

            obj.component.name = obj.nameField.Value;
            obj.component.rotation = str2double(obj.rotationDropdown.Value);

            % Geometry fields
            geom = obj.component.geometry;
            fnames = fieldnames(obj.geomFields);
            for k = 1:numel(fnames)
                fn = fnames{k};
                widget = obj.geomFields.(fn);
                if isfield(geom, fn) && isprop(widget, 'Value')
                    geom.(fn) = widget.Value;
                end
            end
            obj.component.geometry = geom;

            % Thermal properties
            tp = obj.component.thermalProps;
            saVal = obj.surfaceAreaField.Value;
            tp.surfaceArea = saVal;
            htcVal = obj.htcField.Value;
            tp.heatTransferCoeff = htcVal;
            twVal = obj.wallTempField.Value;
            tp.wallTemp = twVal;
            trVal = obj.thermalResField.Value;
            tp.thermalResistance = trVal;
            obj.component.thermalProps = tp;

            obj.modified = true;
        end

        function loadDefaults(obj)
            % loadDefaults  Reset component to factory defaults.

            defaultFile = fullfile(fileparts(mfilename('fullpath')), ...
                '..', 'defaults', [obj.component.type '_defaults.mat']);
            if isfile(defaultFile)
                data = load(defaultFile, 'defaults');
                if isfield(data, 'defaults')
                    d = data.defaults;
                    if isfield(d, 'geometry')
                        obj.component.geometry = d.geometry;
                    end
                    if isfield(d, 'thermalProps')
                        obj.component.thermalProps = d.thermalProps;
                    end
                    % Refresh UI
                    delete(obj.fig);
                    PropertyDialog(obj.component, obj.network);
                end
            else
                uialert(obj.fig, 'No default file found for this component type.', ...
                    'Load Defaults');
            end
        end

        function saveDefaults(obj)
            % saveDefaults  Save current component settings as defaults.

            defaultDir = fullfile(fileparts(mfilename('fullpath')), '..', 'defaults');
            if ~isfolder(defaultDir)
                mkdir(defaultDir);
            end
            defaultFile = fullfile(defaultDir, [obj.component.type '_defaults.mat']);
            defaults.geometry = obj.component.geometry; %#ok<STRNU>
            defaults.thermalProps = obj.component.thermalProps; %#ok<STRNU>
            save(defaultFile, 'defaults');
            uialert(obj.fig, sprintf('Defaults saved to:\n%s', defaultFile), ...
                'Save Defaults', 'Icon', 'info');
        end
    end
end
