classdef BoundaryNode < ComponentBase
    % BOUNDARYNODE  Fixed pressure and temperature boundary condition.
    %
    %   A boundary node sets a fixed thermodynamic state (pressure and
    %   temperature) at a point in the network. It represents an
    %   infinite reservoir — it can supply or absorb any amount of flow
    %   without changing its state.
    %
    %   Optionally, the boundary conditions can be computed from
    %   altitude using the International Standard Atmosphere (ISA)
    %   model when useAltitude is set to true.
    %
    %   ISA model:
    %     P = 101325 * (1 - 2.25577e-5 * altitude)^5.25588
    %     T = 288.15 - 0.0065 * altitude
    %   Valid for altitudes 0 to ~11000 m (troposphere).
    %
    %   Port convention:
    %     Port 1 — single connection port [0.5, 0.5]
    %
    %   computePressureDrop returns 0 (boundary sets state, not dP).
    %
    %   Example:
    %       bn = BoundaryNode();
    %       bn.boundaryP = 101325;
    %       bn.boundaryT = 293.15;
    %       [P, T] = bn.getState();
    %
    %       % Using altitude:
    %       bn.useAltitude = true;
    %       bn.altitude = 2000;  % 2000 m above sea level
    %       [P, T] = bn.getState();
    %
    %   See also ComponentBase, GenericNode.

    % -----------------------------------------------------------------
    %  Properties
    % -----------------------------------------------------------------
    properties
        boundaryP   (1,1) double  = 101325    % Fixed boundary pressure [Pa]
        boundaryT   (1,1) double  = 293.15    % Fixed boundary temperature [K]
        altitude    (1,1) double  = NaN       % Altitude above sea level [m]
        useAltitude (1,1) logical = false      % Use ISA atmosphere model
    end

    % -----------------------------------------------------------------
    %  Constructor
    % -----------------------------------------------------------------
    methods
        function obj = BoundaryNode()
            obj.type          = 'BoundaryNode';
            obj.category      = 'Boundary';
            obj.numPorts      = 1;
            obj.portPositions = [0.5 0.5];
        end
    end

    % -----------------------------------------------------------------
    %  Core interface
    % -----------------------------------------------------------------
    methods
        function dP = computePressureDrop(obj, mdot, fluid, P, T)
            % COMPUTEPRESSUREDROP  Returns 0 — boundary does not drop pressure.
            %
            %   A boundary node sets the thermodynamic state. It does not
            %   impose a pressure drop. The network solver uses getState()
            %   to read the boundary conditions.

            dP = 0;
        end

        function Q = computeHeatTransfer(obj, mdot, fluid, Tin)
            % COMPUTEHEATTRANSFER  Returns 0 — boundary is an infinite reservoir.
            %
            %   The boundary maintains its temperature regardless of flow,
            %   so net heat transfer from the boundary's perspective is zero.

            Q = 0;
        end

        function [a, b] = getLinearizedCoefficients(obj, mdot, fluid, P, T)
            % GETLINEARIZEDCOEFFICIENTS  Linearisation for boundary.
            %
            %   Since dP = 0 for all mdot, a = 0 and b = 0.

            a = 0;
            b = 0;
        end

        function [P, T] = getState(obj)
            % GETSTATE  Return the boundary pressure and temperature.
            %
            %   [P, T] = bn.getState()
            %
            %   If useAltitude is true and altitude is valid, the ISA
            %   atmosphere model is used to compute P and T.

            if obj.useAltitude && ~isnan(obj.altitude)
                % International Standard Atmosphere (ISA) — troposphere
                % Valid for altitude in [0, 11000] m
                h = max(0, min(obj.altitude, 11000));

                % Temperature lapse rate: 6.5 K/km
                T = 288.15 - 0.0065 * h;

                % Barometric formula
                P = 101325 * (1 - 2.25577e-5 * h)^5.25588;
            else
                P = obj.boundaryP;
                T = obj.boundaryT;
            end
        end

        function setFromAltitude(obj, h)
            % SETFROMALTITUDE  Set boundary conditions from altitude.
            %
            %   bn.setFromAltitude(2000)  sets P and T for 2000 m ASL.

            obj.altitude    = h;
            obj.useAltitude = true;

            [P, T] = obj.getState();
            obj.boundaryP = P;
            obj.boundaryT = T;
        end
    end

    % -----------------------------------------------------------------
    %  Serialization
    % -----------------------------------------------------------------
    methods
        function s = toStruct(obj)
            s = toStruct@ComponentBase(obj);
            s.boundaryP   = obj.boundaryP;
            s.boundaryT   = obj.boundaryT;
            s.altitude    = obj.altitude;
            s.useAltitude = obj.useAltitude;
        end

        function restoreFromStruct(obj, s)
            if isfield(s, 'boundaryP'),   obj.boundaryP   = s.boundaryP;   end
            if isfield(s, 'boundaryT'),   obj.boundaryT   = s.boundaryT;   end
            if isfield(s, 'altitude'),    obj.altitude    = s.altitude;    end
            if isfield(s, 'useAltitude'), obj.useAltitude = s.useAltitude; end
        end

        function desc = describe(obj)
            [P, T] = obj.getState();
            if obj.useAltitude && ~isnan(obj.altitude)
                desc = sprintf('BoundaryNode: P=%.0f Pa, T=%.1f K (alt=%.0f m)', ...
                    P, T, obj.altitude);
            else
                desc = sprintf('BoundaryNode: P=%.0f Pa, T=%.1f K', P, T);
            end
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
