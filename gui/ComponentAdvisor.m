classdef ComponentAdvisor < handle
    % ComponentAdvisor  TF-IDF search over component advisor entries.
    %
    %   advisor = ComponentAdvisor();
    %   hits = advisor.search('90 degree elbow');
    %   cats = advisor.getCategories();
    %   entries = advisor.getByCategory('Valves');

    properties (Access = private)
        entries         % struct array loaded from JSON
        corpus          % cell array of keyword strings (one per entry)
        tfidfMatrix     % matrix: terms x documents
        vocabulary      % cell array of unique terms
    end

    methods
        function obj = ComponentAdvisor()
            obj.loadData();
            obj.buildIndex();
        end

        function hits = search(obj, query, maxResults)
            if nargin < 3, maxResults = 5; end

            queryTerms = obj.tokenize(query);
            if isempty(queryTerms)
                hits = [];
                return
            end

            queryVec = zeros(numel(obj.vocabulary), 1);
            for k = 1:numel(queryTerms)
                idx = find(strcmp(obj.vocabulary, queryTerms{k}), 1);
                if ~isempty(idx)
                    queryVec(idx) = queryVec(idx) + 1;
                end
            end

            if all(queryVec == 0)
                hits = [];
                return
            end

            nDocs = size(obj.tfidfMatrix, 2);
            scores = zeros(nDocs, 1);
            qNorm = norm(queryVec);
            for d = 1:nDocs
                docVec = obj.tfidfMatrix(:, d);
                dNorm = norm(docVec);
                if dNorm > 0
                    scores(d) = dot(queryVec, docVec) / (qNorm * dNorm);
                end
            end

            [sortedScores, sortIdx] = sort(scores, 'descend');
            nHits = min(maxResults, sum(sortedScores > 0.01));
            if nHits == 0
                hits = [];
                return
            end
            hits = obj.entries(sortIdx(1:nHits));
        end

        function cats = getCategories(obj)
            allCats = {obj.entries.category};
            cats = unique(allCats(~cellfun('isempty', allCats)));
        end

        function entries = getByCategory(obj, categoryName)
            mask = strcmp({obj.entries.category}, categoryName);
            entries = obj.entries(mask);
        end

        function allEntries = getAllEntries(obj)
            allEntries = obj.entries;
        end

        function addEntry(obj, entry)
            obj.entries(end+1) = entry;
            obj.corpus{end+1} = strjoin(entry.keywords, ' ');
            obj.buildIndex();
        end

        function saveToFile(obj)
            jsonPath = fullfile(fileparts(fileparts(mfilename('fullpath'))), ...
                'data', 'component_advisor.json');
            jsonStr = jsonencode(obj.entries);
            fid = fopen(jsonPath, 'w');
            fwrite(fid, jsonStr);
            fclose(fid);
        end

        function reload(obj)
            obj.loadData();
            obj.buildIndex();
        end
    end

    methods (Access = private)
        function loadData(obj)
            jsonPath = fullfile(fileparts(fileparts(mfilename('fullpath'))), ...
                'data', 'component_advisor.json');
            fid = fopen(jsonPath, 'r');
            raw = fread(fid, '*char')';
            fclose(fid);
            try
                decoded = jsondecode(raw);
            catch
                warning('ComponentAdvisor:JSONError', 'Failed to parse component_advisor.json');
                obj.entries = struct('keywords',{{}},'component','','presets',struct(),...
                    'description','','notes','','category','');
                obj.corpus = {''};
                return
            end

            nEntries = numel(decoded);
            obj.entries = repmat(struct('keywords',{{}},'component','','presets',struct(),...
                'description','','notes','','category',''), nEntries, 1);
            for k = 1:nEntries
                e = decoded(k);
                if iscell(e.keywords)
                    obj.entries(k).keywords = e.keywords;
                else
                    obj.entries(k).keywords = cellstr(e.keywords);
                end
                obj.entries(k).component   = char(e.component);
                obj.entries(k).description = char(e.description);
                obj.entries(k).notes       = char(e.notes);
                if isfield(e, 'category')
                    obj.entries(k).category = char(e.category);
                end
                if isfield(e, 'presets') && isstruct(e.presets)
                    obj.entries(k).presets = e.presets;
                end
            end

            obj.corpus = cell(nEntries, 1);
            for k = 1:nEntries
                obj.corpus{k} = lower(strjoin(obj.entries(k).keywords, ' '));
            end
        end

        function buildIndex(obj)
            nDocs = numel(obj.corpus);
            docTerms = cell(nDocs, 1);
            allTerms = {};
            for d = 1:nDocs
                docTerms{d} = obj.tokenize(obj.corpus{d});
                allTerms = [allTerms, docTerms{d}]; %#ok<AGROW>
            end

            obj.vocabulary = unique(allTerms);
            nTerms = numel(obj.vocabulary);

            tf = zeros(nTerms, nDocs);
            for d = 1:nDocs
                for t = 1:numel(docTerms{d})
                    idx = find(strcmp(obj.vocabulary, docTerms{d}{t}), 1);
                    if ~isempty(idx)
                        tf(idx, d) = tf(idx, d) + 1;
                    end
                end
                docLen = numel(docTerms{d});
                if docLen > 0
                    tf(:, d) = tf(:, d) / docLen;
                end
            end

            df = sum(tf > 0, 2);
            idf = log(nDocs ./ max(df, 1));
            obj.tfidfMatrix = tf .* idf;
        end

        function terms = tokenize(~, text)
            text = lower(strtrim(text));
            text = regexprep(text, '[^a-z0-9\s]', ' ');
            terms = strsplit(strtrim(text));
            terms = terms(~cellfun('isempty', terms));
        end
    end
end
