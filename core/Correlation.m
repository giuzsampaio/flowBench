classdef Correlation
    % Correlation  A value class representing a mathematical correlation.
    %
    %   Supports three types:
    %     'polynomial'  y = sum( coefficients(i) * x^(i-1) )
    %     'powerlaw'    y = coefficients(1) * x^coefficients(2)
    %     'xytable'     interpolation of xData, yData
    %
    %   Example:
    %       c = Correlation('polynomial', 'coefficients', [0, 2, 1]);
    %       y = c.evaluate(3);   % y = 0 + 2*3 + 1*3^2 = 15
    %
    %       c = Correlation('xytable', 'xData', [0 1 2], 'yData', [0 1 4]);
    %       y = c.evaluate(1.5); % interpolated

    properties
        type            (1,:) char   = 'polynomial'     % 'polynomial','powerlaw','xytable'
        coefficients    (1,:) double = 0                 % Coefficients for polynomial or powerlaw
        xData           (1,:) double = double.empty      % X data for xytable
        yData           (1,:) double = double.empty      % Y data for xytable
        interpMethod    (1,:) char   = 'linear'          % 'linear','spline','pchip'
    end

    methods
        function obj = Correlation(type, varargin)
            % Correlation  Construct a correlation object.
            %
            %   c = Correlation('polynomial', 'coefficients', [a0, a1, a2])
            %   c = Correlation('powerlaw', 'coefficients', [A, n])
            %   c = Correlation('xytable', 'xData', x, 'yData', y)
            %   c = Correlation('xytable', 'xData', x, 'yData', y, 'interpMethod', 'spline')

            if nargin == 0
                return
            end

            validTypes = {'polynomial', 'powerlaw', 'xytable'};
            if ~ismember(type, validTypes)
                error('Correlation:InvalidType', ...
                    'Type must be one of: %s. Got: ''%s''', ...
                    strjoin(validTypes, ', '), type);
            end
            obj.type = type;

            % Parse name-value pairs
            p = inputParser;
            p.addParameter('coefficients', obj.coefficients, @isnumeric);
            p.addParameter('xData', obj.xData, @isnumeric);
            p.addParameter('yData', obj.yData, @isnumeric);
            p.addParameter('interpMethod', obj.interpMethod, @ischar);
            p.parse(varargin{:});

            obj.coefficients = p.Results.coefficients;
            obj.xData        = p.Results.xData;
            obj.yData        = p.Results.yData;
            obj.interpMethod = p.Results.interpMethod;

            % Validate inputs for the chosen type
            switch type
                case 'polynomial'
                    if isempty(obj.coefficients)
                        error('Correlation:MissingCoefficients', ...
                            'Polynomial type requires ''coefficients'' parameter.');
                    end
                case 'powerlaw'
                    if numel(obj.coefficients) < 2
                        error('Correlation:MissingCoefficients', ...
                            'Powerlaw type requires coefficients = [A, n].');
                    end
                case 'xytable'
                    if isempty(obj.xData) || isempty(obj.yData)
                        error('Correlation:MissingData', ...
                            'XYTable type requires ''xData'' and ''yData'' parameters.');
                    end
                    if numel(obj.xData) ~= numel(obj.yData)
                        error('Correlation:DataMismatch', ...
                            'xData and yData must have the same length.');
                    end
            end
        end

        function y = evaluate(obj, x)
            % evaluate  Evaluate the correlation at the given x value(s).
            %
            %   y = c.evaluate(x)
            %
            %   x can be a scalar or an array; y will be the same size.

            switch obj.type
                case 'polynomial'
                    % y = coefficients(1) + coefficients(2)*x + coefficients(3)*x^2 + ...
                    y = zeros(size(x));
                    for i = 1:numel(obj.coefficients)
                        y = y + obj.coefficients(i) .* x.^(i-1);
                    end

                case 'powerlaw'
                    % y = A * x^n
                    A = obj.coefficients(1);
                    n = obj.coefficients(2);
                    y = A .* x.^n;

                case 'xytable'
                    % Interpolation
                    if numel(obj.xData) < 2
                        % Only one point: return that y value
                        y = repmat(obj.yData(1), size(x));
                    else
                        y = interp1(obj.xData, obj.yData, x, ...
                            obj.interpMethod, 'extrap');
                    end

                otherwise
                    error('Correlation:UnknownType', ...
                        'Unknown correlation type: ''%s''', obj.type);
            end
        end

        function h = plot(obj, ax, varargin)
            % plot  Plot the correlation curve.
            %
            %   c.plot()         plots in the current axes
            %   c.plot(ax)       plots in the specified axes
            %   h = c.plot(...)  returns the line handle

            if nargin < 2 || isempty(ax)
                ax = gca;
            end

            % Determine x range
            switch obj.type
                case 'xytable'
                    xMin = min(obj.xData);
                    xMax = max(obj.xData);
                    margin = 0.1 * (xMax - xMin);
                    if margin == 0
                        margin = 1;
                    end
                    xVec = linspace(xMin - margin, xMax + margin, 200);
                otherwise
                    % For polynomial/powerlaw, use a reasonable default range
                    xVec = linspace(0, 10, 200);
            end

            yVec = obj.evaluate(xVec);

            hLine = plot(ax, xVec, yVec, 'LineWidth', 1.5, varargin{:});
            hold(ax, 'on');

            % For xytable, also plot the data points
            if strcmp(obj.type, 'xytable')
                plot(ax, obj.xData, obj.yData, 'ro', ...
                    'MarkerSize', 6, 'MarkerFaceColor', 'r');
            end

            xlabel(ax, 'x');
            ylabel(ax, 'y');
            title(ax, sprintf('Correlation: %s', obj.type));
            grid(ax, 'on');
            hold(ax, 'off');

            if nargout > 0
                h = hLine;
            end
        end

        function s = toStruct(obj)
            % toStruct  Serialize the correlation to a struct.

            s.type          = obj.type;
            s.coefficients  = obj.coefficients;
            s.xData         = obj.xData;
            s.yData         = obj.yData;
            s.interpMethod  = obj.interpMethod;
        end
    end

    methods (Static)
        function obj = fromStruct(s)
            % fromStruct  Reconstruct a Correlation from a struct.

            args = {};
            if isfield(s, 'coefficients') && ~isempty(s.coefficients)
                args = [args, {'coefficients', s.coefficients}];
            end
            if isfield(s, 'xData') && ~isempty(s.xData)
                args = [args, {'xData', s.xData}];
            end
            if isfield(s, 'yData') && ~isempty(s.yData)
                args = [args, {'yData', s.yData}];
            end
            if isfield(s, 'interpMethod') && ~isempty(s.interpMethod)
                args = [args, {'interpMethod', s.interpMethod}];
            end

            obj = Correlation(s.type, args{:});
        end
    end
end
