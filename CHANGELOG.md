# Changelog

All notable changes to flowBench will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.1.0] - 2026-02-10

### Added
- Initial project structure and all core classes
- Core data model: FlowNode, FlowLink (5 subtypes), FlowNetwork, Correlation, UnitSystem
- Fluid property system: IdealGas, RealGas, IncompressibleLiquid, FluidDatabase (50+ fluids)
- Full component library (~30 components): resistive, junction, flow driving, boundary, advanced
- Steady-state solver with pressure-correction (Newton-Raphson linearization)
- Unsteady (transient) solver with implicit backward Euler
- Compressible flow support up to sonic (choking detection)
- Energy equation solver (enthalpy-based)
- Programmatic UIFigure GUI with drag-and-drop network construction
- Component toolbox, property dialogs, solver dialog
- Post-processing: plots, tables, flow animation, export (image/CSV/clipboard)
- Undo/redo (10 levels, command pattern)
- Macroflow comparison and validation framework
- File I/O (.mfp format)
- Comprehensive README with setup and contribution guides

### Notes
- First release — baseline for Macroflow comparison tuning
- All correlations use textbook defaults; tuning data not yet applied
