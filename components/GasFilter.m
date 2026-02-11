classdef GasFilter < ComponentBase
    % GASFILTER  Ultra-high purity gas filter (Darcy's law).
    %
    %   Models an inline gas filter for ultra-high purity (UHP) gas
    %   systems.  The pressure drop is governed by Darcy's law for flow
    %   through porous media plus an inertial (Forchheimer) correction.
    %
    %   dP = (mu * mdot * thickness) / (rho * permeability * filterArea)
    %      + beta_inertial * rho * V^2 * thickness
    %
    %   The first term is the viscous (Darcy) contribution and the
    %   second is the inertial (Forchheimer) contribution that becomes
    %   significant at higher flow rates.
    %
    %   References:
    %       Forchheimer, P., "Wasserbewegung durch Boden", Zeitschrift
    %           des Vereines Deutscher Ingenieure, 1901.
    %       Ergun, S., "Fluid flow through packed columns", Chem. Eng.
    %           Progress, 1952.
    %       Pall Corporation, "Gas Filter Technical Data Sheets".
    %
    %   See also ComponentBase, Filter, Screen.

    % -----------------------------------------------------------------
    %  Properties
    % -----------------------------------------------------------------
    properties
        filterArea       (1,1) double = 50e-4    % Filter media area [m^2] (50 cm^2)
        mediaPermeability (1,1) double = 1e-12   % Darcy permeability [m^2]
        mediaThickness   (1,1) double = 3e-3     % Filter media thickness [m]
        pipeDiameter     (1,1) double = 0.00635  % Upstream pipe diameter [m] (1/4 inch)
        beta_inertial    (1,1) double = 1e4      % Forchheimer inertial coefficient [1/m]
    end

    properties (Dependent, SetAccess = private)
        pipeArea         % Pipe cross-section area [m^2]
    end

    % -----------------------------------------------------------------
    %  Constructor
    % -----------------------------------------------------------------
    methods
        function obj = GasFilter()
            obj.type     = 'GasFilter';
            obj.category = 'Resistive';
            obj.numPorts = 2;
            obj.portPositions = [0 0; 1 0];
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
            % COMPUTEPRESSUREDROP  Pressure loss through gas filter [Pa].

            rho = fluid.density(P, T);
            mu  = fluid.viscosity(T);
            A_f = obj.filterArea;
            t   = obj.mediaThickness;
            kappa = obj.mediaPermeability;

            % Face velocity through filter media
            V_face = mdot / (rho * A_f);

            % Darcy (viscous) term
            dP_darcy = mu * abs(V_face) * t / kappa;

            % Forchheimer (inertial) term
            dP_inertial = obj.beta_inertial * rho * V_face^2 * t;

            % Pipe-to-filter area change losses
            A_pipe = obj.pipeArea;
            V_pipe = mdot / (rho * A_pipe);

            if A_f > A_pipe
                % Expansion from pipe into filter plenum
                K_expand = (1 - A_pipe / A_f)^2;
                dP_expand = K_expand * 0.5 * rho * V_pipe^2;
            else
                dP_expand = 0;
            end

            % Contraction from filter back into pipe
            if A_pipe < A_f
                K_contract = 0.5 * (1 - A_pipe / A_f);
                dP_contract = K_contract * 0.5 * rho * V_pipe^2;
            else
                dP_contract = 0;
            end

            dP = dP_darcy + dP_inertial + dP_expand + dP_contract;

            % Apply user correlation override if present
            if ~isempty(obj.userCorrelation) && isobject(obj.userCorrelation)
                dP = obj.userCorrelation.evaluate(abs(mdot));
            end

            % Sign convention
            dP = dP * sign(mdot + eps);
        end

        function Q = computeHeatTransfer(obj, mdot, fluid, Tin)
            % COMPUTEHEATTRANSFER  Heat transfer through gas filter [W].
            %
            %   UHP gas filters are typically isothermal; no significant
            %   heat transfer unless thermalProps are set.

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
            s.filterArea       = obj.filterArea;
            s.mediaPermeability = obj.mediaPermeability;
            s.mediaThickness   = obj.mediaThickness;
            s.pipeDiameter     = obj.pipeDiameter;
            s.beta_inertial    = obj.beta_inertial;
        end

        function restoreFromStruct(obj, s)
            if isfield(s, 'filterArea'),       obj.filterArea       = s.filterArea;       end
            if isfield(s, 'mediaPermeability'), obj.mediaPermeability = s.mediaPermeability; end
            if isfield(s, 'mediaThickness'),   obj.mediaThickness   = s.mediaThickness;   end
            if isfield(s, 'pipeDiameter'),     obj.pipeDiameter     = s.pipeDiameter;     end
            if isfield(s, 'beta_inertial'),    obj.beta_inertial    = s.beta_inertial;    end
        end

        function desc = describe(obj)
            desc = sprintf('GasFilter: area=%.1f cm^2, perm=%.2e m^2, t=%.1f mm, pipe D=%.2f mm', ...
                obj.filterArea*1e4, obj.mediaPermeability, ...
                obj.mediaThickness*1000, obj.pipeDiameter*1000);
        end
    end

    methods (Static)
        function obj = fromStruct(s)
            obj = ComponentBase.fromStruct(s);
        end
    end
end
