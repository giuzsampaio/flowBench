classdef SolverSettings < handle
    % SolverSettings  Configuration parameters for the flowBench solver engine.
    %
    %   SolverSettings is a handle class that stores all tuneable parameters
    %   controlling iteration limits, relaxation factors, time-stepping, and
    %   diagnostic verbosity.  Construct with name-value pairs or accept
    %   defaults.
    %
    %   Example:
    %       s = SolverSettings();
    %       s = SolverSettings('maxIterations', 1000, 'convergenceTol', 1e-8);
    %       ok = s.validate();
    %       st = s.toStruct();
    %       s2 = SolverSettings.fromStruct(st);

    % -----------------------------------------------------------------
    %  Properties
    % -----------------------------------------------------------------
    properties
        % --- Iteration control ---
        maxIterations       (1,1) double  = 500     % Maximum outer iterations
        convergenceTol      (1,1) double  = 1e-6    % Global convergence tolerance
        maxSubIterations    (1,1) double  = 50      % Max inner (sub) iterations per outer step

        % --- Under-relaxation factors ---
        relaxationP         (1,1) double  = 0.3     % Pressure correction relaxation
        relaxationMdot      (1,1) double  = 0.7     % Mass flow rate relaxation
        relaxationT         (1,1) double  = 0.8     % Temperature relaxation

        % --- Time stepping (unsteady) ---
        timeStepSize        (1,1) double  = 0.01    % Initial / fixed time step (s)
        numTimeSteps        (1,1) double  = 100     % Number of time steps
        adaptiveTimeStep    (1,1) logical = true    % Enable adaptive time stepping
        minTimeStep         (1,1) double  = 1e-6    % Minimum allowed time step (s)
        maxTimeStep         (1,1) double  = 1.0     % Maximum allowed time step (s)

        % --- Physics options ---
        massStorageEnabled  (1,1) logical = false   % Include mass storage terms (unsteady)

        % --- Diagnostics ---
        verbosity           (1,1) double  = 1       % 0 = silent, 1 = summary, 2 = detailed
    end

    % -----------------------------------------------------------------
    %  Constructor
    % -----------------------------------------------------------------
    methods
        function obj = SolverSettings(varargin)
            % SolverSettings  Construct with optional name-value pairs.
            %
            %   s = SolverSettings()
            %   s = SolverSettings('maxIterations', 1000, 'convergenceTol', 1e-8)

            if nargin == 0
                return
            end

            p = inputParser;
            p.CaseSensitive = false;
            addParameter(p, 'maxIterations',      obj.maxIterations,      @(x) isnumeric(x) && isscalar(x));
            addParameter(p, 'convergenceTol',      obj.convergenceTol,     @(x) isnumeric(x) && isscalar(x));
            addParameter(p, 'maxSubIterations',    obj.maxSubIterations,   @(x) isnumeric(x) && isscalar(x));
            addParameter(p, 'relaxationP',         obj.relaxationP,        @(x) isnumeric(x) && isscalar(x));
            addParameter(p, 'relaxationMdot',      obj.relaxationMdot,     @(x) isnumeric(x) && isscalar(x));
            addParameter(p, 'relaxationT',         obj.relaxationT,        @(x) isnumeric(x) && isscalar(x));
            addParameter(p, 'timeStepSize',        obj.timeStepSize,       @(x) isnumeric(x) && isscalar(x));
            addParameter(p, 'numTimeSteps',        obj.numTimeSteps,       @(x) isnumeric(x) && isscalar(x));
            addParameter(p, 'adaptiveTimeStep',    obj.adaptiveTimeStep,   @(x) islogical(x) || isnumeric(x));
            addParameter(p, 'minTimeStep',         obj.minTimeStep,        @(x) isnumeric(x) && isscalar(x));
            addParameter(p, 'maxTimeStep',         obj.maxTimeStep,        @(x) isnumeric(x) && isscalar(x));
            addParameter(p, 'massStorageEnabled',  obj.massStorageEnabled, @(x) islogical(x) || isnumeric(x));
            addParameter(p, 'verbosity',           obj.verbosity,          @(x) isnumeric(x) && isscalar(x));
            parse(p, varargin{:});

            obj.maxIterations      = p.Results.maxIterations;
            obj.convergenceTol     = p.Results.convergenceTol;
            obj.maxSubIterations   = p.Results.maxSubIterations;
            obj.relaxationP        = p.Results.relaxationP;
            obj.relaxationMdot     = p.Results.relaxationMdot;
            obj.relaxationT        = p.Results.relaxationT;
            obj.timeStepSize       = p.Results.timeStepSize;
            obj.numTimeSteps       = p.Results.numTimeSteps;
            obj.adaptiveTimeStep   = logical(p.Results.adaptiveTimeStep);
            obj.minTimeStep        = p.Results.minTimeStep;
            obj.maxTimeStep        = p.Results.maxTimeStep;
            obj.massStorageEnabled = logical(p.Results.massStorageEnabled);
            obj.verbosity          = p.Results.verbosity;
        end
    end

    % -----------------------------------------------------------------
    %  Public methods
    % -----------------------------------------------------------------
    methods
        function [isValid, messages] = validate(obj)
            % VALIDATE  Check that all settings are physically reasonable.
            %
            %   [isValid, messages] = settings.validate()
            %
            %   Returns true if all checks pass.  messages is a cell array
            %   of warning / error strings for every violated constraint.

            messages = {};

            % --- Iteration limits ---
            if obj.maxIterations < 1
                messages{end+1} = 'ERROR: maxIterations must be >= 1.'; %#ok<AGROW>
            end
            if obj.maxSubIterations < 1
                messages{end+1} = 'ERROR: maxSubIterations must be >= 1.'; %#ok<AGROW>
            end

            % --- Convergence tolerance ---
            if obj.convergenceTol <= 0
                messages{end+1} = 'ERROR: convergenceTol must be > 0.'; %#ok<AGROW>
            end
            if obj.convergenceTol > 1e-2
                messages{end+1} = 'WARNING: convergenceTol is unusually large (> 1e-2).'; %#ok<AGROW>
            end

            % --- Relaxation factors in (0, 1] ---
            relaxNames = {'relaxationP', 'relaxationMdot', 'relaxationT'};
            for k = 1:numel(relaxNames)
                val = obj.(relaxNames{k});
                if val <= 0 || val > 1
                    messages{end+1} = sprintf('ERROR: %s must be in (0, 1]. Got %.4g.', ...
                        relaxNames{k}, val); %#ok<AGROW>
                end
            end

            % --- Time stepping ---
            if obj.timeStepSize <= 0
                messages{end+1} = 'ERROR: timeStepSize must be > 0.'; %#ok<AGROW>
            end
            if obj.numTimeSteps < 0
                messages{end+1} = 'ERROR: numTimeSteps must be >= 0.'; %#ok<AGROW>
            end
            if obj.minTimeStep <= 0
                messages{end+1} = 'ERROR: minTimeStep must be > 0.'; %#ok<AGROW>
            end
            if obj.maxTimeStep < obj.minTimeStep
                messages{end+1} = 'ERROR: maxTimeStep must be >= minTimeStep.'; %#ok<AGROW>
            end
            if obj.timeStepSize < obj.minTimeStep || obj.timeStepSize > obj.maxTimeStep
                messages{end+1} = 'WARNING: timeStepSize is outside [minTimeStep, maxTimeStep].'; %#ok<AGROW>
            end

            % --- Verbosity ---
            if ~ismember(obj.verbosity, [0 1 2])
                messages{end+1} = 'WARNING: verbosity should be 0, 1, or 2.'; %#ok<AGROW>
            end

            % Determine overall validity: no ERROR messages present
            hasError = false;
            for k = 1:numel(messages)
                if startsWith(messages{k}, 'ERROR')
                    hasError = true;
                    break
                end
            end
            isValid = ~hasError;
        end

        function s = toStruct(obj)
            % TOSTRUCT  Serialize all settings to a plain struct.

            s.maxIterations      = obj.maxIterations;
            s.convergenceTol     = obj.convergenceTol;
            s.maxSubIterations   = obj.maxSubIterations;
            s.relaxationP        = obj.relaxationP;
            s.relaxationMdot     = obj.relaxationMdot;
            s.relaxationT        = obj.relaxationT;
            s.timeStepSize       = obj.timeStepSize;
            s.numTimeSteps       = obj.numTimeSteps;
            s.adaptiveTimeStep   = obj.adaptiveTimeStep;
            s.minTimeStep        = obj.minTimeStep;
            s.maxTimeStep        = obj.maxTimeStep;
            s.massStorageEnabled = obj.massStorageEnabled;
            s.verbosity          = obj.verbosity;
        end
    end

    % -----------------------------------------------------------------
    %  Static reconstruction
    % -----------------------------------------------------------------
    methods (Static)
        function obj = fromStruct(s)
            % FROMSTRUCT  Reconstruct a SolverSettings from a struct.
            %
            %   settings = SolverSettings.fromStruct(s)

            obj = SolverSettings();
            fields = fieldnames(s);
            props  = properties(obj);
            for k = 1:numel(fields)
                fn = fields{k};
                if ismember(fn, props)
                    obj.(fn) = s.(fn);
                end
            end
            % Ensure logical types
            obj.adaptiveTimeStep   = logical(obj.adaptiveTimeStep);
            obj.massStorageEnabled = logical(obj.massStorageEnabled);
        end
    end
end
