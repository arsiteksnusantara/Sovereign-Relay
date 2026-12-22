unit uLatencyEngine;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math,
  uConstants, uTypes, uGameState,
  uStarSystem, uRelayNode, uFleet, uFaction;

type
  TIntegerArray = array of Integer;

  { TLatencyEngine }

  TLatencyEngine = class
  private
    function FindSystemIndex(AGameState: TGameState;
      const ASystemID: string): Integer; inline;
    function ComputeDistanceSq(AX1, AY1, AX2, AY2: Double): Double; inline;
    procedure ComputeFactionLatencyMap(AGameState: TGameState;
      const AFactionID: string; out ADist: TIntegerArray);
  public
    constructor Create;

    function GetFactionRelayRangeBonus(AGameState: TGameState;
      const AFactionID: string): Double;
    function FindCapitalSystem(AGameState: TGameState;
      const AFactionID: string): TStarSystem;
    function IsSystemInRelayCoverage(AGameState: TGameState;
      const AFactionID, ASystemID: string): Boolean;
    function GetSystemLatencyReduction(AGameState: TGameState;
      const AFactionID, ASystemID: string): Integer;

    function ComputeSystemLatency(AGameState: TGameState;
      const AFactionID, ASystemID: string): Integer;
    function CalculateOrderLatency(AGameState: TGameState;
      const AFactionID, ASystemID: string): Integer; inline;
    function CalculateTelemetryDelay(AGameState: TGameState;
      const AFactionID, ASystemID: string): Integer; inline;

    procedure RecalculateForFaction(AGameState: TGameState;
      const AFactionID: string);
    procedure RecalculateAllSystems(AGameState: TGameState);
    function ComputeNetworkCoverage(AGameState: TGameState;
      const AFactionID: string): Double;
  end;

implementation

const
  RELAY_RANGE_BONUS_STEP_PX = 35.0;

{ TLatencyEngine }

constructor TLatencyEngine.Create;
begin
  inherited Create;
end;

function TLatencyEngine.FindSystemIndex(AGameState: TGameState;
  const ASystemID: string): Integer;
var
  I: Integer;
begin
  Result := -1;
  if (AGameState = nil) or (ASystemID = '') then
    Exit;
  for I := 0 to AGameState.StarSystems.Count - 1 do
    if AGameState.StarSystems[I].ID = ASystemID then
      Exit(I);
end;

function TLatencyEngine.ComputeDistanceSq(AX1, AY1, AX2, AY2: Double): Double;
var
  DX, DY: Double;
begin
  DX := AX1 - AX2;
  DY := AY1 - AY2;
  Result := (DX * DX) + (DY * DY);
end;

function TLatencyEngine.GetFactionRelayRangeBonus(AGameState: TGameState;
  const AFactionID: string): Double;
var
  Fac: TFaction;
  I, BonusLvls: Integer;
begin
  Result := 0.0;
  if (AGameState = nil) or (AFactionID = '') then
    Exit;

  Fac := AGameState.FindFaction(AFactionID);
  if Fac = nil then
    Exit;

  BonusLvls := Fac.Modifiers.RelayRangeBonus;
  for I := 0 to AGameState.Technologies.Count - 1 do
    if Fac.HasUnlockedTech(AGameState.Technologies[I].ID) then
      Inc(BonusLvls, AGameState.Technologies[I].RelayRangeBonus);

  if BonusLvls > 0 then
    Result := BonusLvls * RELAY_RANGE_BONUS_STEP_PX;
end;

function TLatencyEngine.FindCapitalSystem(AGameState: TGameState;
  const AFactionID: string): TStarSystem;
var
  I: Integer;
  Sys: TStarSystem;
begin
  Result := nil;
  if (AGameState = nil) or (AFactionID = '') then
    Exit;

  for I := 0 to AGameState.StarSystems.Count - 1 do
  begin
    Sys := AGameState.StarSystems[I];
    if Sys.IsOwnedBy(AFactionID) then
    begin
      if Sys.IsCoreWorld then
        Exit(Sys);
      if Result = nil then
        Result := Sys;
    end;
  end;
end;

function TLatencyEngine.IsSystemInRelayCoverage(AGameState: TGameState;
  const AFactionID, ASystemID: string): Boolean;
var
  Sys: TStarSystem;
  Relay: TRelayNode;
  I: Integer;
  BonusPx, EffRad: Double;
