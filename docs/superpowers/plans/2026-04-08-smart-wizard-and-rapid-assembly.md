# Smart Component Wizard & Rapid Assembly — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add a guided component wizard ("Tasha"), pipe schedule database, manufacturer catalog, LLM backend, template library, and quick pipe run tool to FlowBench.

**Architecture:** New data classes (`PipeScheduleDatabase`, `ComponentAdvisor`, `ManufacturerCatalog`, `LLMClient`) provide lookup services. A `ComponentWizard` dialog orchestrates them with a `TashaCharacter` visual guide. `TemplateManager` handles sub-network save/load. `QuickPipeRunTool` is a new canvas interaction tool. All integrate into the existing `FlowBenchApp` via menu items and callbacks.

**Tech Stack:** MATLAB (programmatic UIFigure, no App Designer), JSON data files, CSV catalogs, REST API calls via `webwrite` for LLM backends.

**Spec:** `docs/superpowers/specs/2026-04-08-smart-wizard-and-rapid-assembly-design.md`

---

## Phase 1: Core Wizard Infrastructure

### Task 1: Pipe Schedule Database — Data File

**Files:**
- Create: `data/pipe_schedules.csv`

This CSV contains ASME B36.10M and B36.19M pipe dimensions. Every subsequent task that auto-fills pipe dimensions depends on this data.

- [ ] **Step 1: Create the CSV with ASME B36.10M carbon steel data**

Create `data/pipe_schedules.csv` with these columns and data. The file covers NPS 1/8" through 12" (most common industrial sizes). Larger sizes (14"-36") follow in a later expansion.

```csv
standard,nominal_size,schedule,OD_mm,wall_mm,ID_mm,area_mm2
B36.10,0.125,10S,10.3,1.24,7.82,48.0
B36.10,0.125,40,10.3,1.73,6.84,36.7
B36.10,0.125,80,10.3,2.41,5.48,23.6
B36.10,0.25,10S,13.7,1.65,10.4,84.9
B36.10,0.25,40,13.7,2.24,9.22,66.8
B36.10,0.25,80,13.7,3.02,7.66,46.1
B36.10,0.375,10S,17.1,1.65,13.8,149.6
B36.10,0.375,40,17.1,2.31,12.48,122.3
B36.10,0.375,80,17.1,3.20,10.70,89.9
B36.10,0.5,10S,21.3,2.11,17.08,229.1
B36.10,0.5,40,21.3,2.77,15.76,195.1
B36.10,0.5,80,21.3,3.73,13.84,150.4
B36.10,0.5,160,21.3,4.78,11.74,108.2
B36.10,0.5,XXS,21.3,7.47,6.36,31.8
B36.10,0.75,10S,26.7,2.11,22.48,396.8
B36.10,0.75,40,26.7,2.87,20.96,345.0
B36.10,0.75,80,26.7,3.91,18.88,279.8
B36.10,0.75,160,26.7,5.56,15.58,190.5
B36.10,0.75,XXS,26.7,7.82,11.06,96.0
B36.10,1,10S,33.4,2.77,27.86,609.6
B36.10,1,40,33.4,3.38,26.64,557.2
B36.10,1,80,33.4,4.55,24.30,463.7
B36.10,1,160,33.4,6.35,20.70,336.5
B36.10,1,XXS,33.4,9.09,15.22,181.9
B36.10,1.25,10S,42.2,2.77,36.66,1055.5
B36.10,1.25,40,42.2,3.56,35.08,966.4
B36.10,1.25,80,42.2,4.85,32.50,829.5
B36.10,1.25,160,42.2,6.35,29.50,683.1
B36.10,1.25,XXS,42.2,9.70,22.80,408.2
B36.10,1.5,10S,48.3,2.77,42.76,1435.5
B36.10,1.5,40,48.3,3.68,40.94,1316.2
B36.10,1.5,80,48.3,5.08,38.14,1142.5
B36.10,1.5,160,48.3,7.14,34.02,908.8
B36.10,1.5,XXS,48.3,10.15,28.00,615.8
B36.10,2,10S,60.3,2.77,54.76,2353.5
B36.10,2,40,60.3,3.91,52.48,2162.1
B36.10,2,80,60.3,5.54,49.22,1903.1
B36.10,2,160,60.3,8.74,42.82,1440.0
B36.10,2,XXS,60.3,11.07,38.16,1143.7
B36.10,2.5,10S,73.0,3.05,66.90,3513.6
B36.10,2.5,40,73.0,5.16,62.68,3085.0
B36.10,2.5,80,73.0,7.01,58.98,2732.0
B36.10,2.5,160,73.0,9.53,53.94,2284.8
B36.10,2.5,XXS,73.0,14.02,44.96,1587.5
B36.10,3,10S,88.9,3.05,82.80,5385.0
B36.10,3,40,88.9,5.49,77.92,4768.0
B36.10,3,80,88.9,7.62,73.66,4261.0
B36.10,3,160,88.9,11.13,66.64,3487.0
B36.10,3,XXS,88.9,15.24,58.42,2680.0
B36.10,4,10S,114.3,3.05,108.20,9197.0
B36.10,4,40,114.3,6.02,102.26,8212.0
B36.10,4,80,114.3,8.56,97.18,7416.0
B36.10,4,160,114.3,13.49,87.32,5990.0
B36.10,4,XXS,114.3,17.12,80.06,5034.0
B36.10,6,10S,168.3,3.40,161.50,20487.0
B36.10,6,40,168.3,7.11,154.08,18634.0
B36.10,6,80,168.3,10.97,146.36,16830.0
B36.10,6,160,168.3,18.26,131.78,13632.0
B36.10,6,XXS,168.3,21.95,124.40,12152.0
B36.10,8,10S,219.1,3.76,211.58,35148.0
B36.10,8,40,219.1,8.18,202.74,32268.0
B36.10,8,80,219.1,12.70,193.70,29463.0
B36.10,8,160,219.1,23.01,173.08,23517.0
B36.10,8,XXS,219.1,22.23,174.64,23946.0
B36.10,10,10S,273.1,4.19,264.72,55032.0
B36.10,10,40,273.1,9.27,254.56,50873.0
B36.10,10,80,273.1,15.09,242.92,46338.0
B36.10,10,160,273.1,28.58,215.94,36620.0
B36.10,12,10S,323.9,4.57,314.76,77818.0
B36.10,12,40,323.9,10.31,303.28,72195.0
B36.10,12,80,323.9,17.48,288.94,65580.0
B36.10,12,160,323.9,33.32,257.26,51946.0
```

- [ ] **Step 2: Verify the CSV is readable in MATLAB**

Run from the FlowBench root directory:
```matlab
T = readtable('data/pipe_schedules.csv');
disp(T(1:5, :));
assert(height(T) > 70, 'Expected at least 70 rows');
assert(all(ismember({'standard','nominal_size','schedule','OD_mm','wall_mm','ID_mm','area_mm2'}, T.Properties.VariableNames)));
```
Expected: Table displays correctly, assertions pass.

- [ ] **Step 3: Commit**

```bash
git add data/pipe_schedules.csv
git commit -m "feat: add ASME B36.10M pipe schedule data (NPS 1/8 through 12)"
```

---

### Task 2: PipeScheduleDatabase Class

**Files:**
- Create: `core/PipeScheduleDatabase.m`
- Create: `validation/test_pipe_schedule_database.m`

- [ ] **Step 1: Write the test**

Create `validation/test_pipe_schedule_database.m`:

```matlab
function results = test_pipe_schedule_database()
    % test_pipe_schedule_database  Validate PipeScheduleDatabase lookups.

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
    % 2" Sch 40: OD = 60.3 mm, wall = 3.91 mm, ID = 52.48 mm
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
```

- [ ] **Step 2: Run test to verify it fails**

```matlab
cd('/mnt/c/Users/giuzs/flowbench'); setupPaths;
r = test_pipe_schedule_database();
disp(r);
```
Expected: FAIL — `Undefined function 'PipeScheduleDatabase.list'`

- [ ] **Step 3: Implement PipeScheduleDatabase**

Create `core/PipeScheduleDatabase.m`:

```matlab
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
            % LIST  Return all available nominal pipe sizes (inches).
            T = PipeScheduleDatabase.loadTable();
            sizes = unique(T.nominal_size);
        end

        function schedules = getSchedules(nominalSize)
            % GETSCHEDULES  Return available schedules for a nominal size.
            %
            %   schedules = PipeScheduleDatabase.getSchedules(2)
            T = PipeScheduleDatabase.loadTable();
            mask = T.nominal_size == nominalSize;
            if ~any(mask)
                schedules = {};
                return
            end
            schedules = unique(T.schedule(mask));
        end

        function dims = getDimensions(nominalSize, schedule)
            % GETDIMENSIONS  Return pipe dimensions for a given size and schedule.
            %
            %   dims = PipeScheduleDatabase.getDimensions(2, '40')
            %
            %   Returns struct with fields: OD_mm, wall_mm, ID_mm, area_mm2
            %   Returns [] if combination not found.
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
            %
            %   dims = PipeScheduleDatabase.get('2 inch', 'Sch 40')
            %   dims = PipeScheduleDatabase.get('2"', '40')

            % Parse nominal size: extract number from string
            numStr = regexp(nominalSizeStr, '[\d\.\/]+', 'match', 'once');
            if contains(numStr, '/')
                parts = strsplit(numStr, '/');
                nominalSize = str2double(parts{1}) / str2double(parts{2});
            else
                nominalSize = str2double(numStr);
            end

            % Parse schedule: strip "Sch " prefix if present
            schedule = regexprep(scheduleStr, '^[Ss]ch\.?\s*', '');
            schedule = strtrim(schedule);

            dims = PipeScheduleDatabase.getDimensions(nominalSize, schedule);
        end

        function roughness = getRoughness(material)
            % GETROUGHNESS  Return default surface roughness in meters.
            %
            %   roughness = PipeScheduleDatabase.getRoughness('carbon steel')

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
                    roughness = 0.046e-3;  % default to carbon steel
            end
        end

        function materials = listMaterials()
            % LISTMATERIALS  Return available material names.
            materials = {'Carbon Steel', 'Stainless Steel', 'Copper', 'PVC', 'Cast Iron'};
        end
    end

    methods (Static, Access = private)
        function T = loadTable()
            % LOADTABLE  Load and cache the pipe schedule CSV.
            persistent cachedTable
            if isempty(cachedTable)
                csvPath = fullfile(fileparts(fileparts(mfilename('fullpath'))), ...
                    'data', 'pipe_schedules.csv');
                cachedTable = readtable(csvPath, 'TextType', 'string');
                % Ensure schedule is a cell array of char for strcmp
                if isstring(cachedTable.schedule)
                    cachedTable.schedule = cellstr(cachedTable.schedule);
                end
            end
            T = cachedTable;
        end
    end
end
```

- [ ] **Step 4: Run test to verify it passes**

```matlab
cd('/mnt/c/Users/giuzs/flowbench'); setupPaths;
r = test_pipe_schedule_database();
disp(r);
assert(r.passed, r.details);
```
Expected: PASS — `All PipeScheduleDatabase tests passed.`

- [ ] **Step 5: Commit**

```bash
git add core/PipeScheduleDatabase.m validation/test_pipe_schedule_database.m
git commit -m "feat: add PipeScheduleDatabase class with ASME lookups and tests"
```

---

### Task 3: Component Advisor — Data File

**Files:**
- Create: `data/component_advisor.json`

- [ ] **Step 1: Create the advisor JSON with initial entries (~50 entries covering the most common industrial components)**

Create `data/component_advisor.json`. The file contains an array of advisor entry objects. Each entry maps plain-English keywords to a FlowBench component type with parameter presets. Start with 50 entries covering the most commonly placed components (bends, valves, tees, pumps, pipes, heat exchangers). The remaining ~100 entries are added in a later task.

