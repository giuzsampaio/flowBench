classdef SolverDialog < handle
    % SolverDialog  Solver run configuration dialog.
    %
    %   Creates a dialog for configuring and launching the flowBench solver.
    %
    %   Example:
    %       dlg = SolverDialog(myNetwork, mySolverSettings);

    properties
        fig             % uifigure handle
        settings        % SolverSettings handle
        network         % FlowNetwork handle
    end

    properties (Access = private)
        % Steady-state widgets
        maxIterSpinner
        convTolField
        relaxPSlider
        relaxPField
        relaxMdotSlider
        relaxMdotField
        relaxTSlider
        relaxTField

        % Transient widgets
        transientPanel
        timeStepField
        numTimeStepsSpinner
        adaptiveCheckbox
        minTimeStepField
        maxTimeStepField

        % Options widgets
        massStorageCheckbox
        verbosityDropdown

        % Status
        statusLabel
        runButton
    end

    methods
        function obj = SolverDialog(network, settings)
            % SolverDialog  Construct and display the dialog.

            if nargin < 2
                error('SolverDialog:InvalidArgs', ...
                    'Both network and settings are required.');
            end

            obj.network  = network;
            obj.settings = settings;

            obj.fig = uifigure('Name', 'Solver Configuration', ...
                'Position', [200 100 450 500], ...
                'Resize', 'off', ...
                'CloseRequestFcn', @(~,~) obj.onClose());

            yBase = 460;

            % =============================================================
            %  Steady-State Panel
            % =============================================================
            ssPanel = uipanel(obj.fig, 'Title', 'Steady-State', ...
                'Position', [10 290 430 200]);

            y = 150;
            uilabel(ssPanel, 'Text', 'Max Iterations:', ...
                'Position', [10 y 130 22]);
            obj.maxIterSpinner = uispinner(ssPanel, ...
                'Value', settings.maxIterations, ...
                'Limits', [1 100000], ...
                'Step', 10, ...
                'Position', [150 y 100 22]);
            y = y - 35;

            uilabel(ssPanel, 'Text', 'Convergence Tol:', ...
                'Position', [10 y 130 22]);
            obj.convTolField = uieditfield(ssPanel, 'text', ...
                'Value', sprintf('%.2e', settings.convergenceTol), ...
                'Position', [150 y 100 22]);
            y = y - 35;

            % Relaxation P
            uilabel(ssPanel, 'Text', 'Relax. Pressure:', ...
                'Position', [10 y 130 22]);
            obj.relaxPSlider = uislider(ssPanel, ...
                'Value', settings.relaxationP, ...
                'Limits', [0 1], ...
                'Position', [150 y+8 170 3], ...
                'ValueChangedFcn', @(src,~) set(obj.relaxPField, 'Value', src.Value));
            obj.relaxPField = uispinner(ssPanel, ...
                'Value', settings.relaxationP, ...
                'Limits', [0 1], ...
                'Step', 0.05, ...
                'Position', [340 y 70 22], ...
                'ValueDisplayFormat', '%.2f', ...
                'ValueChangedFcn', @(src,~) set(obj.relaxPSlider, 'Value', src.Value));
            y = y - 35;

            % Relaxation Mdot
            uilabel(ssPanel, 'Text', 'Relax. Mass Flow:', ...
                'Position', [10 y 130 22]);
            obj.relaxMdotSlider = uislider(ssPanel, ...
                'Value', settings.relaxationMdot, ...
                'Limits', [0 1], ...
                'Position', [150 y+8 170 3], ...
                'ValueChangedFcn', @(src,~) set(obj.relaxMdotField, 'Value', src.Value));
            obj.relaxMdotField = uispinner(ssPanel, ...
                'Value', settings.relaxationMdot, ...
                'Limits', [0 1], ...
                'Step', 0.05, ...
                'Position', [340 y 70 22], ...
                'ValueDisplayFormat', '%.2f', ...
                'ValueChangedFcn', @(src,~) set(obj.relaxMdotSlider, 'Value', src.Value));

            % =============================================================
            %  Transient Panel (collapsible via checkbox toggle)
            % =============================================================
            obj.transientPanel = uipanel(obj.fig, 'Title', 'Transient (click to expand)', ...
                'Position', [10 140 430 145]);

            y = 100;

            uilabel(obj.transientPanel, 'Text', 'Time Step [s]:', ...
                'Position', [10 y 120 22]);
            obj.timeStepField = uieditfield(obj.transientPanel, 'numeric', ...
                'Value', settings.timeStepSize, ...
                'Position', [140 y 100 22], ...
                'ValueDisplayFormat', '%.4g');
            uilabel(obj.transientPanel, 'Text', 'Num Steps:', ...
                'Position', [250 y 80 22]);
            obj.numTimeStepsSpinner = uispinner(obj.transientPanel, ...
                'Value', settings.numTimeSteps, ...
                'Limits', [1 1e7], ...
                'Step', 10, ...
                'Position', [340 y 70 22]);
            y = y - 35;

            obj.adaptiveCheckbox = uicheckbox(obj.transientPanel, ...
                'Text', 'Adaptive Time Step', ...
                'Value', settings.adaptiveTimeStep, ...
                'Position', [10 y 160 22], ...
                'ValueChangedFcn', @(src,~) obj.onAdaptiveToggle(src.Value));
            y = y - 35;

            uilabel(obj.transientPanel, 'Text', 'Min dt [s]:', ...
                'Position', [10 y 80 22]);
            obj.minTimeStepField = uieditfield(obj.transientPanel, 'numeric', ...
                'Value', settings.minTimeStep, ...
                'Position', [100 y 80 22], ...
                'ValueDisplayFormat', '%.2e', ...
                'Enable', matlab.lang.OnOffSwitchState(settings.adaptiveTimeStep));
            uilabel(obj.transientPanel, 'Text', 'Max dt [s]:', ...
                'Position', [200 y 80 22]);
            obj.maxTimeStepField = uieditfield(obj.transientPanel, 'numeric', ...
                'Value', settings.maxTimeStep, ...
                'Position', [290 y 80 22], ...
                'ValueDisplayFormat', '%.2e', ...
                'Enable', matlab.lang.OnOffSwitchState(settings.adaptiveTimeStep));

            % =============================================================
            %  Options Panel
            % =============================================================
            optPanel = uipanel(obj.fig, 'Title', 'Options', ...
                'Position', [10 75 430 60]);

            obj.massStorageCheckbox = uicheckbox(optPanel, ...
                'Text', 'Mass Storage Enabled', ...
                'Value', settings.massStorageEnabled, ...
                'Position', [10 10 170 22]);

            uilabel(optPanel, 'Text', 'Verbosity:', ...
                'Position', [200 10 70 22]);
            obj.verbosityDropdown = uidropdown(optPanel, ...
                'Items', {'0', '1', '2'}, ...
                'Value', num2str(settings.verbosity), ...
                'Position', [280 10 60 22]);

            % =============================================================
            %  Bottom Buttons + Status
            % =============================================================
            obj.statusLabel = uilabel(obj.fig, ...
                'Text', 'Ready', ...
                'Position', [10 45 430 22], ...
                'FontColor', [0.3 0.3 0.3]);

            obj.runButton = uibutton(obj.fig, 'push', ...
                'Text', 'Run', ...
                'Position', [10 10 80 30], ...
                'ButtonPushedFcn', @(~,~) obj.onRun());

            uibutton(obj.fig, 'push', ...
                'Text', 'Close', ...
                'Position', [100 10 80 30], ...
                'ButtonPushedFcn', @(~,~) obj.onClose());

            uibutton(obj.fig, 'push', ...
                'Text', 'Reset to Defaults', ...
                'Position', [190 10 120 30], ...
                'ButtonPushedFcn', @(~,~) obj.onResetDefaults());
        end
    end

    methods (Access = private)
        function onAdaptiveToggle(obj, val)
            state = matlab.lang.OnOffSwitchState(val);
            obj.minTimeStepField.Enable = state;
            obj.maxTimeStepField.Enable = state;
        end

        function applyToSettings(obj)
            % Write UI values back to the SolverSettings handle.
            obj.settings.maxIterations    = obj.maxIterSpinner.Value;
            tolStr = strtrim(obj.convTolField.Value);
            tolVal = str2double(tolStr);
            if ~isnan(tolVal) && tolVal > 0
                obj.settings.convergenceTol = tolVal;
            end
            obj.settings.relaxationP      = obj.relaxPField.Value;
            obj.settings.relaxationMdot   = obj.relaxMdotField.Value;
            obj.settings.timeStepSize     = obj.timeStepField.Value;
            obj.settings.numTimeSteps     = obj.numTimeStepsSpinner.Value;
            obj.settings.adaptiveTimeStep = logical(obj.adaptiveCheckbox.Value);
            obj.settings.minTimeStep      = obj.minTimeStepField.Value;
            obj.settings.maxTimeStep      = obj.maxTimeStepField.Value;
            obj.settings.massStorageEnabled = logical(obj.massStorageCheckbox.Value);
            obj.settings.verbosity        = str2double(obj.verbosityDropdown.Value);
        end

        function onRun(obj)
            obj.applyToSettings();

            [isValid, messages] = obj.settings.validate();
            if ~isValid
                uialert(obj.fig, strjoin(messages, '\n'), 'Validation Error');
                return
            end

            obj.statusLabel.Text = 'Solving...';
            obj.statusLabel.FontColor = [0.1 0.1 0.8];
            obj.runButton.Enable = 'off';
            drawnow;

            try
                % Attempt to call the solver on the network
                if ismethod(obj.network, 'solve')
                    obj.network.solve(obj.settings);
                elseif isprop(obj.network, 'solver') && ...
                        ~isempty(obj.network.solver) && ...
                        ismethod(obj.network.solver, 'run')
                    obj.network.solver.run(obj.network, obj.settings);
                end
                obj.statusLabel.Text = 'Solver completed successfully.';
                obj.statusLabel.FontColor = [0 0.6 0];
            catch ME
                obj.statusLabel.Text = sprintf('Error: %s', ME.message);
                obj.statusLabel.FontColor = [0.8 0 0];
            end

            obj.runButton.Enable = 'on';
        end

        function onClose(obj)
            delete(obj.fig);
        end

        function onResetDefaults(obj)
            defSettings = SolverSettings();
            obj.maxIterSpinner.Value      = defSettings.maxIterations;
            obj.convTolField.Value        = sprintf('%.2e', defSettings.convergenceTol);
            obj.relaxPSlider.Value        = defSettings.relaxationP;
            obj.relaxPField.Value         = defSettings.relaxationP;
            obj.relaxMdotSlider.Value     = defSettings.relaxationMdot;
            obj.relaxMdotField.Value      = defSettings.relaxationMdot;
            obj.relaxTSlider.Value        = defSettings.relaxationT;
            obj.relaxTField.Value         = defSettings.relaxationT;
            obj.timeStepField.Value       = defSettings.timeStepSize;
            obj.numTimeStepsSpinner.Value = defSettings.numTimeSteps;
            obj.adaptiveCheckbox.Value    = defSettings.adaptiveTimeStep;
            obj.minTimeStepField.Value    = defSettings.minTimeStep;
            obj.maxTimeStepField.Value    = defSettings.maxTimeStep;
            obj.massStorageCheckbox.Value = defSettings.massStorageEnabled;
            obj.verbosityDropdown.Value   = num2str(defSettings.verbosity);
            obj.onAdaptiveToggle(defSettings.adaptiveTimeStep);
        end
    end
end
