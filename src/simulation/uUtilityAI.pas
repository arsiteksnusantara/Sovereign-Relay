unit uUtilityAI;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, fpjson, jsonparser,
  uConstants, uTypes, uGameState,
  uStarSystem, uRelayNode, uGovernor, uShipBlueprint,
  uFleet, uFaction, uSenateResolution,
  uBlueprintValidator, uEconomyEngine, uGovernanceEngine, uCombatEngine;

type
  TAIScoredCandidate = record
    TargetID: string;
    SecondaryID: string;
    Score: Double;
    Rationale: string;
  end;

  TAIFactionContext = record
    FactionID: string;
    SystemsOwned: Integer;
    BorderSystemsCount: Integer;
    CoreSystemID: string;
    TotalFleetPower: Double;
    MaxEnemyFleetPower: Double;
    QueuedShipsCount: Integer;
    QueuedCommandCost: Integer;
    InCreditStress: Boolean;
    NeedsAlloy: Boolean;
    HasActiveThreat: Boolean;
    DifficultyAggressionMult: Double;
    DifficultyEfficiencyMult: Double;
    MaxConcurrentBuilds: Integer;
  end;

  { TUtilityAI }

  TUtilityAI = class
  private
    FEconomy: TEconomyEngine;
    FGovernance: TGovernanceEngine;
    FCombat: TCombatEngine;
    FOwnsEngines: Boolean;
    FLastError: string;
    FDecisionLog: TStringList;

    function FindSystemByID(AGameState: TGameState;
      const ASystemID: string): TStarSystem;
    function FindLaneBetween(AGameState: TGameState;
      const ASysA, ASysB: string): TSubspaceLane;
    function FindRelayAtSystem(AGameState: TGameState;
      const ASystemID: string): TRelayNode;
    function FindGovernorAtSystem(AGameState: TGameState;
      const ASystemID: string): TGovernor;
    function FindStrongestHostileFleetAt(AGameState: TGameState;
      const ASystemID, AFactionID: string): TFleet;
    function FindFirstUnassignedGovernor(AGameState: TGameState;
      const AFactionID: string): TGovernor;

    function GetHostilePowerAtSystem(AGameState: TGameState;
      const ASystemID, AFactionID: string): Double;
    function GetFriendlyPowerAtSystem(AGameState: TGameState;
      const ASystemID, AFactionID: string): Double;
    function IsBorderSystem(AGameState: TGameState;
      ASystem: TStarSystem; const AFactionID: string): Boolean;
    function IsSystemThreatened(AGameState: TGameState;
      ASystem: TStarSystem; const AFactionID: string): Boolean;
    function IsSystemCoveredByFriendlyRelay(AGameState: TGameState;
      ASystem: TStarSystem; const AFactionID: string): Boolean;
    function HasShipyardOrderAtSystem(AGameState: TGameState;
      const AFactionID, ASystemID: string): Boolean;
    function GetFleetHealthRatio(AGameState: TGameState; AFleet: TFleet): Double;

    function ComputeHopDistanceToNearestFrontier(AGameState: TGameState;
      const AStartSystemID, AFactionID: string;
      APreferHostile: Boolean): Integer;

    function BuildFactionContext(AGameState: TGameState;
      AFaction: TFaction): TAIFactionContext;

    function ScoreTechCandidate(AGameState: TGameState; AFaction: TFaction;
      ATech: TTechDef; const ACtx: TAIFactionContext): Double;
    function ScoreDirectiveForSystem(AGameState: TGameState; AFaction: TFaction;
      ASystem: TStarSystem; ADirective: TDirectiveDef;
      const ACtx: TAIFactionContext): Double;
    function ScoreBlueprintForProduction(AFaction: TFaction;
      ABP: TShipBlueprint; const ACtx: TAIFactionContext): Double;
    function ScoreFleetDestination(AGameState: TGameState; AFaction: TFaction;
      AFleet: TFleet; AOriginSys, ATargetSys: TStarSystem;
      const ACtx: TAIFactionContext): Double;
    function ScoreResolutionForFaction(AFaction: TFaction;
      AResolution: TSenateResolution): Double;

    function FindBestUnlockedComponent(AGameState: TGameState;
      AFaction: TFaction; const ACategory, APreferredSubType: string;
      ARequirePositivePower: Boolean = False;
      ARequireNegativeThermal: Boolean = False;
      ARequireThrust: Boolean = False): TComponentDef;
    function TryDesignHullBlueprint(AGameState: TGameState;
      AFaction: TFaction; AHull: THullDef): TShipBlueprint;

    procedure LogDecision(ATurn: Integer; const AFactionCode, AMessage: string);
  public
    constructor Create(AEconomy: TEconomyEngine = nil;
      AGovernance: TGovernanceEngine = nil;
      ACombat: TCombatEngine = nil);
    destructor Destroy; override;

    procedure ClearDecisionLog;
    procedure ProcessAllAIFactions(AGameState: TGameState);
    procedure ProcessFactionTurn(AGameState: TGameState; AFaction: TFaction);

    procedure DecideResearch(AGameState: TGameState; AFaction: TFaction;
      const ACtx: TAIFactionContext);
    procedure DecideBlueprints(AGameState: TGameState; AFaction: TFaction;
      const ACtx: TAIFactionContext);
    procedure DecideRelays(AGameState: TGameState; AFaction: TFaction;
      const ACtx: TAIFactionContext);
    procedure DecideGovernance(AGameState: TGameState; AFaction: TFaction;
      const ACtx: TAIFactionContext);
    procedure DecideShipProduction(AGameState: TGameState; AFaction: TFaction;
      const ACtx: TAIFactionContext);
    procedure DecideFleetOrders(AGameState: TGameState; AFaction: TFaction;
      const ACtx: TAIFactionContext);
    procedure DecideSenateVote(AGameState: TGameState; AFaction: TFaction;
      const ACtx: TAIFactionContext);

    property DecisionLog: TStringList read FDecisionLog;
    property LastError: string read FLastError;
  end;

implementation

{ TUtilityAI }

constructor TUtilityAI.Create(AEconomy: TEconomyEngine;
  AGovernance: TGovernanceEngine; ACombat: TCombatEngine);
begin
  inherited Create;
  FLastError := '';
  FDecisionLog := TStringList.Create;

  if (AEconomy <> nil) and (AGovernance <> nil) and (ACombat <> nil) then
  begin
    FEconomy := AEconomy;
    FGovernance := AGovernance;
    FCombat := ACombat;
    FOwnsEngines := False;
  end
  else
  begin
    if AEconomy <> nil then
      FEconomy := AEconomy
    else
      FEconomy := TEconomyEngine.Create;

    if AGovernance <> nil then
      FGovernance := AGovernance
    else
      FGovernance := TGovernanceEngine.Create;

    if ACombat <> nil then
      FCombat := ACombat
    else
      FCombat := TCombatEngine.Create;

    FOwnsEngines := (AEconomy = nil) and (AGovernance = nil) and (ACombat = nil);
  end;
end;

destructor TUtilityAI.Destroy;
begin
  if FOwnsEngines then
  begin
    FreeAndNil(FCombat);
    FreeAndNil(FGovernance);
    FreeAndNil(FEconomy);
  end;
  FreeAndNil(FDecisionLog);
  inherited Destroy;
end;

procedure TUtilityAI.ClearDecisionLog;
begin
  FDecisionLog.Clear;
end;

procedure TUtilityAI.LogDecision(ATurn: Integer;
  const AFactionCode, AMessage: string);
begin
  if FDecisionLog.Count >= 250 then
    FDecisionLog.Delete(0);
  FDecisionLog.Add(Format('[T%d][%s] %s', [ATurn, AFactionCode, AMessage]));
end;

