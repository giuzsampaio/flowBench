function results = run_validation_suite()
% RUN_VALIDATION_SUITE  Execute all built-in validation test cases.
%
%   results = run_validation_suite()
%
%   Runs each validation case, solves the network, compares results to
%   analytical/textbook values, and reports PASS/FAIL with error magnitude.
%
%   Returns a struct array where each element has fields:
%     name    - case name (char)
%     passed  - logical, true if all checks passed
%     maxErr  - maximum relative error across all checks
%     details - descriptive message (char)
%
%   At the end, a formatted summary table is printed to the console.
%
%   Example:
%     results = run_validation_suite();
%
%   See also series_pipe, parallel_pipe, fan_operating_point,
%            heat_exchanger_ntu, compressible_nozzle, transient_tank

    fprintf('=========================================================\n');
    fprintf('  flowBench Validation Suite\n');
    fprintf('  Date: %s\n', datestr(now, 'yyyy-mm-dd HH:MM:SS'));
    fprintf('=========================================================\n\n');

    % List of test case functions
    caseList = {
        @series_pipe
        @parallel_pipe
        @fan_operating_point
        @heat_exchanger_ntu
        @compressible_nozzle
        @transient_tank
    };

    nCases  = numel(caseList);
    results = struct('name', {}, 'passed', {}, 'maxErr', {}, 'details', {});

    for i = 1:nCases
        caseFcn = caseList{i};
        caseName = func2str(caseFcn);

        fprintf('Running: %-30s ... ', caseName);
        t0 = tic;

        try
            r = caseFcn();
        catch ME
            r.name    = caseName;
            r.passed  = false;
            r.maxErr  = NaN;
            r.details = sprintf('EXCEPTION: %s', ME.message);
        end

        elapsed = toc(t0);

        if r.passed
            statusStr = 'PASS';
        else
            statusStr = 'FAIL';
        end

        fprintf('%s  (%.2f s, maxErr=%.4e)\n', statusStr, elapsed, r.maxErr);

        results(end+1) = r; %#ok<AGROW>
    end

    % ====================================================================
    %  Print formatted summary table
    % ====================================================================
    fprintf('\n');
    fprintf('=========================================================\n');
    fprintf('  VALIDATION SUMMARY\n');
    fprintf('=========================================================\n');
    fprintf('%-30s | %-6s | %-12s | %s\n', 'Case Name', 'Status', 'Max Error', 'Details');
    fprintf('%s\n', repmat('-', 1, 100));

    nPass = 0;
    nFail = 0;

    for i = 1:numel(results)
        r = results(i);
        if r.passed
            statusStr = 'PASS';
            nPass = nPass + 1;
        else
            statusStr = 'FAIL';
            nFail = nFail + 1;
        end

        if isnan(r.maxErr)
            errStr = '      NaN   ';
        else
            errStr = sprintf('  %.4e', r.maxErr);
        end

        % Truncate details for table display
        detailStr = r.details;
        maxDetailLen = 120;
        if length(detailStr) > maxDetailLen
            detailStr = [detailStr(1:maxDetailLen), '...'];
        end

        fprintf('%-30s | %-6s | %s | %s\n', r.name, statusStr, errStr, detailStr);
    end

    fprintf('%s\n', repmat('-', 1, 100));
    fprintf('Total: %d cases | %d PASS | %d FAIL\n', numel(results), nPass, nFail);

    if nFail == 0
        fprintf('\nAll validation cases PASSED.\n');
    else
        fprintf('\nWARNING: %d validation case(s) FAILED.\n', nFail);
    end
    fprintf('=========================================================\n');
end
