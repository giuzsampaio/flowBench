classdef TemplateManager < handle
    % TemplateManager  Save, load, and catalog network sub-model templates.
    %
    %   tm = TemplateManager();
    %   tm.saveTemplate(network, nodeIDs, linkIDs, interfaceNodeIDs, metadata);
    %   templates = tm.listTemplates();
    %   tmplData = tm.loadTemplate(filename);

    properties (Access = private)
        templateDir     % path to data/templates/
    end

    methods
        function obj = TemplateManager(templateDir)
            if nargin < 1 || isempty(templateDir)
                obj.templateDir = fullfile(fileparts(fileparts(mfilename('fullpath'))), ...
                    'data', 'templates');
            else
                obj.templateDir = templateDir;
            end
            if ~isfolder(obj.templateDir)
                mkdir(obj.templateDir);
            end
        end

        function dir = getTemplateDir(obj)
            dir = obj.templateDir;
        end

        function templates = listTemplates(obj)
            templates = {};
            files = dir(fullfile(obj.templateDir, '*.fbtemplate'));
            for k = 1:numel(files)
                try
                    data = load(fullfile(obj.templateDir, files(k).name), '-mat');
                    meta = data.metadata;
                    meta.filename = files(k).name;
                    templates{end+1} = meta; %#ok<AGROW>
                catch
                end
            end
        end

        function saveTemplate(obj, network, nodeIDs, linkIDs, interfaceNodeIDs, metadata)
            % Serialize selected nodes
            nodeStructs = cell(1, numel(nodeIDs));
            for k = 1:numel(nodeIDs)
                nodeStructs{k} = network.getNode(nodeIDs{k}).toStruct();
            end

            % Serialize selected links
            linkStructs = cell(1, numel(linkIDs));
            for k = 1:numel(linkIDs)
                linkStructs{k} = network.getLink(linkIDs{k}).toStruct();
            end

            % Add timestamp
            metadata.date = datestr(now, 'yyyy-mm-dd');

            % Build template struct
            templateData.nodes = nodeStructs; %#ok<STRNU>
            templateData.links = linkStructs;
            templateData.interfaceNodeIDs = interfaceNodeIDs;
            templateData.metadata = metadata;

            % Save as .fbtemplate (MAT file)
            safeName = regexprep(metadata.name, '[^a-zA-Z0-9_-]', '_');
            filename = [safeName '.fbtemplate'];
            filepath = fullfile(obj.templateDir, filename);
            save(filepath, '-struct', 'templateData');

            obj.rebuildCatalog();
        end

        function tmplData = loadTemplate(obj, filename)
            filepath = fullfile(obj.templateDir, filename);
            tmplData = load(filepath, '-mat');
        end

        function setTemplateDir(obj, newDir)
            obj.templateDir = newDir;
        end
    end

    methods (Access = private)
        function rebuildCatalog(obj)
            templates = obj.listTemplates();
            catalogPath = fullfile(obj.templateDir, '_catalog.json');
            jsonStr = jsonencode(templates);
            fid = fopen(catalogPath, 'w');
            fwrite(fid, jsonStr);
            fclose(fid);
        end
    end
end
