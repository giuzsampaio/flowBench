function params = apply_tuning(tuningFile)
% APPLY_TUNING  Load and apply tuning parameters to component correlations.
%
%   apply_tuning()
%   apply_tuning(tuningFile)
%
%   Loads tuning parameters from a .mat file and applies them as
%   multipliers or offsets to component correlations.  This function is
%   designed to be called during component construction if a tuning file
%   exists.
%
%   The tuning_parameters.mat file should contain a struct variable
%   'tuningParams' organized as:
%
%     tuningParams.Orifice.Cd_multiplier = 1.05;
%     tuningParams.Bend.K_multiplier     = 0.95;
%     tuningParams.Valve.Cv_offset       = 2.0;
%
%   Components call this function to check for and apply tuning overrides:
%
%     params = apply_tuning();
%     if ~isempty(params) && isfield(params, 'Orifice')
%         if isfield(params.Orifice, 'Cd_multiplier')
%             Cd = Cd * params.Orifice.Cd_multiplier;
%         end
%     end
%
%   Inputs:
%     tuningFile - (optional) char, path to tuning_parameters.mat.
%                  If omitted, looks in the default location:
%                  validation/tuning/tuning_parameters.mat
%
%   Outputs:
%     (none) - applies tuning parameters to a persistent cache that
%              components can query via get_tuning_params().
%
%   Note: This function also returns the tuningParams struct when called
%   with an output argument, for direct inspection.
%
%   See also TuningFramework

    persistent cachedParams
    persistent cacheValid

    % Determine tuning file path
    if nargin < 1 || isempty(tuningFile)
        thisDir = fileparts(mfilename('fullpath'));
        tuningFile = fullfile(thisDir, 'tuning_parameters.mat');
    end

    % Check if we need to reload
    if isempty(cacheValid) || ~cacheValid
        cachedParams = loadTuningFile(tuningFile);
        cacheValid = true;
    end

    % Apply to global application data for components to query
    if ~isempty(cachedParams)
        setappdata(0, 'flowBench_tuningParams', cachedParams);
    end

    % Return params for caller
    params = cachedParams;
end


function params = loadTuningFile(tuningFile)
% Load tuning parameters from the .mat file.

    params = struct();

    if ~isfile(tuningFile)
        return
    end

    try
        data = load(tuningFile, 'tuningParams');
        if isfield(data, 'tuningParams') && isstruct(data.tuningParams)
            params = data.tuningParams;

            % Report what was loaded
            compNames = fieldnames(params);
            nParams = 0;
            for i = 1:numel(compNames)
                compParams = params.(compNames{i});
                if isstruct(compParams)
                    nParams = nParams + numel(fieldnames(compParams));
                end
            end

            fprintf('apply_tuning: Loaded %d tuning parameters for %d component types from:\n', ...
                nParams, numel(compNames));
            fprintf('  %s\n', tuningFile);

            % Print parameter summary
            for i = 1:numel(compNames)
                cn = compNames{i};
                compParams = params.(cn);
                if isstruct(compParams)
                    paramNames = fieldnames(compParams);
                    for j = 1:numel(paramNames)
                        pn = paramNames{j};
                        pv = compParams.(pn);
                        fprintf('  %s.%s = %.6g\n', cn, pn, pv);
                    end
                end
            end
        end
    catch ME
        warning('apply_tuning:LoadError', ...
            'Error loading tuning file: %s\n  %s', tuningFile, ME.message);
    end
end
