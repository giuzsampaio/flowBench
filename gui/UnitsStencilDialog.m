classdef UnitsStencilDialog < handle
    % UnitsStencilDialog  Unit selection for all physical quantities.
    %
    %   Presents a table of all quantities with selectable display units,
    %   populated from the network's UnitSystem.
    %
    %   Example:
    %       dlg = UnitsStencilDialog(myNetwork);

    properties
        fig         % uifigure handle
        network     % FlowNetwork handle
    end

    properties (Access = private)
        unitTable       % uitable handle
        quantityNames   % cell array of quantity identifiers
        displayNames    % cell array of display-friendly names
        dropdowns       % cell array of uidropdown handles (one per row)
        confirmed (1,1) logical = false
    end

    methods
        function obj = UnitsStencilDialog(network)
            % UnitsStencilDialog  Construct and display the dialog.

            obj.network = network;

            obj.fig = uifigure('Name', 'Unit Selection', ...
                'Position', [200 100 500 600], ...
                'Resize', 'off', ...
                'CloseRequestFcn', @(~,~) obj.onCancel());

            % Define the mapping from quantity keys to display names
            obj.quantityNames = { ...
                'length', 'area', 'volume', 'mass', 'time', ...
                'velocity', 'pressure', 'temperature', 'density', ...
                'viscosity', 'massFlowRate', 'volumeFlowRate', ...
                'heatRate', 'power', 'specificHeat', ...
                'thermalConductivity', 'force'};
            obj.displayNames = { ...
                'Length', 'Area', 'Volume', 'Mass', 'Time', ...
                'Velocity', 'Pressure', 'Temperature', 'Density', ...
                'Viscosity', 'Mass Flow Rate', 'Volume Flow Rate', ...
                'Heat Rate', 'Power', 'Specific Heat', ...
                'Thermal Conductivity', 'Force'};

            us = network.unitSystem;
            nQ = numel(obj.quantityNames);

            % Build scrollable grid of labels + dropdowns
            scrollPanel = uipanel(obj.fig, ...
                'Position', [10 50 480 540], ...
                'Title', 'Display Units');

            % Header labels
            uilabel(scrollPanel, 'Text', 'Quantity', ...
                'Position', [10 495 160 22], ...
                'FontWeight', 'bold');
            uilabel(scrollPanel, 'Text', 'Unit', ...
                'Position', [180 495 140 22], ...
                'FontWeight', 'bold');
            uilabel(scrollPanel, 'Text', 'Current', ...
                'Position', [340 495 120 22], ...
                'FontWeight', 'bold');

            obj.dropdowns = cell(nQ, 1);
            yPos = 465;

            for k = 1:nQ
                qKey = obj.quantityNames{k};
                dName = obj.displayNames{k};

                uilabel(scrollPanel, 'Text', dName, ...
                    'Position', [10 yPos 160 22]);

                try
                    availUnits = us.getAvailableUnits(qKey);
                    currentUnit = us.getDisplayUnit(qKey);
                catch
                    availUnits = {'-'};
                    currentUnit = '-';
                end

                if ~iscell(availUnits)
                    availUnits = cellstr(availUnits);
                end

                obj.dropdowns{k} = uidropdown(scrollPanel, ...
                    'Items', availUnits, ...
                    'Value', currentUnit, ...
                    'Position', [180 yPos 150 22]);

                uilabel(scrollPanel, 'Text', currentUnit, ...
                    'Position', [340 yPos 120 22], ...
                    'FontAngle', 'italic', ...
                    'FontColor', [0.4 0.4 0.4]);

                yPos = yPos - 28;
            end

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
                'Text', 'Reset to SI', ...
                'Position', [200 10 100 30], ...
                'ButtonPushedFcn', @(~,~) obj.onResetSI());

            uibutton(obj.fig, 'push', ...
                'Text', 'Reset to Imperial', ...
                'Position', [310 10 120 30], ...
                'ButtonPushedFcn', @(~,~) obj.onResetImperial());
        end
    end

    methods (Access = private)
        function applySelections(obj)
            us = obj.network.unitSystem;
            for k = 1:numel(obj.quantityNames)
                qKey = obj.quantityNames{k};
                newUnit = obj.dropdowns{k}.Value;
                try
                    us.setDisplayUnit(qKey, newUnit);
                catch
                    % Skip invalid selections
                end
            end
        end

        function onOK(obj)
            obj.applySelections();
            obj.confirmed = true;
            delete(obj.fig);
        end

        function onCancel(obj)
            obj.confirmed = false;
            delete(obj.fig);
        end

        function onResetSI(obj)
            siMap = struct( ...
                'length', 'm', 'area', 'm2', 'volume', 'm3', ...
                'mass', 'kg', 'time', 's', 'velocity', 'm_s', ...
                'pressure', 'Pa', 'temperature', 'K', 'density', 'kg_m3', ...
                'viscosity', 'Pa_s', 'massFlowRate', 'kg_s', ...
                'volumeFlowRate', 'm3_s', 'heatRate', 'W', 'power', 'W', ...
                'specificHeat', 'J_kgK', 'thermalConductivity', 'W_mK', ...
                'force', 'N');

            for k = 1:numel(obj.quantityNames)
                qKey = obj.quantityNames{k};
                if isfield(siMap, qKey)
                    siUnit = siMap.(qKey);
                    items = obj.dropdowns{k}.Items;
                    if ismember(siUnit, items)
                        obj.dropdowns{k}.Value = siUnit;
                    end
                end
            end
        end

        function onResetImperial(obj)
            impMap = struct( ...
                'length', 'ft', 'area', 'ft2', 'volume', 'ft3', ...
                'mass', 'lb', 'time', 's', 'velocity', 'ft_s', ...
                'pressure', 'psi', 'temperature', 'F', 'density', 'lb_ft3', ...
                'viscosity', 'cP', 'massFlowRate', 'lb_s', ...
                'volumeFlowRate', 'CFM', 'heatRate', 'BTU_h', 'power', 'hp', ...
                'specificHeat', 'BTU_lbF', 'thermalConductivity', 'BTU_h_ft_F', ...
                'force', 'lbf');

            for k = 1:numel(obj.quantityNames)
                qKey = obj.quantityNames{k};
                if isfield(impMap, qKey)
                    impUnit = impMap.(qKey);
                    items = obj.dropdowns{k}.Items;
                    if ismember(impUnit, items)
                        obj.dropdowns{k}.Value = impUnit;
                    end
                end
            end
        end
    end
end
