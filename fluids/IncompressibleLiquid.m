classdef IncompressibleLiquid < Fluid
    % INCOMPRESSIBLELIQUID  Liquid property model — polynomials in T only.
    %
    %   For engineering liquids where pressure dependence is negligible:
    %     rho(T) = sum rhoCoeffs(i) * T^(i-1)
    %     mu(T)  = muA * exp(muB / T)           [Arrhenius]  OR
    %     mu(T)  = sum muCoeffs(i) * T^(i-1)    [polynomial]
    %     Cp(T)  = sum cpCoeffs(i) * T^(i-1)
    %     k(T)   = sum kCoeffs(i)  * T^(i-1)
    %     a      = sqrt( bulkModulus / rho )     speed of sound
    %
    %   When muA ~= 0  AND  muB ~= 0 the Arrhenius model is used for
    %   viscosity; otherwise the polynomial muCoeffs is used.
    %
    %   Construction (example: water)
    %   ------------
    %   liq = IncompressibleLiquid( ...
    %       'Name','Water', 'MolecularWeight',18.015, ...
    %       'CriticalT',647.1, 'CriticalP',22.064e6, 'CriticalRho',322, ...
    %       'RhoCoeffs',[765.33, 1.8142, -0.0035], ...
    %       'MuA',2.414e-5, 'MuB',570.58, 'MuC',140, ...
    %       'CpCoeffs',[5348.37, -7.5535, 0.01199], ...
    %       'KCoeffs',[-0.5752, 6.397e-3, -8.151e-6], ...
    %       'BulkModulus',2.15e9 );

    % -----------------------------------------------------------------
    %  Properties
    % -----------------------------------------------------------------
    properties (SetAccess = protected)
        % rho(T) = sum rhoCoeffs(i)*T^(i-1)  [kg/m^3]
        rhoCoeffs    double = [1e3, 0, 0]

        % Arrhenius viscosity: mu = muA * exp( muB / (T - muC) )  [Pa*s]
        %   Set muA = 0 to use the polynomial model instead.
        muA          double = 0
        muB          double = 0
        muC          double = 0      % offset: T - muC  (K)

        % Polynomial viscosity (used when muA == 0):
        %   mu(T) = sum muCoeffs(i)*T^(i-1)  [Pa*s]
        muCoeffs     double = [1e-3, 0, 0]

        % Cp(T) = sum cpCoeffs(i)*T^(i-1)  [J/(kg*K)]
        cpCoeffs     double = [4182, 0, 0]

        % k(T) = sum kCoeffs(i)*T^(i-1)  [W/(m*K)]
        kCoeffs      double = [0.6, 0, 0]

        % Isentropic bulk modulus [Pa]
        bulkModulus  double = 2.15e9
    end

    % -----------------------------------------------------------------
    %  Constructor
    % -----------------------------------------------------------------
    methods
        function obj = IncompressibleLiquid(varargin)
            fluidKeys = {'Name','MolecularWeight','CriticalT', ...
                         'CriticalP','CriticalRho'};
            liqKeys   = {'RhoCoeffs','MuA','MuB','MuC','MuCoeffs', ...
                         'CpCoeffs','KCoeffs','BulkModulus'};
            [fluidArgs, liqArgs] = IncompressibleLiquid.splitArgs( ...
                                        varargin, fluidKeys, liqKeys);
            obj@Fluid(fluidArgs{:});

            p = inputParser; p.CaseSensitive = false;
            addParameter(p,'RhoCoeffs',   obj.rhoCoeffs);
            addParameter(p,'MuA',         obj.muA);
            addParameter(p,'MuB',         obj.muB);
            addParameter(p,'MuC',         obj.muC);
            addParameter(p,'MuCoeffs',    obj.muCoeffs);
            addParameter(p,'CpCoeffs',    obj.cpCoeffs);
            addParameter(p,'KCoeffs',     obj.kCoeffs);
            addParameter(p,'BulkModulus', obj.bulkModulus);
            parse(p, liqArgs{:});
            obj.rhoCoeffs   = p.Results.RhoCoeffs;
            obj.muA         = p.Results.MuA;
            obj.muB         = p.Results.MuB;
            obj.muC         = p.Results.MuC;
            obj.muCoeffs    = p.Results.MuCoeffs;
            obj.cpCoeffs    = p.Results.CpCoeffs;
            obj.kCoeffs     = p.Results.KCoeffs;
            obj.bulkModulus = p.Results.BulkModulus;
        end
    end

    % -----------------------------------------------------------------
    %  Property methods
    % -----------------------------------------------------------------
    methods
        function rho = density(obj, ~, T)
            % DENSITY  Polynomial in T, pressure‑independent [kg/m^3].
            rho = IncompressibleLiquid.evalPoly(obj.rhoCoeffs, T);
        end

        function mu = viscosity(obj, T)
            % VISCOSITY  Arrhenius or polynomial  [Pa*s].
            if obj.muA ~= 0
                % Arrhenius: mu = A * exp( B / (T - C) )
                mu = obj.muA .* exp(obj.muB ./ (T - obj.muC));
            else
                mu = IncompressibleLiquid.evalPoly(obj.muCoeffs, T);
            end
        end

        function cp = specificHeat(obj, ~, T)
            % SPECIFICHEAT  Polynomial Cp(T) [J/(kg*K)].
            cp = IncompressibleLiquid.evalPoly(obj.cpCoeffs, T);
        end

        function k = thermalConductivity(obj, T)
            % THERMALCONDUCTIVITY  Polynomial k(T) [W/(m*K)].
            k = IncompressibleLiquid.evalPoly(obj.kCoeffs, T);
        end

        function h = enthalpy(obj, P, T)
            % ENTHALPY  Integral of Cp from Tref to T  [J/kg].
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

        function gam = specificHeatRatio(obj, ~, T)
            % SPECIFICHEATRATIO  For a liquid gamma ~ 1 (incompressible).
            %   Return Cp/Cv ~ 1.0  (Cv ~ Cp for liquids).
            gam = ones(size(T));
        end

        function a = speedOfSound(obj, ~, T)
            % SPEEDOFSOUND  a = sqrt( K_s / rho )  [m/s].
            rho = obj.density([], T);
            a   = sqrt(obj.bulkModulus ./ rho);
        end
    end

    % -----------------------------------------------------------------
    %  Display
    % -----------------------------------------------------------------
    methods
        function disp(obj)
            disp@Fluid(obj);
            fprintf('    Model       : IncompressibleLiquid\n');
            if obj.muA ~= 0
                fprintf('    Viscosity   : Arrhenius  A=%.4e  B=%.2f  C=%.2f\n', ...
                    obj.muA, obj.muB, obj.muC);
            else
                fprintf('    Viscosity   : Polynomial\n');
            end
            fprintf('    BulkModulus = %.4e Pa\n', obj.bulkModulus);
        end
    end

    % -----------------------------------------------------------------
    %  Static helpers
    % -----------------------------------------------------------------
    methods (Static, Access = private)
        function y = evalPoly(c, T)
            % Evaluate polynomial  c(1) + c(2)*T + c(3)*T^2 + ...
            nC = numel(c);
            y  = c(1) .* ones(size(T));
            for i = 2:nC
                y = y + c(i) .* T.^(i-1);
            end
        end

        function [fluidArgs, subArgs] = splitArgs(allArgs, fluidKeys, subKeys)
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
                    fluidArgs = [fluidArgs, {key, val}]; %#ok<AGROW>
                end
                i = i + 2;
            end
        end
    end
end
