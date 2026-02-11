classdef Fluid < handle
    % FLUID  Base class for all fluid property models in flowBench.
    %
    %   Fluid is a handle class that stores fundamental thermodynamic
    %   identifiers (name, molecular weight, critical‑point data) and
    %   exposes a uniform interface for computing transport and
    %   thermodynamic properties at a given state (P, T).
    %
    %   Default implementations assume a calorically‑perfect ideal gas so
    %   that the class is usable on its own for quick estimates.  Subclasses
    %   (IdealGas, RealGas, IncompressibleLiquid) override these methods
    %   with higher‑fidelity models.
    %
    %   Construction
    %   ------------
    %   f = Fluid('Name','Air', 'MolecularWeight',28.97, ...
    %             'CriticalT',132.5, 'CriticalP',3.77e6, ...
    %             'CriticalRho',313.3);
    %
    %   All parameters are specified as name‑value pairs.

    % ---------------------------------------------------------------------
    %  Properties
    % ---------------------------------------------------------------------
    properties (SetAccess = protected)
        name            char    = ''        % Human‑readable fluid name
        molecularWeight double  = 28.97     % g/mol  (default: air)
        criticalT       double  = 132.53    % K      critical temperature
        criticalP       double  = 3.771e6   % Pa     critical pressure
        criticalRho     double  = 313.3     % kg/m^3 critical density
    end

    properties (Dependent, SetAccess = private)
        specificGasConstant     % J/(kg*K)  R_specific = Ru / M
    end

    properties (Constant, Hidden)
        Ru = 8.314462618;   % J/(mol*K)  universal gas constant
        Tref = 298.15;      % K          reference temperature for enthalpy
    end

    % ---------------------------------------------------------------------
    %  Constructor
    % ---------------------------------------------------------------------
    methods
        function obj = Fluid(varargin)
            % FLUID  Construct a Fluid from name‑value pairs.
            if nargin == 0
                return
            end
            p = inputParser;
            p.CaseSensitive = false;
            addParameter(p, 'Name',            obj.name);
            addParameter(p, 'MolecularWeight', obj.molecularWeight);
            addParameter(p, 'CriticalT',       obj.criticalT);
            addParameter(p, 'CriticalP',       obj.criticalP);
            addParameter(p, 'CriticalRho',     obj.criticalRho);
            parse(p, varargin{:});
            obj.name            = p.Results.Name;
            obj.molecularWeight = p.Results.MolecularWeight;
            obj.criticalT       = p.Results.CriticalT;
            obj.criticalP       = p.Results.CriticalP;
            obj.criticalRho     = p.Results.CriticalRho;
        end
    end

    % ---------------------------------------------------------------------
    %  Dependent‑property get methods
    % ---------------------------------------------------------------------
    methods
        function R = get.specificGasConstant(obj)
            % R_specific = Ru / (M * 1e-3)  because M is in g/mol.
            R = obj.Ru / (obj.molecularWeight * 1e-3);
        end
    end

    % ---------------------------------------------------------------------
    %  Thermodynamic / transport property methods (virtual interface)
    %
    %  Default implementations are calorically‑perfect ideal gas with
    %  constant Cp = 1005 J/(kg*K) (air‑like) and simple power‑law
    %  transport.  Subclasses SHOULD override these.
    % ---------------------------------------------------------------------
    methods
        function rho = density(obj, P, T)
            % DENSITY  Ideal‑gas density  rho = P / (R_s * T)  [kg/m^3].
            rho = P ./ (obj.specificGasConstant .* T);
        end

        function mu = viscosity(obj, T)
            % VISCOSITY  Simple power‑law approximation  [Pa*s].
            %   mu = mu_ref * (T / T_ref)^0.7
            %   Defaults calibrated for air at 300 K.
            mu_ref = 1.846e-5;
            T_ref  = 300;
            mu = mu_ref .* (T ./ T_ref) .^ 0.7;
        end

        function cp = specificHeat(obj, ~, ~)
            % SPECIFICHEAT  Constant Cp for calorically‑perfect gas [J/(kg*K)].
            cp = 1005 * ones(size(0));   % scalar
        end

        function k = thermalConductivity(obj, T)
            % THERMALCONDUCTIVITY  Simple power‑law  [W/(m*K)].
            k_ref = 0.0263;
            T_ref = 300;
            k = k_ref .* (T ./ T_ref) .^ 0.7;
        end

        function h = enthalpy(obj, P, T)
            % ENTHALPY  Relative to Tref = 298.15 K  [J/kg].
            cp = obj.specificHeat(P, T);
            h  = cp .* (T - obj.Tref);
        end

        function pr = prandtl(obj, T)
            % PRANDTL  Pr = mu*Cp / k  [‑].
            mu = obj.viscosity(T);
            cp = obj.specificHeat([], T);
            k  = obj.thermalConductivity(T);
            pr = mu .* cp ./ k;
        end

        function gam = specificHeatRatio(obj, P, T)
            % SPECIFICHEATRATIO  gamma = Cp / Cv  [‑].
            cp  = obj.specificHeat(P, T);
            cv  = cp - obj.specificGasConstant;
            gam = cp ./ cv;
        end

        function a = speedOfSound(obj, P, T)
            % SPEEDOFSOUND  Ideal isentropic  a = sqrt(gamma * R_s * T) [m/s].
            gam = obj.specificHeatRatio(P, T);
            a   = sqrt(gam .* obj.specificGasConstant .* T);
        end
    end

    % ---------------------------------------------------------------------
    %  Utility
    % ---------------------------------------------------------------------
    methods
        function s = toStruct(obj)
            % TOSTRUCT  Export scalar properties to a plain struct.
            s.name            = obj.name;
            s.molecularWeight = obj.molecularWeight;
            s.criticalT       = obj.criticalT;
            s.criticalP       = obj.criticalP;
            s.criticalRho     = obj.criticalRho;
            s.specificGasConstant = obj.specificGasConstant;
        end

        function disp(obj)
            fprintf('  Fluid: %s\n', obj.name);
            fprintf('    M  = %.4f g/mol\n', obj.molecularWeight);
            fprintf('    Tc = %.2f K,  Pc = %.4g Pa,  rhoc = %.2f kg/m^3\n', ...
                obj.criticalT, obj.criticalP, obj.criticalRho);
            fprintf('    R  = %.4f J/(kg*K)\n', obj.specificGasConstant);
        end
    end
end
