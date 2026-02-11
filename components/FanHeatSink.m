classdef FanHeatSink < ComponentBase
    % FANHEATSINK  Top-impingement axial-fan-on-heat-sink assembly.
    %
    %   Models an axial fan blowing down onto a plate-fin heat sink.
    %   Combines impingement heat transfer (jet-to-fin correlation),
    %   turning losses, and channel flow friction.  The fan operating
    %   point is determined by intersection with the system curve.
    %
    %   Impingement heat transfer:
    %       Nu = C * Re^m * Pr^(1/3)
    %   where C and m depend on the H/D ratio (fan-to-sink distance
    %   normalised by fan diameter).
    %
    %   References:
    %       Martin, H., "Heat and Mass Transfer between Impinging Gas
    %           Jets and Solid Surfaces", Advances in Heat Transfer, 1977.
    %       Sparrow, E.M. and Lovell, B.J., "Heat Transfer Characteristics
    %           of an Obliquely Impinging Circular Jet", J. Heat Transfer,
    %           1980.
    %       Maddox, D.E. and Bar-Cohen, A., "Thermofluid Design of
    %           Single-Phase Submerged-Jet Impingement Cooling for
    %           Electronic Components", J. Electron. Packaging, 1994.
    %
    %   See also ComponentBase, HeatSink, ColdPlate.

    % -----------------------------------------------------------------
    %  Properties
    % -----------------------------------------------------------------
    properties
        fanDiameter    (1,1) double = 0.092     % Fan diameter [m]
        finHeight      (1,1) double = 0.025     % Fin height [m]
        finCount       (1,1) double = 15        % Number of fins
        baseWidth      (1,1) double = 0.060     % Heat sink base width [m]
        baseHeight     (1,1) double = 0.060     % Heat sink base height (flow direction) [m]
        finThickness   (1,1) double = 1.0e-3    % Fin thickness [m]
        kFin           (1,1) double = 200       % Fin thermal conductivity [W/(m*K)]
        baseThickness  (1,1) double = 3.0e-3    % Base plate thickness [m]
        fanToSinkGap   (1,1) double = 0.010     % Gap from fan exit to fin tips [m]
        fanCurve                                 % Correlation object: dP vs volumetric flow Q [m^3/s]
    end

    properties (Dependent, SetAccess = private)
        finSpacing     % Gap between adjacent fins [m]
        channelCount   % Number of flow channels
        Dh             % Hydraulic diameter of fin channel [m]
    end

    % -----------------------------------------------------------------
    %  Constructor
    % -----------------------------------------------------------------
    methods
        function obj = FanHeatSink()
            obj.type     = 'FanHeatSink';
            obj.category = 'Advanced';
            obj.numPorts = 2;
            obj.portPositions = [0 0; 1 0];
            obj.fanCurve = [];
        end
    end

    % -----------------------------------------------------------------
    %  Dependent get methods
    % -----------------------------------------------------------------
    methods
        function Nc = get.channelCount(obj)
            Nc = max(obj.finCount - 1, 1);
        end

        function s = get.finSpacing(obj)
            Nc = obj.channelCount;
            s = (obj.baseWidth - obj.finCount * obj.finThickness) / Nc;
            s = max(s, 1e-6);
        end

        function d = get.Dh(obj)
            s = obj.finSpacing;
            H = obj.finHeight;
            d = 2 * s * H / (s + H);
        end
    end

    % -----------------------------------------------------------------
    %  Core interface
    % -----------------------------------------------------------------
    methods
        function dP = computePressureDrop(obj, mdot, fluid, P, T)
            % COMPUTEPRESSUREDROP  Total pressure drop: impingement + turning + channel [Pa].

            rho = fluid.density(P, T);
            mu  = fluid.viscosity(T);

            Nc    = obj.channelCount;
            s_fin = obj.finSpacing;
            H_f   = obj.finHeight;
            D_h   = obj.Dh;
            L     = obj.baseHeight / 2;  % average channel flow length (flow turns and exits)

            A_ch    = s_fin * H_f;
            A_total = Nc * A_ch;

            % Impingement velocity (axial, over fan area)
            A_fan = pi / 4 * obj.fanDiameter^2;
            V_imp = mdot / (rho * A_fan);

            % Channel velocity (after flow turns 90 deg into channels)
            V_ch = mdot / (rho * A_total);
            Re_ch = rho * abs(V_ch) * D_h / mu;

            % 1. Impingement loss (dynamic pressure of jet)
            K_imp = 1.0;  % jet momentum loss
            dP_imp = K_imp * 0.5 * rho * V_imp^2;

            % 2. Turning loss (90-degree turn from axial to lateral)
            K_turn = 1.2;
            V_turn = max(abs(V_imp), abs(V_ch));
            dP_turn = K_turn * 0.5 * rho * V_turn^2;

            % 3. Channel friction
            if Re_ch < 1
                f = 64;
            elseif Re_ch <= 2300
                f = 64 / Re_ch;
            else
                A_ch_val = (-2.457 * log((7/Re_ch)^0.9 + 0.27 * 0))^16;
                B_ch_val = (37530 / Re_ch)^16;
                f = 8 * ((8/Re_ch)^12 + 1/(A_ch_val + B_ch_val)^1.5)^(1/12);
            end
            dP_friction = f * (L / D_h) * 0.5 * rho * V_ch^2;

            % 4. Exit loss from channels
            K_exit = 1.0;
            dP_exit = K_exit * 0.5 * rho * V_ch^2;

            dP = dP_imp + dP_turn + dP_friction + dP_exit;

            % If fan curve is provided, check operating point
            if ~isempty(obj.fanCurve) && isobject(obj.fanCurve)
                Q_vol = abs(mdot) / rho;
                dP_fan = obj.fanCurve.evaluate(Q_vol);
                % Fan provides pressure rise; net dP is system - fan
                % But for component model, report system side dP
                dP = min(dP, abs(dP_fan));
            end

            % Apply user correlation override if present
            if ~isempty(obj.userCorrelation) && isobject(obj.userCorrelation)
                dP = obj.userCorrelation.evaluate(abs(mdot));
            end

            % Sign convention
            dP = dP * sign(mdot + eps);
        end

        function Q = computeHeatTransfer(obj, mdot, fluid, Tin)
            % COMPUTEHEATTRANSFER  Heat transfer via impingement + channel flow [W].

            tp = obj.thermalProps;
            hasTw = ~isnan(tp.wallTemp);

            if ~isnan(tp.surfaceArea) && ~isnan(tp.heatTransferCoeff) && hasTw
                Q = tp.heatTransferCoeff * tp.surfaceArea * (tp.wallTemp - Tin);
                return;
            end

            if ~hasTw || abs(mdot) < 1e-12
                Q = 0;
                return;
            end

            T_base = tp.wallTemp;
            mu   = fluid.viscosity(Tin);
            Pr   = fluid.prandtl(Tin);
            k    = fluid.thermalConductivity(Tin);
            rho  = fluid.density(101325, Tin);

            % Impingement Reynolds number
            A_fan = pi / 4 * obj.fanDiameter^2;
            V_imp = abs(mdot) / (rho * A_fan);
            Re_imp = rho * V_imp * obj.fanDiameter / mu;

            % H/D ratio
            H_D = (obj.fanToSinkGap + obj.finHeight) / obj.fanDiameter;
            H_D = max(H_D, 0.5);

            % Martin (1977) impingement correlation
            % Nu = C * Re^m * Pr^(1/3)
            % For single round nozzle:
            %   C and m depend on H/D
            if H_D <= 2
                C_imp = 0.60;
                m_imp = 0.50;
            elseif H_D <= 6
                C_imp = 0.60 - 0.05 * (H_D - 2);
                m_imp = 0.50;
            else
                C_imp = 0.40;
                m_imp = 0.50;
            end

            Nu_imp = C_imp * Re_imp^m_imp * Pr^(1/3);
            h_imp  = Nu_imp * k / obj.fanDiameter;

            % Channel flow contribution (after turning)
            Nc   = obj.channelCount;
            s_f  = obj.finSpacing;
            H_f  = obj.finHeight;
            D_h  = obj.Dh;
            A_ch = s_f * H_f;
            L    = obj.baseHeight / 2;
            V_ch = abs(mdot) / (rho * Nc * A_ch);
            Re_ch = rho * V_ch * D_h / mu;

            if Re_ch < 2300
                x_star = L / (D_h * max(Re_ch, 1) * Pr);
                x_star = max(x_star, 1e-6);
                Nu_fd = 7.54;
                Nu_dev = 0.664 * sqrt(1/x_star) * (1 + 3.65*sqrt(x_star));
                Nu_ch = (Nu_fd^3 + Nu_dev^3)^(1/3);
            else
                f_bl = 0.079 * Re_ch^(-0.25);
                Nu_ch = (f_bl/8) * (Re_ch - 1000) * Pr / ...
                    (1 + 12.7 * sqrt(f_bl/8) * (Pr^(2/3) - 1));
                Nu_ch = max(Nu_ch, 7.54);
            end
            h_ch = Nu_ch * k / D_h;

            % Effective h is combination of impingement and channel flow
            % Use area-weighted average
            A_base_imp = obj.baseWidth * obj.baseHeight;  % base area exposed to impingement
            A_fin_chan = 2 * Nc * H_f * L;                % fin area in channels

            h_eff = (h_imp * A_base_imp + h_ch * A_fin_chan) / (A_base_imp + A_fin_chan);

            % Fin efficiency
            t_f = obj.finThickness;
            m_param = sqrt(2 * h_eff / (obj.kFin * t_f));
            eta_fin = tanh(m_param * H_f) / (m_param * H_f);

            % Total effective area
            A_effective = eta_fin * A_fin_chan + A_base_imp;

            % Base conduction resistance
            R_base = obj.baseThickness / (obj.kFin * obj.baseWidth * obj.baseHeight);

            % Convective resistance
            R_conv = 1 / (h_eff * A_effective);

            R_total = R_base + R_conv;

            Q = (T_base - Tin) / R_total;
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
            s.fanDiameter   = obj.fanDiameter;
            s.finHeight     = obj.finHeight;
            s.finCount      = obj.finCount;
            s.baseWidth     = obj.baseWidth;
            s.baseHeight    = obj.baseHeight;
            s.finThickness  = obj.finThickness;
            s.kFin          = obj.kFin;
            s.baseThickness = obj.baseThickness;
            s.fanToSinkGap  = obj.fanToSinkGap;
            if ~isempty(obj.fanCurve) && isobject(obj.fanCurve)
                s.fanCurve = obj.fanCurve.toStruct();
            else
                s.fanCurve = [];
            end
        end

        function restoreFromStruct(obj, s)
            if isfield(s, 'fanDiameter'),   obj.fanDiameter   = s.fanDiameter;   end
            if isfield(s, 'finHeight'),     obj.finHeight     = s.finHeight;     end
            if isfield(s, 'finCount'),      obj.finCount      = s.finCount;      end
            if isfield(s, 'baseWidth'),     obj.baseWidth     = s.baseWidth;     end
            if isfield(s, 'baseHeight'),    obj.baseHeight    = s.baseHeight;    end
            if isfield(s, 'finThickness'),  obj.finThickness  = s.finThickness;  end
            if isfield(s, 'kFin'),          obj.kFin          = s.kFin;          end
            if isfield(s, 'baseThickness'), obj.baseThickness = s.baseThickness; end
            if isfield(s, 'fanToSinkGap'),  obj.fanToSinkGap  = s.fanToSinkGap;  end
            if isfield(s, 'fanCurve') && isstruct(s.fanCurve)
                obj.fanCurve = Correlation.fromStruct(s.fanCurve);
            end
        end

        function desc = describe(obj)
            desc = sprintf('FanHeatSink: fan D=%.0f mm, %d fins, base %.0fx%.0f mm', ...
                obj.fanDiameter*1000, obj.finCount, ...
                obj.baseWidth*1000, obj.baseHeight*1000);
        end
    end

    methods (Static)
        function obj = fromStruct(s)
            obj = ComponentBase.fromStruct(s);
        end
    end
end
