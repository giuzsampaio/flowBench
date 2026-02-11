function results = compare_to_macroflow(caseName)
% COMPARE_TO_MACROFLOW  Compare flowBench results against Macroflow data.
%
%   results = compare_to_macroflow(caseName)
%   results = compare_to_macroflow('all')
%
%   For the specified case (or all cases), this function:
%     1. Loads Macroflow reference data from validation/macroflow_data/<caseName>/
%     2. Runs the network definition script (network_definition.m) from that
%        directory to build the flowBench network
%     3. Solves with SteadySolver
%     4. Compares node pressures, temperatures and link mass flows,
%        velocities, pressure drops
%     5. Computes absolute error, relative error (%), and RMS error
%     6. Flags PASS/FAIL per property (configurable tolerance, default 5%)
%
%   If macroflow_data directory is empty or case not found, a helpful
%   message is printed about how to add comparison data.
%
%   Inputs:
%     caseName - char, the name of the case subdirectory, or 'all'
%
%   Returns:
%     results - struct array with fields:
%       caseName       - char
%       nodeComparison - struct array with fields: nodeID, property,
%                        macroflowValue, flowBenchValue, absError,
%                        relErrorPct, passed
%       linkComparison - struct array with fields: linkName, property,
%                        macroflowValue, flowBenchValue, absError,
%                        relErrorPct, passed
%       summary        - struct with fields: rmsError, maxError,
%                        passRate, nProperties, nPassed, nFailed
%
%   Example:
%     results = compare_to_macroflow('all');
%     results = compare_to_macroflow('case1');
%
%   See also generate_comparison_report, run_validation_suite

    if nargin < 1
        caseName = 'all';
    end

    % Default tolerance
    relTolerance = 5.0;  % percent

    % Locate macroflow_data directory
    thisDir = fileparts(mfilename('fullpath'));
    macroflowDir = fullfile(thisDir, 'macroflow_data');

    if ~isfolder(macroflowDir)
        fprintf('ERROR: macroflow_data directory not found at:\n  %s\n', macroflowDir);
        fprintf('Please create the directory and add comparison data.\n');
        fprintf('See macroflow_data/README.md for instructions.\n');
        results = struct([]);
        return
    end

    % Determine which cases to run
    if strcmpi(caseName, 'all')
        entries = dir(macroflowDir);
        caseNames = {};
        for i = 1:numel(entries)
            if entries(i).isdir && ~startsWith(entries(i).name, '.')
                caseNames{end+1} = entries(i).name; %#ok<AGROW>
            end
        end
        if isempty(caseNames)
            fprintf('No case directories found in:\n  %s\n\n', macroflowDir);
            printHelpMessage();
            results = struct([]);
            return
        end
    else
        caseNames = {caseName};
    end

    results = struct('caseName', {}, 'nodeComparison', {}, ...
                     'linkComparison', {}, 'summary', {});

    for ic = 1:numel(caseNames)
        cn = caseNames{ic};
        caseDir = fullfile(macroflowDir, cn);

        fprintf('=========================================================\n');
        fprintf('  Comparing case: %s\n', cn);
        fprintf('=========================================================\n');

        if ~isfolder(caseDir)
            fprintf('  Case directory not found: %s\n', caseDir);
            fprintf('  Skipping.\n\n');
            continue
        end

        % ================================================================
        %  Load Macroflow reference data
        % ================================================================
        macroData = loadMacroflowData(caseDir);
        if isempty(macroData)
            fprintf('  No Macroflow data found in: %s\n', caseDir);
            fprintf('  Expected files: macroflow_results.csv or macroflow_results.mat\n\n');
            continue
        end

        % ================================================================
        %  Build and solve flowBench network
        % ================================================================
        networkDefFile = fullfile(caseDir, 'network_definition.m');
        if ~isfile(networkDefFile)
            fprintf('  network_definition.m not found in: %s\n', caseDir);
            fprintf('  Skipping.\n\n');
            continue
        end

        try
            % Add case directory to path temporarily
            addpath(caseDir);
            cleanupObj = onCleanup(@() rmpath(caseDir));

            net = network_definition();

            settings = SolverSettings('maxIterations', 1000, ...
                                      'convergenceTol', 1e-7, ...
                                      'verbosity', 0);
            solver = SteadySolver(net, settings);
            solverResults = solver.solve();
        catch ME
            fprintf('  ERROR building/solving network: %s\n\n', ME.message);
            continue
        end

        % ================================================================
        %  Compare results
        % ================================================================
        r.caseName = cn;
        [r.nodeComparison, r.linkComparison] = compareResults( ...
            macroData, solverResults, net, relTolerance);
        r.summary = computeSummary(r.nodeComparison, r.linkComparison);

        results(end+1) = r; %#ok<AGROW>

        % Print summary for this case
        fprintf('  RMS Error:     %.4f %%\n', r.summary.rmsError);
        fprintf('  Max Error:     %.4f %%\n', r.summary.maxError);
        fprintf('  Pass Rate:     %.1f %% (%d/%d)\n', ...
            r.summary.passRate, r.summary.nPassed, r.summary.nProperties);
        fprintf('\n');
    end

    if isempty(results)
        printHelpMessage();
    end