function TUtilityAI.FindSystemByID(AGameState: TGameState;
  const ASystemID: string): TStarSystem;
var
  I: Integer;
begin
  Result := nil;
  if (AGameState = nil) or (ASystemID = '') then
    Exit;
  for I := 0 to AGameState.StarSystems.Count - 1 do
    if AGameState.StarSystems[I].ID = ASystemID then
      Exit(AGameState.StarSystems[I]);
end;

function TUtilityAI.FindLaneBetween(AGameState: TGameState;
  const ASysA, ASysB: string): TSubspaceLane;
var
  I: Integer;
begin
  Result := nil;
  if (AGameState = nil) or (ASysA = '') or (ASysB = '') then
    Exit;
  for I := 0 to AGameState.SubspaceLanes.Count - 1 do
    if AGameState.SubspaceLanes[I].Connects(ASysA, ASysB) then
      Exit(AGameState.SubspaceLanes[I]);
end;

function TUtilityAI.FindRelayAtSystem(AGameState: TGameState;
  const ASystemID: string): TRelayNode;
var
  I: Integer;
begin
  Result := nil;
  if (AGameState = nil) or (ASystemID = '') then
    Exit;
  for I := 0 to AGameState.RelayNodes.Count - 1 do
    if AGameState.RelayNodes[I].SystemID = ASystemID then
      Exit(AGameState.RelayNodes[I]);
end;

function TUtilityAI.FindGovernorAtSystem(AGameState: TGameState;
  const ASystemID: string): TGovernor;
var
  I: Integer;
begin
  Result := nil;
  if (AGameState = nil) or (ASystemID = '') then
    Exit;
  for I := 0 to AGameState.Governors.Count - 1 do
    if AGameState.Governors[I].AssignedSystemID = ASystemID then
      Exit(AGameState.Governors[I]);
end;

function TUtilityAI.FindStrongestHostileFleetAt(AGameState: TGameState;
  const ASystemID, AFactionID: string): TFleet;
var
  I: Integer;
  F: TFleet;
  Pwr, BestPwr: Double;
begin
  Result := nil;
  BestPwr := -1.0;
  if (AGameState = nil) or (ASystemID = '') then
    Exit;

  for I := 0 to AGameState.Fleets.Count - 1 do
  begin
    F := AGameState.Fleets[I];
    if F.IsDestroyed or F.IsMoving or F.IsOwnedBy(AFactionID) then
      Continue;
    if F.CurrentSystemID <> ASystemID then
      Continue;

    Pwr := F.GetTotalCombatPower(AGameState.Blueprints);
    if Pwr > BestPwr then
    begin
      BestPwr := Pwr;
      Result := F;
    end;
  end;
end;

function TUtilityAI.FindFirstUnassignedGovernor(AGameState: TGameState;
  const AFactionID: string): TGovernor;
var
  I: Integer;
  Gov: TGovernor;
begin
  Result := nil;
  if (AGameState = nil) or (AFactionID = '') then
    Exit;
  for I := 0 to AGameState.Governors.Count - 1 do
  begin
    Gov := AGameState.Governors[I];
    if (Gov.FactionID = AFactionID) and (Gov.AssignedSystemID = '') and
       (not Gov.IsRebellious) then
      Exit(Gov);
  end;
end;

function TUtilityAI.GetHostilePowerAtSystem(AGameState: TGameState;
  const ASystemID, AFactionID: string): Double;
var
  I: Integer;
  F: TFleet;
begin
  Result := 0.0;
  if (AGameState = nil) or (ASystemID = '') then
    Exit;

  for I := 0 to AGameState.Fleets.Count - 1 do
  begin
    F := AGameState.Fleets[I];
    if F.IsDestroyed or F.IsOwnedBy(AFactionID) then
      Continue;

    if ((not F.IsMoving) and (F.CurrentSystemID = ASystemID)) or
       (F.IsMoving and (F.TargetSystemID = ASystemID)) then
      Result := Result + F.GetTotalCombatPower(AGameState.Blueprints);
  end;
end;

function TUtilityAI.GetFriendlyPowerAtSystem(AGameState: TGameState;
  const ASystemID, AFactionID: string): Double;
var
  I: Integer;
  F: TFleet;
begin
  Result := 0.0;
  if (AGameState = nil) or (ASystemID = '') then
    Exit;

  for I := 0 to AGameState.Fleets.Count - 1 do
  begin
    F := AGameState.Fleets[I];
    if F.IsDestroyed or (not F.IsOwnedBy(AFactionID)) then
      Continue;

    if ((not F.IsMoving) and (F.CurrentSystemID = ASystemID)) or
       (F.IsMoving and (F.TargetSystemID = ASystemID)) then
      Result := Result + F.GetTotalCombatPower(AGameState.Blueprints);
  end;
end;

function TUtilityAI.IsBorderSystem(AGameState: TGameState;
  ASystem: TStarSystem; const AFactionID: string): Boolean;
var
  I: Integer;
  Neighbor: TStarSystem;
begin
  Result := False;
  if (AGameState = nil) or (ASystem = nil) then
    Exit;

  for I := 0 to ASystem.ConnectedSystemIDs.Count - 1 do
  begin
    Neighbor := FindSystemByID(AGameState, ASystem.ConnectedSystemIDs[I]);
    if (Neighbor <> nil) and (not Neighbor.IsOwnedBy(AFactionID)) then
      Exit(True);
  end;
end;

function TUtilityAI.IsSystemThreatened(AGameState: TGameState;
  ASystem: TStarSystem; const AFactionID: string): Boolean;
var
  I: Integer;
  NeighborID: string;
begin
  Result := False;
  if (AGameState = nil) or (ASystem = nil) then
    Exit;

  if GetHostilePowerAtSystem(AGameState, ASystem.ID, AFactionID) > 0.0 then
    Exit(True);

  for I := 0 to ASystem.ConnectedSystemIDs.Count - 1 do
  begin
    NeighborID := ASystem.ConnectedSystemIDs[I];
    if GetHostilePowerAtSystem(AGameState, NeighborID, AFactionID) > 0.0 then
      Exit(True);
  end;
end;

function TUtilityAI.IsSystemCoveredByFriendlyRelay(AGameState: TGameState;
  ASystem: TStarSystem; const AFactionID: string): Boolean;
var
  I: Integer;
  Relay: TRelayNode;
begin
  Result := False;
  if (AGameState = nil) or (ASystem = nil) then
    Exit;

  if ASystem.IsCoreWorld and ASystem.IsOwnedBy(AFactionID) then
    Exit(True);

  for I := 0 to AGameState.RelayNodes.Count - 1 do
  begin
    Relay := AGameState.RelayNodes[I];
    if Relay.IsOwnedBy(AFactionID) and Relay.IsOperational then
    begin
      if (Relay.SystemID = ASystem.ID) or Relay.CoversPoint(ASystem.X, ASystem.Y) then
        Exit(True);
    end;
  end;
end;

function TUtilityAI.HasShipyardOrderAtSystem(AGameState: TGameState;
  const AFactionID, ASystemID: string): Boolean;
var
  I: Integer;
begin
  Result := False;
  if AGameState = nil then
    Exit;
  for I := 0 to AGameState.ShipyardQueue.Count - 1 do
    if (AGameState.ShipyardQueue[I].FactionID = AFactionID) and
       (AGameState.ShipyardQueue[I].SystemID = ASystemID) then
      Exit(True);
end;

function TUtilityAI.GetFleetHealthRatio(AGameState: TGameState;
  AFleet: TFleet): Double;
var
  I: Integer;
  Grp: TFleetShipGroup;
  BP: TShipBlueprint;
  CurSum, MaxSum: Double;
