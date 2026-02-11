classdef ResultsTable < handle
    % ResultsTable  Tabular display of flow network simulation results.
    %
    %   Displays node and link results in a UIFigure with two tabs.
    %   Supports export to CSV and clipboard for pasting into Excel.
    %
    %   Example:
    %       rt = ResultsTable(network);
    %       rt.show();
    %       rt.refresh();
    %       rt.exportCSV('results');
    %       rt.copyToClipboard('nodes');
    %
    %   See also FlowNetwork, PlotManager, ExportUtils.

    % -----------------------------------------------------------------
    %  Properties
    % -----------------------------------------------------------------
    properties
        network         % FlowNetwork handle
        fig             % uifigure handle
        nodeTable       % uitable handle for node results
        linkTable       % uitable handle for link results
    end

    % -----------------------------------------------------------------
    %  Constructor
    % -----------------------------------------------------------------
    methods
        function obj = ResultsTable(network)
            % ResultsTable  Construct with a reference to the network.
            %
            %   rt = ResultsTable(net)

            if nargin >= 1 && ~isempty(network)
                obj.network = network;
            end
        end
    end

    % -----------------------------------------------------------------
    %  Public methods
    % -----------------------------------------------------------------
    methods
        function show(obj)
            % show  Create the results window with node and link tabs.
            %
            %   rt.show()
            %
            %   Creates a uifigure (800x600) with two tabs:
            %     Node Results: Name, Pressure, Temperature, Heat Gen, Mass Gen
            %     Link Results: Name, Type, From, To, Mass Flow, Velocity,
            %                   Reynolds, Pressure Drop, Mach, Heat Transfer,
            %                   Multiplier

            obj.validateNetwork();

            % Close existing figure if open
            if ~isempty(obj.fig) && isvalid(obj.fig)
                close(obj.fig);
            end

            % Create UIFigure
            obj.fig = uifigure('Name', 'flowBench - Results', ...
                'Position', [100 100 800 600]);

            % Create tab group
            tabGroup = uitabgroup(obj.fig, ...
                'Position', [10 10 780 580]);

            % --- Node Results tab ---
            nodeTab = uitab(tabGroup, 'Title', 'Node Results');
            obj.nodeTable = uitable(nodeTab, ...
                'Position', [10 10 760 540], ...
                'ColumnSortable', true);

            % --- Link Results tab ---
            linkTab = uitab(tabGroup, 'Title', 'Link Results');
            obj.linkTable = uitable(linkTab, ...
                'Position', [10 10 760 540], ...
                'ColumnSortable', true);

            % Populate tables
            obj.refresh();
        end

        function refresh(obj)
            % refresh  Update tables with latest results from the network.
            %
            %   rt.refresh()

            obj.validateNetwork();

            if isempty(obj.fig) || ~isvalid(obj.fig)
                warning('ResultsTable:NoFigure', ...
                    'Results window is not open. Call show() first.');
                return
            end

            obj.populateNodeTable();
            obj.populateLinkTable();
        end

        function exportCSV(obj, filepath)
            % exportCSV  Export both tables to CSV files.
            %
            %   rt.exportCSV('results')
            %   rt.exportCSV('/path/to/output')
            %
            %   Creates two files:
            %     <filepath>_nodes.csv
            %     <filepath>_links.csv

            arguments
                obj
                filepath (1,:) char
            end

            obj.validateNetwork();

            % Build data
            [nodeData, nodeHeaders] = obj.buildNodeData();
            [linkData, linkHeaders] = obj.buildLinkData();

            % Remove extension if user provided one
            [fdir, fname, ~] = fileparts(filepath);
            basePath = fullfile(fdir, fname);

            % Export nodes
            nodeFile = [basePath '_nodes.csv'];
            obj.writeCellArrayCSV(nodeHeaders, nodeData, nodeFile);
            fprintf('Node results exported to: %s\n', nodeFile);

            % Export links
            linkFile = [basePath '_links.csv'];
            obj.writeCellArrayCSV(linkHeaders, linkData, linkFile);
            fprintf('Link results exported to: %s\n', linkFile);
        end

        function copyToClipboard(obj, whichTable)
            % copyToClipboard  Copy table data to clipboard in tab-delimited format.
            %
            %   rt.copyToClipboard('nodes')   % copy node results
            %   rt.copyToClipboard('links')   % copy link results

            arguments
                obj
                whichTable (1,:) char {mustBeMember(whichTable, {'nodes', 'links'})}
            end

            obj.validateNetwork();

            switch whichTable
                case 'nodes'
                    [data, headers] = obj.buildNodeData();
                case 'links'
                    [data, headers] = obj.buildLinkData();
            end

            % Build tab-delimited string
            str = strjoin(headers, '\t');
            str = [str, newline];

            for r = 1:size(data, 1)
                row = data(r, :);
                rowStrs = cell(1, numel(row));
                for c = 1:numel(row)
                    val = row{c};
                    if isnumeric(val)
                        rowStrs{c} = num2str(val);
                    else
                        rowStrs{c} = char(string(val));
                    end
                end
                str = [str, strjoin(rowStrs, '\t'), newline]; %#ok<AGROW>
            end

            clipboard('copy', str);
            fprintf('Copied %s results to clipboard (%d rows).\n', whichTable, size(data, 1));
        end
    end

    % -----------------------------------------------------------------
    %  Private helpers
    % -----------------------------------------------------------------
    methods (Access = private)
        function validateNetwork(obj)
            % validateNetwork  Ensure the network is set and valid.

            if isempty(obj.network) || ~isvalid(obj.network)
                error('ResultsTable:NoNetwork', ...
                    'ResultsTable requires a valid FlowNetwork. Set obj.network first.');
            end
        end

        function populateNodeTable(obj)
            % populateNodeTable  Fill the node uitable with current data.

            [data, headers] = obj.buildNodeData();

            if isempty(data)
                obj.nodeTable.Data = {};
                obj.nodeTable.ColumnName = headers;
                return
            end

            obj.nodeTable.Data = data;
            obj.nodeTable.ColumnName = headers;
        end

        function populateLinkTable(obj)
            % populateLinkTable  Fill the link uitable with current data.

            [data, headers] = obj.buildLinkData();

            if isempty(data)
                obj.linkTable.Data = {};
                obj.linkTable.ColumnName = headers;
                return
            end

            obj.linkTable.Data = data;
            obj.linkTable.ColumnName = headers;
        end

        function [data, headers] = buildNodeData(obj)
            % buildNodeData  Build cell array of node results.

            net = obj.network;
            us = net.unitSystem;
            nodeIDs = net.getNodeIDs();
            nNodes = numel(nodeIDs);

            pUnit = us.getDisplayUnit('pressure');
            tUnit = us.getDisplayUnit('temperature');
            hUnit = us.getDisplayUnit('heatRate');
            mUnit = us.getDisplayUnit('massFlowRate');

            headers = {sprintf('Name'), ...
                       sprintf('Pressure (%s)', pUnit), ...
                       sprintf('Temperature (%s)', tUnit), ...
                       sprintf('Heat Generation (%s)', hUnit), ...
                       sprintf('Mass Generation (%s)', mUnit)};

            data = cell(nNodes, 5);

            for k = 1:nNodes
                node = net.getNode(nodeIDs{k});

                % Name
                if ~isempty(node.name)
                    data{k, 1} = node.name;
                else
                    data{k, 1} = node.id;
                end

                % Pressure (convert from SI)
                data{k, 2} = obj.convertValue(us, node.pressure, 'pressure', 'Pa', pUnit);

                % Temperature (convert from SI)
                data{k, 3} = obj.convertValue(us, node.temperature, 'temperature', 'K', tUnit);

                % Heat Generation (convert from SI)
                data{k, 4} = obj.convertValue(us, node.heatGeneration, 'heatRate', 'W', hUnit);

                % Mass Generation (convert from SI)
                data{k, 5} = obj.convertValue(us, node.massGeneration, 'massFlowRate', 'kg_s', mUnit);
            end
        end

        function [data, headers] = buildLinkData(obj)
            % buildLinkData  Build cell array of link results.

            net = obj.network;
            us = net.unitSystem;
            linkIDs = net.getLinkIDs();
            nLinks = numel(linkIDs);

            mUnit = us.getDisplayUnit('massFlowRate');
            vUnit = us.getDisplayUnit('velocity');
            pUnit = us.getDisplayUnit('pressure');
            hUnit = us.getDisplayUnit('heatRate');

            headers = {'Name', 'Type', 'From Node', 'To Node', ...
                       sprintf('Mass Flow Rate (%s)', mUnit), ...
                       sprintf('Velocity (%s)', vUnit), ...
                       'Reynolds', ...
                       sprintf('Pressure Drop (%s)', pUnit), ...
                       'Mach Number', ...
                       sprintf('Heat Transfer Rate (%s)', hUnit), ...
                       'Multiplier'};

            data = cell(nLinks, 11);

            for k = 1:nLinks
                link = net.getLink(linkIDs{k});

                % Name
                if ~isempty(link.name)
                    data{k, 1} = link.name;
                else
                    data{k, 1} = link.id;
                end

                % Type
                data{k, 2} = link.type;

                % From Node
                data{k, 3} = obj.resolveNodeName(net, link.nodeFromID);

                % To Node
                data{k, 4} = obj.resolveNodeName(net, link.nodeToID);

                % Mass Flow Rate
                data{k, 5} = obj.convertValue(us, link.massFlowRate, 'massFlowRate', 'kg_s', mUnit);

                % Velocity
                data{k, 6} = obj.convertValue(us, link.velocity, 'velocity', 'm_s', vUnit);

                % Reynolds
                data{k, 7} = link.reynoldsNumber;

                % Pressure Drop
                data{k, 8} = obj.convertValue(us, link.pressureDrop, 'pressure', 'Pa', pUnit);

                % Mach Number
                data{k, 9} = obj.computeMachNumber(net, link);

                % Heat Transfer Rate
                data{k, 10} = obj.convertValue(us, link.heatTransferRate, 'heatRate', 'W', hUnit);

                % Multiplier
                data{k, 11} = link.multiplier;
            end
        end

        function val = convertValue(~, us, value, quantity, fromUnit, toUnit)
            % convertValue  Safe unit conversion that handles edge cases.

            try
                val = us.convert(value, quantity, fromUnit, toUnit);
            catch
                val = value;
            end
            % Round for display
            val = round(val, 6);
        end

        function name = resolveNodeName(~, net, nodeID)
            % resolveNodeName  Get display name for a node ID.

            if isempty(nodeID)
                name = '(disconnected)';
                return
            end
            try
                node = net.getNode(nodeID);
                if ~isempty(node.name)
                    name = node.name;
                else
                    name = nodeID;
                end
            catch
                name = nodeID;
            end
        end

        function mach = computeMachNumber(~, net, link)
            % computeMachNumber  Compute Mach number for a link.

            mach = 0;
            if link.velocity == 0
                return
            end

            try
                fluid = net.fluid;
                if isempty(fluid)
                    return
                end

                % Get upstream node conditions
                if ~isempty(link.nodeFromID) && net.nodes.isKey(link.nodeFromID)
                    fromNode = net.getNode(link.nodeFromID);
                    P = fromNode.pressure;
                    T = fromNode.temperature;
                else
                    P = net.ambientP;
                    T = net.ambientT;
                end

                a = fluid.speedOfSound(P, T);
                if a > 0
                    mach = abs(link.velocity) / a;
                end
            catch
                mach = 0;
            end
        end

        function writeCellArrayCSV(~, headers, data, filepath)
            % writeCellArrayCSV  Write headers and cell array to CSV file.

            fid = fopen(filepath, 'w');
            if fid == -1
                error('ResultsTable:FileError', ...
                    'Cannot open file for writing: %s', filepath);
            end

            cleanupObj = onCleanup(@() fclose(fid));

            % Write header row
            for c = 1:numel(headers)
                if c > 1
                    fprintf(fid, ',');
                end
                fprintf(fid, '"%s"', headers{c});
            end
            fprintf(fid, '\n');

            % Write data rows
            for r = 1:size(data, 1)
                for c = 1:size(data, 2)
                    if c > 1
                        fprintf(fid, ',');
                    end
                    val = data{r, c};
                    if isnumeric(val)
                        if val == round(val) && abs(val) < 1e10
                            fprintf(fid, '%g', val);
                        else
                            fprintf(fid, '%.6g', val);
                        end
                    else
                        % Escape double quotes in string values
                        strVal = char(string(val));
                        strVal = strrep(strVal, '"', '""');
                        fprintf(fid, '"%s"', strVal);
                    end
                end
                fprintf(fid, '\n');
            end
        end
    end
end
