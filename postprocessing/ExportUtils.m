classdef ExportUtils
    % ExportUtils  Static utility class for exporting images, CSV, and clipboard data.
    %
    %   Provides static methods for exporting figures, axes, and canvases
    %   to image files, data to CSV, and table data to the clipboard.
    %
    %   Example:
    %       ExportUtils.exportImage(fig, 'output.png', 'png');
    %       ExportUtils.exportCSV(myTable, 'data.csv');
    %       ExportUtils.copyTableToClipboard(cellData);
    %       ExportUtils.exportNetworkImage(canvas, 'network.png', 'png', 'visible');
    %
    %   See also PlotManager, ResultsTable, FlowAnimation.

    methods (Static)
        function exportImage(fig_or_axes, filepath, format)
            % exportImage  Export a figure or axes to an image file.
            %
            %   ExportUtils.exportImage(fig, 'output.png', 'png')
            %   ExportUtils.exportImage(ax, 'output.jpg', 'jpg')
            %
            %   Supported formats: 'bmp', 'gif', 'jpg', 'png', 'tif'
            %
            %   Uses exportgraphics when available (R2020a+), otherwise
            %   falls back to print.  Works with both figure() and uifigure().

            arguments
                fig_or_axes
                filepath    (1,:) char
                format      (1,:) char {mustBeMember(format, ...
                    {'bmp', 'gif', 'jpg', 'png', 'tif'})} = 'png'
            end

            % Ensure correct file extension
            [fdir, fname, ~] = fileparts(filepath);
            filepath = fullfile(fdir, [fname '.' format]);

            % Determine the target object
            if isa(fig_or_axes, 'matlab.ui.Figure') || ...
                    isa(fig_or_axes, 'matlab.graphics.axis.Axes')
                target = fig_or_axes;
            elseif isgraphics(fig_or_axes)
                target = fig_or_axes;
            else
                error('ExportUtils:InvalidInput', ...
                    'First argument must be a figure or axes handle.');
            end

            % Try exportgraphics first (R2020a+)
            useExportGraphics = exist('exportgraphics', 'file') == 2;

            if useExportGraphics
                try
                    switch format
                        case {'jpg', 'png', 'tif', 'bmp', 'gif'}
                            exportgraphics(target, filepath, ...
                                'Resolution', 300);
                    end
                    fprintf('Image exported to: %s\n', filepath);
                    return
                catch me
                    warning('ExportUtils:ExportGraphicsFailed', ...
                        'exportgraphics failed (%s). Falling back to print.', ...
                        me.message);
                end
            end

            % Fallback: use print (requires figure handle)
            if isa(fig_or_axes, 'matlab.graphics.axis.Axes')
                figH = ancestor(fig_or_axes, 'figure');
            else
                figH = fig_or_axes;
            end

            if isempty(figH) || ~isgraphics(figH)
                error('ExportUtils:NoFigure', ...
                    'Could not determine figure handle for export.');
            end

            switch format
                case 'png'
                    printFormat = '-dpng';
                case 'jpg'
                    printFormat = '-djpeg';
                case 'tif'
                    printFormat = '-dtiff';
                case 'bmp'
                    printFormat = '-dbmp';
                case 'gif'
                    % GIF requires frame capture
                    ExportUtils.exportAsGIF(figH, filepath);
                    return
            end

            print(figH, filepath, printFormat, '-r300');
            fprintf('Image exported to: %s\n', filepath);
        end

        function exportCSV(data, filepath)
            % exportCSV  Write data to a CSV file.
            %
            %   ExportUtils.exportCSV(tbl, 'output.csv')      % MATLAB table
            %   ExportUtils.exportCSV(cellArray, 'output.csv') % cell array
            %
            %   If data is a MATLAB table, uses writetable.
            %   If data is a cell array, the first row is treated as headers.

            arguments
                data
                filepath (1,:) char
            end

            % Ensure .csv extension
            [fdir, fname, ~] = fileparts(filepath);
            filepath = fullfile(fdir, [fname '.csv']);

            if istable(data)
                writetable(data, filepath);
                fprintf('CSV exported to: %s\n', filepath);
                return
            end

            if iscell(data)
                nRows = size(data, 1);
                nCols = size(data, 2);

                fid = fopen(filepath, 'w');
                if fid == -1
                    error('ExportUtils:FileError', ...
                        'Cannot open file for writing: %s', filepath);
                end
                cleanupObj = onCleanup(@() fclose(fid));

                for r = 1:nRows
                    for c = 1:nCols
                        if c > 1
                            fprintf(fid, ',');
                        end
                        val = data{r, c};
                        if isnumeric(val)
                            if isnan(val)
                                fprintf(fid, '');
                            elseif val == round(val) && abs(val) < 1e10
                                fprintf(fid, '%g', val);
                            else
                                fprintf(fid, '%.6g', val);
                            end
                        elseif islogical(val)
                            if val
                                fprintf(fid, 'true');
                            else
                                fprintf(fid, 'false');
                            end
                        else
                            strVal = char(string(val));
                            % Escape quotes and wrap in quotes if needed
                            if contains(strVal, {',', '"', newline})
                                strVal = strrep(strVal, '"', '""');
                                fprintf(fid, '"%s"', strVal);
                            else
                                fprintf(fid, '%s', strVal);
                            end
                        end
                    end
                    fprintf(fid, '\n');
                end

                fprintf('CSV exported to: %s\n', filepath);
                return
            end

            % If data is numeric, convert to table
            if isnumeric(data)
                tbl = array2table(data);
                writetable(tbl, filepath);
                fprintf('CSV exported to: %s\n', filepath);
                return
            end

            error('ExportUtils:UnsupportedData', ...
                'Data must be a table, cell array, or numeric array.');
        end

        function copyTableToClipboard(data)
            % copyTableToClipboard  Copy cell array to clipboard in tab-delimited format.
            %
            %   ExportUtils.copyTableToClipboard(cellData)
            %
            %   Cell arrays are formatted with tabs between columns and
            %   newlines between rows, suitable for pasting into Excel or
            %   other spreadsheet applications.

            arguments
                data
            end

            % Convert table to cell array if needed
            if istable(data)
                headers = data.Properties.VariableNames;
                dataCell = table2cell(data);
                data = [headers; dataCell];
            end

            if ~iscell(data)
                error('ExportUtils:InvalidData', ...
                    'Data must be a cell array or MATLAB table.');
            end

            nRows = size(data, 1);
            nCols = size(data, 2);

            % Build tab-delimited string
            lines = cell(nRows, 1);
            for r = 1:nRows
                cellStrs = cell(1, nCols);
                for c = 1:nCols
                    val = data{r, c};
                    if isnumeric(val)
                        if isnan(val)
                            cellStrs{c} = '';
                        elseif val == round(val) && abs(val) < 1e10
                            cellStrs{c} = sprintf('%g', val);
                        else
                            cellStrs{c} = sprintf('%.6g', val);
                        end
                    elseif islogical(val)
                        if val
                            cellStrs{c} = 'true';
                        else
                            cellStrs{c} = 'false';
                        end
                    else
                        cellStrs{c} = char(string(val));
                    end
                end
                lines{r} = strjoin(cellStrs, sprintf('\t'));
            end

            str = strjoin(lines, newline);
            clipboard('copy', str);
            fprintf('Copied %d rows x %d columns to clipboard.\n', nRows, nCols);
        end

        function exportNetworkImage(canvas, filepath, format, region)
            % exportNetworkImage  Export network canvas to an image file.
            %
            %   ExportUtils.exportNetworkImage(canvas, 'net.png', 'png', 'visible')
            %   ExportUtils.exportNetworkImage(canvas, 'net.png', 'png', 'entire')
            %
            %   canvas - NetworkCanvas handle (must expose an axes via .axes, .ax, or .Axes)
            %   filepath - output file path
            %   format - 'bmp', 'gif', 'jpg', 'png', 'tif'
            %   region - 'visible' exports current view
            %            'entire' adjusts axes limits to show full network extent

            arguments
                canvas
                filepath    (1,:) char
                format      (1,:) char {mustBeMember(format, ...
                    {'bmp', 'gif', 'jpg', 'png', 'tif'})} = 'png'
                region      (1,:) char {mustBeMember(region, ...
                    {'visible', 'entire'})} = 'visible'
            end

            % Find the axes
            ax = ExportUtils.resolveAxes(canvas);

            if strcmp(region, 'entire')
                % Save current limits
                origXLim = ax.XLim;
                origYLim = ax.YLim;

                % Find extent of all objects in the axes
                children = ax.Children;
                allX = [];
                allY = [];
                for k = 1:numel(children)
                    if isprop(children(k), 'XData')
                        allX = [allX, children(k).XData(:)']; %#ok<AGROW>
                    end
                    if isprop(children(k), 'YData')
                        allY = [allY, children(k).YData(:)']; %#ok<AGROW>
                    end
                end

                if ~isempty(allX) && ~isempty(allY)
                    xRange = max(allX) - min(allX);
                    yRange = max(allY) - min(allY);
                    margin = max(xRange, yRange) * 0.05;
                    ax.XLim = [min(allX) - margin, max(allX) + margin];
                    ax.YLim = [min(allY) - margin, max(allY) + margin];
                end
            end

            % Export using the standard image export
            ExportUtils.exportImage(ax, filepath, format);

            % Restore original limits if we changed them
            if strcmp(region, 'entire')
                ax.XLim = origXLim;
                ax.YLim = origYLim;
            end
        end
    end

    % -----------------------------------------------------------------
    %  Private static helpers
    % -----------------------------------------------------------------
    methods (Static, Access = private)
        function ax = resolveAxes(canvas)
            % resolveAxes  Find axes handle from a canvas object.

            if isa(canvas, 'matlab.graphics.axis.Axes')
                ax = canvas;
            elseif isprop(canvas, 'axes')
                ax = canvas.axes;
            elseif isprop(canvas, 'ax')
                ax = canvas.ax;
            elseif isprop(canvas, 'Axes')
                ax = canvas.Axes;
            elseif isgraphics(canvas) && strcmp(get(canvas, 'Type'), 'axes')
                ax = canvas;
            else
                error('ExportUtils:NoAxes', ...
                    'Cannot find an axes handle on the provided canvas object.');
            end
        end

        function exportAsGIF(figH, filepath)
            % exportAsGIF  Export a single frame as a GIF image.
            %
            %   Captures the figure frame and writes it as a GIF.

            frame = getframe(figH);
            [indexedImage, colorMap] = rgb2ind(frame.cdata, 256);
            imwrite(indexedImage, colorMap, filepath, 'gif');
            fprintf('Image exported to: %s\n', filepath);
        end
    end
end