end


% ========================================================================
%  Local functions
% ========================================================================

function macroData = loadMacroflowData(caseDir)
% Load Macroflow results from .mat or .csv file in the case directory.

    macroData = [];

    matFile = fullfile(caseDir, 'macroflow_results.mat');
    csvFile = fullfile(caseDir, 'macroflow_results.csv');

    if isfile(matFile)
        data = load(matFile);
        if isfield(data, 'macroflow')
            macroData = data.macroflow;
        else
            % Use the first struct found in the mat file
            fields = fieldnames(data);
            if ~isempty(fields)
                macroData = data.(fields{1});
            end
        end
    elseif isfile(csvFile)
        macroData = parseMacroflowCSV(csvFile);
    end
end


function macroData = parseMacroflowCSV(csvFile)
% Parse a Macroflow CSV results file.
%
% Expected CSV format:
%   ElementType,ElementName,Property,Value,Unit
%   Node,N1,Pressure,101325,Pa
%   Node,N1,Temperature,300,K
%   Link,Pipe1,MassFlowRate,0.05,kg/s
%   Link,Pipe1,PressureDrop,150,Pa
%   Link,Pipe1,Velocity,3.5,m/s

    macroData = struct();
    macroData.nodes = struct();
    macroData.links = struct();

    try
        fid = fopen(csvFile, 'r');
        if fid == -1
            return
        end
        cleanupFID = onCleanup(@() fclose(fid));

        % Read header line
        headerLine = fgetl(fid);
        if ~ischar(headerLine)
            return
        end

        % Read data lines
        while ~feof(fid)
            line = fgetl(fid);
            if ~ischar(line) || isempty(strtrim(line))
                continue
            end

            parts = strsplit(line, ',');
            if numel(parts) < 4
                continue
            end

            elemType = strtrim(parts{1});
            elemName = strtrim(parts{2});
            propName = strtrim(parts{3});
            value    = str2double(strtrim(parts{4}));

            % Sanitize name for use as struct field
            safeName = matlab.lang.makeValidName(elemName);

            switch lower(elemType)
                case 'node'
                    if ~isfield(macroData.nodes, safeName)
                        macroData.nodes.(safeName) = struct();
                    end
                    macroData.nodes.(safeName).(propName) = value;
                    macroData.nodes.(safeName).originalName = elemName;

                case 'link'
                    if ~isfield(macroData.links, safeName)
                        macroData.links.(safeName) = struct();
                    end
                    macroData.links.(safeName).(propName) = value;
                    macroData.links.(safeName).originalName = elemName;
            end
        end
    catch
        macroData = struct();
        macroData.nodes = struct();
        macroData.links = struct();
    end
