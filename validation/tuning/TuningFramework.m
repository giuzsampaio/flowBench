classdef TuningFramework < handle
    % TUNINGFRAMEWORK  Framework for tuning flowBench component correlations.
    %
    %   Provides methods to rank errors, adjust parameters, apply tuning,
    %   compare before/after results, and persist tuning history.
    %
    %   The tuning log is stored in tuning_log.json alongside this class.
    %   Applied tuning parameters are saved to tuning_parameters.mat,
    %   which components can check during construction.
    %
    %   Example:
    %     tf = TuningFramework();
    %     tf.rankErrors(comparisonResults);
    %     tf.adjustParameter('Orifice', 'Cd_multiplier', 1.05, 'reason', 'Match Macroflow case 3');
    %     tf.applyTuning();
    %     tf.saveTuning('v1.1');
    %
    %   See also compare_to_macroflow, apply_tuning

    % -----------------------------------------------------------------
    %  Properties
    % -----------------------------------------------------------------
    properties
        logFile     (1,:) char       % Path to tuning_log.json
        adjustments                  % Struct array of recorded adjustments
        network                      % FlowNetwork (optional, for live tuning)
    end

    properties (Access = private)
        tuningDir_  (1,:) char       % Directory containing this file
    end

    % -----------------------------------------------------------------
    %  Constructor
    % -----------------------------------------------------------------
    methods
        function obj = TuningFramework()
            % TuningFramework  Construct and load existing log if present.

            obj.tuningDir_ = fileparts(mfilename('fullpath'));
            obj.logFile    = fullfile(obj.tuningDir_, 'tuning_log.json');

            % Initialize empty adjustments
            obj.adjustments = struct('componentType', {}, 'paramName', {}, ...
                                    'oldValue', {}, 'newValue', {}, ...
                                    'reason', {}, 'timestamp', {}, ...
                                    'versionTag', {});

            % Load existing log if present
            if isfile(obj.logFile)
                obj.loadFromFile();
            end
        end
    end

    % -----------------------------------------------------------------
    %  Public methods
    % -----------------------------------------------------------------
    methods
        function rankErrors(obj, results) %#ok<INUSL>
            % RANKERRORS  Print table of components sorted by error magnitude.
            %
            %   tf.rankErrors(results)
            %
            %   results is the struct array from compare_to_macroflow.
            %   Identifies which correlations need tuning attention.

            % Collect all comparison entries with errors
            entries = struct('caseName', {}, 'element', {}, ...
                            'property', {}, 'relErrorPct', {});

            for i = 1:numel(results)
                cn = results(i).caseName;

                % Node comparisons
                for j = 1:numel(results(i).nodeComparison)
                    nc = results(i).nodeComparison(j);
                    entry.caseName    = cn;
                    entry.element     = nc.nodeID;
                    entry.property    = nc.property;
                    entry.relErrorPct = nc.relErrorPct;
                    entries(end+1) = entry; %#ok<AGROW>
                end

                % Link comparisons
                for j = 1:numel(results(i).linkComparison)
                    lc = results(i).linkComparison(j);
                    entry.caseName    = cn;
                    entry.element     = lc.linkName;
                    entry.property    = lc.property;
                    entry.relErrorPct = lc.relErrorPct;
                    entries(end+1) = entry; %#ok<AGROW>
                end
            end

            if isempty(entries)
                fprintf('No comparison data available for ranking.\n');
                return
            end

            % Sort by error magnitude (descending)
            [~, sortIdx] = sort([entries.relErrorPct], 'descend');
            entries = entries(sortIdx);

            % Print table
            fprintf('\n');
            fprintf('===========================================================\n');
            fprintf('  Error Ranking (sorted by relative error, descending)\n');
            fprintf('===========================================================\n');
            fprintf('%-20s | %-20s | %-15s | %s\n', ...
                'Case', 'Element', 'Property', 'Rel Error (%)');
            fprintf('%s\n', repmat('-', 1, 80));

            for i = 1:numel(entries)
                e = entries(i);
                if e.relErrorPct > 5.0
                    marker = ' ***';
                elseif e.relErrorPct > 2.0
                    marker = '  * ';
                else
                    marker = '    ';
                end
                fprintf('%-20s | %-20s | %-15s | %8.2f%s\n', ...
                    e.caseName, e.element, e.property, e.relErrorPct, marker);
            end

            fprintf('%s\n', repmat('-', 1, 80));
            fprintf('  *** = >5%% error (tuning recommended)\n');
            fprintf('   *  = >2%% error (review suggested)\n');
            fprintf('===========================================================\n');
        end

        function adjustParameter(obj, componentType, paramName, newValue, varargin)
            % ADJUSTPARAMETER  Record a parameter adjustment.
            %
            %   tf.adjustParameter(componentType, paramName, newValue)
            %   tf.adjustParameter(componentType, paramName, newValue, 'reason', 'text')
            %
            %   Stores the adjustment with:
            %     componentType - char, e.g., 'Orifice', 'Bend', 'Valve'
            %     paramName     - char, e.g., 'Cd_multiplier', 'K_offset'
            %     newValue      - double, the new parameter value
            %     reason        - char (optional), why the adjustment was made
            %
            %   The old value is automatically looked up from existing tuning
            %   parameters or defaults.

            p = inputParser;
            addRequired(p, 'componentType', @ischar);
            addRequired(p, 'paramName', @ischar);
            addRequired(p, 'newValue', @isnumeric);
            addParameter(p, 'reason', '', @ischar);
            parse(p, componentType, paramName, newValue, varargin{:});

            reason = p.Results.reason;

            % Look up old value
            oldValue = obj.getExistingValue(componentType, paramName);

            % Create adjustment record
            adj.componentType = componentType;
            adj.paramName     = paramName;
            adj.oldValue      = oldValue;
            adj.newValue      = newValue;
            adj.reason        = reason;
            adj.timestamp     = datestr(now, 'yyyy-mm-dd HH:MM:SS');
            adj.versionTag    = '';

            if isempty(obj.adjustments)
                obj.adjustments = adj;
            else
                obj.adjustments(end+1) = adj;
            end

            fprintf('Recorded adjustment: %s.%s = %.6g (was %.6g)', ...
                componentType, paramName, newValue, oldValue);
            if ~isempty(reason)
                fprintf(' [%s]', reason);
            end
            fprintf('\n');
        end

        function applyTuning(obj)
            % APPLYTUNING  Apply all recorded adjustments to component defaults.
            %
            %   Creates/updates tuning_parameters.mat that components can
            %   check during construction to override default correlation
            %   parameters.

            tuningFile = fullfile(obj.tuningDir_, 'tuning_parameters.mat');

            % Load existing tuning parameters if present
            if isfile(tuningFile)
                data = load(tuningFile, 'tuningParams');
                if isfield(data, 'tuningParams')
                    tuningParams = data.tuningParams;
                else
                    tuningParams = struct();
                end
            else
                tuningParams = struct();
            end

            % Apply each adjustment
            for i = 1:numel(obj.adjustments)
                adj = obj.adjustments(i);
                compField = matlab.lang.makeValidName(adj.componentType);
                paramField = matlab.lang.makeValidName(adj.paramName);

                if ~isfield(tuningParams, compField)
                    tuningParams.(compField) = struct();
                end
                tuningParams.(compField).(paramField) = adj.newValue;
            end

            % Save
            save(tuningFile, 'tuningParams');
            fprintf('Tuning parameters saved to: %s\n', tuningFile);
            fprintf('Components will use these parameters on next construction.\n');
        end

        function compareResults(obj, oldResults, newResults) %#ok<INUSL>
            % COMPARERESULTS  Print side-by-side before/after comparison.
            %
            %   tf.compareResults(oldResults, newResults)
            %
            %   Both inputs are struct arrays from compare_to_macroflow.

            fprintf('\n');
            fprintf('===========================================================\n');
            fprintf('  Before/After Tuning Comparison\n');
            fprintf('===========================================================\n');

            % Match cases by name
            for i = 1:numel(newResults)
                cn = newResults(i).caseName;
                fprintf('\nCase: %s\n', cn);
                fprintf('%s\n', repmat('-', 1, 60));

                % Find matching old result
                oldIdx = [];
                for j = 1:numel(oldResults)
                    if strcmp(oldResults(j).caseName, cn)
                        oldIdx = j;
                        break
                    end
                end

                if isempty(oldIdx)
                    fprintf('  (No previous results for comparison)\n');
                    fprintf('  New RMS Error: %.4f %%\n', newResults(i).summary.rmsError);
                    continue
                end

                oldS = oldResults(oldIdx).summary;
                newS = newResults(i).summary;

                fprintf('  %-25s | %-15s | %-15s | %s\n', ...
                    'Metric', 'Before', 'After', 'Change');
                fprintf('  %s\n', repmat('-', 1, 75));

                % RMS Error
                deltaRMS = newS.rmsError - oldS.rmsError;
                if deltaRMS < 0
                    changeStr = sprintf('%.4f (improved)', deltaRMS);
                else
                    changeStr = sprintf('+%.4f (degraded)', deltaRMS);
                end
                fprintf('  %-25s | %12.4f %% | %12.4f %% | %s\n', ...
                    'RMS Error', oldS.rmsError, newS.rmsError, changeStr);

                % Max Error
                deltaMax = newS.maxError - oldS.maxError;
                if deltaMax < 0
                    changeStr = sprintf('%.4f (improved)', deltaMax);
                else
                    changeStr = sprintf('+%.4f (degraded)', deltaMax);
                end
                fprintf('  %-25s | %12.4f %% | %12.4f %% | %s\n', ...
                    'Max Error', oldS.maxError, newS.maxError, changeStr);

                % Pass Rate
                deltaPass = newS.passRate - oldS.passRate;
                if deltaPass > 0
                    changeStr = sprintf('+%.1f (improved)', deltaPass);
                elseif deltaPass < 0
                    changeStr = sprintf('%.1f (degraded)', deltaPass);
                else
                    changeStr = 'no change';
                end
                fprintf('  %-25s | %12.1f %% | %12.1f %% | %s\n', ...
                    'Pass Rate', oldS.passRate, newS.passRate, changeStr);
            end

            fprintf('\n===========================================================\n');
        end

        function saveTuning(obj, versionTag)
            % SAVETUNING  Save current adjustments to tuning_log.json.
            %
            %   tf.saveTuning(versionTag)
            %
            %   versionTag - char, e.g., 'v1.0', 'v1.1-orifice-fix'

            if nargin < 2 || isempty(versionTag)
                versionTag = datestr(now, 'yyyy-mm-dd_HHMMSS');
            end

            % Tag all untagged adjustments
            for i = 1:numel(obj.adjustments)
                if isempty(obj.adjustments(i).versionTag)
                    obj.adjustments(i).versionTag = versionTag;
                end
            end

            % Write JSON
            obj.writeToFile(versionTag);
            fprintf('Tuning log saved with version tag: %s\n', versionTag);
        end

        function loadTuning(obj, versionTag)
            % LOADTUNING  Load adjustments from a specific version tag.
            %
            %   tf.loadTuning(versionTag)
            %
            %   Loads only adjustments matching the specified versionTag.
            %   If versionTag is empty or 'all', loads all adjustments.

            if nargin < 2
                versionTag = '';
            end

            obj.loadFromFile();

            if ~isempty(versionTag) && ~strcmpi(versionTag, 'all')
                % Filter to matching version
                mask = false(1, numel(obj.adjustments));
                for i = 1:numel(obj.adjustments)
                    mask(i) = strcmp(obj.adjustments(i).versionTag, versionTag);
                end
                obj.adjustments = obj.adjustments(mask);
                fprintf('Loaded %d adjustments for version: %s\n', ...
                    sum(mask), versionTag);
            else
                fprintf('Loaded %d adjustments (all versions).\n', ...
                    numel(obj.adjustments));
            end
        end

        function history = getHistory(obj)
            % GETHISTORY  Return the full adjustment history.
            %
            %   history = tf.getHistory()
            %
            %   Returns the struct array of all adjustments.

            history = obj.adjustments;

            % Also print to console
            if isempty(history)
                fprintf('No tuning adjustments recorded.\n');
                return
            end

            fprintf('\n');
            fprintf('===========================================================\n');
            fprintf('  Tuning History (%d adjustments)\n', numel(history));
            fprintf('===========================================================\n');
            fprintf('%-4s | %-20s | %-15s | %-12s | %-12s | %-10s | %s\n', ...
                '#', 'Timestamp', 'Component', 'Parameter', 'Old -> New', 'Version', 'Reason');
            fprintf('%s\n', repmat('-', 1, 110));

            for i = 1:numel(history)
                h = history(i);
                valStr = sprintf('%.4g -> %.4g', h.oldValue, h.newValue);
                fprintf('%-4d | %-20s | %-15s | %-12s | %-12s | %-10s | %s\n', ...
                    i, h.timestamp, h.componentType, h.paramName, ...
                    valStr, h.versionTag, h.reason);
            end
            fprintf('===========================================================\n');
        end
    end

    % -----------------------------------------------------------------
    %  Private methods
    % -----------------------------------------------------------------
    methods (Access = private)
        function oldValue = getExistingValue(obj, componentType, paramName)
            % Look up the current value of a parameter.

            oldValue = NaN;

            % Check tuning_parameters.mat first
            tuningFile = fullfile(obj.tuningDir_, 'tuning_parameters.mat');
            if isfile(tuningFile)
                try
                    data = load(tuningFile, 'tuningParams');
                    if isfield(data, 'tuningParams')
                        compField = matlab.lang.makeValidName(componentType);
                        paramField = matlab.lang.makeValidName(paramName);
                        if isfield(data.tuningParams, compField) && ...
                           isfield(data.tuningParams.(compField), paramField)
                            oldValue = data.tuningParams.(compField).(paramField);
                            return
                        end
                    end
                catch
                    % Ignore load errors
                end
            end

            % Check previous adjustments
            for i = numel(obj.adjustments):-1:1
                if strcmp(obj.adjustments(i).componentType, componentType) && ...
                   strcmp(obj.adjustments(i).paramName, paramName)
                    oldValue = obj.adjustments(i).newValue;
                    return
                end
            end

            % Default: use 1.0 as a baseline multiplier or 0 as offset
            if contains(lower(paramName), 'multiplier')
                oldValue = 1.0;
            else
                oldValue = 0.0;
            end
        end

        function writeToFile(obj, versionTag)
            % Write the tuning log to JSON.

            logStruct.version     = versionTag;
            logStruct.lastUpdated = datestr(now, 'yyyy-mm-dd HH:MM:SS');

            adjArray = {};
            for i = 1:numel(obj.adjustments)
                a = obj.adjustments(i);
                adjEntry = struct();
                adjEntry.componentType = a.componentType;
                adjEntry.paramName     = a.paramName;
                adjEntry.oldValue      = a.oldValue;
                adjEntry.newValue      = a.newValue;
                adjEntry.reason        = a.reason;
                adjEntry.timestamp     = a.timestamp;
                adjEntry.versionTag    = a.versionTag;
                adjArray{end+1} = adjEntry; %#ok<AGROW>
            end
            logStruct.adjustments = adjArray;

            % Write JSON
            try
                jsonText = jsonencode(logStruct, 'PrettyPrint', true);
            catch
                % Fallback for older MATLAB without PrettyPrint
                jsonText = jsonencode(logStruct);
            end

            fid = fopen(obj.logFile, 'w');
            if fid == -1
                warning('TuningFramework:WriteError', ...
                    'Cannot write to: %s', obj.logFile);
                return
            end
            fprintf(fid, '%s', jsonText);
            fclose(fid);
        end

        function loadFromFile(obj)
            % Load the tuning log from JSON.

            if ~isfile(obj.logFile)
                return
            end

            try
                jsonText = fileread(obj.logFile);
                logStruct = jsondecode(jsonText);
            catch ME
                warning('TuningFramework:LoadError', ...
                    'Error reading tuning log: %s', ME.message);
                return
            end

            if ~isfield(logStruct, 'adjustments')
                return
            end

            rawAdj = logStruct.adjustments;
            obj.adjustments = struct('componentType', {}, 'paramName', {}, ...
                                    'oldValue', {}, 'newValue', {}, ...
                                    'reason', {}, 'timestamp', {}, ...
                                    'versionTag', {});

            if iscell(rawAdj)
                adjList = rawAdj;
            elseif isstruct(rawAdj) && numel(rawAdj) > 0
                adjList = num2cell(rawAdj);
            else
                return
            end

            for i = 1:numel(adjList)
                a = adjList{i};
                if ~isstruct(a)
                    continue
                end

                entry.componentType = getFieldStr(a, 'componentType', '');
                entry.paramName     = getFieldStr(a, 'paramName', '');
                entry.oldValue      = getFieldNum(a, 'oldValue', NaN);
                entry.newValue      = getFieldNum(a, 'newValue', NaN);
                entry.reason        = getFieldStr(a, 'reason', '');
                entry.timestamp     = getFieldStr(a, 'timestamp', '');
                entry.versionTag    = getFieldStr(a, 'versionTag', '');

                if isempty(obj.adjustments)
                    obj.adjustments = entry;
                else
                    obj.adjustments(end+1) = entry;
                end
            end
        end
    end
end


% ========================================================================
%  Local utility functions
% ========================================================================

function val = getFieldStr(s, fieldName, default)
    if isfield(s, fieldName) && ischar(s.(fieldName))
        val = s.(fieldName);
    else
        val = default;
    end
end

function val = getFieldNum(s, fieldName, default)
    if isfield(s, fieldName) && isnumeric(s.(fieldName))
        val = s.(fieldName);
    else
        val = default;
    end
end