begin
  Result := False;
  if (AGameState = nil) or (AFactionID = '') or (ASystemID = '') then
    Exit;

  Sys := AGameState.FindStarSystem(ASystemID);
  if Sys = nil then
    Exit;

  BonusPx := GetFactionRelayRangeBonus(AGameState, AFactionID);

  for I := 0 to AGameState.RelayNodes.Count - 1 do
  begin
    Relay := AGameState.RelayNodes[I];
    if Relay.IsOwnedBy(AFactionID) and Relay.IsOperational then
    begin
      if Relay.SystemID = ASystemID then
        Exit(True);

      EffRad := Relay.SignalRadius + BonusPx;
      if ComputeDistanceSq(Sys.X, Sys.Y, Relay.X, Relay.Y) <= (EffRad * EffRad) then
        Exit(True);
    end;
  end;
end;

function TLatencyEngine.GetSystemLatencyReduction(AGameState: TGameState;
  const AFactionID, ASystemID: string): Integer;
var
  Sys: TStarSystem;
  Relay: TRelayNode;
  Fleet: TFleet;
  I, BestRelayRed, BestFleetRed, RedVal: Integer;
  BonusPx, EffRad: Double;
begin
  Result := 0;
  if (AGameState = nil) or (AFactionID = '') or (ASystemID = '') then
    Exit;

  Sys := AGameState.FindStarSystem(ASystemID);
  if Sys = nil then
    Exit;

  BonusPx := GetFactionRelayRangeBonus(AGameState, AFactionID);
  BestRelayRed := 0;

  for I := 0 to AGameState.RelayNodes.Count - 1 do
  begin
    Relay := AGameState.RelayNodes[I];
    if Relay.IsOwnedBy(AFactionID) and Relay.IsOperational then
    begin
      EffRad := Relay.SignalRadius + BonusPx;
      if (Relay.SystemID = ASystemID) or
         (ComputeDistanceSq(Sys.X, Sys.Y, Relay.X, Relay.Y) <= (EffRad * EffRad)) then
      begin
        if Relay.LatencyReduction > BestRelayRed then
          BestRelayRed := Relay.LatencyReduction;
      end;
    end;
  end;

  BestFleetRed := 0;
  for I := 0 to AGameState.Fleets.Count - 1 do
  begin
    Fleet := AGameState.Fleets[I];
    if (not Fleet.IsDestroyed) and (not Fleet.IsMoving) and
       Fleet.IsOwnedBy(AFactionID) and (Fleet.CurrentSystemID = ASystemID) then
    begin
      RedVal := Fleet.GetMaxLatencyReduction(AGameState.Blueprints);
      if RedVal > BestFleetRed then
        BestFleetRed := RedVal;
    end;
  end;

  Result := BestRelayRed + BestFleetRed;
end;

procedure TLatencyEngine.ComputeFactionLatencyMap(AGameState: TGameState;
  const AFactionID: string; out ADist: TIntegerArray);
type
  TAdjEdge = record
    TargetIdx: Integer;
    BaseCost: Integer;
  end;
var
  N, I, J, U, V, BestDist, BestU, EdgeCost, NewDist, CapIdx, EdgeCnt: Integer;
  Visited: array of Boolean;
  SysRed: array of Integer;
  HasDirectRelay: array of Boolean;
  Adj: array of array of TAdjEdge;
  Lane: TSubspaceLane;
  Sys, SysA, SysB: TStarSystem;
  Relay, RelayB: TRelayNode;
  Fleet: TFleet;
  BonusPx, EffRad, EffRadB, MaxRad: Double;
  HasAnySource: Boolean;

  procedure AddEdge(AFrom, ATo, ACost: Integer); inline;
  var
    K: Integer;
  begin
    K := Length(Adj[AFrom]);
    SetLength(Adj[AFrom], K + 1);
    Adj[AFrom][K].TargetIdx := ATo;
    Adj[AFrom][K].BaseCost := ACost;
  end;

