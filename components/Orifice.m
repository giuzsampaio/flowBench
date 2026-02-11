classdef Orifice < ComponentBase
    % ORIFICE  Single-obstruction orifice plate.
    %
    %   Models the pressure drop across an orifice plate using the ISO 5167
    %   discharge-coefficient approach.  The Reader-Harris/Gallagher (RHG)
    %   equation is used for sharp-edged orifices; thick orifices use a
    %   modified correlation.
    %
    %   Supported shapes: 'circular', 'rectangular', 'hexagonal'.
    %   For non-circular shapes the hydraulic diameter of the bore is used
    %   in place of the geometric diameter.
    %
    %   Example:
    %       o = Orifice();
    %       o.diameter     = 0.025;   % 25 mm bore
    %       o.pipeDiameter = 0.050;   % 50 mm pipe
    %       dP = o.computePressureDrop(0.3, fluid, 101325, 300);
    %
    %   References:
    %       ISO 5167-2:2003, "Measurement of fluid flow by means of
    %         pressure differential devices", Part 2: Orifice plates.
    %       Reader-Harris, M.J. and Gallagher, J.E., "The effect of
    %         Reynolds number on orifice plates", FLOMEKO, 1998.
    %       Miller, R.W., "Flow Measurement Engineering Handbook", 3rd ed.
    %
    %   See also ComponentBase, Bend, AreaChange, Valve.

    % -----------------------------------------------------------------
    %  Properties
    % -----------------------------------------------------------------
    properties
        shape         (1,:) char   = 'circular'  % 'circular','rectangular','hexagonal'
        diameter      (1,1) double = 0.025       % Orifice bore diameter [m]
        pipeDiameter  (1,1) double = 0.050       % Upstream pipe diameter [m]
        isSharpEdged  (1,1) logical = true        % true = knife-edge (ISO 5167)
        thickness     (1,1) double = 0.003       % Plate thickness [m]
    end

    properties (Dependent, SetAccess = private)
        beta          % Bore ratio d/D  [-]
        areaOrifice   % Bore area [m^2]
        areaPipe      % Pipe area [m^2]
    end

    % -----------------------------------------------------------------
    %  Constructor
    % -----------------------------------------------------------------
    methods
        function obj = Orifice()
            obj.type     = 'Orifice';
            obj.category = 'Resistive';
            obj.numPorts = 2;
            obj.portPositions = [0 0; 1 0];
        end
    end

    % -----------------------------------------------------------------
    %  Dependent get methods
    % -----------------------------------------------------------------
    methods
        function b = get.beta(obj)
            b = obj.diameter / obj.pipeDiameter;
        end

        function A = get.areaOrifice(obj)
            switch lower(obj.shape)
                case 'circular'
                    A = pi / 4 * obj.diameter^2;
                case 'rectangular'
                    % Treat diameter as side length of equivalent square
                    A = obj.diameter^2;
                case 'hexagonal'
                    % Regular hexagon with "diameter" = flat-to-flat distance
                    A = (3 * sqrt(3) / 8) * obj.diameter^2;
                otherwise
                    A = pi / 4 * obj.diameter^2;
            end
        end

        function A = get.areaPipe(obj)
            A = pi / 4 * obj.pipeDiameter^2;
        end
    end

    % -----------------------------------------------------------------
    %  Core interface
    % -----------------------------------------------------------------
    methods
        function dP = computePressureDrop(obj, mdot, fluid, P, T)
            % COMPUTEPRESSUREDROP  Pressure loss across the orifice [Pa].
            %
            %   Uses ISO 5167 methodology:
            %     dP = (mdot / (Cd * epsilon * A_orifice))^2 / (2 * rho)
            %   simplified for incompressible / low-Mach flow (epsilon ~ 1).

            rho = fluid.density(P, T);
            mu  = fluid.viscosity(T);

            D  = obj.pipeDiameter;
            d  = obj.diameter;
            A_pipe    = obj.areaPipe;
            A_orifice = obj.areaOrifice;
            bet = obj.beta;

            % Reynolds number based on pipe diameter
            Re_D = 4 * abs(mdot) / (pi * D * mu);

            % Discharge coefficient
            if obj.isSharpEdged
                Cd = Orifice.readerHarrisGallagher(bet, Re_D, D);
            else
                Cd = Orifice.thickOrifice(bet, Re_D, obj.thickness, d);
            end

            % Expansibility factor (set to 1 for incompressible)
            % For compressible flow: epsilon = f(dP/P, beta, gamma)
            % First estimate with epsilon = 1, then iterate if needed
            epsilon = 1.0;

            % Apply user correlation override
            if ~isempty(obj.userCorrelation) && isobject(obj.userCorrelation)
                Cd = obj.userCorrelation.evaluate(Re_D);
            end

            % --- K-factor approach (Miller) ---
            %   K = ((1 - beta^4) / (Cd * beta^2))^2 - (1 - beta^4)
            %   This is the permanent pressure loss coefficient referenced
            %   to the pipe velocity.
            %
            %   Alternatively, total pressure drop across the orifice:
            %   dP_total = (1 - beta^4) * dP_differential
            %   where dP_differential = mdot^2 / (2 * rho * (Cd * epsilon * A_orifice)^2)

            % Differential pressure (recoverable + permanent)
            dP_diff = mdot^2 / (2 * rho * (Cd * epsilon * A_orifice)^2);

            % Permanent pressure loss (Idelchik / ISO):
            %   dP_permanent = dP_diff * (1 - beta^4)  ... but more accurately:
            %   K_permanent  = ( (1-beta^2) / (Cd * beta^2) )^2 - (1-beta^2)^2
            %
            %   Use the simplified permanent-loss model:
            %   sigma = A_orifice / A_pipe = beta^2  (for circular)
            %   K_perm = (1/Cd - 1)^2 + (1 - 1/sigma^2) ... approximated by:
            %
            %   For a thin sharp-edge orifice (Idelchik eq. 4-8):
            %   K = (1/(Cd * sigma) - 1)^2   referenced to pipe velocity
            %   where sigma = A_orifice / A_pipe

            sigma_area = A_orifice / A_pipe;
            K_total = (1 / (Cd * sigma_area) - 1)^2;

            % Pressure drop referenced to pipe velocity
            V_pipe = abs(mdot) / (rho * A_pipe);
            dP = K_total * 0.5 * rho * V_pipe^2;

            dP = dP * sign(mdot + eps);
        end

        function Q = computeHeatTransfer(obj, mdot, fluid, Tin)
            Q = obj.computeHeatTransferBase(mdot, fluid, Tin);
        end

        function [a, b] = getLinearizedCoefficients(obj, mdot, fluid, P, T)
            % GETLINEARIZEDCOEFFICIENTS  Analytical linearisation.
            %
            %   dP ~ K / (2*rho*A_pipe^2) * mdot^2  => quadratic

            rho = fluid.density(P, T);
            mu  = fluid.viscosity(T);
            D   = obj.pipeDiameter;
            A_pipe    = obj.areaPipe;
            A_orifice = obj.areaOrifice;
            bet = obj.beta;

            Re_D = 4 * abs(mdot) / (pi * D * mu);

            if obj.isSharpEdged
                Cd = Orifice.readerHarrisGallagher(bet, Re_D, D);
            else
                Cd = Orifice.thickOrifice(bet, Re_D, obj.thickness, obj.diameter);
            end

            if ~isempty(obj.userCorrelation) && isobject(obj.userCorrelation)
                Cd = obj.userCorrelation.evaluate(Re_D);
            end

            sigma_area = A_orifice / A_pipe;
            K_total = (1 / (Cd * sigma_area) - 1)^2;

            coeff = K_total / (2 * rho * A_pipe^2);
            dP0 = coeff * mdot * abs(mdot);
            a   = 2 * coeff * abs(mdot);
            b   = dP0 - a * mdot;
        end
    end

    % -----------------------------------------------------------------
    %  Serialization
    % -----------------------------------------------------------------
    methods
        function s = toStruct(obj)
            s = toStruct@ComponentBase(obj);
            s.shape        = obj.shape;
            s.diameter     = obj.diameter;
            s.pipeDiameter = obj.pipeDiameter;
            s.isSharpEdged = obj.isSharpEdged;
            s.thickness    = obj.thickness;
        end

        function restoreFromStruct(obj, s)
            if isfield(s, 'shape'),        obj.shape        = s.shape;        end
            if isfield(s, 'diameter'),     obj.diameter     = s.diameter;     end
            if isfield(s, 'pipeDiameter'), obj.pipeDiameter = s.pipeDiameter; end
            if isfield(s, 'isSharpEdged'), obj.isSharpEdged = s.isSharpEdged; end
            if isfield(s, 'thickness'),    obj.thickness    = s.thickness;    end
        end

        function desc = describe(obj)
            desc = sprintf('Orifice: %s %s, d=%.1f mm, D=%.1f mm, beta=%.3f', ...
                obj.shape, ...
                ternary(obj.isSharpEdged, 'sharp-edge', 'thick'), ...
                obj.diameter*1e3, obj.pipeDiameter*1e3, obj.beta);
        end
    end

    % -----------------------------------------------------------------
    %  Static correlations
    % -----------------------------------------------------------------
    methods (Static)
        function Cd = readerHarrisGallagher(beta, Re_D, D)
            % READERHARRISGALLAGHER  ISO 5167 / RHG discharge coefficient
            %   for a sharp-edged concentric orifice in a circular pipe.
            %
            %   Valid for:  0.1 <= beta <= 0.75,  Re_D >= 5000
            %              (extrapolated carefully outside these bounds)
            %
            %   Cd = C_inf + b_RHG / Re_D^n
            %   where C_inf and b_RHG are functions of beta.

            bet = max(0.05, min(beta, 0.80));
            Re  = max(Re_D, 100);   % guard against divide-by-zero

            % ISO 5167-2:2003 / Reader-Harris & Gallagher (1998)
            %   Cd = 0.5961 + 0.0261*beta^2 - 0.216*beta^8
            %        + 0.000521*(1e6*beta/Re)^0.7
            %        + (0.0188 + 0.0063*A_rgh) * beta^3.5 * (1e6/Re)^0.3
            %        + (0.043 + 0.080*exp(-10*L1) - 0.123*exp(-7*L1))
            %          * (1 - 0.11*A_rgh) * beta^4 / (1 - beta^4)
            %        - 0.031*(M2 - 0.8*M2^1.1) * beta^1.3
            %
            % For corner tappings: L1 = L2' = 0
            % Using L1 = 0 and L2' = 0 (D-D/2 tappings approximation
            %   with L1 = 1 and L2' = 0.47):

            % Tap distance parameters (D and D/2 tappings):
            L1  = 1.0;              % upstream tap: 1*D from orifice
            L2p = 0.47;             % downstream tap: D/2 from orifice

            % Upstream term A_rgh (surface roughness correction, set to 0
            % for smooth pipes)
            A_rgh = 0;

            % M2' parameter
            M2p = 2 * L2p / (1 - bet);

            % Main equation
            Cd = 0.5961 ...
                 + 0.0261 * bet^2 ...
                 - 0.216  * bet^8 ...
                 + 0.000521 * (1e6 * bet / Re)^0.7 ...
                 + (0.0188 + 0.0063 * A_rgh) * bet^3.5 * (1e6 / Re)^0.3 ...
                 + (0.043 + 0.080 * exp(-10 * L1) ...
                    - 0.123 * exp(-7 * L1)) ...
                   * (1 - 0.11 * A_rgh) * bet^4 / (1 - bet^4) ...
                 - 0.031 * (M2p - 0.8 * M2p^1.1) * bet^1.3;

            % Small-bore correction (D < 71.12 mm = 2.8 inch)
            if D < 0.07112
                Cd = Cd + 0.011 * (0.75 - bet) * (2.8 - D / 0.0254);
            end

            % Clamp to physical range
            Cd = max(0.35, min(Cd, 0.85));
        end

        function Cd = thickOrifice(beta, Re_D, t, d)
            % THICKORIFICE  Discharge coefficient for a thick orifice.
            %
            %   For t/d > 0.02 the orifice is no longer "thin" and the
            %   Cd is modified.  Uses the Lichtarowicz (1965) model:
            %
            %     Cd_thick = Cd_thin * (1 + alpha_t * (t/d))
            %   where alpha_t is a correction that accounts for the
            %   pressure recovery in the bore.

            % Start from the sharp-edge Cd (as baseline)
            Cd_thin = Orifice.readerHarrisGallagher(beta, Re_D, d / beta);

            tD = t / d;   % thickness-to-bore ratio

            if tD <= 0.02
                % Effectively thin: no correction
                Cd = Cd_thin;
            else
                % Lichtarowicz / Johansen model for long orifices:
                %   As t/d increases from 0 to ~2, Cd increases (pressure
                %   recovery in the bore) and then levels off to a
                %   pipe-flow Cd ~ 0.81-0.84 for very long bores.
                %
                %   Cd = Cd_thin + (0.83 - Cd_thin) * (1 - exp(-2.5*tD))
                Cd_long = 0.83;   % asymptotic value for L/d >> 1
                Cd = Cd_thin + (Cd_long - Cd_thin) * (1 - exp(-2.5 * tD));
            end

            Cd = max(0.35, min(Cd, 0.90));
        end

        function obj = fromStruct(s)
            obj = ComponentBase.fromStruct(s);
        end
    end
end

% -----------------------------------------------------------------
%  Local utility
% -----------------------------------------------------------------
function out = ternary(cond, a, b)
    if cond
        out = a;
    else
        out = b;
    end
end
