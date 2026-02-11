function setupPaths()
    % setupPaths  Add all flowBench subdirectories to the MATLAB path.
    %
    %   setupPaths()
    %
    %   Determines the flowBench root directory from the location of this
    %   file and adds the following subdirectories to the MATLAB path:
    %
    %       core/
    %       components/
    %       fluids/
    %       solver/
    %       gui/
    %       postprocessing/
    %       validation/
    %       data/
    %
    %   The path is NOT saved (no savepath call), so these additions last
    %   only for the current MATLAB session.
    %
    %   Example:
    %       setupPaths();
    %
    %   See also launchFlowBench.

    % Determine the flowBench root directory from this file's location
    rootDir = fileparts(mfilename('fullpath'));

    if isempty(rootDir)
        error('setupPaths:CannotDetermineRoot', ...
            'Could not determine the flowBench root directory. Run setupPaths from its original location.');
    end

    % Define subdirectories to add
    subdirs = { ...
        'core', ...
        'components', ...
        'fluids', ...
        'solver', ...
        'gui', ...
        'postprocessing', ...
        'validation', ...
        'data' ...
    };

    % Add root directory
    addpath(rootDir);

    % Add each subdirectory
    addedCount = 0;
    for k = 1:numel(subdirs)
        subPath = fullfile(rootDir, subdirs{k});
        if isfolder(subPath)
            addpath(subPath);
            addedCount = addedCount + 1;
        else
            warning('setupPaths:MissingDirectory', ...
                'Directory not found: %s', subPath);
        end
    end

    fprintf('flowBench paths configured: %d directories added (root: %s)\n', ...
        addedCount, rootDir);
end
