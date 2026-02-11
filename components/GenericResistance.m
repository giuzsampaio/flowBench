classdef GenericResistance < ComponentBase
    % GENERICRESISTANCE  User-defined pressure drop correlation component.
    %
    %   Provides a flexible component where the pressure drop can be
    %   specified via multiple correlation types:
    %
    %     'K_factor'   — dP = K * 0.5 * rho * V^2
    %     'Cv'         — dP = rho * (Q/Cv)^2 / (2 * 1.156e-3)
    %     'polynomial' — dP = correlation.evaluate(mdot)
    %     'table'      — dP = correlation.evaluate(mdot)
    %     'formula'    — dP = correlation.evaluate(mdot)
    %
    %   The Cv (flow coefficient) method uses the ISA/IEC convention:
    %     Q = Cv * sqrt(dP / (rho / rho_water))
    %   where rho_water = 999.0 kg/m^3, with Cv in US gallons/min/psi^0.5.
    %   The conversion constant 1.156e-3 converts to SI units.
    %
    %   Port convention:
    %     Port 1 — inlet  [0, 0]
    %     Port 2 — outlet [1, 0]
    %
    %   Example:
    %       gr = GenericResistance();
    %       gr.correlationType = 'K_factor';
    %       gr.K = 2.5;
    %       gr.diameter = 0.05;
    %       dP = gr.computePressureDrop(0.5, fluid, 101325, 300);
    %
    %       gr2 = GenericResistance();
    %       gr2.correlationType = 'Cv';
    %       gr2.Cv = 10.0;
    %       gr2.diameter = 0.025;
    %       dP = gr2.computePressureDrop(0.5, fluid, 101325, 300);
    %
    %   See also ComponentBase, Bend, GenericNode.

    % -----------------------------------------------------------------
    %  Properties
    % -----------------------------------------------------------------
    properties
        correlationType (1,:) char   = 'K_factor'  % 'K_factor','Cv','polynomial','table','formula'
        K               (1,1) double = 1.0         % Loss coefficient [-]
        Cv              (1,1) double = 10.0        % Flow coefficient [gpm/psi^0.5]
        correlation                                 % Correlation object (for polynomial/table/formula)
        diameter        (1,1) double = 0.05        % Internal diameter [m]
        referenceArea   (1,1) double = NaN         % Reference area [m^2] (NaN = use diameter)
    end

    properties (Dependent, SetAccess = private)
        area    % Flow cross-section area [m^2]
    end

    properties (Constant, Hidden)
        % Cv conversion constant (SI):
        %   Q [m^3/s] = Cv * 6.3083e-5 * sqrt(dP [Pa] / (rho/999))
        %   => dP = rho * (Q / (Cv * 6.3083e-5))^2 / 999
        %   Simplified: dP = rho * Q^2 / (Cv^2 * 1.156e-3 * 2)
        %
        % Actually the ISA relation is:
        %   Q [USgpm] = Cv * sqrt(dP [psi] / SG)
        %   Converting: 1 USgpm = 6.30902e-5 m^3/s, 1 psi = 6894.76 Pa
        %   => Q [m^3/s] = Cv * 6.30902e-5 * sqrt(dP / 6894.76 / SG)
        %   => dP = (Q / (Cv * 6.30902e-5))^2 * 6894.76 * SG
        %   where SG = rho / 999
        Cv_SI_factor = 6.30902e-5   % m^3/s per US gpm
        psi_to_Pa    = 6894.76      % Pa per psi
        rho_water    = 999.0        % kg/m^3 reference density for SG
    end

    % -----------------------------------------------------------------
    %  Constructor
    % -----------------------------------------------------------------
    methods
        function obj = GenericResistance()
            obj.type          = 'GenericResistance';
            obj.category      = 'Advanced';
            obj.numPorts      = 2;
            obj.portPositions = [0 0; 1 0];
            obj.correlation   = [];
        end
    end

    % -----------------------------------------------------------------
    %  Dependent get methods
    % -----------------------------------------------------------------
    methods
        function A = get.area(obj)
            if ~isnan(obj.referenceArea) && obj.referenceArea > 0
                A = obj.referenceArea;
            else
                A = pi / 4 * obj.diameter^2;
            end
        end
    end

    % -----------------------------------------------------------------
    %  Core interface
    % -----------------------------------------------------------------
    methods
        function dP = computePressureDrop(obj, mdot, fluid, P, T)
            % COMPUTEPRESSUREDROP  Pressure drop using selected correlation [Pa].
            %
            %   The method dispatches to the appropriate model based on
            %   obj.correlationType.

            rho = fluid.density(P, T);
            A   = obj.area;
            V   = mdot / (rho * A);
            Q_vol = abs(mdot) / rho;  % volumetric flow [m^3/s]

            switch obj.correlationType
                case 'K_factor'
                    % dP = K * 0.5 * rho * V^2
                    K_val = obj.K;

                    % Apply user correlation override if present
                    if ~isempty(obj.userCorrelation) && isobject(obj.userCorrelation)
                        Re = obj.reynoldsNumber(mdot, obj.diameter, fluid.viscosity(T));
                        K_val = obj.userCorrelation.evaluate(Re);
                    end

                    dP = K_val * 0.5 * rho * V^2;
                    dP = dP * sign(mdot + eps);

                case 'Cv'
                    % ISA/IEC Cv correlation
                    %   Q [USgpm] = Cv * sqrt(dP [psi] / SG)
                    %   => dP [Pa] = SG * psi_to_Pa * (Q_gpm / Cv)^2
                    %   where Q_gpm = Q_vol / Cv_SI_factor

                    SG = rho / obj.rho_water;
                    Q_gpm = Q_vol / obj.Cv_SI_factor;
                    Cv_val = max(obj.Cv, 1e-10);

                    dP = SG * obj.psi_to_Pa * (Q_gpm / Cv_val)^2;
                    dP = dP * sign(mdot + eps);

                case {'polynomial', 'table', 'formula'}
                    % User-defined correlation: dP = correlation.evaluate(mdot)
                    if ~isempty(obj.correlation) && isobject(obj.correlation)
                        dP = obj.correlation.evaluate(abs(mdot));
                        dP = dP * sign(mdot + eps);
                    else
                        % Fallback: treat as K=1 resistance
                        dP = 0.5 * rho * V^2;
                        dP = dP * sign(mdot + eps);
                        warning('GenericResistance:NoCorrelation', ...
                            'No correlation object set for type ''%s''. Using K=1.', ...
                            obj.correlationType);
                    end

                otherwise
                    error('GenericResistance:UnknownType', ...
                        'Unknown correlationType: ''%s''', obj.correlationType);
            end
        end

        function Q = computeHeatTransfer(obj, mdot, fluid, Tin)
            % COMPUTEHEATTRANSFER  Heat transfer through walls [W].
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
    end

    % -----------------------------------------------------------------
    %  Serialization
    % -----------------------------------------------------------------
    methods
        function s = toStruct(obj)
            s = toStruct@ComponentBase(obj);
            s.correlationType = obj.correlationType;
            s.K               = obj.K;
            s.Cv              = obj.Cv;
            s.diameter        = obj.diameter;
            s.referenceArea   = obj.referenceArea;

            if ~isempty(obj.correlation) && isobject(obj.correlation)
                s.correlation = obj.correlation.toStruct();
            else
                s.correlation = [];
            end
        end

        function restoreFromStruct(obj, s)
            if isfield(s, 'correlationType'), obj.correlationType = s.correlationType; end
            if isfield(s, 'K'),               obj.K               = s.K;               end
            if isfield(s, 'Cv'),              obj.Cv              = s.Cv;              end
            if isfield(s, 'diameter'),        obj.diameter        = s.diameter;        end
            if isfield(s, 'referenceArea'),   obj.referenceArea   = s.referenceArea;   end

            if isfield(s, 'correlation') && isstruct(s.correlation)
                obj.correlation = Correlation.fromStruct(s.correlation);
            end
        end

        function desc = describe(obj)
            switch obj.correlationType
                case 'K_factor'
                    detail = sprintf('K=%.2f', obj.K);
                case 'Cv'
                    detail = sprintf('Cv=%.2f', obj.Cv);
                otherwise
                    detail = obj.correlationType;
            end
            desc = sprintf('GenericResistance: %s, D=%.1f mm', ...
                detail, obj.diameter * 1000);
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
