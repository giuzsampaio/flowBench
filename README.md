# flowBench

**MATLAB Flow Network Simulator** — model flow systems as networks of interconnected components and solve conservation equations (mass, momentum, energy) using pressure-correction with Newton-Raphson linearization.

> Steady and unsteady, incompressible through compressible (up to sonic), with full heat transfer support.

---

## Table of Contents

1. [Quick Start](#quick-start)
2. [Requirements](#requirements)
3. [Installation](#installation)
4. [Project Structure](#project-structure)
5. [Usage](#usage)
6. [GitHub Workflow](#github-workflow)
7. [Comparing Results to Macroflow](#comparing-results-to-macroflow)
8. [Tuning flowBench](#tuning-flowbench)
9. [Versioning & Releases](#versioning--releases)
10. [Contributing](#contributing)
11. [License](#license)

---

## Quick Start

```matlab
% In MATLAB, navigate to the flowBench folder, then:
launchFlowBench
```

This adds all paths and opens the GUI. You can also use flowBench programmatically:

```matlab
setupPaths;

% Create a simple network
net = FlowNetwork();
net.fluid = FluidDatabase.get('Air');
net.ambientP = 101325;  % Pa
net.ambientT = 300;     % K

% Add boundary nodes
n1 = FlowNode(); n1.isBoundary = true; n1.boundaryP = 101325; n1.boundaryT = 300;
n2 = FlowNode(); n2.isBoundary = true; n2.boundaryP = 101000; n2.boundaryT = 300;
net.addNode(n1); net.addNode(n2);

% Add a pipe link with a bend component
bend = Bend('angle', 90, 'radiusRatio', 1.5, 'diameter', 0.05);
link = StandardLink();
link.nodeFromID = n1.id; link.nodeToID = n2.id;
link.component = bend;
net.addLink(link);

% Solve
solver = SteadySolver(net);
solver.solve();

% View results
fprintf('Mass flow rate: %.4f kg/s\n', link.massFlowRate);
```

---

## Requirements

- **MATLAB R2020b or newer** (uses UIFigure, handle classes)
- Recommended toolboxes (optional, for extended features):
  - Optimization Toolbox (enhanced solver convergence)
  - Curve Fitting Toolbox (correlation fitting)

---

## Installation

### Option A: Clone from GitHub

```bash
git clone https://github.com/giuzsampaio/flowBench.git
cd flowBench
```

Then in MATLAB:
```matlab
cd('path/to/flowBench')
launchFlowBench
```

### Option B: Download ZIP

1. Go to [Releases](https://github.com/giuzsampaio/flowBench/releases)
2. Download the latest `.zip`
3. Extract to your desired location
4. Open MATLAB, navigate to the extracted folder
5. Run `launchFlowBench`

---

## Project Structure

```
flowBench/
├── launchFlowBench.m           % Entry point — adds paths & launches GUI
├── setupPaths.m                % Path setup utility (no GUI)
├── VERSION                     % Current version (semver)
├── CHANGELOG.md                % Version history
├── README.md                   % This file
│
├── core/                       % Core data model
│   ├── FlowNetwork.m          % Network graph manager
│   ├── FlowNode.m             % Junction nodes
│   ├── FlowLink.m             % Link base class
│   ├── StandardLink.m         % Pipe/duct with friction
│   ├── ZeroResistanceLink.m   % Logical connection
│   ├── UserDefinedLink.m      % Custom dP correlation
│   ├── CardPassageLink.m      % PCB card passage
│   ├── SpecifiedFlowLink.m    % Fixed mass flow rate
│   ├── Correlation.m          % Formula or X-Y table
│   └── UnitSystem.m           % Unit conversion
│
├── components/                 % Component library (~30 components)
│   ├── ComponentBase.m        % Abstract base class
│   ├── Bend.m, Coil.m, AreaChange.m, Orifice.m, ...
│   ├── Fan.m, Pump.m, VacuumPump.m
│   ├── Tee.m, Cross.m, WyeSymmetric.m, WyeAsymmetric.m
│   └── BoundaryNode.m, GenericResistance.m, GenericNode.m
│
├── fluids/                     % Fluid property system
│   ├── Fluid.m                % Base class
│   ├── IdealGas.m, RealGas.m, IncompressibleLiquid.m
│   └── FluidDatabase.m        % Library of 50+ fluids
│
├── solver/                     % Solver engine
│   ├── SolverSettings.m       % Configuration
│   ├── SteadySolver.m         % Steady-state driver
│   ├── UnsteadySolver.m       % Transient driver
│   ├── PressureCorrection.m   % SIMPLE-type algorithm
│   ├── MomentumEquation.m     % Link momentum balance
│   ├── EnergyEquation.m       % Enthalpy transport
│   ├── CompressibleFlow.m     % Isentropic/Fanno/Rayleigh
│   └── NetworkChecker.m       % Pre-solve validation
│
├── gui/                        % Programmatic UIFigure GUI
│   ├── FlowBenchApp.m         % Main window + menus
│   ├── NetworkCanvas.m        % Interactive workspace
│   ├── ComponentToolbox.m     % Left-side component palette
│   ├── PropertyDialog.m       % Component property editor
│   ├── MultiTool.m            % Select/move/connect tool
│   ├── ResultsProbe.m         % Click-to-inspect results
│   ├── SolverDialog.m         % Run configuration
│   ├── ...Dialog.m            % Various configuration dialogs
│   ├── UndoRedoManager.m      % 10-level undo/redo
│   └── icons/                  % Component icon PNGs
│
├── postprocessing/             % Results visualization
│   ├── PlotManager.m          % X-Y and bar charts
│   ├── ResultsTable.m         % Tabular results
│   ├── FlowAnimation.m        % Animated flow particles
│   └── ExportUtils.m          % Export images/CSV/clipboard
│
├── validation/                 % Comparison & tuning framework
│   ├── run_validation_suite.m % Run all validation cases
│   ├── compare_to_macroflow.m % Compare flowBench vs Macroflow
│   ├── generate_comparison_report.m
│   ├── tuning/
│   │   ├── TuningFramework.m  % Systematic parameter tuning
│   │   ├── apply_tuning.m     % Apply tuning parameters
│   │   └── tuning_log.json    % History of tuning changes
│   ├── cases/                  % Validation test cases
│   │   ├── series_pipe.m
│   │   ├── parallel_pipe.m
│   │   ├── fan_operating_point.m
│   │   ├── heat_exchanger_ntu.m
│   │   ├── compressible_nozzle.m
│   │   └── transient_tank.m
│   └── macroflow_data/         % Place Macroflow results here
│       └── README.md           % Instructions for data format
│
└── data/                       % Data files
    ├── fluid_properties.mat
    └── default_correlations.mat
```

---

## Usage

### GUI Mode

```matlab
launchFlowBench
```

1. **Build a network:** Select components from the left toolbox, click the canvas to place them
2. **Connect:** Drag between component ports to create flow links
3. **Configure:** Double-click components to set properties (geometry, correlations)
4. **Set conditions:** Model > Fluid Properties, Model > Ambient Conditions
5. **Solve:** Analyze > Check Network, then Analyze > Run
6. **Inspect:** Use the Results Probe tool or Analyze > Post Processing

### Script Mode

See `validation/cases/` for complete scripted examples.

### Saving & Loading

- Files are saved as `.mfp` (MATLAB `.mat` internally)
- File > Save / File > Open
- Export images: File > Export (bmp/gif/jpg/png/tif)
- Export tables: CSV or clipboard from post-processing windows

---

## GitHub Workflow

### Branching Strategy

```
main              ← stable releases only
├── develop       ← integration branch
│   ├── feature/* ← new features
│   ├── fix/*     ← bug fixes
│   └── tune/*    ← tuning adjustments from Macroflow comparison
```

### How to Transfer Files

**First-time setup (push to GitHub):**

```bash
cd flowBench
git remote add origin https://github.com/giuzsampaio/flowBench.git
git add -A
git commit -m "Initial release v0.1.0"
git push -u origin main
```

**Daily workflow:**

```bash
# Create a feature branch
git checkout -b feature/my-new-feature

# Make changes, then stage and commit
git add -A
git commit -m "Add new component: CustomValve"

# Push to GitHub
git push -u origin feature/my-new-feature

# Create a Pull Request on GitHub, review, then merge to develop/main
```

**Pulling updates on another machine:**

```bash
git clone https://github.com/giuzsampaio/flowBench.git
# or if already cloned:
git pull origin main
```

**Creating a release:**

```bash
# Update VERSION file and CHANGELOG.md, then:
git tag -a v0.2.0 -m "v0.2.0 — Macroflow-tuned correlations"
git push origin v0.2.0
```

Then on GitHub: go to Releases > Draft a new release > select the tag > paste changelog notes.

---

## Comparing Results to Macroflow

flowBench includes a built-in comparison framework to validate results against real Macroflow models.

### Step 1: Prepare Macroflow Data

Place your Macroflow result files in `validation/macroflow_data/`. Each case needs a `.mat` or `.csv` file with this structure:

```
macroflow_data/
├── case_name/
│   ├── macroflow_results.csv    % or .mat
│   ├── model_description.txt    % what the model represents
│   └── network_definition.m     % script to build equivalent flowBench network
```

**CSV format for `macroflow_results.csv`:**

```csv
type,name,property,value,unit
node,N1,pressure,101325,Pa
node,N1,temperature,300,K
node,N2,pressure,100800,Pa
link,L1,mass_flow_rate,0.0523,kg/s
link,L1,pressure_drop,525,Pa
link,L1,velocity,12.3,m/s
link,L1,reynolds,41200,
```

### Step 2: Build the Equivalent flowBench Network

Create `network_definition.m` in the case folder — a script that builds the same network in flowBench:

```matlab
function net = network_definition()
    net = FlowNetwork();
    net.fluid = FluidDatabase.get('Air');
    net.ambientP = 101325;
    net.ambientT = 300;
    % ... build nodes, links, components to match the Macroflow model
end
```

### Step 3: Run the Comparison

```matlab
setupPaths;

% Compare a single case
results = compare_to_macroflow('case_name');

% Or run all cases at once
results = compare_to_macroflow('all');

% Generate a full HTML/PDF report
generate_comparison_report(results, 'output/report.html');
```

### What You Get

The comparison produces:
- **Side-by-side table**: Each node/link property from both tools
- **Absolute and relative errors**: |flowBench - Macroflow| and percentage
- **Statistical summary**: Mean error, max error, RMS error per property type
- **Plots**: Scatter plots (flowBench vs Macroflow) with ideal 1:1 line
- **Pass/fail flags**: Configurable tolerance (default: 5% relative error)

### Example Output

```
=== Comparison Report: series_pipe ===
Property         | Macroflow  | flowBench  | Error (%) | Status
-----------------+------------+------------+-----------+-------
N1 pressure      | 101325 Pa  | 101325 Pa  |   0.00%   |  PASS
N2 pressure      | 100800 Pa  | 100812 Pa  |   0.01%   |  PASS
L1 mass_flow     | 0.0523 kg/s| 0.0519 kg/s|   0.77%   |  PASS
L1 pressure_drop | 525 Pa     | 513 Pa     |   2.29%   |  PASS

Overall: 4/4 PASS (tolerance: 5%)
RMS relative error: 1.21%
```

---

## Tuning flowBench

After comparing to Macroflow, you can systematically tune flowBench correlations to improve agreement.

### Tuning Workflow

```
1. Run comparison          →  identify largest discrepancies
2. Diagnose root cause     →  which component/correlation is off?
3. Adjust parameters       →  modify correlation coefficients
4. Re-run comparison       →  verify improvement
5. Log the change          →  automatic version tracking
```

### Using the Tuning Framework

```matlab
setupPaths;

% Load comparison results
results = compare_to_macroflow('all');

% Launch the tuning framework
tf = TuningFramework();

% View which components have the largest errors
tf.rankErrors(results);

% Adjust a specific component correlation
% Example: increase bend loss coefficient by 10%
tf.adjustParameter('Bend', 'K_factor_multiplier', 1.10, ...
    'reason', 'Macroflow case3 shows 10% higher bend losses');

% Apply tuning and re-run
tf.applyTuning();
new_results = compare_to_macroflow('all');

% Compare before/after
tf.compareResults(results, new_results);

% If satisfied, save the tuning
tf.saveTuning('v0.2.0-tuned');
```

### Tuning Log

Every tuning adjustment is automatically logged in `validation/tuning/tuning_log.json`:

```json
{
  "version": "0.2.0",
  "date": "2026-03-15",
  "adjustments": [
    {
      "component": "Bend",
      "parameter": "K_factor_multiplier",
      "old_value": 1.00,
      "new_value": 1.10,
      "reason": "Macroflow case3 shows 10% higher bend losses",
      "rms_error_before": 8.2,
      "rms_error_after": 3.1
    }
  ]
}
```

### Tuning Tips

- Tune **one parameter at a time** and re-run to isolate effects
- Start with the **largest errors** first
- Focus on **correlation multipliers** rather than rewriting formulas
- Use the `tune/*` branch prefix for tuning work
- Tag each tuning round as a version (e.g., `v0.1.0-tune1`)

---

## Versioning & Releases

flowBench follows [Semantic Versioning](https://semver.org/):

```
MAJOR.MINOR.PATCH

MAJOR  — breaking changes to file format or API
MINOR  — new components, features, or Macroflow tuning rounds
PATCH  — bug fixes, small correlation adjustments
```

### Release Checklist

1. Update `VERSION` file
2. Update `CHANGELOG.md` with all changes
3. Run validation suite: `run_validation_suite` (all tests must pass)
4. Run Macroflow comparison: `compare_to_macroflow('all')` (document results)
5. Commit and tag:
   ```bash
   git add -A
   git commit -m "Release v0.2.0"
   git tag -a v0.2.0 -m "v0.2.0 — description"
   git push origin main --tags
   ```
6. On GitHub: create Release from tag, attach changelog, attach comparison report

### Version History

See [CHANGELOG.md](CHANGELOG.md) for full history.

---

## Contributing

1. Fork the repository
2. Create a feature branch: `git checkout -b feature/my-feature`
3. Make your changes
4. Run the validation suite: `run_validation_suite`
5. Commit with a descriptive message
6. Push and create a Pull Request

### Code Style

- MATLAB classes: PascalCase (e.g., `FlowNetwork`)
- Functions/methods: camelCase (e.g., `addNode`)
- Properties: camelCase (e.g., `massFlowRate`)
- Constants: UPPER_CASE (e.g., `MAX_ITERATIONS`)
- One class per file, filename matches class name

---

## License

MIT License — see [LICENSE](LICENSE)