```json
[
  {
    "keywords": ["90 degree elbow", "90 elbow", "90° elbow", "long radius elbow", "LR elbow", "90 bend"],
    "component": "Bend",
    "presets": {"angle": 90, "bendType": "smooth", "rOverD": 1.5},
    "description": "Standard long-radius 90° pipe bend (r/D = 1.5)",
    "notes": "For short-radius use r/D = 1.0. For mitre bends, select 'mitre' type.",
    "category": "Pipe fittings"
  },
  {
    "keywords": ["45 degree elbow", "45 elbow", "45° elbow", "45 bend"],
    "component": "Bend",
    "presets": {"angle": 45, "bendType": "smooth", "rOverD": 1.5},
    "description": "Standard 45° pipe bend (r/D = 1.5)",
    "notes": "",
    "category": "Pipe fittings"
  },
  {
    "keywords": ["short radius elbow", "SR elbow", "short radius 90", "SR 90"],
    "component": "Bend",
    "presets": {"angle": 90, "bendType": "smooth", "rOverD": 1.0},
    "description": "Short-radius 90° elbow (r/D = 1.0)",
    "notes": "Higher pressure drop than long-radius.",
    "category": "Pipe fittings"
  },
  {
    "keywords": ["mitre bend", "mitre elbow", "miter bend", "welded mitre"],
    "component": "Bend",
    "presets": {"angle": 90, "bendType": "mitre"},
    "description": "90° mitre bend (welded segments)",
    "notes": "Higher loss than smooth bends. Common in large-diameter piping.",
    "category": "Pipe fittings"
  },
  {
    "keywords": ["gate valve", "gate"],
    "component": "Valve",
    "presets": {"valveType": "gate"},
    "description": "Gate valve — full-bore, low-loss when fully open",
    "notes": "Not suitable for throttling. Use globe valve for flow control.",
    "category": "Valves"
  },
  {
    "keywords": ["globe valve", "globe", "throttling valve", "control valve"],
    "component": "Valve",
    "presets": {"valveType": "globe"},
    "description": "Globe valve — good for throttling and flow control",
    "notes": "Higher pressure drop than gate valve when fully open.",
    "category": "Valves"
  },
  {
    "keywords": ["ball valve", "ball"],
    "component": "Valve",
    "presets": {"valveType": "ball"},
    "description": "Ball valve — quarter-turn, low torque, tight shutoff",
    "notes": "Full-bore versions have very low pressure drop.",
    "category": "Valves"
  },
  {
    "keywords": ["butterfly valve", "butterfly"],
    "component": "Valve",
    "presets": {"valveType": "butterfly"},
    "description": "Butterfly valve — compact, lightweight, moderate throttling",
    "notes": "Common in large-diameter piping and HVAC.",
    "category": "Valves"
  },
  {
    "keywords": ["check valve", "non-return valve", "NRV", "swing check", "lift check"],
    "component": "Valve",
    "presets": {"valveType": "check"},
    "description": "Check valve — prevents reverse flow",
    "notes": "Swing type for horizontal lines, lift type for vertical.",
    "category": "Valves"
  },
  {
    "keywords": ["needle valve", "needle", "fine control valve"],
    "component": "Valve",
    "presets": {"valveType": "needle"},
    "description": "Needle valve — precise flow control, small flows",
    "notes": "Typically used for instrument lines and sampling.",
    "category": "Valves"
  },
  {
    "keywords": ["relief valve", "safety valve", "PRV", "pressure relief", "PSV"],
    "component": "Valve",
    "presets": {"valveType": "relief"},
    "description": "Pressure relief valve — opens at set pressure",
    "notes": "Set pressure must be configured. Spring-loaded by default.",
    "category": "Valves"
  },
  {
    "keywords": ["orifice plate", "orifice", "restriction orifice", "RO"],
    "component": "Orifice",
    "presets": {"type": "concentric"},
    "description": "Concentric orifice plate — flow measurement or restriction",
    "notes": "Set beta ratio (d/D) for correct discharge coefficient.",
    "category": "Flow measurement"
  },
  {
    "keywords": ["venturi", "venturi meter", "venturi tube"],
    "component": "Orifice",
    "presets": {"type": "venturi", "dischargeCoeff": 0.98},
    "description": "Venturi meter — low-loss flow measurement",
    "notes": "Higher cost than orifice, but much lower permanent pressure loss.",
    "category": "Flow measurement"
  },
  {
    "keywords": ["reducer", "concentric reducer", "pipe reducer", "contraction"],
    "component": "AreaChange",
    "presets": {"type": "gradual", "halfAngle": 7},
    "description": "Concentric reducer — gradual area decrease",
    "notes": "Half-angle of 7° is typical. Abrupt contraction has higher loss.",
    "category": "Pipe fittings"
  },
  {
    "keywords": ["expander", "expansion", "pipe expander", "diffuser", "enlargement"],
    "component": "AreaChange",
    "presets": {"type": "gradual", "halfAngle": 7},
    "description": "Gradual expansion / diffuser",
    "notes": "Abrupt expansion has significantly higher loss than gradual.",
    "category": "Pipe fittings"
  },
  {
    "keywords": ["abrupt contraction", "sudden contraction", "sharp contraction"],
    "component": "AreaChange",
    "presets": {"type": "abrupt"},
    "description": "Abrupt (sharp-edged) contraction",
    "notes": "Use gradual reducer if space permits for lower loss.",
    "category": "Pipe fittings"
  },
  {
    "keywords": ["abrupt expansion", "sudden expansion", "sharp expansion"],
    "component": "AreaChange",
    "presets": {"type": "abrupt"},
    "description": "Abrupt (sudden) expansion — Borda-Carnot loss",
    "notes": "Loss proportional to (1 - A1/A2)^2.",
    "category": "Pipe fittings"
  },
  {
    "keywords": ["tee", "tee junction", "branch tee", "pipe tee"],
    "component": "Tee",
    "presets": {"flowConfig": "diverging"},
    "description": "Pipe tee — 90° branch junction",
    "notes": "Set flow config: 'diverging' (split) or 'converging' (merge).",
    "category": "Pipe fittings"
  },
  {
    "keywords": ["cross", "cross junction", "4-way", "four way"],
    "component": "Cross",
    "presets": {},
    "description": "4-port cross junction",
    "notes": "Less common than tees. Used in header systems.",
    "category": "Pipe fittings"
  },
  {
    "keywords": ["wye", "Y junction", "Y fitting", "lateral", "45 degree branch"],
    "component": "WyeSymmetric",
    "presets": {},
    "description": "Symmetric Y-junction (equal branch angles)",
    "notes": "Lower loss than a 90° tee for branch flow.",
    "category": "Pipe fittings"
  },
  {
    "keywords": ["centrifugal pump", "pump", "process pump"],
    "component": "Pump",
    "presets": {"pumpType": "centrifugal"},
    "description": "Centrifugal pump — most common process pump",
    "notes": "Import pump curve from manufacturer catalog for accurate modeling.",
    "category": "Rotating equipment"
  },
  {
    "keywords": ["positive displacement pump", "PD pump", "gear pump", "screw pump", "reciprocating pump"],
    "component": "Pump",
    "presets": {"pumpType": "PD"},
    "description": "Positive displacement pump — constant flow, variable head",
    "notes": "Flow nearly independent of system pressure.",
    "category": "Rotating equipment"
  },
  {
    "keywords": ["axial fan", "fan", "tube axial", "vane axial"],
    "component": "Fan",
    "presets": {"fanType": "axial"},
    "description": "Axial fan — air/gas mover",
    "notes": "Import fan curve for accurate operating point prediction.",
    "category": "Rotating equipment"
  },
  {
    "keywords": ["centrifugal fan", "blower", "radial fan", "centrifugal blower"],
    "component": "Fan",
    "presets": {"fanType": "centrifugal"},
    "description": "Centrifugal fan/blower — higher pressure than axial",
    "notes": "Used when system resistance is high.",
    "category": "Rotating equipment"
  },
  {
    "keywords": ["vacuum pump", "suction pump", "vacuum source"],
    "component": "VacuumPump",
    "presets": {},
    "description": "Vacuum pump — creates sub-atmospheric suction",
    "notes": "Set capacity curve for accurate modeling.",
    "category": "Rotating equipment"
  },
  {
    "keywords": ["shell and tube", "shell and tube heat exchanger", "STHE", "tube bundle"],
    "component": "HeatExchanger",
    "presets": {"hxType": "shellAndTube"},
    "description": "Shell-and-tube heat exchanger",
    "notes": "Most common industrial HX. Set UA or effectiveness.",
    "category": "Heat transfer"
  },
  {
    "keywords": ["plate heat exchanger", "plate HX", "PHE", "gasketed plate"],
    "component": "HeatExchanger",
    "presets": {"hxType": "plate"},
    "description": "Plate heat exchanger — compact, high effectiveness",
    "notes": "Higher pressure drop than shell-and-tube at same duty.",
    "category": "Heat transfer"
  },
  {
    "keywords": ["finned tube", "finned coil", "air cooler", "cooling coil"],
    "component": "HeatExchanger",
    "presets": {"hxType": "crossflow"},
    "description": "Finned-tube / air-cooled heat exchanger",
    "notes": "Cross-flow configuration typical for air-side.",
    "category": "Heat transfer"
  },
  {
    "keywords": ["heat sink", "finned heat sink", "extruded heat sink"],
    "component": "HeatSink",
    "presets": {},
    "description": "Finned heat sink for electronics cooling",
    "notes": "Set fin geometry and base dimensions.",
    "category": "Heat transfer"
  },
  {
    "keywords": ["cold plate", "liquid cold plate", "microchannel cold plate"],
    "component": "ColdPlate",
    "presets": {},
    "description": "Liquid cold plate for electronics cooling",
    "notes": "Set channel geometry for accurate pressure drop.",
    "category": "Heat transfer"
  },
  {
    "keywords": ["Y strainer", "strainer", "Y-strainer", "pipeline strainer"],
    "component": "Screen",
    "presets": {"screenType": "woven"},
    "description": "Y-strainer / pipeline strainer",
    "notes": "Set mesh size for pressure drop calculation.",
    "category": "Filters/strainers"
  },
  {
    "keywords": ["filter", "inline filter", "cartridge filter", "basket filter"],
    "component": "Filter",
    "presets": {},
    "description": "Inline filter (cartridge or basket type)",
    "notes": "Set clean and dirty pressure drop values.",
    "category": "Filters/strainers"
  },
  {
    "keywords": ["inlet", "pipe inlet", "pipe entrance", "tank outlet nozzle"],
    "component": "Inlet",
    "presets": {"inletType": "straight"},
    "description": "Pipe entrance from tank/plenum — straight entry",
    "notes": "Bellmouth inlet has much lower loss.",
    "category": "Pipe fittings"
  },
  {
    "keywords": ["bellmouth", "bellmouth inlet", "radiused inlet", "bell mouth"],
    "component": "Inlet",
    "presets": {"inletType": "bellmouth"},
    "description": "Bellmouth (radiused) pipe entrance — low loss",
    "notes": "Set bellmouth radius for exact K-factor.",
    "category": "Pipe fittings"
  },
  {
    "keywords": ["exhaust", "pipe exit", "pipe exhaust", "discharge", "outlet"],
    "component": "Exhaust",
    "presets": {},
    "description": "Pipe exit / exhaust to atmosphere or tank",
    "notes": "Exit loss K ≈ 1.0 for abrupt discharge.",
    "category": "Pipe fittings"
  },
  {
    "keywords": ["nozzle", "converging nozzle", "flow nozzle"],
    "component": "Nozzle",
    "presets": {},
    "description": "Converging nozzle — accelerates flow, may choke",
    "notes": "FlowBench detects choking automatically.",
    "category": "Pipe fittings"
  },
  {
    "keywords": ["pressure boundary", "reservoir", "tank", "fixed pressure", "atmosphere", "ambient"],
    "component": "BoundaryNode",
    "presets": {},
    "description": "Fixed-pressure boundary (tank, reservoir, atmosphere)",
    "notes": "Set boundary pressure and temperature. Default is 1 atm, 20°C.",
    "category": "Boundaries"
  },
  {
    "keywords": ["generic resistance", "K factor", "loss coefficient", "minor loss"],
    "component": "GenericResistance",
    "presets": {},
    "description": "Generic resistance element with user-specified K-factor",
    "notes": "Use when no specific component type matches your geometry.",
    "category": "Pipe fittings"
  },
  {
    "keywords": ["coil", "helical coil", "spiral pipe", "pipe coil"],
    "component": "Coil",
    "presets": {},
    "description": "Helical coil — added friction from curvature",
    "notes": "Set coil diameter and number of turns.",
    "category": "Pipe fittings"
  },
  {
    "keywords": ["quick disconnect", "quick connect", "QD", "QC", "coupling"],
    "component": "QuickDisconnect",
    "presets": {},
    "description": "Quick-disconnect coupling",
    "notes": "Adds resistance even when connected.",
    "category": "Pipe fittings"
  },
  {
    "keywords": ["straight pipe", "pipe run", "pipe segment", "pipe length"],
    "component": "GenericResistance",
    "presets": {"K": 0},
    "description": "Straight pipe segment (friction only, no minor losses)",
    "notes": "Set pipe length, diameter, and roughness. Use Quick Pipe Run tool for fastest placement.",
    "category": "Pipe fittings"
  }
]
```

- [ ] **Step 2: Verify JSON parses correctly**

```matlab
fid = fopen('data/component_advisor.json', 'r');
raw = fread(fid, '*char')';
fclose(fid);
data = jsondecode(raw);
fprintf('Loaded %d advisor entries\n', numel(data));
assert(numel(data) >= 40, 'Expected at least 40 entries');
assert(isfield(data(1), 'keywords'), 'Missing keywords field');
assert(isfield(data(1), 'component'), 'Missing component field');
```
Expected: `Loaded 41 advisor entries` (or similar), assertions pass.

- [ ] **Step 3: Commit**

```bash
git add data/component_advisor.json
git commit -m "feat: add component advisor data (41 initial entries)"
```

---

### Task 4: ComponentAdvisor Class — TF-IDF Search

**Files:**
- Create: `gui/ComponentAdvisor.m`
- Create: `validation/test_component_advisor.m`

- [ ] **Step 1: Write the test**

Create `validation/test_component_advisor.m`:

```matlab
function results = test_component_advisor()
    % test_component_advisor  Validate ComponentAdvisor search.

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
```

- [ ] **Step 2: Run test to verify it fails**

```matlab
cd('/mnt/c/Users/giuzs/flowbench'); setupPaths;
r = test_component_advisor();
disp(r);
```
Expected: FAIL — `Undefined function or variable 'ComponentAdvisor'`

- [ ] **Step 3: Implement ComponentAdvisor**

Create `gui/ComponentAdvisor.m`:

```matlab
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
        tfidfMatrix     % sparse matrix: terms x documents
        vocabulary      % cell array of unique terms
    end

    methods
        function obj = ComponentAdvisor()
            obj.loadData();
            obj.buildIndex();
        end

        function hits = search(obj, query, maxResults)
            % SEARCH  Find advisor entries matching a query string.
            %
            %   hits = advisor.search('gate valve')
            %   hits = advisor.search('90 elbow', 3)

            if nargin < 3
                maxResults = 5;
            end

            % Tokenize query
            queryTerms = obj.tokenize(query);
            if isempty(queryTerms)
                hits = [];
                return
            end

            % Build query TF vector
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

            % Cosine similarity against each document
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

            % Sort and return top results
            [sortedScores, sortIdx] = sort(scores, 'descend');
            nHits = min(maxResults, sum(sortedScores > 0.01));
            if nHits == 0
                hits = [];
                return
            end

            hits = obj.entries(sortIdx(1:nHits));
        end

        function cats = getCategories(obj)
            % GETCATEGORIES  Return unique category names.
            allCats = {obj.entries.category};
            cats = unique(allCats(~cellfun('isempty', allCats)));
        end

        function entries = getByCategory(obj, categoryName)
            % GETBYCATEGORY  Return all entries in a category.
            mask = strcmp({obj.entries.category}, categoryName);
            entries = obj.entries(mask);
        end

        function allEntries = getAllEntries(obj)
            % GETALLENTRIES  Return the full entry array.
            allEntries = obj.entries;
        end

        function addEntry(obj, entry)
            % ADDENTRY  Add a new advisor entry and rebuild the index.
            obj.entries(end+1) = entry;
            obj.corpus{end+1} = strjoin(entry.keywords, ' ');
            obj.buildIndex();
        end

        function saveToFile(obj)
            % SAVETOFILE  Write current entries back to JSON.
            jsonPath = fullfile(fileparts(fileparts(mfilename('fullpath'))), ...
                'data', 'component_advisor.json');
            jsonStr = jsonencode(obj.entries);
            fid = fopen(jsonPath, 'w');
            fwrite(fid, jsonStr);
            fclose(fid);
        end

        function reload(obj)
            % RELOAD  Reload entries from disk and rebuild index.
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
            decoded = jsondecode(raw);

            % Normalize to struct array with consistent fields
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

            % Build corpus (one string per entry from all keywords)
            obj.corpus = cell(nEntries, 1);
            for k = 1:nEntries
                obj.corpus{k} = lower(strjoin(obj.entries(k).keywords, ' '));
            end
        end

        function buildIndex(obj)
            % Build TF-IDF matrix from corpus
            nDocs = numel(obj.corpus);

            % Tokenize all documents
            docTerms = cell(nDocs, 1);
            allTerms = {};
            for d = 1:nDocs
                docTerms{d} = obj.tokenize(obj.corpus{d});
                allTerms = [allTerms, docTerms{d}]; %#ok<AGROW>
            end

            obj.vocabulary = unique(allTerms);
            nTerms = numel(obj.vocabulary);

            % Term-frequency matrix
            tf = zeros(nTerms, nDocs);
            for d = 1:nDocs
                for t = 1:numel(docTerms{d})
                    idx = find(strcmp(obj.vocabulary, docTerms{d}{t}), 1);
                    if ~isempty(idx)
                        tf(idx, d) = tf(idx, d) + 1;
                    end
                end
                % Normalize TF by document length
                docLen = numel(docTerms{d});
                if docLen > 0
                    tf(:, d) = tf(:, d) / docLen;
                end
            end

            % IDF: log(N / df) where df = number of docs containing term
            df = sum(tf > 0, 2);
            idf = log(nDocs ./ max(df, 1));

            % TF-IDF
            obj.tfidfMatrix = tf .* idf;
        end

        function terms = tokenize(~, text)
            % TOKENIZE  Split text into lowercase alpha-numeric tokens.
            text = lower(strtrim(text));
            text = regexprep(text, '[^a-z0-9\s]', ' ');
            terms = strsplit(strtrim(text));
            terms = terms(~cellfun('isempty', terms));
        end
    end
end
```

- [ ] **Step 4: Run test to verify it passes**

```matlab
cd('/mnt/c/Users/giuzs/flowbench'); setupPaths;
r = test_component_advisor();
disp(r);
assert(r.passed, r.details);
```
Expected: PASS — `All ComponentAdvisor tests passed.`

- [ ] **Step 5: Commit**

```bash
git add gui/ComponentAdvisor.m validation/test_component_advisor.m
git commit -m "feat: add ComponentAdvisor with TF-IDF fuzzy search and tests"
```

---

### Task 5: ComponentWizard Dialog — Steps 1, 2, and 4

**Files:**
- Create: `gui/ComponentWizard.m`

This is the main wizard dialog with Step 1 (Component Advisor search/browse), Step 2 (Pipe Schedule selector), and Step 4 (Review & Confirm). Step 3 (Manufacturer Catalog) is added in Phase 3. Tasha visuals are added in Phase 2. For now the wizard is functional but text-only.

- [ ] **Step 1: Create the ComponentWizard class**

Create `gui/ComponentWizard.m`:

