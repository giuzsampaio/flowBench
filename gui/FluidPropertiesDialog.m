classdef FluidPropertiesDialog < handle
    % FluidPropertiesDialog  Fluid selection and preview dialog.
    %
    %   Allows the user to select a fluid from FluidDatabase, preview its
    %   properties at ambient conditions, and optionally define a custom fluid.
    %
    %   Example:
    %       dlg = FluidPropertiesDialog(myNetwork);

    properties
        fig             % uifigure handle
        network         % FlowNetwork handle
        selectedFluid   % Fluid object
    end

    properties (Access = private)
        fluidDropdown
        previewTable
        customPanel
        mwField
        critTField
        critPField
        cpField
        confirmed (1,1) logical = false
    end

    methods
        function obj = FluidPropertiesDialog(network)
            % FluidPropertiesDialog  Construct and display the dialog.

            obj.network = network;

            obj.fig = uifigure('Name', 'Fluid Properties', ...
                'Position', [200 150 500 450], ...
                'Resize', 'off', ...
                'CloseRequestFcn', @(~,~) obj.onCancel());

            % --- Fluid Selection ---
            uilabel(obj.fig, 'Text', 'Select Fluid:', ...
                'Position', [20 410 100 22], ...
                'FontWeight', 'bold');

            % Build grouped list from FluidDatabase
            allFluids = FluidDatabase.list();
            gasItems = {};
            liquidItems = {};
            realGasItems = {};
            otherItems = {};
            for k = 1:numel(allFluids)
                try
                    f = FluidDatabase.get(allFluids{k});
                    cls = class(f);
                    switch cls
                        case 'IdealGas'
                            gasItems{end+1} = allFluids{k}; %#ok<AGROW>
                        case 'IncompressibleLiquid'
                            liquidItems{end+1} = allFluids{k}; %#ok<AGROW>
                        case 'RealGas'
                            realGasItems{end+1} = allFluids{k}; %#ok<AGROW>
                        otherwise
                            otherItems{end+1} = allFluids{k}; %#ok<AGROW>
                    end
                catch
                    otherItems{end+1} = allFluids{k}; %#ok<AGROW>
                end
            end

            groupedItems = [gasItems, liquidItems, realGasItems, otherItems];
            if isempty(groupedItems)
                groupedItems = {'Air'};
            end

            obj.fluidDropdown = uidropdown(obj.fig, ...
                'Items', groupedItems, ...
                'Value', groupedItems{1}, ...
                'Position', [130 410 350 22], ...
                'ValueChangedFcn', @(~,~) obj.updatePreview());

            % --- Preview Panel ---
            previewPanel = uipanel(obj.fig, 'Title', 'Properties at Ambient', ...
                'Position', [20 200 460 200]);

            obj.previewTable = uitable(previewPanel, ...
                'Position', [10 10 440 160], ...
                'ColumnName', {'Property', 'Value', 'Unit'}, ...
                'ColumnWidth', {150, 150, 100}, ...
                'RowName', {});

            % --- Custom Fluid Panel (collapsible) ---
            obj.customPanel = uipanel(obj.fig, 'Title', 'Custom Fluid (optional)', ...
                'Position', [20 60 460 130]);

            y = 80;
            uilabel(obj.customPanel, 'Text', 'Molecular Weight [g/mol]:', ...
                'Position', [10 y 180 22]);
            obj.mwField = uieditfield(obj.customPanel, 'numeric', ...
                'Value', 28.97, ...
                'Position', [200 y 100 22]);
            y = y - 35;

            uilabel(obj.customPanel, 'Text', 'Critical Temp [K]:', ...
                'Position', [10 y 130 22]);
            obj.critTField = uieditfield(obj.customPanel, 'numeric', ...
                'Value', 132.5, ...
                'Position', [200 y 100 22]);

            uilabel(obj.customPanel, 'Text', 'Critical P [Pa]:', ...
                'Position', [310 y 100 22]);
            obj.critPField = uieditfield(obj.customPanel, 'numeric', ...
                'Value', 3.77e6, ...
                'Position', [410 y 40 22], ...
                'ValueDisplayFormat', '%.3e');
            y = y - 35;

            uilabel(obj.customPanel, 'Text', 'Cp [J/(kg*K)]:', ...
                'Position', [10 y 130 22]);
            obj.cpField = uieditfield(obj.customPanel, 'numeric', ...
                'Value', 1005, ...
                'Position', [200 y 100 22]);

            % --- Buttons ---
            uibutton(obj.fig, 'push', ...
                'Text', 'OK', ...
                'Position', [20 15 80 30], ...
                'ButtonPushedFcn', @(~,~) obj.onOK());

            uibutton(obj.fig, 'push', ...
                'Text', 'Cancel', ...
                'Position', [110 15 80 30], ...
                'ButtonPushedFcn', @(~,~) obj.onCancel());

            uibutton(obj.fig, 'push', ...
                'Text', 'Apply', ...
                'Position', [200 15 80 30], ...
                'ButtonPushedFcn', @(~,~) obj.onApply());

            % Initial preview
            obj.updatePreview();
        end
    end

    methods (Access = private)
        function updatePreview(obj)
            fluidName = obj.fluidDropdown.Value;
            try
                f = FluidDatabase.get(fluidName);
                obj.selectedFluid = f;

                P0 = 101325;
                T0 = 293.15;

                rho = f.density(P0, T0);
                mu  = f.viscosity(T0);
                cp  = f.specificHeat(P0, T0);
                k   = f.thermalConductivity(T0);
                Pr  = f.prandtl(T0);

                data = { ...
                    'Density',              sprintf('%.4f', rho),   'kg/m^3'; ...
                    'Dynamic Viscosity',    sprintf('%.4e', mu),    'Pa*s'; ...
                    'Specific Heat (Cp)',   sprintf('%.2f', cp),    'J/(kg*K)'; ...
                    'Thermal Conductivity', sprintf('%.4f', k),     'W/(m*K)'; ...
                    'Prandtl Number',       sprintf('%.4f', Pr),    '-'};

                obj.previewTable.Data = data;
            catch ME
                obj.previewTable.Data = {'Error', ME.message, ''};
            end
        end

        function onOK(obj)
            obj.onApply();
            obj.confirmed = true;
            delete(obj.fig);
        end

        function onCancel(obj)
            obj.confirmed = false;
            delete(obj.fig);
        end

        function onApply(obj)
            fluidName = obj.fluidDropdown.Value;
            try
                obj.selectedFluid = FluidDatabase.get(fluidName);
                if isprop(obj.network, 'fluid')
                    obj.network.fluid = obj.selectedFluid;
                end
            catch ME
                uialert(obj.fig, sprintf('Could not apply fluid: %s', ME.message), ...
                    'Fluid Error');
            end
        end
    end
end
