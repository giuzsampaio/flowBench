classdef Pump < ComponentBase
    % PUMP  Liquid pump component.
    %
    %   Models a liquid pump that provides a pressure RISE to the flow.
    %   The pump curve relates volumetric flow rate to head (meters),
    %   with corrections for speed using pump affinity laws.
    %
    %   Pump affinity laws:
    %     Q2/Q1     = N2/N1
    %     H2/H1     = (N2/N1)^2
    %     Power2/P1 = (N2/N1)^3
    %
    %   Default pump curve (parabolic):
    %     Head = maxHead * (1 - (Q/maxFlowRate)^2)
    %
    %   computePressureDrop returns NEGATIVE dP (pressure rise):
    %     dP = -rho * g * Head * (N/N_rated)^2
    %
    %   Port convention:
    %     Port 1 — suction (inlet)   [0, 0]
    %     Port 2 — discharge (outlet) [1, 0]
    %
    %   Example:
    %       p = Pump();
    %       p.maxFlowRate  = 0.01;
    %       p.maxHead      = 30;
    %       p.ratedSpeed   = 1750;
    %       p.currentSpeed = 1500;
    %       dP = p.computePressureDrop(5.0, fluid, 200000, 300);
    %       % dP < 0 indicates pressure rise
    %
    %   References:
    %       Karassik, I.J. et al., "Pump Handbook", 4th ed.
    %       Hydraulic Institute Standards.
    %
    %   See also ComponentBase, Fan, VacuumPump.

    % -----------------------------------------------------------------
    %  Properties
    % -----------------------------------------------------------------
    properties
        pumpType      (1,:) char   = 'centrifugal' % 'centrifugal','positive_displacement','library'
        maxFlowRate   (1,1) double = 0.01    % Maximum volumetric flow rate [m^3/s]
        maxHead       (1,1) double = 30      % Maximum pump head [m]
        ratedSpeed    (1,1) double = 1750    % Rated rotational speed [RPM]
        currentSpeed  (1,1) double = 1750    % Current rotational speed [RPM]
        pumpCurve                            % Correlation object (Head vs Q in meters)
        efficiency                           % Correlation object or double (pump efficiency)
        NPSH_required (1,1) double = 3.0     % Net positive suction head required [m]
        diameter      (1,1) double = 0.05    % Suction/discharge diameter [m]
    end

    properties (Constant, Hidden)
        g = 9.80665    % Gravitational acceleration [m/s^2]
    end

    properties (Dependent, SetAccess = private)
        area            % Flow cross-section area [m^2]
        speedRatio      % currentSpeed / ratedSpeed
    end

    % -----------------------------------------------------------------
    %  Constructor
    % -----------------------------------------------------------------
    methods
        function obj = Pump()
            obj.type          = 'Pump';
            obj.category      = 'FlowDriving';
            obj.numPorts      = 2;
            obj.portPositions = [0 0; 1 0];
            obj.pumpCurve     = [];   % Use default parabolic curve
            obj.efficiency    = 0.70; % Default pump efficiency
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
            % COMPUTEPRESSUREDROP  Pressure rise from the pump [Pa].
            %
            %   Returns NEGATIVE dP (pressure rise in flow direction).
            %
            %   Steps:
            %     1. Convert mass flow to volumetric flow
            %     2. Apply speed affinity law to scale Q to rated speed
            %     3. Evaluate pump curve to get head (m) at rated speed
            %     4. Apply speed affinity law to scale head back
            %     5. Convert head to pressure: dP = rho * g * H
            %     6. Return negative value (pressure rise)

            rho = fluid.density(P, T);

            % Volumetric flow rate
            Q_actual = abs(mdot) / rho;

            % Speed ratio (affinity laws)
            N_ratio = obj.speedRatio;

            % Scale Q to rated-speed equivalent
            if N_ratio > 0
                Q_rated = Q_actual / N_ratio;
            else
                % Pump is off
                dP = 0;
                return
            end

            % Evaluate pump curve at rated conditions
            if ~isempty(obj.pumpCurve) && isobject(obj.pumpCurve)
                Head_rated = obj.pumpCurve.evaluate(Q_rated);
            else
                % Default parabolic pump curve:
                %   Head = H_max * (1 - (Q/Q_max)^2)
                Q_ratio = Q_rated / max(obj.maxFlowRate, eps);
                Head_rated = obj.maxHead * (1 - Q_ratio^2);
            end

            % For positive displacement pumps, head is roughly constant
            if strcmp(obj.pumpType, 'positive_displacement')
                % PD pump: nearly constant head up to relief pressure
                if Q_rated <= obj.maxFlowRate
                    Head_rated = obj.maxHead;
                else
                    % Beyond capacity — slip/relief
                    Head_rated = obj.maxHead * (1 - 0.5 * (Q_rated / obj.maxFlowRate - 1));
                    Head_rated = max(0, Head_rated);
                end
            end

            % Clamp: pump cannot generate negative head (beyond runout)
            Head_rated = max(0, Head_rated);

            % Scale head back by speed affinity law: H ~ N^2
            Head_actual = Head_rated * N_ratio^2;

            % Convert head to pressure rise
            dP_pump = rho * obj.g * Head_actual;

            % Sign convention: negative dP = pressure rise
            dP = -dP_pump;

            % Reverse flow: pump acts as a check valve / resistance
            if mdot < 0
                K_reverse = 5.0;  % High resistance for reverse flow
                V = abs(mdot) / (rho * obj.area);
                dP = K_reverse * 0.5 * rho * V^2;
            end
        end

        function Q = computeHeatTransfer(obj, mdot, fluid, Tin)
            % COMPUTEHEATTRANSFER  Heat transfer from pump inefficiency [W].
            %
            %   The pump adds heat to the fluid due to hydraulic losses.
            %   Q_heat = P_shaft * (1 - eta_pump)

            rho = fluid.density(101325, Tin);  % Approximate
            Q_vol = abs(mdot) / rho;

            % Get pump efficiency
            eta = obj.getEfficiency(Q_vol);

            % Shaft power estimate
            dP_rise = abs(obj.computePressureDrop(mdot, fluid, 101325, Tin));
            if eta > 0.01
                P_shaft = Q_vol * dP_rise / eta;
                Q = P_shaft * (1 - eta);
            else
                Q = 0;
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

        function eta = getEfficiency(obj, Q_vol)
            % GETEFFICIENCY  Return pump efficiency at given flow rate.
            %
            %   Q_vol - volumetric flow rate [m^3/s]
            %   eta   - pump efficiency (0 to 1)

            if isobject(obj.efficiency) && isa(obj.efficiency, 'Correlation')
                eta = obj.efficiency.evaluate(Q_vol);
                eta = max(0.01, min(1.0, eta));
            elseif isnumeric(obj.efficiency) && ~isempty(obj.efficiency)
                eta = max(0.01, min(1.0, obj.efficiency(1)));
            else
                eta = 0.70;  % Default
            end
        end

        function NPSH_a = computeNPSHavailable(~, P_suction, T, fluid)
            % COMPUTENPSHAVAILABLE  Net Positive Suction Head available [m].
            %
            %   NPSH_a = (P_suction - P_vapor) / (rho * g)
            %
            %   This is a utility method; the vapor pressure of the fluid
            %   should be obtainable from the fluid object.  If not
            %   available, a default water vapor pressure at T is used.

            g_local = 9.80665;
            rho = fluid.density(P_suction, T);

            % Approximate vapor pressure using Antoine equation for water
            % (fallback if fluid doesn't provide it)
            % Antoine: log10(P_mmHg) = A - B/(C+T_C)
            T_C = T - 273.15;
            T_C = max(1, min(T_C, 200));  % Clamp for validity
            A_ant = 8.07131; B_ant = 1730.63; C_ant = 233.426;
            P_vapor = 133.322 * 10^(A_ant - B_ant / (C_ant + T_C));

            NPSH_a = (P_suction - P_vapor) / (rho * g_local);
        end

        function P_shaft = computeShaftPower(obj, mdot, fluid, P, T)
            % COMPUTESHAFTPOWER  Shaft power consumed by the pump [W].
            %
            %   P_shaft = rho * g * Q * H / eta

            rho = fluid.density(P, T);
            Q_vol = abs(mdot) / rho;
            eta = obj.getEfficiency(Q_vol);

            dP_rise = abs(obj.computePressureDrop(mdot, fluid, P, T));
            P_shaft = Q_vol * dP_rise / max(eta, 0.01);
        end
    end

    % -----------------------------------------------------------------
    %  Serialization
    % -----------------------------------------------------------------
    methods
        function s = toStruct(obj)
            s = toStruct@ComponentBase(obj);
            s.pumpType      = obj.pumpType;
            s.maxFlowRate   = obj.maxFlowRate;
            s.maxHead       = obj.maxHead;
            s.ratedSpeed    = obj.ratedSpeed;
            s.currentSpeed  = obj.currentSpeed;
            s.NPSH_required = obj.NPSH_required;
            s.diameter      = obj.diameter;

            if ~isempty(obj.pumpCurve) && isobject(obj.pumpCurve)
                s.pumpCurve = obj.pumpCurve.toStruct();
            else
                s.pumpCurve = [];
            end
            if isobject(obj.efficiency) && isa(obj.efficiency, 'Correlation')
                s.efficiency = obj.efficiency.toStruct();
            elseif isnumeric(obj.efficiency)
                s.efficiency = obj.efficiency;
            else
                s.efficiency = [];
            end
        end

        function restoreFromStruct(obj, s)
            if isfield(s, 'pumpType'),      obj.pumpType      = s.pumpType;      end
            if isfield(s, 'maxFlowRate'),   obj.maxFlowRate   = s.maxFlowRate;   end
            if isfield(s, 'maxHead'),       obj.maxHead       = s.maxHead;       end
            if isfield(s, 'ratedSpeed'),    obj.ratedSpeed    = s.ratedSpeed;    end
            if isfield(s, 'currentSpeed'),  obj.currentSpeed  = s.currentSpeed;  end
            if isfield(s, 'NPSH_required'), obj.NPSH_required = s.NPSH_required; end
            if isfield(s, 'diameter'),      obj.diameter      = s.diameter;      end

            if isfield(s, 'pumpCurve') && isstruct(s.pumpCurve)
                obj.pumpCurve = Correlation.fromStruct(s.pumpCurve);
            end
            if isfield(s, 'efficiency')
                if isstruct(s.efficiency)
                    obj.efficiency = Correlation.fromStruct(s.efficiency);
                elseif isnumeric(s.efficiency)
                    obj.efficiency = s.efficiency;
                end
            end
        end

        function desc = describe(obj)
            desc = sprintf('Pump: %s, D=%.0f mm, Hmax=%.1f m, Qmax=%.4f m3/s, N=%.0f RPM', ...
                obj.pumpType, obj.diameter * 1000, obj.maxHead, ...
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
