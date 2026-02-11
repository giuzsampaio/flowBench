classdef OutputFormatsDialog < handle
    % OutputFormatsDialog  Display format selection per physical quantity.
    %
    %   Allows users to choose numeric format and decimal places for each
    %   quantity in the output display.
    %
    %   Example:
    %       dlg = OutputFormatsDialog(myNetwork);

    properties
        fig         % uifigure handle
        network     % FlowNetwork handle
    end

    properties (Access = private)
        formatTable     % uitable handle
        quantityNames   % cell array of quantity display names
        quantityKeys    % cell array of quantity identifiers
        formatDropdowns % cell array of dropdown handles
        decimalSpinners % cell array of spinner handles
        confirmed (1,1) logical = false
    end

    methods
        function obj = OutputFormatsDialog(network)
            % OutputFormatsDialog  Construct and display the dialog.

            obj.network = network;

            obj.fig = uifigure('Name', 'Output Formats', ...
                'Position', [200 100 450 500], ...
                'Resize', 'off', ...
                'CloseRequestFcn', @(~,~) obj.onCancel());

            obj.quantityKeys = { ...
                'length', 'area', 'volume', 'mass', 'time', ...
                'velocity', 'pressure', 'temperature', 'density', ...
                'viscosity', 'massFlowRate', 'volumeFlowRate', ...
                'heatRate', 'power', 'specificHeat', ...
                'thermalConductivity', 'force'};
            obj.quantityNames = { ...
                'Length', 'Area', 'Volume', 'Mass', 'Time', ...
                'Velocity', 'Pressure', 'Temperature', 'Density', ...
                'Viscosity', 'Mass Flow Rate', 'Volume Flow Rate', ...
                'Heat Rate', 'Power', 'Specific Heat', ...
                'Thermal Conductivity', 'Force'};

            nQ = numel(obj.quantityNames);

            % Header
            scrollPanel = uipanel(obj.fig, ...
                'Position', [10 50 430 440], ...
                'Title', 'Number Formats');

            uilabel(scrollPanel, 'Text', 'Quantity', ...
                'Position', [10 395 130 22], ...
                'FontWeight', 'bold');
            uilabel(scrollPanel, 'Text', 'Format', ...
                'Position', [150 395 120 22], ...
                'FontWeight', 'bold');
            uilabel(scrollPanel, 'Text', 'Decimals', ...
                'Position', [310 395 80 22], ...
                'FontWeight', 'bold');

            obj.formatDropdowns = cell(nQ, 1);
            obj.decimalSpinners = cell(nQ, 1);

            % Load existing settings if available
            if isprop(network, 'outputFormats') && isstruct(network.outputFormats)
                fmtStruct = network.outputFormats;
            else
                fmtStruct = struct();
            end

            formatItems = {'Standard', 'Scientific', 'Fixed', 'Integer'};

            yPos = 365;
            for k = 1:nQ
                qKey = obj.quantityKeys{k};
                dName = obj.quantityNames{k};

                uilabel(scrollPanel, 'Text', dName, ...
                    'Position', [10 yPos 130 22]);

                % Default format and decimal
                defFmt = 'Standard';
                defDec = 4;
                if isfield(fmtStruct, qKey)
                    qs = fmtStruct.(qKey);
                    if isfield(qs, 'format')
                        defFmt = qs.format;
                    end
                    if isfield(qs, 'decimals')
                        defDec = qs.decimals;
                    end
                end

                obj.formatDropdowns{k} = uidropdown(scrollPanel, ...
                    'Items', formatItems, ...
                    'Value', defFmt, ...
                    'Position', [150 yPos 140 22]);

                obj.decimalSpinners{k} = uispinner(scrollPanel, ...
                    'Value', defDec, ...
                    'Limits', [0 8], ...
                    'Step', 1, ...
                    'Position', [310 yPos 80 22]);

                yPos = yPos - 24;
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
                'Text', 'Reset', ...
                'Position', [200 10 80 30], ...
                'ButtonPushedFcn', @(~,~) obj.onReset());
        end
    end

    methods (Access = private)
        function applyFormats(obj)
            fmtStruct = struct();
            for k = 1:numel(obj.quantityKeys)
                qKey = obj.quantityKeys{k};
                fmtStruct.(qKey).format = obj.formatDropdowns{k}.Value;
                fmtStruct.(qKey).decimals = obj.decimalSpinners{k}.Value;
            end
            if isprop(obj.network, 'outputFormats')
                obj.network.outputFormats = fmtStruct;
            end
        end

        function onOK(obj)
            obj.applyFormats();
            obj.confirmed = true;
            delete(obj.fig);
        end

        function onCancel(obj)
            obj.confirmed = false;
            delete(obj.fig);
        end

        function onReset(obj)
            for k = 1:numel(obj.quantityKeys)
                obj.formatDropdowns{k}.Value = 'Standard';
                obj.decimalSpinners{k}.Value = 4;
            end
        end
    end
end
