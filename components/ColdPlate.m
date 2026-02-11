classdef ColdPlate < ComponentBase
    % COLDPLATE  Liquid-cooled electronics cold plate with micro/mini-channels.
    %
    %   Models a cold plate with parallel rectangular channels machined
    %   into a metal plate.  Coolant flows through the channels in
    %   parallel, absorbing heat from the plate.
    %
    %   Channels in parallel => per-channel mass flow = mdot / numChannels.
    %   dP from friction in developing rectangular micro/mini-channels.
    %
    %   Heat transfer uses developing-flow Nu for rectangular channels,
    %   fin efficiency for channel walls, and base conduction.
    %
    %   References:
    %       Tuckerman, D.B. and Pease, R.F., "High-Performance Heat
    %           Sinking for VLSI", IEEE Electron Device Letters, 1981.
    %       Phillips, R.J., "Microchannel Heat Sinks", Lincoln Lab Journal,
    %           1988.
    %       Shah, R.K. and London, A.L., "Laminar Flow Forced Convection
    %           in Ducts", Academic Press, 1978.
    %
    %   See also ComponentBase, HeatSink, HeatExchanger.

    % -----------------------------------------------------------------
    %  Properties
    % -----------------------------------------------------------------
    properties
        plateWidth     (1,1) double = 0.050    % Plate width [m]
        plateLength    (1,1) double = 0.050    % Plate length (flow direction) [m]
        channelWidth   (1,1) double = 0.5e-3   % Channel width [m]
        channelDepth   (1,1) double = 2.0e-3   % Channel depth [m]
        numChannels    (1,1) double = 25       % Number of parallel channels
        wallThickness  (1,1) double = 0.5e-3   % Wall between channels [m]
        kPlate         (1,1) double = 400      % Plate thermal conductivity [W/(m*K)] (Cu default)
        heatLoad       (1,1) double = 100      % Heat load to be removed [W]
    end

    properties (Dependent, SetAccess = private)
        channelArea    % Cross-section area of one channel [m^2]
        Dh             % Hydraulic diameter of one channel [m]
        aspectRatio    % Channel aspect ratio (depth/width)
    end

    % -----------------------------------------------------------------
    %  Constructor
    % -----------------------------------------------------------------
    methods
        function obj = ColdPlate()
            obj.type     = 'ColdPlate';
            obj.category = 'Resistive';
            obj.numPorts = 2;
            obj.portPositions = [0 0; 1 0];
        end
    end

    % -----------------------------------------------------------------
    %  Dependent get methods
    % -----------------------------------------------------------------
    methods
        function A = get.channelArea(obj)
            A = obj.channelWidth * obj.channelDepth;
        end

        function d = get.Dh(obj)
            w = obj.channelWidth;
            h = obj.channelDepth;
            d = 2 * w * h / (w + h);
        end

        function ar = get.aspectRatio(obj)
            ar = obj.channelDepth / obj.channelWidth;
        end
    end

    % -----------------------------------------------------------------
    %  Core interface
    % -----------------------------------------------------------------
    methods
        function dP = computePressureDrop(obj, mdot, fluid, P, T)
            % COMPUTEPRESSUREDROP  Pressure loss through cold plate channels [Pa].

            rho = fluid.density(P, T);
            mu  = fluid.viscosity(T);
            N   = obj.numChannels;
            w   = obj.channelWidth;
            h   = obj.channelDepth;
            D_h = obj.Dh;
            L   = obj.plateLength;
            A_ch = obj.channelArea;

            % Per-channel mass flow
            mdot_ch = mdot / N;
            V_ch = mdot_ch / (rho * A_ch);
            Re = rho * abs(V_ch) * D_h / mu;

            % Friction factor for rectangular channel
            % Laminar: f*Re depends on aspect ratio (Shah & London)
            alpha = min(w, h) / max(w, h);  % aspect ratio (<=1)
            % f*Re for rectangular duct (Shah & London 1978)
            fRe_rect = 96 * (1 - 1.3553*alpha + 1.9467*alpha^2 - ...
                       1.7012*alpha^3 + 0.9564*alpha^4 - 0.2537*alpha^5);

            if Re < 1
                f = fRe_rect;
            elseif Re <= 2300
                f = fRe_rect / Re;

                % Developing flow correction
                x_plus = L / (D_h * Re);
                if x_plus < 0.05
                    % Hydrodynamic entry region: apparent friction factor
                    % f_app = (3.44/sqrt(x+) + (fRe_rect + K_inf/(4*x+) - 3.44/sqrt(x+))/(1 + C/x+^2)) / Re
                    K_inf = 1.43;  % for rectangular channels
                    C_entry = 0.000212;
                    f_app_Re = 3.44/sqrt(x_plus) + ...
                        (fRe_rect + K_inf/(4*x_plus) - 3.44/sqrt(x_plus)) / ...
                        (1 + C_entry / x_plus^2);
                    f = f_app_Re / Re;
                end
            else
                % Turbulent: Colebrook via Churchill
                eD = 0;  % smooth machined channels
                A_val = (-2.457 * log((7/Re)^0.9 + 0.27 * eD))^16;
                B_val = (37530 / Re)^16;
                f = 8 * ((8/Re)^12 + 1/(A_val + B_val)^1.5)^(1/12);
            end

            % Friction pressure drop
            dP_friction = f * (L / D_h) * 0.5 * rho * V_ch^2;

            % Manifold / header losses
            % Contraction from header into channels
            sigma = N * A_ch / (obj.plateWidth * obj.channelDepth);
            sigma = min(max(sigma, 0.01), 1);
            K_entrance = 0.42 * (1 - sigma^2);
            K_exit     = (1 - sigma)^2;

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
            % COMPUTEHEATTRANSFER  Heat removed by cold plate [W].

            tp = obj.thermalProps;
            hasSA  = ~isnan(tp.surfaceArea);
            hasHTC = ~isnan(tp.heatTransferCoeff);
            hasTw  = ~isnan(tp.wallTemp);

            if hasSA && hasHTC && hasTw
                Q = tp.heatTransferCoeff * tp.surfaceArea * (tp.wallTemp - Tin);
                return;
            end

            if abs(mdot) < 1e-12
                Q = 0;
                return;
            end

            % Use heat load as the target; compute thermal resistance
            mu  = fluid.viscosity(Tin);
            Pr  = fluid.prandtl(Tin);
            k   = fluid.thermalConductivity(Tin);
            cp  = fluid.specificHeat([], Tin);
            rho = fluid.density(101325, Tin);

            N    = obj.numChannels;
            w    = obj.channelWidth;
            h    = obj.channelDepth;
            D_h  = obj.Dh;
            L    = obj.plateLength;
            A_ch = obj.channelArea;

            mdot_ch = abs(mdot) / N;
            V_ch = mdot_ch / (rho * A_ch);
            Re = rho * V_ch * D_h / mu;

            % Nusselt number for rectangular channel - developing flow
            alpha = min(w, h) / max(w, h);
            % Fully developed Nu for uniform heat flux (rectangular)
            % Shah & London correlation
            Nu_fd = 8.235 * (1 - 2.0421*alpha + 3.0853*alpha^2 - ...
                    2.4765*alpha^3 + 1.0578*alpha^4 - 0.1861*alpha^5);

            if Re < 2300
                x_star = L / (D_h * max(Re, 1) * Pr);
                x_star = max(x_star, 1e-8);
                Nu_dev = 0.664 * sqrt(1/x_star) * (1 + 3.65 * sqrt(x_star));
                Nu = (Nu_fd^3 + Nu_dev^3)^(1/3);
            else
                % Gnielinski for turbulent
                f = 0.079 * Re^(-0.25);
                Nu = (f/8) * (Re - 1000) * Pr / ...
                    (1 + 12.7 * sqrt(f/8) * (Pr^(2/3) - 1));
                Nu = max(Nu, Nu_fd);
            end

            h_conv = Nu * k / D_h;

            % --- Fin efficiency for channel walls ---
            % Channel walls act as fins of height h/2 (half the depth,
            % heat from both sides)
            t_wall = obj.wallThickness;
            m_param = sqrt(2 * h_conv / (obj.kPlate * t_wall));
            eta_fin = tanh(m_param * h) / (m_param * h);

            % Wetted areas per channel
            A_base = w * L;                    % channel base
            A_walls = 2 * h * L;              % two side walls per channel
            A_eff_ch = A_base + eta_fin * A_walls;
            A_eff_total = N * A_eff_ch;

            % Convective resistance
            R_conv = 1 / (h_conv * A_eff_total);

            % Base conduction resistance (from heat source to channel base)
            % Assume base thickness between heat source and channel bottoms
            t_base = max(0.5e-3, (obj.plateWidth - N * (w + t_wall)) / 2);
            R_base = t_base / (obj.kPlate * obj.plateWidth * obj.plateLength);

            R_total = R_conv + R_base;

            % Fluid temperature rise
            T_out = Tin + obj.heatLoad / (abs(mdot) * cp);
            T_fluid_avg = (Tin + T_out) / 2;

            % Heat transfer
            if hasTw
                Q = (tp.wallTemp - T_fluid_avg) / R_total;
            else
                % Use heat load directly if wall temp unknown
                Q = obj.heatLoad;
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
            s.plateWidth    = obj.plateWidth;
            s.plateLength   = obj.plateLength;
            s.channelWidth  = obj.channelWidth;
            s.channelDepth  = obj.channelDepth;
            s.numChannels   = obj.numChannels;
            s.wallThickness = obj.wallThickness;
            s.kPlate        = obj.kPlate;
            s.heatLoad      = obj.heatLoad;
        end

        function restoreFromStruct(obj, s)
            if isfield(s, 'plateWidth'),    obj.plateWidth    = s.plateWidth;    end
            if isfield(s, 'plateLength'),   obj.plateLength   = s.plateLength;   end
            if isfield(s, 'channelWidth'),  obj.channelWidth  = s.channelWidth;  end
            if isfield(s, 'channelDepth'),  obj.channelDepth  = s.channelDepth;  end
            if isfield(s, 'numChannels'),   obj.numChannels   = s.numChannels;   end
            if isfield(s, 'wallThickness'), obj.wallThickness = s.wallThickness; end
            if isfield(s, 'kPlate'),        obj.kPlate        = s.kPlate;        end
            if isfield(s, 'heatLoad'),      obj.heatLoad      = s.heatLoad;     end
        end

        function desc = describe(obj)
            desc = sprintf('ColdPlate: %dx channels (%.1fmm x %.1fmm), %.0fW, plate %.0fx%.0f mm', ...
                obj.numChannels, obj.channelWidth*1000, obj.channelDepth*1000, ...
                obj.heatLoad, obj.plateWidth*1000, obj.plateLength*1000);
        end
    end

    methods (Static)
        function obj = fromStruct(s)
            obj = ComponentBase.fromStruct(s);
        end
    end
end
