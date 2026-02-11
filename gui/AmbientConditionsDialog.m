classdef AmbientConditionsDialog < handle
    % AmbientConditionsDialog  Set ambient pressure and temperature.
    %
    %   Supports direct entry or altitude-based ISA standard atmosphere
    %   computation.
    %
    %   Example:
    %       dlg = AmbientConditionsDialog(myNetwork);

    properties
        fig         % uifigure handle
        network     % FlowNetwork handle
    end

    properties (Access = private)
        modeGroup
        directRadio
        altitudeRadio

        directPanel
        pressureField
        pressureUnitDropdown
        temperatureField
        temperatureUnitDropdown

        altitudePanel
        altitudeField
        altitudeUnitDropdown
        computedPLabel
        computedTLabel

        confirmed (1,1) logical = false
    end

    methods
        function obj = AmbientConditionsDialog(network)
            % AmbientConditionsDialog  Construct and display the dialog.

            obj.network = network;

            obj.fig = uifigure('Name', 'Ambient Conditions', ...
                'Position', [250 200 400 350], ...
                'Resize', 'off', ...
                'CloseRequestFcn', @(~,~) obj.onCancel());

            % --- Mode Selection ---
            obj.modeGroup = uibuttongroup(obj.fig, ...
                'Title', 'Input Mode', ...
                'Position', [20 280 360 55], ...
                'SelectionChangedFcn', @(~,evt) obj.onModeChange(evt));

            obj.directRadio = uiradiobutton(obj.modeGroup, ...
                'Text', 'Direct', ...
                'Position', [10 8 100 22], ...
                'Value', true);

            obj.altitudeRadio = uiradiobutton(obj.modeGroup, ...
                'Text', 'Altitude-based', ...
                'Position', [150 8 140 22], ...
                'Value', false);

            % --- Direct Panel ---
            obj.directPanel = uipanel(obj.fig, 'Title', 'Direct Entry', ...
                'Position', [20 155 360 120]);

            uilabel(obj.directPanel, 'Text', 'Pressure:', ...
                'Position', [10 65 80 22]);
            obj.pressureField = uieditfield(obj.directPanel, 'numeric', ...
                'Value', 101325, ...
                'Position', [100 65 120 22], ...
                'ValueDisplayFormat', '%.2f');
            obj.pressureUnitDropdown = uidropdown(obj.directPanel, ...
                'Items', {'Pa', 'kPa', 'bar', 'atm', 'psi', 'mmHg', 'inHg'}, ...
                'Value', 'Pa', ...
                'Position', [230 65 120 22]);

            uilabel(obj.directPanel, 'Text', 'Temperature:', ...
                'Position', [10 30 80 22]);
            obj.temperatureField = uieditfield(obj.directPanel, 'numeric', ...
                'Value', 288.15, ...
                'Position', [100 30 120 22], ...
                'ValueDisplayFormat', '%.2f');
            obj.temperatureUnitDropdown = uidropdown(obj.directPanel, ...
                'Items', {'K', 'C', 'F', 'R'}, ...
                'Value', 'K', ...
                'Position', [230 30 120 22]);

            % --- Altitude Panel ---
            obj.altitudePanel = uipanel(obj.fig, 'Title', 'Altitude-based (ISA)', ...
                'Position', [20 55 360 95], ...
                'Enable', 'off');

            uilabel(obj.altitudePanel, 'Text', 'Altitude:', ...
                'Position', [10 45 70 22]);
            obj.altitudeField = uieditfield(obj.altitudePanel, 'numeric', ...
                'Value', 0, ...
                'Position', [90 45 100 22], ...
                'ValueDisplayFormat', '%.1f', ...
                'ValueChangedFcn', @(~,~) obj.computeISA());
            obj.altitudeUnitDropdown = uidropdown(obj.altitudePanel, ...
                'Items', {'m', 'ft', 'km'}, ...
                'Value', 'm', ...
                'Position', [200 45 80 22], ...
                'ValueChangedFcn', @(~,~) obj.computeISA());

            obj.computedPLabel = uilabel(obj.altitudePanel, ...
                'Text', 'P = 101325.00 Pa', ...
                'Position', [10 15 160 22]);
            obj.computedTLabel = uilabel(obj.altitudePanel, ...
                'Text', 'T = 288.15 K', ...
                'Position', [180 15 160 22]);

            % --- Buttons ---
            uibutton(obj.fig, 'push', ...
                'Text', 'OK', ...
                'Position', [20 15 80 30], ...
                'ButtonPushedFcn', @(~,~) obj.onOK());

            uibutton(obj.fig, 'push', ...
                'Text', 'Cancel', ...
                'Position', [110 15 80 30], ...
                'ButtonPushedFcn', @(~,~) obj.onCancel());
        end
    end

    methods (Access = private)
        function onModeChange(obj, evt)
            if evt.NewValue == obj.directRadio
                obj.directPanel.Enable = 'on';
                obj.altitudePanel.Enable = 'off';
            else
                obj.directPanel.Enable = 'off';
                obj.altitudePanel.Enable = 'on';
                obj.computeISA();
            end
        end

        function computeISA(obj)
            % ISA standard atmosphere: troposphere model
            h_val = obj.altitudeField.Value;
            unitStr = obj.altitudeUnitDropdown.Value;

            % Convert to meters
            switch unitStr
                case 'm'
                    h = h_val;
                case 'ft'
                    h = h_val * 0.3048;
                case 'km'
                    h = h_val * 1000;
                otherwise
                    h = h_val;
            end

            % ISA troposphere (valid 0 - 11000 m)
            h = max(0, min(h, 11000));
            P_isa = 101325 * (1 - 2.25577e-5 * h)^5.25588;
            T_isa = 288.15 - 0.0065 * h;

            obj.computedPLabel.Text = sprintf('P = %.2f Pa', P_isa);
            obj.computedTLabel.Text = sprintf('T = %.2f K', T_isa);
        end

        function [P_Pa, T_K] = getValues(obj)
            if obj.directRadio.Value
                % Direct mode: convert to SI
                P_raw = obj.pressureField.Value;
                pUnit = obj.pressureUnitDropdown.Value;
                if isprop(obj.network, 'unitSystem') && ...
                        ~isempty(obj.network.unitSystem)
                    P_Pa = obj.network.unitSystem.convert(P_raw, 'pressure', pUnit, 'Pa');
                else
                    P_Pa = obj.convertPressureToSI(P_raw, pUnit);
                end

                T_raw = obj.temperatureField.Value;
                tUnit = obj.temperatureUnitDropdown.Value;
                switch tUnit
                    case 'K', T_K = T_raw;
                    case 'C', T_K = T_raw + 273.15;
                    case 'F', T_K = (T_raw - 32) * 5/9 + 273.15;
                    case 'R', T_K = T_raw * 5/9;
                    otherwise, T_K = T_raw;
                end
            else
                % Altitude mode
                h_val = obj.altitudeField.Value;
                unitStr = obj.altitudeUnitDropdown.Value;
                switch unitStr
                    case 'm',  h = h_val;
                    case 'ft', h = h_val * 0.3048;
                    case 'km', h = h_val * 1000;
                    otherwise, h = h_val;
                end
                h = max(0, min(h, 11000));
                P_Pa = 101325 * (1 - 2.25577e-5 * h)^5.25588;
                T_K  = 288.15 - 0.0065 * h;
            end
        end

        function P_Pa = convertPressureToSI(~, val, unit)
            factors = struct('Pa', 1, 'kPa', 1e3, 'bar', 1e5, ...
                'atm', 101325, 'psi', 6894.757, 'mmHg', 133.322, ...
                'inHg', 3386.389);
            if isfield(factors, unit)
                P_Pa = val * factors.(unit);
            else
                P_Pa = val;
            end
        end

        function onOK(obj)
            [P_Pa, T_K] = obj.getValues();
            if isprop(obj.network, 'ambientP')
                obj.network.ambientP = P_Pa;
            end
            if isprop(obj.network, 'ambientT')
                obj.network.ambientT = T_K;
            end
            obj.confirmed = true;
            delete(obj.fig);
        end

        function onCancel(obj)
            obj.confirmed = false;
            delete(obj.fig);
        end
    end
end
