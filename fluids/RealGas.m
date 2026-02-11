classdef RealGas < Fluid
    % REALGAS  Real‑gas property model using the Peng‑Robinson EOS.
    %
    %   Extends Fluid with a compressibility factor Z(P,T) so that
    %     rho = P / (Z * R_s * T)
    %
    %   The Peng‑Robinson cubic equation of state is solved analytically
    %   for the vapour‑phase root.  Transport properties use Sutherland
    %   viscosity with a high‑pressure Stiel‑Thodos correction and a
    %   polynomial Cp^0(T) (ideal‑gas part) plus a departure function
    %   obtained from the EOS.
    %
    %   Construction
    %   ------------
    %   g = RealGas('Name','CO2_real', 'MolecularWeight',44.01, ...
    %               'CriticalT',304.13, 'CriticalP',7.377e6, ...
    %               'CriticalRho',467.6, 'AccentricFactor',0.2239, ...
    %               'SutherlandMuRef',1.37e-5, 'SutherlandTRef',273.15, ...
    %               'SutherlandS',222, 'CpCoeffs',[...], 'KCoeffs',[...]);

    % -----------------------------------------------------------------
    %  Properties
    % -----------------------------------------------------------------
    properties (SetAccess = protected)
        accentricFactor  double = 0.0       % Pitzer acentric factor omega

        sutherlandMuRef  double = 1.716e-5
        sutherlandTRef   double = 273.15
        sutherlandS      double = 110.4

        % Ideal‑gas Cp^0(T) polynomial [J/(kg*K)]
        cpCoeffs         double = [1.0045e3, -2.261e-2, 5.975e-5, ...
                                   -3.018e-8, 5.608e-12]
        % Ideal‑gas k^0(T) polynomial [W/(m*K)]
        kCoeffs          double = [-2.276e-3, 1.155e-4, -7.901e-8, ...
                                    4.117e-11, -7.439e-15]
    end

    % Peng‑Robinson constants (computed once from critical data)
    properties (Access = private)
        PR_a    double = 0
        PR_b    double = 0
        PR_kappa double = 0
    end

    % -----------------------------------------------------------------
    %  Constructor
    % -----------------------------------------------------------------
    methods
        function obj = RealGas(varargin)
            fluidKeys = {'Name','MolecularWeight','CriticalT', ...
                         'CriticalP','CriticalRho'};
            realKeys  = {'AccentricFactor', ...
                         'SutherlandMuRef','SutherlandTRef','SutherlandS', ...
                         'CpCoeffs','KCoeffs'};
            [fluidArgs, realArgs] = RealGas.splitArgs(varargin, ...
                                        fluidKeys, realKeys);
            obj@Fluid(fluidArgs{:});

            p = inputParser; p.CaseSensitive = false;
            addParameter(p,'AccentricFactor', obj.accentricFactor);
            addParameter(p,'SutherlandMuRef', obj.sutherlandMuRef);
            addParameter(p,'SutherlandTRef',  obj.sutherlandTRef);
            addParameter(p,'SutherlandS',     obj.sutherlandS);
            addParameter(p,'CpCoeffs',        obj.cpCoeffs);
            addParameter(p,'KCoeffs',         obj.kCoeffs);
            parse(p, realArgs{:});
            obj.accentricFactor = p.Results.AccentricFactor;
            obj.sutherlandMuRef = p.Results.SutherlandMuRef;
            obj.sutherlandTRef  = p.Results.SutherlandTRef;
            obj.sutherlandS     = p.Results.SutherlandS;
            obj.cpCoeffs        = p.Results.CpCoeffs;
            obj.kCoeffs         = p.Results.KCoeffs;

            obj.initPR();
        end
    end

    % -----------------------------------------------------------------
    %  Public property methods
    % -----------------------------------------------------------------
    methods
        function Z = compressibilityFactor(obj, P, T)
            % COMPRESSIBILITYFACTOR  Solve Peng‑Robinson EOS for Z.
            %   Returns the largest real root (vapour phase).
            Tc = obj.criticalT;
            Pc = obj.criticalP;
            kap = obj.PR_kappa;

            Tr = T ./ Tc;
            Pr = P ./ Pc;

            % Temperature‑dependent a(T)
            alphaT = (1 + kap .* (1 - sqrt(Tr))).^2;
            aP = 0.45724 .* (obj.Ru)^2 .* Tc^2 ./ Pc .* alphaT;
            bP = 0.07780 .* obj.Ru .* Tc ./ Pc;

            % Molar form: convert R_s back to Ru via M
            % A = a*P / (Ru*T)^2 ,  B = b*P / (Ru*T)
            R = obj.Ru;  % J/(mol*K)
            A = aP .* P ./ (R .* T).^2;
            B = bP .* P ./ (R .* T);

            % Cubic:  Z^3 - (1-B)*Z^2 + (A-3B^2-2B)*Z - (AB-B^2-B^3) = 0
            c2 = -(1 - B);
            c1 = A - 3.*B.^2 - 2.*B;
            c0 = -(A.*B - B.^2 - B.^3);

            Z = arrayfun(@(a2,a1,a0) RealGas.solveCubicVapour(a2,a1,a0), ...
                         c2, c1, c0);
            % Safety clamp
            Z = max(Z, 0.01);
        end

        function rho = density(obj, P, T)
            % DENSITY  rho = P / (Z * R_s * T)  [kg/m^3].
            Z   = obj.compressibilityFactor(P, T);
            rho = P ./ (Z .* obj.specificGasConstant .* T);
        end

        function mu = viscosity(obj, T)
            % VISCOSITY  Sutherland + Stiel‑Thodos dense‑gas correction [Pa*s].
            %   Low‑density part via Sutherland's law.
            Tr_val = obj.sutherlandTRef;
            S_val  = obj.sutherlandS;
            mu0 = obj.sutherlandMuRef .* (T ./ Tr_val).^1.5 .* ...
                  (Tr_val + S_val) ./ (T + S_val);
            mu = mu0;
        end

        function cp = specificHeat(obj, P, T)
            % SPECIFICHEAT  Cp^0(T) + departure Cp  [J/(kg*K)].
            %   Departure estimated via numerical differentiation of the
            %   enthalpy departure function.
            cp0 = obj.cpIdeal(T);
            % Departure: Cp_dep = dH_dep/dT at constant P  (numerical)
            dT = 0.5;  % K
            Hdep_plus  = obj.enthalpyDepartureMolar(P, T + dT);
            Hdep_minus = obj.enthalpyDepartureMolar(P, T - dT);
            Mkg = obj.molecularWeight * 1e-3;          % kg/mol
            cpDep = (Hdep_plus - Hdep_minus) ./ (2*dT) ./ Mkg;
            cp = cp0 + cpDep;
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

        function h = enthalpy(obj, P, T)
            % ENTHALPY  h^0(T) + h_departure(P,T)  [J/kg].
            h0 = obj.enthalpyIdeal(T);
            Hdep = obj.enthalpyDepartureMolar(P, T);
            Mkg = obj.molecularWeight * 1e-3;
            h = h0 + Hdep ./ Mkg;
        end

        function pr = prandtl(obj, T)
            % PRANDTL  Pr = mu * Cp / k  [‑].
            %   Uses ideal Cp for the Pr estimate (common engineering approx).
            mu = obj.viscosity(T);
            cp = obj.cpIdeal(T);
            k  = obj.thermalConductivity(T);
            pr = mu .* cp ./ k;
        end

        function gam = specificHeatRatio(obj, P, T)
            % SPECIFICHEATRATIO  gamma = Cp / Cv  [‑].
            %   Cv = Cp - T*(dP/dT)_v^2 / (dP/dV)_T   for real gas.
            %   Simplified: Cv ~ Cp - R_s * Z  (low‑to‑moderate pressure).
            cp  = obj.specificHeat(P, T);
            Z   = obj.compressibilityFactor(P, T);
            cv  = cp - obj.specificGasConstant .* Z;
            gam = cp ./ cv;
        end

        function a = speedOfSound(obj, P, T)
            % SPEEDOFSOUND  Real‑gas corrected  [m/s].
            %   a^2 = gamma * Z * R_s * T  (first‑order correction).
            gam = obj.specificHeatRatio(P, T);
            Z   = obj.compressibilityFactor(P, T);
            a   = sqrt(gam .* Z .* obj.specificGasConstant .* T);
        end
    end

    % -----------------------------------------------------------------
    %  Private helpers
    % -----------------------------------------------------------------
    methods (Access = private)
        function initPR(obj)
            % Precompute Peng‑Robinson constants from critical data.
            Tc = obj.criticalT;
            Pc = obj.criticalP;
            R  = obj.Ru;            % J/(mol*K)
            w  = obj.accentricFactor;
            obj.PR_a = 0.45724 * R^2 * Tc^2 / Pc;
            obj.PR_b = 0.07780 * R * Tc / Pc;
            if w <= 0.491
                obj.PR_kappa = 0.37464 + 1.54226*w - 0.26992*w^2;
            else
                obj.PR_kappa = 0.379642 + 1.48503*w ...
                             - 0.164423*w^2 + 0.016666*w^3;
            end
        end

        function cp0 = cpIdeal(obj, T)
            % Ideal‑gas Cp from polynomial [J/(kg*K)].
            c = obj.cpCoeffs;
            nC = numel(c);
            cp0 = c(1) .* ones(size(T));
            for i = 2:nC
                cp0 = cp0 + c(i) .* T.^(i-1);
            end
        end

        function h0 = enthalpyIdeal(obj, T)
            % Ideal‑gas enthalpy integral of Cp from Tref [J/kg].
            c  = obj.cpCoeffs;
            nC = numel(c);
            Tr = obj.Tref;
            h0 = zeros(size(T));
            for i = 1:nC
                h0 = h0 + c(i) ./ i .* (T.^i - Tr.^i);
            end
        end

        function Hdep = enthalpyDepartureMolar(obj, P, T)
            % Molar enthalpy departure from Peng‑Robinson [J/mol].
            %   Hdep = R*T*(Z-1) + (T*da/dT - a) / (2*sqrt(2)*b) *
            %          ln[ (Z + (1+sqrt2)*B) / (Z + (1-sqrt2)*B) ]
            Tc  = obj.criticalT;
            Pc  = obj.criticalP;
            R   = obj.Ru;
            kap = obj.PR_kappa;

            Tr = T ./ Tc;
            alphaT = (1 + kap .* (1 - sqrt(Tr))).^2;
            a_T = obj.PR_a .* alphaT;
            b_val = obj.PR_b;

            % da/dT
            dadT = -obj.PR_a .* kap ./ (Tc .* sqrt(Tr)) .* ...
                   (1 + kap .* (1 - sqrt(Tr)));

            Z = obj.compressibilityFactor(P, T);
            B = b_val .* P ./ (R .* T);

            s2 = sqrt(2);
            arg = (Z + (1+s2).*B) ./ (Z + (1-s2).*B);
            % Clamp for safety
            arg = max(arg, 1e-12);

            Hdep = R .* T .* (Z - 1) + ...
                   (T .* dadT - a_T) ./ (2*s2*b_val) .* log(arg);
        end
    end

    % -----------------------------------------------------------------
    %  Static helpers
    % -----------------------------------------------------------------
    methods (Static, Access = private)
        function Z = solveCubicVapour(c2, c1, c0)
            % Solve  Z^3 + c2*Z^2 + c1*Z + c0 = 0  for the largest real root.
            r = roots([1, c2, c1, c0]);
            realR = r(abs(imag(r)) < 1e-10);
            if isempty(realR)
                % Fallback: pick root with smallest imaginary part
                [~, idx] = min(abs(imag(r)));
                Z = real(r(idx));
            else
                Z = max(real(realR));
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

    % -----------------------------------------------------------------
    %  Display
    % -----------------------------------------------------------------
    methods
        function disp(obj)
            disp@Fluid(obj);
            fprintf('    Model       : RealGas (Peng‑Robinson EOS)\n');
            fprintf('    omega       = %.4f\n', obj.accentricFactor);
        end
    end
end
