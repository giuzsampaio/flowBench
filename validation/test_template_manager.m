function results = test_template_manager()
    results = struct('name', 'TemplateManager', 'passed', true, ...
        'maxErr', 0, 'details', '');
    failMsgs = {};

    tm = TemplateManager();

    % Test 1: listTemplates returns cell array (may be empty)
    templates = tm.listTemplates();
    if ~iscell(templates)
        failMsgs{end+1} = 'listTemplates should return cell array';
    end

    % Test 2: Save and load a template
    net = FlowNetwork();
    n1 = FlowNode('TestNode1'); n1.position = [0 0]; n1.isBoundary = true;
    n2 = FlowNode('TestNode2'); n2.position = [2 0];
    net.addNode(n1);
    net.addNode(n2);
    lnk = StandardLink('TestPipe');
    lnk.nodeFromID = n1.id;
    lnk.nodeToID   = n2.id;
    net.addLink(lnk);

    nodeIDs = {n1.id, n2.id};
    linkIDs = {lnk.id};
    interfaceNodeIDs = {n1.id};

    meta = struct('name', 'Test Template', 'description', 'A test', ...
        'author', 'TestBot', 'category', 'Test');

    tm.saveTemplate(net, nodeIDs, linkIDs, interfaceNodeIDs, meta);

    % Test 3: Template appears in list
    templates = tm.listTemplates();
    found = false;
    for k = 1:numel(templates)
        if strcmp(templates{k}.name, 'Test Template')
            found = true;
            break
        end
    end
    if ~found
        failMsgs{end+1} = 'Saved template not found in listTemplates';
    end

    % Test 4: Load template returns struct with nodes and links
    if found
        tmplData = tm.loadTemplate(templates{k}.filename);
        if ~isfield(tmplData, 'nodes') || ~isfield(tmplData, 'links')
            failMsgs{end+1} = 'loadTemplate missing nodes or links field';
        end
        if ~isfield(tmplData, 'interfaceNodeIDs')
            failMsgs{end+1} = 'loadTemplate missing interfaceNodeIDs';
        end
    end

    % Cleanup: delete test template file
    try
        testFile = fullfile(tm.getTemplateDir(), 'Test_Template.fbtemplate');
        if isfile(testFile), delete(testFile); end
    catch
    end

    if ~isempty(failMsgs)
        results.passed = false;
        results.details = strjoin(failMsgs, '\n');
    else
        results.details = 'All TemplateManager tests passed.';
    end
end