begin
  ADist := nil;
  if (AGameState = nil) or (AFactionID = '') then
    Exit;

  N := AGameState.StarSystems.Count;
  if N <= 0 then
    Exit;

  SetLength(ADist, N);
  SetLength(Visited, N);
  SetLength(SysRed, N);
  SetLength(HasDirectRelay, N);
  SetLength(Adj, N);

  for I := 0 to N - 1 do
  begin
    ADist[I] := LATENCY_UNREACHABLE;
    Visited[I] := False;
    SysRed[I] := 0;
    HasDirectRelay[I] := False;
  end;

  BonusPx := GetFactionRelayRangeBonus(AGameState, AFactionID);
  HasAnySource := False;

  { 1. Seed zero-latency sources (Core Worlds & Operational Quantum Relays) }
  for I := 0 to N - 1 do
  begin
    Sys := AGameState.StarSystems[I];
    if Sys.IsOwnedBy(AFactionID) and Sys.IsCoreWorld then
    begin
      ADist[I] := 0;
      HasAnySource := True;
    end;
  end;

  if not HasAnySource then
  begin
    Sys := FindCapitalSystem(AGameState, AFactionID);
    if Sys <> nil then
    begin
      CapIdx := FindSystemIndex(AGameState, Sys.ID);
      if CapIdx >= 0 then
      begin
        ADist[CapIdx] := 0;
        HasAnySource := True;
      end;
    end;
  end;

  { 2. Precompute relay coverage & quantum relay links }
  for I := 0 to AGameState.RelayNodes.Count - 1 do
  begin
    Relay := AGameState.RelayNodes[I];
    if not (Relay.IsOwnedBy(AFactionID) and Relay.IsOperational) then
      Continue;

    EffRad := Relay.SignalRadius + BonusPx;

    for J := 0 to N - 1 do
    begin
      Sys := AGameState.StarSystems[J];
      if Relay.SystemID = Sys.ID then
      begin
        HasDirectRelay[J] := True;
        if Relay.IsQuantum then
        begin
          ADist[J] := 0;
          HasAnySource := True;
        end;
        if Relay.LatencyReduction > SysRed[J] then
          SysRed[J] := Relay.LatencyReduction;
      end
      else if ComputeDistanceSq(Sys.X, Sys.Y, Relay.X, Relay.Y) <= (EffRad * EffRad) then
      begin
        if Relay.LatencyReduction > SysRed[J] then
          SysRed[J] := Relay.LatencyReduction;
      end;
    end;
  end;

  if not HasAnySource then
    Exit;

  { 3. Add stationary fleet uplink latency reductions }
  for I := 0 to AGameState.Fleets.Count - 1 do
  begin
    Fleet := AGameState.Fleets[I];
    if (not Fleet.IsDestroyed) and (not Fleet.IsMoving) and
       Fleet.IsOwnedBy(AFactionID) then
    begin
      U := FindSystemIndex(AGameState, Fleet.CurrentSystemID);
      if U >= 0 then
        Inc(SysRed[U], Fleet.GetMaxLatencyReduction(AGameState.Blueprints));
    end;
  end;

  { 4. Build adjacency graph from Subspace Lanes }
  for I := 0 to AGameState.SubspaceLanes.Count - 1 do
  begin
    Lane := AGameState.SubspaceLanes[I];
    U := FindSystemIndex(AGameState, Lane.FromSystemID);
    V := FindSystemIndex(AGameState, Lane.ToSystemID);
    if (U < 0) or (V < 0) or (U = V) then
      Continue;

    SysA := AGameState.StarSystems[U];
    SysB := AGameState.StarSystems[V];

    EdgeCost := 1;
    if Lane.IsDisrupted then
      Inc(EdgeCost);

    AddEdge(U, V, EdgeCost + Ord(SysB.HasNebula));
    AddEdge(V, U, EdgeCost + Ord(SysA.HasNebula));
  end;

  { 5. Add direct wireless backbone edges between operational friendly relays }
  for I := 0 to AGameState.RelayNodes.Count - 2 do
  begin
    Relay := AGameState.RelayNodes[I];
    if not (Relay.IsOwnedBy(AFactionID) and Relay.IsOperational) then
      Continue;
    U := FindSystemIndex(AGameState, Relay.SystemID);
    if U < 0 then
      Continue;
    EffRad := Relay.SignalRadius + BonusPx;

    for J := I + 1 to AGameState.RelayNodes.Count - 1 do
    begin
      RelayB := AGameState.RelayNodes[J];
      if not (RelayB.IsOwnedBy(AFactionID) and RelayB.IsOperational) then
        Continue;
      V := FindSystemIndex(AGameState, RelayB.SystemID);
      if (V < 0) or (V = U) then
        Continue;
      EffRadB := RelayB.SignalRadius + BonusPx;
      MaxRad := Max(EffRad, EffRadB);

      if ComputeDistanceSq(Relay.X, Relay.Y, RelayB.X, RelayB.Y) <= (MaxRad * MaxRad) then
      begin
        AddEdge(U, V, 0);
        AddEdge(V, U, 0);
      end;
    end;
  end;

  { 6. Dijkstra shortest-latency propagation }
  for I := 0 to N - 1 do
  begin
    BestU := -1;
    BestDist := LATENCY_UNREACHABLE;

    for J := 0 to N - 1 do
    begin
      if (not Visited[J]) and (ADist[J] < BestDist) then
      begin
        BestDist := ADist[J];
        BestU := J;
      end;
    end;

    if BestU < 0 then
      Break;

    Visited[BestU] := True;
    EdgeCnt := Length(Adj[BestU]);
    for J := 0 to EdgeCnt - 1 do
    begin
      V := Adj[BestU][J].TargetIdx;
      if Visited[V] then
        Continue;

      EdgeCost := Adj[BestU][J].BaseCost;
      if EdgeCost > 0 then
      begin
        if HasDirectRelay[V] then
          EdgeCost := Max(0, EdgeCost - SysRed[V])
        else if SysRed[V] > 0 then
          EdgeCost := Max(0, EdgeCost - Min(1, SysRed[V]));
      end;

      NewDist := ADist[BestU] + EdgeCost;
      if NewDist < ADist[V] then
        ADist[V] := NewDist;
    end;
  end;

  { 7. Apply local relay/fleet reduction to final latency values }
  for I := 0 to N - 1 do
  begin
    if (ADist[I] > 0) and (ADist[I] < LATENCY_UNREACHABLE) and (SysRed[I] > 0) then
      ADist[I] := Max(0, ADist[I] - SysRed[I]);

    if ADist[I] > LATENCY_UNREACHABLE then
      ADist[I] := LATENCY_UNREACHABLE;
  end;
