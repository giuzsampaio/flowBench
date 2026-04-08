function results = test_pipe_schedule_database()
    results = struct('name', 'PipeScheduleDatabase', 'passed', true, ...
        'maxErr', 0, 'details', '');
    failMsgs = {};

    % Test 1: list() returns nominal sizes
    sizes = PipeScheduleDatabase.list();
    if numel(sizes) < 10
        failMsgs{end+1} = sprintf('list() returned only %d sizes, expected >= 10', numel(sizes));
    end

    % Test 2: getSchedules for 2-inch pipe
    schedules = PipeScheduleDatabase.getSchedules(2);
    if ~any(strcmp(schedules, '40'))
        failMsgs{end+1} = 'getSchedules(2) does not include Sch 40';
    end

    % Test 3: getDimensions for 2-inch Sch 40 (known values)
    dims = PipeScheduleDatabase.getDimensions(2, '40');
    if abs(dims.OD_mm - 60.3) > 0.1
        failMsgs{end+1} = sprintf('2" Sch 40 OD: expected 60.3, got %.1f', dims.OD_mm);
    end
    if abs(dims.ID_mm - 52.48) > 0.1
        failMsgs{end+1} = sprintf('2" Sch 40 ID: expected 52.48, got %.1f', dims.ID_mm);
    end

    % Test 4: getRoughness
    roughCS = PipeScheduleDatabase.getRoughness('carbon steel');
    if abs(roughCS - 0.046e-3) > 1e-6
        failMsgs{end+1} = sprintf('Carbon steel roughness: expected 4.6e-5, got %.2e', roughCS);
    end

    % Test 5: Invalid lookup returns empty
    dims2 = PipeScheduleDatabase.getDimensions(999, 'Sch 40');
    if ~isempty(dims2)
        failMsgs{end+1} = 'getDimensions(999, Sch 40) should return empty';
    end

    if ~isempty(failMsgs)
        results.passed = false;
        results.details = strjoin(failMsgs, '\n');
    else
        results.details = 'All PipeScheduleDatabase tests passed.';
    end
end
