classdef TashaCharacter < handle
    % TashaCharacter  Wizard character with speech bubble and fun facts.
    %
    %   tasha = TashaCharacter(parentPanel);
    %   tasha.say('Hello!');
    %   tasha.setPose('excited');
    %   tasha.showFact();

    properties (Access = private)
        parentPanel             % uipanel to render into
        spriteImage             % uiimage handle
        speechLabel             % uilabel for speech bubble
        sprites                 % containers.Map: pose -> image path
        facts                   % struct array of fun facts
        shownFactIDs            % array of fact IDs already shown this session
        curiositiesEnabled (1,1) logical = true
    end

    methods
        function obj = TashaCharacter(parentPanel)
            obj.parentPanel = parentPanel;
            obj.loadSprites();
            obj.loadFacts();
            obj.shownFactIDs = [];
            obj.buildUI();
        end

        function say(obj, message)
            % SAY  Display a message in the speech bubble.
            obj.speechLabel.Text = message;
        end

        function setPose(obj, poseName)
            % SETPOSE  Change Tasha's sprite.
            %   Valid poses: 'neutral', 'thinking', 'excited', 'pointing', 'waving', 'thumbsup'
            if obj.sprites.isKey(poseName)
                obj.spriteImage.ImageSource = obj.sprites(poseName);
            end
        end

        function showFact(obj)
            % SHOWFACT  Display a random fun fact if curiosities are enabled.
            if ~obj.curiositiesEnabled || isempty(obj.facts)
                return
            end

            % Find unshown facts
            allIDs = [obj.facts.id];
            unshown = setdiff(allIDs, obj.shownFactIDs);
            if isempty(unshown)
                % All shown; reshuffle
                obj.shownFactIDs = [];
                unshown = allIDs;
            end

            % Pick random
            idx = unshown(randi(numel(unshown)));
            obj.shownFactIDs(end+1) = idx;

            factIdx = find(allIDs == idx, 1);
            obj.say(obj.facts(factIdx).text);
            obj.setPose('excited');
        end

        function setCuriositiesEnabled(obj, enabled)
            obj.curiositiesEnabled = enabled;
        end

        function enabled = isCuriositiesEnabled(obj)
            enabled = obj.curiositiesEnabled;
        end
    end

    methods (Access = private)
        function loadSprites(obj)
            obj.sprites = containers.Map();
            assetDir = fullfile(fileparts(mfilename('fullpath')), 'assets', 'tasha');
            poses = {'neutral', 'thinking', 'excited', 'pointing', 'waving', 'thumbsup'};
            for k = 1:numel(poses)
                imgPath = fullfile(assetDir, [poses{k} '.png']);
                if isfile(imgPath)
                    obj.sprites(poses{k}) = imgPath;
                end
            end
        end

        function loadFacts(obj)
            jsonPath = fullfile(fileparts(fileparts(mfilename('fullpath'))), ...
                'data', 'tasha_facts.json');
            if ~isfile(jsonPath)
                obj.facts = [];
                return
            end
            fid = fopen(jsonPath, 'r');
            raw = fread(fid, '*char')';
            fclose(fid);
            obj.facts = jsondecode(raw);
        end

        function buildUI(obj)
            gl = uigridlayout(obj.parentPanel, ...
                'RowHeight', {'1x'}, ...
                'ColumnWidth', {55, '1x'}, ...
                'Padding', [5 2 5 2], ...
                'ColumnSpacing', 8);

            % Sprite image
            if obj.sprites.isKey('neutral')
                obj.spriteImage = uiimage(gl, ...
                    'ImageSource', obj.sprites('neutral'), ...
                    'ScaleMethod', 'fit');
            else
                obj.spriteImage = uilabel(gl, ...
                    'Text', char(9733), ...
                    'FontSize', 28, ...
                    'HorizontalAlignment', 'center');
            end

            % Speech bubble
            obj.speechLabel = uilabel(gl, ...
                'Text', '', ...
                'WordWrap', 'on', ...
                'FontAngle', 'italic', ...
                'VerticalAlignment', 'top');
        end
    end
end
