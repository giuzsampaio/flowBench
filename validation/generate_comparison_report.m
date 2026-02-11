function generate_comparison_report(results, outputPath)
% GENERATE_COMPARISON_REPORT  Generate a formatted comparison report.
%
%   generate_comparison_report(results, outputPath)
%
%   Takes the results struct array from compare_to_macroflow and generates
%   a formatted HTML report with:
%     - Header: flowBench vs Macroflow Comparison Report, date, version
%     - Per-case sections: side-by-side tables, error statistics, PASS/FAIL
%     - Overall summary: total pass rate, average RMS error
%     - Recommendations: components with > 5% error flagged for tuning
%
%   Inputs:
%     results    - struct array from compare_to_macroflow
%     outputPath - char, file path for the output report (HTML)
%
%   Example:
%     results = compare_to_macroflow('all');
%     generate_comparison_report(results, 'validation_report.html');
%
%   See also compare_to_macroflow, TuningFramework

    if nargin < 2 || isempty(outputPath)
        outputPath = fullfile(fileparts(mfilename('fullpath')), ...
            'comparison_report.html');
    end

    % Read flowBench version if available
    versionStr = 'unknown';
    versionFile = fullfile(fileparts(fileparts(mfilename('fullpath'))), 'VERSION');
    if isfile(versionFile)
        try
            versionStr = strtrim(fileread(versionFile));
        catch
            % Ignore read errors
        end
    end

    % ====================================================================
    %  Build HTML report
    % ====================================================================
    fid = fopen(outputPath, 'w');
    if fid == -1
        error('generate_comparison_report:FileError', ...
            'Cannot open output file: %s', outputPath);
    end
    cleanupFID = onCleanup(@() fclose(fid));

    % --- Header ---
    fprintf(fid, '<!DOCTYPE html>\n<html>\n<head>\n');
    fprintf(fid, '<meta charset="UTF-8">\n');
    fprintf(fid, '<title>flowBench vs Macroflow Comparison Report</title>\n');
    fprintf(fid, '<style>\n');
    fprintf(fid, 'body { font-family: "Segoe UI", Tahoma, sans-serif; margin: 40px; background: #f9f9f9; }\n');
    fprintf(fid, 'h1 { color: #2c3e50; border-bottom: 3px solid #3498db; padding-bottom: 10px; }\n');
    fprintf(fid, 'h2 { color: #2c3e50; margin-top: 30px; }\n');
    fprintf(fid, 'h3 { color: #34495e; }\n');
    fprintf(fid, 'table { border-collapse: collapse; width: 100%%; margin: 15px 0; }\n');
    fprintf(fid, 'th, td { border: 1px solid #bdc3c7; padding: 8px 12px; text-align: right; }\n');
    fprintf(fid, 'th { background: #3498db; color: white; text-align: center; }\n');
    fprintf(fid, 'td:first-child { text-align: left; }\n');
    fprintf(fid, 'tr:nth-child(even) { background: #ecf0f1; }\n');
    fprintf(fid, '.pass { color: #27ae60; font-weight: bold; }\n');
    fprintf(fid, '.fail { color: #e74c3c; font-weight: bold; }\n');
    fprintf(fid, '.summary-box { background: #eaf2f8; border: 2px solid #3498db; padding: 15px; margin: 20px 0; border-radius: 5px; }\n');
    fprintf(fid, '.recommendation { background: #fdf2e9; border: 2px solid #e67e22; padding: 15px; margin: 20px 0; border-radius: 5px; }\n');
    fprintf(fid, '</style>\n');
    fprintf(fid, '</head>\n<body>\n');

    fprintf(fid, '<h1>flowBench vs Macroflow Comparison Report</h1>\n');
    fprintf(fid, '<p><strong>Date:</strong> %s</p>\n', datestr(now, 'yyyy-mm-dd HH:MM:SS'));
    fprintf(fid, '<p><strong>flowBench Version:</strong> %s</p>\n', versionStr);
    fprintf(fid, '<p><strong>Cases Compared:</strong> %d</p>\n', numel(results));

    if isempty(results)
        fprintf(fid, '<p>No comparison results available. Run compare_to_macroflow first.</p>\n');
        fprintf(fid, '</body>\n</html>\n');
        fprintf('Report written to: %s\n', outputPath);
        return
    end

    % --- Overall Summary ---
    overallRMS     = 0;
    overallMaxErr  = 0;
    totalProps     = 0;
    totalPassed    = 0;
    totalFailed    = 0;
    rmsValues      = [];

    for i = 1:numel(results)
        s = results(i).summary;
        totalProps  = totalProps + s.nProperties;
        totalPassed = totalPassed + s.nPassed;
        totalFailed = totalFailed + s.nFailed;
        overallMaxErr = max(overallMaxErr, s.maxError);
        if s.nProperties > 0
            rmsValues(end+1) = s.rmsError; %#ok<AGROW>
        end
    end

    if ~isempty(rmsValues)
        overallRMS = sqrt(mean(rmsValues.^2));
    end

    if totalProps > 0
        overallPassRate = 100 * totalPassed / totalProps;
    else
        overallPassRate = 100;
    end

    fprintf(fid, '<div class="summary-box">\n');
    fprintf(fid, '<h2>Overall Summary</h2>\n');
    fprintf(fid, '<table>\n');
    fprintf(fid, '<tr><th>Metric</th><th>Value</th></tr>\n');
    fprintf(fid, '<tr><td>Total Properties Compared</td><td>%d</td></tr>\n', totalProps);
    fprintf(fid, '<tr><td>Passed</td><td class="pass">%d</td></tr>\n', totalPassed);
    fprintf(fid, '<tr><td>Failed</td><td class="fail">%d</td></tr>\n', totalFailed);
    fprintf(fid, '<tr><td>Pass Rate</td><td>%.1f %%</td></tr>\n', overallPassRate);
    fprintf(fid, '<tr><td>Average RMS Error</td><td>%.4f %%</td></tr>\n', overallRMS);
    fprintf(fid, '<tr><td>Maximum Error</td><td>%.4f %%</td></tr>\n', overallMaxErr);
    fprintf(fid, '</table>\n');
    fprintf(fid, '</div>\n');

    % --- Per-case sections ---
    for i = 1:numel(results)
        r = results(i);
        fprintf(fid, '<h2>Case: %s</h2>\n', r.caseName);

        s = r.summary;
        if s.passRate >= 100
            statusClass = 'pass';
            statusText  = 'ALL PASS';
        elseif s.passRate >= 80
            statusClass = '';
            statusText  = 'PARTIAL PASS';
        else
            statusClass = 'fail';
            statusText  = 'FAIL';
        end

        fprintf(fid, '<p>Status: <span class="%s">%s</span> | ', statusClass, statusText);
        fprintf(fid, 'Pass Rate: %.1f%% | ', s.passRate);
        fprintf(fid, 'RMS Error: %.4f%% | ', s.rmsError);
        fprintf(fid, 'Max Error: %.4f%%</p>\n', s.maxError);

        % Node comparison table
        if ~isempty(r.nodeComparison)
            fprintf(fid, '<h3>Node Comparison</h3>\n');
            fprintf(fid, '<table>\n');
            fprintf(fid, '<tr><th>Node</th><th>Property</th><th>Macroflow</th>');
            fprintf(fid, '<th>flowBench</th><th>Abs Error</th><th>Rel Error (%%)</th><th>Status</th></tr>\n');

            for j = 1:numel(r.nodeComparison)
                nc = r.nodeComparison(j);
                if nc.passed
                    statusHtml = '<span class="pass">PASS</span>';
                else
                    statusHtml = '<span class="fail">FAIL</span>';
                end
                fprintf(fid, '<tr><td>%s</td><td>%s</td>', nc.nodeID, nc.property);
                fprintf(fid, '<td>%.6g</td><td>%.6g</td>', nc.macroflowValue, nc.flowBenchValue);
                fprintf(fid, '<td>%.4e</td><td>%.2f</td>', nc.absError, nc.relErrorPct);
                fprintf(fid, '<td>%s</td></tr>\n', statusHtml);
            end
            fprintf(fid, '</table>\n');
        end

        % Link comparison table
        if ~isempty(r.linkComparison)
            fprintf(fid, '<h3>Link Comparison</h3>\n');
            fprintf(fid, '<table>\n');
            fprintf(fid, '<tr><th>Link</th><th>Property</th><th>Macroflow</th>');
            fprintf(fid, '<th>flowBench</th><th>Abs Error</th><th>Rel Error (%%)</th><th>Status</th></tr>\n');

            for j = 1:numel(r.linkComparison)
                lc = r.linkComparison(j);
                if lc.passed
                    statusHtml = '<span class="pass">PASS</span>';
                else
                    statusHtml = '<span class="fail">FAIL</span>';
                end
                fprintf(fid, '<tr><td>%s</td><td>%s</td>', lc.linkName, lc.property);
                fprintf(fid, '<td>%.6g</td><td>%.6g</td>', lc.macroflowValue, lc.flowBenchValue);
                fprintf(fid, '<td>%.4e</td><td>%.2f</td>', lc.absError, lc.relErrorPct);
                fprintf(fid, '<td>%s</td></tr>\n', statusHtml);
            end
            fprintf(fid, '</table>\n');
        end
    end

    % --- Recommendations ---
    failedItems = collectFailedItems(results);
    if ~isempty(failedItems)
        fprintf(fid, '<div class="recommendation">\n');
        fprintf(fid, '<h2>Recommendations for Tuning</h2>\n');
        fprintf(fid, '<p>The following properties exceeded the 5%% error threshold ');
        fprintf(fid, 'and may benefit from correlation tuning:</p>\n');
        fprintf(fid, '<table>\n');
        fprintf(fid, '<tr><th>Case</th><th>Element</th><th>Property</th>');
        fprintf(fid, '<th>Rel Error (%%)</th><th>Macroflow Value</th><th>flowBench Value</th></tr>\n');

        for i = 1:numel(failedItems)
            fi = failedItems(i);
            fprintf(fid, '<tr><td>%s</td><td>%s</td><td>%s</td>', ...
                fi.caseName, fi.element, fi.property);
            fprintf(fid, '<td class="fail">%.2f</td><td>%.6g</td><td>%.6g</td></tr>\n', ...
                fi.relErrorPct, fi.macroflowValue, fi.flowBenchValue);
        end
        fprintf(fid, '</table>\n');
        fprintf(fid, '<p>Consider using the TuningFramework to adjust correlation ');
        fprintf(fid, 'parameters for these components.</p>\n');
        fprintf(fid, '</div>\n');
    end

    % --- Footer ---
    fprintf(fid, '<hr>\n');
    fprintf(fid, '<p style="color: #95a5a6; font-size: 0.9em;">');
    fprintf(fid, 'Generated by flowBench validation framework v%s on %s</p>\n', ...
        versionStr, datestr(now));
    fprintf(fid, '</body>\n</html>\n');

    fprintf('Report written to: %s\n', outputPath);