begin
  Result := 1.0;
  if (AGameState = nil) or (AFleet = nil) then
    Exit;

  CurSum := 0.0;
  MaxSum := 0.0;
  for I := 0 to AFleet.Ships.Count - 1 do
  begin
    Grp := AFleet.Ships[I];
    if Grp.IsDestroyed then
      Continue;
    BP := FindBlueprintByID(AGameState.Blueprints, Grp.BlueprintID);
    if BP = nil then
      Continue;

    CurSum := CurSum + Grp.CurrentHP;
    MaxSum := MaxSum + Grp.GetMaxTotalHP(BP);
  end;

  if MaxSum > 0.0 then
    Result := EnsureRange(CurSum / MaxSum, 0.0, 1.0);
end;

function TUtilityAI.ComputeHopDistanceToNearestFrontier(AGameState: TGameState;
  const AStartSystemID, AFactionID: string; APreferHostile: Boolean): Integer;
var
  Visited: TStringList;
  QueueIDs: array of string;
  QueueDist: array of Integer;
  Head, Tail, I, CurDist: Integer;
  CurID, NextID: string;
  CurSys, NextSys: TStarSystem;
  IsTarget: Boolean;
begin
  Result := 99;
  if (AGameState = nil) or (AStartSystemID = '') then
    Exit;

  Visited := TStringList.Create;
  Visited.Sorted := True;
  Visited.Duplicates := dupIgnore;
  try
    SetLength(QueueIDs, 64);
    SetLength(QueueDist, 64);
    Head := 0;
    Tail := 0;

    QueueIDs[Tail] := AStartSystemID;
    QueueDist[Tail] := 0;
    Inc(Tail);
    Visited.Add(AStartSystemID);

    while Head < Tail do
    begin
      CurID := QueueIDs[Head];
      CurDist := QueueDist[Head];
      Inc(Head);

      CurSys := FindSystemByID(AGameState, CurID);
      if CurSys = nil then
        Continue;

      if CurDist > 0 then
      begin
        if APreferHostile then
          IsTarget := (not CurSys.IsNeutral) and (not CurSys.IsOwnedBy(AFactionID))
        else
          IsTarget := not CurSys.IsOwnedBy(AFactionID);

        if IsTarget then
          Exit(CurDist);
      end;

      if CurDist >= 8 then
        Continue;

      for I := 0 to CurSys.ConnectedSystemIDs.Count - 1 do
      begin
        NextID := CurSys.ConnectedSystemIDs[I];
        if Visited.IndexOf(NextID) >= 0 then
          Continue;

        NextSys := FindSystemByID(AGameState, NextID);
        if NextSys = nil then
          Continue;

        if Tail >= Length(QueueIDs) then
        begin
          SetLength(QueueIDs, Length(QueueIDs) * 2);
          SetLength(QueueDist, Length(QueueDist) * 2);
        end;

        Visited.Add(NextID);
        QueueIDs[Tail] := NextID;
        QueueDist[Tail] := CurDist + 1;
        Inc(Tail);
      end;
    end;
  finally
    Visited.Free;
  end;
end;

function TUtilityAI.BuildFactionContext(AGameState: TGameState;
  AFaction: TFaction): TAIFactionContext;
var
  I: Integer;
  Sys: TStarSystem;
  F: TFleet;
  Order: TShipyardOrder;
  BP: TShipBlueprint;
  Pwr: Double;
begin
  FillChar(Result, SizeOf(Result), 0);
  if (AGameState = nil) or (AFaction = nil) then
    Exit;

  Result.FactionID := AFaction.ID;
  Result.DifficultyAggressionMult := 1.0;
  Result.DifficultyEfficiencyMult := 1.0;
  Result.MaxConcurrentBuilds := 2;

  if SameText(AGameState.Difficulty, DIFFICULTY_HARD) then
  begin
    Result.DifficultyAggressionMult := 1.15;
    Result.DifficultyEfficiencyMult := 1.10;
    Result.MaxConcurrentBuilds := 3;
  end
  else if SameText(AGameState.Difficulty, DIFFICULTY_CHANCELLOR) then
  begin
    Result.DifficultyAggressionMult := 1.28;
    Result.DifficultyEfficiencyMult := 1.20;
    Result.MaxConcurrentBuilds := 3;
  end;

  for I := 0 to AGameState.StarSystems.Count - 1 do
  begin
    Sys := AGameState.StarSystems[I];
    if not Sys.IsOwnedBy(AFaction.ID) then
      Continue;

    Inc(Result.SystemsOwned);
    if Sys.IsCoreWorld then
      Result.CoreSystemID := Sys.ID;
    if IsBorderSystem(AGameState, Sys, AFaction.ID) then
      Inc(Result.BorderSystemsCount);
    if IsSystemThreatened(AGameState, Sys, AFaction.ID) then
      Result.HasActiveThreat := True;
  end;

  for I := 0 to AGameState.Fleets.Count - 1 do
  begin
    F := AGameState.Fleets[I];
    if F.IsDestroyed then
      Continue;
    Pwr := F.GetTotalCombatPower(AGameState.Blueprints);
    if F.IsOwnedBy(AFaction.ID) then
      Result.TotalFleetPower := Result.TotalFleetPower + Pwr
    else if Pwr > Result.MaxEnemyFleetPower then
      Result.MaxEnemyFleetPower := Pwr;
  end;

  for I := 0 to AGameState.ShipyardQueue.Count - 1 do
  begin
    Order := AGameState.ShipyardQueue[I];
    if Order.FactionID <> AFaction.ID then
      Continue;
    Inc(Result.QueuedShipsCount);
    BP := FindBlueprintByID(AGameState.Blueprints, Order.BlueprintID);
    if BP <> nil then
      Inc(Result.QueuedCommandCost, BP.CommandCost)
    else
      Inc(Result.QueuedCommandCost, 1);
  end;

  Result.InCreditStress := (AFaction.Credits < 300.0) or (AFaction.NetCreditsPerTurn < 15.0);
  Result.NeedsAlloy := (AFaction.Alloy < 260.0) or (Result.HasActiveThreat and (AFaction.Alloy < 450.0));
end;

function TUtilityAI.ScoreTechCandidate(AGameState: TGameState;
  AFaction: TFaction; ATech: TTechDef; const ACtx: TAIFactionContext): Double;
var
  I: Integer;
  Comp: TComponentDef;
  CostFactor, ProgressRatio: Double;
begin
  Result := 0.0;
  if (AGameState = nil) or (AFaction = nil) or (ATech = nil) then
    Exit;

  CostFactor := 100.0 / Max(80.0, ATech.ResearchCost);
  Result := 25.0 + (CostFactor * 35.0) - ((ATech.Tier - 1) * 4.0);

  if SameText(ATech.Branch, 'Weapons') then
    Result := Result + (AFaction.AIProfile.WeightAggression * 32.0)
  else if SameText(ATech.Branch, 'Hulls') then
    Result := Result + ((AFaction.AIProfile.WeightAggression + AFaction.AIProfile.WeightExpansion) * 18.0)
  else if SameText(ATech.Branch, 'Subspace') then
    Result := Result + ((AFaction.AIProfile.WeightExpansion + AFaction.AIProfile.WeightSenate) * 18.0)
  else if SameText(ATech.Branch, 'Systems') then
    Result := Result + ((AFaction.AIProfile.WeightEconomy + AFaction.AIProfile.WeightAggression) * 14.0);

  for I := 0 to ATech.UnlockComponents.Count - 1 do
  begin
    Comp := FindComponentDefByID(AGameState.Components, ATech.UnlockComponents[I]);
    if Comp = nil then
      Continue;

    if SameText(Comp.SubType, AFaction.AIProfile.PreferredWeapon) then
      Result := Result + 28.0
    else if SameText(Comp.SubType, AFaction.AIProfile.PreferredDefense) then
      Result := Result + 22.0
    else if SameText(Comp.SubType, 'Reactor') or SameText(Comp.SubType, 'Thruster') then
      Result := Result + 14.0;
  end;

  if ATech.UnlockHulls.Count > 0 then
    Result := Result + 22.0;

  if ATech.CommandCapacityBonus > 0 then
  begin
    Result := Result + (ATech.CommandCapacityBonus * 4.0);
    if AFaction.GetAvailableCommandCapacity <= 3 then
      Result := Result + 18.0;
  end;

  if ATech.LeveragePerTurn > 0 then
    Result := Result + (AFaction.AIProfile.WeightSenate * ATech.LeveragePerTurn * 3.0);

  if ATech.QuantumRelayUnlocked then
    Result := Result + 40.0 + (ACtx.SystemsOwned * 2.5);

  if ATech.ResearchCost > 0.0 then
  begin
    ProgressRatio := AFaction.GetTechProgress(ATech.ID) / ATech.ResearchCost;
    Result := Result + (ProgressRatio * 30.0);
  end;
