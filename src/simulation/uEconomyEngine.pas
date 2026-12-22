unit uEconomyEngine;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, fpjson, jsonparser,
  uConstants, uTypes, uGameState,
  uStarSystem, uRelayNode, uGovernor, uShipBlueprint,
  uFleet, uFaction, uTelemetryReport, uSenateResolution;

type
  TSenateEconomyModifiers = record
    CreditsMult: Double;
    AlloyMult: Double;
    ResearchMult: Double;
    ShipMaintenanceMult: Double;
    RelayMaintenanceMult: Double;
    LeverageFlatBonus: Integer;
  end;

  TSystemOutputSnapshot = record
    SystemID: string;
    CreditsOutput: Double;
    AlloyOutput: Double;
    ResearchOutput: Double;
    DirectiveUpkeep: Double;
    GovernorUpkeep: Double;
    CompetenceFactor: Double;
    CorruptionFactor: Double;
    LoyaltyFactor: Double;
    OrbitalDefenseMult: Double;
    ShipBuildSpeedMult: Double;
  end;

  TFactionEconomyBreakdown = record
    FactionID: string;
    SystemsOwned: Integer;
    ActiveDirectivesCount: Integer;
    OperationalRelaysCount: Integer;
    GovernorsCount: Integer;
    TotalShipsCount: Integer;

    GrossCredits: Double;
    DirectiveUpkeep: Double;
    FleetUpkeep: Double;
    RelayUpkeep: Double;
    GovernorUpkeep: Double;
    OverCapPenaltyCredits: Double;
    NetCredits: Double;

    GrossAlloy: Double;
    NetAlloy: Double;

    GrossResearch: Double;
    NetResearch: Double;

    BaseLeverage: Integer;
    TechLeverageBonus: Integer;
    SenateLeverageBonus: Integer;
    NetLeverage: Integer;

    CommandCapacity: Integer;
    CommandUsedDirectives: Integer;
    CommandUsedFleets: Integer;
    CommandUsedTotal: Integer;

    IsInCreditDeficit: Boolean;
    IsOverCommandCap: Boolean;
  end;

  { TEconomyEngine }

  TEconomyEngine = class
  private
    FLastError: string;
    FTelemetrySeq: Integer;

    function FindSystemByID(AGameState: TGameState;
      const ASystemID: string): TStarSystem;
    function FindDirectiveByID(AGameState: TGameState;
      const ADirectiveID: string): TDirectiveDef;
    function FindGovernorByID(AGameState: TGameState;
      const AGovernorID: string): TGovernor;
    function FindTechByID(AGameState: TGameState;
      const ATechID: string): TTechDef;
    function FindRelayAtSystem(AGameState: TGameState;
      const ASystemID: string): TRelayNode;
    function FindRelayByID(AGameState: TGameState;
      const ARelayID: string): TRelayNode;

    function GenerateTelemetryID(ATurn: Integer; const APrefix: string): string;
    function GenerateFleetID(AGameState: TGameState;
      const AFactionCode: string): string;
    function GenerateRelayID(AGameState: TGameState;
      const AFactionCode: string): string;
    function NextShipyardOrderID(AGameState: TGameState): Integer;

    procedure EmitTelemetry(AGameState: TGameState;
      const AFactionID, ASeverity, ACategory, ATitle, ABody, ASystemID: string;
      ALatencyTurns: Integer);

    procedure ApplyUnlockedTechEffects(AGameState: TGameState;
      AFaction: TFaction; ATech: TTechDef);
    procedure ProcessFactionResearch(AGameState: TGameState;
      AFaction: TFaction; AResearchGain: Double);
    procedure ProcessShipyardQueue(AGameState: TGameState);
    procedure ProcessOrbitalDefenseRegen(AGameState: TGameState);
    function CountFactionLeverageFromTechs(AGameState: TGameState;
      AFaction: TFaction): Integer;
  public
    constructor Create;

    function GetSenateEconomyModifiers(
      AGameState: TGameState): TSenateEconomyModifiers;

    function CalculateSystemOutput(AGameState: TGameState;
      ASystem: TStarSystem; AFaction: TFaction;
      const ASenateMods: TSenateEconomyModifiers): TSystemOutputSnapshot;

    function CalculateFactionEconomy(AGameState: TGameState;
      AFaction: TFaction): TFactionEconomyBreakdown;

    procedure RecalculateAllFactions(AGameState: TGameState);
    procedure ProcessTurnEconomy(AGameState: TGameState);

    function CanResearchTech(AGameState: TGameState; AFaction: TFaction;
      ATech: TTechDef): Boolean;
    function StartResearch(AGameState: TGameState; AFaction: TFaction;
      const ATechID: string): Boolean;
    function EstimateTechTurnsRemaining(AFaction: TFaction;
      ATech: TTechDef): Integer;

    function QueueShipConstruction(AGameState: TGameState;
      const AFactionID, ASystemID, ABlueprintID: string;
      const ATargetFleetID: string = ''): Boolean;
    function CancelShipConstruction(AGameState: TGameState;
      AOrderID: Integer; ARefundRatio: Double = 0.75): Boolean;

    function BuildRelayNode(AGameState: TGameState;
      const AFactionID, ASystemID: string): TRelayNode;
    function RepairRelayNode(AGameState: TGameState;
      const AFactionID, ARelayID: string): Boolean;

    property LastError: string read FLastError;
  end;

implementation

{ TEconomyEngine }

