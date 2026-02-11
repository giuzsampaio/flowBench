classdef FlowMap < ComponentBase
    % FLOWMAP  Subsystem behaviour map (dP vs flow rate).
    %
    %   Represents a complex subsystem as a single pressure-drop vs
    %   mass-flow-rate curve.  The curve can be specified as tabulated
    %   data (interpolated) or as a Correlation object.
    %
    %   dP = mapCorrelation.evaluate(mdot)
    %
    %   This is useful for representing tested or simulated subsystems
    %   whose internal geometry is too complex to model explicitly.
    %
    %   References:
    %       AMCA Standard 210 - Laboratory Methods of Testing Fans for
    %           Aerodynamic Performance Rating.
    %       ASHRAE Handbook - HVAC Systems and Equipment, Chapter 21.
    %
    %   See also ComponentBase, Correlation.

    % -----------------------------------------------------------------
    %  Properties
    % -----------------------------------------------------------------
    properties
        flowRateData     (1,:) double = [0.0, 0.01, 0.02, 0.05, 0.10]  % Mass flow rates [kg/s]
        pressureDropData (1,:) double = [0.0, 10, 40, 250, 1000]        % Pressure drops [Pa]
        mapCorrelation                                                    % Correlation object
    end

    % -----------------------------------------------------------------
    %  Constructor
    % -----------------------------------------------------------------
    methods
        function obj = FlowMap()
            obj.type     = 'FlowMap';
            obj.category = 'Advanced';
            obj.numPorts = 2;
            obj.portPositions = [0 0; 1 0];

            % Build default correlation from default data
            obj.mapCorrelation = Correlation('xytable', ...
                'xData', obj.flowRateData, ...
                'yData', obj.pressureDropData, ...
                'interpMethod', 'pchip');
        end
    end

    % -----------------------------------------------------------------
    %  Core interface
    % -----------------------------------------------------------------
    methods
        function dP = computePressureDrop(obj, mdot, fluid, P, T)
            % COMPUTEPRESSUREDROP  Pressure drop from subsystem map [Pa].

            if ~isempty(obj.mapCorrelation) && isobject(obj.mapCorrelation)
                dP = obj.mapCorrelation.evaluate(abs(mdot));
            else
                % Fallback: quadratic interpolation of tabulated data
                if ~isempty(obj.flowRateData) && ~isempty(obj.pressureDropData)
                    dP = interp1(obj.flowRateData, obj.pressureDropData, ...
                        abs(mdot), 'pchip', 'extrap');
                else
                    dP = 0;
                end
            end

            % Apply user correlation override if present
            if ~isempty(obj.userCorrelation) && isobject(obj.userCorrelation)
                dP = obj.userCorrelation.evaluate(abs(mdot));
            end

            % Sign convention
            dP = abs(dP) * sign(mdot + eps);
        end

        function Q = computeHeatTransfer(obj, mdot, fluid, Tin)
            % COMPUTEHEATTRANSFER  Heat transfer from subsystem [W].
            %
            %   Flow maps do not model heat transfer unless thermalProps
            %   are explicitly set.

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
    %  Convenience methods
    % -----------------------------------------------------------------
    methods
        function updateMap(obj, flowRates, pressureDrops)
            % UPDATEMAP  Update the flow map data and rebuild correlation.
            %
            %   obj.updateMap(flowRates, pressureDrops)

            obj.flowRateData     = flowRates;
            obj.pressureDropData = pressureDrops;
            obj.mapCorrelation   = Correlation('xytable', ...
                'xData', flowRates, 'yData', pressureDrops, ...
                'interpMethod', 'pchip');
        end
    end

    % -----------------------------------------------------------------
    %  Serialization
    % -----------------------------------------------------------------
    methods
        function s = toStruct(obj)
            s = toStruct@ComponentBase(obj);
            s.flowRateData     = obj.flowRateData;
            s.pressureDropData = obj.pressureDropData;
            if ~isempty(obj.mapCorrelation) && isobject(obj.mapCorrelation)
                s.mapCorrelation = obj.mapCorrelation.toStruct();
            else
                s.mapCorrelation = [];
            end
        end

        function restoreFromStruct(obj, s)
            if isfield(s, 'flowRateData'),     obj.flowRateData     = s.flowRateData;     end
            if isfield(s, 'pressureDropData'), obj.pressureDropData = s.pressureDropData; end
            if isfield(s, 'mapCorrelation') && isstruct(s.mapCorrelation)
                obj.mapCorrelation = Correlation.fromStruct(s.mapCorrelation);
            end
        end

        function desc = describe(obj)
            desc = sprintf('FlowMap: %d data points, mdot range [%.4f, %.4f] kg/s', ...
                numel(obj.flowRateData), min(obj.flowRateData), max(obj.flowRateData));
        end
    end

    methods (Static)
        function obj = fromStruct(s)
            obj = ComponentBase.fromStruct(s);
        end
    end
end
