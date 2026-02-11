classdef HeatExchanger < ComponentBase
    % HEATEXCHANGER  Effectiveness-NTU heat exchanger model.
    %
    %   Models heat exchangers using the effectiveness-NTU method for
    %   counterflow, parallel flow, crossflow, and shell-and-tube
    %   configurations.
    %
    %   NTU = UA / Cmin
    %   Cr  = Cmin / Cmax
    %
    %   Effectiveness correlations:
    %     Counterflow:  eps = (1-exp(-NTU*(1-Cr)))/(1-Cr*exp(-NTU*(1-Cr)))
    %     Parallel:     eps = (1-exp(-NTU*(1+Cr)))/(1+Cr)
    %     Crossflow:    eps = 1-exp((NTU^0.22/Cr)*(exp(-Cr*NTU^0.78)-1))
    %     Shell&tube:   eps_1shell with TEMA correction
    %
    %   Q = eps * Cmin * (T_hot_in - T_cold_in)
    %
    %   References:
    %       Incropera, F.P. and DeWitt, D.P., "Fundamentals of Heat and
    %           Mass Transfer", 7th ed., Chapters 11.
    %       Kays, W.M. and London, A.L., "Compact Heat Exchangers", 3rd ed.
    %       Shah, R.K. and Sekulic, D.P., "Fundamentals of Heat Exchanger
    %           Design", 2003.
    %
    %   See also ComponentBase, HeatSink, ColdPlate.

    % -----------------------------------------------------------------
    %  Properties
    % -----------------------------------------------------------------
    properties
        hxType           (1,:) char   = 'counterflow'  % 'counterflow','parallelflow','crossflow','shell_and_tube'
        UA               (1,1) double = 500             % Overall conductance [W/K]
        Cmin_fluid       (1,:) char   = 'cold'          % Which fluid has Cmin: 'hot' or 'cold'
        flowArrangement  (1,:) char   = 'single_pass'   % Flow arrangement description
        hotInletT        (1,1) double = 373.15          % Hot-side inlet temperature [K]
        coldInletT       (1,1) double = 293.15          % Cold-side inlet temperature [K]
        hotMdot          (1,1) double = 0.5             % Hot-side mass flow rate [kg/s]
        coldMdot         (1,1) double = 0.5             % Cold-side mass flow rate [kg/s]
        hotCp            (1,1) double = 4180            % Hot-side specific heat [J/(kg*K)]
        coldCp           (1,1) double = 1005            % Cold-side specific heat [J/(kg*K)]
        passageDh        (1,1) double = 0.01            % Hydraulic diameter of flow passage [m]
        passageLength    (1,1) double = 0.5             % Flow passage length [m]
        passageArea      (1,1) double = 1e-3            % Flow passage cross-section area [m^2]
        roughness        (1,1) double = 1.5e-6          % Passage wall roughness [m]
    end

    properties (Dependent, SetAccess = private)
        Cmin         % Minimum heat capacity rate [W/K]
        Cmax         % Maximum heat capacity rate [W/K]
        Cr           % Capacity ratio Cmin/Cmax
        NTU          % Number of transfer units
        effectiveness % Heat exchanger effectiveness
    end

    % -----------------------------------------------------------------
    %  Constructor
    % -----------------------------------------------------------------
    methods
        function obj = HeatExchanger()
            obj.type     = 'HeatExchanger';
            obj.category = 'Advanced';
            obj.numPorts = 2;
            obj.portPositions = [0 0; 1 0];
        end
    end

    % -----------------------------------------------------------------
    %  Dependent get methods
    % -----------------------------------------------------------------
    methods
        function C = get.Cmin(obj)
            C_hot  = obj.hotMdot * obj.hotCp;
            C_cold = obj.coldMdot * obj.coldCp;
            C = min(abs(C_hot), abs(C_cold));
        end

        function C = get.Cmax(obj)
            C_hot  = obj.hotMdot * obj.hotCp;
            C_cold = obj.coldMdot * obj.coldCp;
            C = max(abs(C_hot), abs(C_cold));
        end

        function r = get.Cr(obj)
            if obj.Cmax > 0
                r = obj.Cmin / obj.Cmax;
            else
                r = 0;
            end
        end

        function n = get.NTU(obj)
            if obj.Cmin > 0
                n = obj.UA / obj.Cmin;
            else
                n = 0;
            end
        end

        function eps = get.effectiveness(obj)
            eps = HeatExchanger.computeEffectiveness(obj.hxType, obj.NTU, obj.Cr);
        end
    end

    % -----------------------------------------------------------------
    %  Core interface
    % -----------------------------------------------------------------
    methods
        function dP = computePressureDrop(obj, mdot, fluid, P, T)
            % COMPUTEPRESSUREDROP  Pressure loss on one side of HX [Pa].
            %
            %   Models friction in the internal passages of the heat
            %   exchanger on the side that mdot flows through.

            rho = fluid.density(P, T);
            mu  = fluid.viscosity(T);
            D_h = obj.passageDh;
            A   = obj.passageArea;
            L   = obj.passageLength;
            V   = mdot / (rho * A);
            Re  = rho * abs(V) * D_h / mu;
            eD  = obj.roughness / D_h;

            % Friction factor (Churchill 1977)
            f = obj.frictionFactor(Re, eD);

            % Core friction
            dP_friction = f * (L / D_h) * 0.5 * rho * V^2;

            % Entrance and exit losses (Kays & London approximation)
            K_entrance = 0.5;
            K_exit     = 1.0;
            dP_entrance = K_entrance * 0.5 * rho * V^2;
            dP_exit     = K_exit * 0.5 * rho * V^2;

            dP = dP_friction + dP_entrance + dP_exit;

            % Apply user correlation override if present
            if ~isempty(obj.userCorrelation) && isobject(obj.userCorrelation)
                dP = obj.userCorrelation.evaluate(abs(mdot));
            end

            % Sign convention
            dP = dP * sign(mdot + eps);
        end

        function Q = computeHeatTransfer(obj, mdot, fluid, Tin)
            % COMPUTEHEATTRANSFER  Heat exchange rate [W].
            %
            %   Uses the effectiveness-NTU method.
            %   Positive Q means heat added to the cold-side fluid.

            % Update the appropriate mass flow rate
            if strcmpi(obj.Cmin_fluid, 'cold')
                cp_flow = fluid.specificHeat([], Tin);
                C_flow = abs(mdot) * cp_flow;
                C_hot  = obj.hotMdot * obj.hotCp;
                C_cold = C_flow;
            else
                cp_flow = fluid.specificHeat([], Tin);
                C_flow = abs(mdot) * cp_flow;
                C_hot  = C_flow;
                C_cold = obj.coldMdot * obj.coldCp;
            end

            C_min = min(C_hot, C_cold);
            C_max = max(C_hot, C_cold);

            if C_min <= 0
                Q = 0;
                return;
            end

            Cr_local  = C_min / C_max;
            NTU_local = obj.UA / C_min;

            eps_val = HeatExchanger.computeEffectiveness(obj.hxType, NTU_local, Cr_local);

            Q_max = C_min * (obj.hotInletT - obj.coldInletT);
            Q = eps_val * Q_max;

            % Sign: positive Q for heat added to cold side
            % If this flow is the hot side, heat is removed (Q negative)
            if strcmpi(obj.Cmin_fluid, 'hot') || ...
               (~strcmpi(obj.Cmin_fluid, 'hot') && Tin > obj.coldInletT)
                % Check if this flow is hot side
                if Tin >= obj.hotInletT * 0.9
                    Q = -Q;  % heat removed from hot side
                end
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
            s.hxType          = obj.hxType;
            s.UA              = obj.UA;
            s.Cmin_fluid      = obj.Cmin_fluid;
            s.flowArrangement = obj.flowArrangement;
            s.hotInletT       = obj.hotInletT;
            s.coldInletT      = obj.coldInletT;
            s.hotMdot         = obj.hotMdot;
            s.coldMdot        = obj.coldMdot;
            s.hotCp           = obj.hotCp;
            s.coldCp          = obj.coldCp;
            s.passageDh       = obj.passageDh;
            s.passageLength   = obj.passageLength;
            s.passageArea     = obj.passageArea;
            s.roughness       = obj.roughness;
        end

        function restoreFromStruct(obj, s)
            if isfield(s, 'hxType'),          obj.hxType          = s.hxType;          end
            if isfield(s, 'UA'),              obj.UA              = s.UA;              end
            if isfield(s, 'Cmin_fluid'),      obj.Cmin_fluid      = s.Cmin_fluid;      end
            if isfield(s, 'flowArrangement'), obj.flowArrangement = s.flowArrangement; end
            if isfield(s, 'hotInletT'),       obj.hotInletT       = s.hotInletT;       end
            if isfield(s, 'coldInletT'),      obj.coldInletT      = s.coldInletT;      end
            if isfield(s, 'hotMdot'),         obj.hotMdot         = s.hotMdot;         end
            if isfield(s, 'coldMdot'),        obj.coldMdot        = s.coldMdot;        end
            if isfield(s, 'hotCp'),           obj.hotCp           = s.hotCp;           end
            if isfield(s, 'coldCp'),          obj.coldCp          = s.coldCp;          end
            if isfield(s, 'passageDh'),       obj.passageDh       = s.passageDh;       end
            if isfield(s, 'passageLength'),   obj.passageLength   = s.passageLength;   end
            if isfield(s, 'passageArea'),     obj.passageArea     = s.passageArea;     end
            if isfield(s, 'roughness'),       obj.roughness       = s.roughness;       end
        end

        function desc = describe(obj)
            desc = sprintf('HeatExchanger: %s, UA=%.1f W/K, eps=%.3f, NTU=%.2f', ...
                obj.hxType, obj.UA, obj.effectiveness, obj.NTU);
        end
    end

    % -----------------------------------------------------------------
    %  Static methods
    % -----------------------------------------------------------------
    methods (Static)
        function eps = computeEffectiveness(hxType, NTU, Cr)
            % COMPUTEEFFECTIVENESS  Effectiveness from NTU and Cr.

            if NTU <= 0
                eps = 0;
                return;
            end

            switch lower(hxType)
                case 'counterflow'
                    if abs(Cr - 1) < 1e-10
                        % Special case Cr = 1
                        eps = NTU / (1 + NTU);
                    else
                        eps = (1 - exp(-NTU * (1 - Cr))) / ...
                              (1 - Cr * exp(-NTU * (1 - Cr)));
                    end

                case 'parallelflow'
                    eps = (1 - exp(-NTU * (1 + Cr))) / (1 + Cr);

                case 'crossflow'
                    % Both fluids unmixed (approximate, Eckert)
                    if Cr > 0
                        eps = 1 - exp((NTU^0.22 / Cr) * ...
                              (exp(-Cr * NTU^0.78) - 1));
                    else
                        eps = 1 - exp(-NTU);
                    end

                case 'shell_and_tube'
                    % 1-shell, 2n-tube passes (TEMA E-shell)
                    if abs(Cr - 1) < 1e-10
                        E = NTU * sqrt(2);
                        eps = 2 / (2 + sqrt(2) * (1 + exp(-E)) / (1 - exp(-E)));
                    else
                        E = NTU * sqrt(1 + Cr^2);
                        expE = exp(-E);
                        eps = 2 / (1 + Cr + sqrt(1 + Cr^2) * (1 + expE) / (1 - expE));
                    end
                    eps = max(eps, 0);

                otherwise
                    % Default to counterflow
                    if abs(Cr - 1) < 1e-10
                        eps = NTU / (1 + NTU);
                    else
                        eps = (1 - exp(-NTU * (1 - Cr))) / ...
                              (1 - Cr * exp(-NTU * (1 - Cr)));
                    end
            end

            eps = max(0, min(eps, 1));
        end

        function obj = fromStruct(s)
            obj = ComponentBase.fromStruct(s);
        end
    end
end
