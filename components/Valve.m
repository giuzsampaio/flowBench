classdef Valve < ComponentBase
    % VALVE  Control or isolation valve with Cv-based pressure-drop model.
    %
    %   Models gate, globe, ball, butterfly, check, needle, and relief
    %   valves.  The primary loss model uses the flow coefficient Cv
    %   (US gpm at 1 psi dP with water at 60 degF).  Each valve subtype
    %   has a built-in inherent flow characteristic (linear, equal-
    %   percentage, or quick-opening) that maps the percent opening to
    %   an effective Cv fraction.
    %
    %   For transient analysis the opening can follow a user-supplied
    %   time schedule.
    %
    %   Example:
    %       v = Valve();
    %       v.subtype   = 'globe';
    %       v.Cv        = 50;
    %       v.opening   = 100;          % fully open
    %       v.diameter  = 0.05;
    %       dP = v.computePressureDrop(0.5, fluid, 101325, 300);
    %
    %   References:
    %       ISA-75.01.01, "Industrial-Process Control Valves".
    %       Crane Co., "Flow of Fluids Through Valves, Fittings and Pipe",
    %         Technical Paper No. 410.
    %       IEC 60534, "Industrial-process control valves".
    %
    %   See also ComponentBase, Orifice, Bend.

    % -----------------------------------------------------------------
    %  Properties
    % -----------------------------------------------------------------
    properties
        subtype           (1,:) char   = 'globe'   % 'gate','globe','ball','butterfly','check','needle','relief'
        Cv                (1,1) double = 50         % Flow coefficient [US gpm / sqrt(psi)]
        opening           (1,1) double = 100        % Valve opening [0-100 %]
        isTransient       (1,1) logical = false      % true if opening changes with time
        transientSchedule (:,2) double = double.empty(0,2) % [time_s, opening_%]
        diameter          (1,1) double = 0.05       % Nominal valve diameter [m]
    end

    properties (Dependent, SetAccess = private)
        area              % Flow area based on nominal diameter [m^2]
    end

    % -----------------------------------------------------------------
    %  Constructor
    % -----------------------------------------------------------------
    methods
        function obj = Valve()
            obj.type     = 'Valve';
            obj.category = 'Resistive';
            obj.numPorts = 2;
            obj.portPositions = [0 0; 1 0];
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
            % COMPUTEPRESSUREDROP  Pressure loss across the valve [Pa].
            %
            %   Uses the Cv method (ISA / IEC standard):
            %     For an incompressible fluid:
            %       Q = N1 * Cv * Fp * sqrt(dP / rho)
            %     Rearranged:
            %       dP = (Q / (N1 * Cv_eff * Fp))^2 * rho
            %
            %   Converted to mass-flow form with Q = mdot / rho:
            %       dP = mdot^2 / (rho * (N1 * Cv_eff * Fp)^2)
            %
            %   N1 = 1.0 for SI units (m^3/s, Pa, kg/m^3)
            %        ... but Cv is defined in US units so we need a
            %        conversion.
            %
            %   Actually, working in SI throughout:
            %     Kv [m^3/h / sqrt(bar)] = 0.865 * Cv
            %     From Kv definition:  Q [m^3/h] = Kv * sqrt(dP[bar] / (rho/rho0))
            %     where rho0 = 999 kg/m^3.
            %
            %     Converted to SI:
            %       Q [m^3/s] = Kv/3600 * sqrt(dP[Pa] / 1e5 / (rho/999))
            %     => dP = (Q * 3600 / Kv)^2 * 1e5 * (rho / 999)
            %
            %     With Q = mdot / rho:
            %       dP = (mdot / rho)^2 * (3600 / Kv)^2 * 1e5 * rho / 999
            %       dP = mdot^2 * (3600)^2 * 1e5 / (Kv^2 * 999 * rho)

            rho = fluid.density(P, T);

            % Effective Cv at current opening
            Cv_eff = obj.effectiveCv();

            if Cv_eff < 1e-12
                % Valve is closed
                dP = sign(mdot + eps) * 1e12 * abs(mdot);
                return
            end

            % Convert Cv to Kv:  Kv = 0.865 * Cv
            Kv = 0.865 * Cv_eff;

            % Piping geometry factor Fp (accounts for reducers)
            % For a valve installed without reducers: Fp = 1
            Fp = 1.0;

            % SI formula:
            %   dP = mdot^2 * 3600^2 * 1e5 / (Kv^2 * 999 * rho)
            %   (units: kg^2/s^2 * s^2/m^6 * Pa * m^3/kg / (m^6*kg/m^3) ... Pa)

            N_const = 3600^2 * 1e5 / 999;   % = 1.29613e9
            dP = abs(mdot)^2 * N_const / (Kv^2 * Fp^2 * rho);
            dP = dP * sign(mdot + eps);
        end

        function Q = computeHeatTransfer(obj, mdot, fluid, Tin)
            Q = obj.computeHeatTransferBase(mdot, fluid, Tin);
        end

        function [a, b] = getLinearizedCoefficients(obj, mdot, fluid, P, T)
            % GETLINEARIZEDCOEFFICIENTS  Analytical linearisation of
            %   dP = C * mdot^2 / rho  (quadratic in mdot).

            rho = fluid.density(P, T);

            Cv_eff = obj.effectiveCv();
            if Cv_eff < 1e-12
                a = 1e12;
                b = 0;
                return
            end

            Kv = 0.865 * Cv_eff;
            Fp = 1.0;
            N_const = 3600^2 * 1e5 / 999;
            coeff = N_const / (Kv^2 * Fp^2 * rho);

            dP0 = coeff * mdot * abs(mdot);
            a   = 2 * coeff * abs(mdot);
            b   = dP0 - a * mdot;
        end
    end

    % -----------------------------------------------------------------
    %  Opening / characteristic curve
    % -----------------------------------------------------------------
    methods
        function Cv_eff = effectiveCv(obj)
            % EFFECTIVECV  Compute effective Cv at the current opening.
            %
            %   Each subtype has an inherent flow characteristic:
            %     gate       - quick-opening
            %     globe      - equal-percentage
            %     ball       - modified equal-percentage
            %     butterfly  - equal-percentage
            %     check      - always fully open (opening ignored)
            %     needle     - linear
            %     relief     - quick-opening
            %
            %   The characteristic maps fractional opening (0-1) to
            %   fractional Cv (0-1).

            frac = max(0, min(obj.opening / 100, 1));

            switch lower(obj.subtype)
                case 'gate'
                    % Quick-opening characteristic (Crane 410)
                    % Cv/Cv_max ~ (travel)^0.5 approximately
                    Cv_frac = Valve.quickOpening(frac);

                case 'globe'
                    % Equal-percentage characteristic
                    Cv_frac = Valve.equalPercentage(frac);

                case 'ball'
                    % Modified equal-percentage (slightly faster opening)
                    Cv_frac = Valve.modifiedEqualPercentage(frac);

                case 'butterfly'
                    % Equal-percentage
                    Cv_frac = Valve.equalPercentage(frac);

                case 'check'
                    % Check valves are either open or closed, based on flow.
                    % Model as fully open if opening > 0.
                    if frac > 0
                        Cv_frac = 1.0;
                    else
                        Cv_frac = 0.0;
                    end

                case 'needle'
                    % Linear characteristic
                    Cv_frac = Valve.linearCharacteristic(frac);

                case 'relief'
                    % Quick-opening
                    Cv_frac = Valve.quickOpening(frac);

                otherwise
                    % Default to linear
                    Cv_frac = frac;
            end

            Cv_eff = obj.Cv * Cv_frac;
        end

        function setOpeningAtTime(obj, t)
            % SETOPENINGATTIME  Interpolate transient schedule to set opening.
            %
            %   valve.setOpeningAtTime(t)
            %
            %   If isTransient is false or the schedule is empty, this
            %   method does nothing.

            if ~obj.isTransient || isempty(obj.transientSchedule)
                return
            end

            times    = obj.transientSchedule(:, 1);
            openings = obj.transientSchedule(:, 2);

            % Clamp to schedule bounds
            if t <= times(1)
                obj.opening = openings(1);
            elseif t >= times(end)
                obj.opening = openings(end);
            else
                obj.opening = interp1(times, openings, t, 'pchip');
            end

            obj.opening = max(0, min(obj.opening, 100));
        end
    end

    % -----------------------------------------------------------------
    %  Serialization
    % -----------------------------------------------------------------
    methods
        function s = toStruct(obj)
            s = toStruct@ComponentBase(obj);
            s.subtype           = obj.subtype;
            s.Cv                = obj.Cv;
            s.opening           = obj.opening;
            s.isTransient       = obj.isTransient;
            s.transientSchedule = obj.transientSchedule;
            s.diameter          = obj.diameter;
        end

        function restoreFromStruct(obj, s)
            if isfield(s, 'subtype'),           obj.subtype           = s.subtype;           end
            if isfield(s, 'Cv'),                obj.Cv                = s.Cv;                end
            if isfield(s, 'opening'),           obj.opening           = s.opening;           end
            if isfield(s, 'isTransient'),       obj.isTransient       = s.isTransient;       end
            if isfield(s, 'transientSchedule'), obj.transientSchedule = s.transientSchedule; end
            if isfield(s, 'diameter'),          obj.diameter          = s.diameter;          end
        end

        function desc = describe(obj)
            desc = sprintf('Valve: %s, Cv=%.1f, opening=%.0f%%, D=%.1f mm', ...
                obj.subtype, obj.Cv, obj.opening, obj.diameter*1e3);
        end
    end

    % -----------------------------------------------------------------
    %  Static inherent flow characteristics
    % -----------------------------------------------------------------
    methods (Static)
        function y = linearCharacteristic(x)
            % LINEAR  y = x  (needle valve, etc.)
            y = x;
        end

        function y = equalPercentage(x)
            % EQUALPERCENTAGE  Equal-percentage characteristic.
            %
            %   y = R^(x-1)  where R is the rangeability (typically 50).
            %   At x=0: y = 1/R (leakage);  at x=1: y = 1.
            %
            %   For numerical cleanliness we blend to 0 at x = 0.
            R = 50;   % typical rangeability
            if x <= 0
                y = 0;
            elseif x >= 1
                y = 1;
            else
                y = R^(x - 1);
                % Blend: subtract the leakage floor and renormalize so y(0)=0
                y0 = 1 / R;
                y  = (y - y0) / (1 - y0);
                y  = max(0, y);
            end
        end

        function y = quickOpening(x)
            % QUICKOPENING  Quick-opening characteristic.
            %
            %   y = sqrt(x)   (Crane TP-410, gate valves)
            if x <= 0
                y = 0;
            elseif x >= 1
                y = 1;
            else
                y = sqrt(x);
            end
        end

        function y = modifiedEqualPercentage(x)
            % MODIFIEDEQUALPERCENTAGE  Modified equal-percentage for ball valves.
            %
            %   Slightly faster opening than pure equal-percentage.
            %   Blend between equal-percentage and linear:
            %     y = 0.6 * equalPercentage(x) + 0.4 * x
            if x <= 0
                y = 0;
            elseif x >= 1
                y = 1;
            else
                y = 0.6 * Valve.equalPercentage(x) + 0.4 * x;
            end
        end

        function K = subtypeFullyOpenK(subtype, D)
            % SUBTYPEFULLYOPENK  Typical fully-open K-factor for each subtype.
            %
            %   These are representative values from Crane TP-410.
            %   D is the nominal diameter [m] (used for size scaling on
            %   some types).
            %
            %   Returns K referenced to pipe velocity.

            switch lower(subtype)
                case 'gate'
                    % Full-bore gate valve: K = 8*f_T
                    % f_T ~ 0.019 for typical sizes
                    K = 8 * 0.019;  % ~ 0.15

                case 'globe'
                    % Globe valve: K = 340*f_T
                    K = 340 * 0.019;  % ~ 6.5

                case 'ball'
                    % Full-bore ball valve (reduced port): K ~ 0.05
                    K = 0.05;

                case 'butterfly'
                    % Butterfly valve: K ~ 0.3 - 0.5 (disc thickness dependent)
                    K = 0.35;

                case 'check'
                    % Swing check valve: K = 100*f_T
                    K = 100 * 0.019;  % ~ 1.9

                case 'needle'
                    % Needle valve fully open: K ~ 5-10
                    K = 7.0;

                case 'relief'
                    % Relief valve: high resistance
                    K = 10.0;

                otherwise
                    K = 1.0;
            end
        end

        function obj = fromStruct(s)
            obj = ComponentBase.fromStruct(s);
        end
    end
end