end


% ========================================================================
%  Local helper functions
% ========================================================================

function items = collectFailedItems(results)
% Collect all comparison items that failed the tolerance check.

    items = struct('caseName', {}, 'element', {}, 'property', {}, ...
                   'relErrorPct', {}, 'macroflowValue', {}, ...
                   'flowBenchValue', {});

    for i = 1:numel(results)
        cn = results(i).caseName;

        % Failed node comparisons
        for j = 1:numel(results(i).nodeComparison)
            nc = results(i).nodeComparison(j);
            if ~nc.passed
                item.caseName       = cn;
                item.element        = nc.nodeID;
                item.property       = nc.property;
                item.relErrorPct    = nc.relErrorPct;
                item.macroflowValue = nc.macroflowValue;
                item.flowBenchValue = nc.flowBenchValue;
                items(end+1) = item; %#ok<AGROW>
            end
        end

        % Failed link comparisons
        for j = 1:numel(results(i).linkComparison)
            lc = results(i).linkComparison(j);
            if ~lc.passed
                item.caseName       = cn;
                item.element        = lc.linkName;
                item.property       = lc.property;
                item.relErrorPct    = lc.relErrorPct;
                item.macroflowValue = lc.macroflowValue;
                item.flowBenchValue = lc.flowBenchValue;
                items(end+1) = item; %#ok<AGROW>
            end
        end
    end

    % Sort by error magnitude (descending)
    if ~isempty(items)
        [~, sortIdx] = sort([items.relErrorPct], 'descend');
        items = items(sortIdx);
    end
end
