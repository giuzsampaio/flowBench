classdef ManufacturerCatalog < handle
    % ManufacturerCatalog  Import and query manufacturer product data from CSVs.
    %
    %   cat = ManufacturerCatalog();
    %   cats = cat.listCategories();
    %   mfrs = cat.listManufacturers('valves');
    %   models = cat.getModels('valves', 'Fisher');
    %   data = cat.getData('valves', 'Fisher', 'ED');

    properties (Access = private)
        catalogDir      % path to data/catalogs/
        cache           % containers.Map: 'category' -> table
    end

    methods
        function obj = ManufacturerCatalog(catalogDir)
            if nargin < 1 || isempty(catalogDir)
                obj.catalogDir = fullfile(fileparts(fileparts(mfilename('fullpath'))), ...
                    'data', 'catalogs');
            else
                obj.catalogDir = catalogDir;
            end
            obj.cache = containers.Map();
        end

        function cats = listCategories(obj)
            d = dir(obj.catalogDir);
            cats = {d([d.isdir] & ~startsWith({d.name}, '.')).name};
        end

        function mfrs = listManufacturers(obj, category)
            T = obj.loadCategory(category);
            if isempty(T)
                mfrs = {};
                return
            end
            if ismember('manufacturer', T.Properties.VariableNames)
                mfrs = unique(cellstr(T.manufacturer));
            else
                mfrs = {};
            end
        end

        function models = getModels(obj, category, manufacturer)
            T = obj.loadCategory(category);
            if isempty(T)
                models = {};
                return
            end
            mask = strcmp(cellstr(T.manufacturer), manufacturer);
            if ismember('model', T.Properties.VariableNames)
                models = unique(cellstr(T.model(mask)));
            else
                models = {};
            end
        end

        function data = getData(obj, category, manufacturer, model)
            T = obj.loadCategory(category);
            if isempty(T)
                data = [];
                return
            end
            mask = strcmp(cellstr(T.manufacturer), manufacturer) & ...
                   strcmp(cellstr(T.model), model);
            data = T(mask, :);
        end

        function addCatalogFolder(obj, folderPath)
            obj.catalogDir = folderPath;
            obj.cache = containers.Map();
        end
    end

    methods (Access = private)
        function T = loadCategory(obj, category)
            cacheKey = category;
            if obj.cache.isKey(cacheKey)
                T = obj.cache(cacheKey);
                return
            end

            catDir = fullfile(obj.catalogDir, category);
            if ~isfolder(catDir)
                T = [];
                return
            end

            csvFiles = dir(fullfile(catDir, '*.csv'));
            T = [];
            for k = 1:numel(csvFiles)
                filePath = fullfile(catDir, csvFiles(k).name);
                try
                    tbl = readtable(filePath, 'TextType', 'string');
                    if isempty(T)
                        T = tbl;
                    else
                        commonCols = intersect(T.Properties.VariableNames, tbl.Properties.VariableNames);
                        T = [T(:, commonCols); tbl(:, commonCols)]; %#ok<AGROW>
                    end
                catch
                end
            end

            if ~isempty(T)
                obj.cache(cacheKey) = T;
            end
        end
    end
end
