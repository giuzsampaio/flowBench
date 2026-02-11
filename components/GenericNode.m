classdef GenericNode < ComponentBase
    % GENERICNODE  Volume node with optional heat and mass generation.
    %
    %   Represents a volume element in the flow network that can serve
    %   as a multi-connection point. It imposes zero pressure drop
    %   (it is a node, not a resistance) but provides volume for
    %   unsteady mass and energy storage, and can inject heat or mass
    %   into the flow.
    %
    %   Port convention (4 ports for multi-connection):
    %     Port 1 — left   [0,   0.5]
    %     Port 2 — right  [1,   0.5]
    %     Port 3 — bottom [0.5, 0]
    %     Port 4 — top    [0.5, 1]
    %
    %   computePressureDrop returns 0 (node, not a resistance).
    %
    %   For unsteady simulations:
    %     Mass storage:   dm/dt = sum(mdot_in) - sum(mdot_out) + massGeneration
    %     Energy storage: dE/dt = sum(mdot*h)_in - sum(mdot*h)_out + heatGeneration
    %
    %   Example:
    %       gn = GenericNode();
    %       gn.nodeVolume     = 0.001;  % 1 liter
    %       gn.heatGeneration = 100;    % 100 W heat source
    %       gn.massGeneration = 0.001;  % 1 g/s mass injection
    %
    %   See also ComponentBase, BoundaryNode, GenericResistance.

    % -----------------------------------------------------------------
    %  Properties
    % -----------------------------------------------------------------
    properties
        nodeVolume      (1,1) double = 0       % Internal volume [m^3]
        heatGeneration  (1,1) double = 0       % Heat generation rate [W]
        massGeneration  (1,1) double = 0       % Mass generation rate [kg/s]
        diameter        (1,1) double = 0.05    % Port sizing diameter [m]
    end

    properties (SetAccess = private)
        % State variables for unsteady simulations (updated by solver)
        storedMass      (1,1) double = 0       % Current stored mass [kg]
        storedEnergy    (1,1) double = 0       % Current stored energy [J]
        nodeTemperature (1,1) double = 293.15  % Current node temperature [K]
        nodePressure    (1,1) double = 101325  % Current node pressure [Pa]
    end

    properties (Dependent, SetAccess = private)
        area    % Port flow area [m^2]
    end

    % -----------------------------------------------------------------
    %  Constructor
    % -----------------------------------------------------------------
    methods
        function obj = GenericNode()
            obj.type          = 'GenericNode';
            obj.category      = 'Advanced';
            obj.numPorts      = 4;
            obj.portPositions = [0 0.5; 1 0.5; 0.5 0; 0.5 1];
        end
    end

    % -----------------------------------------------------------------
    %  Dependent get methods
    % -----------------------------------------------------------------
    methods
        function A = get.area(obj)
            A = pi / 4 * obj.diameter^2;
        end
    end

    % -----------------------------------------------------------------
    %  Core interface
    % -----------------------------------------------------------------
    methods
        function dP = computePressureDrop(obj, mdot, fluid, P, T)
            % COMPUTEPRESSUREDROP  Returns 0 — a node is not a resistance.
            %
            %   The node provides connectivity and volume storage but
            %   does not impose a pressure drop between its ports.

            dP = 0;
        end

        function Q = computeHeatTransfer(obj, mdot, fluid, Tin)
            % COMPUTEHEATTRANSFER  Returns the heat generation rate [W].
            %
            %   For a generic node, the heat transfer is simply the
            %   user-specified heat generation plus any wall heat transfer
            %   from the base class.

            Q_wall = obj.computeHeatTransferBase(mdot, fluid, Tin);
            Q = obj.heatGeneration + Q_wall;
        end

        function [a, b] = getLinearizedCoefficients(obj, mdot, fluid, P, T)
            % GETLINEARIZEDCOEFFICIENTS  Linearisation for node.
            %
            %   Since dP = 0 for all mdot, a = 0 and b = 0.

            a = 0;
            b = 0;
        end

        function updateState(obj, fluid, P, T, dt, mdot_net)
            % UPDATESTATE  Update node state for unsteady simulation.
            %
            %   obj.updateState(fluid, P, T, dt, mdot_net)
            %
            %   P        - current pressure [Pa]
            %   T        - current temperature [K]
            %   dt       - time step [s]
            %   mdot_net - net mass flow INTO node [kg/s]
            %              (positive = mass entering)
            %
            %   Updates storedMass, storedEnergy, nodeTemperature, and
            %   nodePressure based on conservation of mass and energy.

            if obj.nodeVolume <= 0
                % Zero-volume node: algebraic constraint, no storage
                obj.nodePressure    = P;
                obj.nodeTemperature = T;
                return
            end

            rho = fluid.density(P, T);
            cp  = fluid.specificHeat(P, T);

            % Mass conservation:
            %   dm/dt = mdot_net + massGeneration
            dm_dt = mdot_net + obj.massGeneration;
            obj.storedMass = obj.storedMass + dm_dt * dt;
            obj.storedMass = max(obj.storedMass, 1e-12);  % Prevent negative mass

            % Energy conservation:
            %   dE/dt = mdot_net * cp * T + heatGeneration
            dE_dt = mdot_net * cp * T + obj.heatGeneration;
            obj.storedEnergy = obj.storedEnergy + dE_dt * dt;

            % Update temperature from stored energy
            %   E = m * cp * T  =>  T = E / (m * cp)
            if obj.storedMass > 0 && cp > 0
                obj.nodeTemperature = obj.storedEnergy / (obj.storedMass * cp);
                obj.nodeTemperature = max(obj.nodeTemperature, 1.0);  % Physical lower bound
            end

            % Update pressure from density
            %   rho_new = storedMass / nodeVolume
            %   For ideal gas: P = rho * R * T
            %   For liquid: P determined by system constraints
            rho_new = obj.storedMass / obj.nodeVolume;

            % Use fluid equation of state if possible
            R_s = fluid.specificGasConstant;
            if R_s > 0
                % Gas: P = rho * R * T
                obj.nodePressure = rho_new * R_s * obj.nodeTemperature;
            else
                % Liquid: pressure is determined by the system, not by
                % density changes. Just store the current system pressure.
                obj.nodePressure = P;
            end
        end

        function initializeState(obj, fluid, P, T)
            % INITIALIZESTATE  Set initial state for unsteady simulation.
            %
            %   obj.initializeState(fluid, P, T)

            obj.nodePressure    = P;
            obj.nodeTemperature = T;

            if obj.nodeVolume > 0
                rho = fluid.density(P, T);
                cp  = fluid.specificHeat(P, T);
                obj.storedMass   = rho * obj.nodeVolume;
                obj.storedEnergy = obj.storedMass * cp * T;
            else
                obj.storedMass   = 0;
                obj.storedEnergy = 0;
            end
        end

        function [P, T] = getNodeState(obj)
            % GETNODESTATE  Return current node pressure and temperature.

            P = obj.nodePressure;
            T = obj.nodeTemperature;
        end
    end

    % -----------------------------------------------------------------
    %  Serialization
    % -----------------------------------------------------------------
    methods
        function s = toStruct(obj)
            s = toStruct@ComponentBase(obj);
            s.nodeVolume      = obj.nodeVolume;
            s.heatGeneration  = obj.heatGeneration;
            s.massGeneration  = obj.massGeneration;
            s.diameter        = obj.diameter;
            s.storedMass      = obj.storedMass;
            s.storedEnergy    = obj.storedEnergy;
            s.nodeTemperature = obj.nodeTemperature;
            s.nodePressure    = obj.nodePressure;
        end

        function restoreFromStruct(obj, s)
            if isfield(s, 'nodeVolume'),      obj.nodeVolume      = s.nodeVolume;      end
            if isfield(s, 'heatGeneration'),  obj.heatGeneration  = s.heatGeneration;  end
            if isfield(s, 'massGeneration'),  obj.massGeneration  = s.massGeneration;  end
            if isfield(s, 'diameter'),        obj.diameter        = s.diameter;        end
            if isfield(s, 'storedMass'),      obj.storedMass      = s.storedMass;      end
            if isfield(s, 'storedEnergy'),    obj.storedEnergy    = s.storedEnergy;    end
            if isfield(s, 'nodeTemperature'), obj.nodeTemperature = s.nodeTemperature; end
            if isfield(s, 'nodePressure'),    obj.nodePressure    = s.nodePressure;    end
        end

        function desc = describe(obj)
            desc = sprintf('GenericNode: V=%.4g m3, Q_gen=%.1f W, mdot_gen=%.4g kg/s, %d ports', ...
                obj.nodeVolume, obj.heatGeneration, obj.massGeneration, obj.numPorts);
        end
    end

    % -----------------------------------------------------------------
    %  Static factory
    % -----------------------------------------------------------------
    methods (Static)
        function obj = fromStruct(s)
            obj = ComponentBase.fromStruct(s);
        end
    end
end
