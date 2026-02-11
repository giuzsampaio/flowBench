classdef UnitSystem < handle
    % UnitSystem  Unit conversion and display formatting for flow networks.
    %
    %   Manages display units for all physical quantities and provides
    %   conversion between SI, imperial, and common engineering units.
    %
    %   Example:
    %       us = UnitSystem();
    %       psi = us.convert(101325, 'pressure', 'Pa', 'psi');
    %       us.setDisplayUnit('pressure', 'kPa');
    %       str = us.formatValue(101325, 'pressure', 3);

    properties
        units   (1,1) struct    % Map of quantity name -> selected display unit
    end

    properties (Access = private)
        conversionTable     % Nested struct: conversionTable.(quantity).(unit) = factor to SI
        siBaseUnits         % Struct: quantity -> SI base unit string
    end

    methods
        function obj = UnitSystem()
            % UnitSystem  Construct with SI defaults for all quantities.

            obj.buildConversionTable();
            obj.setDefaultUnits();
        end

        function result = convert(obj, value, quantity, fromUnit, toUnit)
            % convert  Convert a value from one unit to another.
            %
            %   result = us.convert(101325, 'pressure', 'Pa', 'psi')
            %
            %   The conversion goes: value * (fromFactor / toFactor)
            %   where factors convert TO the SI base unit.
            %   Special handling for temperature (offset conversions).

            arguments
                obj
                value    double
                quantity (1,:) char
                fromUnit (1,:) char
                toUnit   (1,:) char
            end

            if strcmp(fromUnit, toUnit)
                result = value;
                return
            end

            obj.validateQuantity(quantity);

            % Temperature requires special offset handling
            if strcmp(quantity, 'temperature')
                result = obj.convertTemperature(value, fromUnit, toUnit);
                return
            end

            fromFactor = obj.getConversionFactor(quantity, fromUnit);
            toFactor   = obj.getConversionFactor(quantity, toUnit);

            result = value .* (fromFactor ./ toFactor);
        end

        function unit = getDisplayUnit(obj, quantity)
            % getDisplayUnit  Get the current display unit for a quantity.

            obj.validateQuantity(quantity);
            unit = obj.units.(quantity);
        end

        function setDisplayUnit(obj, quantity, unit)
            % setDisplayUnit  Set the display unit for a quantity.

            arguments
                obj
                quantity (1,:) char
                unit     (1,:) char
            end

            obj.validateQuantity(quantity);
            % Validate that the unit exists for this quantity
            obj.getConversionFactor(quantity, unit);
            obj.units.(quantity) = unit;
        end

        function str = formatValue(obj, value, quantity, nDecimals)
            % formatValue  Format a value with its display unit.
            %
            %   str = us.formatValue(101325, 'pressure', 2)
            %   Returns something like '101.33 kPa' if display unit is kPa.

            arguments
                obj
                value    (1,1) double
                quantity (1,:) char
                nDecimals (1,1) double = 2
            end

            displayUnit = obj.getDisplayUnit(quantity);
            siUnit = obj.siBaseUnits.(quantity);

            % Convert from SI to display unit
            displayValue = obj.convert(value, quantity, siUnit, displayUnit);

            fmt = sprintf('%%.%df %%s', nDecimals);
            str = sprintf(fmt, displayValue, displayUnit);
        end

        function unitList = getAvailableUnits(obj, quantity)
            % getAvailableUnits  Return cell array of valid units for a quantity.
            %
            %   unitList = us.getAvailableUnits('pressure')

            obj.validateQuantity(quantity);
            unitList = fieldnames(obj.conversionTable.(quantity));
        end

        function s = toStruct(obj)
            % toStruct  Serialize to a struct.

            s.units = obj.units;
        end
    end

    methods (Static)
        function obj = fromStruct(s)
            % fromStruct  Reconstruct a UnitSystem from a struct.

            obj = UnitSystem();
            if isfield(s, 'units')
                quantities = fieldnames(s.units);
                for i = 1:numel(quantities)
                    q = quantities{i};
                    if isfield(obj.units, q)
                        try
                            obj.setDisplayUnit(q, s.units.(q));
                        catch
                            % Keep default if stored unit is invalid
                        end
                    end
                end
            end
        end
    end

    methods (Access = private)
        function setDefaultUnits(obj)
            % setDefaultUnits  Set all display units to SI defaults.

            obj.units = struct();
            quantities = fieldnames(obj.siBaseUnits);
            for i = 1:numel(quantities)
                obj.units.(quantities{i}) = obj.siBaseUnits.(quantities{i});
            end
        end

        function validateQuantity(obj, quantity)
            % validateQuantity  Check that a quantity name is recognized.

            if ~isfield(obj.conversionTable, quantity)
                error('UnitSystem:UnknownQuantity', ...
                    'Unknown quantity: ''%s''. Valid quantities: %s', ...
                    quantity, strjoin(fieldnames(obj.conversionTable), ', '));
            end
        end

        function factor = getConversionFactor(obj, quantity, unit)
            % getConversionFactor  Get the factor that converts 'unit' to SI base.

            tbl = obj.conversionTable.(quantity);
            if ~isfield(tbl, unit)
                error('UnitSystem:UnknownUnit', ...
                    'Unknown unit ''%s'' for quantity ''%s''. Valid: %s', ...
                    unit, quantity, strjoin(fieldnames(tbl), ', '));
            end
            factor = tbl.(unit);
        end

        function result = convertTemperature(~, value, fromUnit, toUnit)
            % convertTemperature  Handle temperature with offsets.

            % First convert to Kelvin
            switch fromUnit
                case 'K'
                    valK = value;
                case 'C'
                    valK = value + 273.15;
                case 'F'
                    valK = (value - 32) .* 5/9 + 273.15;
                case 'R'
                    valK = value .* 5/9;
                otherwise
                    error('UnitSystem:UnknownUnit', ...
                        'Unknown temperature unit: ''%s''', fromUnit);
            end

            % Then convert from Kelvin to target
            switch toUnit
                case 'K'
                    result = valK;
                case 'C'
                    result = valK - 273.15;
                case 'F'
                    result = (valK - 273.15) .* 9/5 + 32;
                case 'R'
                    result = valK .* 9/5;
                otherwise
                    error('UnitSystem:UnknownUnit', ...
                        'Unknown temperature unit: ''%s''', toUnit);
            end
        end

        function buildConversionTable(obj)
            % buildConversionTable  Build comprehensive conversion factors.
            %
            %   Each entry is: quantity.unit = factor, where
            %   value_in_SI = value_in_unit * factor
            %   (Except temperature, which uses offset conversion.)

            ct = struct();

            % --- Length (SI base: m) ---
            ct.length.m     = 1;
            ct.length.mm    = 1e-3;
            ct.length.cm    = 1e-2;
            ct.length.km    = 1e3;
            ct.length.in    = 0.0254;
            ct.length.ft    = 0.3048;
            ct.length.yd    = 0.9144;
            ct.length.mi    = 1609.344;
            ct.length.um    = 1e-6;

            % --- Area (SI base: m2) ---
            ct.area.m2      = 1;
            ct.area.mm2     = 1e-6;
            ct.area.cm2     = 1e-4;
            ct.area.in2     = 6.4516e-4;
            ct.area.ft2     = 0.09290304;

            % --- Volume (SI base: m3) ---
            ct.volume.m3    = 1;
            ct.volume.L     = 1e-3;
            ct.volume.mL    = 1e-6;
            ct.volume.cm3   = 1e-6;
            ct.volume.mm3   = 1e-9;
            ct.volume.ft3   = 0.028316846592;
            ct.volume.in3   = 1.6387064e-5;
            ct.volume.gal   = 3.785411784e-3;      % US gallon
            ct.volume.galUK = 4.54609e-3;           % Imperial gallon

            % --- Mass (SI base: kg) ---
            ct.mass.kg      = 1;
            ct.mass.g       = 1e-3;
            ct.mass.mg      = 1e-6;
            ct.mass.lb      = 0.45359237;
            ct.mass.oz      = 0.028349523125;
            ct.mass.slug    = 14.593903;
            ct.mass.tonne   = 1000;

            % --- Time (SI base: s) ---
            ct.time.s       = 1;
            ct.time.ms      = 1e-3;
            ct.time.min     = 60;
            ct.time.hr      = 3600;

            % --- Velocity (SI base: m/s) ---
            ct.velocity.m_s     = 1;
            ct.velocity.km_h    = 1/3.6;
            ct.velocity.ft_s    = 0.3048;
            ct.velocity.ft_min  = 0.3048/60;
            ct.velocity.mph     = 0.44704;
            ct.velocity.knot    = 0.514444;

            % --- Pressure (SI base: Pa) ---
            ct.pressure.Pa      = 1;
            ct.pressure.kPa     = 1e3;
            ct.pressure.MPa     = 1e6;
            ct.pressure.bar     = 1e5;
            ct.pressure.mbar    = 100;
            ct.pressure.atm     = 101325;
            ct.pressure.psi     = 6894.757293168;
            ct.pressure.psf     = 47.88025898;
            ct.pressure.mmHg    = 133.322387415;
            ct.pressure.inHg    = 3386.389;
            ct.pressure.inH2O   = 249.08891;
            ct.pressure.mmH2O   = 9.80665;
            ct.pressure.torr    = 133.322368;

            % --- Temperature (SI base: K) ---
            %   Temperature uses offset conversion; factors stored as
            %   placeholders only (actual conversion in convertTemperature).
            ct.temperature.K = 1;
            ct.temperature.C = 1;   % placeholder
            ct.temperature.F = 1;   % placeholder
            ct.temperature.R = 1;   % placeholder

            % --- Density (SI base: kg/m3) ---
            ct.density.kg_m3    = 1;
            ct.density.g_cm3    = 1000;
            ct.density.g_L      = 1;
            ct.density.lb_ft3   = 16.01846337;
            ct.density.slug_ft3 = 515.3788184;

            % --- Dynamic viscosity (SI base: Pa.s) ---
            ct.viscosity.Pa_s   = 1;
            ct.viscosity.mPa_s  = 1e-3;
            ct.viscosity.cP     = 1e-3;
            ct.viscosity.P      = 0.1;
            ct.viscosity.lb_ft_s = 1.488163944;

            % --- Mass flow rate (SI base: kg/s) ---
            ct.massFlowRate.kg_s    = 1;
            ct.massFlowRate.kg_h    = 1/3600;
            ct.massFlowRate.kg_min  = 1/60;
            ct.massFlowRate.g_s     = 1e-3;
            ct.massFlowRate.lb_s    = 0.45359237;
            ct.massFlowRate.lb_h    = 0.45359237/3600;
            ct.massFlowRate.lb_min  = 0.45359237/60;

            % --- Volume flow rate (SI base: m3/s) ---
            ct.volumeFlowRate.m3_s  = 1;
            ct.volumeFlowRate.m3_h  = 1/3600;
            ct.volumeFlowRate.L_s   = 1e-3;
            ct.volumeFlowRate.L_min = 1e-3/60;
            ct.volumeFlowRate.CFM   = 4.71947443e-4;     % ft3/min
            ct.volumeFlowRate.ft3_s = 0.028316846592;
            ct.volumeFlowRate.gpm   = 6.30902e-5;        % US gal/min

            % --- Heat rate / power (SI base: W) ---
            ct.heatRate.W       = 1;
            ct.heatRate.kW      = 1e3;
            ct.heatRate.MW      = 1e6;
            ct.heatRate.BTU_h   = 0.29307107;
            ct.heatRate.BTU_s   = 1055.05585;
            ct.heatRate.hp      = 745.69987;
            ct.heatRate.cal_s   = 4.1868;
            ct.heatRate.kcal_h  = 4.1868/3.6;

            % --- Power (same as heatRate, but separate quantity for clarity) ---
            ct.power.W      = 1;
            ct.power.kW     = 1e3;
            ct.power.MW     = 1e6;
            ct.power.hp     = 745.69987;
            ct.power.BTU_h  = 0.29307107;
            ct.power.BTU_s  = 1055.05585;

            % --- Specific heat (SI base: J/(kg.K)) ---
            ct.specificHeat.J_kgK       = 1;
            ct.specificHeat.kJ_kgK      = 1e3;
            ct.specificHeat.cal_gK      = 4186.8;
            ct.specificHeat.BTU_lbF     = 4186.8;
            ct.specificHeat.BTU_lbR     = 4186.8;

            % --- Thermal conductivity (SI base: W/(m.K)) ---
            ct.thermalConductivity.W_mK     = 1;
            ct.thermalConductivity.mW_mK    = 1e-3;
            ct.thermalConductivity.BTU_h_ft_F = 1.730735;
            ct.thermalConductivity.W_cmK    = 100;

            % --- Force (SI base: N) ---
            ct.force.N      = 1;
            ct.force.kN     = 1e3;
            ct.force.MN     = 1e6;
            ct.force.lbf    = 4.4482216152605;
            ct.force.kgf    = 9.80665;
            ct.force.dyn    = 1e-5;

            obj.conversionTable = ct;

            % Define SI base unit for each quantity
            obj.siBaseUnits = struct( ...
                'length',               'm', ...
                'area',                 'm2', ...
                'volume',               'm3', ...
                'mass',                 'kg', ...
                'time',                 's', ...
                'velocity',             'm_s', ...
                'pressure',             'Pa', ...
                'temperature',          'K', ...
                'density',              'kg_m3', ...
                'viscosity',            'Pa_s', ...
                'massFlowRate',         'kg_s', ...
                'volumeFlowRate',       'm3_s', ...
                'heatRate',             'W', ...
                'power',                'W', ...
                'specificHeat',         'J_kgK', ...
                'thermalConductivity',  'W_mK', ...
                'force',                'N');
        end
    end
end
