# FlowBench Enhancement: Smart Component Wizard & Rapid Assembly

**Date:** 2026-04-08  
**Status:** Approved  
**Audience:** Industrial piping team (20-100 component models)  
**Problems addressed:** (1) Engineers don't know what parameters to use, (2) Building models from scratch is slow

---

## 1. Overview

Two complementary improvement directions for FlowBench:

1. **Smart Component Wizard ("Tasha")** -- An AI-assisted guided wizard that helps engineers pick the right component, auto-fills parameters from pipe schedule tables and manufacturer catalogs, and makes the experience approachable with a chibi wizard character and optional engineering fun facts.

2. **Template Library & Rapid Assembly** -- Reusable sub-network templates, a shared team library, and a Quick Pipe Run tool for fast model construction.

---

## 2. Smart Component Wizard

### 2.1 Wizard Flow

The wizard is a modal dialog that opens when a component is placed on the canvas (configurable in Preferences; can be disabled for experienced users). It can also be invoked from PropertyDialog via a "Setup Wizard" button.

**Steps:**

1. **"What is this?"** -- Component Advisor. Search or browse to find the right FlowBench component type. Pre-fills component parameters from the advisor database.
2. **"What size?"** -- Pipe Schedule selector. Pick nominal size, schedule, and material. Auto-fills diameter, wall thickness, roughness.
3. **"Which product?"** -- Manufacturer Catalog (optional). Pick vendor, model, size to import Cv tables, pump curves, fan curves, or HX ratings.
4. **Review & Confirm** -- All fields shown in an editable summary. OK to accept, or edit any field before closing.

Each step is skippable. The wizard remembers which steps the user tends to skip and collapses them after a few skips.

### 2.2 Tasha -- The Wizard Character

**Visual design:**
- Chibi-style wizard: big head, small body, oversized pointy hat, staff that doubles as a pipe wrench
- Sits in the bottom-left corner of the wizard dialog (~120x160 px)
- 6-8 PNG sprite poses: neutral, thinking, excited, pointing, waving, thumbs-up
- Art style: flat vector, clean lines, warm palette (purple hat, blue robes with pipe/valve embroidery, copper staff)
- Stored in `gui/assets/tasha/`

**Speech bubble:**
- Positioned next to Tasha, comic-book style
- Shows contextual guidance per wizard step (e.g., "This looks like a Schedule 40 pipe -- I've pre-filled the diameter for you!")
- Also shows fun facts when the curiosities toggle is on

