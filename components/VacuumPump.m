classdef VacuumPump < ComponentBase
    % VACUUMPUMP  Low-pressure pump for vacuum systems.
    %
    %   Models a vacuum pump that evacuates a volume by providing a
    %   pressure rise from low pressure at its inlet to higher pressure
    %   at its outlet. The effective pumping speed decreases as inlet
    %   pressure approaches the ultimate pressure of the pump.
    %
    %   Effective pumping speed:
    %     S_eff = S * (1 - P_ultimate / P_inlet)
    %
    %   Mass flow:
    %     mdot = rho * S_eff
    %
    %   computePressureDrop returns NEGATIVE dP (pressure rise provided
    %   by the pump from low to high pressure).
    %
    %   Port convention:
    %     Port 1 — inlet (low pressure side)  [0, 0]
    %     Port 2 — outlet (exhaust side)      [1, 0]
    %
    %   Example:
    %       vp = VacuumPump();
    %       vp.pumpSpeed       = 0.050;     % 50 L/s
    %       vp.ultimatePressure = 1.0;       % 1 Pa
    %       dP = vp.computePressureDrop(0.001, fluid, 100, 300);
    %
    %   References:
    %       O'Hanlon, J.F., "A User's Guide to Vacuum Technology", 3rd ed.
    %       Jousten, K., "Handbook of Vacuum Technology", 2nd ed.
    %
    %   See also ComponentBase, Fan, Pump.

    % -----------------------------------------------------------------
    %  Properties
    % -----------------------------------------------------------------
    properties
        pumpSpeed        (1,1) double = 0.050   % Volumetric pumping speed [m^3/s]
        ultimatePressure (1,1) double = 1.0     % Ultimate base pressure [Pa]
        diameter         (1,1) double = 0.05    % Inlet port diameter [m]
        pumpCurve                               % Correlation object (speed vs inlet pressure)
    end

    properties (Dependent, SetAccess = private)
        area    % Flow cross-section area [m^2]
    end

    % -----------------------------------------------------------------
    %  Constructor
    % -----------------------------------------------------------------
    methods
        function obj = VacuumPump()
            obj.type          = 'VacuumPump';
            obj.category      = 'FlowDriving';
            obj.numPorts      = 2;
            obj.portPositions = [0 0; 1 0];
            obj.pumpCurve     = [];
        end
    end

    % -----------------------------------------------------------------
    %  Dependent get methods
    % -----------------------------------------------------------------
    methods
        function A = get.area(obj)
            A = pi / 4 * obj.diameter^2;
        end
    end

    % -----------------------------------------------------------------
    %  Core interface
    % -----------------------------------------------------------------
    methods
        function dP = computePressureDrop(obj, mdot, fluid, P, T)
            % COMPUTEPRESSUREDROP  Pressure rise from the vacuum pump [Pa].
            %
            %   Returns NEGATIVE dP (pressure rise from inlet to outlet).
            %
            %   The pump provides pressure rise that depends on inlet
            %   pressure and the effective pumping speed.
            %
            %   For a vacuum pump, the characteristic is:
            %     S_eff = S * (1 - P_ult / P_inlet)
            %     Q_throughput = S_eff * P_inlet  [Pa*m^3/s]
            %     dP provided proportional to throughput capability

            rho = fluid.density(P, T);
            P_inlet = max(P, obj.ultimatePressure);

            % Effective pumping speed at inlet pressure
            if ~isempty(obj.pumpCurve) && isobject(obj.pumpCurve)
                S_eff = obj.pumpCurve.evaluate(P_inlet);
                S_eff = max(0, S_eff);
            else
                % Default model: linear degradation toward ultimate pressure
                S_eff = obj.pumpSpeed * (1 - obj.ultimatePressure / P_inlet);
                S_eff = max(0, S_eff);
            end

            % Throughput (gas load the pump can handle)
            % Q_throughput = S_eff * P_inlet  [Pa*m^3/s]
            Q_throughput = S_eff * P_inlet;

            % Mass flow the pump can sustain
            % From ideal gas: mdot_max = Q_throughput / (R_specific * T)
            R_s = fluid.specificGasConstant;
            if R_s > 0
                mdot_max = Q_throughput / (R_s * T);
            else
                % Fallback for liquid-like fluid objects
                mdot_max = rho * S_eff;
            end

            % Pressure rise: based on how much of pump capacity is being used
            % When mdot < mdot_max, the pump provides more pressure rise
            mdot_abs = abs(mdot);

            if mdot_max > 0 && mdot_abs > 0
                % Load fraction
                load_frac = min(1.0, mdot_abs / mdot_max);

                % Pressure rise the pump provides at this loading
                % At zero flow (shutoff), pump achieves maximum compression ratio
                % At full capacity, pump provides minimal pressure rise
                % Compression ratio model:
                %   CR = CR_max * (1 - load_frac)
                %   where CR_max depends on pump type (typically 10-1000)
                CR_max = max(2.0, 101325 / max(obj.ultimatePressure, 0.01));
                CR_max = min(CR_max, 1e4);  % Practical limit

                % Effective compression ratio at operating point
                CR_eff = 1.0 + (CR_max - 1.0) * (1 - load_frac^2);

                % Pressure rise
                dP_pump = P_inlet * (CR_eff - 1.0);

                % Limit to reasonable values (cannot exceed ~1 atm for most
                % single-stage vacuum pumps exhausting to atmosphere)
                dP_pump = min(dP_pump, 101325 - P_inlet + 1000);
                dP_pump = max(0, dP_pump);
            else
                dP_pump = 0;
            end

            % Sign convention: negative = pressure rise
            dP = -dP_pump;

            % Reverse flow: pump acts as resistance
            if mdot < 0
                K_reverse = 3.0;
                V = abs(mdot) / (rho * obj.area);
                dP = K_reverse * 0.5 * rho * V^2;
            end
        end

        function Q = computeHeatTransfer(obj, mdot, fluid, Tin)
            % COMPUTEHEATTRANSFER  Heat added to gas from compression [W].
            %
            %   Vacuum pumps heat the gas during compression.
            %   Approximate: Q = mdot * Cp * dT_compression
            %   For isothermal compression: Q ~ mdot * R * T * ln(CR)
            %   Most of this heat is rejected at the pump body, so net
            %   heat to the gas stream is small.

            Q = obj.computeHeatTransferBase(mdot, fluid, Tin);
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

        function S = getEffectivePumpingSpeed(obj, P_inlet)
            % GETEFFECTIVEPUMPINGSPEED  Effective speed at given pressure [m^3/s].
            %
            %   S = S_rated * (1 - P_ultimate / P_inlet)

            P_inlet = max(P_inlet, obj.ultimatePressure);

            if ~isempty(obj.pumpCurve) && isobject(obj.pumpCurve)
                S = obj.pumpCurve.evaluate(P_inlet);
                S = max(0, S);
            else
                S = obj.pumpSpeed * (1 - obj.ultimatePressure / P_inlet);
                S = max(0, S);
            end
        end

        function t = computePumpdownTime(obj, volume, P_start, P_final, fluid, T)
            % COMPUTEPUMPDOWNTIME  Estimate time to pump down a volume [s].
            %
            %   Uses numerical integration of: dP/dt = -S_eff(P) * P / V
            %   for an isothermal process.

            if P_final <= obj.ultimatePressure
                t = Inf;
                return
            end

            % Numerical integration (simple Euler)
            dt = 0.1;  % Time step [s]
            P = P_start;
            t = 0;

            maxIter = 1e6;
            for iter = 1:maxIter
                S = obj.getEffectivePumpingSpeed(P);
                dPdt = -S * P / volume;
                P = P + dPdt * dt;
                t = t + dt;

                if P <= P_final
                    break
                end
                if P <= obj.ultimatePressure
                    t = Inf;
                    break
                end
            end
        end
    end

    % -----------------------------------------------------------------
    %  Serialization
    % -----------------------------------------------------------------
    methods
        function s = toStruct(obj)
            s = toStruct@ComponentBase(obj);
            s.pumpSpeed        = obj.pumpSpeed;
            s.ultimatePressure = obj.ultimatePressure;
            s.diameter         = obj.diameter;

            if ~isempty(obj.pumpCurve) && isobject(obj.pumpCurve)
                s.pumpCurve = obj.pumpCurve.toStruct();
            else
                s.pumpCurve = [];
            end
        end

        function restoreFromStruct(obj, s)
            if isfield(s, 'pumpSpeed'),        obj.pumpSpeed        = s.pumpSpeed;        end
            if isfield(s, 'ultimatePressure'), obj.ultimatePressure = s.ultimatePressure; end
            if isfield(s, 'diameter'),         obj.diameter         = s.diameter;         end

            if isfield(s, 'pumpCurve') && isstruct(s.pumpCurve)
                obj.pumpCurve = Correlation.fromStruct(s.pumpCurve);
            end
        end

        function desc = describe(obj)
            desc = sprintf('VacuumPump: S=%.3f m3/s, P_ult=%.2g Pa, D=%.0f mm', ...
                obj.pumpSpeed, obj.ultimatePressure, obj.diameter * 1000);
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
