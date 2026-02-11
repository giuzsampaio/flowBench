classdef InletExhaustScreen < ComponentBase
    % INLETEXHAUSTSCREEN  Combined inlet or exhaust opening with screen.
    %
    %   Models a system inlet or exhaust opening fitted with a protective
    %   wire screen.  The total loss is the sum of the entry/exit loss
    %   and the screen loss applied in series.
    %
    %   K_total = K_inlet_or_exhaust + K_screen
    %
    %   Entry types:
    %     'straight'  - sharp-edged inlet (K ~ 0.5)
    %     'bellmouth'  - well-rounded inlet (K ~ 0.03-0.05)
    %
    %   Exhaust: K_exit = 1.0 (velocity head lost to plenum)
    %
    %   Screen loss uses the Idelchik model:
    %     K_screen = kS * (1/porosity^2 - 1)
    %
    %   References:
    %       Idelchik, I.E., "Handbook of Hydraulic Resistance", 3rd ed.,
    %           Diagrams 3-1 (entries), 11-1 (exits), 8-1 (screens).
    %       Miller, D.S., "Internal Flow Systems", 2nd ed.
    %
    %   See also ComponentBase, Screen, Inlet, Exhaust.

    % -----------------------------------------------------------------
    %  Properties
    % -----------------------------------------------------------------
    properties
        entryType       (1,:) char   = 'inlet'      % 'inlet' or 'exhaust'
        inletStyle      (1,:) char   = 'straight'    % 'straight' or 'bellmouth'
        screenPorosity  (1,1) double = 0.60          % Screen open-area ratio (0-1)
        diameter        (1,1) double = 0.10          % Opening diameter [m]
        screenWireDiam  (1,1) double = 0.5e-3        % Screen wire diameter [m]
    end

    properties (Dependent, SetAccess = private)
        area            % Opening cross-section area [m^2]
    end

    % -----------------------------------------------------------------
    %  Constructor
    % -----------------------------------------------------------------
    methods
        function obj = InletExhaustScreen()
            obj.type     = 'InletExhaustScreen';
            obj.category = 'Boundary';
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
            % COMPUTEPRESSUREDROP  Pressure loss through inlet/exhaust + screen [Pa].

            rho = fluid.density(P, T);
            mu  = fluid.viscosity(T);
            A   = obj.area;
            V   = mdot / (rho * A);

            % --- Inlet or exhaust loss ---
            if strcmpi(obj.entryType, 'inlet')
                switch lower(obj.inletStyle)
                    case 'bellmouth'
                        % Well-rounded bellmouth entry
                        % K depends on radius ratio r/D
                        % For r/D >= 0.15: K ~ 0.03-0.04
                        K_entry = 0.04;
                    case 'straight'
                        % Sharp-edged inlet (flush with wall)
                        K_entry = 0.50;
                    otherwise
                        K_entry = 0.50;
                end
            else
                % Exhaust to atmosphere/plenum
                % All kinetic energy is lost
                K_entry = 1.0;
            end

            % --- Screen loss ---
            beta = obj.screenPorosity;
            beta = max(beta, 0.05);  % prevent division by zero

            % Wire Reynolds number for screen coefficient
            Re_wire = rho * abs(V) * obj.screenWireDiam / mu;

            % kScreen coefficient (Idelchik)
            kS = InletExhaustScreen.kScreenCoeff(Re_wire);

            K_screen = kS * (1 / beta^2 - 1);

            % --- Total K ---
            K_total = K_entry + K_screen;

            % Apply user correlation override if present
            if ~isempty(obj.userCorrelation) && isobject(obj.userCorrelation)
                Re = 4 * abs(mdot) / (pi * obj.diameter * mu);
                K_total = obj.userCorrelation.evaluate(Re);
            end

            dP = K_total * 0.5 * rho * V^2;

            % Sign convention
            dP = dP * sign(mdot + eps);
        end

        function Q = computeHeatTransfer(obj, mdot, fluid, Tin)
            % COMPUTEHEATTRANSFER  Heat transfer at inlet/exhaust [W].
            %
            %   Boundary openings typically have no heat transfer
            %   unless thermalProps are explicitly set.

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
            s.entryType      = obj.entryType;
            s.inletStyle     = obj.inletStyle;
            s.screenPorosity = obj.screenPorosity;
            s.diameter       = obj.diameter;
            s.screenWireDiam = obj.screenWireDiam;
        end

        function restoreFromStruct(obj, s)
            if isfield(s, 'entryType'),      obj.entryType      = s.entryType;      end
            if isfield(s, 'inletStyle'),     obj.inletStyle     = s.inletStyle;     end
            if isfield(s, 'screenPorosity'), obj.screenPorosity = s.screenPorosity; end
            if isfield(s, 'diameter'),       obj.diameter       = s.diameter;       end
            if isfield(s, 'screenWireDiam'), obj.screenWireDiam = s.screenWireDiam; end
        end

        function desc = describe(obj)
            desc = sprintf('InletExhaustScreen: %s (%s), porosity=%.2f, D=%.0f mm', ...
                obj.entryType, obj.inletStyle, obj.screenPorosity, ...
                obj.diameter*1000);
        end
    end

    % -----------------------------------------------------------------
    %  Static methods
    % -----------------------------------------------------------------
    methods (Static)
        function kS = kScreenCoeff(Re_wire)
            % KSCREENCOEFF  Screen drag coefficient vs wire Reynolds number.
            %
            %   Same Idelchik data as used in Screen component.

            Re_data = [0.1,   1,   5,   10,  20,   40,  100,  400, 1000, 5000];
            kS_data = [70.0, 7.0, 3.2, 2.1, 1.65, 1.5, 1.3, 1.0,  1.0,  1.0];

            if Re_wire <= 0
                kS = kS_data(1);
            elseif Re_wire >= Re_data(end)
                kS = 1.0;
            else
                kS = interp1(log10(Re_data), kS_data, log10(Re_wire), 'pchip');
            end
        end

        function obj = fromStruct(s)
            obj = ComponentBase.fromStruct(s);
        end
    end
end
