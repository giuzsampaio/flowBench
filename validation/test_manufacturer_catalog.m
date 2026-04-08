function results = test_manufacturer_catalog()
    results = struct('name', 'ManufacturerCatalog', 'passed', true, ...
        'maxErr', 0, 'details', '');
    failMsgs = {};

    cat = ManufacturerCatalog();

    % Test 1: listCategories
    cats = cat.listCategories();
    if ~any(strcmp(cats, 'valves'))
        failMsgs{end+1} = 'listCategories missing "valves"';
    end

    % Test 2: listManufacturers
    mfrs = cat.listManufacturers('valves');
    if isempty(mfrs)
        failMsgs{end+1} = 'listManufacturers("valves") is empty';
    end

    % Test 3: getModels
    models = cat.getModels('valves', mfrs{1});
    if isempty(models)
        failMsgs{end+1} = 'getModels returned empty';
    end

    % Test 4: getData returns table
    data = cat.getData('valves', mfrs{1}, models{1});
    if isempty(data) || ~istable(data)
        failMsgs{end+1} = 'getData did not return a table';
    end

    % Test 5: Pump curve data has expected columns
    pumpData = cat.getData('pumps', 'Example', 'CP-50');
    if ~isempty(pumpData)
        if ~all(ismember({'flow_m3h', 'head_m'}, pumpData.Properties.VariableNames))
            failMsgs{end+1} = 'Pump data missing flow_m3h or head_m columns';
        end
    else
        failMsgs{end+1} = 'Could not load pump data';
    end

    if ~isempty(failMsgs)
        results.passed = false;
        results.details = strjoin(failMsgs, '\n');
    else
        results.details = 'All ManufacturerCatalog tests passed.';
    end
end
