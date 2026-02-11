classdef WallpaperManager < handle
    % WallpaperManager  Background image management for the network canvas.
    %
    %   Manages loading, displaying, removing, and adjusting the opacity
    %   of a background image placed behind the flow network diagram.
    %
    %   Example:
    %       wm = WallpaperManager(myCanvas);
    %       wm.loadImage('background.png');
    %       wm.setOpacity(0.5);
    %       wm.openDialog();

    properties
        canvas          % NetworkCanvas handle
        imagePath (1,:) char = ''           % Path to loaded image
        imageHandle     = []                % Graphics image handle
        opacity   (1,1) double = 1.0        % Opacity 0 (transparent) to 1 (opaque)
    end

    properties (Access = private)
        fig             % dialog uifigure (when open)
    end

    methods
        function obj = WallpaperManager(canvas)
            % WallpaperManager  Construct the manager for a canvas.

            if nargin >= 1
                obj.canvas = canvas;
            else
                obj.canvas = [];
            end
        end

        function loadImage(obj, filepath)
            % loadImage  Load and display a background image.
            %
            %   wm.loadImage('path/to/image.png')
            %
            %   Loads the specified image file and renders it on the canvas
            %   axes behind all network elements.

            if nargin < 2 || isempty(filepath)
                [file, path] = uigetfile( ...
                    {'*.png;*.jpg;*.jpeg;*.bmp;*.tif;*.tiff', ...
                     'Image Files (*.png,*.jpg,*.bmp,*.tif)'}, ...
                    'Select Background Image');
                if isequal(file, 0)
                    return
                end
                filepath = fullfile(path, file);
            end

            if ~isfile(filepath)
                error('WallpaperManager:FileNotFound', ...
                    'Image file not found: %s', filepath);
            end

            obj.imagePath = filepath;

            try
                imgData = imread(filepath);
            catch ME
                error('WallpaperManager:ReadError', ...
                    'Could not read image: %s', ME.message);
            end

            % Remove existing wallpaper if any
            obj.removeImage();

            % Get the axes from the canvas
            ax = obj.getCanvasAxes();
            if isempty(ax)
                warning('WallpaperManager:NoAxes', ...
                    'Canvas axes not available. Image loaded but not displayed.');
                return
            end

            % Display image behind everything
            hold(ax, 'on');

            % Determine image bounds from axes limits
            xLim = ax.XLim;
            yLim = ax.YLim;

            obj.imageHandle = image(ax, ...
                'XData', xLim, ...
                'YData', yLim, ...
                'CData', imgData);

            % Send image to back
            uistack(obj.imageHandle, 'bottom');

            % Apply opacity via AlphaData
            obj.setOpacity(obj.opacity);

            hold(ax, 'off');
        end

        function removeImage(obj)
            % removeImage  Remove the wallpaper from the canvas.

            if ~isempty(obj.imageHandle) && isgraphics(obj.imageHandle) ...
                    && isvalid(obj.imageHandle)
                delete(obj.imageHandle);
            end
            obj.imageHandle = [];
            obj.imagePath = '';
        end

        function setOpacity(obj, alpha)
            % setOpacity  Adjust the transparency of the wallpaper.
            %
            %   wm.setOpacity(0.5)   % 50% transparent

            alpha = max(0, min(1, alpha));
            obj.opacity = alpha;

            if ~isempty(obj.imageHandle) && isgraphics(obj.imageHandle) ...
                    && isvalid(obj.imageHandle)
                imgSize = size(obj.imageHandle.CData);
                alphaData = alpha * ones(imgSize(1), imgSize(2));
                obj.imageHandle.AlphaData = alphaData;
            end
        end

        function openDialog(obj)
            % openDialog  Open a dialog for managing the wallpaper.

            if ~isempty(obj.fig) && isgraphics(obj.fig) && isvalid(obj.fig)
                figure(obj.fig);
                return
            end

            obj.fig = uifigure('Name', 'Wallpaper Manager', ...
                'Position', [300 250 400 220], ...
                'Resize', 'off', ...
                'CloseRequestFcn', @(~,~) obj.onCloseDialog());

            y = 170;

            % --- Current image path ---
            uilabel(obj.fig, 'Text', 'Current Image:', ...
                'Position', [20 y 100 22]);
            if isempty(obj.imagePath)
                pathStr = '(none)';
            else
                pathStr = obj.imagePath;
            end
            pathLabel = uilabel(obj.fig, ...
                'Text', pathStr, ...
                'Position', [130 y 250 22], ...
                'FontAngle', 'italic');
            y = y - 40;

            % --- Load / Remove buttons ---
            uibutton(obj.fig, 'push', ...
                'Text', 'Load Image...', ...
                'Position', [20 y 120 30], ...
                'ButtonPushedFcn', @(~,~) obj.onLoad(pathLabel));

            uibutton(obj.fig, 'push', ...
                'Text', 'Remove Image', ...
                'Position', [150 y 120 30], ...
                'ButtonPushedFcn', @(~,~) obj.onRemove(pathLabel));
            y = y - 50;

            % --- Opacity slider ---
            uilabel(obj.fig, 'Text', 'Opacity:', ...
                'Position', [20 y 70 22]);

            opacitySlider = uislider(obj.fig, ...
                'Value', obj.opacity, ...
                'Limits', [0 1], ...
                'Position', [100 y+8 200 3], ...
                'ValueChangedFcn', @(src,~) obj.onOpacityChanged(src.Value, opacityLabel));

            opacityLabel = uilabel(obj.fig, ...
                'Text', sprintf('%.0f%%', obj.opacity * 100), ...
                'Position', [320 y 60 22]);
            y = y - 50;

            % --- Close button ---
            uibutton(obj.fig, 'push', ...
                'Text', 'Close', ...
                'Position', [20 y 80 30], ...
                'ButtonPushedFcn', @(~,~) obj.onCloseDialog());
        end
    end

    methods (Access = private)
        function ax = getCanvasAxes(obj)
            % Retrieve the axes handle from the canvas object.
            ax = [];
            if isempty(obj.canvas)
                return
            end
            if isprop(obj.canvas, 'axes') && ~isempty(obj.canvas.axes)
                ax = obj.canvas.axes;
            elseif isprop(obj.canvas, 'ax') && ~isempty(obj.canvas.ax)
                ax = obj.canvas.ax;
            elseif isprop(obj.canvas, 'Axes') && ~isempty(obj.canvas.Axes)
                ax = obj.canvas.Axes;
            end
        end

        function onLoad(obj, pathLabel)
            obj.loadImage([]);
            if ~isempty(obj.imagePath)
                pathLabel.Text = obj.imagePath;
            end
        end

        function onRemove(obj, pathLabel)
            obj.removeImage();
            pathLabel.Text = '(none)';
        end

        function onOpacityChanged(obj, val, label)
            obj.setOpacity(val);
            label.Text = sprintf('%.0f%%', val * 100);
        end

        function onCloseDialog(obj)
            if ~isempty(obj.fig) && isgraphics(obj.fig) && isvalid(obj.fig)
                delete(obj.fig);
            end
            obj.fig = [];
        end
    end
end
