# FlowBench — Future Improvements Log

Items logged for future design and implementation. Each item here is a candidate for a full brainstorm → spec → plan cycle when prioritized.

---

## 1. Uncertainty Quantification (UQ)

**Problem:** Engineers never know exact values for roughness, K-factors, loss coefficients, or boundary conditions. Results presented as single numbers give a false sense of precision.

**Envisioned scope:**
- **Monte Carlo propagation**: Assign probability distributions (normal, uniform, triangular) to any component parameter (diameter, roughness, K-factor, Cv, boundary P/T). Run N solver evaluations with randomly sampled parameter sets. Report confidence intervals on all outputs (pressure, temperature, flow rate, velocity).
- **Sensitivity analysis (tornado plots)**: Vary each uncertain parameter independently while holding others at nominal. Rank parameters by their influence on key outputs. Display as tornado/spider diagram.
- **Latin Hypercube Sampling (LHS)**: More efficient than pure Monte Carlo. Generate N samples that evenly cover the parameter space. MATLAB's `lhsdesign` (Statistics and Machine Learning Toolbox, which the team has) makes this straightforward.
- **Output**: Histograms with confidence bands on each result, tornado chart per output, exportable uncertainty report.

**Why it matters:** Feasibility studies need to answer "could this work?" not "what is the exact number?". UQ turns FlowBench from a point-estimate tool into a risk-assessment tool.

**Dependencies:** Requires the existing SteadySolver to be callable N times in a loop. No solver changes needed — just a wrapper that varies inputs, collects outputs, and does statistics.

**Estimated effort:** Medium. Core loop is simple; the UI for specifying distributions and displaying results is the main work.

---

## 2. ML Vision Designer — Automatic Model Generation from Diagrams

**Problem:** Engineers have P&IDs, technical drawings, or photos of piping systems. Manually recreating these in FlowBench is slow and error-prone. Automating this translation would dramatically reduce model-building time.

**Envisioned scope:**

### Phase A: Vision-LLM approach (quick win, no training needed)
- Send a photo/screenshot of a P&ID or schematic to Azure OpenAI (GPT-5.4 vision, already approved for Copilot Enterprise)
- Structured prompt asks the model to identify: component types, connectivity, approximate dimensions from annotations
- Parse response into FlowBench intermediate JSON format
- Generate FlowBench network from JSON
- Engineer reviews and adjusts before solving
- **This works today** with the existing Azure OpenAI integration planned for Phase 4 of the wizard

### Phase B: Dedicated P&ID symbol detector (higher accuracy, offline)
- Train a YOLOv8 object detector on P&ID symbols (ISO 10628 / ISA 5.1)
- **Synthetic training data loop**: FlowBench renders its own components as P&ID-style symbols → generates thousands of labeled training diagrams → trains detector → recognizes real P&IDs
- Topology extraction via Hough line detection between detected symbols
- OCR for dimension annotations (pipe sizes, flow labels)
- Export as ONNX, load in MATLAB via Deep Learning Toolbox (team would need to acquire this toolbox, or run inference via Python/Ollama sidecar)

### Phase C: 3D CAD import (computational geometry)
- Parse STEP files via Python (OpenCASCADE/cadquery) as a preprocessing step
- Extract medial axis of flow passages → 1D network topology
- Sample cross-sections for diameter estimation
- Classify geometric features (bends, tees, area changes) by curvature and branching
- Output FlowBench JSON intermediate format

**Recommended execution order:** A → B → C. Phase A is a lightweight extension of the LLM backend. Phase B requires ML training infrastructure. Phase C is the most ambitious.

**Dependencies:** Phase A requires LLMClient (Phase 4 of current plan). Phase B requires training data pipeline and either Deep Learning Toolbox or Python sidecar. Phase C requires Python preprocessing.

**Estimated effort:** Phase A = low (days). Phase B = high (weeks of ML work). Phase C = high (weeks of geometry work).

---

## Items Explicitly Out of Scope

The following were considered and intentionally excluded because they automate the parts of model-building that engineers enjoy or that require human judgment:

- **Automated pipe routing / layout optimization** — Engineers want control over topology
- **Automated boundary condition selection** — Requires process knowledge
- **Automated solver parameter tuning** — Engineers learn from iteration
- **Web/cloud version** — Team works locally; MATLAB licensing model doesn't suit web deployment well
- **Real-time digital twin / sensor integration** — Out of current use case (feasibility studies, not operations)
- **Standards compliance checking** — Would be nice but is a separate product-level effort
- **FMI/FMU co-simulation export** — Not needed for current team workflow
