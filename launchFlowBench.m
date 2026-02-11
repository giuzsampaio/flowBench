function app = launchFlowBench()
    % launchFlowBench  Entry point for the flowBench application.
    %
    %   app = launchFlowBench()
    %
    %   Adds all flowBench subdirectories to the MATLAB path, displays a
    %   splash banner with version information, and creates the main
    %   FlowBenchApp instance.
    %
    %   Returns the FlowBenchApp handle so the caller can interact with it
    %   programmatically.  Wraps everything in try-catch for clean error
    %   reporting.
    %
    %   Example:
    %       app = launchFlowBench();
    %
    %   See also setupPaths, FlowBenchApp.

    app = [];

    try
        % ----------------------------------------------------------
        %  Step 1: Set up paths
        % ----------------------------------------------------------
        setupPaths();

        % ----------------------------------------------------------
        %  Step 2: Read version from VERSION file
        % ----------------------------------------------------------
        rootDir = fileparts(mfilename('fullpath'));
        versionFile = fullfile(rootDir, 'VERSION');
        if isfile(versionFile)
            versionStr = strtrim(fileread(versionFile));
        else
            versionStr = 'unknown';
        end

        % ----------------------------------------------------------
        %  Step 3: Display splash banner
        % ----------------------------------------------------------
        fprintf('\n');
        fprintf('  ================================================================\n');
        fprintf('       __ _              ____                  _     \n');
        fprintf('      / _| | _____      | __ )  ___ _ __   ___| |__  \n');
        fprintf('     | |_| |/ _ \\ \\ /\\ / /  _ \\ / _ \\ ''_ \\ / __| ''_ \\ \n');
        fprintf('     |  _| | (_) \\ V  V /| |_) |  __/ | | | (__| | | |\n');
        fprintf('     |_| |_|\\___/ \\_/\\_/ |____/ \\___|_| |_|\\___|_| |_|\n');
        fprintf('\n');
        fprintf('       MATLAB Flow Network Simulator\n');
        fprintf('       Version: %s\n', versionStr);
        fprintf('  ================================================================\n');
        fprintf('\n');
        fprintf('  Steady and unsteady flow analysis with full heat transfer.\n');
        fprintf('  Pressure-correction solver with Newton-Raphson linearization.\n');
        fprintf('\n');

        % ----------------------------------------------------------
        %  Step 4: Create and return FlowBenchApp
        % ----------------------------------------------------------
        if exist('FlowBenchApp', 'class') == 8
            app = FlowBenchApp();
            fprintf('  flowBench GUI launched successfully.\n\n');
        else
            fprintf('  FlowBenchApp class not found on path.\n');
            fprintf('  flowBench is ready for scripting use.\n');
            fprintf('  Use FlowNetwork, StandardLink, FlowNode, etc. directly.\n\n');
        end

    catch me
        fprintf('\n');
        fprintf('  !! flowBench failed to start !!\n');
        fprintf('  Error: %s\n', me.message);
        fprintf('  Identifier: %s\n', me.identifier);
        if ~isempty(me.stack)
            fprintf('  Location: %s (line %d)\n', me.stack(1).name, me.stack(1).line);
        end
        fprintf('\n');
        fprintf('  Troubleshooting:\n');
        fprintf('    1. Ensure you are in the flowBench root directory.\n');
        fprintf('    2. Run setupPaths manually and check for errors.\n');
        fprintf('    3. Verify MATLAB R2020b or newer.\n');
        fprintf('\n');
    end
end