**Fun facts system ("Tasha's Cauldron of Knowledge"):**
- Toggle button in wizard footer: cauldron icon labeled "Curiosities" (on by default for new installations to introduce the feature; engineers toggle it off once they've seen enough, and it stays off)
- When on, each wizard step shows a randomly selected fun fact in the speech bubble
- Facts are 2-4 sentences about fluid mechanics, heat transfer, thermodynamics, or the scientists behind the equations
- Random selection without repeats until the pool is exhausted, then reshuffles
- 80-100 facts stored in `data/tasha_facts.json`
- Facts are categorized in the JSON for potential future use, but the wizard does not filter by category -- purely random selection
- **Categories and approximate distribution:**
  - `engineering` (~50%) -- fluid mechanics, heat transfer, thermodynamics, scientist stories
  - `funny` (~20%) -- relatable humor about engineering life, coffee, meetings, units
  - `random_trivia` (~20%) -- surprising real-world facts unrelated to engineering
  - `edgy` (~10%) -- playful roasts and cheeky observations; kept rare so they land as surprises

**Example engineering facts:**

> "Osborne Reynolds never actually drew the famous 'Reynolds number' diagram. His 1883 experiment used dye injection in glass tubes at the University of Manchester -- he described the transition from smooth to chaotic flow, but the dimensionless number bearing his name was formalized by Arnold Sommerfeld in 1908, 25 years later."

> "The Darcy-Weisbach equation has a confusing attribution. Henry Darcy (1803-1858) studied pipe flow in Dijon's water supply, and Julius Weisbach (1806-1871) formulated the head loss equation independently. Neither met the other. Darcy died before completing his masterwork -- his student Henri Bazin finished the book."

> "Lewis Fry Richardson, who pioneered numerical weather prediction in 1922, estimated that 64,000 humans with mechanical calculators working in a giant stadium could predict weather in real-time. He called it a 'forecast factory.' He was also a Quaker pacifist who quit his meteorology post when it was absorbed by the military."

> "Ludwig Prandtl was so shy that his future father-in-law (August Foppl, also a famous professor) had to propose marriage on Prandtl's behalf -- to his own daughter. The Prandtl number is exactly 1 for a hypothetical fluid where momentum and heat diffuse at the same rate."

> "Liquid helium-4 below 2.17 K becomes a superfluid with zero viscosity. It can climb the walls of its container and escape. If you stirred a cup of superfluid helium, it would spin forever."

> "Henri Pitot invented the Pitot tube in 1732 to measure the flow of the Seine river in Paris. He proved that the prevailing theory of the time -- that water flows faster at the bottom of a river -- was completely wrong."

**Example funny facts:**

> "Research suggests that replacing your morning coffee with green tea can reduce your overall happiness by up to 20%. Tasha does not endorse this lifestyle change."

> "The International Bureau of Weights and Measures quietly redefined the kilogram in 2019 because the original platinum-iridium cylinder in Paris had been gaining weight. Even fundamental constants have scope creep."

> "An engineer, a physicist, and a mathematician were each asked to fence off the largest area with the least fence. The engineer made a circular fence. The physicist made a long straight line and declared 'I assume the fence is infinite.' The mathematician made a tiny fence around himself and said 'I define myself to be on the outside.'"

> "If you've ever wondered whether your CFD mesh is fine enough, remember: the global weather model runs on a 9 km grid and still can't tell you if it'll rain on your barbecue this Saturday."

**Example random trivia facts:**

> "The rarest naturally occurring element on Earth is astatine. At any given moment, the entire Earth's crust contains roughly 0.07 grams (~7 x 10^-2 g) of it. It decays so fast that no one has ever seen it with the naked eye."

> "Honey does not spoil. Archaeologists have found 3,000-year-old honey in Egyptian tombs that was still perfectly edible. Its low moisture content and acidic pH make it hostile to bacteria."

> "A single bolt of lightning contains enough energy to toast about 100,000 slices of bread. Unfortunately, the delivery method remains impractical."

> "Octopuses have three hearts, blue blood, and can edit their own RNA on the fly -- something no other animal is known to do. They are, arguably, better engineered than most of what comes through this wizard."

**Example edgy facts (rare -- ~1 in 10):**

> "The Great Pyramid of Giza contains roughly 2.3 million stone blocks totaling 6.1 million tonnes. You could rebuild about 20 PSV Eindhoven stadiums with that material. Not that it matters -- the Netherlands still has 0 World Cup titles. ;D"

> "The imperial unit system is used by exactly three countries: the United States, Liberia, and Myanmar. In related news, the Mars Climate Orbiter crashed in 1999 because one team used metric and the other used imperial. NASA does not think this is funny."

> "The average mechanical engineering textbook weighs 1.8 kg and costs approximately 180 euros. That's 100 euros per kilogram -- roughly the same price as high-grade saffron, and about as enjoyable to consume."

Toggle state persists in user preferences across sessions.

### 2.3 Component Advisor

**Purpose:** Maps plain-English descriptions of physical items to FlowBench component types with pre-filled parameters.

**Data:** `data/component_advisor.json` -- ~150 entries at launch.

**Entry structure:**
```json
{
  "keywords": ["90 degree elbow", "90 elbow", "90° elbow", "long radius elbow", "LR elbow"],
  "component": "Bend",
  "presets": {"angle": 90, "bendType": "smooth", "rOverD": 1.5},
  "description": "Standard long-radius 90° pipe bend (r/D = 1.5)",
  "notes": "For short-radius use r/D = 1.0. For mitre bends, select 'mitre' type."
}
```

**Search:**
- TF-IDF + cosine similarity fuzzy matching (pure MATLAB, no toolbox dependency)
- Tolerates typos, abbreviations, partial matches
- Top 5 results shown, ranked by match quality
- Each result: icon + component name + description + notes

**Browsable fallback:**
- Tree view organized by physical function: Pipe fittings, Valves, Flow measurement, Heat transfer, Rotating equipment, Filters/strainers, Boundaries

**Editing -- three access points:**

1. **In-app editor** (Menu: Model → Component Advisor → Edit Library...)
   - Table-based dialog, one row per entry
   - Add/delete/duplicate rows
   - "Test Search" box to verify matching
   - Saves back to JSON

2. **Right-click from canvas** (Right-click component → "Save to Component Advisor...")
   - Pre-fills from current component type and parameters
   - Engineer adds keywords and description
   - Two-click path from configured component to reusable advisor entry

3. **Direct JSON editing** for bulk changes
   - Reload via Model → Component Advisor → Reload Library

### 2.4 Pipe Schedule Database

**Purpose:** Auto-fill pipe dimensions from nominal size and schedule selection.

**Data coverage:**
- ASME B36.10M -- Carbon/alloy steel pipe (NPS 1/8" through 36", Schedules 5S through XXS)
- ASME B36.19M -- Stainless steel pipe (NPS 1/8" through 30", Schedules 5S through 80S)
- Per entry: nominal size, schedule, OD, wall thickness, ID (computed), flow area (computed)

**Roughness defaults by material:**
- Carbon steel: 0.046 mm
- Stainless steel: 0.015 mm
- Copper: 0.0015 mm
- PVC: 0.0015 mm
- Cast iron: 0.26 mm
- User-overridable

**Data storage:**
- `data/pipe_schedules.mat` (MATLAB struct array, fast loading)
- `data/pipe_schedules.csv` (human-readable, team-editable)
- MAT file regenerated from CSV on demand

**Static class: `PipeScheduleDatabase`**
- `getSchedules(nominalSize)` → available schedules for that size
- `getDimensions(nominalSize, schedule)` → struct: OD, wallThickness, ID, area
- `getRoughness(material)` → default roughness
- `list()` → all nominal sizes

**Wizard integration (Step 2):**
- Nominal Size dropdown (1/8" to 36")
- Schedule dropdown (filtered to available schedules for selected size)
- Material dropdown (carbon steel, stainless, copper, PVC, cast iron, custom)
- Preview text: "ID = 52.5 mm, Wall = 3.91 mm, Area = 21.65 cm²"
- Auto-fills `link.diameter`, `link.roughness`, and component `geometry.diameter`

**Standalone access:**
- Also available as a dropdown panel in PropertyDialog (for engineers who skip the wizard)
- Script mode: `PipeScheduleDatabase.get('2 inch', 'Sch 40')`

### 2.5 Manufacturer Catalog

**Purpose:** Import real product data (valve Cv, pump curves, fan curves, HX ratings) from vendor CSV files.

**Storage:**
```
data/catalogs/
├── valves/
│   ├── fisher_globe_valves.csv
│   └── swagelok_ball_valves.csv
├── pumps/
│   ├── grundfos_cr_series.csv
│   └── flowserve_centrifugal.csv
├── fans/
│   └── ebmpapst_axial.csv
└── heat_exchangers/
    └── alfa_laval_plate.csv
```

**CSV formats:**

Valve:
```csv
manufacturer,model,type,size_inches,Cv_100,Cv_75,Cv_50,Cv_25
Fisher,ED,globe,2,50.2,37.1,22.5,8.3
```

Pump curve:
```csv
manufacturer,model,speed_rpm,flow_m3h,head_m,efficiency
Grundfos,CR 15-3,2900,0,45.2,0
Grundfos,CR 15-3,2900,5,43.1,0.52
```

Fan curve:
```csv
manufacturer,model,diameter_mm,speed_rpm,flow_m3h,static_pressure_Pa,power_W
ebmpapst,W2E200,200,2800,0,350,85
ebmpapst,W2E200,200,2800,500,280,90
ebmpapst,W2E200,200,2800,1000,150,82
```

Heat exchanger:
```csv
manufacturer,model,type,UA_WperK,design_flow_hot_m3h,design_flow_cold_m3h,design_effectiveness
AlfaLaval,CB30-24H,plate,5200,5.0,5.0,0.85
```

**Wizard integration (Step 3):**
- Manufacturer dropdown → Model dropdown → Size/variant dropdown
- Mini chart preview (pump head-flow, valve Cv vs. opening)
- "Import from CSV..." button
- Selected product populates component fields

**Catalog manager** (Menu: Model → Manufacturer Catalogs → Manage...):
- Lists all loaded catalogs with file paths and entry counts
- Add/remove catalog folders
- Preview any catalog as a table

**Ships with:**
- Example catalogs using publicly available reference data (not proprietary vendor data)
- Template CSV per component category showing expected columns

### 2.6 LLM Backend (Optional)

**Purpose:** Natural language component matching when TF-IDF keyword search can't find a match.

**Three backends, toggled in Preferences → Wizard → AI Backend:**

| Backend | Requires | Data leaves network? | Quality |
|---------|----------|---------------------|---------|
| **None / TF-IDF only** (default) | Nothing | No | Good for keyword matching |
| **Ollama** (local) | Ollama installed on machine | No | Decent for NL queries |
| **Azure OpenAI** (Copilot Enterprise) | Company Azure endpoint + API key | No (stays in Azure tenant) | Excellent |

No external API (Claude, OpenAI direct) -- only corporate-approved endpoints.

**Abstraction: `LLMClient` class**
- Single `ask(prompt)` method
- Routes to configured backend
- All backends use same JSON-in/text-out interface
- Swapping backends is a one-dropdown config change

**UX flow:**
- TF-IDF search runs first on every query
- If no match found and an LLM backend is configured, Tasha offers: "I'm not sure about that one. Want me to ask the AI assistant?"
- Engineer confirms → LLM query → structured response → wizard pre-fills
- If no LLM configured, Tasha says: "No match found. Try different keywords, or browse the categories below."

**LLM prompt format:**
The `LLMClient.ask()` method sends a system prompt describing the available FlowBench component types and their parameter fields, followed by the user's natural language query. The expected response is a JSON object matching the advisor entry structure (`component`, `presets`, `description`). If the LLM response cannot be parsed as valid JSON, the wizard falls back to showing a text suggestion in Tasha's speech bubble instead of auto-filling.

**Azure OpenAI integration ships as a first-class feature alongside TF-IDF.** Ollama support is included but documented as optional for teams that want fully offline NL capability.

---

## 3. Template Library & Rapid Assembly

### 3.1 Template Format

**What a template is:**
- A saved FlowBench sub-network (nodes, links, components with all parameters)
- Stored as `.fbtemplate` file (`.mat` internally)
- Metadata: name, description, author, date, category, thumbnail
- **Interface ports**: marked nodes where the template connects to the rest of the network

**Storage:**
```
data/templates/
├── _catalog.json
├── pump_station_bypass.fbtemplate
├── hx_loop_basic.fbtemplate
├── header_4branch.fbtemplate
└── thumbnails/
    ├── pump_station_bypass.png
    ├── hx_loop_basic.png
    └── header_4branch.png
```

`_catalog.json` is an index with one-line entries per template (name, description, category, filename, author, date). Auto-rebuilds if new `.fbtemplate` files appear in the folder.

### 3.2 Placing Templates

1. A "Templates" category appears at the top of the ComponentToolbox
2. Drag a template onto the canvas → entire sub-network placed at that position, internal connections pre-wired
3. Interface ports show splash markers (unconnected indicators)
4. Connect interface ports to existing network using normal click-drag-to-port workflow
5. Template "dissolves" into regular components on placement -- no persistent wrapper, no nested model. All components fully editable individually.

### 3.3 Creating Templates

1. Select components on canvas (box select or shift-click)
2. Right-click → "Save as Template..."
3. Dialog: name, description, category, checkboxes for which nodes are interface ports
4. Thumbnail auto-generated from canvas selection
5. Saved to template library folder

### 3.4 Shared Team Library

- Template folder path configurable in Preferences
- Point to a shared network drive → whole team sees same templates
- Any engineer can add templates
- No merge conflicts: each template is a standalone file

### 3.5 Tasha's Role with Templates

When a template is placed, Tasha says something like: "I've placed a pump station with bypass -- 6 components, all pre-configured for 4-inch Schedule 40. Adjust the pump curve in the wizard if needed."

### 3.6 Quick Pipe Run Tool

**Activation:** Toolbar button (pipe icon) or keyboard shortcut `P`.

**Workflow:**
1. Click port on component A → pipe run starts
2. Click port on component B → pipe run ends
3. Compact inline panel appears near the connection:
   - Nominal size dropdown (sticky -- remembers last used)
   - Schedule dropdown (sticky)
   - Length field (mandatory, in current units)
   - Material dropdown (sticky)
   - Enter or OK to confirm
4. Link created with all fields auto-filled from PipeScheduleDatabase
5. Tool stays active for next pipe run

**Sticky defaults:** Last-used nominal size, schedule, and material persist within session. For a model where most pipes are 3-inch Sch 40 carbon steel, set once, then every pipe run is: click → click → type length → Enter.

**Multi-segment chaining:** Click A → B → C without pressing Escape. Each segment gets its own length prompt, inherits same pipe size. Escape or right-click to end chain.

**Length auto-estimate:** Canvas distance between ports converted to real-world units using configurable scale factor (Preferences → Canvas → Scale, default: 1 grid unit = 1 meter). Shown as pre-filled suggestion: "~3.2 m (estimated from canvas)". Engineer can accept or override.

---

## 4. New Files and Classes

### 4.1 Data Files
| File | Purpose |
|------|---------|
| `data/component_advisor.json` | ~150 advisor entries (keywords → component + presets) |
| `data/pipe_schedules.csv` | ASME B36.10 + B36.19 pipe dimensions |
| `data/pipe_schedules.mat` | Compiled pipe schedule data for fast loading |
| `data/tasha_facts.json` | 80-100 engineering fun facts |
| `data/catalogs/` | Manufacturer catalog CSV files (organized by component type) |
| `data/templates/` | Template library folder |
| `data/templates/_catalog.json` | Template index |
| `gui/assets/tasha/` | 6-8 PNG sprites for Tasha character |

### 4.2 New MATLAB Classes
| Class | Location | Purpose |
|-------|----------|---------|
| `ComponentAdvisor` | `gui/ComponentAdvisor.m` | TF-IDF search + advisor data management |
| `PipeScheduleDatabase` | `core/PipeScheduleDatabase.m` | Static pipe dimension lookups |
| `ManufacturerCatalog` | `core/ManufacturerCatalog.m` | CSV catalog import and query |
| `ComponentWizard` | `gui/ComponentWizard.m` | Main wizard dialog (4 steps + Tasha) |
| `TashaCharacter` | `gui/TashaCharacter.m` | Sprite rendering + speech bubble + facts |
| `LLMClient` | `core/LLMClient.m` | Abstract LLM backend with TF-IDF/Ollama/Azure implementations |
| `TemplateManager` | `gui/TemplateManager.m` | Template save/load/catalog management |
| `QuickPipeRunTool` | `gui/QuickPipeRunTool.m` | Pipe run interaction tool |
| `AdvisorEditorDialog` | `gui/AdvisorEditorDialog.m` | In-app advisor entry editor |
| `CatalogManagerDialog` | `gui/CatalogManagerDialog.m` | Catalog browser and import UI |

### 4.3 Modified Existing Files
| File | Changes |
|------|---------|
| `gui/FlowBenchApp.m` | New menu items (Component Advisor, Manufacturer Catalogs), wizard hookup on component placement, Quick Pipe Run tool registration |
| `gui/ComponentToolbox.m` | Templates category at top, template drag-and-drop |
| `gui/NetworkCanvas.m` | Template placement (multi-node paste), Quick Pipe Run inline panel |
| `gui/MultiTool.m` | Right-click context menu: "Save to Component Advisor...", "Save as Template..." |
| `gui/PropertyDialog.m` | "Setup Wizard" button, pipe schedule dropdown panel |
| `gui/PreferencesDialog.m` | Wizard auto-open toggle, AI backend selector, template folder path, canvas scale factor |

---

## 5. Implementation Priority

**Phase 1 -- Core Wizard Infrastructure:**
1. PipeScheduleDatabase (data + class)
2. ComponentAdvisor (data + TF-IDF search + class)
3. ComponentWizard dialog (4 steps, without Tasha visuals initially)
4. Integration: wizard opens on component placement

**Phase 2 -- Tasha & Fun Facts:**
5. TashaCharacter class (sprite rendering + speech bubble)
6. Fun facts JSON (80-100 entries)
7. Integrate Tasha into wizard dialog
8. Curiosities toggle in preferences

**Phase 3 -- Manufacturer Catalog:**
9. ManufacturerCatalog class (CSV import + query)
10. CatalogManagerDialog
11. Example catalog data files
12. Wizard Step 3 integration

**Phase 4 -- LLM Backend:**
13. LLMClient base class + TF-IDF adapter
14. Azure OpenAI adapter
15. Ollama adapter
16. Preferences UI for backend selection
17. Wizard fallback flow (TF-IDF miss → LLM offer)

**Phase 5 -- Template Library:**
18. TemplateManager (save/load/catalog)
19. Template creation from canvas selection
20. ComponentToolbox template category + drag-and-drop
21. Template placement on canvas (multi-node paste with interface ports)

**Phase 6 -- Quick Pipe Run:**
22. QuickPipeRunTool (interaction tool)
23. Inline pipe size panel
24. Multi-segment chaining
25. Length auto-estimate from canvas scale

**Phase 7 -- Polish:**
26. AdvisorEditorDialog (in-app advisor editing)
27. Right-click → "Save to Component Advisor..."
28. Right-click → "Save as Template..."
29. Shared template library (network drive path in preferences)
