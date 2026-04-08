classdef LLMClient < handle
    % LLMClient  Pluggable LLM backend for natural language component matching.
    %
    %   client = LLMClient();
    %   client.setBackend('azure');
    %   client.setAzureEndpoint('https://mycompany.openai.azure.com/...');
    %   client.setAzureApiKey('sk-...');
    %   response = client.ask('I have a 4-inch gate valve');

    properties (Access = private)
        backend     (1,:) char = 'none'
        azureEndpoint (1,:) char = ''
        azureApiKey   (1,:) char = ''
        azureDeployment (1,:) char = ''
        ollamaUrl   (1,:) char = 'http://localhost:11434'
        ollamaModel (1,:) char = 'phi3'
    end

    methods
        function obj = LLMClient()
        end

        function setBackend(obj, name)
            validBackends = {'none', 'ollama', 'azure'};
            if ~any(strcmp(name, validBackends))
                error('LLMClient:InvalidBackend', ...
                    'Backend must be one of: %s', strjoin(validBackends, ', '));
            end
            obj.backend = name;
        end

        function name = getBackend(obj)
            name = obj.backend;
        end

        function tf = isConfigured(obj)
            switch obj.backend
                case 'none'
                    tf = false;
                case 'ollama'
                    tf = true;
                case 'azure'
                    tf = ~isempty(obj.azureEndpoint) && ~isempty(obj.azureApiKey);
                otherwise
                    tf = false;
            end
        end

        function setAzureEndpoint(obj, url)
            obj.azureEndpoint = url;
        end

        function setAzureApiKey(obj, key)
            obj.azureApiKey = key;
        end

        function setAzureDeployment(obj, deployment)
            obj.azureDeployment = deployment;
        end

        function setOllamaUrl(obj, url)
            obj.ollamaUrl = url;
        end

        function setOllamaModel(obj, model)
            obj.ollamaModel = model;
        end

        function response = ask(obj, userQuery)
            if ~obj.isConfigured()
                response = '';
                return
            end

            systemPrompt = obj.buildSystemPrompt();

            switch obj.backend
                case 'azure'
                    response = obj.callAzure(systemPrompt, userQuery);
                case 'ollama'
                    response = obj.callOllama(systemPrompt, userQuery);
                otherwise
                    response = '';
            end
        end

        function prompt = buildSystemPrompt(obj) %#ok<MANU>
            prompt = [ ...
                'You are a component advisor for FlowBench, a flow network simulator. ', ...
                'The user will describe a physical component. You must respond with a JSON object ', ...
                'matching this structure: {"component": "<FlowBenchType>", "presets": {<key: value>}, ', ...
                '"description": "<short description>"}. ', ...
                'Available FlowBench component types: ', ...
                'Bend (pipe bend/elbow), Valve (gate/globe/ball/butterfly/check/needle/relief), ', ...
                'Orifice (orifice plate/venturi), AreaChange (reducer/expander), ', ...
                'Tee (3-port junction), Cross (4-port junction), WyeSymmetric, WyeAsymmetric, ', ...
                'Pump (centrifugal/PD), Fan (axial/centrifugal), VacuumPump, ', ...
                'HeatExchanger (shell-and-tube/plate/crossflow), HeatSink, ColdPlate, ', ...
                'Filter, Screen (strainer), Inlet, Exhaust, Nozzle, Coil, ', ...
                'QuickDisconnect, GenericResistance, BoundaryNode (fixed P/T boundary), GenericNode. ', ...
                'Respond ONLY with the JSON object, no other text.'];
        end
    end

    methods (Access = private)
        function response = callAzure(obj, systemPrompt, userQuery)
            try
                url = obj.azureEndpoint;
                if ~isempty(obj.azureDeployment) && ~contains(url, 'deployments')
                    url = sprintf('%s/openai/deployments/%s/chat/completions?api-version=2024-12-01', ...
                        obj.azureEndpoint, obj.azureDeployment);
                end

                body = struct();
                body.messages = [ ...
                    struct('role', 'system', 'content', systemPrompt), ...
                    struct('role', 'user', 'content', userQuery)];
                body.temperature = 0.1;
                body.max_tokens = 300;

                options = weboptions('HeaderFields', {'api-key', obj.azureApiKey; ...
                    'Content-Type', 'application/json'}, ...
                    'MediaType', 'application/json', ...
                    'Timeout', 15);

                result = webwrite(url, body, options);

                if isstruct(result) && isfield(result, 'choices') && ~isempty(result.choices)
                    response = result.choices(1).message.content;
                else
                    response = '';
                end
            catch
                response = '';
            end
        end

        function response = callOllama(obj, systemPrompt, userQuery)
            try
                url = sprintf('%s/api/generate', obj.ollamaUrl);

                body = struct();
                body.model  = obj.ollamaModel;
                body.prompt = sprintf('%s\n\nUser: %s', systemPrompt, userQuery);
                body.stream = false;

                options = weboptions('MediaType', 'application/json', 'Timeout', 30);
                result = webwrite(url, body, options);

                if isstruct(result) && isfield(result, 'response')
                    response = result.response;
                else
                    response = '';
                end
            catch
                response = '';
            end
        end
    end
end
