classdef Filter < ComponentBase
    % FILTER  Particulate filter element.
    %
    %   Models the pressure drop through a particulate filter using a
    %   quadratic flow resistance with dust-loading correction.
    %
    %   dP = cleanDP_coeff * (mdot/filterArea)^2 / (2*rho) * (1 + loadingMultiplier)
    %
    %   The loadingMultiplier increases with dust loading as described by
    %   the dustLoadingCurve correlation (if provided), or a default
    %   exponential model.
    %
    %   References:
    %       ASHRAE Handbook - HVAC Systems and Equipment, Chapter 29.
    %       Holdich, R.G., "Fundamentals of Particle Technology", 2002.
    %
    %   See also ComponentBase, GasFilter, Screen.

    % -----------------------------------------------------------------
    %  Properties
    % -----------------------------------------------------------------
    properties
        cleanDP_coeff   (1,1) double = 1e6       % Clean dP coefficient [Pa*m^4*s^2/kg^2]
        dustLoadingCurve                          % Correlation object or []
        currentLoading  (1,1) double = 0.0        % Dust loading fraction (0-1)
        pipeDiameter    (1,1) double = 0.05       % Upstream pipe diameter [m]
        filterArea      (1,1) double = 0.1        % Filter face area [m^2]
    end

    properties (Dependent, SetAccess = private)
        pipeArea        % Pipe cross-section area [m^2]
    end

    % -----------------------------------------------------------------
    %  Constructor
    % -----------------------------------------------------------------
    methods
        function obj = Filter()
            obj.type     = 'Filter';
            obj.category = 'Resistive';
            obj.numPorts = 2;
            obj.portPositions = [0 0; 1 0];
            obj.dustLoadingCurve = [];
        end
    end

    % -----------------------------------------------------------------
    %  Dependent get methods
    % -----------------------------------------------------------------
    methods
        function A = get.pipeArea(obj)
            A = pi / 4 * obj.pipeDiameter^2;
        end
    end

    % -----------------------------------------------------------------
    %  Core interface
    % -----------------------------------------------------------------
    methods
        function dP = computePressureDrop(obj, mdot, fluid, P, T)
            % COMPUTEPRESSUREDROP  Pressure loss through particulate filter [Pa].

            rho = fluid.density(P, T);
            A_filt = obj.filterArea;

            % Mass flux through filter
            G = mdot / A_filt;  % kg/(m^2*s)

            % Clean filter pressure drop
            dP_clean = obj.cleanDP_coeff * G^2 / (2 * rho);

            % Dust loading multiplier
            loading = max(0, min(obj.currentLoading, 1));
            if ~isempty(obj.dustLoadingCurve) && isobject(obj.dustLoadingCurve)
                loadingMult = obj.dustLoadingCurve.evaluate(loading);
            else
                % Default exponential model: multiplier goes from 0 at
                % loading=0 to ~3 at loading=1
                % loadingMultiplier = 3 * loading^1.5
                loadingMult = 3 * loading^1.5;
            end

            dP = dP_clean * (1 + loadingMult);

            % Pipe expansion/contraction losses (entrance to filter face)
            A_pipe = obj.pipeArea;
            V_pipe = mdot / (rho * A_pipe);
            if A_filt > A_pipe
                % Expansion into filter plenum
                K_expand = (1 - A_pipe / A_filt)^2;
                dP = dP + K_expand * 0.5 * rho * V_pipe^2;
            elseif A_filt < A_pipe
                % Contraction into filter
                K_contract = 0.5 * (1 - A_filt / A_pipe);
                V_filt = mdot / (rho * A_filt);
                dP = dP + K_contract * 0.5 * rho * V_filt^2;
            end

            % Apply user correlation override if present
            if ~isempty(obj.userCorrelation) && isobject(obj.userCorrelation)
                dP = obj.userCorrelation.evaluate(abs(mdot));
            end

            % Sign convention
            dP = dP * sign(mdot + eps);
        end

        function Q = computeHeatTransfer(obj, mdot, fluid, Tin)
            % COMPUTEHEATTRANSFER  Heat transfer through filter [W].
            %
            %   Filters generally do not contribute significant heat transfer
            %   unless thermalProps are explicitly set.

            tp = obj.thermalProps;
            hasSA  = ~isnan(tp.surfaceArea);
            hasHTC = ~isnan(tp.heatTransferCoeff);
            hasTw  = ~isnan(tp.wallTemp);

            if hasSA && hasHTC && hasTw
                Q = tp.heatTransferCoeff * tp.surfaceArea * (tp.wallTemp - Tin);
            else
                Q = 0;
            end
        end

        function [a, b] = getLinearizedCoefficients(obj, mdot, fluid, P, T)
            % GETLINEARIZEDCOEFFICIENTS  Finite-difference linearisation.

            dP1   = obj.computePressureDrop(mdot, fluid, P, T);
            delta = max(1e-8, abs(mdot) * 1e-4);
            dP2   = obj.computePressureDrop(mdot + delta, fluid, P, T);
            a     = (dP2 - dP1) / delta;
            b     = dP1 - a * mdot;
        end
    end

    % -----------------------------------------------------------------
    %  Serialization
    % -----------------------------------------------------------------
    methods
        function s = toStruct(obj)
            s = toStruct@ComponentBase(obj);
            s.cleanDP_coeff  = obj.cleanDP_coeff;
            s.currentLoading = obj.currentLoading;
            s.pipeDiameter   = obj.pipeDiameter;
            s.filterArea     = obj.filterArea;
            if ~isempty(obj.dustLoadingCurve) && isobject(obj.dustLoadingCurve)
                s.dustLoadingCurve = obj.dustLoadingCurve.toStruct();
            else
                s.dustLoadingCurve = [];
            end
        end

        function restoreFromStruct(obj, s)
            if isfield(s, 'cleanDP_coeff'),  obj.cleanDP_coeff  = s.cleanDP_coeff;  end
            if isfield(s, 'currentLoading'), obj.currentLoading = s.currentLoading; end
            if isfield(s, 'pipeDiameter'),   obj.pipeDiameter   = s.pipeDiameter;   end
            if isfield(s, 'filterArea'),     obj.filterArea     = s.filterArea;     end
            if isfield(s, 'dustLoadingCurve') && isstruct(s.dustLoadingCurve)
                obj.dustLoadingCurve = Correlation.fromStruct(s.dustLoadingCurve);
            end
        end

        function desc = describe(obj)
            desc = sprintf('Filter: area=%.4f m^2, loading=%.0f%%, pipe D=%.1f mm', ...
                obj.filterArea, obj.currentLoading*100, obj.pipeDiameter*1000);
        end
    end

    methods (Static)
        function obj = fromStruct(s)
            obj = ComponentBase.fromStruct(s);
        end
    end
end
