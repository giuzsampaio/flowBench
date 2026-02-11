# Macroflow Comparison Data

This directory stores reference data exported from Macroflow for comparison
against flowBench solver results.

## Directory Structure

Each comparison case should be placed in its own subdirectory:

```
macroflow_data/
    case_name_1/
        network_definition.m
        macroflow_results.csv   (or macroflow_results.mat)
    case_name_2/
        network_definition.m
        macroflow_results.csv
    ...
```

## Required Files

### 1. `network_definition.m`

A MATLAB function that builds and returns a `FlowNetwork` object using
flowBench classes.  The network topology should match the Macroflow model
as closely as possible.

**Template:**

```matlab
function net = network_definition()
    net = FlowNetwork();
    net.fluid = FluidDatabase.get('Air');

    % --- Nodes ---
    n1 = FlowNode('N1');
    n1.isBoundary = true;
    n1.boundaryP  = 101325;
    n1.boundaryT  = 300;
    n1.pressure   = 101325;
    n1.temperature = 300;
    net.addNode(n1);

    n2 = FlowNode('N2');
    n2.pressure    = 101325;
    n2.temperature = 300;
    net.addNode(n2);

    % ... add more nodes ...

    % --- Links ---
    L1 = StandardLink('Pipe1');
    L1.diameter  = 0.05;
    L1.length    = 2.0;
    L1.roughness = 1.5e-6;
    net.addLink(L1);
    net.connectPorts(L1.id, n1.id, n2.id);

    % ... add more links and components ...
end
```

### 2. `macroflow_results.csv`

A comma-separated file containing reference results from Macroflow.

**Format:**

```
ElementType,ElementName,Property,Value,Unit
Node,N1,Pressure,101325,Pa
Node,N1,Temperature,300,K
Node,N2,Pressure,101200,Pa
Node,N2,Temperature,300,K
Link,Pipe1,MassFlowRate,0.05,kg/s
Link,Pipe1,PressureDrop,125,Pa
Link,Pipe1,Velocity,3.5,m/s
```

**Column descriptions:**

| Column       | Description                                            |
|--------------|--------------------------------------------------------|
| ElementType  | `Node` or `Link`                                      |
| ElementName  | Name matching the flowBench node/link name             |
| Property     | One of: `Pressure`, `Temperature`, `MassFlowRate`,    |
|              | `PressureDrop`, `Velocity`, `ReynoldsNumber`           |
| Value        | Numeric value in SI units                              |
| Unit         | Unit string (informational, not parsed)                |

### Alternative: `macroflow_results.mat`

Instead of CSV, you can provide a `.mat` file containing a struct variable
named `macroflow` with fields:

```matlab
macroflow.nodes.N1.Pressure = 101325;
macroflow.nodes.N1.Temperature = 300;
macroflow.links.Pipe1.MassFlowRate = 0.05;
macroflow.links.Pipe1.PressureDrop = 125;
macroflow.links.Pipe1.Velocity = 3.5;
```

## Naming Convention

- **Node names** in the CSV/MAT file must match the names assigned to
  FlowNode objects in `network_definition.m` via `FlowNode('Name')`.
- **Link names** must match the names assigned to FlowLink objects via
  `StandardLink('Name')` or similar.
- Names are matched case-insensitively with MATLAB `makeValidName` applied.

## Running Comparisons

```matlab
% Compare a single case:
results = compare_to_macroflow('case_name_1');

% Compare all cases:
results = compare_to_macroflow('all');

% Generate an HTML report:
generate_comparison_report(results, 'report.html');
```

## Tolerance

The default relative error tolerance for PASS/FAIL is 5%.  Properties with
errors exceeding this threshold are flagged as FAIL and listed in the
report's recommendations section.

## Example: Adding a New Case

1. Export results from Macroflow for your model.
2. Create `macroflow_data/my_model/`.
3. Write `network_definition.m` building the equivalent flowBench network.
4. Save Macroflow results as `macroflow_results.csv`.
5. Run `compare_to_macroflow('my_model')` to verify.