```matlab
classdef ComponentWizard < handle
    % ComponentWizard  Guided component setup dialog.
    %
    %   wizard = ComponentWizard(component, link, network);
    %   uiwait(wizard.fig);
    %   if wizard.confirmed
    %       % component and link have been updated
    %   end

    properties
        fig                     % uifigure handle
        confirmed (1,1) logical = false
        component               % ComponentBase handle (or [])
        link                    % FlowLink handle
        network                 % FlowNetwork handle
    end

    properties (Access = private)
        advisor                 % ComponentAdvisor instance
        tabGroup                % uitabgroup for wizard steps

        % Step 1 widgets
        searchField
        searchResultsList
        browseTree

        % Step 2 widgets
        nominalSizeDropdown
        scheduleDropdown
        materialDropdown
        pipePreviewLabel

        % Step 4 widgets
        reviewTable

        % Tasha placeholder (Phase 2 adds real visuals)
        tashaPanel
        tashaLabel
    end

    methods
        function obj = ComponentWizard(component, link, network)
            obj.component = component;
            obj.link      = link;
            obj.network   = network;
            obj.advisor   = ComponentAdvisor();

            obj.buildUI();
            obj.populateReview();
        end
    end

    methods (Access = private)
        function buildUI(obj)
            compName = '';
            if ~isempty(obj.component)
                compName = obj.component.type;
            end

            obj.fig = uifigure('Name', sprintf('Component Wizard: %s', compName), ...
                'Position', [150 100 620 550], ...
                'WindowStyle', 'modal', ...
                'CloseRequestFcn', @(~,~) obj.onCancel());

            mainGrid = uigridlayout(obj.fig, ...
                'RowHeight', {'1x', 60, 35}, ...
                'ColumnWidth', {'1x'}, ...
                'Padding', [10 10 10 10], ...
                'RowSpacing', 5);

            % --- Tab group for wizard steps ---
            obj.tabGroup = uitabgroup(mainGrid);
            obj.tabGroup.Layout.Row = 1;

            obj.buildStep1();
            obj.buildStep2();
            obj.buildStep4();

            % --- Tasha area (placeholder for Phase 2) ---
            obj.tashaPanel = uipanel(mainGrid, 'BorderType', 'none');
            obj.tashaPanel.Layout.Row = 2;
            tashaGrid = uigridlayout(obj.tashaPanel, ...
                'RowHeight', {'1x'}, ...
                'ColumnWidth', {50, '1x'}, ...
                'Padding', [5 5 5 5]);
            uilabel(tashaGrid, 'Text', char(9733), 'FontSize', 24, ...
                'HorizontalAlignment', 'center');  % Star placeholder for Tasha sprite
            obj.tashaLabel = uilabel(tashaGrid, ...
                'Text', 'Tasha: "Welcome! Let me help you set up this component."', ...
                'FontAngle', 'italic', 'WordWrap', 'on');

            % --- Buttons ---
            btnGrid = uigridlayout(mainGrid, ...
                'RowHeight', {30}, ...
                'ColumnWidth', {'1x', 80, 80, 80}, ...
                'Padding', [0 0 0 0]);
            btnGrid.Layout.Row = 3;

            uilabel(btnGrid);  % spacer

            uibutton(btnGrid, 'Text', 'OK', ...
                'ButtonPushedFcn', @(~,~) obj.onOK());
            uibutton(btnGrid, 'Text', 'Skip', ...
                'ButtonPushedFcn', @(~,~) obj.onCancel());
            uibutton(btnGrid, 'Text', 'Cancel', ...
                'ButtonPushedFcn', @(~,~) obj.onCancel());
        end

        % =============================================================
        %  Step 1: Component Advisor
        % =============================================================
        function buildStep1(obj)
            tab = uitab(obj.tabGroup, 'Title', '1. What is this?');

            gl = uigridlayout(tab, ...
                'RowHeight', {30, '1x'}, ...
                'ColumnWidth', {'1x', '1x'}, ...
                'Padding', [10 10 10 10], ...
                'RowSpacing', 8);

            % Search bar
            obj.searchField = uieditfield(gl, 'text', ...
                'Placeholder', 'Search: e.g. "gate valve", "90 elbow", "centrifugal pump"...', ...
                'ValueChangedFcn', @(~,~) obj.onSearchChanged());
            obj.searchField.Layout.Row = 1;
            obj.searchField.Layout.Column = [1 2];

            % Search results list
            obj.searchResultsList = uilistbox(gl, ...
                'Items', {}, ...
                'ValueChangedFcn', @(~,~) obj.onAdvisorSelected());
            obj.searchResultsList.Layout.Row = 2;
            obj.searchResultsList.Layout.Column = 1;

            % Category browse tree (simple listbox grouped by category)
            cats = obj.advisor.getCategories();
            browseItems = {};
            browseData  = {};
            for c = 1:numel(cats)
                browseItems{end+1} = sprintf('--- %s ---', cats{c}); %#ok<AGROW>
                browseData{end+1}  = ''; %#ok<AGROW>
                entries = obj.advisor.getByCategory(cats{c});
                for e = 1:numel(entries)
                    browseItems{end+1} = sprintf('  %s', entries(e).description); %#ok<AGROW>
                    browseData{end+1}  = jsonencode(entries(e)); %#ok<AGROW>
                end
            end
            obj.browseTree = uilistbox(gl, ...
                'Items', browseItems, ...
                'ItemsData', browseData, ...
                'ValueChangedFcn', @(~,~) obj.onBrowseSelected());
            obj.browseTree.Layout.Row = 2;
            obj.browseTree.Layout.Column = 2;
        end

        % =============================================================
        %  Step 2: Pipe Schedule
        % =============================================================
        function buildStep2(obj)
            tab = uitab(obj.tabGroup, 'Title', '2. What size?');

            gl = uigridlayout(tab, ...
                'RowHeight', {30, 30, 30, 30, '1x'}, ...
                'ColumnWidth', {120, '1x'}, ...
                'Padding', [10 10 10 10], ...
                'RowSpacing', 8);

            % Nominal size
            uilabel(gl, 'Text', 'Nominal Size:');
            sizes = PipeScheduleDatabase.list();
            sizeStrs = arrayfun(@(s) sprintf('%.3g"', s), sizes, 'UniformOutput', false);
            obj.nominalSizeDropdown = uidropdown(gl, ...
                'Items', sizeStrs, ...
                'ItemsData', sizes, ...
                'ValueChangedFcn', @(~,~) obj.onNominalSizeChanged());
            % Default to 2" if available
            if any(sizes == 2)
                obj.nominalSizeDropdown.Value = 2;
            end

            % Schedule
            uilabel(gl, 'Text', 'Schedule:');
            obj.scheduleDropdown = uidropdown(gl, ...
                'Items', {}, ...
                'ValueChangedFcn', @(~,~) obj.onScheduleChanged());

            % Material
            uilabel(gl, 'Text', 'Material:');
            materials = PipeScheduleDatabase.listMaterials();
            obj.materialDropdown = uidropdown(gl, ...
                'Items', materials, ...
                'Value', materials{1});

            % Preview
            uilabel(gl, 'Text', 'Dimensions:');
            obj.pipePreviewLabel = uilabel(gl, ...
                'Text', 'Select size and schedule above', ...
                'FontWeight', 'bold');

            % Trigger initial population
            obj.onNominalSizeChanged();
        end

        % =============================================================
        %  Step 4: Review & Confirm
        % =============================================================
        function buildStep4(obj)
            tab = uitab(obj.tabGroup, 'Title', '4. Review');

            gl = uigridlayout(tab, ...
                'RowHeight', {'1x'}, ...
                'ColumnWidth', {'1x'}, ...
                'Padding', [10 10 10 10]);

            obj.reviewTable = uitable(gl, ...
                'ColumnName', {'Property', 'Value'}, ...
                'ColumnEditable', [false, true], ...
                'ColumnWidth', {180, 300});
        end

        % =============================================================
        %  Callbacks
        % =============================================================
        function onSearchChanged(obj)
            query = obj.searchField.Value;
            if strlength(query) < 2
                obj.searchResultsList.Items = {};
                return
            end
            hits = obj.advisor.search(query);
            if isempty(hits)
                obj.searchResultsList.Items     = {'No matches found'};
                obj.searchResultsList.ItemsData = {''};
                return
            end
            items = cell(1, numel(hits));
            data  = cell(1, numel(hits));
            for k = 1:numel(hits)
                items{k} = sprintf('[%s] %s', hits(k).component, hits(k).description);
                data{k}  = jsonencode(hits(k));
            end
            obj.searchResultsList.Items     = items;
            obj.searchResultsList.ItemsData = data;
        end

        function onAdvisorSelected(obj)
            val = obj.searchResultsList.Value;
            if isempty(val) || isempty(val{1})
                return
            end
            obj.applyAdvisorEntry(val{1});
        end

        function onBrowseSelected(obj)
            val = obj.browseTree.Value;
            if isempty(val) || isempty(val{1})
                return
            end
            obj.applyAdvisorEntry(val{1});
        end

        function applyAdvisorEntry(obj, jsonStr)
            try
                entry = jsondecode(jsonStr);
            catch
                return
            end

            % Update Tasha message
            msg = sprintf('Tasha: "%s"', entry.description);
            if isfield(entry, 'notes') && ~isempty(entry.notes)
                msg = sprintf('%s\nTip: %s', msg, entry.notes);
            end
            obj.tashaLabel.Text = msg;

            % Apply presets to component if it matches
            if ~isempty(obj.component) && isfield(entry, 'presets') && isstruct(entry.presets)
                fnames = fieldnames(entry.presets);
                for k = 1:numel(fnames)
                    fn = fnames{k};
                    try
                        % Try setting on component directly
                        if isprop(obj.component, fn)
                            obj.component.(fn) = entry.presets.(fn);
                        end
                        % Try setting in geometry struct
                        if isstruct(obj.component.geometry) && isfield(obj.component.geometry, fn)
                            geom = obj.component.geometry;
                            geom.(fn) = entry.presets.(fn);
                            obj.component.geometry = geom;
                        end
                    catch
                    end
                end
            end

            obj.populateReview();
        end

        function onNominalSizeChanged(obj)
            nomSize = obj.nominalSizeDropdown.Value;
            schedules = PipeScheduleDatabase.getSchedules(nomSize);
            obj.scheduleDropdown.Items     = schedules;
            obj.scheduleDropdown.ItemsData = schedules;
            if ~isempty(schedules)
                % Default to Sch 40 if available
                if any(strcmp(schedules, '40'))
                    obj.scheduleDropdown.Value = '40';
                else
                    obj.scheduleDropdown.Value = schedules{1};
                end
                obj.onScheduleChanged();
            end
        end

        function onScheduleChanged(obj)
            nomSize  = obj.nominalSizeDropdown.Value;
            schedule = obj.scheduleDropdown.Value;
            material = obj.materialDropdown.Value;

            dims = PipeScheduleDatabase.getDimensions(nomSize, schedule);
            if isempty(dims)
                obj.pipePreviewLabel.Text = 'No data for this combination';
                return
            end

            obj.pipePreviewLabel.Text = sprintf( ...
                'OD = %.1f mm | Wall = %.2f mm | ID = %.2f mm | Area = %.0f mm²', ...
                dims.OD_mm, dims.wall_mm, dims.ID_mm, dims.area_mm2);

            % Apply to link
            if ~isempty(obj.link)
                obj.link.diameter  = dims.ID_mm / 1000;  % convert mm to m
                obj.link.roughness = PipeScheduleDatabase.getRoughness(material);
                obj.link.computeArea();
            end

            % Apply to component geometry.diameter if it exists
            if ~isempty(obj.component) && isstruct(obj.component.geometry) ...
                    && isfield(obj.component.geometry, 'diameter')
                geom = obj.component.geometry;
                geom.diameter = dims.ID_mm / 1000;
                obj.component.geometry = geom;
            end

            obj.populateReview();
        end

        function populateReview(obj)
            data = {};

            % Link properties
            if ~isempty(obj.link)
                data(end+1, :) = {'Link: diameter (m)',    sprintf('%.4f', obj.link.diameter)};
                data(end+1, :) = {'Link: length (m)',      sprintf('%.2f', obj.link.length)};
                data(end+1, :) = {'Link: roughness (m)',   sprintf('%.2e', obj.link.roughness)};
                data(end+1, :) = {'Link: multiplier',      sprintf('%d', obj.link.multiplier)};
            end

            % Component properties
            if ~isempty(obj.component)
                data(end+1, :) = {'Component: type',     obj.component.type};
                data(end+1, :) = {'Component: name',     obj.component.name};
                if isstruct(obj.component.geometry)
                    gf = fieldnames(obj.component.geometry);
                    for k = 1:numel(gf)
                        val = obj.component.geometry.(gf{k});
                        if isnumeric(val) && isscalar(val)
                            data(end+1, :) = {sprintf('Geometry: %s', gf{k}), sprintf('%.6g', val)}; %#ok<AGROW>
                        end
                    end
                end
            end

            if isempty(data)
                data = {'(no component)', ''};
            end
            obj.reviewTable.Data = data;
        end

        function onOK(obj)
            % Write back any edits from the review table
            data = obj.reviewTable.Data;
            for k = 1:size(data, 1)
                propLabel = data{k, 1};
                valStr    = data{k, 2};
                try
                    if startsWith(propLabel, 'Link: ')
                        fn = strtrim(extractAfter(propLabel, 'Link: '));
                        fn = regexprep(fn, '\s*\(.*\)', '');  % strip units
                        if isprop(obj.link, fn)
                            obj.link.(fn) = str2double(valStr);
                        end
                    elseif startsWith(propLabel, 'Component: ')
                        fn = strtrim(extractAfter(propLabel, 'Component: '));
                        if isprop(obj.component, fn)
                            if isnumeric(obj.component.(fn))
                                obj.component.(fn) = str2double(valStr);
                            else
                                obj.component.(fn) = valStr;
                            end
                        end
                    elseif startsWith(propLabel, 'Geometry: ')
                        fn = strtrim(extractAfter(propLabel, 'Geometry: '));
                        geom = obj.component.geometry;
                        if isfield(geom, fn)
                            geom.(fn) = str2double(valStr);
                            obj.component.geometry = geom;
                        end
                    end
                catch
                end
            end

            obj.confirmed = true;
            delete(obj.fig);
        end

        function onCancel(obj)
            obj.confirmed = false;
            delete(obj.fig);
        end
    end
end
```

- [ ] **Step 2: Verify wizard opens without errors**

```matlab
cd('/mnt/c/Users/giuzs/flowbench'); setupPaths;
% Create minimal test objects
net = FlowNetwork();
lnk = StandardLink('Test');
try
    compObj = Bend();
    lnk.component = compObj;
catch
    compObj = [];
end
w = ComponentWizard(compObj, lnk, net);
% Inspect visually, then close
pause(2);
delete(w.fig);
```
Expected: Wizard dialog opens with three tabs, search field works, pipe schedule dropdowns populate.

- [ ] **Step 3: Commit**

```bash
git add gui/ComponentWizard.m
git commit -m "feat: add ComponentWizard dialog with advisor search and pipe schedule integration"
```

---

### Task 6: Integrate Wizard into FlowBenchApp

**Files:**
- Modify: `gui/FlowBenchApp.m`
- Modify: `gui/NetworkCanvas.m`
- Modify: `gui/PropertyDialog.m`

- [ ] **Step 1: Read integration points in FlowBenchApp.m**

Read lines around the `placeComponent` callback and the Model menu to understand where to hook in.

- [ ] **Step 2: Add wizard auto-open after component placement in NetworkCanvas**

In `gui/NetworkCanvas.m`, find the `placeComponent` method (around line 763). After the component and link are created and added to the network, open the wizard. Add this code just before `obj.refresh();` at the end of `placeComponent`:

```matlab
            % Open Component Wizard if a component was created
            if ~isempty(lnk) && ~isempty(lnk.component)
                try
                    wizard = ComponentWizard(lnk.component, lnk, net);
                    uiwait(wizard.fig);
                catch
                    % Wizard not available; skip silently
                end
            end
```

Find the exact insertion point: the line `obj.refresh();` at the end of `placeComponent` (after the undo command block). Insert the wizard code block immediately before that `obj.refresh();` line.

- [ ] **Step 3: Add "Setup Wizard" button to PropertyDialog**

In `gui/PropertyDialog.m`, after the existing bottom buttons (OK, Cancel, Apply, Save Default, Use Default), add a "Wizard..." button. Find the button section near line 69 and add after the last button:

```matlab
            uibutton(obj.fig, 'push', ...
                'Text', 'Wizard...', ...
                'Position', [10 15 80 30], ...
                'ButtonPushedFcn', @(~,~) obj.openWizard());
```

Shift existing button positions right by 90 pixels to make room. Then add the `openWizard` method in the private methods section:

```matlab
        function openWizard(obj)
            % Find the link that carries this component
            net = obj.network;
            linkIDs = net.getLinkIDs();
            targetLink = [];
            for k = 1:numel(linkIDs)
                lnk = net.getLink(linkIDs{k});
                if ~isempty(lnk.component) && lnk.component == obj.component
                    targetLink = lnk;
                    break
                end
            end
            if isempty(targetLink)
                return
            end

            delete(obj.fig);  % Close property dialog
            wizard = ComponentWizard(obj.component, targetLink, net);
            uiwait(wizard.fig);
        end
```

- [ ] **Step 4: Verify end-to-end placement triggers wizard**

Launch FlowBench, place a Bend component from the toolbox onto the canvas. The wizard should open automatically after placement.

- [ ] **Step 5: Commit**

```bash
git add gui/NetworkCanvas.m gui/PropertyDialog.m
git commit -m "feat: integrate ComponentWizard into placement flow and PropertyDialog"
```

---

## Phase 2: Tasha & Fun Facts

### Task 7: Fun Facts Data File

**Files:**
- Create: `data/tasha_facts.json`

- [ ] **Step 1: Create the fun facts JSON with 80 entries**

Create `data/tasha_facts.json` with 80 facts across four categories (engineering ~50%, funny ~20%, random_trivia ~20%, edgy ~10%). Each entry has `id`, `category`, and `text` fields. This is a data-only task — write the full JSON file.

The file is large, so here is the structure with the first entries of each category and placeholders indicating where the remaining entries follow the same pattern:

```json
[
  {"id": 1, "category": "engineering", "text": "Osborne Reynolds never actually drew the famous 'Reynolds number' diagram. His 1883 experiment used dye injection in glass tubes at the University of Manchester -- he described the transition from smooth to chaotic flow, but the dimensionless number bearing his name was formalized by Arnold Sommerfeld in 1908, 25 years later."},
  {"id": 2, "category": "engineering", "text": "The Darcy-Weisbach equation has a confusing attribution. Henry Darcy (1803-1858) studied pipe flow in Dijon's water supply, and Julius Weisbach (1806-1871) formulated the head loss equation independently. Neither met the other. Darcy died before completing his masterwork -- his student Henri Bazin finished the book."},
  {"id": 3, "category": "engineering", "text": "Lewis Fry Richardson, who pioneered numerical weather prediction in 1922, estimated that 64,000 humans with mechanical calculators working in a giant stadium could predict weather in real-time. He called it a 'forecast factory.' He was also a Quaker pacifist who quit his meteorology post when it was absorbed by the military."},
  {"id": 4, "category": "engineering", "text": "Ludwig Prandtl was so shy that his future father-in-law (August Foppl, also a famous professor) had to propose marriage on Prandtl's behalf -- to his own daughter. The Prandtl number is exactly 1 for a hypothetical fluid where momentum and heat diffuse at the same rate."},
  {"id": 5, "category": "engineering", "text": "Liquid helium-4 below 2.17 K becomes a superfluid with zero viscosity. It can climb the walls of its container and escape. If you stirred a cup of superfluid helium, it would spin forever."},
  {"id": 6, "category": "engineering", "text": "Henri Pitot invented the Pitot tube in 1732 to measure the flow of the Seine river in Paris. He proved that the prevailing theory of the time -- that water flows faster at the bottom of a river -- was completely wrong."},
  {"id": 7, "category": "engineering", "text": "The Moody chart, pinned to the wall of every fluids lab, was published by Lewis Moody in 1944. But Moody openly credited Cyril Colebrook, whose 1939 implicit friction formula is what the chart actually plots. Colebrook himself credited Cedric White as co-author, yet most textbooks forget White entirely."},
  {"id": 8, "category": "engineering", "text": "Gotthilf Hagen discovered laminar pipe flow in 1839, a year before Poiseuille published similar results. Yet the law is called 'Hagen-Poiseuille' at best, and just 'Poiseuille' at worst. Hagen was a German hydraulic engineer; Poiseuille was a French physician studying blood flow. Neither knew the other existed."},
  {"id": 9, "category": "engineering", "text": "Percy Bridgman won the 1946 Nobel Prize for his high-pressure physics experiments. He routinely worked at pressures exceeding 100,000 atmospheres using hand-built equipment. He also wrote philosophy books about the scientific method that influenced a generation of physicists."},
  {"id": 10, "category": "engineering", "text": "Daniel Bernoulli published his famous equation in 1738 in 'Hydrodynamica.' His father Johann, jealous of the attention, backdated his own book 'Hydraulica' to 1732 to claim priority. The father-son rivalry was bitter -- Johann once threw Daniel out of the house for winning a prize they had both entered."},
  {"id": 11, "category": "engineering", "text": "Leonhard Euler published over 800 papers in his lifetime, many of them after going completely blind at age 64. He is responsible for the Euler equations of inviscid flow, the Euler number, and roughly a third of all mathematical notation we use today."},
  {"id": 12, "category": "engineering", "text": "Claude-Louis Navier added viscous stress terms to Euler's fluid equations in 1822, but his derivation was based on a flawed molecular model. George Stokes independently re-derived the same equations rigorously in 1845. The Navier-Stokes equations are named for both, despite them working decades apart with different methods."},
  {"id": 13, "category": "engineering", "text": "Jean-Baptiste Joseph Fourier, who gave us the heat equation and Fourier series, was so obsessed with heat that he kept his rooms unbearably hot and wrapped himself in blankets even in summer. He believed warmth was essential for health. He died of a heart condition, possibly exacerbated by overheating."},
  {"id": 14, "category": "engineering", "text": "Nicolas Léonard Sadi Carnot published 'Reflections on the Motive Power of Fire' in 1824 at age 28, laying the foundations of thermodynamics. The book was largely ignored during his lifetime. He died of cholera at 36 and most of his papers were burned as a plague precaution."},
  {"id": 15, "category": "engineering", "text": "The Reynolds number can range from 10^-6 (bacteria swimming) to 10^11 (atmospheric weather systems). A whale swimming has roughly the same Reynolds number as a large cargo ship, which is why both leave similar wake patterns."},
  {"id": 16, "category": "engineering", "text": "Water hammer can produce pressure spikes exceeding 100 times the normal operating pressure. The fastest valve closure that avoids water hammer is 2L/a seconds, where L is pipe length and a is the speed of sound in the fluid. For a 100m water pipe, that's about 0.13 seconds."},
  {"id": 17, "category": "engineering", "text": "The viscosity of glass at room temperature is estimated at 10^20 Pa·s -- about 10^23 times more viscous than water. Medieval cathedral windows are NOT thicker at the bottom due to glass flowing; they were made that way by the crown glass process."},
  {"id": 18, "category": "engineering", "text": "Lord Kelvin (William Thomson) famously declared in 1900 that physics was essentially complete except for 'two small clouds' -- the ultraviolet catastrophe and the Michelson-Morley experiment. Those two clouds became quantum mechanics and relativity."},
  {"id": 19, "category": "engineering", "text": "The Churchill friction factor correlation (1977), used in FlowBench, is remarkable because it covers laminar, transitional, and turbulent flow in a single explicit equation. Most other correlations require you to check the Reynolds number first and pick a different formula for each regime."},
  {"id": 20, "category": "engineering", "text": "Isaak Idelchik spent decades compiling loss coefficients for every conceivable pipe fitting and published them in 'Handbook of Hydraulic Resistance' -- a 790-page tome that remains the definitive reference 60 years later. He tested thousands of geometries experimentally in Soviet-era laboratories."},
  {"id": 21, "category": "engineering", "text": "The effectiveness-NTU method for heat exchangers was developed by Kays and London in 1955. The key insight was that you don't need to know the outlet temperatures to calculate performance -- just the inlet temperatures and a single dimensionless parameter (NTU)."},
  {"id": 22, "category": "engineering", "text": "Rudolf Clausius coined the word 'entropy' in 1865, deliberately choosing a Greek-derived word that sounded like 'energy' so it would be easy to remember. He said: 'I prefer to take the names of important scientific quantities from ancient languages, so that they can be used unchanged in all modern languages.'"},
  {"id": 23, "category": "engineering", "text": "James Prescott Joule determined the mechanical equivalent of heat during his honeymoon in 1847 by measuring the temperature of water at the top and bottom of a waterfall in Chamonix. His wife was reportedly not amused."},
  {"id": 24, "category": "engineering", "text": "William Rankine, who gave us the Rankine temperature scale and the Rankine cycle, was also a skilled singer and songwriter. He published a book of humorous engineering songs, including 'The Mathematician in Love' -- a ballad about a man who tries to woo a woman using calculus."},
  {"id": 25, "category": "engineering", "text": "The SIMPLE algorithm used in FlowBench (Semi-Implicit Method for Pressure-Linked Equations) was developed by Suhas Patankar and Brian Spalding at Imperial College London in 1972. Patankar's textbook 'Numerical Heat Transfer and Fluid Flow' has been cited over 40,000 times."},
  {"id": 26, "category": "engineering", "text": "Turbulence remains one of the last unsolved problems in classical physics. Werner Heisenberg reportedly said on his deathbed: 'When I meet God, I am going to ask him two questions: why relativity, and why turbulence? I really believe he will have an answer for the first.'"},
  {"id": 27, "category": "engineering", "text": "The Coanda effect -- fluids following curved surfaces -- was discovered by Henri Coanda in 1910 when the exhaust from his experimental aircraft's engine unexpectedly hugged the fuselage and set the tail on fire. He patented the effect in 1934."},
  {"id": 28, "category": "engineering", "text": "Nikuradse's sand-roughness experiments (1933) are still the basis for most pipe friction correlations. He painstakingly glued uniform sand grains to the inside of smooth pipes and measured friction at various Reynolds numbers. The original data is remarkably consistent, considering it was all done by hand."},
  {"id": 29, "category": "engineering", "text": "The speed of sound in helium is about 965 m/s -- nearly three times faster than in air. This is why inhaling helium makes your voice higher: your vocal tract resonates at higher frequencies. The effect has nothing to do with vocal cord tension."},
  {"id": 30, "category": "engineering", "text": "A standard fire hydrant flows at about 1,000-1,500 gallons per minute (60-90 L/s). At that flow rate through a 4-inch pipe, the velocity exceeds 7 m/s and the Reynolds number is around 2 million -- deeply turbulent."},
  {"id": 31, "category": "engineering", "text": "Joseph Fourier's 1822 work 'Théorie analytique de la chaleur' contained the first systematic analysis of dimensional homogeneity -- the idea that every term in a physics equation must have the same units. This principle later became the foundation of dimensional analysis and the Buckingham Pi theorem."},
  {"id": 32, "category": "engineering", "text": "Ludwig Boltzmann, who connected thermodynamics to statistical mechanics, suffered from severe depression and bipolar disorder. His tombstone in Vienna is engraved with his entropy formula S = k log W -- arguably the most profound equation in physics carved in stone."},
  {"id": 33, "category": "engineering", "text": "Rayleigh's 1916 criterion for convective instability states that a horizontal fluid layer heated from below becomes unstable when the Rayleigh number exceeds 1708. Below this threshold, heat transfers only by conduction; above it, convection cells spontaneously form -- the famous Bénard cells."},
  {"id": 34, "category": "engineering", "text": "The Venturi effect was first described by Giovanni Battista Venturi in 1797, but practical Venturi meters weren't built until Clemens Herschel (not the astronomer William Herschel) designed one in 1887 to measure water flow in the Holyoke, Massachusetts water system."},
  {"id": 35, "category": "engineering", "text": "Pipe schedule numbers (Sch 40, Sch 80, etc.) are not arbitrary. The original formula was: Schedule = 1000 × P/S, where P is working pressure in psi and S is allowable stress. Sch 40 was designed for about 150 psi steam at typical carbon steel stress limits."},
  {"id": 36, "category": "engineering", "text": "Osborne Reynolds was color-blind, which is ironic given that his most famous experiment relied on observing colored dye streaks in flowing water. He had his assistants describe the dye patterns to him."},
  {"id": 37, "category": "engineering", "text": "The Péclet number (Pe = Re × Pr) tells you whether convection or diffusion dominates heat transport. In most engineering applications Pe >> 1, meaning convection dominates. An interesting exception: heat transfer in liquid metals, where Pr ≈ 0.01 and diffusion matters even in flowing systems."},
  {"id": 38, "category": "engineering", "text": "Fanno flow (adiabatic flow with friction) was published by Gino Fanno in 1904 as his engineering thesis in Zurich. It predicts that subsonic flow accelerates toward Mach 1 due to friction, while supersonic flow decelerates toward Mach 1. Friction always drives flow toward the sonic condition."},
  {"id": 39, "category": "engineering", "text": "Ernst Mach, whose name graces the Mach number, never accepted the existence of atoms. He considered them a useful mathematical fiction. This was a respectable scientific position in the 1890s but put him at odds with Boltzmann, contributing to Boltzmann's isolation and depression."},
  {"id": 40, "category": "engineering", "text": "The highest naturally occurring pressure on Earth is at the bottom of the Mariana Trench: about 1,086 bar (15,750 psi). At this pressure, water is compressed by about 5% compared to the surface -- liquid water is nearly but not perfectly incompressible."},
  {"id": 41, "category": "funny", "text": "Research suggests that replacing your morning coffee with green tea can reduce your overall happiness by up to 20%. Tasha does not endorse this lifestyle change."},
  {"id": 42, "category": "funny", "text": "The International Bureau of Weights and Measures quietly redefined the kilogram in 2019 because the original platinum-iridium cylinder in Paris had been gaining weight. Even fundamental constants have scope creep."},
  {"id": 43, "category": "funny", "text": "An engineer, a physicist, and a mathematician were each asked to fence off the largest area with the least fence. The engineer made a circular fence. The physicist made a long straight line and declared 'I assume the fence is infinite.' The mathematician made a tiny fence around himself and said 'I define myself to be on the outside.'"},
  {"id": 44, "category": "funny", "text": "If you've ever wondered whether your CFD mesh is fine enough, remember: the global weather model runs on a 9 km grid and still can't tell you if it'll rain on your barbecue this Saturday."},
  {"id": 45, "category": "funny", "text": "There are two types of engineers: those who have accidentally set something on fire in the lab, and those who are lying about it."},
  {"id": 46, "category": "funny", "text": "The unit 'barn' (10^-24 cm²) was coined during the Manhattan Project by physicists who found nuclear cross-sections surprisingly large -- 'as big as a barn.' The related unit 'outhouse' (10^-6 barns) and 'shed' (10^-24 barns) are technically valid SI prefixed units."},
  {"id": 47, "category": "funny", "text": "The ISO standard for paper sizes (A0, A1, A2...) is based on a sheet with an area of exactly 1 m² and an aspect ratio of 1:√2. This means every fold produces a geometrically similar rectangle. German engineers considered this 'obvious' when they proposed it in 1922. Everyone else found it slightly unsettling."},
  {"id": 48, "category": "funny", "text": "The first mechanical computer, Babbage's Difference Engine, was never completed in his lifetime. The British government spent £17,000 on it in the 1830s (about £2 million today) before giving up. The design was proven to work when the Science Museum built one in 1991 -- it calculated to 31 digits."},
  {"id": 49, "category": "funny", "text": "A 'jiffy' is an actual unit of time in physics: 1/100th of a second in some contexts, or the time it takes light to travel 1 cm (about 33.3 picoseconds) in others. 'I'll be back in a jiffy' is therefore a promise of extraordinary punctuality."},
  {"id": 50, "category": "funny", "text": "The Reynolds number for honey flowing off a spoon is approximately 0.001. For ketchup leaving a bottle, it depends entirely on whether you've been shaking it -- ketchup is a shear-thinning fluid whose viscosity drops by a factor of 1000 when agitated. This is the scientific basis for the 'shake and wait' technique."},
  {"id": 51, "category": "funny", "text": "Engineers have a saying: 'Measure with a micrometer, mark with chalk, cut with an axe.' This is less a joke and more an accurate description of most manufacturing tolerance stacks."},
  {"id": 52, "category": "funny", "text": "The Navier-Stokes existence and smoothness problem is one of the Clay Millennium Prize Problems, worth $1 million. It asks whether smooth solutions always exist for 3D incompressible flow. After 180 years, nobody knows. Meanwhile, CFD software confidently produces colorful flow fields every day."},
  {"id": 53, "category": "funny", "text": "A common engineering approximation is π = 3. This is accurate to 4.5%, which is better than most loss coefficient correlations in Idelchik's handbook. An engineer, when told this, will nod; a mathematician will leave the room."},
  {"id": 54, "category": "funny", "text": "Legend has it that a plumber once sent a bill: 'Fixing the pipe: $2. Knowing where to hit it: $998.' The thermal-fluids equivalent is: 'Running the simulation: $50. Knowing which K-factor to use: $9,950.'"},
  {"id": 55, "category": "funny", "text": "The phrase 'close enough for government work' originally meant 'to an exceptionally high standard' -- referring to the precise tolerances required for government military contracts. Its meaning inverted sometime in the 1960s."},
  {"id": 56, "category": "funny", "text": "Every engineering textbook says 'assume frictionless' at least once. In reality, a frictionless pipe would have infinite Reynolds number and would still have minor losses from fittings. Friction is not your enemy -- it's your boundary condition."},
  {"id": 57, "category": "random_trivia", "text": "The rarest naturally occurring element on Earth is astatine. At any given moment, the entire Earth's crust contains roughly 0.07 grams (~7 × 10^-2 g) of it. It decays so fast that no one has ever seen it with the naked eye."},
  {"id": 58, "category": "random_trivia", "text": "Honey does not spoil. Archaeologists have found 3,000-year-old honey in Egyptian tombs that was still perfectly edible. Its low moisture content and acidic pH make it hostile to bacteria."},
  {"id": 59, "category": "random_trivia", "text": "A single bolt of lightning contains enough energy to toast about 100,000 slices of bread. Unfortunately, the delivery method remains impractical."},
  {"id": 60, "category": "random_trivia", "text": "Octopuses have three hearts, blue blood, and can edit their own RNA on the fly -- something no other animal is known to do. They are, arguably, better engineered than most of what comes through this wizard."},
  {"id": 61, "category": "random_trivia", "text": "The total length of blood vessels in the human body is approximately 100,000 km -- enough to wrap around the Earth 2.5 times. The smallest capillaries are 5-10 micrometers in diameter, just wide enough for a single red blood cell to squeeze through."},
  {"id": 62, "category": "random_trivia", "text": "Neutron stars are so dense that a teaspoon of neutron star material would weigh about 6 billion tonnes. The surface gravity is about 2 × 10^11 times that of Earth, making any hypothetical piping system rather challenging to design."},
  {"id": 63, "category": "random_trivia", "text": "The Amazon River discharges about 209,000 m³/s into the Atlantic Ocean -- roughly 20% of all river water entering the world's oceans. It would fill the Sydney Opera House concert hall in about 0.13 seconds."},
  {"id": 64, "category": "random_trivia", "text": "Mantis shrimp strike with their claws so fast that the motion creates cavitation bubbles in the surrounding water. When these bubbles collapse, they produce a secondary shockwave, a flash of light (sonoluminescence), and temperatures briefly approaching that of the Sun's surface."},
  {"id": 65, "category": "random_trivia", "text": "There are more possible configurations of a Rubik's Cube (4.3 × 10^19) than there are grains of sand on Earth (~7.5 × 10^18). Yet every configuration can be solved in 20 moves or fewer -- a result proven by brute-force computation in 2010."},
  {"id": 66, "category": "random_trivia", "text": "The Voyager 1 spacecraft, launched in 1977, is the most distant human-made object at over 24 billion km from Earth. Its 23-watt radio transmitter -- about the power of a refrigerator light bulb -- is still detectable by NASA's Deep Space Network."},
  {"id": 67, "category": "random_trivia", "text": "A cubic meter of aerogel (the lightest solid material) weighs about 1.2 kg, yet it can support 4,000 times its own weight. It was used in NASA's Stardust mission to catch comet dust traveling at 6 km/s without damaging the particles."},
  {"id": 68, "category": "random_trivia", "text": "Cleopatra lived closer in time to the Moon landing (1969) than to the construction of the Great Pyramid of Giza (~2560 BC). The pyramid was already 2,500 years old when she was born."},
  {"id": 69, "category": "random_trivia", "text": "The total weight of all ants on Earth is estimated at 80-100 million tonnes -- comparable to the total weight of all humans. There are approximately 20 quadrillion (2 × 10^16) individual ants alive at any moment."},
  {"id": 70, "category": "random_trivia", "text": "GPS satellites must account for both special relativity (time runs slower because they're moving fast) and general relativity (time runs faster because gravity is weaker at altitude). The two effects partially cancel, but without correction, GPS would drift by about 10 km per day."},
  {"id": 71, "category": "random_trivia", "text": "A single human hair is about 70 micrometers in diameter. For comparison, the gate length in a modern 3nm chip transistor is about 12nm -- roughly 6,000 times thinner than a hair. You could line up about 6,000 transistors across a single hair."},
  {"id": 72, "category": "random_trivia", "text": "Oxford University is older than the Aztec Empire. Teaching at Oxford began around 1096 AD; the Aztec city of Tenochtitlan was founded in 1325 AD. Oxford's Bodleian Library was lending books before the Aztecs existed."},
  {"id": 73, "category": "edgy", "text": "The Great Pyramid of Giza contains roughly 2.3 million stone blocks totaling 6.1 million tonnes. You could rebuild about 20 PSV Eindhoven stadiums with that material. Not that it matters -- the Netherlands still has 0 World Cup titles. ;D"},
  {"id": 74, "category": "edgy", "text": "The imperial unit system is used by exactly three countries: the United States, Liberia, and Myanmar. In related news, the Mars Climate Orbiter crashed in 1999 because one team used metric and the other used imperial. NASA does not think this is funny."},
  {"id": 75, "category": "edgy", "text": "The average mechanical engineering textbook weighs 1.8 kg and costs approximately 180 euros. That's 100 euros per kilogram -- roughly the same price as high-grade saffron, and about as enjoyable to consume."},
  {"id": 76, "category": "edgy", "text": "Excel is the world's most widely used engineering tool. It is also responsible for more calculation errors than any other software in history. A 2013 study found that 88% of corporate spreadsheets contain at least one error. Sleep well tonight."},
  {"id": 77, "category": "edgy", "text": "The Leaning Tower of Pisa is essentially a 14,500-tonne validation test case for soil mechanics. It took 199 years to build (1173-1372), started leaning during construction, and nobody stopped. Italian project management at its finest."},
  {"id": 78, "category": "edgy", "text": "PowerPoint was banned by Amazon's Jeff Bezos in 2004, replaced by six-page narrative memos. Engineers everywhere nodded approvingly. Then they opened Excel and made a 47-tab spreadsheet with circular references instead."},
  {"id": 79, "category": "edgy", "text": "The Tacoma Narrows Bridge collapse of 1940 is taught in every dynamics class as an example of resonance. Except it wasn't actually resonance -- it was aeroelastic flutter. This has been known since the 1970s, but textbooks are harder to fix than bridges."},
  {"id": 80, "category": "edgy", "text": "According to a 2022 survey, the most common password among engineers is 'password123'. The second most common is 'admin'. These are the same people trusted to design pressure vessels rated to 300 bar."}
]
```