constructor TEconomyEngine.Create;
begin
  inherited Create;
  FLastError := '';
  FTelemetrySeq := 0;
end;

function TEconomyEngine.FindSystemByID(AGameState: TGameState;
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

function TEconomyEngine.FindDirectiveByID(AGameState: TGameState;
  const ADirectiveID: string): TDirectiveDef;
var
  I: Integer;
begin
  Result := nil;
  if (AGameState = nil) or (ADirectiveID = '') then
    Exit;
  for I := 0 to AGameState.Directives.Count - 1 do
    if AGameState.Directives[I].ID = ADirectiveID then
      Exit(AGameState.Directives[I]);
end;

function TEconomyEngine.FindGovernorByID(AGameState: TGameState;
  const AGovernorID: string): TGovernor;
var
  I: Integer;
begin
  Result := nil;
  if (AGameState = nil) or (AGovernorID = '') then
    Exit;
  for I := 0 to AGameState.Governors.Count - 1 do
    if AGameState.Governors[I].ID = AGovernorID then
      Exit(AGameState.Governors[I]);
end;

function TEconomyEngine.FindTechByID(AGameState: TGameState;
  const ATechID: string): TTechDef;
var
  I: Integer;
begin
  Result := nil;
  if (AGameState = nil) or (ATechID = '') then
    Exit;
  for I := 0 to AGameState.Technologies.Count - 1 do
    if AGameState.Technologies[I].ID = ATechID then
      Exit(AGameState.Technologies[I]);
end;

function TEconomyEngine.FindRelayAtSystem(AGameState: TGameState;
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

function TEconomyEngine.FindRelayByID(AGameState: TGameState;
  const ARelayID: string): TRelayNode;
var
  I: Integer;
begin
  Result := nil;
  if (AGameState = nil) or (ARelayID = '') then
    Exit;
  for I := 0 to AGameState.RelayNodes.Count - 1 do
    if AGameState.RelayNodes[I].ID = ARelayID then
      Exit(AGameState.RelayNodes[I]);
end;

function TEconomyEngine.GenerateTelemetryID(ATurn: Integer;
  const APrefix: string): string;
begin
  Inc(FTelemetrySeq);
  Result := Format('tel_%s_t%d_%d', [APrefix, ATurn, FTelemetrySeq]);
end;

function TEconomyEngine.GenerateFleetID(AGameState: TGameState;
  const AFactionCode: string): string;
var
  Idx: Integer;
  Candidate: string;
begin
  Idx := AGameState.Fleets.Count + 1;
  repeat
    Candidate := Format('flt_%s_%d', [LowerCase(AFactionCode), Idx]);
    Inc(Idx);
  until FindFleetByID(AGameState.Fleets, Candidate) = nil;
  Result := Candidate;
end;

function TEconomyEngine.GenerateRelayID(AGameState: TGameState;
  const AFactionCode: string): string;
var
  Idx: Integer;
  Candidate: string;
begin
  Idx := AGameState.RelayNodes.Count + 1;
  repeat
    Candidate := Format('relay_%s_%2.2d', [LowerCase(AFactionCode), Idx]);
    Inc(Idx);
  until FindRelayByID(AGameState, Candidate) = nil;
  Result := Candidate;
end;

function TEconomyEngine.NextShipyardOrderID(AGameState: TGameState): Integer;
var
  I, MaxID: Integer;
begin
  MaxID := 0;
  for I := 0 to AGameState.ShipyardQueue.Count - 1 do
    if AGameState.ShipyardQueue[I].ID > MaxID then
      MaxID := AGameState.ShipyardQueue[I].ID;
  Result := MaxID + 1;
end;

procedure TEconomyEngine.EmitTelemetry(AGameState: TGameState;
  const AFactionID, ASeverity, ACategory, ATitle, ABody, ASystemID: string;
  ALatencyTurns: Integer);
var
  Report: TTelemetryReport;
begin
  if (AGameState = nil) or (AFactionID = '') then
    Exit;

  Report := TTelemetryReport.Create(
    GenerateTelemetryID(AGameState.CurrentTurn, LowerCase(ACategory)),
    AFactionID,
    ASeverity,
    ACategory,
    ATitle,
    ABody,
    ASystemID,
    AGameState.CurrentTurn,
    Max(0, ALatencyTurns)
  );
  AGameState.TelemetryReports.Insert(0, Report);
end;

function TEconomyEngine.GetSenateEconomyModifiers(
  AGameState: TGameState): TSenateEconomyModifiers;
var
  I: Integer;
  Res: TSenateResolution;
  Data: TJSONData;
  Obj: TJSONObject;
  Val: TJSONData;
begin
  Result.CreditsMult := 1.0;
  Result.AlloyMult := 1.0;
  Result.ResearchMult := 1.0;
  Result.ShipMaintenanceMult := 1.0;
  Result.RelayMaintenanceMult := 1.0;
  Result.LeverageFlatBonus := 0;

  if AGameState = nil then
    Exit;

  for I := 0 to AGameState.Resolutions.Count - 1 do
  begin
    Res := AGameState.Resolutions[I];
    if (Res.Status <> RES_STATUS_PASSED) and (Res.Status <> RES_STATUS_ACTIVE) then
      Continue;

    if (Res.ExpiresTurn > 0) and (Res.ExpiresTurn < AGameState.CurrentTurn) then
      Continue;

    if Trim(Res.EffectJSON) = '' then
      Continue;

    Data := nil;
    try
      try
        Data := GetJSON(Res.EffectJSON);
        if (Data <> nil) and (Data.JSONType = jtObject) then
        begin
          Obj := TJSONObject(Data);

          Val := Obj.Find('credits_mult');
          if (Val <> nil) and (Val.JSONType = jtNumber) then
            Result.CreditsMult := Result.CreditsMult * Val.AsFloat;

          Val := Obj.Find('alloy_mult');
          if (Val <> nil) and (Val.JSONType = jtNumber) then
            Result.AlloyMult := Result.AlloyMult * Val.AsFloat;

          Val := Obj.Find('research_mult');
          if (Val <> nil) and (Val.JSONType = jtNumber) then
            Result.ResearchMult := Result.ResearchMult * Val.AsFloat;

          Val := Obj.Find('ship_maintenance_mult');
          if (Val <> nil) and (Val.JSONType = jtNumber) then
            Result.ShipMaintenanceMult := Result.ShipMaintenanceMult * Val.AsFloat;

          Val := Obj.Find('relay_maintenance_mult');
          if (Val <> nil) and (Val.JSONType = jtNumber) then
            Result.RelayMaintenanceMult := Result.RelayMaintenanceMult * Val.AsFloat;

          Val := Obj.Find('leverage_per_turn');
          if (Val <> nil) and (Val.JSONType = jtNumber) then
            Inc(Result.LeverageFlatBonus, Val.AsInteger);
        end;
      except
      end;
    finally
      FreeAndNil(Data);
    end;
  end;

  Result.CreditsMult := EnsureRange(Result.CreditsMult, 0.25, 3.0);
  Result.AlloyMult := EnsureRange(Result.AlloyMult, 0.25, 3.0);
  Result.ResearchMult := EnsureRange(Result.ResearchMult, 0.25, 3.0);
  Result.ShipMaintenanceMult := EnsureRange(Result.ShipMaintenanceMult, 0.25, 3.0);
  Result.RelayMaintenanceMult := EnsureRange(Result.RelayMaintenanceMult, 0.25, 3.0);
end;

function TEconomyEngine.CountFactionLeverageFromTechs(AGameState: TGameState;
  AFaction: TFaction): Integer;
var
  I: Integer;
  Tech: TTechDef;
begin
  Result := 0;
  if (AGameState = nil) or (AFaction = nil) then
    Exit;

  for I := 0 to AGameState.Technologies.Count - 1 do
  begin
    Tech := AGameState.Technologies[I];
    if AFaction.HasUnlockedTech(Tech.ID) then
      Inc(Result, Tech.LeveragePerTurn);
  end;
end;

function TEconomyEngine.CalculateSystemOutput(AGameState: TGameState;
  ASystem: TStarSystem; AFaction: TFaction;
  const ASenateMods: TSenateEconomyModifiers): TSystemOutputSnapshot;
var
  DirDef: TDirectiveDef;
  Gov: TGovernor;
  Creds, AlloyVal, ResVal: Double;
  DirCredMult, DirCredFlat, DirAlloyMult, DirResMult: Double;
begin
  Result.SystemID := '';
  Result.CreditsOutput := 0.0;
  Result.AlloyOutput := 0.0;
  Result.ResearchOutput := 0.0;
  Result.DirectiveUpkeep := 0.0;
  Result.GovernorUpkeep := 0.0;
  Result.CompetenceFactor := 1.0;
  Result.CorruptionFactor := 1.0;
  Result.LoyaltyFactor := 1.0;
  Result.OrbitalDefenseMult := 1.0;
  Result.ShipBuildSpeedMult := 1.0;

  if ASystem = nil then
    Exit;

  Result.SystemID := ASystem.ID;

  if (AFaction = nil) or (not ASystem.IsOwnedBy(AFaction.ID)) then
  begin
    ASystem.EffectiveCredits := ASystem.BaseCredits;
    ASystem.EffectiveAlloy := ASystem.BaseAlloy;
    ASystem.EffectiveResearch := ASystem.BaseResearch;
    Exit;
  end;

  DirCredMult := 1.0;
  DirCredFlat := 0.0;
  DirAlloyMult := 1.0;
  DirResMult := 1.0;

  DirDef := FindDirectiveByID(AGameState, ASystem.ActiveDirectiveID);
  if DirDef <> nil then
  begin
    DirCredMult := DirDef.CreditsMult;
    DirCredFlat := DirDef.CreditsFlat;
    DirAlloyMult := DirDef.AlloyMult;
    DirResMult := DirDef.ResearchMult;
    Result.DirectiveUpkeep := DirDef.CreditsUpkeep;
    Result.OrbitalDefenseMult := DirDef.OrbitalDefenseMult;
    Result.ShipBuildSpeedMult := DirDef.ShipBuildSpeedMult;
  end;

  Gov := FindGovernorByID(AGameState, ASystem.GovernorID);
  if Gov <> nil then
  begin
    Result.GovernorUpkeep := GOV_BASE_SALARY_CREDITS + (Gov.Competence * 4.0);
    Result.CompetenceFactor := 1.0 + ((Gov.Competence - 2) * GOV_COMPETENCE_OUTPUT_STEP);
    Result.CorruptionFactor := 1.0 - EnsureRange(
      Gov.Corruption * GOV_CORRUPTION_TAX_PENALTY, 0.0, 0.65);

    if Gov.IsRebellious then
      Result.LoyaltyFactor := 0.35
    else if Gov.Loyalty < GOV_LOYALTY_UNREST_MAX then
      Result.LoyaltyFactor := 0.70
    else if Gov.Loyalty >= 85.0 then
      Result.LoyaltyFactor := 1.08
    else
      Result.LoyaltyFactor := 1.0;
  end;

  Creds := ((ASystem.BaseCredits * DirCredMult) + DirCredFlat) *
    Result.CompetenceFactor * Result.CorruptionFactor * Result.LoyaltyFactor *
    AFaction.Modifiers.CreditsMult * ASenateMods.CreditsMult;

  AlloyVal := (ASystem.BaseAlloy * DirAlloyMult) *
    Result.CompetenceFactor * Result.LoyaltyFactor *
    AFaction.Modifiers.AlloyMult * ASenateMods.AlloyMult;

  ResVal := (ASystem.BaseResearch * DirResMult) *
    Result.CompetenceFactor * Result.LoyaltyFactor *
    AFaction.Modifiers.ResearchMult * ASenateMods.ResearchMult;

  Result.CreditsOutput := Max(0.0, Creds);
  Result.AlloyOutput := Max(0.0, AlloyVal);
  Result.ResearchOutput := Max(0.0, ResVal);

  ASystem.EffectiveCredits := Result.CreditsOutput;
  ASystem.EffectiveAlloy := Result.AlloyOutput;
  ASystem.EffectiveResearch := Result.ResearchOutput;
end;

function TEconomyEngine.CalculateFactionEconomy(AGameState: TGameState;
  AFaction: TFaction): TFactionEconomyBreakdown;
var
  SenateMods: TSenateEconomyModifiers;
  SysSnap: TSystemOutputSnapshot;
  I: Integer;
  Sys: TStarSystem;
  DirDef: TDirectiveDef;
  Fleet: TFleet;
  Relay: TRelayNode;
  HasCoreWorld: Boolean;
  OverCapUnits: Integer;
  OverCapMult: Double;
begin
  FillChar(Result, SizeOf(Result), 0);
  if (AGameState = nil) or (AFaction = nil) then
    Exit;

  Result.FactionID := AFaction.ID;
  SenateMods := GetSenateEconomyModifiers(AGameState);
  HasCoreWorld := False;

  { Star Systems, Directives, and Governors }
  for I := 0 to AGameState.StarSystems.Count - 1 do
  begin
    Sys := AGameState.StarSystems[I];
    if not Sys.IsOwnedBy(AFaction.ID) then
      Continue;

    Inc(Result.SystemsOwned);
    if Sys.IsCoreWorld then
      HasCoreWorld := True;

    SysSnap := CalculateSystemOutput(AGameState, Sys, AFaction, SenateMods);
    Result.GrossCredits := Result.GrossCredits + SysSnap.CreditsOutput;
    Result.GrossAlloy := Result.GrossAlloy + SysSnap.AlloyOutput;
    Result.GrossResearch := Result.GrossResearch + SysSnap.ResearchOutput;
    Result.DirectiveUpkeep := Result.DirectiveUpkeep + SysSnap.DirectiveUpkeep;
    Result.GovernorUpkeep := Result.GovernorUpkeep + SysSnap.GovernorUpkeep;

    if Sys.GovernorID <> '' then
      Inc(Result.GovernorsCount);

    if Sys.ActiveDirectiveID <> '' then
    begin
      DirDef := FindDirectiveByID(AGameState, Sys.ActiveDirectiveID);
      if DirDef <> nil then
      begin
        Inc(Result.ActiveDirectivesCount);
        Inc(Result.CommandUsedDirectives, DirDef.CommandCost);
      end;
    end;
  end;

  { Fleets Upkeep & Command Cost }
  for I := 0 to AGameState.Fleets.Count - 1 do
  begin
    Fleet := AGameState.Fleets[I];
    if (not Fleet.IsOwnedBy(AFaction.ID)) or Fleet.IsDestroyed then
      Continue;

    Inc(Result.TotalShipsCount, Fleet.GetTotalShipCount);
    Inc(Result.CommandUsedFleets, Fleet.GetTotalCommandCost(AGameState.Blueprints));
    Result.FleetUpkeep := Result.FleetUpkeep +
      (Fleet.GetTotalMaintenance(AGameState.Blueprints) *
       AFaction.Modifiers.ShipMaintenanceMult *
       SenateMods.ShipMaintenanceMult);
  end;

  { Relay Nodes Upkeep }
  for I := 0 to AGameState.RelayNodes.Count - 1 do
  begin
    Relay := AGameState.RelayNodes[I];
    if not Relay.IsOwnedBy(AFaction.ID) then
      Continue;

    if Relay.IsOperational then
      Inc(Result.OperationalRelaysCount);

    Result.RelayUpkeep := Result.RelayUpkeep +
      (Relay.MaintenanceCredits * SenateMods.RelayMaintenanceMult);
  end;

  { Command Capacity Evaluation }
  Result.CommandCapacity := AFaction.CommandCapacity;
  Result.CommandUsedTotal := Result.CommandUsedDirectives + Result.CommandUsedFleets;
  Result.IsOverCommandCap := Result.CommandUsedTotal > Result.CommandCapacity;

  if Result.IsOverCommandCap then
  begin
    OverCapUnits := Result.CommandUsedTotal - Result.CommandCapacity;
    OverCapMult := Min(1.50, OverCapUnits * 0.12);
    Result.OverCapPenaltyCredits := Result.FleetUpkeep * OverCapMult;
  end
  else
    Result.OverCapPenaltyCredits := 0.0;

  { Net Resource Rates }
  Result.NetCredits := Result.GrossCredits -
    (Result.DirectiveUpkeep + Result.FleetUpkeep + Result.RelayUpkeep +
     Result.GovernorUpkeep + Result.OverCapPenaltyCredits);
  Result.NetAlloy := Result.GrossAlloy;
  Result.NetResearch := Result.GrossResearch;

  Result.BaseLeverage := LEVERAGE_BASE_PER_TURN;
  Result.TechLeverageBonus := CountFactionLeverageFromTechs(AGameState, AFaction);
  Result.SenateLeverageBonus := SenateMods.LeverageFlatBonus;
  Result.NetLeverage := Max(0,
    Result.BaseLeverage + Result.TechLeverageBonus + Result.SenateLeverageBonus);

  Result.IsInCreditDeficit := (AFaction.Credits + Result.NetCredits) < 0.0;

  { Sync Computed Economy & Political Weight Back to Faction }
  AFaction.CommandUsed := Result.CommandUsedTotal;
  AFaction.NetCreditsPerTurn := Result.NetCredits;
  AFaction.NetAlloyPerTurn := Result.NetAlloy;
  AFaction.NetResearchPerTurn := Result.NetResearch;
  AFaction.NetLeveragePerTurn := Result.NetLeverage;
  AFaction.SenateVotes := Max(1, Result.SystemsOwned + Ord(HasCoreWorld));
end;

procedure TEconomyEngine.RecalculateAllFactions(AGameState: TGameState);
var
  I: Integer;
  Fac: TFaction;
  Sys: TStarSystem;
begin
  if AGameState = nil then
    Exit;

  { Reset neutral systems to baseline effective outputs }
  for I := 0 to AGameState.StarSystems.Count - 1 do
  begin
    Sys := AGameState.StarSystems[I];
    if Sys.IsNeutral then
    begin
      Sys.EffectiveCredits := Sys.BaseCredits;
      Sys.EffectiveAlloy := Sys.BaseAlloy;
      Sys.EffectiveResearch := Sys.BaseResearch;
    end;
  end;

  for I := 0 to AGameState.Factions.Count - 1 do
  begin
    Fac := AGameState.Factions[I];
    if not Fac.IsEliminated then
      CalculateFactionEconomy(AGameState, Fac)
    else
    begin
      Fac.NetCreditsPerTurn := 0.0;
      Fac.NetAlloyPerTurn := 0.0;
      Fac.NetResearchPerTurn := 0.0;
      Fac.NetLeveragePerTurn := 0;
      Fac.CommandUsed := 0;
      Fac.SenateVotes := 0;
    end;
  end;
end;

procedure TEconomyEngine.ApplyUnlockedTechEffects(AGameState: TGameState;
  AFaction: TFaction; ATech: TTechDef);
var
  I: Integer;
  Relay: TRelayNode;
begin
  if (AGameState = nil) or (AFaction = nil) or (ATech = nil) then
    Exit;

  if ATech.CommandCapacityBonus <> 0 then
    AFaction.CommandCapacity := AFaction.CommandCapacity + ATech.CommandCapacityBonus;

  if ATech.QuantumRelayUnlocked then
  begin
    for I := 0 to AGameState.RelayNodes.Count - 1 do
    begin
      Relay := AGameState.RelayNodes[I];
      if Relay.IsOwnedBy(AFaction.ID) then
        Relay.IsQuantum := True;
    end;
  end;
end;

procedure TEconomyEngine.ProcessFactionResearch(AGameState: TGameState;
  AFaction: TFaction; AResearchGain: Double);
var
  Tech: TTechDef;
  Completed: Boolean;
begin
  if (AGameState = nil) or (AFaction = nil) then
    Exit;

  if (AFaction.ActiveTechID = '') or (AResearchGain <= 0.0) then
    Exit;

  Tech := FindTechByID(AGameState, AFaction.ActiveTechID);
  if Tech = nil then
  begin
    AFaction.ActiveTechID := '';
    Exit;
  end;

  Completed := AFaction.AddResearchProgress(
    Tech.ID,
    AResearchGain,
    Tech.ResearchCost,
    AGameState.CurrentTurn
  );

  if Completed then
  begin
    ApplyUnlockedTechEffects(AGameState, AFaction, Tech);
    EmitTelemetry(
      AGameState,
      AFaction.ID,
      SEVERITY_SUCCESS,
      CATEGORY_COMMAND,
      Format('RESEARCH COMPLETE // %s', [UpperCase(Tech.Name)]),
      Format('[%s] DEPLOYED ACROSS IMPERIAL NETWORK. NEW ASSETS UNLOCKED.',
        [Tech.Code]),
      '',
      0
    );
  end;
end;

procedure TEconomyEngine.ProcessShipyardQueue(AGameState: TGameState);
var
  I, StepTurns: Integer;
  Order: TShipyardOrder;
  Sys: TStarSystem;
  DirDef: TDirectiveDef;
  Fac: TFaction;
  BP: TShipBlueprint;
  TargetFleet, FallbackFleet: TFleet;
  J: Integer;
  Latency: Integer;
begin
  if AGameState = nil then
    Exit;

  for I := AGameState.ShipyardQueue.Count - 1 downto 0 do
  begin
    Order := AGameState.ShipyardQueue[I];
    Sys := FindSystemByID(AGameState, Order.SystemID);
    Fac := FindFactionByID(AGameState.Factions, Order.FactionID);

    if (Sys = nil) or (Fac = nil) or Fac.IsEliminated or
       (not Sys.IsOwnedBy(Order.FactionID)) then
    begin
      AGameState.ShipyardQueue.Delete(I);
      Continue;
    end;

    StepTurns := 1;
    DirDef := FindDirectiveByID(AGameState, Sys.ActiveDirectiveID);
    if (DirDef <> nil) and (DirDef.ShipBuildSpeedMult >= 1.30) and
       ((AGameState.CurrentTurn mod 2) = 0) then
      StepTurns := 2;

    Order.TurnsRemaining := Order.TurnsRemaining - StepTurns;
    if Order.TurnsRemaining > 0 then
      Continue;

    BP := FindBlueprintByID(AGameState.Blueprints, Order.BlueprintID);
    if BP <> nil then
    begin
      TargetFleet := nil;
      if Order.TargetFleetID <> '' then
      begin
        TargetFleet := FindFleetByID(AGameState.Fleets, Order.TargetFleetID);
        if (TargetFleet <> nil) and
           ((not TargetFleet.IsOwnedBy(Fac.ID)) or
            (TargetFleet.CurrentSystemID <> Sys.ID) or
            TargetFleet.IsMoving) then
          TargetFleet := nil;
      end;

      if TargetFleet = nil then
      begin
        FallbackFleet := nil;
        for J := 0 to AGameState.Fleets.Count - 1 do
        begin
          if AGameState.Fleets[J].IsOwnedBy(Fac.ID) and
             (AGameState.Fleets[J].CurrentSystemID = Sys.ID) and
             (not AGameState.Fleets[J].IsMoving) then
          begin
            FallbackFleet := AGameState.Fleets[J];
            Break;
          end;
        end;
        TargetFleet := FallbackFleet;
      end;

      if TargetFleet = nil then
      begin
        TargetFleet := TFleet.Create;
        TargetFleet.ID := GenerateFleetID(AGameState, Fac.Code);
        TargetFleet.Name := Format('%s TASK FORCE %d',
          [Fac.Code, AGameState.Fleets.Count + 1]);
        TargetFleet.OwnerFactionID := Fac.ID;
        TargetFleet.CurrentSystemID := Sys.ID;
        TargetFleet.Doctrine := Fac.AIProfile.PreferredDoctrine;
        TargetFleet.VisualX := Sys.X;
        TargetFleet.VisualY := Sys.Y;
        AGameState.Fleets.Add(TargetFleet);
      end;

      TargetFleet.AddShips(BP.ID, 1, AGameState.Blueprints);

      if Fac.IsPlayer then
        Latency := Sys.ComputedLatency
      else
        Latency := 0;

      EmitTelemetry(
        AGameState,
        Fac.ID,
        SEVERITY_SUCCESS,
        CATEGORY_ECONOMY,
        Format('SHIP COMMISSIONED // %s', [UpperCase(BP.Name)]),
        Format('LAUNCHED FROM %s ORBITAL DOCKS INTO %s.',
          [UpperCase(Sys.Name), UpperCase(TargetFleet.Name)]),
        Sys.ID,
        Latency
      );
    end;

    AGameState.ShipyardQueue.Delete(I);
  end;
end;

procedure TEconomyEngine.ProcessOrbitalDefenseRegen(AGameState: TGameState);
var
  I: Integer;
  Sys: TStarSystem;
  DirDef: TDirectiveDef;
  Mult: Double;
begin
  if AGameState = nil then
    Exit;

  for I := 0 to AGameState.StarSystems.Count - 1 do
  begin
    Sys := AGameState.StarSystems[I];
    if Sys.IsNeutral then
      Continue;

    Mult := 1.0;
    DirDef := FindDirectiveByID(AGameState, Sys.ActiveDirectiveID);
    if DirDef <> nil then
      Mult := DirDef.OrbitalDefenseMult;

    Sys.RegenerateOrbitalDefense(Mult);
  end;
end;

procedure TEconomyEngine.ProcessTurnEconomy(AGameState: TGameState);
var
  I: Integer;
  Fac: TFaction;
  Breakdown: TFactionEconomyBreakdown;
begin
  if AGameState = nil then
    Exit;

  for I := 0 to AGameState.Factions.Count - 1 do
  begin
    Fac := AGameState.Factions[I];
    if Fac.IsEliminated then
      Continue;

    Breakdown := CalculateFactionEconomy(AGameState, Fac);

    Fac.AddResources(
      Breakdown.NetCredits,
      Breakdown.NetAlloy,
      Breakdown.NetResearch,
      Breakdown.NetLeverage
    );

    if Fac.Credits < 0.0 then
    begin
      EmitTelemetry(
        AGameState,
        Fac.ID,
        SEVERITY_WARNING,
        CATEGORY_ECONOMY,
        'TREASURY DEFICIT // RESERVE EXHAUSTED',
        Format('IMPERIAL BALANCE AT %.0f CREDITS (NET %+.0f/TURN). REDUCE UPKEEP OR ENACT FISCAL EXTRACTION.',
          [Fac.Credits, Breakdown.NetCredits]),
        '',
        0
      );
    end;

    if Breakdown.IsOverCommandCap then
    begin
      EmitTelemetry(
        AGameState,
        Fac.ID,
        SEVERITY_WARNING,
        CATEGORY_COMMAND,
        'COMMAND CAPACITY EXCEEDED',
        Format('USING %d / %d COMMAND CAPACITY. FLEET UPKEEP PENALTY +%.0f CREDITS/TURN.',
          [Breakdown.CommandUsedTotal, Breakdown.CommandCapacity,
           Breakdown.OverCapPenaltyCredits]),
        '',
        0
      );
    end;

    ProcessFactionResearch(AGameState, Fac, Breakdown.NetResearch);
  end;

  ProcessShipyardQueue(AGameState);
  ProcessOrbitalDefenseRegen(AGameState);
  RecalculateAllFactions(AGameState);
end;

function TEconomyEngine.CanResearchTech(AGameState: TGameState;
  AFaction: TFaction; ATech: TTechDef): Boolean;
var
  I: Integer;
begin
  Result := False;
  if (AGameState = nil) or (AFaction = nil) or (ATech = nil) then
    Exit;

  if AFaction.HasUnlockedTech(ATech.ID) then
    Exit(False);

  for I := 0 to ATech.Prerequisites.Count - 1 do
    if not AFaction.HasUnlockedTech(ATech.Prerequisites[I]) then
      Exit(False);

  Result := True;
end;

function TEconomyEngine.StartResearch(AGameState: TGameState;
  AFaction: TFaction; const ATechID: string): Boolean;
var
  Tech: TTechDef;
begin
  Result := False;
  FLastError := '';

  if (AGameState = nil) or (AFaction = nil) then
  begin
    FLastError := 'Invalid game state or faction.';
    Exit;
  end;

  Tech := FindTechByID(AGameState, ATechID);
  if Tech = nil then
  begin
    FLastError := Format('Technology "%s" not found.', [ATechID]);
    Exit;
  end;

  if not CanResearchTech(AGameState, AFaction, Tech) then
  begin
    FLastError := Format('Prerequisites not met or "%s" already unlocked.', [Tech.Name]);
    Exit;
  end;

  AFaction.SetActiveResearch(Tech.ID);
  Result := True;
end;

function TEconomyEngine.EstimateTechTurnsRemaining(AFaction: TFaction;
  ATech: TTechDef): Integer;
var
  Progress, Remaining, Rate: Double;
begin
  Result := 0;
  if (AFaction = nil) or (ATech = nil) then
    Exit;

  if AFaction.HasUnlockedTech(ATech.ID) then
    Exit(0);

  Progress := AFaction.GetTechProgress(ATech.ID);
  Remaining := Max(0.0, ATech.ResearchCost - Progress);
  if Remaining <= 0.0 then
    Exit(1);

  Rate := AFaction.NetResearchPerTurn;
  if Rate <= 0.0 then
    Exit(999);

  Result := Max(1, Ceil(Remaining / Rate));
end;

function TEconomyEngine.QueueShipConstruction(AGameState: TGameState;
  const AFactionID, ASystemID, ABlueprintID: string;
  const ATargetFleetID: string): Boolean;
var
  Fac: TFaction;
  Sys: TStarSystem;
  BP: TShipBlueprint;
  Order: TShipyardOrder;
begin
  Result := False;
  FLastError := '';

  if AGameState = nil then
  begin
    FLastError := 'GameState is nil.';
    Exit;
  end;

  Fac := FindFactionByID(AGameState.Factions, AFactionID);
  if (Fac = nil) or Fac.IsEliminated then
  begin
    FLastError := 'Invalid or eliminated faction.';
    Exit;
  end;

  Sys := FindSystemByID(AGameState, ASystemID);
  if (Sys = nil) or (not Sys.IsOwnedBy(AFactionID)) then
  begin
    FLastError := 'Target system is not controlled by faction.';
    Exit;
  end;

  BP := FindBlueprintByID(AGameState.Blueprints, ABlueprintID);
  if (BP = nil) or (not BP.IsActive) or (not BP.IsValid) then
  begin
    FLastError := 'Blueprint is invalid or inactive.';
    Exit;
  end;

  if not Fac.CanAfford(BP.CostCredits, BP.CostAlloy) then
  begin
    FLastError := Format('Insufficient resources (Need %.0f Cr, %.0f Alloy).',
      [BP.CostCredits, BP.CostAlloy]);
    Exit;
  end;

  if not Fac.SpendResources(BP.CostCredits, BP.CostAlloy) then
  begin
    FLastError := 'Failed to deduct shipbuilding cost.';
    Exit;
  end;

  Order := TShipyardOrder.Create;
  Order.ID := NextShipyardOrderID(AGameState);
  Order.FactionID := AFactionID;
  Order.SystemID := ASystemID;
  Order.BlueprintID := ABlueprintID;
  Order.TargetFleetID := ATargetFleetID;
  Order.TurnsRemaining := Max(1, BP.BuildTurns);

  AGameState.ShipyardQueue.Add(Order);
  Result := True;
end;

function TEconomyEngine.CancelShipConstruction(AGameState: TGameState;
  AOrderID: Integer; ARefundRatio: Double): Boolean;
var
  I: Integer;
  Order: TShipyardOrder;
  Fac: TFaction;
  BP: TShipBlueprint;
  Ratio: Double;
begin
  Result := False;
  FLastError := '';

  if AGameState = nil then
    Exit;

  Ratio := EnsureRange(ARefundRatio, 0.0, 1.0);
  for I := 0 to AGameState.ShipyardQueue.Count - 1 do
  begin
    Order := AGameState.ShipyardQueue[I];
    if Order.ID = AOrderID then
    begin
      Fac := FindFactionByID(AGameState.Factions, Order.FactionID);
      BP := FindBlueprintByID(AGameState.Blueprints, Order.BlueprintID);
      if (Fac <> nil) and (BP <> nil) and (Ratio > 0.0) then
        Fac.AddResources(BP.CostCredits * Ratio, BP.CostAlloy * Ratio, 0.0, 0);

      AGameState.ShipyardQueue.Delete(I);
      Exit(True);
    end;
  end;

  FLastError := Format('Shipyard order #%d not found.', [AOrderID]);
end;

function TEconomyEngine.BuildRelayNode(AGameState: TGameState;
  const AFactionID, ASystemID: string): TRelayNode;
var
  Fac: TFaction;
  Sys: TStarSystem;
  Existing: TRelayNode;
  NewRelay: TRelayNode;
begin
  Result := nil;
  FLastError := '';

  if AGameState = nil then
  begin
    FLastError := 'GameState is nil.';
    Exit;
  end;

  Fac := FindFactionByID(AGameState.Factions, AFactionID);
  if (Fac = nil) or Fac.IsEliminated then
  begin
    FLastError := 'Invalid faction.';
    Exit;
  end;

  Sys := FindSystemByID(AGameState, ASystemID);
  if (Sys = nil) or (not Sys.IsOwnedBy(AFactionID)) then
  begin
    FLastError := 'System must be controlled to deploy a Subspace Relay.';
    Exit;
  end;

  Existing := FindRelayAtSystem(AGameState, ASystemID);
  if Existing <> nil then
  begin
    FLastError := Format('System "%s" already hosts Relay Node "%s".',
      [Sys.Name, Existing.Name]);
    Exit;
  end;

  if not Fac.CanAfford(RELAY_BUILD_COST_CREDITS, RELAY_BUILD_COST_ALLOY) then
  begin
    FLastError := Format('Insufficient funds (Need %.0f Cr, %.0f Alloy).',
      [RELAY_BUILD_COST_CREDITS, RELAY_BUILD_COST_ALLOY]);
    Exit;
  end;

  if not Fac.SpendResources(RELAY_BUILD_COST_CREDITS, RELAY_BUILD_COST_ALLOY) then
  begin
    FLastError := 'Failed to deduct relay construction cost.';
    Exit;
  end;

  NewRelay := TRelayNode.Create;
  NewRelay.ID := GenerateRelayID(AGameState, Fac.Code);
  NewRelay.Name := Format('RELAY %s-%2.2d',
    [Fac.Code, AGameState.RelayNodes.Count + 1]);
  NewRelay.OwnerFactionID := AFactionID;
  NewRelay.SystemID := ASystemID;
  NewRelay.X := Sys.X;
  NewRelay.Y := Sys.Y;
  NewRelay.SignalRadius := RELAY_DEFAULT_RADIUS;
  NewRelay.LatencyReduction := RELAY_DEFAULT_REDUCTION;
  NewRelay.Integrity := 100.0;
  NewRelay.MaintenanceCredits := RELAY_DEFAULT_MAINTENANCE;
  NewRelay.IsQuantum := Fac.HasQuantumRelayTech;

  AGameState.RelayNodes.Add(NewRelay);
  CalculateFactionEconomy(AGameState, Fac);

  EmitTelemetry(
    AGameState,
    AFactionID,
    SEVERITY_SUCCESS,
    CATEGORY_RELAY,
    Format('RELAY DEPLOYED // %s', [UpperCase(Sys.Name)]),
    Format('%s ONLINE. SUBSPACE CARRIER COVERAGE EXPANDED.', [UpperCase(NewRelay.Name)]),
    Sys.ID,
    0
  );

  Result := NewRelay;
end;

function TEconomyEngine.RepairRelayNode(AGameState: TGameState;
  const AFactionID, ARelayID: string): Boolean;
var
  Fac: TFaction;
  Relay: TRelayNode;
begin
  Result := False;
  FLastError := '';

  if AGameState = nil then
    Exit;

  Fac := FindFactionByID(AGameState.Factions, AFactionID);
  Relay := FindRelayByID(AGameState, ARelayID);

  if (Fac = nil) or (Relay = nil) then
  begin
    FLastError := 'Invalid faction or relay reference.';
    Exit;
  end;

  if not Relay.IsOwnedBy(AFactionID) then
  begin
    FLastError := 'Relay node is not controlled by this faction.';
    Exit;
  end;

  if Relay.Integrity >= 100.0 then
  begin
    FLastError := 'Relay node integrity is already at 100%.';
    Exit;
  end;

  if not Fac.SpendResources(0.0, RELAY_REPAIR_COST_ALLOY) then
  begin
    FLastError := Format('Insufficient Alloy (Need %.0f Alloy).',
      [RELAY_REPAIR_COST_ALLOY]);
    Exit;
  end;

  Relay.Repair(RELAY_REPAIR_AMOUNT);
  CalculateFactionEconomy(AGameState, Fac);

  EmitTelemetry(
    AGameState,
    AFactionID,
    SEVERITY_INFO,
    CATEGORY_RELAY,
    Format('RELAY REPAIRED // %s', [UpperCase(Relay.Name)]),
    Format('STRUCTURAL INTEGRITY RESTORED TO %.0f%% (%s).',
      [Relay.Integrity, Relay.GetStatusLabel]),
    Relay.SystemID,
    0
  );

  Result := True;
end;

end.