end;

procedure TUtilityAI.DecideResearch(AGameState: TGameState; AFaction: TFaction;
  const ACtx: TAIFactionContext);
var
  I: Integer;
  Tech, BestTech: TTechDef;
  Score, BestScore: Double;
begin
  if (AGameState = nil) or (AFaction = nil) then
    Exit;

  if (AFaction.ActiveTechID <> '') and (not AFaction.HasUnlockedTech(AFaction.ActiveTechID)) then
    Exit;

  BestTech := nil;
  BestScore := -1.0;

  for I := 0 to AGameState.Technologies.Count - 1 do
  begin
    Tech := AGameState.Technologies[I];
    if not FEconomy.CanResearchTech(AGameState, AFaction, Tech) then
      Continue;

    Score := ScoreTechCandidate(AGameState, AFaction, Tech, ACtx);
    if Score > BestScore then
    begin
      BestScore := Score;
      BestTech := Tech;
    end;
  end;

  if BestTech <> nil then
  begin
    if FEconomy.StartResearch(AGameState, AFaction, BestTech.ID) then
      LogDecision(AGameState.CurrentTurn, AFaction.Code,
        Format('RESEARCH -> %s (Score %.1f)', [BestTech.Code, BestScore]));
  end;
end;

function TUtilityAI.FindBestUnlockedComponent(AGameState: TGameState;
  AFaction: TFaction; const ACategory, APreferredSubType: string;
  ARequirePositivePower, ARequireNegativeThermal,
  ARequireThrust: Boolean): TComponentDef;
var
  I: Integer;
  Comp: TComponentDef;
  Score, BestScore: Double;
begin
  Result := nil;
  BestScore := -1e9;
  if (AGameState = nil) or (AFaction = nil) then
    Exit;

  for I := 0 to AGameState.Components.Count - 1 do
  begin
    Comp := AGameState.Components[I];
    if not SameText(Comp.Category, ACategory) then
      Continue;
    if (Comp.UnlockTech <> '') and (not AFaction.HasUnlockedTech(Comp.UnlockTech)) then
      Continue;

    if ARequirePositivePower and (Comp.PowerDelta <= 0) then
      Continue;
    if ARequireNegativeThermal and (Comp.ThermalDelta >= 0) then
      Continue;
    if ARequireThrust and (Comp.Thrust <= 0.0) then
      Continue;

    Score := 0.0;
    if ARequirePositivePower then
      Score := Comp.PowerDelta * 10.0
    else if ARequireNegativeThermal then
      Score := Abs(Comp.ThermalDelta) * 10.0
    else if ARequireThrust then
      Score := Comp.Thrust
    else if Comp.IsWeapon then
      Score := Comp.GetEffectiveDPS * 10.0 + (Comp.Range * 5.0)
    else if Comp.IsDefense then
      Score := Comp.ArmorHP + (Comp.ShieldHP * 1.2) + (Comp.PDRating * 3.0)
    else
      Score := (Comp.LatencyReduction * 25.0) + (Comp.SensorBonus * 10.0);

    if (APreferredSubType <> '') and SameText(Comp.SubType, APreferredSubType) then
      Score := Score + 100.0;

    if Score > BestScore then
    begin
      BestScore := Score;
      Result := Comp;
    end;
  end;
end;

function TUtilityAI.TryDesignHullBlueprint(AGameState: TGameState;
  AFaction: TFaction; AHull: THullDef): TShipBlueprint;
var
  BP: TShipBlueprint;
  ReactorComp, ThrusterComp, RadiatorComp, WeaponComp, DefComp, AuxComp: TComponentDef;
  Col, Row, TargetWeapons, TargetDefenses, PlacedCount, Guard: Integer;
  Rot: Boolean;
begin
  Result := nil;
  if (AGameState = nil) or (AFaction = nil) or (AHull = nil) then
    Exit;

  ReactorComp := FindBestUnlockedComponent(AGameState, AFaction, 'Utility', 'Reactor', True, False, False);
  ThrusterComp := FindBestUnlockedComponent(AGameState, AFaction, 'Utility', 'Thruster', False, False, True);
  RadiatorComp := FindBestUnlockedComponent(AGameState, AFaction, 'Utility', 'Radiator', False, True, False);
  WeaponComp := FindBestUnlockedComponent(AGameState, AFaction, 'Weapon', AFaction.AIProfile.PreferredWeapon);
  DefComp := FindBestUnlockedComponent(AGameState, AFaction, 'Defense', AFaction.AIProfile.PreferredDefense);
  AuxComp := FindBestUnlockedComponent(AGameState, AFaction, 'Utility', 'Transceiver');

  if (ReactorComp = nil) or (ThrusterComp = nil) or (WeaponComp = nil) then
    Exit;

  BP := TShipBlueprint.Create;
  try
    BP.ID := Format('bp_%s_%s_t%d',
      [LowerCase(AFaction.Code), LowerCase(AHull.Code), AGameState.CurrentTurn]);
    BP.FactionID := AFaction.ID;
    BP.Name := Format('%s %s Mk-%d',
      [AFaction.Code, AHull.Name, AGameState.Blueprints.Count + 1]);
    BP.HullID := AHull.ID;
    BP.IsActive := True;

    { Core reactor & propulsion }
    if TBlueprintValidator.FindFirstValidSlot(AHull, BP, AGameState.Components,
       ReactorComp, Col, Row, Rot, True, AFaction) then
      TBlueprintValidator.TryPlaceComponent(AHull, BP, AGameState.Components,
        ReactorComp.ID, Col, Row, Rot, AFaction);

    if TBlueprintValidator.FindFirstValidSlot(AHull, BP, AGameState.Components,
       ThrusterComp, Col, Row, Rot, True, AFaction) then
      TBlueprintValidator.TryPlaceComponent(AHull, BP, AGameState.Components,
        ThrusterComp.ID, Col, Row, Rot, AFaction);

    { Additional thrusters for heavier hulls }
    Guard := 0;
    while (BP.GetThrustToMassRatio < (BP_MIN_THRUST_MASS_RATIO + 0.15)) and (Guard < 4) do
    begin
      Inc(Guard);
      if TBlueprintValidator.FindFirstValidSlot(AHull, BP, AGameState.Components,
         ThrusterComp, Col, Row, Rot, True, AFaction) then
        TBlueprintValidator.TryPlaceComponent(AHull, BP, AGameState.Components,
          ThrusterComp.ID, Col, Row, Rot, AFaction)
      else
        Break;
    end;

    { Primary weapon hardpoints }
    TargetWeapons := Max(1, AHull.CommandCost);
    PlacedCount := 0;
    while PlacedCount < TargetWeapons do
    begin
      if TBlueprintValidator.FindFirstValidSlot(AHull, BP, AGameState.Components,
         WeaponComp, Col, Row, Rot, True, AFaction) then
      begin
        TBlueprintValidator.TryPlaceComponent(AHull, BP, AGameState.Components,
          WeaponComp.ID, Col, Row, Rot, AFaction);
        Inc(PlacedCount);
      end
      else
        Break;
    end;

    { Primary defense modules }
    if DefComp <> nil then
    begin
      TargetDefenses := Max(1, AHull.CommandCost);
      PlacedCount := 0;
      while PlacedCount < TargetDefenses do
      begin
        if TBlueprintValidator.FindFirstValidSlot(AHull, BP, AGameState.Components,
           DefComp, Col, Row, Rot, True, AFaction) then
        begin
          TBlueprintValidator.TryPlaceComponent(AHull, BP, AGameState.Components,
            DefComp.ID, Col, Row, Rot, AFaction);
          Inc(PlacedCount);
        end
        else
          Break;
      end;
    end;

    { Transceiver for reduced latency }
    if AuxComp <> nil then
    begin
      if TBlueprintValidator.FindFirstValidSlot(AHull, BP, AGameState.Components,
         AuxComp, Col, Row, Rot, True, AFaction) then
        TBlueprintValidator.TryPlaceComponent(AHull, BP, AGameState.Components,
          AuxComp.ID, Col, Row, Rot, AFaction);
    end;

    { Balance power deficit }
    Guard := 0;
    while BP.IsPowerDeficit and (Guard < 4) do
    begin
      Inc(Guard);
      if TBlueprintValidator.FindFirstValidSlot(AHull, BP, AGameState.Components,
         ReactorComp, Col, Row, Rot, True, AFaction) then
        TBlueprintValidator.TryPlaceComponent(AHull, BP, AGameState.Components,
          ReactorComp.ID, Col, Row, Rot, AFaction)
      else
        Break;
    end;

    { Balance thermal load }
    if RadiatorComp <> nil then
    begin
      Guard := 0;
      while BP.IsOverheated and (Guard < 4) do
      begin
        Inc(Guard);
        if TBlueprintValidator.FindFirstValidSlot(AHull, BP, AGameState.Components,
           RadiatorComp, Col, Row, Rot, True, AFaction) then
          TBlueprintValidator.TryPlaceComponent(AHull, BP, AGameState.Components,
            RadiatorComp.ID, Col, Row, Rot, AFaction)
        else
          Break;
      end;
    end;

    if TBlueprintValidator.ValidateAndApply(BP, AGameState.Hulls,
       AGameState.Components, AFaction) then
    begin
      AGameState.Blueprints.Add(BP);
      Result := BP;
    end
    else
      BP.Free;
  except
    BP.Free;
    Result := nil;
  end;