end;

function TLatencyEngine.ComputeSystemLatency(AGameState: TGameState;
  const AFactionID, ASystemID: string): Integer;
var
  DistMap: TIntegerArray;
  Idx: Integer;
begin
  Result := LATENCY_UNREACHABLE;
  if (AGameState = nil) or (AFactionID = '') or (ASystemID = '') then
    Exit;

  Idx := FindSystemIndex(AGameState, ASystemID);
  if Idx < 0 then
    Exit;

  ComputeFactionLatencyMap(AGameState, AFactionID, DistMap);
  if Idx < Length(DistMap) then
    Result := DistMap[Idx];
end;

function TLatencyEngine.CalculateOrderLatency(AGameState: TGameState;
  const AFactionID, ASystemID: string): Integer;
begin
  Result := ComputeSystemLatency(AGameState, AFactionID, ASystemID);
end;

function TLatencyEngine.CalculateTelemetryDelay(AGameState: TGameState;
  const AFactionID, ASystemID: string): Integer;
var
  Lat: Integer;
begin
  Lat := ComputeSystemLatency(AGameState, AFactionID, ASystemID);
  if Lat >= LATENCY_UNREACHABLE then
    Result := LATENCY_UNREACHABLE
  else
    Result := Max(0, Lat);
end;

procedure TLatencyEngine.RecalculateForFaction(AGameState: TGameState;
  const AFactionID: string);
var
  DistMap: TIntegerArray;
  I: Integer;
  Sys: TStarSystem;
begin
  if (AGameState = nil) or (AFactionID = '') then
    Exit;

  ComputeFactionLatencyMap(AGameState, AFactionID, DistMap);
  if Length(DistMap) <> AGameState.StarSystems.Count then
    Exit;

  for I := 0 to AGameState.StarSystems.Count - 1 do
  begin
    Sys := AGameState.StarSystems[I];
    if Sys.IsOwnedBy(AFactionID) or (AFactionID = AGameState.PlayerFactionID) then
      Sys.ComputedLatency := DistMap[I];
  end;
end;

procedure TLatencyEngine.RecalculateAllSystems(AGameState: TGameState);
var
  PlayerDist: TIntegerArray;
  I: Integer;
begin
  if AGameState = nil then
    Exit;

  ComputeFactionLatencyMap(AGameState, AGameState.PlayerFactionID, PlayerDist);
  if Length(PlayerDist) <> AGameState.StarSystems.Count then
    Exit;

  for I := 0 to AGameState.StarSystems.Count - 1 do
    AGameState.StarSystems[I].ComputedLatency := PlayerDist[I];
end;

function TLatencyEngine.ComputeNetworkCoverage(AGameState: TGameState;
  const AFactionID: string): Double;
var
  DistMap: TIntegerArray;
  I, OwnedCount, ConnectedCount: Integer;
  Sys: TStarSystem;
begin
  Result := 0.0;
  if (AGameState = nil) or (AFactionID = '') then
    Exit;

  ComputeFactionLatencyMap(AGameState, AFactionID, DistMap);
  if Length(DistMap) <> AGameState.StarSystems.Count then
    Exit;

  OwnedCount := 0;
  ConnectedCount := 0;

  for I := 0 to AGameState.StarSystems.Count - 1 do
  begin
    Sys := AGameState.StarSystems[I];
    if Sys.IsOwnedBy(AFactionID) then
    begin
      Inc(OwnedCount);
      if DistMap[I] < LATENCY_UNREACHABLE then
        Inc(ConnectedCount);
    end;
  end;

  if OwnedCount > 0 then
    Result := (ConnectedCount / OwnedCount) * 100.0;
end;

end.

