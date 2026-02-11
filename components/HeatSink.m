classdef HeatSink < ComponentBase
    % HEATSINK  Plate-fin heat sink with optional bypass.
    %
    %   Models a parallel-plate fin heat sink for electronics cooling.
    %   Computes both pressure drop through the fin channels and thermal
    %   resistance including fin efficiency, spreading resistance, and
    %   base conduction.
    %
    %   Hydraulic diameter:  Dh = 2*finSpacing*finHeight / (finSpacing + finHeight)
    %   Fin efficiency:      eta = tanh(m*L_f) / (m*L_f)
    %                        where m = sqrt(2*h / (kFin * finThickness))
    %
    %   References:
    %       Teertstra, P., et al., "Analytical forced convection modeling
    %           of plate fin heat sinks", J. Electron. Manuf., 2000.
    %       Lee, S., "Optimum design and selection of heat sinks", IEEE
    %           Trans. CPMT, 1995.
    %       Culham, J.R. and Muzychka, Y.S., "Optimization of plate fin
    %           heat sinks using entropy generation minimization", IEEE
    %           Trans. CPMT, 2001.
    %
    %   See also ComponentBase, ColdPlate, FanHeatSink.

    % -----------------------------------------------------------------
    %  Properties
    % -----------------------------------------------------------------
    properties
        baseWidth      (1,1) double = 0.060    % Heat sink base width [m]
        baseHeight     (1,1) double = 0.060    % Heat sink base height (flow direction) [m]
        finHeight      (1,1) double = 0.025    % Fin height above base [m]
        finThickness   (1,1) double = 1.0e-3   % Fin thickness [m]
        finCount       (1,1) double = 15       % Number of fins
        baseThickness  (1,1) double = 3.0e-3   % Base plate thickness [m]
        kFin           (1,1) double = 200      % Fin thermal conductivity [W/(m*K)] (Al default)
        bypassRatio    (1,1) double = 0.0      % Bypass fraction (0 = no bypass, 1 = full bypass)
    end

    properties (Dependent, SetAccess = private)
        finSpacing     % Gap between adjacent fins [m]
        channelCount   % Number of flow channels
        Dh             % Hydraulic diameter of fin channel [m]
        channelArea    % Cross-section area of one channel [m^2]
        totalFlowArea  % Total flow cross-section [m^2]
    end

    % -----------------------------------------------------------------
    %  Constructor
    % -----------------------------------------------------------------
    methods
        function obj = HeatSink()
            obj.type     = 'HeatSink';
            obj.category = 'Resistive';
            obj.numPorts = 2;
            obj.portPositions = [0 0; 1 0];
        end
    end

    % -----------------------------------------------------------------
    %  Dependent get methods
    % -----------------------------------------------------------------
    methods
        function s = get.finSpacing(obj)
            Nc = obj.channelCount;
            if Nc < 1
                s = obj.baseWidth;
            else
                s = (obj.baseWidth - obj.finCount * obj.finThickness) / Nc;
                s = max(s, 1e-6);
            end
        end

        function Nc = get.channelCount(obj)
            Nc = max(obj.finCount - 1, 1);
        end

        function d = get.Dh(obj)
            s = obj.finSpacing;
            H = obj.finHeight;
            d = 2 * s * H / (s + H);
        end

        function A = get.channelArea(obj)
            A = obj.finSpacing * obj.finHeight;
        end

        function A = get.totalFlowArea(obj)
            A = obj.channelCount * obj.channelArea;
        end
    end

    % -----------------------------------------------------------------
    %  Core interface
    % -----------------------------------------------------------------
    methods
        function dP = computePressureDrop(obj, mdot, fluid, P, T)
            % COMPUTEPRESSUREDROP  Pressure loss through heat sink [Pa].

            rho = fluid.density(P, T);
            mu  = fluid.viscosity(T);

            % Flow split: fraction through heat sink channels
            mdot_hs = mdot * (1 - obj.bypassRatio);

            Nc   = obj.channelCount;
            A_ch = obj.channelArea;
            D_h  = obj.Dh;
            L    = obj.baseHeight;  % flow length

            % Velocity in channels
            V_ch = mdot_hs / (rho * Nc * A_ch);
            Re   = rho * abs(V_ch) * D_h / mu;

            % Friction factor
            eD = 0;  % smooth channels
            if Re < 1
                f = 64;
            elseif Re <= 2300
                f = 64 / Re;
            else
                % Colebrook (via Churchill for explicit solution)
                A_ch_val = (-2.457 * log((7/Re)^0.9 + 0.27 * eD))^16;
                B_ch_val = (37530 / Re)^16;
                f = 8 * ((8/Re)^12 + 1/(A_ch_val + B_ch_val)^1.5)^(1/12);
            end

            % Friction pressure drop
            dP_friction = f * (L / D_h) * 0.5 * rho * V_ch^2;

            % Entrance and exit losses (Kays and London)
            % Contraction into channels
            sigma = Nc * A_ch / (obj.baseWidth * obj.finHeight);  % free-flow ratio
            sigma = min(max(sigma, 0.01), 1);
            K_entrance = 0.42 * (1 - sigma^2);
            K_exit     = (1 - sigma^2)^2;

            dP_entrance = K_entrance * 0.5 * rho * V_ch^2;
            dP_exit     = K_exit * 0.5 * rho * V_ch^2;

            dP = dP_friction + dP_entrance + dP_exit;

            % Apply user correlation override if present
            if ~isempty(obj.userCorrelation) && isobject(obj.userCorrelation)
                dP = obj.userCorrelation.evaluate(abs(mdot));
            end

            % Sign convention
            dP = dP * sign(mdot + eps);
        end

        function Q = computeHeatTransfer(obj, mdot, fluid, Tin)
            % COMPUTEHEATTRANSFER  Heat transfer from heat sink to air [W].
            %
            %   Computes total thermal resistance including spreading,
            %   base conduction, and convection with fin efficiency.

            tp = obj.thermalProps;
            hasTw = ~isnan(tp.wallTemp);

            if ~hasTw || abs(mdot) < 1e-12
                % Check for simple h*A model
                if ~isnan(tp.surfaceArea) && ~isnan(tp.heatTransferCoeff) && hasTw
                    Q = tp.heatTransferCoeff * tp.surfaceArea * (tp.wallTemp - Tin);
                else
                    Q = 0;
                end
                return;
            end

            T_base = tp.wallTemp;
            mdot_hs = abs(mdot) * (1 - obj.bypassRatio);
            if mdot_hs < 1e-12
                Q = 0;
                return;
            end

            mu  = fluid.viscosity(Tin);
            Pr  = fluid.prandtl(Tin);
            k   = fluid.thermalConductivity(Tin);
            cp  = fluid.specificHeat([], Tin);
            rho = fluid.density(101325, Tin);  % approximate

            Nc   = obj.channelCount;
            A_ch = obj.channelArea;
            D_h  = obj.Dh;
            L    = obj.baseHeight;
            s    = obj.finSpacing;
            H_f  = obj.finHeight;
            t_f  = obj.finThickness;

            % Channel velocity and Reynolds number
            V_ch = mdot_hs / (rho * Nc * A_ch);
            Re   = rho * abs(V_ch) * D_h / mu;

            % Nusselt number - developing flow correlation
            % Teertstra et al. composite (laminar + turbulent)
            if Re < 2300
                % Developing laminar flow in rectangular channel
                % Shah & London: Nu_fd = 7.54 for uniform heat flux
                % Developing: Nu = (Nu_fd^3 + (0.664*sqrt(Re*Pr*D_h/L)*...
                %   (1+3.65/sqrt(Re*Pr*D_h/L)))^3 )^(1/3)
                x_star = L / (D_h * max(Re, 1) * Pr);
                if x_star < 1e-6
                    x_star = 1e-6;
                end
                Nu_fd = 7.54;  % fully developed, uniform heat flux, high aspect
                Nu_dev = 0.664 * sqrt(1 / x_star) * (1 + 3.65 * sqrt(x_star));
                Nu = (Nu_fd^3 + Nu_dev^3)^(1/3);
            else
                % Gnielinski
                f = 0.079 * Re^(-0.25);  % Blasius
                Nu = (f/8) * (Re - 1000) * Pr / ...
                    (1 + 12.7 * sqrt(f/8) * (Pr^(2/3) - 1));
                Nu = max(Nu, 7.54);
            end

            h_conv = Nu * k / D_h;

            % --- Fin efficiency ---
            m_param = sqrt(2 * h_conv / (obj.kFin * t_f));
            eta_fin = tanh(m_param * H_f) / (m_param * H_f);

            % Total fin and base surface areas
            A_fin_total = 2 * Nc * H_f * L;              % both sides of each fin
            A_base      = Nc * s * L;                       % exposed base between fins
            A_effective = eta_fin * A_fin_total + A_base;

            % Convective resistance
            R_conv = 1 / (h_conv * A_effective);

            % Base conduction resistance
            R_base = obj.baseThickness / (obj.kFin * obj.baseWidth * L);

            % Spreading resistance (approximate, Lee et al.)
            % For a centered heat source smaller than the base
            R_spread = 0;  % assume uniform heat source across base

            % Total thermal resistance
            R_total = R_spread + R_base + R_conv;

            % Average fluid temperature (approximate as inlet for first pass)
            T_fluid_avg = Tin;

            Q = (T_base - T_fluid_avg) / R_total;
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
            s.baseWidth     = obj.baseWidth;
            s.baseHeight    = obj.baseHeight;
            s.finHeight     = obj.finHeight;
            s.finThickness  = obj.finThickness;
            s.finCount      = obj.finCount;
            s.baseThickness = obj.baseThickness;
            s.kFin          = obj.kFin;
            s.bypassRatio   = obj.bypassRatio;
        end

        function restoreFromStruct(obj, s)
            if isfield(s, 'baseWidth'),     obj.baseWidth     = s.baseWidth;     end
            if isfield(s, 'baseHeight'),    obj.baseHeight    = s.baseHeight;    end
            if isfield(s, 'finHeight'),     obj.finHeight     = s.finHeight;     end
            if isfield(s, 'finThickness'),  obj.finThickness  = s.finThickness;  end
            if isfield(s, 'finCount'),      obj.finCount      = s.finCount;      end
            if isfield(s, 'baseThickness'), obj.baseThickness = s.baseThickness; end
            if isfield(s, 'kFin'),          obj.kFin          = s.kFin;          end
            if isfield(s, 'bypassRatio'),   obj.bypassRatio   = s.bypassRatio;   end
        end

        function desc = describe(obj)
            desc = sprintf('HeatSink: %dx%.1fmm fins, base %.0fx%.0fmm, bypass=%.0f%%', ...
                obj.finCount, obj.finHeight*1000, ...
                obj.baseWidth*1000, obj.baseHeight*1000, ...
                obj.bypassRatio*100);
        end
    end

    methods (Static)
        function obj = fromStruct(s)
            obj = ComponentBase.fromStruct(s);
        end
    end
end
