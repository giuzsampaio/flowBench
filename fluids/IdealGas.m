classdef IdealGas < Fluid
    % IDEALGAS  Thermally‑perfect ideal‑gas model.
    %
    %   Extends Fluid with:
    %     * Ideal‑gas equation of state  rho = P / (R_s T)
    %     * Sutherland's law for viscosity
    %     * NASA‑style polynomial Cp(T) = sum( a_i T^i ), i = 0..4
    %     * Polynomial or Eucken thermal conductivity
    %     * Enthalpy from analytical Cp integral
    %     * Isentropic speed of sound  a = sqrt(gamma R_s T)
    %
    %   Construction
    %   ------------
    %   g = IdealGas('Name','Nitrogen', 'MolecularWeight',28.014, ...
    %                'CriticalT',126.2, 'CriticalP',3.39e6, ...
    %                'CriticalRho',313.3, ...
    %                'SutherlandMuRef',1.663e-5, ...
    %                'SutherlandTRef',273.15, ...
    %                'SutherlandS',106.67, ...
    %                'CpCoeffs',[1.05e3 -0.365 8.5e-4 -3e-7 0], ...
    %                'KCoeffs',[3.919e-3 7.593e-5 0 0 0]);

    % -----------------------------------------------------------------
    %  Additional properties
    % -----------------------------------------------------------------
    properties (SetAccess = protected)
        sutherlandMuRef double = 1.716e-5   % Pa*s  reference viscosity
        sutherlandTRef  double = 273.15     % K     reference temperature
        sutherlandS     double = 110.4      % K     Sutherland constant

        % Cp(T) = cpCoeffs(1) + cpCoeffs(2)*T + cpCoeffs(3)*T^2
        %       + cpCoeffs(4)*T^3 + cpCoeffs(5)*T^4      [J/(kg*K)]
        cpCoeffs        double = [1.0045e3, -2.261e-2, 5.975e-5, ...
                                  -3.018e-8, 5.608e-12]

        % k(T) = kCoeffs(1) + kCoeffs(2)*T + kCoeffs(3)*T^2
        %      + kCoeffs(4)*T^3 + kCoeffs(5)*T^4          [W/(m*K)]
        % Default: fit for air 200‑1500 K
        kCoeffs         double = [-2.276e-3, 1.155e-4, -7.901e-8, ...
                                   4.117e-11, -7.439e-15]
    end

    % -----------------------------------------------------------------
    %  Constructor
    % -----------------------------------------------------------------
    methods
        function obj = IdealGas(varargin)
            % Parse Fluid‑level and IdealGas‑level name‑value pairs.
            %
            % Strategy: pull out the IdealGas‑specific keys, pass the
            % rest to the Fluid super‑constructor.

            fluidKeys = {'Name','MolecularWeight','CriticalT', ...
                         'CriticalP','CriticalRho'};
            gasKeys   = {'SutherlandMuRef','SutherlandTRef', ...
                         'SutherlandS','CpCoeffs','KCoeffs'};

            [fluidArgs, gasArgs] = IdealGas.splitArgs(varargin, ...
                                        fluidKeys, gasKeys);
            obj@Fluid(fluidArgs{:});

            % Apply gas‑specific overrides
            p = inputParser;
            p.CaseSensitive = false;
            addParameter(p, 'SutherlandMuRef', obj.sutherlandMuRef);
            addParameter(p, 'SutherlandTRef',  obj.sutherlandTRef);
            addParameter(p, 'SutherlandS',     obj.sutherlandS);
            addParameter(p, 'CpCoeffs',        obj.cpCoeffs);
            addParameter(p, 'KCoeffs',         obj.kCoeffs);
            parse(p, gasArgs{:});
            obj.sutherlandMuRef = p.Results.SutherlandMuRef;
            obj.sutherlandTRef  = p.Results.SutherlandTRef;
            obj.sutherlandS     = p.Results.SutherlandS;
            obj.cpCoeffs        = p.Results.CpCoeffs;
            obj.kCoeffs         = p.Results.KCoeffs;
        end
    end

    % -----------------------------------------------------------------
    %  Property methods (override Fluid)
    % -----------------------------------------------------------------
    methods
        function rho = density(obj, P, T)
            % DENSITY  Ideal‑gas law  rho = P / (R_s * T)  [kg/m^3].
            rho = P ./ (obj.specificGasConstant .* T);
        end

        function mu = viscosity(obj, T)
            % VISCOSITY  Sutherland's law  [Pa*s].
            %   mu = mu_ref * (T/T_ref)^(3/2) * (T_ref + S) / (T + S)
            Tr = obj.sutherlandTRef;
            S  = obj.sutherlandS;
            mu = obj.sutherlandMuRef .* (T ./ Tr).^1.5 .* ...
                 (Tr + S) ./ (T + S);
        end

        function cp = specificHeat(obj, ~, T)
            % SPECIFICHEAT  Polynomial Cp(T) [J/(kg*K)].
            c = obj.cpCoeffs;
            nC = numel(c);
            cp = c(1) .* ones(size(T));
            for i = 2:nC
                cp = cp + c(i) .* T.^(i-1);
            end
        end

        function k = thermalConductivity(obj, T)
            % THERMALCONDUCTIVITY  Polynomial k(T) [W/(m*K)].
            c = obj.kCoeffs;
            nC = numel(c);
            k = c(1) .* ones(size(T));
            for i = 2:nC
                k = k + c(i) .* T.^(i-1);
            end
        end

        function h = enthalpy(obj, ~, T)
            % ENTHALPY  Integral of Cp from Tref to T  [J/kg].
            %   h = sum_i  cpCoeffs(i)/(i) * (T^i - Tref^i)
            c  = obj.cpCoeffs;
            nC = numel(c);
            Tr = obj.Tref;
            h  = zeros(size(T));
            for i = 1:nC
                h = h + c(i) ./ i .* (T.^i - Tr.^i);
            end
        end

        function pr = prandtl(obj, T)
            % PRANDTL  Pr = mu * Cp / k  [‑].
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
            % SPEEDOFSOUND  a = sqrt(gamma * R_s * T) [m/s].
            gam = obj.specificHeatRatio(P, T);
            a   = sqrt(gam .* obj.specificGasConstant .* T);
        end
    end

    % -----------------------------------------------------------------
    %  Display
    % -----------------------------------------------------------------
    methods
        function disp(obj)
            disp@Fluid(obj);
            fprintf('    Model       : IdealGas (Sutherland + poly‑Cp)\n');
            fprintf('    mu_ref      = %.4e Pa*s  @ T_ref = %.2f K,  S = %.2f K\n', ...
                obj.sutherlandMuRef, obj.sutherlandTRef, obj.sutherlandS);
            fprintf('    CpCoeffs    : [');
            fprintf(' %.6e', obj.cpCoeffs);
            fprintf(' ]\n');
        end
    end

    % -----------------------------------------------------------------
    %  Static helpers
    % -----------------------------------------------------------------
    methods (Static, Access = private)
        function [fluidArgs, subArgs] = splitArgs(allArgs, fluidKeys, subKeys)
            % Split a name‑value cell array into two groups.
            fluidArgs = {};
            subArgs   = {};
            i = 1;
            while i <= numel(allArgs)
                key = allArgs{i};
                val = allArgs{i+1};
                if any(strcmpi(key, fluidKeys))
                    fluidArgs = [fluidArgs, {key, val}]; %#ok<AGROW>
                elseif any(strcmpi(key, subKeys))
                    subArgs = [subArgs, {key, val}]; %#ok<AGROW>
                else
                    % Unknown keys go to Fluid (let its parser error).
                    fluidArgs = [fluidArgs, {key, val}]; %#ok<AGROW>
                end
                i = i + 2;
            end
        end
    end
end
