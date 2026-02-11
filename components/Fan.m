classdef Fan < ComponentBase
    % FAN  Axial or centrifugal fan component.
    %
    %   Models a fan that provides a pressure RISE to the flow. The fan
    %   curve relates volumetric flow rate to static pressure rise, with
    %   corrections for density and speed using fan affinity laws.
    %
    %   Fan affinity laws:
    %     Q2/Q1     = N2/N1
    %     dP2/dP1   = (N2/N1)^2
    %     Power2/P1 = (N2/N1)^3
    %
    %   Default fan curve (parabolic):
    %     dP = maxStaticPressure * (1 - (Q/maxFlowRate)^2)
    %
    %   computePressureDrop returns NEGATIVE dP (pressure rise).
    %
    %   Port convention:
    %     Port 1 — inlet  [0, 0]
    %     Port 2 — outlet [1, 0]
    %
    %   Example:
    %       f = Fan();
    %       f.maxFlowRate      = 1.0;
    %       f.maxStaticPressure = 500;
    %       f.ratedSpeed       = 3000;
    %       f.currentSpeed     = 2500;
    %       dP = f.computePressureDrop(0.5, fluid, 101325, 300);
    %       % dP < 0 indicates pressure rise
    %
    %   References:
    %       ASHRAE Fundamentals, Fan Laws.
    %       ISO 5801: Industrial fans — Performance testing.
    %
    %   See also ComponentBase, Pump, VacuumPump.

    % -----------------------------------------------------------------
    %  Properties
    % -----------------------------------------------------------------
    properties
        fanType          (1,:) char   = 'centrifugal'  % 'axial','centrifugal','library'
        maxFlowRate      (1,1) double = 1.0      % Maximum volumetric flow rate [m^3/s]
        maxStaticPressure(1,1) double = 500       % Maximum static pressure rise [Pa]
        ratedSpeed       (1,1) double = 3000      % Rated rotational speed [RPM]
        currentSpeed     (1,1) double = 3000      % Current rotational speed [RPM]
        densityCorrection(1,1) logical = true      % Apply density correction
        fanCurve                                   % Correlation object (dP vs Q)
        powerCurve                                 % Correlation object (Power vs Q, optional)
        diameter         (1,1) double = 0.3       % Fan diameter [m]
        referenceDensity (1,1) double = 1.2       % Reference air density [kg/m^3]
    end

    properties (Dependent, SetAccess = private)
        area            % Flow cross-section area [m^2]
        speedRatio      % currentSpeed / ratedSpeed
    end

    % -----------------------------------------------------------------
    %  Constructor
    % -----------------------------------------------------------------
    methods
        function obj = Fan()
            obj.type          = 'Fan';
            obj.category      = 'FlowDriving';
            obj.numPorts      = 2;
            obj.portPositions = [0 0; 1 0];
            obj.fanCurve      = [];   % Use default parabolic curve
            obj.powerCurve    = [];
        end
    end

    % -----------------------------------------------------------------
    %  Dependent get methods
    % -----------------------------------------------------------------
    methods
        function A = get.area(obj)
            A = pi / 4 * obj.diameter^2;
        end
        function r = get.speedRatio(obj)
            r = obj.currentSpeed / max(obj.ratedSpeed, eps);
        end
    end

    % -----------------------------------------------------------------
    %  Core interface
    % -----------------------------------------------------------------
    methods
        function dP = computePressureDrop(obj, mdot, fluid, P, T)
            % COMPUTEPRESSUREDROP  Pressure rise from the fan [Pa].
            %
            %   Returns NEGATIVE dP (pressure rise in flow direction).
            %
            %   Steps:
            %     1. Convert mass flow to volumetric flow at fan inlet
            %     2. Apply speed affinity law to scale Q to rated speed
            %     3. Evaluate fan curve at scaled Q
            %     4. Apply speed affinity law to scale dP back
            %     5. Apply density correction if enabled
            %     6. Return negative value (pressure rise)

            rho = fluid.density(P, T);

            % Volumetric flow rate at actual conditions
            Q_actual = abs(mdot) / rho;

            % Speed ratio (affinity laws)
            N_ratio = obj.speedRatio;

            % Scale Q to rated-speed equivalent:  Q_rated = Q_actual / N_ratio
            if N_ratio > 0
                Q_rated = Q_actual / N_ratio;
            else
                % Fan is off
                dP = 0;
                return
            end

            % Evaluate fan curve at rated conditions
            if ~isempty(obj.fanCurve) && isobject(obj.fanCurve)
                dP_rated = obj.fanCurve.evaluate(Q_rated);
            else
                % Default parabolic fan curve:
                %   dP = P_max * (1 - (Q/Q_max)^2)
                Q_ratio = Q_rated / max(obj.maxFlowRate, eps);
                dP_rated = obj.maxStaticPressure * (1 - Q_ratio^2);
            end

            % Clamp: fan cannot generate negative pressure rise
            % (beyond free-delivery point, it acts as a resistance)
            dP_rated = max(0, dP_rated);

            % Scale pressure back by speed affinity law: dP ~ N^2
            dP_fan = dP_rated * N_ratio^2;

            % Density correction
            if obj.densityCorrection
                rho_ratio = rho / obj.referenceDensity;
                dP_fan = dP_fan * rho_ratio;
            end

            % Sign convention: negative dP = pressure rise in flow direction
            dP = -dP_fan;

            % If flow is reversed, the fan acts as a resistance instead
            if mdot < 0
                K_reverse = 2.0;  % Typical reverse-flow K for a fan
                V = abs(mdot) / (rho * obj.area);
                dP = K_reverse * 0.5 * rho * V^2;
            end
        end

        function Q = computeHeatTransfer(obj, mdot, fluid, Tin)
            % COMPUTEHEATTRANSFER  Heat transfer from fan motor [W].
            %
            %   Fans add heat to the airstream from motor inefficiency.
            %   If powerCurve is available, Q = Power * (1 - eta_motor).
            %   Otherwise, assume minimal heat addition.

            rho = fluid.density(101325, Tin);  % Approximate density
            Q_vol = abs(mdot) / rho;

            if ~isempty(obj.powerCurve) && isobject(obj.powerCurve)
                % Power from curve
                N_ratio = obj.speedRatio;
                Q_rated = Q_vol / max(N_ratio, eps);
                P_shaft = obj.powerCurve.evaluate(Q_rated) * N_ratio^3;

                % Approximate motor efficiency
                eta_motor = 0.85;
                Q = P_shaft * (1 - eta_motor);
            else
                % Default: use base class thermal model
                Q = obj.computeHeatTransferBase(mdot, fluid, Tin);
            end
        end

        function [a, b] = getLinearizedCoefficients(obj, mdot, fluid, P, T)
            % GETLINEARIZEDCOEFFICIENTS  Finite-difference linearisation.
            %   dP ~ a * mdot + b

            delta = max(1e-8, abs(mdot) * 1e-4);
            dP1 = obj.computePressureDrop(mdot, fluid, P, T);
            dP2 = obj.computePressureDrop(mdot + delta, fluid, P, T);
            a = (dP2 - dP1) / delta;
            b = dP1 - a * mdot;
        end

        function P_shaft = computeShaftPower(obj, mdot, fluid, P, T)
            % COMPUTESHAFTPOWER  Shaft power consumed by the fan [W].
            %
            %   P_shaft = Q * dP / eta_total

            rho = fluid.density(P, T);
            Q_vol = abs(mdot) / rho;
            N_ratio = obj.speedRatio;

            if ~isempty(obj.powerCurve) && isobject(obj.powerCurve)
                Q_rated = Q_vol / max(N_ratio, eps);
                P_shaft = obj.powerCurve.evaluate(Q_rated) * N_ratio^3;
                if obj.densityCorrection
                    P_shaft = P_shaft * (rho / obj.referenceDensity);
                end
            else
                % Estimate from pressure rise and typical efficiency
                dP_rise = abs(obj.computePressureDrop(mdot, fluid, P, T));
                eta = 0.65;  % Typical total efficiency for centrifugal fan
                if strcmp(obj.fanType, 'axial')
                    eta = 0.70;
                end
                P_shaft = Q_vol * dP_rise / max(eta, 0.1);
            end
        end
    end

    % -----------------------------------------------------------------
    %  Serialization
    % -----------------------------------------------------------------
    methods
        function s = toStruct(obj)
            s = toStruct@ComponentBase(obj);
            s.fanType           = obj.fanType;
            s.maxFlowRate       = obj.maxFlowRate;
            s.maxStaticPressure = obj.maxStaticPressure;
            s.ratedSpeed        = obj.ratedSpeed;
            s.currentSpeed      = obj.currentSpeed;
            s.densityCorrection = obj.densityCorrection;
            s.diameter          = obj.diameter;
            s.referenceDensity  = obj.referenceDensity;

            if ~isempty(obj.fanCurve) && isobject(obj.fanCurve)
                s.fanCurve = obj.fanCurve.toStruct();
            else
                s.fanCurve = [];
            end
            if ~isempty(obj.powerCurve) && isobject(obj.powerCurve)
                s.powerCurve = obj.powerCurve.toStruct();
            else
                s.powerCurve = [];
            end
        end

        function restoreFromStruct(obj, s)
            if isfield(s, 'fanType'),           obj.fanType           = s.fanType;           end
            if isfield(s, 'maxFlowRate'),       obj.maxFlowRate       = s.maxFlowRate;       end
            if isfield(s, 'maxStaticPressure'), obj.maxStaticPressure = s.maxStaticPressure; end
            if isfield(s, 'ratedSpeed'),        obj.ratedSpeed        = s.ratedSpeed;        end
            if isfield(s, 'currentSpeed'),      obj.currentSpeed      = s.currentSpeed;      end
            if isfield(s, 'densityCorrection'), obj.densityCorrection = s.densityCorrection; end
            if isfield(s, 'diameter'),          obj.diameter          = s.diameter;          end
            if isfield(s, 'referenceDensity'),  obj.referenceDensity  = s.referenceDensity;  end

            if isfield(s, 'fanCurve') && isstruct(s.fanCurve)
                obj.fanCurve = Correlation.fromStruct(s.fanCurve);
            end
            if isfield(s, 'powerCurve') && isstruct(s.powerCurve)
                obj.powerCurve = Correlation.fromStruct(s.powerCurve);
            end
        end

        function desc = describe(obj)
            desc = sprintf('Fan: %s, D=%.0f mm, Pmax=%.0f Pa, Qmax=%.3f m3/s, N=%.0f RPM', ...
                obj.fanType, obj.diameter * 1000, obj.maxStaticPressure, ...
                obj.maxFlowRate, obj.currentSpeed);
        end
    end

    % -----------------------------------------------------------------
    %  Static factory
    % -----------------------------------------------------------------
    methods (Static)
        function obj = fromStruct(s)
            obj = ComponentBase.fromStruct(s);
        end
    end
end