end


function [nodeComp, linkComp] = compareResults(macroData, solverResults, net, relTol)
% Compare Macroflow data against flowBench solver results.

    nodeComp = struct('nodeID', {}, 'property', {}, ...
                      'macroflowValue', {}, 'flowBenchValue', {}, ...
                      'absError', {}, 'relErrorPct', {}, 'passed', {});

    linkComp = struct('linkName', {}, 'property', {}, ...
                      'macroflowValue', {}, 'flowBenchValue', {}, ...
                      'absError', {}, 'relErrorPct', {}, 'passed', {});

    % --- Compare nodes ---
    if isfield(macroData, 'nodes') && isstruct(macroData.nodes)
        nodeNames = fieldnames(macroData.nodes);
        for i = 1:numel(nodeNames)
            nf = nodeNames{i};
            nodeData = macroData.nodes.(nf);

            % Try to find matching node in flowBench by name
            fbNodeID = findNodeByName(net, nf, nodeData);
            if isempty(fbNodeID)
                continue
            end

            % Compare pressure
            if isfield(nodeData, 'Pressure') && solverResults.nodeP.isKey(fbNodeID)
                mVal = nodeData.Pressure;
                fVal = solverResults.nodeP(fbNodeID);
                entry = makeCompEntry(fbNodeID, 'Pressure', mVal, fVal, relTol);
                nodeComp(end+1) = entry; %#ok<AGROW>
            end

            % Compare temperature
            if isfield(nodeData, 'Temperature') && solverResults.nodeT.isKey(fbNodeID)
                mVal = nodeData.Temperature;
                fVal = solverResults.nodeT(fbNodeID);
                entry = makeCompEntry(fbNodeID, 'Temperature', mVal, fVal, relTol);
                nodeComp(end+1) = entry; %#ok<AGROW>
            end
        end
    end

    % --- Compare links ---
    if isfield(macroData, 'links') && isstruct(macroData.links)
        linkNames = fieldnames(macroData.links);
        for i = 1:numel(linkNames)
            lf = linkNames{i};
            linkData = macroData.links.(lf);

            fbLinkID = findLinkByName(net, lf, linkData);
            if isempty(fbLinkID)
                continue
            end

            % Compare mass flow rate
            if isfield(linkData, 'MassFlowRate') && solverResults.linkMdot.isKey(fbLinkID)
                mVal = linkData.MassFlowRate;
                fVal = solverResults.linkMdot(fbLinkID);
                entry = makeCompEntry(lf, 'MassFlowRate', mVal, abs(fVal), relTol);
                entry.linkName = lf;
                linkComp(end+1) = entry; %#ok<AGROW>
            end

            % Compare velocity
            if isfield(linkData, 'Velocity') && solverResults.linkVelocity.isKey(fbLinkID)
                mVal = linkData.Velocity;
                fVal = solverResults.linkVelocity(fbLinkID);
                entry = makeCompEntry(lf, 'Velocity', mVal, abs(fVal), relTol);
                entry.linkName = lf;
                linkComp(end+1) = entry; %#ok<AGROW>
            end

            % Compare pressure drop
            if isfield(linkData, 'PressureDrop') && solverResults.linkDP.isKey(fbLinkID)
                mVal = linkData.PressureDrop;
                fVal = solverResults.linkDP(fbLinkID);
                entry = makeCompEntry(lf, 'PressureDrop', mVal, abs(fVal), relTol);
                entry.linkName = lf;
                linkComp(end+1) = entry; %#ok<AGROW>
            end
        end
    end
end


function entry = makeCompEntry(elemID, propName, mVal, fVal, relTol)
% Create a comparison entry struct.

    absErr = abs(fVal - mVal);
    if abs(mVal) > 1e-15
        relErrPct = 100 * absErr / abs(mVal);
    else
        relErrPct = 100 * absErr;
    end
    passed = (relErrPct <= relTol);

    entry.nodeID         = elemID;
    entry.linkName       = elemID;
    entry.property       = propName;
    entry.macroflowValue = mVal;
    entry.flowBenchValue = fVal;
    entry.absError       = absErr;
    entry.relErrorPct    = relErrPct;
    entry.passed         = passed;
