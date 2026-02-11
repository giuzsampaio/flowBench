classdef NotesDialog < handle
    % NotesDialog  Timestamped model notes editor.
    %
    %   Allows users to view, add, and manage timestamped notes attached
    %   to the network model.  Notes auto-save on close.
    %
    %   Example:
    %       dlg = NotesDialog(myNetwork);

    properties
        fig         % uifigure handle
        network     % FlowNetwork handle
    end

    properties (Access = private)
        notesDisplay    % uitextarea (read-only, shows existing notes)
        newNoteInput    % uitextarea (editable, for new note)
    end

    methods
        function obj = NotesDialog(network)
            % NotesDialog  Construct and display the dialog.

            obj.network = network;

            obj.fig = uifigure('Name', 'Model Notes', ...
                'Position', [200 100 500 400], ...
                'Resize', 'off', ...
                'CloseRequestFcn', @(~,~) obj.onClose());

            % --- Existing Notes (read-only) ---
            uilabel(obj.fig, 'Text', 'Notes History:', ...
                'Position', [20 365 200 22], ...
                'FontWeight', 'bold');

            obj.notesDisplay = uitextarea(obj.fig, ...
                'Position', [20 160 460 200], ...
                'Editable', 'off', ...
                'Value', {''});

            obj.refreshNotesDisplay();

            % --- New Note Input ---
            uilabel(obj.fig, 'Text', 'New Note:', ...
                'Position', [20 130 200 22], ...
                'FontWeight', 'bold');

            obj.newNoteInput = uitextarea(obj.fig, ...
                'Position', [20 60 460 70], ...
                'Value', {''});

            % --- Buttons ---
            uibutton(obj.fig, 'push', ...
                'Text', 'Add Note', ...
                'Position', [20 15 100 35], ...
                'ButtonPushedFcn', @(~,~) obj.onAddNote());

            uibutton(obj.fig, 'push', ...
                'Text', 'Clear All', ...
                'Position', [130 15 100 35], ...
                'ButtonPushedFcn', @(~,~) obj.onClearAll());

            uibutton(obj.fig, 'push', ...
                'Text', 'Close', ...
                'Position', [400 15 80 35], ...
                'ButtonPushedFcn', @(~,~) obj.onClose());
        end
    end

    methods (Access = private)
        function notes = getNetworkNotes(obj)
            % Retrieve notes cell array from network.
            if isprop(obj.network, 'notes') && iscell(obj.network.notes)
                notes = obj.network.notes;
            else
                notes = {};
            end
        end

        function setNetworkNotes(obj, notes)
            % Store notes cell array on network.
            if isprop(obj.network, 'notes')
                obj.network.notes = notes;
            end
        end

        function refreshNotesDisplay(obj)
            notes = obj.getNetworkNotes();
            if isempty(notes)
                obj.notesDisplay.Value = {'(No notes yet)'};
                return
            end

            lines = {};
            for k = 1:numel(notes)
                entry = notes{k};
                if isstruct(entry) && isfield(entry, 'timestamp') && isfield(entry, 'text')
                    header = sprintf('[%s]', entry.timestamp);
                    textLines = strsplit(entry.text, newline);
                    lines{end+1} = header; %#ok<AGROW>
                    for j = 1:numel(textLines)
                        lines{end+1} = ['  ' textLines{j}]; %#ok<AGROW>
                    end
                    lines{end+1} = ''; %#ok<AGROW>
                elseif ischar(entry)
                    lines{end+1} = entry; %#ok<AGROW>
                end
            end

            obj.notesDisplay.Value = lines;
        end

        function onAddNote(obj)
            rawText = obj.newNoteInput.Value;
            if iscell(rawText)
                noteText = strjoin(rawText, newline);
            else
                noteText = char(rawText);
            end
            noteText = strtrim(noteText);

            if isempty(noteText)
                uialert(obj.fig, 'Please enter a note before adding.', 'Empty Note');
                return
            end

            entry.timestamp = datestr(now, 'yyyy-mm-dd HH:MM:SS'); %#ok<TNOW1,DATST>
            entry.text = noteText;

            notes = obj.getNetworkNotes();
            % Prepend new note to the beginning
            notes = [{entry}, notes(:)'];
            obj.setNetworkNotes(notes);

            obj.newNoteInput.Value = {''};
            obj.refreshNotesDisplay();
        end

        function onClearAll(obj)
            selection = uiconfirm(obj.fig, ...
                'Are you sure you want to clear all notes?', ...
                'Clear Notes', ...
                'Options', {'Yes', 'No'}, ...
                'DefaultOption', 'No');
            if strcmp(selection, 'Yes')
                obj.setNetworkNotes({});
                obj.refreshNotesDisplay();
            end
        end

        function onClose(obj)
            % Auto-save is implicit: notes are written directly to the
            % network handle object in onAddNote.
            delete(obj.fig);
        end
    end
end