- [ ] **Step 2: Verify the JSON loads correctly**

```matlab
fid = fopen('data/tasha_facts.json', 'r');
raw = fread(fid, '*char')';
fclose(fid);
facts = jsondecode(raw);
fprintf('Loaded %d facts\n', numel(facts));
cats = {facts.category};
fprintf('  engineering: %d\n', sum(strcmp(cats, 'engineering')));
fprintf('  funny: %d\n', sum(strcmp(cats, 'funny')));
fprintf('  random_trivia: %d\n', sum(strcmp(cats, 'random_trivia')));
fprintf('  edgy: %d\n', sum(strcmp(cats, 'edgy')));
```
Expected: 80 facts total with approximately 40/16/16/8 distribution.

- [ ] **Step 3: Commit**

```bash
git add data/tasha_facts.json
git commit -m "feat: add 80 fun facts for Tasha (engineering, funny, trivia, edgy)"
```

---

### Task 8: TashaCharacter Class

**Files:**
- Create: `gui/TashaCharacter.m`
- Create: `gui/assets/tasha/` (placeholder sprites)

- [ ] **Step 1: Create placeholder sprite images**

Since we can't generate actual chibi art in code, create simple colored placeholder PNGs that can be swapped later. Use MATLAB to generate them:

```matlab
% Run once to create placeholder sprites
assetDir = fullfile('gui', 'assets', 'tasha');
mkdir(assetDir);

poses = {'neutral', 'thinking', 'excited', 'pointing', 'waving', 'thumbsup'};
colors = {[0.6 0.4 0.8], [0.5 0.5 0.7], [0.8 0.6 0.3], [0.4 0.7 0.5], [0.3 0.5 0.8], [0.7 0.7 0.3]};

for k = 1:numel(poses)
    img = uint8(zeros(160, 120, 3));
    for c = 1:3
        img(:,:,c) = uint8(colors{k}(c) * 200);
    end
    % Add a simple circle for "head"
    [X, Y] = meshgrid(1:120, 1:160);
    headMask = ((X-60).^2 + (Y-50).^2) < 30^2;
    for c = 1:3
        ch = img(:,:,c);
        ch(headMask) = uint8(min(255, double(ch(headMask)) + 50));
        img(:,:,c) = ch;
    end
    imwrite(img, fullfile(assetDir, [poses{k} '.png']));
end
fprintf('Created %d placeholder sprites in %s\n', numel(poses), assetDir);
```

- [ ] **Step 2: Create TashaCharacter class**

Create `gui/TashaCharacter.m`:

```matlab
classdef TashaCharacter < handle
    % TashaCharacter  Wizard character with speech bubble and fun facts.
    %
    %   tasha = TashaCharacter(parentPanel);
    %   tasha.say('Hello!');
    %   tasha.setPose('excited');
    %   tasha.showFact();

    properties (Access = private)
        parentPanel             % uipanel to render into
        spriteImage             % uiimage handle
        speechLabel             % uilabel for speech bubble
        sprites                 % containers.Map: pose -> image path
        facts                   % struct array of fun facts
        shownFactIDs            % array of fact IDs already shown this session
        curiositiesEnabled (1,1) logical = true
    end

    methods
        function obj = TashaCharacter(parentPanel)
            obj.parentPanel = parentPanel;
            obj.loadSprites();
            obj.loadFacts();
            obj.shownFactIDs = [];
            obj.buildUI();
        end

        function say(obj, message)
            % SAY  Display a message in the speech bubble.
            obj.speechLabel.Text = message;
        end

        function setPose(obj, poseName)
            % SETPOSE  Change Tasha's sprite.
            %   Valid poses: 'neutral', 'thinking', 'excited', 'pointing', 'waving', 'thumbsup'
            if obj.sprites.isKey(poseName)
                obj.spriteImage.ImageSource = obj.sprites(poseName);
            end
        end

        function showFact(obj)
            % SHOWFACT  Display a random fun fact if curiosities are enabled.
            if ~obj.curiositiesEnabled || isempty(obj.facts)
                return
            end

            % Find unshown facts
            allIDs = [obj.facts.id];
            unshown = setdiff(allIDs, obj.shownFactIDs);
            if isempty(unshown)
                % All shown; reshuffle
                obj.shownFactIDs = [];
                unshown = allIDs;
            end

            % Pick random
            idx = unshown(randi(numel(unshown)));
            obj.shownFactIDs(end+1) = idx;

            factIdx = find(allIDs == idx, 1);
            obj.say(obj.facts(factIdx).text);
            obj.setPose('excited');
        end

        function setCuriositiesEnabled(obj, enabled)
            obj.curiositiesEnabled = enabled;
        end

        function enabled = isCuriositiesEnabled(obj)
            enabled = obj.curiositiesEnabled;
        end
    end

    methods (Access = private)
        function loadSprites(obj)
            obj.sprites = containers.Map();
            assetDir = fullfile(fileparts(mfilename('fullpath')), 'assets', 'tasha');
            poses = {'neutral', 'thinking', 'excited', 'pointing', 'waving', 'thumbsup'};
            for k = 1:numel(poses)
                imgPath = fullfile(assetDir, [poses{k} '.png']);
                if isfile(imgPath)
                    obj.sprites(poses{k}) = imgPath;
                end
            end
        end

        function loadFacts(obj)
            jsonPath = fullfile(fileparts(fileparts(mfilename('fullpath'))), ...
                'data', 'tasha_facts.json');
            if ~isfile(jsonPath)
                obj.facts = [];
                return
            end
            fid = fopen(jsonPath, 'r');
            raw = fread(fid, '*char')';
            fclose(fid);
            obj.facts = jsondecode(raw);
        end

        function buildUI(obj)
            gl = uigridlayout(obj.parentPanel, ...
                'RowHeight', {'1x'}, ...
                'ColumnWidth', {55, '1x'}, ...
                'Padding', [5 2 5 2], ...
                'ColumnSpacing', 8);

            % Sprite image
            if obj.sprites.isKey('neutral')
                obj.spriteImage = uiimage(gl, ...
                    'ImageSource', obj.sprites('neutral'), ...
                    'ScaleMethod', 'fit');
            else
                obj.spriteImage = uilabel(gl, ...
                    'Text', char(9733), ...
                    'FontSize', 28, ...
                    'HorizontalAlignment', 'center');
            end

            % Speech bubble
            obj.speechLabel = uilabel(gl, ...
                'Text', '', ...
                'WordWrap', 'on', ...
                'FontAngle', 'italic', ...
                'VerticalAlignment', 'top');
        end
    end
end
```

- [ ] **Step 3: Verify TashaCharacter renders**

```matlab
fig = uifigure('Position', [200 200 500 100]);
panel = uipanel(fig, 'Position', [10 10 480 80], 'BorderType', 'line');
tasha = TashaCharacter(panel);
tasha.say('Hello! I am Tasha, your component wizard.');
pause(2);
tasha.showFact();
pause(3);
delete(fig);
```
Expected: Figure shows placeholder sprite and text. `showFact()` displays a random fact.

- [ ] **Step 4: Commit**

```bash
git add gui/TashaCharacter.m gui/assets/tasha/
git commit -m "feat: add TashaCharacter class with sprites, speech bubble, and fun facts"
```

---

### Task 9: Integrate Tasha into ComponentWizard

**Files:**
- Modify: `gui/ComponentWizard.m`

- [ ] **Step 1: Replace placeholder Tasha panel with TashaCharacter**

In `gui/ComponentWizard.m`, add a `tasha` property:

```matlab
    properties (Access = private)
        % ... existing properties ...
        tasha                   % TashaCharacter instance
    end
```

Then in the `buildUI` method, replace the placeholder Tasha section (the block that creates `obj.tashaPanel`, the star label, and `obj.tashaLabel`) with:

```matlab
            % --- Tasha character ---
            obj.tashaPanel = uipanel(mainGrid, 'BorderType', 'line');
            obj.tashaPanel.Layout.Row = 2;
            obj.tasha = TashaCharacter(obj.tashaPanel);
            obj.tasha.say('Welcome! Let me help you set up this component.');
```

- [ ] **Step 2: Wire Tasha to wizard step changes**

Add a tab selection callback after `obj.buildStep4();`:

```matlab
            obj.tabGroup.SelectionChangedFcn = @(~,evt) obj.onTabChanged(evt);
```

Add the callback method:

```matlab
        function onTabChanged(obj, evt)
            tabTitle = evt.NewValue.Title;
            switch tabTitle
                case '1. What is this?'
                    obj.tasha.setPose('thinking');
                    obj.tasha.say('Search for your component or browse the categories.');
                case '2. What size?'
                    obj.tasha.setPose('pointing');
                    obj.tasha.say('Pick a pipe size and schedule. I''ll fill in the dimensions.');
                case '4. Review'
                    obj.tasha.setPose('neutral');
                    obj.tasha.say('Review the settings below. Edit anything that needs adjusting.');
            end
            % Show a fun fact if curiosities enabled
            if obj.tasha.isCuriositiesEnabled()
                obj.tasha.showFact();
            end
        end
```

- [ ] **Step 3: Update applyAdvisorEntry to use Tasha**

Replace the `obj.tashaLabel.Text = msg;` line in `applyAdvisorEntry` with:

```matlab
            obj.tasha.setPose('excited');
            obj.tasha.say(msg);
```

- [ ] **Step 4: Verify Tasha appears in wizard with pose changes**

Launch FlowBench, place a component. Wizard opens with Tasha. Switch tabs — Tasha changes pose and message. Search for a component — Tasha shows the description.

- [ ] **Step 5: Commit**

```bash
git add gui/ComponentWizard.m
git commit -m "feat: integrate TashaCharacter into ComponentWizard with step guidance and facts"
```

---

## Phase 3: Manufacturer Catalog

### Task 10: Example Catalog Data Files

**Files:**
- Create: `data/catalogs/valves/example_globe_valves.csv`
- Create: `data/catalogs/pumps/example_centrifugal_pumps.csv`
- Create: `data/catalogs/fans/example_axial_fans.csv`
- Create: `data/catalogs/heat_exchangers/example_plate_hx.csv`

- [ ] **Step 1: Create catalog directories and example CSV files**

```bash
mkdir -p data/catalogs/valves data/catalogs/pumps data/catalogs/fans data/catalogs/heat_exchangers
```

Create `data/catalogs/valves/example_globe_valves.csv`:
```csv
manufacturer,model,type,size_inches,Cv_100,Cv_75,Cv_50,Cv_25
Example,GV-100,globe,0.5,4.6,3.4,2.1,0.8
Example,GV-100,globe,1,11.5,8.6,5.2,1.9
Example,GV-100,globe,2,50.2,37.1,22.5,8.3
Example,GV-100,globe,3,112.0,83.5,50.0,18.7
Example,GV-100,globe,4,203.0,152.0,91.0,34.0
Example,GV-100,globe,6,460.0,345.0,207.0,77.0
```

Create `data/catalogs/pumps/example_centrifugal_pumps.csv`:
```csv
manufacturer,model,speed_rpm,flow_m3h,head_m,efficiency
Example,CP-50,2900,0,45.0,0.00
Example,CP-50,2900,5,43.1,0.52
Example,CP-50,2900,10,38.5,0.71
Example,CP-50,2900,15,30.2,0.74
Example,CP-50,2900,20,18.5,0.65
Example,CP-50,2900,25,5.2,0.40
Example,CP-50,2900,28,0.0,0.00
```

Create `data/catalogs/fans/example_axial_fans.csv`:
```csv
manufacturer,model,diameter_mm,speed_rpm,flow_m3h,static_pressure_Pa,power_W
Example,AF-200,200,2800,0,350,85
Example,AF-200,200,2800,200,320,88
Example,AF-200,200,2800,400,275,90
Example,AF-200,200,2800,600,210,85
Example,AF-200,200,2800,800,130,75
Example,AF-200,200,2800,1000,40,60
```

Create `data/catalogs/heat_exchangers/example_plate_hx.csv`:
```csv
manufacturer,model,type,UA_WperK,design_flow_hot_m3h,design_flow_cold_m3h,design_effectiveness
Example,PHE-30,plate,5200,5.0,5.0,0.85
Example,PHE-50,plate,8500,10.0,10.0,0.82
Example,PHE-100,plate,17000,20.0,20.0,0.80
```

- [ ] **Step 2: Commit**

```bash
git add data/catalogs/
git commit -m "feat: add example manufacturer catalog CSV files"
```

---

### Task 11: ManufacturerCatalog Class

