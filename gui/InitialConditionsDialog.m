classdef InitialConditionsDialog < handle
    % InitialConditionsDialog  Set initial conditions for unsteady solver.
    %
    %   Allows the user to set default initial P and T, or load from a
    %   previous solution.
    %
    %   Example:
    %       dlg = InitialConditionsDialog(myNetwork);

    properties
        fig         % uifigure handle
        network     % FlowNetwork handle
    end

    properties (Access = private)
        useAmbientCheckbox
        pressureField
        pressureUnitDropdown
        temperatureField
        temperatureUnitDropdown
        confirmed (1,1) logical = false
    end

    methods
        function obj = InitialConditionsDialog(network)
            % InitialConditionsDialog  Construct and display the dialog.

            obj.network = network;

            obj.fig = uifigure('Name', 'Initial Conditions', ...
                'Position', [300 250 400 300], ...
                'Resize', 'off', ...
                'CloseRequestFcn', @(~,~) obj.onCancel());

            y = 250;

            % --- Default to Ambient ---
            obj.useAmbientCheckbox = uicheckbox(obj.fig, ...
                'Text', 'Default to Ambient Conditions', ...
                'Value', true, ...
                'Position', [20 y 250 22], ...
                'ValueChangedFcn', @(src,~) obj.onAmbientToggle(src.Value));
            y = y - 45;

            % --- Pressure ---
            uilabel(obj.fig, 'Text', 'Initial Pressure:', ...
                'Position', [20 y 120 22]);
            obj.pressureField = uieditfield(obj.fig, 'numeric', ...
                'Value', 101325, ...
                'Position', [150 y 120 22], ...
                'ValueDisplayFormat', '%.2f', ...
                'Enable', 'off');
            obj.pressureUnitDropdown = uidropdown(obj.fig, ...
                'Items', {'Pa', 'kPa', 'bar', 'atm', 'psi'}, ...
                'Value', 'Pa', ...
                'Position', [280 y 100 22], ...
                'Enable', 'off');
            y = y - 40;

            % --- Temperature ---
            uilabel(obj.fig, 'Text', 'Initial Temperature:', ...
                'Position', [20 y 120 22]);
            obj.temperatureField = uieditfield(obj.fig, 'numeric', ...
                'Value', 293.15, ...
                'Position', [150 y 120 22], ...
                'ValueDisplayFormat', '%.2f', ...
                'Enable', 'off');
            obj.temperatureUnitDropdown = uidropdown(obj.fig, ...
                'Items', {'K', 'C', 'F', 'R'}, ...
                'Value', 'K', ...
                'Position', [280 y 100 22], ...
                'Enable', 'off');
            y = y - 50;

            % --- From Previous Solution ---
            uibutton(obj.fig, 'push', ...
                'Text', 'From Previous Solution', ...
                'Position', [20 y 180 30], ...
                'ButtonPushedFcn', @(~,~) obj.onLoadPrevious());
            y = y - 20;

            uilabel(obj.fig, 'Text', ...
                'Loads the last solved state as initial conditions.', ...
                'Position', [20 y 360 22], ...
                'FontAngle', 'italic', ...
                'FontColor', [0.5 0.5 0.5]);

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
        function onAmbientToggle(obj, useAmbient)
            if useAmbient
                state = 'off';
            else
                state = 'on';
            end
            obj.pressureField.Enable = state;
            obj.pressureUnitDropdown.Enable = state;
            obj.temperatureField.Enable = state;
            obj.temperatureUnitDropdown.Enable = state;
        end

        function onLoadPrevious(obj)
            % Attempt to load from the network's last solution
            try
                if isprop(obj.network, 'nodes') && ~isempty(obj.network.nodes)
                    % Take values from the first node as representative
                    nodes = obj.network.nodes;
                    if iscell(nodes)
                        n1 = nodes{1};
                    else
                        n1 = nodes(1);
                    end
                    obj.pressureField.Value = n1.pressure;
                    obj.temperatureField.Value = n1.temperature;
                    obj.useAmbientCheckbox.Value = false;
                    obj.onAmbientToggle(false);
                    uialert(obj.fig, 'Loaded initial conditions from previous solution.', ...
                        'Load Previous', 'Icon', 'info');
                else
                    uialert(obj.fig, 'No previous solution found.', 'Load Previous');
                end
            catch ME
                uialert(obj.fig, sprintf('Failed to load: %s', ME.message), ...
                    'Load Previous');
            end
        end

        function [P_Pa, T_K] = getValues(obj)
            if obj.useAmbientCheckbox.Value
                if isprop(obj.network, 'ambientP')
                    P_Pa = obj.network.ambientP;
                else
                    P_Pa = 101325;
                end
                if isprop(obj.network, 'ambientT')
                    T_K = obj.network.ambientT;
                else
                    T_K = 293.15;
                end
            else
                P_raw = obj.pressureField.Value;
                pUnit = obj.pressureUnitDropdown.Value;
                pFactors = struct('Pa', 1, 'kPa', 1e3, 'bar', 1e5, ...
                    'atm', 101325, 'psi', 6894.757);
                if isfield(pFactors, pUnit)
                    P_Pa = P_raw * pFactors.(pUnit);
                else
                    P_Pa = P_raw;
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
            end
        end

        function onOK(obj)
            [P_Pa, T_K] = obj.getValues();

            % Apply to all nodes
            if isprop(obj.network, 'nodes') && ~isempty(obj.network.nodes)
                nodes = obj.network.nodes;
                if iscell(nodes)
                    for k = 1:numel(nodes)
                        if ~nodes{k}.isBoundary
                            nodes{k}.pressure = P_Pa;
                            nodes{k}.temperature = T_K;
                        end
                    end
                else
                    for k = 1:numel(nodes)
                        if ~nodes(k).isBoundary
                            nodes(k).pressure = P_Pa;
                            nodes(k).temperature = T_K;
                        end
                    end
                end
            end

            if isprop(obj.network, 'initialP')
                obj.network.initialP = P_Pa;
            end
            if isprop(obj.network, 'initialT')
                obj.network.initialT = T_K;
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