end


function summary = computeSummary(nodeComp, linkComp)
% Compute summary statistics from comparison results.

    allRelErrors = [];
    nPassed = 0;
    nTotal  = 0;

    for i = 1:numel(nodeComp)
        allRelErrors(end+1) = nodeComp(i).relErrorPct; %#ok<AGROW>
        nTotal = nTotal + 1;
        if nodeComp(i).passed
            nPassed = nPassed + 1;
        end
    end

    for i = 1:numel(linkComp)
        allRelErrors(end+1) = linkComp(i).relErrorPct; %#ok<AGROW>
        nTotal = nTotal + 1;
        if linkComp(i).passed
            nPassed = nPassed + 1;
        end
    end

    summary.nProperties = nTotal;
    summary.nPassed     = nPassed;
    summary.nFailed     = nTotal - nPassed;

    if nTotal > 0
        summary.rmsError = sqrt(mean(allRelErrors.^2));
        summary.maxError = max(allRelErrors);
        summary.passRate = 100 * nPassed / nTotal;
    else
        summary.rmsError = 0;
        summary.maxError = 0;
        summary.passRate = 100;
    end
end


function nodeID = findNodeByName(net, safeName, nodeData)
% Find a flowBench node ID by matching against safe name or original name.

    nodeID = '';
    nodeIDs = net.getNodeIDs();

    % Try matching original name if available
    origName = '';
    if isstruct(nodeData) && isfield(nodeData, 'originalName')
        origName = nodeData.originalName;
    end

    for i = 1:numel(nodeIDs)
        nid = nodeIDs{i};
        node = net.getNode(nid);
        nodeSafe = matlab.lang.makeValidName(node.name);

        if strcmp(nodeSafe, safeName) || strcmp(node.name, origName) || ...
           strcmpi(node.name, safeName)
            nodeID = nid;
            return
        end
    end
end


function linkID = findLinkByName(net, safeName, linkData)
% Find a flowBench link ID by matching against safe name or original name.

    linkID = '';
    linkIDs = net.getLinkIDs();

    origName = '';
    if isstruct(linkData) && isfield(linkData, 'originalName')
        origName = linkData.originalName;
    end

    for i = 1:numel(linkIDs)
        lid = linkIDs{i};
        link = net.getLink(lid);
        linkSafe = matlab.lang.makeValidName(link.name);

        if strcmp(linkSafe, safeName) || strcmp(link.name, origName) || ...
           strcmpi(link.name, safeName)
            linkID = lid;
            return
        end
    end
end


function printHelpMessage()
% Print instructions on how to add Macroflow comparison data.

    fprintf('\n');
    fprintf('=========================================================\n');
    fprintf('  No Macroflow comparison data found.\n');
    fprintf('=========================================================\n');
    fprintf('\n');
    fprintf('To add comparison data:\n');
    fprintf('  1. Create a subdirectory under validation/macroflow_data/\n');
    fprintf('     with the case name (e.g., macroflow_data/my_case/)\n');
    fprintf('  2. Place the following files in that directory:\n');
    fprintf('     a) network_definition.m  - MATLAB function that returns\n');
    fprintf('        a FlowNetwork object built with flowBench classes\n');
    fprintf('     b) macroflow_results.csv (or .mat) - reference data from\n');
    fprintf('        Macroflow with columns:\n');
    fprintf('        ElementType,ElementName,Property,Value,Unit\n');
    fprintf('  3. Run: compare_to_macroflow(''my_case'')\n');
    fprintf('\n');
    fprintf('See validation/macroflow_data/README.md for full details.\n');
    fprintf('=========================================================\n');
end