**Files:**
- Create: `core/ManufacturerCatalog.m`
- Create: `validation/test_manufacturer_catalog.m`

- [ ] **Step 1: Write the test**

Create `validation/test_manufacturer_catalog.m`:

```matlab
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
```

- [ ] **Step 2: Run test to verify it fails**

```matlab
cd('/mnt/c/Users/giuzs/flowbench'); setupPaths;
r = test_manufacturer_catalog();
disp(r);
```
Expected: FAIL — `Undefined function 'ManufacturerCatalog'`

- [ ] **Step 3: Implement ManufacturerCatalog**

Create `core/ManufacturerCatalog.m`:

```matlab
classdef ManufacturerCatalog < handle
    % ManufacturerCatalog  Import and query manufacturer product data from CSVs.
    %
    %   cat = ManufacturerCatalog();
    %   cats = cat.listCategories();
    %   mfrs = cat.listManufacturers('valves');
    %   models = cat.getModels('valves', 'Fisher');
    %   data = cat.getData('valves', 'Fisher', 'ED');

    properties (Access = private)
        catalogDir      % path to data/catalogs/
        cache           % containers.Map: 'category/file' -> table
    end

    methods
        function obj = ManufacturerCatalog(catalogDir)
            if nargin < 1 || isempty(catalogDir)
                obj.catalogDir = fullfile(fileparts(fileparts(mfilename('fullpath'))), ...
                    'data', 'catalogs');
            else
                obj.catalogDir = catalogDir;
            end
            obj.cache = containers.Map();
        end

        function cats = listCategories(obj)
            % LISTCATEGORIES  Return subdirectory names under catalogs/.
            d = dir(obj.catalogDir);
            cats = {d([d.isdir] & ~startsWith({d.name}, '.')).name};
        end

        function mfrs = listManufacturers(obj, category)
            % LISTMANUFACTURERS  Return unique manufacturer names in a category.
            T = obj.loadCategory(category);
            if isempty(T)
                mfrs = {};
                return
            end
            if ismember('manufacturer', T.Properties.VariableNames)
                mfrs = unique(cellstr(T.manufacturer));
            else
                mfrs = {};
            end
        end

        function models = getModels(obj, category, manufacturer)
            % GETMODELS  Return unique model names for a manufacturer.
            T = obj.loadCategory(category);
            if isempty(T)
                models = {};
                return
            end
            mask = strcmp(cellstr(T.manufacturer), manufacturer);
            if ismember('model', T.Properties.VariableNames)
                models = unique(cellstr(T.model(mask)));
            else
                models = {};
            end
        end

        function data = getData(obj, category, manufacturer, model)
            % GETDATA  Return table rows for a specific manufacturer and model.
            T = obj.loadCategory(category);
            if isempty(T)
                data = [];
                return
            end
            mask = strcmp(cellstr(T.manufacturer), manufacturer) & ...
                   strcmp(cellstr(T.model), model);
            data = T(mask, :);
        end

        function addCatalogFolder(obj, folderPath)
            % ADDCATALOGFOLDER  Set catalog directory to a different path.
            obj.catalogDir = folderPath;
            obj.cache = containers.Map();  % clear cache
        end
    end

    methods (Access = private)
        function T = loadCategory(obj, category)
            % LOADCATEGORY  Load and merge all CSV files in a category folder.
            cacheKey = category;
            if obj.cache.isKey(cacheKey)
                T = obj.cache(cacheKey);
                return
            end

            catDir = fullfile(obj.catalogDir, category);
            if ~isfolder(catDir)
                T = [];
                return
            end

            csvFiles = dir(fullfile(catDir, '*.csv'));
            T = [];
            for k = 1:numel(csvFiles)
                filePath = fullfile(catDir, csvFiles(k).name);
                try
                    tbl = readtable(filePath, 'TextType', 'string');
                    if isempty(T)
                        T = tbl;
                    else
                        % Merge tables with compatible columns
                        commonCols = intersect(T.Properties.VariableNames, tbl.Properties.VariableNames);
                        T = [T(:, commonCols); tbl(:, commonCols)]; %#ok<AGROW>
                    end
                catch
                    % Skip unreadable files
                end
            end

            if ~isempty(T)
                obj.cache(cacheKey) = T;
            end
        end
    end
end
```

- [ ] **Step 4: Run test to verify it passes**

```matlab
cd('/mnt/c/Users/giuzs/flowbench'); setupPaths;
r = test_manufacturer_catalog();
disp(r);
assert(r.passed, r.details);
```
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add core/ManufacturerCatalog.m validation/test_manufacturer_catalog.m
git commit -m "feat: add ManufacturerCatalog class with CSV import and tests"
```

---

### Task 12: Add Catalog Step to ComponentWizard

**Files:**
- Modify: `gui/ComponentWizard.m`

- [ ] **Step 1: Add catalog property and Step 3 tab**

Add to ComponentWizard properties:

```matlab
        catalog                 % ManufacturerCatalog instance

        % Step 3 widgets
        catalogCategoryDropdown
        catalogMfrDropdown
        catalogModelDropdown
        catalogPreviewTable
```

In the constructor, after `obj.advisor = ComponentAdvisor();`:

```matlab
            obj.catalog = ManufacturerCatalog();
```

- [ ] **Step 2: Add buildStep3 method and call it**

In `buildUI`, after `obj.buildStep2();` and before `obj.buildStep4();`, add:

```matlab
            obj.buildStep3();
```

Add the method:

```matlab
        function buildStep3(obj)
            tab = uitab(obj.tabGroup, 'Title', '3. Which product?');

            gl = uigridlayout(tab, ...
                'RowHeight', {30, 30, 30, '1x'}, ...
                'ColumnWidth', {120, '1x'}, ...
                'Padding', [10 10 10 10], ...
                'RowSpacing', 8);

            % Category
            uilabel(gl, 'Text', 'Category:');
            cats = obj.catalog.listCategories();
            obj.catalogCategoryDropdown = uidropdown(gl, ...
                'Items', cats, ...
                'ValueChangedFcn', @(~,~) obj.onCatalogCategoryChanged());

            % Manufacturer
            uilabel(gl, 'Text', 'Manufacturer:');
            obj.catalogMfrDropdown = uidropdown(gl, ...
                'Items', {}, ...
                'ValueChangedFcn', @(~,~) obj.onCatalogMfrChanged());

            % Model
            uilabel(gl, 'Text', 'Model:');
            obj.catalogModelDropdown = uidropdown(gl, ...
                'Items', {}, ...
                'ValueChangedFcn', @(~,~) obj.onCatalogModelChanged());

            % Preview table
            obj.catalogPreviewTable = uitable(gl, ...
                'ColumnName', {});
            obj.catalogPreviewTable.Layout.Row = 4;
            obj.catalogPreviewTable.Layout.Column = [1 2];

            if ~isempty(cats)
                obj.onCatalogCategoryChanged();
            end
        end
```

- [ ] **Step 3: Add catalog callback methods**

```matlab
        function onCatalogCategoryChanged(obj)
            cat = obj.catalogCategoryDropdown.Value;
            mfrs = obj.catalog.listManufacturers(cat);
            obj.catalogMfrDropdown.Items = mfrs;
            if ~isempty(mfrs)
                obj.onCatalogMfrChanged();
            end
        end

        function onCatalogMfrChanged(obj)
            cat = obj.catalogCategoryDropdown.Value;
            mfr = obj.catalogMfrDropdown.Value;
            models = obj.catalog.getModels(cat, mfr);
            obj.catalogModelDropdown.Items = models;
            if ~isempty(models)
                obj.onCatalogModelChanged();
            end
        end

        function onCatalogModelChanged(obj)
            cat   = obj.catalogCategoryDropdown.Value;
            mfr   = obj.catalogMfrDropdown.Value;
            model = obj.catalogModelDropdown.Value;
            data  = obj.catalog.getData(cat, mfr, model);
            if ~isempty(data) && istable(data)
                obj.catalogPreviewTable.Data = data;
                obj.catalogPreviewTable.ColumnName = data.Properties.VariableNames;
                obj.tasha.setPose('excited');
                obj.tasha.say(sprintf('Found %d data points for %s %s.', height(data), mfr, model));
            end
        end
```

- [ ] **Step 4: Verify catalog tab works in wizard**

Launch FlowBench, place a component, switch to tab "3. Which product?". Dropdowns should populate from example catalogs. Selecting a model shows data in the preview table.

- [ ] **Step 5: Commit**

```bash
git add gui/ComponentWizard.m
git commit -m "feat: add manufacturer catalog step to ComponentWizard"
```

---

## Phase 4: LLM Backend

### Task 13: LLMClient Class

**Files:**
- Create: `core/LLMClient.m`
- Create: `validation/test_llm_client.m`

- [ ] **Step 1: Write the test**

Create `validation/test_llm_client.m`:

```matlab
function results = test_llm_client()
    results = struct('name', 'LLMClient', 'passed', true, ...
        'maxErr', 0, 'details', '');

    failMsgs = {};

    % Test 1: Default backend is 'none'
    client = LLMClient();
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
    client.setBackend('none');
    try
        client.setBackend('ollama');
        client.setBackend('azure');
        client.setBackend('none');
    catch e
        failMsgs{end+1} = sprintf('setBackend failed: %s', e.message);
    end

    % Test 5: buildSystemPrompt returns non-empty string
    prompt = client.buildSystemPrompt();
    if isempty(prompt) || strlength(prompt) < 50
        failMsgs{end+1} = 'buildSystemPrompt returned too short';
    end

    if ~isempty(failMsgs)
        results.passed = false;
        results.details = strjoin(failMsgs, '\n');
    else
        results.details = 'All LLMClient tests passed.';
    end
end
```

- [ ] **Step 2: Run test to verify it fails**

Expected: FAIL — `Undefined function 'LLMClient'`

- [ ] **Step 3: Implement LLMClient**

Create `core/LLMClient.m`:

```matlab
classdef LLMClient < handle
    % LLMClient  Pluggable LLM backend for natural language component matching.
    %
    %   client = LLMClient();
    %   client.setBackend('azure');
    %   client.setAzureEndpoint('https://mycompany.openai.azure.com/...');
    %   client.setAzureApiKey('sk-...');
    %   response = client.ask('I have a 4-inch gate valve');

    properties (Access = private)
        backend     (1,:) char = 'none'     % 'none', 'ollama', 'azure'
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
                    tf = true;  % Assumes Ollama is running locally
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
            % ASK  Send a query to the configured LLM backend.
            %   Returns a string response, or empty if not configured.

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
            % BUILDSYSTEMPROMPT  Construct the system prompt describing FlowBench components.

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
```

- [ ] **Step 4: Run test to verify it passes**

```matlab
cd('/mnt/c/Users/giuzs/flowbench'); setupPaths;
r = test_llm_client();
disp(r);
assert(r.passed, r.details);
```
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add core/LLMClient.m validation/test_llm_client.m
git commit -m "feat: add LLMClient with Azure OpenAI and Ollama backends"
```

---

### Task 14: Integrate LLM Fallback into ComponentWizard

**Files:**
- Modify: `gui/ComponentWizard.m`

- [ ] **Step 1: Add LLM client property and fallback button**

Add to ComponentWizard properties:

```matlab
        llmClient               % LLMClient instance
        llmButton               % "Ask AI" button (shown on no-match)
```

In the constructor, after creating the advisor:

```matlab
            obj.llmClient = LLMClient();
```

- [ ] **Step 2: Add "Ask AI" button to Step 1, hidden by default**

In `buildStep1`, after the search results listbox, add:

```matlab
            obj.llmButton = uibutton(gl, ...
                'Text', 'Ask AI Assistant...', ...
                'Visible', 'off', ...
                'ButtonPushedFcn', @(~,~) obj.onAskLLM());
            obj.llmButton.Layout.Row = 3;  % Add a new row
            obj.llmButton.Layout.Column = [1 2];
```

Update the grid `RowHeight` to add a third row: `'RowHeight', {30, '1x', 30}`.

- [ ] **Step 3: Show the button when search finds no match, and implement callback**

In `onSearchChanged`, after the `'No matches found'` case:

```matlab
                if obj.llmClient.isConfigured()
                    obj.llmButton.Visible = 'on';
                end
```

And in the else branch (matches found), hide it:

```matlab
            obj.llmButton.Visible = 'off';
```

Add the callback:

```matlab
        function onAskLLM(obj)
            query = obj.searchField.Value;
            if isempty(query)
                return
            end

            obj.tasha.setPose('thinking');
            obj.tasha.say('Let me ask the AI assistant...');
            drawnow;

            response = obj.llmClient.ask(query);
            if isempty(response)
                obj.tasha.say('Sorry, the AI assistant didn''t respond. Try different keywords.');
                return
            end

            % Try to parse as JSON
            try
                entry = jsondecode(response);
                if isfield(entry, 'component') && isfield(entry, 'description')
                    % Show as a search result
                    item = sprintf('[%s] %s (AI suggestion)', entry.component, entry.description);
                    if ~isfield(entry, 'keywords'), entry.keywords = {}; end
                    if ~isfield(entry, 'notes'), entry.notes = ''; end
                    if ~isfield(entry, 'category'), entry.category = ''; end
                    obj.searchResultsList.Items     = {item};
                    obj.searchResultsList.ItemsData = {jsonencode(entry)};
                    obj.tasha.setPose('excited');
                    obj.tasha.say(sprintf('The AI suggests: %s', entry.description));
                else
                    obj.tasha.say(sprintf('AI response: %s', response));
                end
            catch
                % Not valid JSON; show as text
                obj.tasha.say(sprintf('AI suggestion: %s', response));
            end

            obj.llmButton.Visible = 'off';
        end
```

- [ ] **Step 4: Verify LLM fallback appears when search fails**

In the wizard, search for something obscure like "triple-acting diaphragm valve with pneumatic actuator". The "Ask AI Assistant..." button should appear if an LLM backend is configured. With backend='none', the button stays hidden.

- [ ] **Step 5: Commit**

```bash
git add gui/ComponentWizard.m
git commit -m "feat: add LLM fallback to wizard search with Ask AI button"
```

---

## Phase 5: Template Library

### Task 15: TemplateManager Class

**Files:**
- Create: `gui/TemplateManager.m`
- Create: `data/templates/_catalog.json`
- Create: `validation/test_template_manager.m`

- [ ] **Step 1: Create empty template catalog**

Create `data/templates/_catalog.json`:
```json
[]
```

- [ ] **Step 2: Write the test**

Create `validation/test_template_manager.m`:

```matlab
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
        testFile = fullfile(tm.getTemplateDir(), [meta.name '.fbtemplate']);
        testFile = strrep(testFile, ' ', '_');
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
```

- [ ] **Step 3: Implement TemplateManager**

Create `gui/TemplateManager.m`:

```matlab
classdef TemplateManager < handle
    % TemplateManager  Save, load, and catalog network sub-model templates.
    %
    %   tm = TemplateManager();
    %   tm.saveTemplate(network, nodeIDs, linkIDs, interfaceNodeIDs, metadata);
    %   templates = tm.listTemplates();
    %   tmplData = tm.loadTemplate(filename);

    properties (Access = private)
        templateDir     % path to data/templates/
    end

    methods
        function obj = TemplateManager(templateDir)
            if nargin < 1 || isempty(templateDir)
                obj.templateDir = fullfile(fileparts(fileparts(mfilename('fullpath'))), ...
                    'data', 'templates');
            else
                obj.templateDir = templateDir;
            end
            if ~isfolder(obj.templateDir)
                mkdir(obj.templateDir);
            end
        end

        function dir = getTemplateDir(obj)
            dir = obj.templateDir;
        end

        function templates = listTemplates(obj)
            % LISTTEMPLATES  Return cell array of template metadata structs.
            templates = {};
            files = dir(fullfile(obj.templateDir, '*.fbtemplate'));
            for k = 1:numel(files)
                try
                    data = load(fullfile(obj.templateDir, files(k).name), '-mat');
                    meta = data.metadata;
                    meta.filename = files(k).name;
                    templates{end+1} = meta; %#ok<AGROW>
                catch
                end
            end
        end

        function saveTemplate(obj, network, nodeIDs, linkIDs, interfaceNodeIDs, metadata)
            % SAVETEMPLATE  Save selected nodes/links as a template.
            %
            %   tm.saveTemplate(net, nodeIDs, linkIDs, interfaceNodeIDs, metadata)
            %
            %   metadata: struct with fields: name, description, author, category

            % Serialize selected nodes
            nodeStructs = cell(1, numel(nodeIDs));
            for k = 1:numel(nodeIDs)
                nodeStructs{k} = network.getNode(nodeIDs{k}).toStruct();
            end

            % Serialize selected links
            linkStructs = cell(1, numel(linkIDs));
            for k = 1:numel(linkIDs)
                linkStructs{k} = network.getLink(linkIDs{k}).toStruct();
            end

            % Add timestamp
            metadata.date = datestr(now, 'yyyy-mm-dd');

            % Build template struct
            templateData.nodes = nodeStructs;
            templateData.links = linkStructs;
            templateData.interfaceNodeIDs = interfaceNodeIDs;
            templateData.metadata = metadata; %#ok<STRNU>

            % Save as .fbtemplate (MAT file)
            safeName = regexprep(metadata.name, '[^a-zA-Z0-9_-]', '_');
            filename = [safeName '.fbtemplate'];
            filepath = fullfile(obj.templateDir, filename);
            metadata_out = metadata; %#ok<NASGU>
            save(filepath, '-struct', 'templateData');

            % Update catalog JSON
            obj.rebuildCatalog();
        end

        function tmplData = loadTemplate(obj, filename)
            % LOADTEMPLATE  Load a template from file.
            %
            %   tmplData = tm.loadTemplate('pump_station.fbtemplate')
            %   Returns struct with: nodes, links, interfaceNodeIDs, metadata

            filepath = fullfile(obj.templateDir, filename);
            tmplData = load(filepath, '-mat');
        end

        function setTemplateDir(obj, newDir)
            obj.templateDir = newDir;
        end
    end

    methods (Access = private)
        function rebuildCatalog(obj)
            % REBUILDCATALOG  Regenerate _catalog.json from .fbtemplate files.
            templates = obj.listTemplates();
            catalogPath = fullfile(obj.templateDir, '_catalog.json');
            jsonStr = jsonencode(templates);
            fid = fopen(catalogPath, 'w');
            fwrite(fid, jsonStr);
            fclose(fid);
        end
    end
end
```