end;

procedure TUtilityAI.DecideBlueprints(AGameState: TGameState;
  AFaction: TFaction; const ACtx: TAIFactionContext);
var
  I, J: Integer;
  Hull: THullDef;
  HasHullBP: Boolean;
  NewBP: TShipBlueprint;
begin
  if (AGameState = nil) or (AFaction = nil) then
    Exit;

  for I := 0 to AGameState.Hulls.Count - 1 do
  begin
    Hull := AGameState.Hulls[I];
    if (Hull.UnlockTech <> '') and (not AFaction.HasUnlockedTech(Hull.UnlockTech)) then
      Continue;

    HasHullBP := False;
    for J := 0 to AGameState.Blueprints.Count - 1 do
    begin
      if (AGameState.Blueprints[J].FactionID = AFaction.ID) and
         AGameState.Blueprints[J].IsActive and
         (AGameState.Blueprints[J].HullID = Hull.ID) then
      begin
        HasHullBP := True;
        Break;
      end;
    end;

    if not HasHullBP then
    begin
      NewBP := TryDesignHullBlueprint(AGameState, AFaction, Hull);
      if NewBP <> nil then
      begin
        LogDecision(AGameState.CurrentTurn, AFaction.Code,
          Format('BLUEPRINT -> Designed %s (Rating %.0f)',
            [NewBP.Name, NewBP.GetCombatRating]));
        Exit;
      end;
    end;
  end;

  if ACtx.SystemsOwned < 0 then
    Exit;
end;

procedure TUtilityAI.DecideRelays(AGameState: TGameState; AFaction: TFaction;
  const ACtx: TAIFactionContext);
var
  I: Integer;
  Relay: TRelayNode;
  Sys, BestSys: TStarSystem;
  Score, BestScore: Double;
begin
  if (AGameState = nil) or (AFaction = nil) then
    Exit;

  { 1. Repair damaged relays first }
  for I := 0 to AGameState.RelayNodes.Count - 1 do
  begin
    Relay := AGameState.RelayNodes[I];
    if Relay.IsOwnedBy(AFaction.ID) and (Relay.Integrity < RELAY_THRESHOLD_DEGRADED) then
    begin
      if AFaction.CanAfford(0.0, RELAY_REPAIR_COST_ALLOY) then
      begin
        if FEconomy.RepairRelayNode(AGameState, AFaction.ID, Relay.ID) then
        begin
          LogDecision(AGameState.CurrentTurn, AFaction.Code,
            Format('RELAY -> Repaired %s (%.0f%%)', [Relay.Name, Relay.Integrity]));
          Exit;
        end;
      end;
    end;
  end;

  { 2. Expand relay network if resources comfortably exceed threshold }
  if ACtx.InCreditStress then
    Exit;
  if not AFaction.CanAfford(RELAY_BUILD_COST_CREDITS + 150.0,
     RELAY_BUILD_COST_ALLOY + 120.0) then
    Exit;

  BestSys := nil;
  BestScore := 25.0;

  for I := 0 to AGameState.StarSystems.Count - 1 do
  begin
    Sys := AGameState.StarSystems[I];
    if (not Sys.IsOwnedBy(AFaction.ID)) or Sys.IsCoreWorld then
      Continue;
    if FindRelayAtSystem(AGameState, Sys.ID) <> nil then
      Continue;

    Score := 0.0;
    if not IsSystemCoveredByFriendlyRelay(AGameState, Sys, AFaction.ID) then
      Score := Score + 45.0;
    if IsBorderSystem(AGameState, Sys, AFaction.ID) then
      Score := Score + (AFaction.AIProfile.WeightExpansion * 25.0);
    if Sys.HasNebula then
      Score := Score + 10.0;

    Score := Score + (Sys.BaseCredits + Sys.BaseAlloy + Sys.BaseResearch) * 0.15;

    if Score > BestScore then
    begin
      BestScore := Score;
      BestSys := Sys;
    end;
  end;

  if BestSys <> nil then
  begin
    Relay := FEconomy.BuildRelayNode(AGameState, AFaction.ID, BestSys.ID);
    if Relay <> nil then
      LogDecision(AGameState.CurrentTurn, AFaction.Code,
        Format('RELAY -> Built %s at %s', [Relay.Name, BestSys.Name]));
  end;
end;

function TUtilityAI.ScoreDirectiveForSystem(AGameState: TGameState;
  AFaction: TFaction; ASystem: TStarSystem; ADirective: TDirectiveDef;
  const ACtx: TAIFactionContext): Double;
var
  Gov: TGovernor;
  IsBorder, IsThreat: Boolean;
