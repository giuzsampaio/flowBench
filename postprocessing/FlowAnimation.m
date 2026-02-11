classdef FlowAnimation < handle
    % FlowAnimation  Animated flow particles moving along network links.
    %
    %   Visualizes flow velocity and direction by animating particles along
    %   links in the network.  Particle color can encode temperature,
    %   velocity, or pressure.  Speed and density are adjustable through
    %   a control dialog.
    %
    %   Example:
    %       fa = FlowAnimation(canvas, network);
    %       fa.start();
    %       fa.showControls();
    %       fa.setSpeed(2.0);
    %       fa.stop();
    %
    %   See also NetworkCanvas, FlowNetwork, PlotManager.

    % -----------------------------------------------------------------
    %  Properties
    % -----------------------------------------------------------------
    properties
        canvas              % NetworkCanvas handle (must expose an axes)
        network             % FlowNetwork handle
        particles   struct  = struct('linkID', {}, 'position', {}, ...
                                     'patchHandle', {})
        timer               % timer object
        isPlaying   logical = false
        speed       double  = 1.0
        controlFig          % uifigure for controls
    end

    properties (Access = private)
        particleDensity     double  = 5       % particles per link
        colorMode           char    = 'velocity'  % 'velocity','temperature','pressure'
        timerPeriod         double  = 0.05    % seconds between updates
        linkCache_          struct  = struct() % cached link geometry for performance
    end

    % -----------------------------------------------------------------
    %  Constructor
    % -----------------------------------------------------------------
    methods
        function obj = FlowAnimation(canvas, network)
            % FlowAnimation  Construct with canvas and network references.
            %
            %   fa = FlowAnimation(canvas, network)

            if nargin >= 1 && ~isempty(canvas)
                obj.canvas = canvas;
            end
            if nargin >= 2 && ~isempty(network)
                obj.network = network;
            end
        end

        function delete(obj)
            % delete  Clean up timer and particles on destruction.

            obj.stopTimer();
            obj.removeAllParticles();
            if ~isempty(obj.controlFig) && isvalid(obj.controlFig)
                close(obj.controlFig);
            end
        end
    end

    % -----------------------------------------------------------------
    %  Public methods
    % -----------------------------------------------------------------
    methods
        function start(obj)
            % start  Initialize particles and begin animation.
            %
            %   fa.start()

            obj.validateState();

            % Stop any existing animation
            obj.stopTimer();
            obj.removeAllParticles();

            % Cache link geometry
            obj.buildLinkCache();

            % Spawn particles on all links with non-zero flow
            obj.spawnAllParticles();

            % Create and start timer
            obj.timer = timer( ...
                'ExecutionMode', 'fixedRate', ...
                'Period', obj.timerPeriod, ...
                'TimerFcn', @(~,~) obj.updateParticles(), ...
                'ErrorFcn', @(~,evt) obj.handleTimerError(evt));
            start(obj.timer);
            obj.isPlaying = true;
        end

        function stop(obj)
            % stop  Stop animation and remove all particles.
            %
            %   fa.stop()

            obj.stopTimer();
            obj.removeAllParticles();
            obj.isPlaying = false;
        end

        function pause(obj)
            % pause  Pause the animation (particles remain visible).
            %
            %   fa.pause()

            obj.stopTimer();
            obj.isPlaying = false;
        end

        function resume(obj)
            % resume  Resume a paused animation.
            %
            %   fa.resume()

            if ~isempty(obj.particles) && ...
                    (isempty(obj.timer) || ~isvalid(obj.timer) || ...
                     strcmp(obj.timer.Running, 'off'))
                obj.timer = timer( ...
                    'ExecutionMode', 'fixedRate', ...
                    'Period', obj.timerPeriod, ...
                    'TimerFcn', @(~,~) obj.updateParticles(), ...
                    'ErrorFcn', @(~,evt) obj.handleTimerError(evt));
                start(obj.timer);
                obj.isPlaying = true;
            end
        end

        function updateParticles(obj)
            % updateParticles  Timer callback: move particles along links.
            %
            %   Each particle advances proportional to the link velocity
            %   scaled by the speed multiplier.  When a particle reaches the
            %   end of its link, it is respawned at the start.
            %   Particle color encodes the selected color mode.

            if isempty(obj.particles)
                return
            end

            net = obj.network;
            ax = obj.getAxes();
            if isempty(ax) || ~isvalid(ax)
                return
            end

            toRemove = false(numel(obj.particles), 1);

            for k = 1:numel(obj.particles)
                p = obj.particles(k);

                % Look up cached link data
                if ~isfield(obj.linkCache_, p.linkID)
                    toRemove(k) = true;
                    continue
                end
                lc = obj.linkCache_.(p.linkID);

                % Advance position: fraction of link length per tick
                % dt (seconds) * velocity (m/s) / length (m) = fractional advance
                if lc.linkLength > 0
                    fractionalSpeed = (lc.velocity * obj.speed * obj.timerPeriod) / lc.linkLength;
                else
                    fractionalSpeed = 0;
                end

                newPos = p.position + fractionalSpeed;

                % Wrap around: if particle passes end, respawn at start
                if newPos >= 1.0
                    newPos = newPos - floor(newPos);
                elseif newPos < 0
                    newPos = newPos - floor(newPos);
                end

                obj.particles(k).position = newPos;

                % Compute display coordinates
                [xDisp, yDisp] = obj.interpolatePosition(lc, newPos);

                % Update scatter handle
                ph = obj.particles(k).patchHandle;
                if isgraphics(ph) && isvalid(ph)
                    set(ph, 'XData', xDisp, 'YData', yDisp);

                    % Update color based on mode
                    c = obj.computeParticleColor(p.linkID);
                    set(ph, 'CData', c);
                else
                    toRemove(k) = true;
                end
            end

            % Remove invalid particles
            if any(toRemove)
                for k = find(toRemove(:))'
                    ph = obj.particles(k).patchHandle;
                    if isgraphics(ph) && isvalid(ph)
                        delete(ph);
                    end
                end
                obj.particles(toRemove) = [];
            end

            drawnow limitrate;
        end

        function showControls(obj)
            % showControls  Open a control dialog for animation settings.
            %
            %   fa.showControls()
            %
            %   Provides Play/Pause/Stop buttons, speed slider, particle
            %   density slider, and color mode dropdown.

            % Close existing controls
            if ~isempty(obj.controlFig) && isvalid(obj.controlFig)
                close(obj.controlFig);
            end

            obj.controlFig = uifigure('Name', 'Flow Animation Controls', ...
                'Position', [200 200 320 280]);

            % --- Play / Pause / Stop buttons ---
            uibutton(obj.controlFig, 'push', ...
                'Text', 'Play', ...
                'Position', [20 230 80 30], ...
                'ButtonPushedFcn', @(~,~) obj.start());

            uibutton(obj.controlFig, 'push', ...
                'Text', 'Pause', ...
                'Position', [120 230 80 30], ...
                'ButtonPushedFcn', @(~,~) obj.onPauseResume());

            uibutton(obj.controlFig, 'push', ...
                'Text', 'Stop', ...
                'Position', [220 230 80 30], ...
                'ButtonPushedFcn', @(~,~) obj.stop());

            % --- Speed slider ---
            uilabel(obj.controlFig, ...
                'Text', 'Speed:', ...
                'Position', [20 185 60 22]);

            speedSlider = uislider(obj.controlFig, ...
                'Limits', [0.1 5.0], ...
                'Value', obj.speed, ...
                'Position', [90 195 200 3], ...
                'ValueChangedFcn', @(src,~) obj.setSpeed(src.Value));

            % --- Particle density slider ---
            uilabel(obj.controlFig, ...
                'Text', 'Density:', ...
                'Position', [20 130 60 22]);

            densitySlider = uislider(obj.controlFig, ...
                'Limits', [1 20], ...
                'Value', obj.particleDensity, ...
                'Position', [90 140 200 3], ...
                'ValueChangedFcn', @(src,~) obj.setParticleDensity(round(src.Value)));

            % --- Color mode dropdown ---
            uilabel(obj.controlFig, ...
                'Text', 'Color Mode:', ...
                'Position', [20 80 80 22]);

            uidropdown(obj.controlFig, ...
                'Items', {'velocity', 'temperature', 'pressure'}, ...
                'Value', obj.colorMode, ...
                'Position', [110 80 150 22], ...
                'ValueChangedFcn', @(src,~) obj.setColorMode(src.Value));

            % --- Status label ---
            uilabel(obj.controlFig, ...
                'Text', 'Animation controls for flow visualization.', ...
                'Position', [20 30 280 22], ...
                'FontSize', 10, ...
                'FontColor', [0.4 0.4 0.4]);
        end

        function setSpeed(obj, multiplier)
            % setSpeed  Set the animation speed multiplier.
            %
            %   fa.setSpeed(2.0)   % 2x speed

            arguments
                obj
                multiplier (1,1) double {mustBePositive}
            end

            obj.speed = multiplier;
        end
    end

    % -----------------------------------------------------------------
    %  Private methods
    % -----------------------------------------------------------------
    methods (Access = private)
        function validateState(obj)
            % validateState  Ensure canvas and network are set.

            if isempty(obj.network) || ~isvalid(obj.network)
                error('FlowAnimation:NoNetwork', ...
                    'FlowAnimation requires a valid FlowNetwork.');
            end
            if isempty(obj.canvas)
                error('FlowAnimation:NoCanvas', ...
                    'FlowAnimation requires a valid NetworkCanvas.');
            end
        end

        function ax = getAxes(obj)
            % getAxes  Retrieve the axes from the canvas.

            ax = [];
            if isempty(obj.canvas)
                return
            end
            if isgraphics(obj.canvas) && strcmp(get(obj.canvas, 'Type'), 'axes')
                % Canvas is an axes directly
                ax = obj.canvas;
            elseif isprop(obj.canvas, 'axes')
                ax = obj.canvas.axes;
            elseif isprop(obj.canvas, 'ax')
                ax = obj.canvas.ax;
            elseif isprop(obj.canvas, 'Axes')
                ax = obj.canvas.Axes;
            end
        end

        function buildLinkCache(obj)
            % buildLinkCache  Cache link endpoints and velocities.

            net = obj.network;
            linkIDs = net.getLinkIDs();
            obj.linkCache_ = struct();

            for k = 1:numel(linkIDs)
                lid = linkIDs{k};
                link = net.getLink(lid);

                if isempty(link.nodeFromID) || isempty(link.nodeToID)
                    continue
                end
                if ~net.nodes.isKey(link.nodeFromID) || ~net.nodes.isKey(link.nodeToID)
                    continue
                end

                fromNode = net.getNode(link.nodeFromID);
                toNode = net.getNode(link.nodeToID);

                lc.fromPos = fromNode.position;
                lc.toPos = toNode.position;
                lc.linkLength = link.length;
                lc.velocity = abs(link.velocity);
                lc.massFlowRate = link.massFlowRate;
                lc.temperature = (fromNode.temperature + toNode.temperature) / 2;
                lc.pressure = (fromNode.pressure + toNode.pressure) / 2;

                % Determine flow direction for particle motion
                if link.massFlowRate >= 0
                    lc.direction = 1;   % from -> to
                else
                    lc.direction = -1;  % to -> from
                end

                % Use a safe field name
                safeID = matlab.lang.makeValidName(lid);
                obj.linkCache_.(safeID) = lc;
            end
        end

        function spawnAllParticles(obj)
            % spawnAllParticles  Create particles on all links with flow.

            net = obj.network;
            ax = obj.getAxes();
            if isempty(ax) || ~isvalid(ax)
                return
            end

            linkIDs = net.getLinkIDs();
            obj.particles = struct('linkID', {}, 'position', {}, 'patchHandle', {});

            hold(ax, 'on');

            for k = 1:numel(linkIDs)
                lid = linkIDs{k};
                link = net.getLink(lid);
                safeID = matlab.lang.makeValidName(lid);

                % Skip links with no flow or not in cache
                if ~isfield(obj.linkCache_, safeID)
                    continue
                end
                lc = obj.linkCache_.(safeID);
                if lc.velocity < 1e-12
                    continue
                end

                % Spawn particles evenly along the link
                nParts = max(1, obj.particleDensity);
                positions = linspace(0, 1, nParts + 2);
                positions = positions(2:end-1);   % exclude endpoints

                for j = 1:numel(positions)
                    pos = positions(j);
                    [xDisp, yDisp] = obj.interpolatePosition(lc, pos);
                    c = obj.computeParticleColor(safeID);

                    ph = scatter(ax, xDisp, yDisp, 30, c, 'filled', ...
                        'MarkerEdgeColor', 'none', ...
                        'HandleVisibility', 'off');

                    p.linkID = safeID;
                    p.position = pos;
                    p.patchHandle = ph;
                    obj.particles(end+1) = p;
                end
            end

            hold(ax, 'off');
        end

        function removeAllParticles(obj)
            % removeAllParticles  Delete all particle graphics objects.

            for k = 1:numel(obj.particles)
                ph = obj.particles(k).patchHandle;
                if isgraphics(ph) && isvalid(ph)
                    delete(ph);
                end
            end
            obj.particles = struct('linkID', {}, 'position', {}, 'patchHandle', {});
        end

        function [x, y] = interpolatePosition(~, linkCache, fraction)
            % interpolatePosition  Linear interpolation along a link.

            fromPos = linkCache.fromPos;
            toPos = linkCache.toPos;

            % Account for flow direction
            if linkCache.direction >= 0
                x = fromPos(1) + fraction * (toPos(1) - fromPos(1));
                y = fromPos(2) + fraction * (toPos(2) - fromPos(2));
            else
                x = toPos(1) + fraction * (fromPos(1) - toPos(1));
                y = toPos(2) + fraction * (fromPos(2) - toPos(2));
            end
        end

        function c = computeParticleColor(obj, safeID)
            % computeParticleColor  Determine particle color based on mode.
            %
            %   Returns a 1x3 RGB vector.

            c = [0.2 0.4 1.0];   % default blue

            if ~isfield(obj.linkCache_, safeID)
                return
            end
            lc = obj.linkCache_.(safeID);

            switch obj.colorMode
                case 'temperature'
                    % Map temperature to blue-red colormap
                    % Assume typical range 200-500 K
                    T = lc.temperature;
                    tMin = 200;
                    tMax = 500;
                    frac = max(0, min(1, (T - tMin) / (tMax - tMin)));
                    c = [frac, 0, 1 - frac];

                case 'velocity'
                    % Map velocity to blue-red
                    V = lc.velocity;
                    vMax = obj.getMaxVelocity();
                    if vMax > 0
                        frac = max(0, min(1, V / vMax));
                    else
                        frac = 0;
                    end
                    c = [frac, 0.2 * (1 - frac), 1 - frac];

                case 'pressure'
                    % Map pressure to blue-red
                    P = lc.pressure;
                    [pMin, pMax] = obj.getPressureRange();
                    if pMax > pMin
                        frac = max(0, min(1, (P - pMin) / (pMax - pMin)));
                    else
                        frac = 0.5;
                    end
                    c = [frac, 0, 1 - frac];
            end
        end

        function vMax = getMaxVelocity(obj)
            % getMaxVelocity  Get maximum velocity across all cached links.

            vMax = 0;
            flds = fieldnames(obj.linkCache_);
            for k = 1:numel(flds)
                v = obj.linkCache_.(flds{k}).velocity;
                if v > vMax
                    vMax = v;
                end
            end
            if vMax < 1e-12
                vMax = 1;
            end
        end

        function [pMin, pMax] = getPressureRange(obj)
            % getPressureRange  Get pressure range across all cached links.

            pMin = inf;
            pMax = -inf;
            flds = fieldnames(obj.linkCache_);
            for k = 1:numel(flds)
                p = obj.linkCache_.(flds{k}).pressure;
                if p < pMin, pMin = p; end
                if p > pMax, pMax = p; end
            end
            if pMin >= pMax
                pMin = 0;
                pMax = 1;
            end
        end

        function stopTimer(obj)
            % stopTimer  Stop and delete the timer if it exists.

            if ~isempty(obj.timer) && isvalid(obj.timer)
                if strcmp(obj.timer.Running, 'on')
                    stop(obj.timer);
                end
                delete(obj.timer);
            end
            obj.timer = [];
        end

        function handleTimerError(obj, evt)
            % handleTimerError  Handle timer errors gracefully.

            warning('FlowAnimation:TimerError', ...
                'Animation timer error: %s', evt.Data.message);
            obj.stop();
        end

        function setParticleDensity(obj, density)
            % setParticleDensity  Update particle density and respawn.

            obj.particleDensity = density;
            if obj.isPlaying
                wasPlaying = true;
                obj.stop();
            else
                wasPlaying = false;
            end
            if wasPlaying
                obj.start();
            end
        end

        function setColorMode(obj, mode)
            % setColorMode  Update the color encoding mode.

            obj.colorMode = mode;
        end

        function onPauseResume(obj)
            % onPauseResume  Toggle between pause and resume.

            if obj.isPlaying
                obj.pause();
            else
                obj.resume();
            end
        end
    end
end
