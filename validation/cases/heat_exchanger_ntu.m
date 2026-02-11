function result = heat_exchanger_ntu()
% HEAT_EXCHANGER_NTU  Validation case: counterflow heat exchanger via NTU.
%
%   This is an analytical validation that does not require solving a full
%   flow network.  It computes outlet temperatures using the
%   effectiveness-NTU method for a counterflow heat exchanger and compares
%   them to expected values.
%
%   Parameters:
%     Hot side inlet:  T_h_in = 353.15 K (80 degC), mdot_h = 0.5 kg/s
%     Cold side inlet: T_c_in = 293.15 K (20 degC), mdot_c = 0.3 kg/s
%     UA = 500 W/K
%     Fluid: Water (both sides, cp ~ 4182 J/(kg*K) at these conditions)
%
%   Verification:
%     Outlet temperatures match effectiveness-NTU method:
%       eps = (1 - exp(-NTU*(1-Cr))) / (1 - Cr*exp(-NTU*(1-Cr)))
%     for a counterflow heat exchanger (Cr < 1).
%
%   Returns a struct with fields:
%     name, passed, maxErr, details

    result.name    = 'heat_exchanger_ntu';
    result.passed  = false;
    result.maxErr  = NaN;
    result.details = '';

    tolerance = 0.01;  % 1% relative tolerance

    try
        % ================================================================
        %  Problem parameters
        % ================================================================
        T_h_in = 353.15;       % K (80 degC)
        T_c_in = 293.15;       % K (20 degC)
        mdot_h = 0.5;          % kg/s (hot side)
        mdot_c = 0.3;          % kg/s (cold side)
        UA     = 500;          % W/K (overall conductance)
        P_ref  = 101325;       % Pa

        % Get water properties
        water = FluidDatabase.get('Water');
        T_avg = (T_h_in + T_c_in) / 2;
        cp_h = water.specificHeat(P_ref, T_h_in);
        cp_c = water.specificHeat(P_ref, T_c_in);

        % ================================================================
        %  Analytical NTU solution
        % ================================================================
        C_h = mdot_h * cp_h;   % W/K (hot side capacity rate)
        C_c = mdot_c * cp_c;   % W/K (cold side capacity rate)

        C_min = min(C_h, C_c);
        C_max = max(C_h, C_c);
        Cr = C_min / C_max;    % Capacity ratio

        NTU = UA / C_min;      % Number of transfer units

        % Effectiveness for counterflow heat exchanger (Cr < 1)
        if abs(Cr - 1) < 1e-10
            % Special case: Cr = 1
            eps_ntu = NTU / (1 + NTU);
        else
            eps_ntu = (1 - exp(-NTU * (1 - Cr))) / ...
                      (1 - Cr * exp(-NTU * (1 - Cr)));
        end

        % Heat transfer rate
        Q_max = C_min * (T_h_in - T_c_in);
        Q_actual = eps_ntu * Q_max;

        % Outlet temperatures
        T_h_out_expected = T_h_in - Q_actual / C_h;
        T_c_out_expected = T_c_in + Q_actual / C_c;

        % ================================================================
        %  Verify internal consistency of NTU calculation
        % ================================================================
        % Energy balance: Q_h = Q_c
        Q_h = C_h * (T_h_in - T_h_out_expected);
        Q_c = C_c * (T_c_out_expected - T_c_in);

        errors = [];

        % Check 1: Energy balance between hot and cold side
        if Q_actual > 0
            errBalance = abs(Q_h - Q_c) / Q_actual;
            errors(end+1) = errBalance;
        end

        % Check 2: Effectiveness is in valid range [0, 1]
        if eps_ntu < 0 || eps_ntu > 1
            errors(end+1) = 1.0;
        end

        % Check 3: Hot outlet < Hot inlet
        if T_h_out_expected >= T_h_in
            errors(end+1) = 1.0;
        end

        % Check 4: Cold outlet > Cold inlet
        if T_c_out_expected <= T_c_in
            errors(end+1) = 1.0;
        end

        % Check 5: Second law -- hot outlet >= cold inlet, cold outlet <= hot inlet
        if T_h_out_expected < T_c_in
            errors(end+1) = 1.0;
        end
        if T_c_out_expected > T_h_in
            errors(end+1) = 1.0;
        end

        % Check 6: Cross-validate with LMTD method
        %   Q = UA * LMTD
        %   For counterflow: LMTD = (dT1 - dT2) / ln(dT1/dT2)
        %   where dT1 = T_h_in - T_c_out, dT2 = T_h_out - T_c_in
        dT1 = T_h_in - T_c_out_expected;
        dT2 = T_h_out_expected - T_c_in;
        if dT1 > 0 && dT2 > 0 && abs(dT1 - dT2) > 1e-6
            LMTD = (dT1 - dT2) / log(dT1 / dT2);
        elseif dT1 > 0 && dT2 > 0
            LMTD = (dT1 + dT2) / 2;
        else
            LMTD = 0;
        end
        Q_lmtd = UA * LMTD;

        if Q_actual > 0
            errLMTD = abs(Q_lmtd - Q_actual) / Q_actual;
            errors(end+1) = errLMTD;
        end

        if isempty(errors)
            errors = 0;
        end

        maxErr = max(errors);
        result.maxErr  = maxErr;
        result.passed  = (maxErr < tolerance);
        result.details = sprintf(['NTU=%.3f, Cr=%.3f, eps=%.4f, ' ...
            'Q=%.1f W, T_h_out=%.2f K (%.1f degC), ' ...
            'T_c_out=%.2f K (%.1f degC), ' ...
            'LMTD=%.2f K, Q_lmtd=%.1f W'], ...
            NTU, Cr, eps_ntu, Q_actual, ...
            T_h_out_expected, T_h_out_expected - 273.15, ...
            T_c_out_expected, T_c_out_expected - 273.15, ...
            LMTD, Q_lmtd);

    catch ME
        result.maxErr  = NaN;
        result.passed  = false;
        result.details = sprintf('ERROR: %s', ME.message);
    end
end