begin
  Result := 0.0;
  if (AGameState = nil) or (AFaction = nil) or (ASystem = nil) or
     (ADirective = nil) then
    Exit;

  Gov := FindGovernorAtSystem(AGameState, ASystem.ID);
  IsBorder := IsBorderSystem(AGameState, ASystem, AFaction.ID);
  IsThreat := IsSystemThreatened(AGameState, ASystem, AFaction.ID);

  Result := 15.0;

  { Resource & strategic fit }
  if ADirective.AlloyMult > 1.1 then
  begin
    Result := Result + (ASystem.BaseAlloy * 0.55) +
      (AFaction.AIProfile.WeightAggression * 28.0);
    if ACtx.NeedsAlloy then
      Result := Result + 22.0;
  end;

  if ADirective.ResearchMult > 1.1 then
  begin
    Result := Result + (ASystem.BaseResearch * 0.65) +
      (AFaction.AIProfile.WeightEconomy * 15.0);
    if ASystem.IsCoreWorld then
      Result := Result + 14.0;
  end;

  if (ADirective.CreditsMult > 1.05) or (ADirective.CreditsFlat > 0.0) then
  begin
    Result := Result + (ASystem.BaseCredits * 0.35) +
      (AFaction.AIProfile.WeightEconomy * 24.0);
    if ACtx.InCreditStress then
      Result := Result + 42.0;
  end;

  if ADirective.OrbitalDefenseMult > 1.1 then
  begin
    if IsThreat then
      Result := Result + 45.0
    else if IsBorder then
      Result := Result + 24.0
    else
      Result := Result - 8.0;
  end;

  { Command capacity & upkeep drag }
  if (AFaction.GetAvailableCommandCapacity <= 1) and
     (ADirective.ID <> ASystem.ActiveDirectiveID) then
    Result := Result - (ADirective.CommandCost * 18.0);

  if ACtx.InCreditStress then
    Result := Result - (ADirective.CreditsUpkeep * 0.55);

  { Governor ideology & stability }
  if Gov <> nil then
  begin
    Result := Result + (FGovernance.GetDirectiveIdeologyAffinity(ADirective, Gov.Ideology) * 5.0);

    if (Gov.Loyalty < 50.0) and ((ADirective.LoyaltyDelta < 0.0) or (ADirective.OnEnactLoyaltyDelta < 0.0)) then
      Result := Result - 35.0;

    if (Gov.Corruption > 40.0) and (ADirective.CorruptionDelta > 1.0) then
      Result := Result - 25.0;
  end;
end;

procedure TUtilityAI.DecideGovernance(AGameState: TGameState;
  AFaction: TFaction; const ACtx: TAIFactionContext);
var
  I, J: Integer;
  Sys: TStarSystem;
  Gov, FreeGov: TGovernor;
  CurDir, CandDir, BestDir: TDirectiveDef;
  CurScore, CandScore, BestScore: Double;
begin
  if (AGameState = nil) or (AFaction = nil) then
    Exit;

  { 1. Stabilize existing governors (Audit corruption / Commend low loyalty) }
  for I := 0 to AGameState.Governors.Count - 1 do
  begin
    Gov := AGameState.Governors[I];
    if (Gov.FactionID <> AFaction.ID) or (Gov.AssignedSystemID = '') then
      Continue;

    if (Gov.Loyalty <= 42.0) and
       AFaction.CanAfford(GOV_ACTION_COMMEND_CREDITS + 100.0, 0.0, GOV_ACTION_COMMEND_LEVERAGE) then
    begin
      if FGovernance.CommendGovernor(AGameState, AFaction.ID, Gov.ID) then
      begin
        LogDecision(AGameState.CurrentTurn, AFaction.Code,
          Format('GOVERNANCE -> Commended Gov. %s', [Gov.Name]));
        Break;
      end;
    end
    else if (Gov.Corruption >= 42.0) and (Gov.Loyalty >= 50.0) and
       AFaction.CanAfford(GOV_ACTION_AUDIT_CREDITS + 100.0, 0.0, GOV_ACTION_AUDIT_LEVERAGE) then
    begin
      if FGovernance.AuditGovernor(AGameState, AFaction.ID, Gov.ID) then
      begin
        LogDecision(AGameState.CurrentTurn, AFaction.Code,
          Format('GOVERNANCE -> Audited Gov. %s', [Gov.Name]));
        Break;
      end;
    end;
  end;

  { 2. Ensure owned systems have governors & optimal directives }
  for I := 0 to AGameState.StarSystems.Count - 1 do
  begin
    Sys := AGameState.StarSystems[I];
    if not Sys.IsOwnedBy(AFaction.ID) then
      Continue;

    { Assign or recruit governor if vacant }
    if Sys.GovernorID = '' then
    begin
      FreeGov := FindFirstUnassignedGovernor(AGameState, AFaction.ID);
      if FreeGov <> nil then
        FGovernance.AssignGovernor(AGameState, AFaction.ID, FreeGov.ID, Sys.ID)
      else if (not ACtx.InCreditStress) and
              AFaction.CanAfford(GOV_ACTION_RECRUIT_CREDITS + 200.0, 0.0) then
      begin
        FreeGov := FGovernance.RecruitGovernor(AGameState, AFaction.ID, Sys.ID);
        if FreeGov <> nil then
          LogDecision(AGameState.CurrentTurn, AFaction.Code,
            Format('GOVERNANCE -> Recruited Gov. %s for %s', [FreeGov.Name, Sys.Name]));
      end;
    end;

    { Evaluate directives (skip if one is already in transit) }
    if Sys.HasPendingDirective then
      Continue;

    CurDir := nil;
    CurScore := 10.0;
    if Sys.ActiveDirectiveID <> '' then
    begin
      for J := 0 to AGameState.Directives.Count - 1 do
        if AGameState.Directives[J].ID = Sys.ActiveDirectiveID then
        begin
          CurDir := AGameState.Directives[J];
          Break;
        end;
      if CurDir <> nil then
        CurScore := ScoreDirectiveForSystem(AGameState, AFaction, Sys, CurDir, ACtx);
    end;

    BestDir := CurDir;
    BestScore := CurScore;

    for J := 0 to AGameState.Directives.Count - 1 do
    begin
      CandDir := AGameState.Directives[J];
      if (CurDir <> nil) and (CandDir.ID = CurDir.ID) then
        Continue;

      CandScore := ScoreDirectiveForSystem(AGameState, AFaction, Sys, CandDir, ACtx);
      if CandScore > (BestScore + 12.0) then
      begin
        BestScore := CandScore;
        BestDir := CandDir;
      end;
    end;

    if (BestDir <> nil) and ((CurDir = nil) or (BestDir.ID <> CurDir.ID)) then
    begin
      if FGovernance.IssueDirective(AGameState, AFaction.ID, Sys.ID, BestDir.ID) then
        LogDecision(AGameState.CurrentTurn, AFaction.Code,
          Format('DIRECTIVE -> %s at %s (Score %.1f)',
            [BestDir.Code, Sys.Name, BestScore]));
    end;
  end;
end;

function TUtilityAI.ScoreBlueprintForProduction(AFaction: TFaction;
  ABP: TShipBlueprint; const ACtx: TAIFactionContext): Double;
var
  AvailCmd: Integer;
begin
  Result := -1.0;
  if (AFaction = nil) or (ABP = nil) or (not ABP.IsActive) or (not ABP.IsValid) then
    Exit;

  AvailCmd := AFaction.GetAvailableCommandCapacity - ACtx.QueuedCommandCost;
  if ABP.CommandCost > AvailCmd then
    Exit;

  if not AFaction.CanAfford(ABP.CostCredits, ABP.CostAlloy) then
    Exit;

  Result := ABP.GetCombatRating / Max(20.0, ABP.CostAlloy * 0.40);
  Result := Result + (ABP.CommandCost * 4.0);

  if SameText(ABP.GetDominantWeaponType, AFaction.AIProfile.PreferredWeapon) then
    Result := Result + 12.0;

  if ACtx.HasActiveThreat and (ABP.BuildTurns <= 3) then
    Result := Result + 10.0;
end;

