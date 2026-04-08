classdef FlowBenchApp < handle
    % FlowBenchApp  Main application window for flowBench.
    %
    %   Creates the primary UIFigure with menu bar, toolbar, component
    %   toolbox, interactive canvas, and status bar.  Coordinates all
    %   user interactions, file I/O, solver invocation, and tool switching.
    %
    %   Example:
    %       app = FlowBenchApp();

    % -----------------------------------------------------------------
    %  Properties
    % -----------------------------------------------------------------
    properties
        fig                             % uifigure handle
        network                         % FlowNetwork handle (or struct-based data)
        canvas                          % NetworkCanvas handle
        toolbox                         % ComponentToolbox handle
        undoManager                     % UndoRedoManager handle
        multiTool                       % MultiTool handle
        resultsProbe                    % ResultsProbe handle

        statusLabel                     % uilabel for status bar text
        currentTool     (1,:) char = 'multitool'  % 'multitool' or 'probe'

        menuHandles     struct = struct()    % Struct of uimenu handles
        toolbarHandles  struct = struct()    % Struct of uibutton handles

        recentFiles     cell = {}            % Cell array of recently opened file paths
    end

    properties (Access = private)
        mainGrid                        % Top-level grid layout
        toolbarPanel                    % Toolbar uipanel
        toolboxPanel                    % Left-side uipanel (wraps ComponentToolbox)
        canvasPanel                     % Center uipanel (wraps NetworkCanvas)
        statusPanel                     % Bottom status bar uipanel
        statusSolverLabel               % Status: solver text
        statusIterLabel                 % Status: iteration count
        statusZoomLabel                 % Status: zoom level
        currentFilePath (1,:) char = '' % Path of currently open file
        heatTransferEnabled (1,1) logical = true  % Heat transfer toggle
    end

    % -----------------------------------------------------------------
    %  Constructor
    % -----------------------------------------------------------------
    methods
        function obj = FlowBenchApp()
            % FlowBenchApp  Launch the main application window.

            % Create the main UIFigure
            obj.fig = uifigure('Name', 'flowBench - Untitled', ...
                'Position', [100 100 1200 800], ...
                'Resize', 'on', ...
                'AutoResizeChildren', 'off', ...
                'CloseRequestFcn', @(~,~) obj.onCloseRequest());

            % Initialize the network as a simple struct-based model
            % (Will be replaced by a proper FlowNetwork class when available)
            obj.initializeNetwork();

            % Create undo/redo manager
            obj.undoManager = UndoRedoManager(obj.network);

            % Build the UI
            obj.buildMenuBar();
            obj.buildLayout();
            obj.buildToolbar();
            obj.buildStatusBar();
            obj.buildToolbox();
            obj.buildCanvas();

            % Create interaction tools
            obj.multiTool    = MultiTool(obj.canvas);
            obj.resultsProbe = ResultsProbe(obj.canvas);

            % Wire resize callback
            obj.fig.SizeChangedFcn = @(~,~) obj.onResize();

            % Load recent files from preferences
            obj.loadRecentFiles();

            % Initial layout
            obj.onResize();
            obj.updateStatusBar('Ready');
        end
    end

    % -----------------------------------------------------------------
    %  File Operations
    % -----------------------------------------------------------------
    methods
        function newModel(obj)
            % newModel  Create a new empty network model.

            answer = uiconfirm(obj.fig, ...
                'Create a new model? Unsaved changes will be lost.', ...
                'New Model', 'Options', {'OK', 'Cancel'}, ...
                'DefaultOption', 2, 'CancelOption', 2);
            if ~strcmp(answer, 'OK')
                return
            end

            obj.initializeNetwork();
            obj.undoManager.network = obj.network;
            obj.undoManager.clear();
            obj.canvas.network = obj.network;
            obj.currentFilePath = '';
            obj.canvas.selectedIDs = string.empty;
            obj.canvas.refresh();
            obj.updateTitle();
            obj.updateStatusBar('New model created');
        end

        function openModel(obj)
            % openModel  Open a model from a .mat file.

            [file, path] = uigetfile({'*.mat', 'flowBench Model (*.mat)'; ...
                                       '*.*', 'All Files'}, ...
                                      'Open Model');
            if isequal(file, 0)
                return
            end
            fullPath = fullfile(path, file);
            obj.loadModelFromFile(fullPath);
        end

        function saveModel(obj)
            % saveModel  Save the current model. Prompts for path if new.

            if isempty(obj.currentFilePath)
                obj.saveModelAs();
            else
                obj.saveModelToFile(obj.currentFilePath);
            end
        end

        function saveModelAs(obj)
            % saveModelAs  Save the model to a new file.

            [file, path] = uiputfile({'*.mat', 'flowBench Model (*.mat)'}, ...
                                      'Save Model As');
            if isequal(file, 0)
                return
            end
            fullPath = fullfile(path, file);
            obj.saveModelToFile(fullPath);
        end

        function exportImage(obj)
            % exportImage  Export the canvas as an image file.

            [file, path] = uiputfile({'*.png', 'PNG Image'; ...
                                       '*.jpg', 'JPEG Image'; ...
                                       '*.pdf', 'PDF Document'; ...
                                       '*.svg', 'SVG Vector'}, ...
                                      'Export Image');
            if isequal(file, 0)
                return
            end
            fullPath = fullfile(path, file);
            try
                exportgraphics(obj.canvas.ax, fullPath, 'Resolution', 300);
                obj.updateStatusBar(sprintf('Exported to %s', file));
            catch me
                uialert(obj.fig, me.message, 'Export Error');
            end
        end

        function copyToClipboard(obj)
            % copyToClipboard  Copy the canvas rendering to the system clipboard.

            try
                copygraphics(obj.canvas.ax, 'Resolution', 150);
                obj.updateStatusBar('Copied to clipboard');
            catch me
                uialert(obj.fig, me.message, 'Clipboard Error');
            end
        end
    end

    % -----------------------------------------------------------------
    %  Solver Operations
    % -----------------------------------------------------------------
    methods
        function runSolver(obj)
            % runSolver  Invoke the network solver.

            obj.updateStatusBar('Running solver...');
            drawnow;

            try
                % First check network
                [isValid, msgs] = NetworkChecker.check(obj.network);
                if ~isValid
                    errMsg = strjoin(msgs, '\n');
                    uialert(obj.fig, errMsg, 'Network Check Failed');
                    obj.updateStatusBar('Solver aborted: network check failed');
                    return
                end

                % Run solver
                solver = SteadySolver(obj.network);
                results = solver.solve();

                obj.network.results  = results;
                obj.network.isSolved = true;

                if solver.converged
                    obj.updateStatusBar(sprintf( ...
                        'Solver converged in %d iterations', solver.iterations));
                else
                    obj.updateStatusBar(sprintf( ...
                        'Solver did NOT converge after %d iterations', solver.iterations));
                end

                % Refresh canvas to show results
                obj.canvas.showResults = true;
                obj.canvas.refresh();
            catch me
                uialert(obj.fig, me.message, 'Solver Error');
                obj.updateStatusBar(sprintf('Solver error: %s', me.message));
            end
        end

        function checkNetwork(obj)
            % checkNetwork  Validate the network without solving.

            obj.updateStatusBar('Checking network...');
            drawnow;

            try
                [isValid, msgs] = NetworkChecker.check(obj.network);
                if isValid
                    uialert(obj.fig, 'Network is valid.', 'Check Passed', ...
                        'Icon', 'success');
                    obj.updateStatusBar('Network check passed');
                else
                    uialert(obj.fig, strjoin(msgs, '\n'), 'Check Results', ...
                        'Icon', 'warning');
                    obj.updateStatusBar(sprintf('Network check: %d issues', numel(msgs)));
                end
            catch me
                uialert(obj.fig, me.message, 'Check Error');
                obj.updateStatusBar('Check error');
            end
        end
    end

    % -----------------------------------------------------------------
    %  Status and Title
    % -----------------------------------------------------------------
    methods
        function updateStatusBar(obj, message)
            % updateStatusBar  Set the status bar message text.

            if ~isempty(obj.statusSolverLabel) && isvalid(obj.statusSolverLabel)
                obj.statusSolverLabel.Text = message;
            end
            if ~isempty(obj.statusZoomLabel) && isvalid(obj.statusZoomLabel)
                obj.statusZoomLabel.Text = sprintf('Zoom: %d%%', ...
                    round(obj.canvas.zoomLevel * 100));
            end
        end

        function updateTitle(obj)
            % updateTitle  Update the figure title bar text.

            if isempty(obj.currentFilePath)
                fileName = 'Untitled';
            else
                [~, fileName, ext] = fileparts(obj.currentFilePath);
                fileName = [fileName ext];
            end
            obj.fig.Name = sprintf('flowBench - %s', fileName);
        end
    end

    % -----------------------------------------------------------------
    %  Build Menu Bar
    % -----------------------------------------------------------------
    methods (Access = private)
        function buildMenuBar(obj)
            % buildMenuBar  Create the complete menu bar structure.

            f = obj.fig;

            % ============ FILE ============
            mFile = uimenu(f, 'Text', '&File');
            obj.menuHandles.fileNew     = uimenu(mFile, 'Text', '&New',        'Accelerator', 'N', 'MenuSelectedFcn', @(~,~) obj.newModel());
            obj.menuHandles.fileOpen    = uimenu(mFile, 'Text', '&Open...',    'Accelerator', 'O', 'MenuSelectedFcn', @(~,~) obj.openModel());
            obj.menuHandles.fileSave    = uimenu(mFile, 'Text', '&Save',       'Accelerator', 'S', 'MenuSelectedFcn', @(~,~) obj.saveModel());
            obj.menuHandles.fileSaveAs  = uimenu(mFile, 'Text', 'Save &As...', 'MenuSelectedFcn', @(~,~) obj.saveModelAs());
            uimenu(mFile, 'Text', '', 'Separator', 'on');  % separator
            obj.menuHandles.fileExport  = uimenu(mFile, 'Text', 'Export &Image...', 'MenuSelectedFcn', @(~,~) obj.exportImage());
            obj.menuHandles.fileCopy    = uimenu(mFile, 'Text', '&Copy to Clipboard', 'MenuSelectedFcn', @(~,~) obj.copyToClipboard());
            obj.menuHandles.filePrint   = uimenu(mFile, 'Text', '&Print...', 'Accelerator', 'P', 'MenuSelectedFcn', @(~,~) obj.onPrint());
            uimenu(mFile, 'Text', '', 'Separator', 'on');
            obj.menuHandles.fileRecent  = uimenu(mFile, 'Text', 'Recent Files');
            obj.rebuildRecentFilesMenu();
            uimenu(mFile, 'Text', '', 'Separator', 'on');
            obj.menuHandles.fileExit    = uimenu(mFile, 'Text', 'E&xit', 'MenuSelectedFcn', @(~,~) obj.onCloseRequest());

            % ============ EDIT ============
            mEdit = uimenu(f, 'Text', '&Edit');
            obj.menuHandles.editUndo       = uimenu(mEdit, 'Text', '&Undo',       'Accelerator', 'Z', 'MenuSelectedFcn', @(~,~) obj.onUndo());
            obj.menuHandles.editRedo       = uimenu(mEdit, 'Text', '&Redo',       'Accelerator', 'Y', 'MenuSelectedFcn', @(~,~) obj.onRedo());
            uimenu(mEdit, 'Text', '', 'Separator', 'on');
            obj.menuHandles.editCut        = uimenu(mEdit, 'Text', 'Cu&t',        'Accelerator', 'X', 'MenuSelectedFcn', @(~,~) obj.onCut());
            obj.menuHandles.editCopy       = uimenu(mEdit, 'Text', '&Copy',       'Accelerator', 'C', 'MenuSelectedFcn', @(~,~) obj.onCopy());
            obj.menuHandles.editPaste      = uimenu(mEdit, 'Text', '&Paste',      'Accelerator', 'V', 'MenuSelectedFcn', @(~,~) obj.onPaste());
            obj.menuHandles.editDelete     = uimenu(mEdit, 'Text', '&Delete',     'MenuSelectedFcn', @(~,~) obj.canvas.deleteSelected());
            uimenu(mEdit, 'Text', '', 'Separator', 'on');
            obj.menuHandles.editSelectAll  = uimenu(mEdit, 'Text', 'Select &All', 'Accelerator', 'A', 'MenuSelectedFcn', @(~,~) obj.canvas.selectAll());
            obj.menuHandles.editRotate     = uimenu(mEdit, 'Text', 'Rotate CC&W', 'Accelerator', 'R', 'MenuSelectedFcn', @(~,~) obj.canvas.rotateSelected());
            uimenu(mEdit, 'Text', '', 'Separator', 'on');

            % Align submenu
            mAlign = uimenu(mEdit, 'Text', 'Ali&gn');
            uimenu(mAlign, 'Text', 'Left',   'MenuSelectedFcn', @(~,~) obj.canvas.alignSelected('Left'));
            uimenu(mAlign, 'Text', 'Center', 'MenuSelectedFcn', @(~,~) obj.canvas.alignSelected('Center'));
            uimenu(mAlign, 'Text', 'Right',  'MenuSelectedFcn', @(~,~) obj.canvas.alignSelected('Right'));
            uimenu(mAlign, 'Text', 'Top',    'MenuSelectedFcn', @(~,~) obj.canvas.alignSelected('Top'));
            uimenu(mAlign, 'Text', 'Middle', 'MenuSelectedFcn', @(~,~) obj.canvas.alignSelected('Middle'));
            uimenu(mAlign, 'Text', 'Bottom', 'MenuSelectedFcn', @(~,~) obj.canvas.alignSelected('Bottom'));

            obj.menuHandles.editDisconnect    = uimenu(mEdit, 'Text', '&Disconnect',     'MenuSelectedFcn', @(~,~) obj.onDisconnect());
            obj.menuHandles.editSetMultiplier = uimenu(mEdit, 'Text', 'Set &Multiplier', 'MenuSelectedFcn', @(~,~) obj.onSetMultiplier());
            uimenu(mEdit, 'Text', '', 'Separator', 'on');
            obj.menuHandles.editNetworkMode   = uimenu(mEdit, 'Text', '&Network Mode',   'MenuSelectedFcn', @(~,~) obj.setNetworkMode());
            obj.menuHandles.editWallpaperMode = uimenu(mEdit, 'Text', '&Wallpaper Mode', 'MenuSelectedFcn', @(~,~) obj.setWallpaperMode());

            % ============ VIEW ============
            mView = uimenu(f, 'Text', '&View');
            obj.menuHandles.viewRulers     = uimenu(mView, 'Text', 'Show &Rulers',     'Checked', 'on', 'MenuSelectedFcn', @(~,~) obj.toggleView('showRulers'));
            obj.menuHandles.viewGridlines  = uimenu(mView, 'Text', 'Show &Gridlines',  'Checked', 'on', 'MenuSelectedFcn', @(~,~) obj.toggleView('showGridlines'));
            obj.menuHandles.viewPagebreaks = uimenu(mView, 'Text', 'Show &Pagebreaks', 'Checked', 'off', 'MenuSelectedFcn', @(~,~) obj.toggleView('showPagebreaks'));
            uimenu(mView, 'Text', '', 'Separator', 'on');
            obj.menuHandles.viewNetwork    = uimenu(mView, 'Text', 'Show &Network',    'Checked', 'on', 'MenuSelectedFcn', @(~,~) obj.toggleView('showNetwork'));
            obj.menuHandles.viewWallpaper  = uimenu(mView, 'Text', 'Show &Wallpaper',  'Checked', 'off', 'MenuSelectedFcn', @(~,~) obj.toggleView('showWallpaper'));
            obj.menuHandles.viewResults    = uimenu(mView, 'Text', 'Show R&esults',    'Checked', 'off', 'MenuSelectedFcn', @(~,~) obj.toggleView('showResults'));
            uimenu(mView, 'Text', '', 'Separator', 'on');
            obj.menuHandles.viewAllNames   = uimenu(mView, 'Text', 'Show &All Names',  'MenuSelectedFcn', @(~,~) obj.onShowAllNames());
            obj.menuHandles.viewSelNames   = uimenu(mView, 'Text', 'Show Se&lected Names', 'MenuSelectedFcn', @(~,~) obj.onShowSelectedNames());
            obj.menuHandles.viewFlowDir    = uimenu(mView, 'Text', 'Show &Flow Direction', 'Checked', 'on', 'MenuSelectedFcn', @(~,~) obj.toggleView('showFlowDirection'));
            uimenu(mView, 'Text', '', 'Separator', 'on');

            % Zoom submenu
            mZoom = uimenu(mView, 'Text', '&Zoom');
            uimenu(mZoom, 'Text', '200%',    'MenuSelectedFcn', @(~,~) obj.onZoom(2.0));
            uimenu(mZoom, 'Text', '150%',    'MenuSelectedFcn', @(~,~) obj.onZoom(1.5));
            uimenu(mZoom, 'Text', '100%',    'MenuSelectedFcn', @(~,~) obj.onZoom(1.0));
            uimenu(mZoom, 'Text', '75%',     'MenuSelectedFcn', @(~,~) obj.onZoom(0.75));
            uimenu(mZoom, 'Text', '50%',     'MenuSelectedFcn', @(~,~) obj.onZoom(0.5));
            uimenu(mZoom, 'Text', 'Fit',     'MenuSelectedFcn', @(~,~) obj.canvas.fitToWindow());
            uimenu(mZoom, 'Text', 'Custom...', 'MenuSelectedFcn', @(~,~) obj.onZoomCustom());

            obj.menuHandles.viewWorkspace  = uimenu(mView, 'Text', '&Workspace', 'MenuSelectedFcn', @(~,~) obj.onWorkspace());
            obj.menuHandles.viewFind       = uimenu(mView, 'Text', 'Fi&nd...',   'Accelerator', 'F', 'MenuSelectedFcn', @(~,~) obj.onFind());
            uimenu(mView, 'Text', '', 'Separator', 'on');
            obj.menuHandles.viewPrefs      = uimenu(mView, 'Text', '&Preferences...', 'MenuSelectedFcn', @(~,~) obj.onPreferences());

            % ============ MODEL ============
            mModel = uimenu(f, 'Text', '&Model');
            obj.menuHandles.modelHeatTransfer  = uimenu(mModel, 'Text', '&Heat Transfer',     'Checked', 'on', 'MenuSelectedFcn', @(~,~) obj.toggleHeatTransfer());
            obj.menuHandles.modelFluidProps    = uimenu(mModel, 'Text', '&Fluid Properties...', 'MenuSelectedFcn', @(~,~) obj.onFluidProperties());
            obj.menuHandles.modelAmbient       = uimenu(mModel, 'Text', '&Ambient Conditions...', 'MenuSelectedFcn', @(~,~) obj.onAmbientConditions());
            obj.menuHandles.modelInitial       = uimenu(mModel, 'Text', '&Initial Conditions...', 'MenuSelectedFcn', @(~,~) obj.onInitialConditions());
            uimenu(mModel, 'Text', '', 'Separator', 'on');
            obj.menuHandles.modelUnits         = uimenu(mModel, 'Text', '&Units Stencil...',   'MenuSelectedFcn', @(~,~) obj.onUnitsStencil());
            obj.menuHandles.modelOutputFmt     = uimenu(mModel, 'Text', '&Output Formats...',  'MenuSelectedFcn', @(~,~) obj.onOutputFormats());
            uimenu(mModel, 'Text', '', 'Separator', 'on');
            obj.menuHandles.modelSummary       = uimenu(mModel, 'Text', 'Component &Summary',  'MenuSelectedFcn', @(~,~) obj.onComponentSummary());
            obj.menuHandles.modelNotes         = uimenu(mModel, 'Text', '&Notes...',           'MenuSelectedFcn', @(~,~) obj.onNotes());
            uimenu(mModel, 'Text', 'Component Advisor', ...
                'Separator', 'on');
            uimenu(mModel, 'Text', '  Edit Library...', ...
                'MenuSelectedFcn', @(~,~) AdvisorEditorDialog(ComponentAdvisor()));
            uimenu(mModel, 'Text', '  Reload Library', ...
                'MenuSelectedFcn', @(~,~) ComponentAdvisor().reload());

            % ============ ANALYZE ============
            mAnalyze = uimenu(f, 'Text', '&Analyze');
            obj.menuHandles.analyzeCheck   = uimenu(mAnalyze, 'Text', '&Check Network', 'MenuSelectedFcn', @(~,~) obj.checkNetwork());
            obj.menuHandles.analyzeRun     = uimenu(mAnalyze, 'Text', '&Run',           'Accelerator', 'E', 'MenuSelectedFcn', @(~,~) obj.runSolver());
            uimenu(mAnalyze, 'Text', '', 'Separator', 'on');

            mPostProc = uimenu(mAnalyze, 'Text', '&Post Processing');
            uimenu(mPostProc, 'Text', '&Plots',  'MenuSelectedFcn', @(~,~) obj.onPostPlots());
            uimenu(mPostProc, 'Text', '&Tables', 'MenuSelectedFcn', @(~,~) obj.onPostTables());

            obj.menuHandles.analyzeAnimate = uimenu(mAnalyze, 'Text', '&Animate Flow',  'MenuSelectedFcn', @(~,~) obj.onAnimateFlow());
            obj.menuHandles.analyzeResults = uimenu(mAnalyze, 'Text', 'Results &Shown',  'MenuSelectedFcn', @(~,~) obj.toggleView('showResults'));

            % ============ TOOLS ============
            mTools = uimenu(f, 'Text', '&Tools');
            obj.menuHandles.toolsDatabase   = uimenu(mTools, 'Text', '&Database...',       'MenuSelectedFcn', @(~,~) obj.onDatabase());
            obj.menuHandles.toolsGlobalEdit = uimenu(mTools, 'Text', '&Global Editing...', 'MenuSelectedFcn', @(~,~) obj.onGlobalEditing());
            uimenu(mTools, 'Text', '', 'Separator', 'on');
            obj.menuHandles.toolsSettings   = uimenu(mTools, 'Text', '&Settings...',       'MenuSelectedFcn', @(~,~) obj.onSettings());

            % ============ WINDOW ============
            mWindow = uimenu(f, 'Text', '&Window');
            obj.menuHandles.winCascade    = uimenu(mWindow, 'Text', '&Cascade',        'MenuSelectedFcn', @(~,~) obj.onCascade());
            obj.menuHandles.winTile       = uimenu(mWindow, 'Text', '&Tile',           'MenuSelectedFcn', @(~,~) obj.onTile());
            obj.menuHandles.winArrange    = uimenu(mWindow, 'Text', '&Arrange Icons',  'MenuSelectedFcn', @(~,~) obj.onArrangeIcons());
            uimenu(mWindow, 'Text', '', 'Separator', 'on');
            obj.menuHandles.winClosePlots  = uimenu(mWindow, 'Text', 'Close All &Plots',  'MenuSelectedFcn', @(~,~) obj.onCloseAllPlots());
            obj.menuHandles.winCloseTables = uimenu(mWindow, 'Text', 'Close All &Tables', 'MenuSelectedFcn', @(~,~) obj.onCloseAllTables());

            % ============ HELP ============
            mHelp = uimenu(f, 'Text', '&Help');
            obj.menuHandles.helpContents = uimenu(mHelp, 'Text', '&Contents',  'MenuSelectedFcn', @(~,~) obj.onHelpContents());
            uimenu(mHelp, 'Text', '', 'Separator', 'on');
            obj.menuHandles.helpAbout    = uimenu(mHelp, 'Text', '&About flowBench', 'MenuSelectedFcn', @(~,~) obj.onAbout());
        end

        % ---------------------------------------------------------
        %  Build Layout
        % ---------------------------------------------------------
        function buildLayout(obj)
            % buildLayout  Create the top-level grid layout with panels.

            obj.mainGrid = uigridlayout(obj.fig, ...
                'ColumnWidth', {180, '1x'}, ...
                'RowHeight', {30, '1x', 25}, ...
                'ColumnSpacing', 0, ...
                'RowSpacing', 0, ...
                'Padding', [0 0 0 0]);

            % Toolbar panel (spans both columns)
            obj.toolbarPanel = uipanel(obj.mainGrid, ...
                'BorderType', 'line', ...
                'BackgroundColor', [0.96 0.96 0.96]);
            obj.toolbarPanel.Layout.Row = 1;
            obj.toolbarPanel.Layout.Column = [1 2];

            % Toolbox panel (left column, middle row)
            obj.toolboxPanel = uipanel(obj.mainGrid, ...
                'BorderType', 'none', ...
                'BackgroundColor', [0.94 0.94 0.94]);
            obj.toolboxPanel.Layout.Row = 2;
            obj.toolboxPanel.Layout.Column = 1;

            % Canvas panel (right column, middle row)
            obj.canvasPanel = uipanel(obj.mainGrid, ...
                'BorderType', 'none', ...
                'BackgroundColor', [1 1 1]);
            obj.canvasPanel.Layout.Row = 2;
            obj.canvasPanel.Layout.Column = 2;

            % Status bar panel (spans both columns, bottom)
            obj.statusPanel = uipanel(obj.mainGrid, ...
                'BorderType', 'line', ...
                'BackgroundColor', [0.94 0.94 0.94]);
            obj.statusPanel.Layout.Row = 3;
            obj.statusPanel.Layout.Column = [1 2];
        end

        % ---------------------------------------------------------
        %  Build Toolbar
        % ---------------------------------------------------------
        function buildToolbar(obj)
            % buildToolbar  Create toolbar buttons inside the toolbar panel.

            gl = uigridlayout(obj.toolbarPanel, ...
                'ColumnWidth', repmat({30}, 1, 14), ...
                'RowHeight', {'1x'}, ...
                'ColumnSpacing', 2, ...
                'Padding', [4 2 4 2]);

            col = 0;

            % File group
            col = col + 1;
            obj.toolbarHandles.tbNew  = uibutton(gl, 'Text', 'New', 'FontSize', 8, ...
                'Tooltip', 'New Model (Ctrl+N)', ...
                'ButtonPushedFcn', @(~,~) obj.newModel());
            obj.toolbarHandles.tbNew.Layout.Column = col;

            col = col + 1;
            obj.toolbarHandles.tbOpen = uibutton(gl, 'Text', 'Open', 'FontSize', 8, ...
                'Tooltip', 'Open Model (Ctrl+O)', ...
                'ButtonPushedFcn', @(~,~) obj.openModel());
            obj.toolbarHandles.tbOpen.Layout.Column = col;

            col = col + 1;
            obj.toolbarHandles.tbSave = uibutton(gl, 'Text', 'Save', 'FontSize', 8, ...
                'Tooltip', 'Save Model (Ctrl+S)', ...
                'ButtonPushedFcn', @(~,~) obj.saveModel());
            obj.toolbarHandles.tbSave.Layout.Column = col;

            % Separator (empty column)
            col = col + 1;

            % Edit group
            col = col + 1;
            obj.toolbarHandles.tbUndo = uibutton(gl, 'Text', 'Undo', 'FontSize', 8, ...
                'Tooltip', 'Undo (Ctrl+Z)', ...
                'ButtonPushedFcn', @(~,~) obj.onUndo());
            obj.toolbarHandles.tbUndo.Layout.Column = col;

            col = col + 1;
            obj.toolbarHandles.tbRedo = uibutton(gl, 'Text', 'Redo', 'FontSize', 8, ...
                'Tooltip', 'Redo (Ctrl+Y)', ...
                'ButtonPushedFcn', @(~,~) obj.onRedo());
            obj.toolbarHandles.tbRedo.Layout.Column = col;

            % Separator
            col = col + 1;

            % View group
            col = col + 1;
            obj.toolbarHandles.tbZoomIn  = uibutton(gl, 'Text', 'Z+', 'FontSize', 8, ...
                'Tooltip', 'Zoom In', ...
                'ButtonPushedFcn', @(~,~) obj.onZoom(obj.canvas.zoomLevel * 1.25));
            obj.toolbarHandles.tbZoomIn.Layout.Column = col;

            col = col + 1;
            obj.toolbarHandles.tbZoomOut = uibutton(gl, 'Text', 'Z-', 'FontSize', 8, ...
                'Tooltip', 'Zoom Out', ...
                'ButtonPushedFcn', @(~,~) obj.onZoom(obj.canvas.zoomLevel / 1.25));
            obj.toolbarHandles.tbZoomOut.Layout.Column = col;

            col = col + 1;
            obj.toolbarHandles.tbFit     = uibutton(gl, 'Text', 'Fit', 'FontSize', 8, ...
                'Tooltip', 'Fit to Window', ...
                'ButtonPushedFcn', @(~,~) obj.canvas.fitToWindow());
            obj.toolbarHandles.tbFit.Layout.Column = col;

            % Separator
            col = col + 1;

            % Analyze group
            col = col + 1;
            obj.toolbarHandles.tbRun   = uibutton(gl, 'Text', 'Run', 'FontSize', 8, ...
                'FontWeight', 'bold', 'FontColor', [0 0.5 0], ...
                'Tooltip', 'Run Solver (Ctrl+E)', ...
                'ButtonPushedFcn', @(~,~) obj.runSolver());
            obj.toolbarHandles.tbRun.Layout.Column = col;

            col = col + 1;
            obj.toolbarHandles.tbCheck = uibutton(gl, 'Text', 'Chk', 'FontSize', 8, ...
                'Tooltip', 'Check Network', ...
                'ButtonPushedFcn', @(~,~) obj.checkNetwork());
            obj.toolbarHandles.tbCheck.Layout.Column = col;

            % Tool selectors (extra columns)
            % Expand grid
            gl.ColumnWidth = [gl.ColumnWidth, {30, 30}];

            col = col + 1;
            obj.toolbarHandles.tbMultiTool = uibutton(gl, 'Text', 'MT', 'FontSize', 8, ...
                'Tooltip', 'MultiTool (Select/Move/Connect)', ...
                'BackgroundColor', [0.7 0.85 1.0], ...
                'ButtonPushedFcn', @(~,~) obj.setCurrentTool('multitool'));
            obj.toolbarHandles.tbMultiTool.Layout.Column = col;

            col = col + 1;
            obj.toolbarHandles.tbProbe = uibutton(gl, 'Text', 'Prb', 'FontSize', 8, ...
                'Tooltip', 'Results Probe', ...
                'ButtonPushedFcn', @(~,~) obj.setCurrentTool('probe'));
            obj.toolbarHandles.tbProbe.Layout.Column = col;
        end

        % ---------------------------------------------------------
        %  Build Status Bar
        % ---------------------------------------------------------
        function buildStatusBar(obj)
            % buildStatusBar  Create the bottom status bar with 3 sections.

            gl = uigridlayout(obj.statusPanel, ...
                'ColumnWidth', {'2x', 100, 100}, ...
                'RowHeight', {'1x'}, ...
                'Padding', [6 0 6 0], ...
                'ColumnSpacing', 8);

            obj.statusSolverLabel = uilabel(gl, ...
                'Text', 'Ready', ...
                'FontSize', 10);
            obj.statusSolverLabel.Layout.Column = 1;

            obj.statusIterLabel = uilabel(gl, ...
                'Text', 'Iter: 0', ...
                'FontSize', 10, ...
                'HorizontalAlignment', 'center');
            obj.statusIterLabel.Layout.Column = 2;

            obj.statusZoomLabel = uilabel(gl, ...
                'Text', 'Zoom: 100%', ...
                'FontSize', 10, ...
                'HorizontalAlignment', 'right');
            obj.statusZoomLabel.Layout.Column = 3;

            obj.statusLabel = obj.statusSolverLabel;
        end

        % ---------------------------------------------------------
        %  Build Toolbox
        % ---------------------------------------------------------
        function buildToolbox(obj)
            % buildToolbox  Create the ComponentToolbox in the left panel.

            obj.toolbox = ComponentToolbox(obj.toolboxPanel, obj);
        end

        % ---------------------------------------------------------
        %  Build Canvas
        % ---------------------------------------------------------
        function buildCanvas(obj)
            % buildCanvas  Create the NetworkCanvas in the center panel.

            canvasGrid = uigridlayout(obj.canvasPanel, ...
                'ColumnWidth', {'1x'}, ...
                'RowHeight', {'1x'}, ...
                'Padding', [0 0 0 0]);

            obj.canvas = NetworkCanvas(canvasGrid, obj);
            obj.canvas.network = obj.network;
        end
    end

    % -----------------------------------------------------------------
    %  Menu Callback Implementations
    % -----------------------------------------------------------------
    methods (Access = private)
        % --- Edit callbacks ---
        function onUndo(obj)
            if obj.undoManager.canUndo()
                obj.undoManager.undo();
                obj.canvas.refresh();
                obj.updateStatusBar('Undo');
            end
        end

        function onRedo(obj)
            if obj.undoManager.canRedo()
                obj.undoManager.redo();
                obj.canvas.refresh();
                obj.updateStatusBar('Redo');
            end
        end

        function onCut(obj)
            obj.onCopy();
            obj.canvas.deleteSelected();
        end

        function onCopy(obj)
            % Store selected element data to an application clipboard
            % (using appdata on the figure for simplicity)
            net = obj.network;
            if isempty(net) || ~isvalid(net)
                return
            end
            clipboard_data = {};
            for k = 1:numel(obj.canvas.selectedIDs)
                sid = char(obj.canvas.selectedIDs(k));
                try
                    node = net.getNode(sid);
                    clipboard_data{end+1} = struct('type', 'node', ...
                        'data', node.toStruct()); %#ok<AGROW>
                catch
                    try
                        lnk = net.getLink(sid);
                        clipboard_data{end+1} = struct('type', 'link', ...
                            'data', lnk.toStruct()); %#ok<AGROW>
                    catch
                    end
                end
            end
            setappdata(obj.fig, 'ClipboardData', clipboard_data);
            obj.updateStatusBar(sprintf('Copied %d elements', numel(clipboard_data)));
        end

        function onPaste(obj)
            % Paste from application clipboard
            if ~isappdata(obj.fig, 'ClipboardData')
                return
            end
            clipboard_data = getappdata(obj.fig, 'ClipboardData');
            if isempty(clipboard_data)
                return
            end
            net = obj.network;
            offset = [1.0, 1.0];  % Offset pasted elements
            for k = 1:numel(clipboard_data)
                item = clipboard_data{k};
                if strcmp(item.type, 'node')
                    nodeS = item.data;
                    % Generate new ID
                    newNode = FlowNode(nodeS.name);
                    newNode.position = nodeS.position + offset;
                    newNode.isBoundary = nodeS.isBoundary;
                    newNode.boundaryP = nodeS.boundaryP;
                    newNode.boundaryT = nodeS.boundaryT;
                    net.addNode(newNode);
                end
            end
            obj.canvas.refresh();
            obj.updateStatusBar(sprintf('Pasted %d elements', numel(clipboard_data)));
        end

        function onDisconnect(obj)
            % Disconnect selected links from their nodes
            net = obj.network;
            if isempty(net) || ~isvalid(net)
                return
            end
            for k = 1:numel(obj.canvas.selectedIDs)
                sid = char(obj.canvas.selectedIDs(k));
                try
                    lnk = net.getLink(sid);
                    if ~isempty(lnk.nodeFromID)
                        try
                            fromNode = net.getNode(lnk.nodeFromID);
                            fromNode.removeLink(lnk.id);
                        catch; end
                    end
                    if ~isempty(lnk.nodeToID)
                        try
                            toNode = net.getNode(lnk.nodeToID);
                            toNode.removeLink(lnk.id);
                        catch; end
                    end
                    lnk.nodeFromID = '';
                    lnk.nodeToID = '';
                catch
                end
            end
            obj.canvas.refresh();
            obj.updateStatusBar('Disconnected selected links');
        end

        function onSetMultiplier(obj)
            % Set the multiplier on selected links
            answer = inputdlg('Enter multiplier value:', ...
                'Set Multiplier', 1, {'1'});
            if isempty(answer)
                return
            end
            val = str2double(answer{1});
            if isnan(val) || val < 1
                uialert(obj.fig, 'Multiplier must be a positive number.', 'Invalid Input');
                return
            end
            net = obj.network;
            for k = 1:numel(obj.canvas.selectedIDs)
                sid = char(obj.canvas.selectedIDs(k));
                try
                    lnk = net.getLink(sid);
                    oldMult = lnk.multiplier;
                    lnk.multiplier = val;
                    cmd = obj.undoManager.makeSetMultiplierCommand(sid, oldMult, val);
                    obj.undoManager.undoStack{end+1} = cmd;
                    obj.undoManager.redoStack = {};
                catch
                end
            end
            obj.canvas.refresh();
        end

        function setNetworkMode(obj)
            obj.canvas.showNetwork = true;
            obj.canvas.showWallpaper = false;
            obj.canvas.refresh();
            obj.updateStatusBar('Network mode');
        end

        function setWallpaperMode(obj)
            obj.canvas.showNetwork = false;
            obj.canvas.showWallpaper = true;
            obj.canvas.refresh();
            obj.updateStatusBar('Wallpaper mode');
        end

        % --- View callbacks ---
        function toggleView(obj, propName)
            % Toggle a boolean view property on the canvas
            obj.canvas.(propName) = ~obj.canvas.(propName);

            % Update the menu check mark
            menuMap = struct( ...
                'showRulers',        'viewRulers', ...
                'showGridlines',     'viewGridlines', ...
                'showPagebreaks',    'viewPagebreaks', ...
                'showNetwork',       'viewNetwork', ...
                'showWallpaper',     'viewWallpaper', ...
                'showResults',       'viewResults', ...
                'showFlowDirection', 'viewFlowDir');

            if isfield(menuMap, propName)
                menuField = menuMap.(propName);
                if isfield(obj.menuHandles, menuField)
                    mh = obj.menuHandles.(menuField);
                    if obj.canvas.(propName)
                        mh.Checked = 'on';
                    else
                        mh.Checked = 'off';
                    end
                end
            end

            obj.canvas.refresh();
        end

        function onShowAllNames(obj)
            obj.canvas.showNames = true;
            obj.canvas.refresh();
        end

        function onShowSelectedNames(obj)
            % Only show names for selected elements
            obj.canvas.showNames = false;
            obj.canvas.refresh();
            % Then manually draw names for selected elements only
            % (refresh already handles drawing based on showNames flag)
        end

        function onZoom(obj, level)
            obj.canvas.setZoom(level);
            obj.canvas.refresh();
            obj.statusZoomLabel.Text = sprintf('Zoom: %d%%', round(level * 100));
        end

        function onZoomCustom(obj)
            answer = inputdlg('Enter zoom percentage:', ...
                'Custom Zoom', 1, {num2str(round(obj.canvas.zoomLevel * 100))});
            if isempty(answer)
                return
            end
            val = str2double(answer{1});
            if isnan(val) || val <= 0
                return
            end
            obj.onZoom(val / 100);
        end

        function onWorkspace(obj)
            obj.updateStatusBar('Workspace view');
        end

        function onFind(obj)
            answer = inputdlg('Search for component name:', 'Find', 1, {''});
            if isempty(answer) || isempty(answer{1})
                return
            end
            searchStr = lower(answer{1});
            net = obj.network;
            if isempty(net) || ~isvalid(net)
                return
            end
            try
                nodeIDs = net.getNodeIDs();
            catch
                return
            end
            found = false;
            for k = 1:numel(nodeIDs)
                try
                    node = net.getNode(nodeIDs{k});
                    if contains(lower(node.name), searchStr)
                        obj.canvas.selectedIDs = string(node.id);
                        obj.canvas.refresh();
                        obj.updateStatusBar(sprintf('Found: %s', node.name));
                        found = true;
                        break
                    end
                catch
                end
            end
            if ~found
                uialert(obj.fig, sprintf('No component matching "%s" found.', answer{1}), 'Not Found');
            end
        end

        function onPreferences(obj)
            % Open a preferences dialog
            dlg = uifigure('Name', 'Preferences', 'Position', [300 300 400 300]);
            gl = uigridlayout(dlg, 'ColumnWidth', {150, '1x'}, 'RowHeight', {30, 30, 30, 30, '1x', 35}, 'Padding', [10 10 10 10]);

            uilabel(gl, 'Text', 'Grid Spacing:');
            gsField = uieditfield(gl, 'numeric', 'Value', obj.canvas.gridSpacing);
            gsField.Layout.Row = 1; gsField.Layout.Column = 2;

            uilabel(gl, 'Text', 'Page Width (in):');
            pwField = uieditfield(gl, 'numeric', 'Value', obj.canvas.pageSize(1));
            pwField.Layout.Row = 2; pwField.Layout.Column = 2;

            uilabel(gl, 'Text', 'Page Height (in):');
            phField = uieditfield(gl, 'numeric', 'Value', obj.canvas.pageSize(2));
            phField.Layout.Row = 3; phField.Layout.Column = 2;

            applyBtn = uibutton(gl, 'Text', 'Apply', 'ButtonPushedFcn', ...
                @(~,~) obj.applyPreferences(gsField.Value, pwField.Value, phField.Value, dlg));
            applyBtn.Layout.Row = 6; applyBtn.Layout.Column = [1 2];
        end

        function applyPreferences(obj, gridSpacing, pageW, pageH, dlg)
            obj.canvas.gridSpacing = gridSpacing;
            obj.canvas.pageSize = [pageW pageH];
            obj.canvas.refresh();
            if isvalid(dlg), close(dlg); end
        end

        % --- Model callbacks ---
        function toggleHeatTransfer(obj)
            obj.heatTransferEnabled = ~obj.heatTransferEnabled;
            if obj.heatTransferEnabled
                obj.menuHandles.modelHeatTransfer.Checked = 'on';
            else
                obj.menuHandles.modelHeatTransfer.Checked = 'off';
            end
            obj.updateStatusBar(sprintf('Heat transfer: %s', ...
                mat2str(obj.heatTransferEnabled)));
        end

        function onFluidProperties(obj)
            dlg = uifigure('Name', 'Fluid Properties', 'Position', [300 300 350 250]);
            gl = uigridlayout(dlg, 'ColumnWidth', {120, '1x'}, ...
                'RowHeight', {30, 30, 30, 30, '1x', 35}, 'Padding', [10 10 10 10]);

            uilabel(gl, 'Text', 'Fluid Type:');
            ddFluid = uidropdown(gl, 'Items', {'Air (Ideal Gas)', 'Water', 'Custom'}, ...
                'Value', 'Air (Ideal Gas)');
            ddFluid.Layout.Row = 1; ddFluid.Layout.Column = 2;

            uilabel(gl, 'Text', 'Gas Constant (J/kg/K):');
            rField = uieditfield(gl, 'numeric', 'Value', 287);
            rField.Layout.Row = 2; rField.Layout.Column = 2;

            uilabel(gl, 'Text', 'Gamma:');
            gField = uieditfield(gl, 'numeric', 'Value', 1.4);
            gField.Layout.Row = 3; gField.Layout.Column = 2;

            okBtn = uibutton(gl, 'Text', 'OK', 'ButtonPushedFcn', @(~,~) close(dlg));
            okBtn.Layout.Row = 6; okBtn.Layout.Column = [1 2];

            obj.updateStatusBar('Fluid properties dialog');
        end

        function onAmbientConditions(obj)
            dlg = uifigure('Name', 'Ambient Conditions', 'Position', [300 300 350 200]);
            gl = uigridlayout(dlg, 'ColumnWidth', {120, '1x'}, ...
                'RowHeight', {30, 30, '1x', 35}, 'Padding', [10 10 10 10]);

            uilabel(gl, 'Text', 'Ambient P (Pa):');
            pField = uieditfield(gl, 'numeric', 'Value', 101325);
            pField.Layout.Row = 1; pField.Layout.Column = 2;

            uilabel(gl, 'Text', 'Ambient T (K):');
            tField = uieditfield(gl, 'numeric', 'Value', 293.15);
            tField.Layout.Row = 2; tField.Layout.Column = 2;

            okBtn = uibutton(gl, 'Text', 'OK', 'ButtonPushedFcn', @(~,~) close(dlg));
            okBtn.Layout.Row = 4; okBtn.Layout.Column = [1 2];
        end

        function onInitialConditions(obj)
            dlg = uifigure('Name', 'Initial Conditions', 'Position', [300 300 350 200]);
            gl = uigridlayout(dlg, 'ColumnWidth', {120, '1x'}, ...
                'RowHeight', {30, 30, '1x', 35}, 'Padding', [10 10 10 10]);

            uilabel(gl, 'Text', 'Initial P (Pa):');
            pField = uieditfield(gl, 'numeric', 'Value', 101325);
            pField.Layout.Row = 1; pField.Layout.Column = 2;

            uilabel(gl, 'Text', 'Initial T (K):');
            tField = uieditfield(gl, 'numeric', 'Value', 293.15);
            tField.Layout.Row = 2; tField.Layout.Column = 2;

            okBtn = uibutton(gl, 'Text', 'OK', 'ButtonPushedFcn', @(~,~) close(dlg));
            okBtn.Layout.Row = 4; okBtn.Layout.Column = [1 2];
        end

        function onUnitsStencil(obj)
            dlg = uifigure('Name', 'Units Stencil', 'Position', [300 200 450 400]);
            gl = uigridlayout(dlg, 'ColumnWidth', {140, '1x'}, ...
                'RowHeight', repmat({30}, 1, 10), 'Padding', [10 10 10 10]);

            us = UnitSystem();
            quantities = fieldnames(us.units);
            for k = 1:min(numel(quantities), 10)
                q = quantities{k};
                uilabel(gl, 'Text', q);
                availUnits = us.getAvailableUnits(q);
                dd = uidropdown(gl, 'Items', availUnits, ...
                    'Value', us.getDisplayUnit(q));
                dd.Layout.Row = k; dd.Layout.Column = 2;
            end

            obj.updateStatusBar('Units stencil dialog');
        end

        function onOutputFormats(obj)
            uialert(obj.fig, 'Output format configuration will be available in a future release.', 'Output Formats');
        end

        function onComponentSummary(obj)
            net = obj.network;
            if isempty(net) || ~isvalid(net)
                return
            end

            lines = {'=== COMPONENT SUMMARY ==='};
            try
                nodeIDs = net.getNodeIDs();
                lines{end+1} = sprintf('Nodes: %d', numel(nodeIDs));
            catch
                nodeIDs = {};
            end
            try
                linkIDs = net.getLinkIDs();
                lines{end+1} = sprintf('Links: %d', numel(linkIDs));
            catch
                linkIDs = {};
            end

            nBoundary = 0;
            for k = 1:numel(nodeIDs)
                try
                    node = net.getNode(nodeIDs{k});
                    if node.isBoundary
                        nBoundary = nBoundary + 1;
                    end
                catch
                end
            end
            lines{end+1} = sprintf('Boundary nodes: %d', nBoundary);
            lines{end+1} = sprintf('Internal nodes: %d', numel(nodeIDs) - nBoundary);

            dlg = uifigure('Name', 'Component Summary', 'Position', [300 200 400 300]);
            ta = uitextarea(dlg, 'Position', [10 10 380 280], ...
                'Value', lines, 'Editable', 'off', 'FontName', 'Consolas');
        end

        function onNotes(obj)
            dlg = uifigure('Name', 'Model Notes', 'Position', [300 200 450 350]);
            gl = uigridlayout(dlg, 'ColumnWidth', {'1x'}, 'RowHeight', {'1x', 35}, ...
                'Padding', [10 10 10 10]);
            ta = uitextarea(gl, 'Value', {''}, 'FontSize', 11);
            ta.Layout.Row = 1;
            okBtn = uibutton(gl, 'Text', 'Close', 'ButtonPushedFcn', @(~,~) close(dlg));
            okBtn.Layout.Row = 2;
        end

        % --- Analyze callbacks ---
        function onPostPlots(obj)
            net = obj.network;
            if isempty(net) || ~isvalid(net)
                return
            end
            try
                linkIDs = net.getLinkIDs();
            catch
                linkIDs = {};
            end
            if isempty(linkIDs)
                uialert(obj.fig, 'No links in the network to plot.', 'No Data');
                return
            end
            % Create a bar chart of mass flow rates
            mdots = zeros(1, numel(linkIDs));
            names = cell(1, numel(linkIDs));
            for k = 1:numel(linkIDs)
                try
                    lnk = net.getLink(linkIDs{k});
                    mdots(k) = lnk.massFlowRate;
                    if ~isempty(lnk.name)
                        names{k} = lnk.name;
                    else
                        names{k} = sprintf('Link %d', k);
                    end
                catch
                    names{k} = sprintf('Link %d', k);
                end
            end
            plotFig = uifigure('Name', 'Mass Flow Rates', 'Position', [150 150 600 400]);
            ax = uiaxes(plotFig, 'Position', [50 50 500 300]);
            bar(ax, mdots);
            ax.XTickLabel = names;
            ax.XTickLabelRotation = 45;
            ylabel(ax, 'Mass Flow Rate (kg/s)');
            title(ax, 'Link Mass Flow Rates');
        end

        function onPostTables(obj)
            net = obj.network;
            if isempty(net) || ~isvalid(net)
                return
            end

            % Build table data from links
            try
                linkIDs = net.getLinkIDs();
            catch
                linkIDs = {};
            end
            tableData = cell(numel(linkIDs), 6);
            for k = 1:numel(linkIDs)
                try
                    lnk = net.getLink(linkIDs{k});
                    tableData{k,1} = lnk.name;
                    tableData{k,2} = lnk.massFlowRate;
                    tableData{k,3} = lnk.pressureDrop;
                    tableData{k,4} = lnk.velocity;
                    tableData{k,5} = lnk.reynoldsNumber;
                    tableData{k,6} = lnk.heatTransferRate;
                catch
                end
            end

            tableFig = uifigure('Name', 'Results Table', 'Position', [150 150 700 400]);
            uit = uitable(tableFig, 'Position', [10 10 680 380], ...
                'Data', tableData, ...
                'ColumnName', {'Name', 'mdot (kg/s)', 'dP (Pa)', 'V (m/s)', 'Re', 'Q (W)'});
        end

        function onAnimateFlow(obj)
            obj.updateStatusBar('Flow animation not yet implemented');
            uialert(obj.fig, 'Flow animation will be available in a future release.', 'Animate Flow');
        end

        % --- Tools callbacks ---
        function onDatabase(obj)
            obj.updateStatusBar('Database editor');
            uialert(obj.fig, 'Component database editor will be available in a future release.', 'Database');
        end

        function onGlobalEditing(obj)
            obj.updateStatusBar('Global editing');
            uialert(obj.fig, 'Global editing will be available in a future release.', 'Global Editing');
        end

        function onSettings(obj)
            dlg = uifigure('Name', 'Solver Settings', 'Position', [300 200 400 400]);
            gl = uigridlayout(dlg, 'ColumnWidth', {160, '1x'}, ...
                'RowHeight', {30, 30, 30, 30, 30, 30, 30, '1x', 35}, ...
                'Padding', [10 10 10 10]);

            settings = SolverSettings();

            uilabel(gl, 'Text', 'Max Iterations:');
            fMaxIter = uieditfield(gl, 'numeric', 'Value', settings.maxIterations);
            fMaxIter.Layout.Row = 1; fMaxIter.Layout.Column = 2;

            uilabel(gl, 'Text', 'Convergence Tol:');
            fTol = uieditfield(gl, 'numeric', 'Value', settings.convergenceTol);
            fTol.Layout.Row = 2; fTol.Layout.Column = 2;

            uilabel(gl, 'Text', 'Relaxation P:');
            fRelP = uieditfield(gl, 'numeric', 'Value', settings.relaxationP);
            fRelP.Layout.Row = 3; fRelP.Layout.Column = 2;

            uilabel(gl, 'Text', 'Relaxation mdot:');
            fRelM = uieditfield(gl, 'numeric', 'Value', settings.relaxationMdot);
            fRelM.Layout.Row = 4; fRelM.Layout.Column = 2;

            uilabel(gl, 'Text', 'Relaxation T:');
            fRelT = uieditfield(gl, 'numeric', 'Value', settings.relaxationT);
            fRelT.Layout.Row = 5; fRelT.Layout.Column = 2;

            uilabel(gl, 'Text', 'Time Step (s):');
            fDt = uieditfield(gl, 'numeric', 'Value', settings.timeStepSize);
            fDt.Layout.Row = 6; fDt.Layout.Column = 2;

            uilabel(gl, 'Text', 'Verbosity (0/1/2):');
            fVerb = uieditfield(gl, 'numeric', 'Value', settings.verbosity);
            fVerb.Layout.Row = 7; fVerb.Layout.Column = 2;

            okBtn = uibutton(gl, 'Text', 'OK', 'ButtonPushedFcn', @(~,~) close(dlg));
            okBtn.Layout.Row = 9; okBtn.Layout.Column = [1 2];
        end

        % --- Window callbacks ---
        function onCascade(obj)
            obj.updateStatusBar('Cascade windows');
        end

        function onTile(obj)
            obj.updateStatusBar('Tile windows');
        end

        function onArrangeIcons(obj)
            obj.updateStatusBar('Arrange icons');
        end

        function onCloseAllPlots(obj)
            % Close all figure windows that are not the main app
            figs = findall(0, 'Type', 'figure');
            for k = 1:numel(figs)
                if figs(k) ~= obj.fig && isvalid(figs(k))
                    if contains(figs(k).Name, 'Plot') || contains(figs(k).Name, 'Rate')
                        close(figs(k));
                    end
                end
            end
            obj.updateStatusBar('Closed all plot windows');
        end

        function onCloseAllTables(obj)
            figs = findall(0, 'Type', 'figure');
            for k = 1:numel(figs)
                if figs(k) ~= obj.fig && isvalid(figs(k))
                    if contains(figs(k).Name, 'Table') || contains(figs(k).Name, 'Summary')
                        close(figs(k));
                    end
                end
            end
            obj.updateStatusBar('Closed all table windows');
        end

        % --- Help callbacks ---
        function onHelpContents(obj)
            try
                web('https://github.com/flowBench/docs', '-browser');
            catch
                obj.updateStatusBar('Help: see documentation');
            end
        end

        function onAbout(obj)
            % Read version
            ver = '1.0.0';
            try
                vFile = fullfile(fileparts(fileparts(mfilename('fullpath'))), 'VERSION');
                if isfile(vFile)
                    fid = fopen(vFile, 'r');
                    ver = strtrim(fgetl(fid));
                    fclose(fid);
                end
            catch
            end

            uialert(obj.fig, ...
                sprintf(['flowBench v%s\n\n', ...
                         'Flow Network Analysis Tool\n', ...
                         'For thermal-fluid system modeling\n\n', ...
                         'Built with MATLAB App Framework'], ver), ...
                'About flowBench', 'Icon', 'info');
        end

        function onPrint(obj)
            try
                printpreview(obj.canvas.ax);
            catch
                try
                    % Fallback: export to temp file and print
                    tmpFile = [tempname '.pdf'];
                    exportgraphics(obj.canvas.ax, tmpFile);
                    open(tmpFile);
                catch me
                    uialert(obj.fig, me.message, 'Print Error');
                end
            end
        end

        % ---------------------------------------------------------
        %  Tool Selection
        % ---------------------------------------------------------
        function setCurrentTool(obj, toolName)
            % setCurrentTool  Switch the active interaction tool.

            oldTool = obj.currentTool;
            obj.currentTool = toolName;

            % Deactivate old tool
            if strcmp(oldTool, 'probe') && ~isempty(obj.resultsProbe) && isvalid(obj.resultsProbe)
                obj.resultsProbe.deactivate();
            end

            % Activate new tool
            if strcmp(toolName, 'probe') && ~isempty(obj.resultsProbe) && isvalid(obj.resultsProbe)
                obj.resultsProbe.activate();
            end

            % Update toolbar button highlights
            if isfield(obj.toolbarHandles, 'tbMultiTool') && isvalid(obj.toolbarHandles.tbMultiTool)
                if strcmp(toolName, 'multitool')
                    obj.toolbarHandles.tbMultiTool.BackgroundColor = [0.7 0.85 1.0];
                else
                    obj.toolbarHandles.tbMultiTool.BackgroundColor = [0.96 0.96 0.96];
                end
            end
            if isfield(obj.toolbarHandles, 'tbProbe') && isvalid(obj.toolbarHandles.tbProbe)
                if strcmp(toolName, 'probe')
                    obj.toolbarHandles.tbProbe.BackgroundColor = [0.7 0.85 1.0];
                else
                    obj.toolbarHandles.tbProbe.BackgroundColor = [0.96 0.96 0.96];
                end
            end

            obj.updateStatusBar(sprintf('Tool: %s', toolName));
        end

        % ---------------------------------------------------------
        %  Network Initialization
        % ---------------------------------------------------------
        function initializeNetwork(obj)
            % initializeNetwork  Create a new empty network data model.
            %   Uses FlowNetwork if available, otherwise a minimal
            %   struct-based surrogate that exposes the same interface
            %   expected by NetworkChecker and the GUI.

            try
                obj.network = FlowNetwork();
                obj.network.fluid = FluidDatabase.get('Air');
            catch
                % FlowNetwork class not yet available; use lightweight proxy
                obj.network = FlowBenchApp.createNetworkProxy();
            end
        end

        % ---------------------------------------------------------
        %  File I/O helpers
        % ---------------------------------------------------------
        function saveModelToFile(obj, filePath)
            try
                net = obj.network;
                % Serialize nodes
                nodeIDs = net.getNodeIDs();
                nodeStructs = cell(1, numel(nodeIDs));
                for k = 1:numel(nodeIDs)
                    nodeStructs{k} = net.getNode(nodeIDs{k}).toStruct();
                end
                % Serialize links
                linkIDs = net.getLinkIDs();
                linkStructs = cell(1, numel(linkIDs));
                for k = 1:numel(linkIDs)
                    linkStructs{k} = net.getLink(linkIDs{k}).toStruct();
                end
                modelData.nodes = nodeStructs;
                modelData.links = linkStructs;
                modelData.version = '1.0';
                save(filePath, 'modelData');

                obj.currentFilePath = filePath;
                obj.addToRecentFiles(filePath);
                obj.updateTitle();
                obj.updateStatusBar(sprintf('Saved: %s', filePath));
            catch me
                uialert(obj.fig, me.message, 'Save Error');
            end
        end

        function loadModelFromFile(obj, filePath)
            try
                data = load(filePath, 'modelData');
                modelData = data.modelData;

                obj.initializeNetwork();
                net = obj.network;

                % Restore nodes
                for k = 1:numel(modelData.nodes)
                    node = FlowNode.fromStruct(modelData.nodes{k});
                    net.addNode(node);
                end
                % Restore links
                for k = 1:numel(modelData.links)
                    lnk = FlowLink.fromStruct(modelData.links{k});
                    net.addLink(lnk);
                end

                obj.undoManager.network = net;
                obj.undoManager.clear();
                obj.canvas.network = net;
                obj.canvas.selectedIDs = string.empty;
                obj.canvas.fitToWindow();

                obj.currentFilePath = filePath;
                obj.addToRecentFiles(filePath);
                obj.updateTitle();
                obj.updateStatusBar(sprintf('Loaded: %s', filePath));
            catch me
                uialert(obj.fig, me.message, 'Load Error');
            end
        end

        function addToRecentFiles(obj, filePath)
            % Remove if already present
            obj.recentFiles(strcmp(obj.recentFiles, filePath)) = [];
            % Prepend
            obj.recentFiles = [{filePath}, obj.recentFiles];
            % Limit to 8
            if numel(obj.recentFiles) > 8
                obj.recentFiles = obj.recentFiles(1:8);
            end
            obj.saveRecentFiles();
            obj.rebuildRecentFilesMenu();
        end

        function saveRecentFiles(obj)
            try
                prefFile = fullfile(tempdir, 'flowBench_recent.mat');
                recentFiles = obj.recentFiles; %#ok<PROP,PROPLC>
                save(prefFile, 'recentFiles');
            catch
            end
        end

        function loadRecentFiles(obj)
            try
                prefFile = fullfile(tempdir, 'flowBench_recent.mat');
                if isfile(prefFile)
                    data = load(prefFile, 'recentFiles');
                    obj.recentFiles = data.recentFiles;
                    obj.rebuildRecentFilesMenu();
                end
            catch
            end
        end

        function rebuildRecentFilesMenu(obj)
            if ~isfield(obj.menuHandles, 'fileRecent')
                return
            end
            mRecent = obj.menuHandles.fileRecent;
            % Delete old children
            delete(mRecent.Children);
            % Add entries
            if isempty(obj.recentFiles)
                uimenu(mRecent, 'Text', '(none)', 'Enable', 'off');
            else
                for k = 1:numel(obj.recentFiles)
                    fp = obj.recentFiles{k};
                    [~, fn, ext] = fileparts(fp);
                    uimenu(mRecent, 'Text', [fn ext], ...
                        'MenuSelectedFcn', @(~,~) obj.loadModelFromFile(fp));
                end
            end
        end

        % ---------------------------------------------------------
        %  Resize handler
        % ---------------------------------------------------------
        function onResize(obj)
            % onResize  Handle figure resize events.
            % The grid layout auto-manages sizing, so we just update zoom display.

            if ~isempty(obj.canvas) && isvalid(obj.canvas)
                obj.statusZoomLabel.Text = sprintf('Zoom: %d%%', ...
                    round(obj.canvas.zoomLevel * 100));
            end
        end

        % ---------------------------------------------------------
        %  Close handler
        % ---------------------------------------------------------
        function onCloseRequest(obj)
            answer = uiconfirm(obj.fig, ...
                'Exit flowBench? Unsaved changes will be lost.', ...
                'Confirm Exit', ...
                'Options', {'Exit', 'Cancel'}, ...
                'DefaultOption', 2, 'CancelOption', 2);
            if strcmp(answer, 'Exit')
                delete(obj.fig);
            end
        end
    end

    % -----------------------------------------------------------------
    %  Static helpers
    % -----------------------------------------------------------------
    methods (Static, Access = private)
        function net = createNetworkProxy()
            % createNetworkProxy  Create a minimal network proxy object
            %   that stores nodes and links and exposes the interface
            %   expected by NetworkChecker and the GUI classes.

            net = NetworkProxy();
        end
    end
end
