function results = test_llm_client()
    results = struct('name', 'LLMClient', 'passed', true, ...
        'maxErr', 0, 'details', '');
    failMsgs = {};

    client = LLMClient();

    % Test 1: Default backend is 'none'
    if ~strcmp(client.getBackend(), 'none')
        failMsgs{end+1} = sprintf('Default backend: %s, expected none', client.getBackend());
    end

    % Test 2: ask() with 'none' backend returns empty
    resp = client.ask('test query');
    if ~isempty(resp)
        failMsgs{end+1} = 'ask() with none backend should return empty';
    end

    % Test 3: isConfigured returns false for 'none'
    if client.isConfigured()
        failMsgs{end+1} = 'isConfigured() should be false for none backend';
    end

    % Test 4: setBackend accepts valid values
    try
        client.setBackend('none');
        client.setBackend('ollama');
        client.setBackend('azure');
        client.setBackend('none');
    catch e
        failMsgs{end+1} = sprintf('setBackend failed: %s', e.message);
    end

    % Test 5: buildSystemPrompt returns non-empty string
    prompt = client.buildSystemPrompt();
    if isempty(prompt) || strlength(string(prompt)) < 50
        failMsgs{end+1} = 'buildSystemPrompt returned too short';
    end

    if ~isempty(failMsgs)
        results.passed = false;
        results.details = strjoin(failMsgs, '\n');
    else
        results.details = 'All LLMClient tests passed.';
    end
end