procedure TUtilityAI.DecideShipProduction(AGameState: TGameState;
  AFaction: TFaction; const ACtx: TAIFactionContext);
var
  I: Integer;
  BP, BestBP: TShipBlueprint;
  Sys, BestSys: TStarSystem;
  Score, BestScore, SysScore, BestSysScore: Double;
begin
  if (AGameState = nil) or (AFaction = nil) then
    Exit;

  if ACtx.QueuedShipsCount >= ACtx.MaxConcurrentBuilds then
    Exit;

  if ACtx.InCreditStress and (not ACtx.HasActiveThreat) then
    Exit;

  if (AFaction.GetAvailableCommandCapacity - ACtx.QueuedCommandCost) <= 0 then
    Exit;

  { Pick best affordable blueprint }
  BestBP := nil;
  BestScore := -1.0;
  for I := 0 to AGameState.Blueprints.Count - 1 do
  begin
    BP := AGameState.Blueprints[I];
    if BP.FactionID <> AFaction.ID then
      Continue;

    Score := ScoreBlueprintForProduction(AFaction, BP, ACtx);
    if Score > BestScore then
    begin
      BestScore := Score;
      BestBP := BP;
    end;
  end;

  if BestBP = nil then
    Exit;

  { Pick best owned system not already building }
  BestSys := nil;
  BestSysScore := -1e9;
  for I := 0 to AGameState.StarSystems.Count - 1 do
  begin
    Sys := AGameState.StarSystems[I];
    if not Sys.IsOwnedBy(AFaction.ID) then
      Continue;
    if HasShipyardOrderAtSystem(AGameState, AFaction.ID, Sys.ID) then
      Continue;

    SysScore := Sys.BaseAlloy + (Ord(Sys.IsCoreWorld) * 35.0);
    if Sys.ActiveDirectiveID = DIRECTIVE_ID_WAR then
      SysScore := SysScore + 25.0;
    if IsBorderSystem(AGameState, Sys, AFaction.ID) then
      SysScore := SysScore + 12.0;

    if SysScore > BestSysScore then
    begin
      BestSysScore := SysScore;
      BestSys := Sys;
    end;
  end;

  if BestSys <> nil then
  begin
    if FEconomy.QueueShipConstruction(AGameState, AFaction.ID, BestSys.ID, BestBP.ID) then
      LogDecision(AGameState.CurrentTurn, AFaction.Code,
        Format('SHIPYARD -> Queued %s at %s', [BestBP.Name, BestSys.Name]));
  end;
end;

function TUtilityAI.ScoreFleetDestination(AGameState: TGameState;
  AFaction: TFaction; AFleet: TFleet; AOriginSys, ATargetSys: TStarSystem;
  const ACtx: TAIFactionContext): Double;
var
  HostileFleet: TFleet;
  Odds: TEngagementOdds;
  Relay: TRelayNode;
  MinWinProb, ValueScore: Double;
  OriginDist, TargetDist: Integer;
  PreferHostile: Boolean;
begin
  Result := -100.0;
  if (AGameState = nil) or (AFaction = nil) or (AFleet = nil) or
     (AOriginSys = nil) or (ATargetSys = nil) then
    Exit;

  HostileFleet := FindStrongestHostileFleetAt(AGameState, ATargetSys.ID, AFaction.ID);
  ValueScore := (ATargetSys.BaseCredits + ATargetSys.BaseAlloy + ATargetSys.BaseResearch) * 0.25;

  { Case 1: Hostile system or hostile fleet present }
  if (HostileFleet <> nil) or ((not ATargetSys.IsNeutral) and (not ATargetSys.IsOwnedBy(AFaction.ID))) then
  begin
    Odds := FCombat.EstimateEngagementOdds(AGameState, AFleet, HostileFleet, ATargetSys);
    MinWinProb := EnsureRange(
      0.66 - (AFaction.AIProfile.WeightAggression * 0.20) -
      ((ACtx.DifficultyAggressionMult - 1.0) * 0.15),
      0.40,
      0.72
    );

    if Odds.WinProbability < MinWinProb then
      Exit(-50.0 + (Odds.WinProbability * 30.0));

    Result := 35.0 + (Odds.WinProbability * 55.0) +
      (AFaction.AIProfile.WeightAggression * 30.0 * ACtx.DifficultyAggressionMult) +
      ValueScore;

    if ATargetSys.IsCoreWorld then
      Result := Result + 40.0;

    { Bonus for raiding enemy relay nodes }
    Relay := FindRelayAtSystem(AGameState, ATargetSys.ID);
    if (Relay <> nil) and (not Relay.IsOwnedBy(AFaction.ID)) and Relay.IsOperational then
    begin
      if SameText(AFleet.Doctrine, 'RelayRaider') then
        Result := Result + 35.0
      else
        Result := Result + 15.0;
    end;

    Exit;
  end;

  { Case 2: Neutral system expansion }
  if ATargetSys.IsNeutral then
  begin
    Odds := FCombat.EstimateEngagementOdds(AGameState, AFleet, nil, ATargetSys);
    if Odds.WinProbability < 0.52 then
      Exit(-35.0);

    Result := 30.0 + (Odds.WinProbability * 35.0) +
      (AFaction.AIProfile.WeightExpansion * 38.0) + ValueScore;

    if ATargetSys.CanSurveyAnomaly then
      Result := Result + 18.0;

    Exit;
  end;

  { Case 3: Friendly system repositioning / defense }
  Result := 8.0;

  if IsSystemThreatened(AGameState, ATargetSys, AFaction.ID) then
  begin
    Result := Result + 36.0;
    if ATargetSys.IsCoreWorld then
      Result := Result + 42.0;
  end;

  PreferHostile := AFaction.AIProfile.WeightAggression >= AFaction.AIProfile.WeightExpansion;
  OriginDist := ComputeHopDistanceToNearestFrontier(AGameState, AOriginSys.ID, AFaction.ID, PreferHostile);
  TargetDist := ComputeHopDistanceToNearestFrontier(AGameState, ATargetSys.ID, AFaction.ID, PreferHostile);

  if TargetDist < OriginDist then
    Result := Result + 26.0 + (AFaction.AIProfile.WeightExpansion * 14.0)
  else if TargetDist > OriginDist then
    Result := Result - 12.0;
end;

procedure TUtilityAI.DecideFleetOrders(AGameState: TGameState;
  AFaction: TFaction; const ACtx: TAIFactionContext);
var
  I, J, TransitTurns, LaneWeight: Integer;
  Fleet: TFleet;
  OriginSys, TargetSys, BestSys: TStarSystem;
  Lane: TSubspaceLane;
  StayScore, CandScore, BestScore, HealthRatio: Double;
