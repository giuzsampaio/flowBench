function results = test_component_advisor()
    results = struct('name', 'ComponentAdvisor', 'passed', true, ...
        'maxErr', 0, 'details', '');
    failMsgs = {};

    advisor = ComponentAdvisor();

    % Test 1: Exact match
    hits = advisor.search('gate valve');
    if isempty(hits)
        failMsgs{end+1} = 'search("gate valve") returned no results';
    elseif ~strcmp(hits(1).component, 'Valve')
        failMsgs{end+1} = sprintf('search("gate valve") top result: %s, expected Valve', hits(1).component);
    end

    % Test 2: Partial match
    hits = advisor.search('90 elbow');
    if isempty(hits)
        failMsgs{end+1} = 'search("90 elbow") returned no results';
    elseif ~strcmp(hits(1).component, 'Bend')
        failMsgs{end+1} = sprintf('search("90 elbow") top result: %s, expected Bend', hits(1).component);
    end

    % Test 3: Returns max 5 results
    hits = advisor.search('valve');
    if numel(hits) > 5
        failMsgs{end+1} = sprintf('search("valve") returned %d results, expected <= 5', numel(hits));
    end

    % Test 4: No match returns empty
    hits = advisor.search('xyzzy_nonexistent_12345');
    if ~isempty(hits)
        failMsgs{end+1} = 'search for nonsense string should return empty';
    end

    % Test 5: getCategories returns non-empty
    cats = advisor.getCategories();
    if numel(cats) < 3
        failMsgs{end+1} = sprintf('getCategories returned %d, expected >= 3', numel(cats));
    end

    % Test 6: getByCategory returns entries
    entries = advisor.getByCategory('Valves');
    if numel(entries) < 3
        failMsgs{end+1} = sprintf('getByCategory("Valves") returned %d, expected >= 3', numel(entries));
    end

    if ~isempty(failMsgs)
        results.passed = false;
        results.details = strjoin(failMsgs, '\n');
    else
        results.details = 'All ComponentAdvisor tests passed.';
    end
end
