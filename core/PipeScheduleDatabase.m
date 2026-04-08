classdef PipeScheduleDatabase
    % PipeScheduleDatabase  ASME pipe schedule lookups.
    %
    %   Static class providing pipe dimensions from nominal size and
    %   schedule. Data loaded from data/pipe_schedules.csv.
    %
    %   Example:
    %       dims = PipeScheduleDatabase.getDimensions(2, '40');
    %       sizes = PipeScheduleDatabase.list();
    %       rough = PipeScheduleDatabase.getRoughness('carbon steel');

    methods (Static)
        function sizes = list()
            T = PipeScheduleDatabase.loadTable();
            sizes = unique(T.nominal_size);
        end

        function schedules = getSchedules(nominalSize)
            T = PipeScheduleDatabase.loadTable();
            mask = T.nominal_size == nominalSize;
            if ~any(mask)
                schedules = {};
                return
            end
            schedules = unique(T.schedule(mask));
        end

        function dims = getDimensions(nominalSize, schedule)
            T = PipeScheduleDatabase.loadTable();
            mask = (T.nominal_size == nominalSize) & strcmp(T.schedule, schedule);
            if ~any(mask)
                dims = [];
                return
            end
            row = T(find(mask, 1), :);
            dims.OD_mm   = row.OD_mm;
            dims.wall_mm = row.wall_mm;
            dims.ID_mm   = row.ID_mm;
            dims.area_mm2 = row.area_mm2;
        end

        function dims = get(nominalSizeStr, scheduleStr)
            % GET  Convenience method accepting string inputs.
            %   dims = PipeScheduleDatabase.get('2 inch', 'Sch 40')
            %   dims = PipeScheduleDatabase.get('2"', '40')
            numStr = regexp(nominalSizeStr, '[\d\.\/]+', 'match', 'once');
            if contains(numStr, '/')
                parts = strsplit(numStr, '/');
                nominalSize = str2double(parts{1}) / str2double(parts{2});
            else
                nominalSize = str2double(numStr);
            end
            schedule = regexprep(scheduleStr, '^[Ss]ch\.?\s*', '');
            schedule = strtrim(schedule);
            dims = PipeScheduleDatabase.getDimensions(nominalSize, schedule);
        end

        function roughness = getRoughness(material)
            material = lower(strtrim(material));
            switch material
                case {'carbon steel', 'carbon', 'cs'}
                    roughness = 0.046e-3;
                case {'stainless steel', 'stainless', 'ss'}
                    roughness = 0.015e-3;
                case 'copper'
                    roughness = 0.0015e-3;
                case 'pvc'
                    roughness = 0.0015e-3;
                case {'cast iron', 'ci'}
                    roughness = 0.26e-3;
                otherwise
                    roughness = 0.046e-3;
            end
        end

        function materials = listMaterials()
            materials = {'Carbon Steel', 'Stainless Steel', 'Copper', 'PVC', 'Cast Iron'};
        end
    end

    methods (Static, Access = private)
        function T = loadTable()
            persistent cachedTable
            if isempty(cachedTable)
                csvPath = fullfile(fileparts(fileparts(mfilename('fullpath'))), ...
                    'data', 'pipe_schedules.csv');
                cachedTable = readtable(csvPath, 'TextType', 'string');
                if isstring(cachedTable.schedule)
                    cachedTable.schedule = cellstr(cachedTable.schedule);
                end
            end
            T = cachedTable;
        end
    end
end