- [ ] **Step 4: Run test**

```matlab
cd('/mnt/c/Users/giuzs/flowbench'); setupPaths;
r = test_template_manager();
disp(r);
assert(r.passed, r.details);
```
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add gui/TemplateManager.m data/templates/_catalog.json validation/test_template_manager.m
git commit -m "feat: add TemplateManager for template save/load/catalog"
```

---

### Task 16: Template Placement on Canvas and Toolbox Integration

**Files:**
- Modify: `gui/ComponentToolbox.m`
- Modify: `gui/NetworkCanvas.m`

- [ ] **Step 1: Add Templates category to ComponentToolbox**

In `gui/ComponentToolbox.m`, in the constructor where `obj.categories` is defined, add a Templates category at the beginning of the cell array. The template category is dynamically populated from the TemplateManager.

Before the existing categories definition, add:

```matlab
            % Load templates
            obj.templateManager = TemplateManager();
            templateList = obj.templateManager.listTemplates();
            templateTypes = {};
            for k = 1:numel(templateList)
                templateTypes{end+1} = ['TMPL:' templateList{k}.name]; %#ok<AGROW>
            end
```

Add `templateManager` as a property. Then prepend to the categories array:

```matlab
            obj.categories = [
                {struct('name', 'Templates', 'types', {templateTypes})}; ...
                obj.categories ...  % existing categories
            ];
```

- [ ] **Step 2: Add placeTemplate method to NetworkCanvas**

In `gui/NetworkCanvas.m`, add a method to place a template at a given position:

```matlab
        function placeTemplate(obj, templateName, position)
            % placeTemplate  Place a template sub-network at the given position.

            tm = TemplateManager();
            templates = tm.listTemplates();
            filename = '';
            for k = 1:numel(templates)
                if strcmp(templates{k}.name, templateName)
                    filename = templates{k}.filename;
                    break
                end
            end
            if isempty(filename)
                warning('NetworkCanvas:TemplateNotFound', 'Template "%s" not found.', templateName);
                return
            end

            tmplData = tm.loadTemplate(filename);
            net = obj.network;

            % Compute offset: shift template nodes so first node lands at position
            firstNodePos = [0 0];
            if ~isempty(tmplData.nodes)
                firstNodePos = tmplData.nodes{1}.position;
            end
            offset = position - firstNodePos;

            % ID remapping: generate new IDs for each node and link
            oldToNewNode = containers.Map();
            oldToNewLink = containers.Map();

            % Create nodes with new IDs
            for k = 1:numel(tmplData.nodes)
                ns = tmplData.nodes{k};
                node = FlowNode(ns.name);
                oldToNewNode(ns.id) = node.id;
                node.position = ns.position + offset;
                if isfield(ns, 'isBoundary'), node.isBoundary = ns.isBoundary; end
                if isfield(ns, 'boundaryP'), node.boundaryP = ns.boundaryP; end
                if isfield(ns, 'boundaryT'), node.boundaryT = ns.boundaryT; end
                net.addNode(node);
            end

            % Create links with remapped node IDs
            for k = 1:numel(tmplData.links)
                ls = tmplData.links{k};
                lnk = FlowLink.fromStruct(ls);
                lnk.id = FlowLink.fromStruct(struct('type','Standard')).id;  % new UUID
                oldToNewLink(ls.id) = lnk.id;

                if ~isempty(ls.nodeFromID) && oldToNewNode.isKey(ls.nodeFromID)
                    lnk.nodeFromID = oldToNewNode(ls.nodeFromID);
                end
                if ~isempty(ls.nodeToID) && oldToNewNode.isKey(ls.nodeToID)
                    lnk.nodeToID = oldToNewNode(ls.nodeToID);
                end
                net.addLink(lnk);
            end

            obj.refresh();
        end
```

- [ ] **Step 3: Handle template button clicks in ComponentToolbox**

In the `selectComponent` or button callback method, detect `TMPL:` prefix:

```matlab
            if startsWith(componentType, 'TMPL:')
                templateName = extractAfter(componentType, 'TMPL:');
                % Signal canvas to place template at next click position
                obj.selectedType = componentType;
                return
            end
```

In `NetworkCanvas.placeComponent`, add a check at the top:

```matlab
            if startsWith(componentType, 'TMPL:')
                templateName = extractAfter(componentType, 'TMPL:');
                obj.placeTemplate(templateName, position);
                return
            end
```

- [ ] **Step 4: Verify template placement**

Create a test template via script, then place it from the toolbox:

```matlab
cd('/mnt/c/Users/giuzs/flowbench'); setupPaths;
% Create a simple template
net = FlowNetwork();
n1 = FlowNode('Supply'); n1.position = [0 0]; n1.isBoundary = true; n1.boundaryP = 101325;
n2 = FlowNode('Return'); n2.position = [4 0]; n2.isBoundary = true; n2.boundaryP = 100000;
net.addNode(n1); net.addNode(n2);
lnk = StandardLink('Pipe'); lnk.nodeFromID = n1.id; lnk.nodeToID = n2.id;
net.addLink(lnk);
tm = TemplateManager();
meta = struct('name', 'Simple Pipe', 'description', 'Two nodes with pipe', 'author', 'Test', 'category', 'Basic');
tm.saveTemplate(net, {n1.id, n2.id}, {lnk.id}, {n1.id, n2.id}, meta);
```

Then launch FlowBench — "Templates" category should appear in toolbox with "Simple Pipe".

- [ ] **Step 5: Commit**

```bash
git add gui/ComponentToolbox.m gui/NetworkCanvas.m
git commit -m "feat: add template placement from toolbox and canvas"
```

---

### Task 17: Template Creation from Canvas Selection

**Files:**
- Modify: `gui/MultiTool.m`

- [ ] **Step 1: Add "Save as Template..." to right-click context menu**

In `gui/MultiTool.m`, find or add the right-click handling in `onMouseDown` (when `button` is `'alt'` or right-click). Add a context menu:

```matlab
            if strcmp(button, 'alt') && ~isempty(hitID)
                % Right-click context menu
                fig = ancestor(obj.canvas.ax, 'figure');
                cm = uicontextmenu(fig);
                uimenu(cm, 'Text', 'Properties...', ...
                    'MenuSelectedFcn', @(~,~) obj.openPropertyDialog(hitID));
                if ~isempty(obj.canvas.selectedIDs) && numel(obj.canvas.selectedIDs) > 0
                    uimenu(cm, 'Text', 'Save as Template...', ...
                        'MenuSelectedFcn', @(~,~) obj.saveSelectionAsTemplate());
                    uimenu(cm, 'Text', 'Save to Component Advisor...', ...
                        'MenuSelectedFcn', @(~,~) obj.saveToAdvisor(hitID));
                end
                uimenu(cm, 'Text', 'Delete', ...
                    'MenuSelectedFcn', @(~,~) obj.canvas.deleteSelected());
                cm.Position = fig.CurrentPoint;
                cm.Visible = 'on';
                return
            end
```

- [ ] **Step 2: Implement saveSelectionAsTemplate method**

```matlab
        function saveSelectionAsTemplate(obj)
            net = obj.canvas.network;
            selectedIDs = obj.canvas.selectedIDs;

            % Separate into node IDs and link IDs
            nodeIDs = {};
            linkIDs = {};
            for k = 1:numel(selectedIDs)
                sid = char(selectedIDs(k));
                if net.nodes.isKey(sid)
                    nodeIDs{end+1} = sid; %#ok<AGROW>
                elseif net.links.isKey(sid)
                    linkIDs{end+1} = sid; %#ok<AGROW>
                end
            end

            % Also include links that connect selected nodes
            allLinkIDs = net.getLinkIDs();
            nodeSet = containers.Map(nodeIDs, ones(1, numel(nodeIDs)));
            for k = 1:numel(allLinkIDs)
                lnk = net.getLink(allLinkIDs{k});
                if lnk.isConnected && nodeSet.isKey(lnk.fromNodeID) && nodeSet.isKey(lnk.toNodeID)
                    if ~any(strcmp(linkIDs, allLinkIDs{k}))
                        linkIDs{end+1} = allLinkIDs{k}; %#ok<AGROW>
                    end
                end
            end

            if isempty(nodeIDs)
                return
            end

            % Prompt for template name and metadata
            fig = ancestor(obj.canvas.ax, 'figure');
            answer = inputdlg({'Template Name:', 'Description:', 'Category:'}, ...
                'Save as Template', 1, {'', '', 'Custom'});
            if isempty(answer)
                return
            end

            meta = struct('name', answer{1}, 'description', answer{2}, ...
                'author', '', 'category', answer{3});

            % All boundary nodes become interface ports
            interfaceNodeIDs = {};
            for k = 1:numel(nodeIDs)
                node = net.getNode(nodeIDs{k});
                if node.isBoundary
                    interfaceNodeIDs{end+1} = nodeIDs{k}; %#ok<AGROW>
                end
            end

            tm = TemplateManager();
            tm.saveTemplate(net, nodeIDs, linkIDs, interfaceNodeIDs, meta);
        end
```

- [ ] **Step 3: Implement saveToAdvisor method**

```matlab
        function saveToAdvisor(obj, elementID)
            net = obj.canvas.network;

            % Find component on this element
            comp = [];
            try
                lnk = net.getLink(elementID);
                comp = lnk.component;
            catch
                % Try finding via node's connected links
                try
                    node = net.getNode(elementID);
                    for j = 1:numel(node.connectedLinkIDs)
                        l = net.getLink(char(node.connectedLinkIDs(j)));
                        if ~isempty(l.component)
                            comp = l.component;
                            break
                        end
                    end
                catch
                end
            end

            if isempty(comp)
                return
            end

            % Prompt for keywords
            answer = inputdlg({'Keywords (comma-separated):', 'Description:', 'Notes:'}, ...
                'Save to Component Advisor', 1, ...
                {'', comp.type, ''});
            if isempty(answer)
                return
            end

            keywords = strtrim(strsplit(answer{1}, ','));

            entry.keywords    = keywords;
            entry.component   = comp.type;
            entry.presets     = comp.geometry;
            entry.description = answer{2};
            entry.notes       = answer{3};
            entry.category    = comp.category;

            advisor = ComponentAdvisor();
            advisor.addEntry(entry);
            advisor.saveToFile();
        end
```

- [ ] **Step 4: Verify right-click menu works**

Place 2+ components on canvas, select them, right-click → "Save as Template..." should open input dialog.

- [ ] **Step 5: Commit**

```bash
git add gui/MultiTool.m
git commit -m "feat: add right-click Save as Template and Save to Advisor from canvas"
```

---

## Phase 6: Quick Pipe Run Tool

### Task 18: QuickPipeRunTool Class

**Files:**
- Create: `gui/QuickPipeRunTool.m`
- Modify: `gui/FlowBenchApp.m` (toolbar button + registration)

- [ ] **Step 1: Create QuickPipeRunTool**

Create `gui/QuickPipeRunTool.m`:

```matlab
classdef QuickPipeRunTool < handle
    % QuickPipeRunTool  Click-click pipe creation with sticky pipe size.
    %
    %   tool = QuickPipeRunTool(canvasHandle);
    %   tool.onMouseDown(worldPos, button, modifiers);

    properties
        canvas                          % NetworkCanvas handle
        mode    (1,:) char = 'idle'     % 'idle', 'waitingForEnd'
    end

    properties (Access = private)
        startNodeID     (1,:) char = ''
        rubberBandLine                  % Graphics line handle

        % Sticky defaults
        nominalSize     (1,1) double = 2
        schedule        (1,:) char = '40'
        material        (1,:) char = 'Carbon Steel'
        canvasScale     (1,1) double = 1.0  % grid units to meters

        % Inline panel
        inlinePanel                     % uipanel handle
        inlineLengthField               % uieditfield
        inlineSizeDropdown
        inlineScheduleDropdown
    end

    methods
        function obj = QuickPipeRunTool(canvasHandle)
            obj.canvas = canvasHandle;
        end

        function onMouseDown(obj, worldPos, button, ~)
            if ~strcmp(button, 'normal')
                return
            end

            net = obj.canvas.network;
            if isempty(net) || ~isvalid(net)
                return
            end

            % Find nearest node/port
            nodeID = obj.findNodeAt(worldPos);

            switch obj.mode
                case 'idle'
                    if ~isempty(nodeID)
                        obj.startNodeID = nodeID;
                        obj.mode = 'waitingForEnd';
                        obj.startRubberBand(worldPos);
                    end

                case 'waitingForEnd'
                    if ~isempty(nodeID) && ~strcmp(nodeID, obj.startNodeID)
                        obj.clearRubberBand();
                        obj.showInlinePanel(worldPos, nodeID);
                    elseif isempty(nodeID)
                        % Clicked empty space: cancel
                        obj.cancel();
                    end
            end
        end

        function onMouseMove(obj, worldPos)
            if strcmp(obj.mode, 'waitingForEnd') && ...
                    ~isempty(obj.rubberBandLine) && isvalid(obj.rubberBandLine)
                node = obj.canvas.network.getNode(obj.startNodeID);
                obj.rubberBandLine.XData = [node.position(1), worldPos(1)];
                obj.rubberBandLine.YData = [node.position(2), worldPos(2)];
            end
        end

        function onMouseUp(~, ~)
            % No-op for this tool
        end

        function onKeyPress(obj, key)
            if strcmp(key, 'escape')
                obj.cancel();
            end
        end

        function cancel(obj)
            obj.clearRubberBand();
            obj.clearInlinePanel();
            obj.startNodeID = '';
            obj.mode = 'idle';
        end

        function activate(obj)
            obj.mode = 'idle';
        end

        function deactivate(obj)
            obj.cancel();
        end
    end

    methods (Access = private)
        function nodeID = findNodeAt(obj, worldPos)
            nodeID = '';
            net = obj.canvas.network;
            nodeIDs = net.getNodeIDs();
            for k = 1:numel(nodeIDs)
                node = net.getNode(nodeIDs{k});
                if norm(worldPos - node.position) < 0.3
                    nodeID = nodeIDs{k};
                    return
                end
            end
        end

        function startRubberBand(obj, worldPos)
            ax = obj.canvas.ax;
            node = obj.canvas.network.getNode(obj.startNodeID);
            obj.rubberBandLine = line(ax, ...
                [node.position(1), worldPos(1)], ...
                [node.position(2), worldPos(2)], ...
                'Color', [0.2 0.6 0.2], 'LineWidth', 2, ...
                'LineStyle', '--', 'HitTest', 'off');
        end

        function clearRubberBand(obj)
            if ~isempty(obj.rubberBandLine) && isvalid(obj.rubberBandLine)
                delete(obj.rubberBandLine);
            end
            obj.rubberBandLine = [];
        end

        function showInlinePanel(obj, worldPos, endNodeID)
            fig = ancestor(obj.canvas.ax, 'figure');

            % Estimate pipe length from canvas distance
            startNode = obj.canvas.network.getNode(obj.startNodeID);
            endNode   = obj.canvas.network.getNode(endNodeID);
            estimatedLength = norm(endNode.position - startNode.position) * obj.canvasScale;

            % Create inline popup
            obj.clearInlinePanel();
            obj.inlinePanel = uipanel(fig, ...
                'Position', [200 200 320 180], ...
                'Title', 'Quick Pipe Run');

            gl = uigridlayout(obj.inlinePanel, ...
                'RowHeight', {25, 25, 25, 25, 30}, ...
                'ColumnWidth', {100, '1x'}, ...
                'Padding', [8 8 8 8], ...
                'RowSpacing', 4);

            % Nominal size
            uilabel(gl, 'Text', 'Nominal Size:');
            sizes = PipeScheduleDatabase.list();
            sizeStrs = arrayfun(@(s) sprintf('%.3g"', s), sizes, 'UniformOutput', false);
            obj.inlineSizeDropdown = uidropdown(gl, ...
                'Items', sizeStrs, 'ItemsData', sizes);
            if any(sizes == obj.nominalSize)
                obj.inlineSizeDropdown.Value = obj.nominalSize;
            end

            % Schedule
            uilabel(gl, 'Text', 'Schedule:');
            schedules = PipeScheduleDatabase.getSchedules(obj.nominalSize);
            obj.inlineScheduleDropdown = uidropdown(gl, ...
                'Items', schedules, 'ItemsData', schedules);
            if any(strcmp(schedules, obj.schedule))
                obj.inlineScheduleDropdown.Value = obj.schedule;
            end

            % Length
            uilabel(gl, 'Text', 'Length (m):');
            obj.inlineLengthField = uieditfield(gl, 'numeric', ...
                'Value', round(estimatedLength, 2), ...
                'Limits', [0.001 Inf]);

            % Material
            uilabel(gl, 'Text', 'Material:');
            materials = PipeScheduleDatabase.listMaterials();
            matDd = uidropdown(gl, 'Items', materials, 'Value', obj.material);

            % OK button
            uilabel(gl);  % spacer
            uibutton(gl, 'Text', 'Create Pipe', ...
                'ButtonPushedFcn', @(~,~) obj.createPipeRun(endNodeID, matDd));
        end

        function createPipeRun(obj, endNodeID, materialDropdown)
            % Read values
            nomSize  = obj.inlineSizeDropdown.Value;
            schedule = obj.inlineScheduleDropdown.Value;
            pipeLen  = obj.inlineLengthField.Value;
            material = materialDropdown.Value;

            % Update sticky defaults
            obj.nominalSize = nomSize;
            obj.schedule    = schedule;
            obj.material    = material;

            % Get pipe dimensions
            dims = PipeScheduleDatabase.getDimensions(nomSize, schedule);
            roughness = PipeScheduleDatabase.getRoughness(material);

            % Create the link
            net = obj.canvas.network;
            lnk = StandardLink(sprintf('Pipe %.3g" Sch %s', nomSize, schedule));
            lnk.nodeFromID = obj.startNodeID;
            lnk.nodeToID   = endNodeID;
            lnk.length     = pipeLen;
            if ~isempty(dims)
                lnk.diameter  = dims.ID_mm / 1000;
            end
            lnk.roughness = roughness;
            lnk.computeArea();
            net.addLink(lnk);

            % Cleanup and prepare for next segment (chaining)
            obj.clearInlinePanel();
            obj.startNodeID = endNodeID;
            obj.mode = 'waitingForEnd';

            % Start new rubber band from end node
            endNode = net.getNode(endNodeID);
            obj.startRubberBand(endNode.position);

            obj.canvas.refresh();
        end

        function clearInlinePanel(obj)
            if ~isempty(obj.inlinePanel) && isvalid(obj.inlinePanel)
                delete(obj.inlinePanel);
            end
            obj.inlinePanel = [];
        end
    end
