classdef PlotManager < handle
    % PlotManager  Publication-quality plotting for flow network results.
    %
    %   PlotManager creates and manages figures for visualizing simulation
    %   results from a FlowNetwork.  All plots use MATLAB figure() (not
    %   uifigure) for maximum compatibility and print quality.
    %
    %   Example:
    %       pm = PlotManager(network);
    %       pm.plotPressureProfile(linkIDs);
    %       pm.plotFlowDistribution();
    %       pm.plotConvergence();
    %       pm.closeAll();
    %
    %   See also FlowNetwork, ResultsTable, ExportUtils.

    % -----------------------------------------------------------------
    %  Properties
    % -----------------------------------------------------------------
    properties
        network         % FlowNetwork handle
        figures   cell = {}   % Cell array of figure handles
    end

    % -----------------------------------------------------------------
    %  Constructor
    % -----------------------------------------------------------------
    methods
        function obj = PlotManager(network)
            % PlotManager  Construct with a reference to the network.
            %
            %   pm = PlotManager(net)

            if nargin >= 1 && ~isempty(network)
                obj.network = network;
            end
        end
    end

    % -----------------------------------------------------------------
    %  Public plotting methods
    % -----------------------------------------------------------------
    methods
        function fig = plotPressureProfile(obj, linkIDs)
            % plotPressureProfile  X-Y plot of pressure along a flow path.
            %
            %   fig = pm.plotPressureProfile(linkIDs)
            %
            %   linkIDs - cell array of link IDs defining the flow path
            %             (in order from upstream to downstream).
            %   X axis  = cumulative distance along the path (m).
            %   Y axis  = static pressure (Pa).

            arguments
                obj
                linkIDs (1,:) cell
            end

            obj.validateNetwork();

            net = obj.network;
            us = net.unitSystem;

            % Build cumulative distance and pressure arrays
            cumDist = 0;
            xVals = cumDist;
            % Start with the from-node of the first link
            firstLink = net.getLink(linkIDs{1});
            firstNode = net.getNode(firstLink.nodeFromID);
            pVals = firstNode.pressure;
            names = {obj.safeNodeName(firstNode)};

            for k = 1:numel(linkIDs)
                link = net.getLink(linkIDs{k});
                cumDist = cumDist + link.length;
                xVals(end+1) = cumDist; %#ok<AGROW>

                toNode = net.getNode(link.nodeToID);
                pVals(end+1) = toNode.pressure; %#ok<AGROW>
                names{end+1} = obj.safeNodeName(toNode); %#ok<AGROW>
            end

            % Convert to display units
            pUnit = us.getDisplayUnit('pressure');
            pDisplay = zeros(size(pVals));
            for k = 1:numel(pVals)
                pDisplay(k) = us.convert(pVals(k), 'pressure', 'Pa', pUnit);
            end

            lUnit = us.getDisplayUnit('length');
            xDisplay = zeros(size(xVals));
            for k = 1:numel(xVals)
                xDisplay(k) = us.convert(xVals(k), 'length', 'm', lUnit);
            end

            % Create figure
            fig = figure('Name', 'Pressure Profile', 'NumberTitle', 'off');
            obj.figures{end+1} = fig;

            plot(xDisplay, pDisplay, '-o', 'LineWidth', 1.5, ...
                'MarkerSize', 6, 'MarkerFaceColor', [0.2 0.4 0.8]);
            xlabel(sprintf('Cumulative Distance (%s)', lUnit));
            ylabel(sprintf('Pressure (%s)', pUnit));
            title('Pressure Profile Along Flow Path');
            grid on;

            % Add node name labels
            for k = 1:numel(names)
                text(xDisplay(k), pDisplay(k), ['  ' names{k}], ...
                    'FontSize', 8, 'VerticalAlignment', 'bottom');
            end

            legend('Pressure', 'Location', 'best');
        end

        function fig = plotTemperatureProfile(obj, linkIDs)
            % plotTemperatureProfile  X-Y plot of temperature along a flow path.
            %
            %   fig = pm.plotTemperatureProfile(linkIDs)
            %
            %   linkIDs - cell array of link IDs defining the flow path.
            %   X axis  = cumulative distance (m).
            %   Y axis  = temperature (K).

            arguments
                obj
                linkIDs (1,:) cell
            end

            obj.validateNetwork();

            net = obj.network;
            us = net.unitSystem;

            % Build cumulative distance and temperature arrays
            cumDist = 0;
            xVals = cumDist;
            firstLink = net.getLink(linkIDs{1});
            firstNode = net.getNode(firstLink.nodeFromID);
            tVals = firstNode.temperature;
            names = {obj.safeNodeName(firstNode)};

            for k = 1:numel(linkIDs)
                link = net.getLink(linkIDs{k});
                cumDist = cumDist + link.length;
                xVals(end+1) = cumDist; %#ok<AGROW>

                toNode = net.getNode(link.nodeToID);
                tVals(end+1) = toNode.temperature; %#ok<AGROW>
                names{end+1} = obj.safeNodeName(toNode); %#ok<AGROW>
            end

            % Convert to display units
            tUnit = us.getDisplayUnit('temperature');
            tDisplay = zeros(size(tVals));
            for k = 1:numel(tVals)
                tDisplay(k) = us.convert(tVals(k), 'temperature', 'K', tUnit);
            end

            lUnit = us.getDisplayUnit('length');
            xDisplay = zeros(size(xVals));
            for k = 1:numel(xVals)
                xDisplay(k) = us.convert(xVals(k), 'length', 'm', lUnit);
            end

            % Create figure
            fig = figure('Name', 'Temperature Profile', 'NumberTitle', 'off');
            obj.figures{end+1} = fig;

            plot(xDisplay, tDisplay, '-s', 'LineWidth', 1.5, ...
                'Color', [0.85 0.33 0.1], ...
                'MarkerSize', 6, 'MarkerFaceColor', [0.85 0.33 0.1]);
            xlabel(sprintf('Cumulative Distance (%s)', lUnit));
            ylabel(sprintf('Temperature (%s)', tUnit));
            title('Temperature Profile Along Flow Path');
            grid on;

            % Add node name labels
            for k = 1:numel(names)
                text(xDisplay(k), tDisplay(k), ['  ' names{k}], ...
                    'FontSize', 8, 'VerticalAlignment', 'bottom');
            end

            legend('Temperature', 'Location', 'best');
        end

        function fig = plotFlowDistribution(obj)
            % plotFlowDistribution  Bar chart of mass flow rates for all links.
            %
            %   fig = pm.plotFlowDistribution()
            %
            %   Links are sorted by absolute mass flow rate magnitude
            %   (largest first).

            obj.validateNetwork();

            net = obj.network;
            us = net.unitSystem;
            linkIDs = net.getLinkIDs();
            nLinks = numel(linkIDs);

            linkNames = cell(nLinks, 1);
            mdotVals = zeros(nLinks, 1);

            for k = 1:nLinks
                link = net.getLink(linkIDs{k});
                linkNames{k} = obj.safeLinkName(link, k);
                mdotVals(k) = link.massFlowRate;
            end

            % Sort by absolute magnitude (descending)
            [~, sortIdx] = sort(abs(mdotVals), 'descend');
            linkNames = linkNames(sortIdx);
            mdotVals = mdotVals(sortIdx);

            % Convert to display units
            mUnit = us.getDisplayUnit('massFlowRate');
            mdotDisplay = zeros(size(mdotVals));
            for k = 1:nLinks
                mdotDisplay(k) = us.convert(mdotVals(k), 'massFlowRate', 'kg_s', mUnit);
            end

            % Create figure
            fig = figure('Name', 'Flow Distribution', 'NumberTitle', 'off');
            obj.figures{end+1} = fig;

            barColors = zeros(nLinks, 3);
            for k = 1:nLinks
                if mdotDisplay(k) >= 0
                    barColors(k, :) = [0.2 0.6 0.9];
                else
                    barColors(k, :) = [0.9 0.3 0.2];
                end
            end

            bh = bar(mdotDisplay);
            bh.FaceColor = 'flat';
            bh.CData = barColors;

            set(gca, 'XTick', 1:nLinks, 'XTickLabel', linkNames);
            xtickangle(45);
            ylabel(sprintf('Mass Flow Rate (%s)', mUnit));
            title('Flow Distribution Across All Links');
            grid on;
            legend({'Flow Rate'}, 'Location', 'best');
        end

        function fig = plotPressureBar(obj)
            % plotPressureBar  Bar chart of node pressures.
            %
            %   fig = pm.plotPressureBar()

            obj.validateNetwork();

            net = obj.network;
            us = net.unitSystem;
            nodeIDs = net.getNodeIDs();
            nNodes = numel(nodeIDs);

            nodeNames = cell(nNodes, 1);
            pVals = zeros(nNodes, 1);
            isBnd = false(nNodes, 1);

            for k = 1:nNodes
                node = net.getNode(nodeIDs{k});
                nodeNames{k} = obj.safeNodeName(node);
                pVals(k) = node.pressure;
                isBnd(k) = node.isBoundary;
            end

            % Convert to display units
            pUnit = us.getDisplayUnit('pressure');
            pDisplay = zeros(size(pVals));
            for k = 1:nNodes
                pDisplay(k) = us.convert(pVals(k), 'pressure', 'Pa', pUnit);
            end

            % Create figure
            fig = figure('Name', 'Node Pressures', 'NumberTitle', 'off');
            obj.figures{end+1} = fig;

            barColors = zeros(nNodes, 3);
            for k = 1:nNodes
                if isBnd(k)
                    barColors(k, :) = [0.85 0.33 0.1];   % orange for boundary
                else
                    barColors(k, :) = [0.2 0.6 0.9];     % blue for internal
                end
            end

            bh = bar(pDisplay);
            bh.FaceColor = 'flat';
            bh.CData = barColors;

            set(gca, 'XTick', 1:nNodes, 'XTickLabel', nodeNames);
            xtickangle(45);
            ylabel(sprintf('Pressure (%s)', pUnit));
            title('Node Pressures');
            grid on;

            % Legend entries
            hold on;
            hBnd = bar(NaN, 'FaceColor', [0.85 0.33 0.1]);
            hInt = bar(NaN, 'FaceColor', [0.2 0.6 0.9]);
            legend([hBnd, hInt], {'Boundary', 'Internal'}, 'Location', 'best');
            hold off;
        end

        function fig = plotConvergence(obj)
            % plotConvergence  Plot residual history from solver.
            %
            %   fig = pm.plotConvergence()
            %
            %   Reads residual history from network.results.  Expected
            %   fields: residualHistory (struct array or numeric vector).
            %   Falls back to iteration count vs residual value.

            obj.validateNetwork();

            net = obj.network;
            res = net.results;

            % Try to find residual data in multiple possible formats
            massRes = [];
            momRes = [];
            iterVec = [];

            if isfield(res, 'residualHistory')
                rh = res.residualHistory;
                if isstruct(rh)
                    % Struct array with fields per iteration
                    nIter = numel(rh);
                    iterVec = 1:nIter;
                    if isfield(rh, 'massResidual')
                        massRes = [rh.massResidual];
                    end
                    if isfield(rh, 'momentumResidual')
                        momRes = [rh.momentumResidual];
                    end
                elseif isnumeric(rh)
                    % Simple numeric vector of global residuals
                    nIter = numel(rh);
                    iterVec = 1:nIter;
                    massRes = rh;
                end
            elseif isfield(res, 'massResidualHistory')
                massRes = res.massResidualHistory;
                iterVec = 1:numel(massRes);
            elseif isfield(res, 'convergenceHistory')
                ch = res.convergenceHistory;
                if isnumeric(ch)
                    massRes = ch;
                    iterVec = 1:numel(ch);
                end
            end

            if isempty(massRes) && isempty(momRes)
                warning('PlotManager:NoResidualData', ...
                    'No residual history found in network.results. Cannot plot convergence.');
                fig = figure('Name', 'Convergence', 'NumberTitle', 'off');
                obj.figures{end+1} = fig;
                text(0.5, 0.5, 'No convergence data available', ...
                    'HorizontalAlignment', 'center', 'FontSize', 14, ...
                    'Units', 'normalized');
                axis off;
                return
            end

            % Create figure
            fig = figure('Name', 'Convergence History', 'NumberTitle', 'off');
            obj.figures{end+1} = fig;

            hasPlotted = false;
            hold on;
            if ~isempty(massRes)
                semilogy(iterVec, massRes, '-o', 'LineWidth', 1.5, ...
                    'MarkerSize', 3, 'DisplayName', 'Mass Residual');
                hasPlotted = true;
            end
            if ~isempty(momRes)
                semilogy(iterVec, momRes, '-s', 'LineWidth', 1.5, ...
                    'MarkerSize', 3, 'DisplayName', 'Momentum Residual');
                hasPlotted = true;
            end

            % Add convergence tolerance line if available
            if ~isempty(net.solverSettings) && isprop(net.solverSettings, 'convergenceTol')
                tol = net.solverSettings.convergenceTol;
                yline(tol, '--r', sprintf('Tolerance = %.1e', tol), ...
                    'LineWidth', 1.0, 'DisplayName', 'Convergence Tolerance');
            end
            hold off;

            if hasPlotted
                set(gca, 'YScale', 'log');
            end

            xlabel('Iteration');
            ylabel('Residual');
            title('Solver Convergence History');
            grid on;
            legend('Location', 'best');
        end

        function fig = plotFanOperatingPoint(obj, fanLinkID)
            % plotFanOperatingPoint  Overlay fan curve with system curve.
            %
            %   fig = pm.plotFanOperatingPoint(fanLinkID)
            %
            %   fanLinkID - ID of the link that carries a Fan component.
            %   The fan curve is plotted as dP vs Q.  The system curve is
            %   estimated from the current operating point assuming a
            %   parabolic system characteristic (dP ~ Q^2).
            %   The operating point is marked.

            arguments
                obj
                fanLinkID (1,:) char
            end

            obj.validateNetwork();

            net = obj.network;
            link = net.getLink(fanLinkID);

            if isempty(link.component) || ~isa(link.component, 'Fan')
                error('PlotManager:NotAFan', ...
                    'Link ''%s'' does not have a Fan component.', fanLinkID);
            end

            fan = link.component;
            fluid = net.fluid;

            % Current operating point
            mdot_op = link.massFlowRate;
            fromNode = net.getNode(link.nodeFromID);
            P_inlet = fromNode.pressure;
            T_inlet = fromNode.temperature;
            rho = fluid.density(P_inlet, T_inlet);

            Q_op = abs(mdot_op) / rho;                 % m^3/s
            dP_op = abs(link.pressureDrop);              % Pa (pressure rise)

            % Generate fan curve
            Q_max = fan.maxFlowRate * 1.2;              % extend slightly beyond max
            Q_vec = linspace(0, Q_max, 200);
            dP_fan = zeros(size(Q_vec));

            for k = 1:numel(Q_vec)
                mdot_k = Q_vec(k) * rho;
                dP_k = fan.computePressureDrop(mdot_k, fluid, P_inlet, T_inlet);
                dP_fan(k) = abs(dP_k);   % convert to positive pressure rise
            end

            % Generate system curve: dP_sys = K_sys * Q^2
            % K_sys estimated from operating point
            if Q_op > 0
                K_sys = dP_op / Q_op^2;
            else
                K_sys = 0;
            end
            dP_sys = K_sys * Q_vec.^2;

            % Create figure
            fig = figure('Name', 'Fan Operating Point', 'NumberTitle', 'off');
            obj.figures{end+1} = fig;

            plot(Q_vec, dP_fan, '-b', 'LineWidth', 2, 'DisplayName', 'Fan Curve');
            hold on;
            plot(Q_vec, dP_sys, '-r', 'LineWidth', 2, 'DisplayName', 'System Curve');
            plot(Q_op, dP_op, 'ko', 'MarkerSize', 10, 'MarkerFaceColor', 'g', ...
                'LineWidth', 2, 'DisplayName', 'Operating Point');
            hold off;

            xlabel('Volumetric Flow Rate (m^3/s)');
            ylabel('Pressure Rise (Pa)');
            title(sprintf('Fan Operating Point: %s', obj.safeLinkName(link, 0)));
            grid on;
            legend('Location', 'best');

            % Add annotation for operating point
            opStr = sprintf('  Q = %.4f m^3/s\n  dP = %.1f Pa', Q_op, dP_op);
            text(Q_op, dP_op, opStr, 'FontSize', 9, ...
                'VerticalAlignment', 'bottom', 'HorizontalAlignment', 'left');
        end

        function fig = plotCustomXY(obj, xQuantity, yQuantity, entityIDs)
            % plotCustomXY  General X-Y plot for any two quantities.
            %
            %   fig = pm.plotCustomXY(xQuantity, yQuantity, entityIDs)
            %
            %   xQuantity, yQuantity - property names on nodes or links.
            %     Node properties: 'pressure', 'temperature', 'heatGeneration',
            %                      'massGeneration'
            %     Link properties: 'massFlowRate', 'velocity', 'reynoldsNumber',
            %                      'pressureDrop', 'heatTransferRate', 'length',
            %                      'diameter'
            %   entityIDs - cell array of node or link IDs.
            %     All IDs must refer to the same entity type (all nodes or
            %     all links).

            arguments
                obj
                xQuantity (1,:) char
                yQuantity (1,:) char
                entityIDs (1,:) cell
            end

            obj.validateNetwork();

            net = obj.network;
            nEntities = numel(entityIDs);

            if nEntities == 0
                error('PlotManager:NoEntities', 'entityIDs must be non-empty.');
            end

            xVals = zeros(nEntities, 1);
            yVals = zeros(nEntities, 1);
            labels = cell(nEntities, 1);

            % Determine whether these are node IDs or link IDs
            isNodeEntity = net.nodes.isKey(entityIDs{1});

            for k = 1:nEntities
                if isNodeEntity
                    entity = net.getNode(entityIDs{k});
                    labels{k} = obj.safeNodeName(entity);
                else
                    entity = net.getLink(entityIDs{k});
                    labels{k} = obj.safeLinkName(entity, k);
                end

                xVals(k) = obj.getEntityProperty(entity, xQuantity);
                yVals(k) = obj.getEntityProperty(entity, yQuantity);
            end

            % Create figure
            fig = figure('Name', sprintf('%s vs %s', yQuantity, xQuantity), ...
                'NumberTitle', 'off');
            obj.figures{end+1} = fig;

            plot(xVals, yVals, 'o-', 'LineWidth', 1.5, ...
                'MarkerSize', 8, 'MarkerFaceColor', [0.2 0.4 0.8]);

            % Add labels for each point
            for k = 1:nEntities
                text(xVals(k), yVals(k), ['  ' labels{k}], ...
                    'FontSize', 8, 'VerticalAlignment', 'bottom');
            end

            xlabel(PlotManager.prettifyQuantityName(xQuantity));
            ylabel(PlotManager.prettifyQuantityName(yQuantity));
            title(sprintf('%s vs %s', ...
                PlotManager.prettifyQuantityName(yQuantity), ...
                PlotManager.prettifyQuantityName(xQuantity)));
            grid on;
            legend('Data', 'Location', 'best');
        end

        function closeAll(obj)
            % closeAll  Close all figures managed by this PlotManager.
            %
            %   pm.closeAll()

            for k = 1:numel(obj.figures)
                fig = obj.figures{k};
                if isgraphics(fig) && isvalid(fig)
                    close(fig);
                end
            end
            obj.figures = {};
        end
    end

    % -----------------------------------------------------------------
    %  Private helpers
    % -----------------------------------------------------------------
    methods (Access = private)
        function validateNetwork(obj)
            % validateNetwork  Ensure the network is set and valid.

            if isempty(obj.network) || ~isvalid(obj.network)
                error('PlotManager:NoNetwork', ...
                    'PlotManager requires a valid FlowNetwork. Set obj.network first.');
            end
        end

        function val = getEntityProperty(~, entity, propName)
            % getEntityProperty  Read a named property from a node or link.

            if isprop(entity, propName)
                val = entity.(propName);
            else
                error('PlotManager:InvalidProperty', ...
                    'Entity of class ''%s'' does not have property ''%s''.', ...
                    class(entity), propName);
            end
        end

        function n = safeNodeName(~, node)
            % safeNodeName  Return a display name for a node.

            if ~isempty(node.name)
                n = node.name;
            else
                n = node.id(1:min(8, numel(node.id)));
            end
        end

        function n = safeLinkName(~, link, idx)
            % safeLinkName  Return a display name for a link.

            if ~isempty(link.name)
                n = link.name;
            elseif nargin >= 3 && idx > 0
                n = sprintf('Link %d', idx);
            else
                n = link.id(1:min(8, numel(link.id)));
            end
        end
    end

    % -----------------------------------------------------------------
    %  Static helpers
    % -----------------------------------------------------------------
    methods (Static, Access = private)
        function pretty = prettifyQuantityName(name)
            % prettifyQuantityName  Convert camelCase property to Title Case.

            % Insert spaces before uppercase letters
            pretty = regexprep(name, '([a-z])([A-Z])', '$1 $2');
            % Capitalize first letter
            if ~isempty(pretty)
                pretty(1) = upper(pretty(1));
            end
        end
    end
end