begin
  if (AGameState = nil) or (AFaction = nil) then
    Exit;

  for I := 0 to AGameState.Fleets.Count - 1 do
  begin
    Fleet := AGameState.Fleets[I];
    if (not Fleet.IsOwnedBy(AFaction.ID)) or Fleet.IsDestroyed or
       Fleet.IsMoving or Fleet.HasPendingOrder then
      Continue;

    OriginSys := FindSystemByID(AGameState, Fleet.CurrentSystemID);
    if OriginSys = nil then
      Continue;

    HealthRatio := GetFleetHealthRatio(AGameState, Fleet);

    { Baseline score for holding position }
    StayScore := 18.0;
    if OriginSys.IsOwnedBy(AFaction.ID) and (HealthRatio < 0.72) then
      StayScore := StayScore + 55.0;
    if OriginSys.IsOwnedBy(AFaction.ID) and IsSystemThreatened(AGameState, OriginSys, AFaction.ID) then
    begin
      StayScore := StayScore + 32.0;
      if OriginSys.IsCoreWorld then
        StayScore := StayScore + 35.0;
    end;

    BestSys := nil;
    BestScore := StayScore;

    for J := 0 to OriginSys.ConnectedSystemIDs.Count - 1 do
    begin
      TargetSys := FindSystemByID(AGameState, OriginSys.ConnectedSystemIDs[J]);
      if TargetSys = nil then
        Continue;

      CandScore := ScoreFleetDestination(AGameState, AFaction, Fleet, OriginSys, TargetSys, ACtx);
      if CandScore > BestScore then
      begin
        BestScore := CandScore;
        BestSys := TargetSys;
      end;
    end;

    if BestSys <> nil then
    begin
      LaneWeight := 1;
      Lane := FindLaneBetween(AGameState, OriginSys.ID, BestSys.ID);
      if Lane <> nil then
        LaneWeight := Lane.GetEffectiveLatencyWeight;

      TransitTurns := Fleet.CalculateTransitTurns(LaneWeight, AGameState.Blueprints);
      Fleet.IssueImmediateMoveOrder(BestSys.ID, TransitTurns);

      LogDecision(AGameState.CurrentTurn, AFaction.Code,
        Format('FLEET -> %s moving %s -> %s (ETA %d, Score %.1f)',
          [Fleet.Name, OriginSys.Name, BestSys.Name, TransitTurns, BestScore]));
    end;
  end;
end;

function TUtilityAI.ScoreResolutionForFaction(AFaction: TFaction;
  AResolution: TSenateResolution): Double;
var
  Data: TJSONData;
  Obj: TJSONObject;
  Val: TJSONData;
begin
  Result := 0.0;
  if (AFaction = nil) or (AResolution = nil) then
    Exit;

  if Trim(AResolution.EffectJSON) = '' then
    Exit;

  Data := nil;
  try
    try
      Data := GetJSON(AResolution.EffectJSON);
      if (Data <> nil) and (Data.JSONType = jtObject) then
      begin
        Obj := TJSONObject(Data);

        Val := Obj.Find('credits_mult');
        if (Val <> nil) and (Val.JSONType = jtNumber) then
          Result := Result + ((Val.AsFloat - 1.0) * 100.0 * AFaction.AIProfile.WeightEconomy);

        Val := Obj.Find('alloy_mult');
        if (Val <> nil) and (Val.JSONType = jtNumber) then
          Result := Result + ((Val.AsFloat - 1.0) * 100.0 * AFaction.AIProfile.WeightAggression);

        Val := Obj.Find('research_mult');
        if (Val <> nil) and (Val.JSONType = jtNumber) then
          Result := Result + ((Val.AsFloat - 1.0) * 80.0 * (0.5 + AFaction.AIProfile.WeightEconomy * 0.5));

        Val := Obj.Find('ship_maintenance_mult');
        if (Val <> nil) and (Val.JSONType = jtNumber) then
          Result := Result - ((Val.AsFloat - 1.0) * 90.0 * AFaction.AIProfile.WeightAggression);

        Val := Obj.Find('weapon_damage_mult');
        if (Val <> nil) and (Val.JSONType = jtNumber) then
          Result := Result + ((Val.AsFloat - 1.0) * 100.0 * AFaction.AIProfile.WeightAggression);

        Val := Obj.Find('orbital_defense_mult');
        if (Val <> nil) and (Val.JSONType = jtNumber) then
          Result := Result + ((Val.AsFloat - 1.0) * 70.0 * (1.0 - AFaction.AIProfile.WeightAggression * 0.4));

        Val := Obj.Find('leverage_per_turn');
        if (Val <> nil) and (Val.JSONType = jtNumber) then
          Result := Result + (Val.AsFloat * 4.0 * AFaction.AIProfile.WeightSenate);

        Val := Obj.Find('loyalty_drift');
        if (Val <> nil) and (Val.JSONType = jtNumber) then
          Result := Result + (Val.AsFloat * 8.0);
      end;
    except
      Result := 0.0;
    end;
  finally
    FreeAndNil(Data);
  end;
end;

procedure TUtilityAI.DecideSenateVote(AGameState: TGameState;
  AFaction: TFaction; const ACtx: TAIFactionContext);
var
  Res: TSenateResolution;
  I: Integer;
  AlreadyVoted: Boolean;
  Score: Double;
  Choice: string;
  CommitLeverage: Integer;
begin
  if (AGameState = nil) or (AFaction = nil) or (AGameState.ActiveResolutionID = '') then
    Exit;

  Res := FindResolutionByID(AGameState.Resolutions, AGameState.ActiveResolutionID);
  if (Res = nil) or (Res.Status <> RES_STATUS_ACTIVE) then
    Exit;

  AlreadyVoted := False;
  for I := 0 to Res.Votes.Count - 1 do
    if Res.Votes[I].FactionID = AFaction.ID then
    begin
      AlreadyVoted := True;
      Break;
    end;

  if AlreadyVoted then
    Exit;

  Score := ScoreResolutionForFaction(AFaction, Res);
  if Score >= 4.0 then
    Choice := VOTE_CHOICE_FOR
  else if Score <= -4.0 then
    Choice := VOTE_CHOICE_AGAINST
  else
    Choice := VOTE_CHOICE_ABSTAIN;

  CommitLeverage := 0;
  if (Choice <> VOTE_CHOICE_ABSTAIN) and
     (Abs(Score) >= 12.0) and
     (AFaction.AIProfile.WeightSenate >= 0.45) and
     (AFaction.Leverage >= (LEVERAGE_PER_SENATE_VOTE + 20)) then
  begin
    CommitLeverage := LEVERAGE_PER_SENATE_VOTE;
    if (Abs(Score) >= 24.0) and (AFaction.AIProfile.WeightSenate >= 0.75) and
       (AFaction.Leverage >= (LEVERAGE_PER_SENATE_VOTE * 2 + 20)) then
      CommitLeverage := LEVERAGE_PER_SENATE_VOTE * 2;

    if not AFaction.SpendResources(0.0, 0.0, CommitLeverage) then
      CommitLeverage := 0;
  end;

  Res.SetVote(AFaction.ID, Choice, CommitLeverage);

  LogDecision(AGameState.CurrentTurn, AFaction.Code,
    Format('SENATE -> Voted %s on %s (Lev %d, Score %.1f)',
      [Choice, Res.Code, CommitLeverage, Score]));

  if ACtx.SystemsOwned < 0 then
    Exit;
end;

procedure TUtilityAI.ProcessFactionTurn(AGameState: TGameState;
  AFaction: TFaction);
var
  Ctx: TAIFactionContext;
begin
  if (AGameState = nil) or (AFaction = nil) then
    Exit;

  if AFaction.IsPlayer or AFaction.IsEliminated then
    Exit;

  Ctx := BuildFactionContext(AGameState, AFaction);

  DecideResearch(AGameState, AFaction, Ctx);
  DecideBlueprints(AGameState, AFaction, Ctx);
  DecideRelays(AGameState, AFaction, Ctx);
  DecideGovernance(AGameState, AFaction, Ctx);
  DecideShipProduction(AGameState, AFaction, Ctx);
  DecideFleetOrders(AGameState, AFaction, Ctx);
  DecideSenateVote(AGameState, AFaction, Ctx);
end;

procedure TUtilityAI.ProcessAllAIFactions(AGameState: TGameState);
var
  I: Integer;
  Fac: TFaction;
begin
  FLastError := '';
  if (AGameState = nil) or (AGameState.GameStatus <> STATUS_GAME_ACTIVE) then
    Exit;

  for I := 0 to AGameState.Factions.Count - 1 do
  begin
    Fac := AGameState.Factions[I];
    if (not Fac.IsPlayer) and (not Fac.IsEliminated) then
      ProcessFactionTurn(AGameState, Fac);
  end;
end;

end.