end
```

- [ ] **Step 2: Register tool in FlowBenchApp toolbar**

In `gui/FlowBenchApp.m`, find where toolbar buttons are created. Add a Quick Pipe Run button after the existing tool buttons:

```matlab
            obj.toolbarHandles.tbPipeRun = uibutton(toolbarGrid, ...
                'Text', 'Pipe', ...
                'Tooltip', 'Quick Pipe Run (P)', ...
                'ButtonPushedFcn', @(~,~) obj.activatePipeRunTool());
```

Add the `pipeRunTool` property and activation method:

```matlab
    properties
        % ... existing ...
        pipeRunTool                     % QuickPipeRunTool handle
    end
```

```matlab
        function activatePipeRunTool(obj)
            if isempty(obj.pipeRunTool)
                obj.pipeRunTool = QuickPipeRunTool(obj.canvas);
            end
            obj.currentTool = 'piperun';
            obj.pipeRunTool.activate();
            obj.updateStatusBar('Quick Pipe Run: click two nodes to connect them.');
        end
```

Wire canvas events to route to the active tool (the existing canvas event routing should be extended to handle the piperun tool).

- [ ] **Step 3: Verify Quick Pipe Run works**

Place two BoundaryNodes on canvas. Switch to Pipe Run tool. Click first node, click second node. Inline panel appears with pipe size options. Click "Create Pipe" — link is created with correct diameter and length.

- [ ] **Step 4: Commit**

```bash
git add gui/QuickPipeRunTool.m gui/FlowBenchApp.m
git commit -m "feat: add QuickPipeRunTool with sticky defaults and inline pipe size panel"
```

---

## Phase 7: Polish

### Task 19: AdvisorEditorDialog

**Files:**
- Create: `gui/AdvisorEditorDialog.m`
- Modify: `gui/FlowBenchApp.m` (menu item)

- [ ] **Step 1: Create AdvisorEditorDialog**

Create `gui/AdvisorEditorDialog.m`:

```matlab
classdef AdvisorEditorDialog < handle
    % AdvisorEditorDialog  Table-based editor for component advisor entries.

    properties (Access = private)
        fig
        advisor         % ComponentAdvisor handle
        dataTable       % uitable handle
        searchTestField % uieditfield for test search
        searchResultLabel
    end

    methods
        function obj = AdvisorEditorDialog(advisor)
            obj.advisor = advisor;
            obj.buildUI();
            obj.populateTable();
        end
    end

    methods (Access = private)
        function buildUI(obj)
            obj.fig = uifigure('Name', 'Component Advisor Editor', ...
                'Position', [100 100 750 500]);

            gl = uigridlayout(obj.fig, ...
                'RowHeight', {30, '1x', 30, 35}, ...
                'ColumnWidth', {'1x'}, ...
                'Padding', [10 10 10 10], ...
                'RowSpacing', 5);

            % Test search bar
            searchGrid = uigridlayout(gl, ...
                'RowHeight', {25}, ...
                'ColumnWidth', {80, '1x', '1x'}, ...
                'Padding', [0 0 0 0]);
            searchGrid.Layout.Row = 1;
            uilabel(searchGrid, 'Text', 'Test Search:');
            obj.searchTestField = uieditfield(searchGrid, 'text', ...
                'Placeholder', 'Type a query to test matching...', ...
                'ValueChangedFcn', @(~,~) obj.onTestSearch());
            obj.searchResultLabel = uilabel(searchGrid, 'Text', '', ...
                'FontAngle', 'italic');

            % Data table
            obj.dataTable = uitable(gl, ...
                'ColumnName', {'Keywords', 'Component', 'Description', 'Category', 'Notes'}, ...
                'ColumnEditable', true(1, 5), ...
                'ColumnWidth', {200, 100, 200, 80, 120});
            obj.dataTable.Layout.Row = 2;

            % Action buttons
            btnGrid = uigridlayout(gl, ...
                'RowHeight', {25}, ...
                'ColumnWidth', {80, 80, 80, '1x'}, ...
                'Padding', [0 0 0 0]);
            btnGrid.Layout.Row = 3;
            uibutton(btnGrid, 'Text', 'Add Row', ...
                'ButtonPushedFcn', @(~,~) obj.addRow());
            uibutton(btnGrid, 'Text', 'Delete Row', ...
                'ButtonPushedFcn', @(~,~) obj.deleteRow());
            uibutton(btnGrid, 'Text', 'Duplicate', ...
                'ButtonPushedFcn', @(~,~) obj.duplicateRow());

            % Save/Close
            saveBtnGrid = uigridlayout(gl, ...
                'RowHeight', {30}, ...
                'ColumnWidth', {'1x', 80, 80}, ...
                'Padding', [0 0 0 0]);
            saveBtnGrid.Layout.Row = 4;
            uilabel(saveBtnGrid);
            uibutton(saveBtnGrid, 'Text', 'Save', ...
                'ButtonPushedFcn', @(~,~) obj.onSave());
            uibutton(saveBtnGrid, 'Text', 'Close', ...
                'ButtonPushedFcn', @(~,~) delete(obj.fig));
        end

        function populateTable(obj)
            entries = obj.advisor.getAllEntries();
            n = numel(entries);
            data = cell(n, 5);
            for k = 1:n
                data{k, 1} = strjoin(entries(k).keywords, ', ');
                data{k, 2} = entries(k).component;
                data{k, 3} = entries(k).description;
                data{k, 4} = entries(k).category;
                data{k, 5} = entries(k).notes;
            end
            obj.dataTable.Data = data;
        end

        function addRow(obj)
            obj.dataTable.Data(end+1, :) = {'', '', '', '', ''};
        end

        function deleteRow(obj)
            data = obj.dataTable.Data;
            if size(data, 1) > 0
                data(end, :) = [];
                obj.dataTable.Data = data;
            end
        end

        function duplicateRow(obj)
            data = obj.dataTable.Data;
            if size(data, 1) > 0
                obj.dataTable.Data(end+1, :) = data(end, :);
            end
        end

        function onTestSearch(obj)
            query = obj.searchTestField.Value;
            if strlength(query) < 2
                obj.searchResultLabel.Text = '';
                return
            end
            hits = obj.advisor.search(query);
            if isempty(hits)
                obj.searchResultLabel.Text = 'No matches';
            else
                obj.searchResultLabel.Text = sprintf('Top match: [%s] %s', ...
                    hits(1).component, hits(1).description);
            end
        end

        function onSave(obj)
            data = obj.dataTable.Data;
            % Rebuild entries from table data
            entries = repmat(struct('keywords',{{}},'component','','presets',struct(),...
                'description','','notes','','category',''), size(data, 1), 1);
            for k = 1:size(data, 1)
                keywords = strtrim(strsplit(data{k, 1}, ','));
                entries(k).keywords    = keywords(~cellfun('isempty', keywords));
                entries(k).component   = data{k, 2};
                entries(k).description = data{k, 3};
                entries(k).category    = data{k, 4};
                entries(k).notes       = data{k, 5};
                entries(k).presets     = struct();
            end

            % Write to JSON
            jsonPath = fullfile(fileparts(fileparts(mfilename('fullpath'))), ...
                'data', 'component_advisor.json');
            jsonStr = jsonencode(entries);
            fid = fopen(jsonPath, 'w');
            fwrite(fid, jsonStr);
            fclose(fid);

            % Reload advisor
            obj.advisor.reload();

            uialert(obj.fig, 'Advisor library saved and reloaded.', 'Saved', 'Icon', 'success');
        end
    end
end
```

- [ ] **Step 2: Add menu item in FlowBenchApp**

In `FlowBenchApp.m`, in the Model menu building section, add:

```matlab
            uimenu(obj.menuHandles.mModel, 'Text', 'Component Advisor', ...
                'Separator', 'on');
            uimenu(obj.menuHandles.mModel, 'Text', '  Edit Library...', ...
                'MenuSelectedFcn', @(~,~) obj.openAdvisorEditor());
            uimenu(obj.menuHandles.mModel, 'Text', '  Reload Library', ...
                'MenuSelectedFcn', @(~,~) obj.reloadAdvisorLibrary());
```

And the methods:

```matlab
        function openAdvisorEditor(obj)
            advisor = ComponentAdvisor();
            AdvisorEditorDialog(advisor);
        end

        function reloadAdvisorLibrary(~)
            advisor = ComponentAdvisor();
            advisor.reload();
        end
```

- [ ] **Step 3: Verify editor opens and saves**

Launch FlowBench → Model → Component Advisor → Edit Library... Table shows all entries. Edit a keyword, click Save, close and reopen — change persists.

- [ ] **Step 4: Commit**

```bash
git add gui/AdvisorEditorDialog.m gui/FlowBenchApp.m
git commit -m "feat: add AdvisorEditorDialog and menu integration"
```

---

### Task 20: Preferences Integration

**Files:**
- Modify: `gui/PreferencesDialog.m`

- [ ] **Step 1: Add Wizard tab to PreferencesDialog**

In `gui/PreferencesDialog.m`, add a new tab to the tab group for Wizard settings:

```matlab
        function buildWizardTab(obj)
            tab = uitab(obj.tabGroup, 'Title', 'Wizard');
            yPos = 420;

            % Auto-open wizard on placement
            uilabel(tab, 'Text', 'Open wizard on component placement:', ...
                'Position', [20 yPos 250 22]);
            obj.wizardAutoOpen = uicheckbox(tab, ...
                'Text', '', 'Value', true, ...
                'Position', [280 yPos 30 22]);
            yPos = yPos - 40;

            % Curiosities toggle
            uilabel(tab, 'Text', 'Show Tasha''s Curiosities:', ...
                'Position', [20 yPos 250 22]);
            obj.curiositiesToggle = uicheckbox(tab, ...
                'Text', '', 'Value', true, ...
                'Position', [280 yPos 30 22]);
            yPos = yPos - 40;

            % AI Backend
            uilabel(tab, 'Text', 'AI Backend:', ...
                'Position', [20 yPos 250 22]);
            obj.aiBackendDropdown = uidropdown(tab, ...
                'Items', {'None (TF-IDF only)', 'Ollama (local)', 'Azure OpenAI'}, ...
                'ItemsData', {'none', 'ollama', 'azure'}, ...
                'Value', 'none', ...
                'Position', [280 yPos 180 22]);
            yPos = yPos - 40;

            % Azure endpoint
            uilabel(tab, 'Text', 'Azure Endpoint URL:', ...
                'Position', [20 yPos 250 22]);
            obj.azureEndpointField = uieditfield(tab, 'text', ...
                'Position', [280 yPos 180 22]);
            yPos = yPos - 40;

            % Azure API Key
            uilabel(tab, 'Text', 'Azure API Key:', ...
                'Position', [20 yPos 250 22]);
            obj.azureApiKeyField = uieditfield(tab, 'text', ...
                'Position', [280 yPos 180 22]);
            yPos = yPos - 40;

            % Template folder
            uilabel(tab, 'Text', 'Template Library Folder:', ...
                'Position', [20 yPos 250 22]);
            obj.templateFolderField = uieditfield(tab, 'text', ...
                'Position', [280 yPos 140 22]);
            uibutton(tab, 'Text', '...', ...
                'Position', [425 yPos 35 22], ...
                'ButtonPushedFcn', @(~,~) obj.browseTemplateFolder());
            yPos = yPos - 40;

            % Canvas scale
            uilabel(tab, 'Text', 'Canvas Scale (grid units → meters):', ...
                'Position', [20 yPos 250 22]);
            obj.canvasScaleField = uieditfield(tab, 'numeric', ...
                'Value', 1.0, ...
                'Position', [280 yPos 80 22]);
        end

        function browseTemplateFolder(obj)
            folder = uigetdir('', 'Select Template Library Folder');
            if folder ~= 0
                obj.templateFolderField.Value = folder;
            end
        end
```

Call `obj.buildWizardTab()` in the constructor after existing tabs. Add the widget properties to the class.

- [ ] **Step 2: Wire preferences to save/load**

The existing PreferencesDialog likely has an `onOK` or `applyChanges` method. Add saving of the new wizard preferences there. Use `setpref`/`getpref` for persistence:

```matlab
            % In applyChanges or onOK:
            setpref('FlowBench', 'wizardAutoOpen', obj.wizardAutoOpen.Value);
            setpref('FlowBench', 'curiositiesEnabled', obj.curiositiesToggle.Value);
            setpref('FlowBench', 'aiBackend', obj.aiBackendDropdown.Value);
            setpref('FlowBench', 'azureEndpoint', obj.azureEndpointField.Value);
            setpref('FlowBench', 'azureApiKey', obj.azureApiKeyField.Value);
            setpref('FlowBench', 'templateFolder', obj.templateFolderField.Value);
            setpref('FlowBench', 'canvasScale', obj.canvasScaleField.Value);
```

And load saved values on dialog open:

```matlab
            if ispref('FlowBench', 'wizardAutoOpen')
                obj.wizardAutoOpen.Value = getpref('FlowBench', 'wizardAutoOpen');
            end
            % ... etc for each preference
```

- [ ] **Step 3: Verify preferences persist**

Open Preferences → Wizard tab. Change AI backend to "Ollama". Click OK. Reopen Preferences — Ollama should still be selected.

- [ ] **Step 4: Commit**

```bash
git add gui/PreferencesDialog.m
git commit -m "feat: add Wizard preferences tab (auto-open, curiosities, AI backend, template folder)"
```

---

That completes the implementation plan covering all 7 phases and 29 spec items. Each task is self-contained with tests, implementation code, verification steps, and commits.
