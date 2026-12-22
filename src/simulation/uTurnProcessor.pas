unit uTurnProcessor;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math,
  uConstants, uTypes, uGameState,
  uStarSystem, uRelayNode, uGovernor, uShipBlueprint,
  uFleet, uFaction, uTelemetryReport, uSenateResolution,
  uSaveLoadManager, uEconomyEngine, uGovernanceEngine,
  uCombatEngine, uUtilityAI;

type
  TTurnPhaseEvent = procedure(Sender: TObject;
    const APhaseName: string) of object;

  TTurnSummary = record
    PreviousTurn: Integer;
    NewTurn: Integer;
    PlayerNetCredits: Double;
    PlayerNetAlloy: Double;
    PlayerNetResearch: Double;
    PlayerNetLeverage: Integer;
    ArrivingTelemetryCount: Integer;
    HasCriticalAlert: Boolean;
    SenateSessionOpened: Boolean;
    SenateResolutionResolved: Boolean;
    ResolvedResolutionTitle: string;
    ResolvedResolutionOutcome: string;
    NetworkCoverageRatio: Double;
    PlayerSenateVoteShare: Double;
    AutoSaved: Boolean;
    GameStatus: string;
    VictoryType: string;
    WinnerFactionID: string;
  end;

  { TTurnProcessor }

  TTurnProcessor = class
  private
    FEconomy: TEconomyEngine;
    FGovernance: TGovernanceEngine;
    FCombat: TCombatEngine;
    FAI: TUtilityAI;
    FSaveLoad: TSaveLoadManager;
    FOwnsEngines: Boolean;
    FAutoSaveInterval: Integer;
    FLastError: string;
    FTelemetrySeq: Integer;
    FOnPhaseChanged: TTurnPhaseEvent;

    procedure NotifyPhase(const APhaseName: string);
    function GenerateTelemetryID(ATurn: Integer; const APrefix: string): string;
    procedure EmitTelemetry(AGameState: TGameState;
      const AFactionID, ASeverity, ACategory, ATitle, ABody, ASystemID: string;
      ALatencyTurns: Integer);

    function FindSystemByID(AGameState: TGameState;
      const ASystemID: string): TStarSystem;
    function FindSystemIndex(AGameState: TGameState;
      const ASystemID: string): Integer;
    function FindLaneBetween(AGameState: TGameState;
      const ASysA, ASysB: string): TSubspaceLane;
    function FindRelayByID(AGameState: TGameState;
      const ARelayID: string): TRelayNode;
    function FindGovernorAtSystem(AGameState: TGameState;
      const ASystemID: string): TGovernor;
    function FindPlayerCoreSystem(AGameState: TGameState;
      APlayer: TFaction): TStarSystem;
    function GetFactionRelayRangeBonusPixels(AGameState: TGameState;
      AFaction: TFaction): Double;

    procedure ProcessFleetMovements(AGameState: TGameState);
    procedure HandleAnomalySurvey(AGameState: TGameState;
      AFleet: TFleet; ASystem: TStarSystem);
    procedure UpdateFleetVisualPosition(AGameState: TGameState;
      AFleet: TFleet);

    procedure ProcessSenateTurn(AGameState: TGameState;
      var ASummary: TTurnSummary);
    procedure ResolveActiveResolution(AGameState: TGameState;
      AResolution: TSenateResolution; var ASummary: TTurnSummary);
    function OpenNextSenateResolution(AGameState: TGameState): TSenateResolution;

    procedure EvaluateVictoryConditions(AGameState: TGameState;
      var ASummary: TTurnSummary);
    function CountArrivingTelemetry(AGameState: TGameState;
      const AFactionID: string; ATurn: Integer): Integer;
  public
    constructor Create(ASaveLoad: TSaveLoadManager = nil); overload;
    constructor Create(AEconomy: TEconomyEngine; AGovernance: TGovernanceEngine;
      ACombat: TCombatEngine; AAI: TUtilityAI;
      ASaveLoad: TSaveLoadManager = nil); overload;
    destructor Destroy; override;

    procedure InitializeCampaignTurnState(AGameState: TGameState);
    procedure RecalculateSubspaceLatency(AGameState: TGameState);
    function ExecuteTurn(AGameState: TGameState): TTurnSummary;

    function IssueFleetMoveOrder(AGameState: TGameState;
      const AFactionID, AFleetID, ATargetSystemID: string): Boolean;
    function CastSenateVote(AGameState: TGameState;
      const AFactionID, AResolutionID, AVoteChoice: string;
      ALeverageToCommit: Integer = 0): Boolean;
    function ExecuteCovertSignalSpoof(AGameState: TGameState;
      const AFactionID, ATargetRelayID: string): Boolean;
    function ExecuteCovertProxyFunding(AGameState: TGameState;
      const AFactionID, ATargetSystemID: string): Boolean;

    function CalculateFactionNetworkCoverage(AGameState: TGameState;
      AFaction: TFaction): Double;
    function CalculateFactionSenateVoteShare(AGameState: TGameState;
      AFaction: TFaction): Double;

    property Economy: TEconomyEngine read FEconomy;
    property Governance: TGovernanceEngine read FGovernance;
    property Combat: TCombatEngine read FCombat;
    property AI: TUtilityAI read FAI;
    property SaveLoad: TSaveLoadManager read FSaveLoad write FSaveLoad;
    property AutoSaveInterval: Integer read FAutoSaveInterval write FAutoSaveInterval;
    property LastError: string read FLastError;
    property OnPhaseChanged: TTurnPhaseEvent read FOnPhaseChanged write FOnPhaseChanged;
  end;

implementation

const
  RELAY_RANGE_BONUS_PIXELS_PER_LEVEL = 35.0;

{ TTurnProcessor }

constructor TTurnProcessor.Create(ASaveLoad: TSaveLoadManager);
begin
  inherited Create;
  FEconomy := TEconomyEngine.Create;
  FGovernance := TGovernanceEngine.Create;
  FCombat := TCombatEngine.Create;
  FAI := TUtilityAI.Create(FEconomy, FGovernance, FCombat);
  FSaveLoad := ASaveLoad;
  FOwnsEngines := True;
  FAutoSaveInterval := DEFAULT_AUTOSAVE_INTERVAL;
  FLastError := '';
  FTelemetrySeq := 0;
  FOnPhaseChanged := nil;
end;

constructor TTurnProcessor.Create(AEconomy: TEconomyEngine;
  AGovernance: TGovernanceEngine; ACombat: TCombatEngine; AAI: TUtilityAI;
  ASaveLoad: TSaveLoadManager);
begin
  inherited Create;
  FEconomy := AEconomy;
  FGovernance := AGovernance;
  FCombat := ACombat;
  FAI := AAI;
  FSaveLoad := ASaveLoad;
  FOwnsEngines := False;
  FAutoSaveInterval := DEFAULT_AUTOSAVE_INTERVAL;
  FLastError := '';
  FTelemetrySeq := 0;
  FOnPhaseChanged := nil;
end;

destructor TTurnProcessor.Destroy;
begin
  if FOwnsEngines then
  begin
    FreeAndNil(FAI);
    FreeAndNil(FCombat);
    FreeAndNil(FGovernance);
    FreeAndNil(FEconomy);
  end;
  inherited Destroy;
end;

procedure TTurnProcessor.NotifyPhase(const APhaseName: string);
begin
  if Assigned(FOnPhaseChanged) then
    FOnPhaseChanged(Self, APhaseName);
end;

function TTurnProcessor.GenerateTelemetryID(ATurn: Integer;
  const APrefix: string): string;
begin
  Inc(FTelemetrySeq);
  Result := Format('tel_%s_t%d_%d', [APrefix, ATurn, FTelemetrySeq]);
end;

procedure TTurnProcessor.EmitTelemetry(AGameState: TGameState;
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

function TTurnProcessor.FindSystemByID(AGameState: TGameState;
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

function TTurnProcessor.FindSystemIndex(AGameState: TGameState;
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

function TTurnProcessor.FindLaneBetween(AGameState: TGameState;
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

function TTurnProcessor.FindRelayByID(AGameState: TGameState;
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

function TTurnProcessor.FindGovernorAtSystem(AGameState: TGameState;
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

function TTurnProcessor.FindPlayerCoreSystem(AGameState: TGameState;
  APlayer: TFaction): TStarSystem;
var
  I: Integer;
  Sys, FirstOwned: TStarSystem;
begin
  Result := nil;
  FirstOwned := nil;
  if (AGameState = nil) or (APlayer = nil) then
    Exit;

  for I := 0 to AGameState.StarSystems.Count - 1 do
  begin
    Sys := AGameState.StarSystems[I];
    if Sys.IsOwnedBy(APlayer.ID) then
    begin
      if FirstOwned = nil then
        FirstOwned := Sys;
      if Sys.IsCoreWorld then
        Exit(Sys);
    end;
  end;

  Result := FirstOwned;
end;

function TTurnProcessor.GetFactionRelayRangeBonusPixels(AGameState: TGameState;
  AFaction: TFaction): Double;
var
  I, TotalBonusLevels: Integer;
  Tech: TTechDef;
begin
  Result := 0.0;
  if (AGameState = nil) or (AFaction = nil) then
    Exit;

  TotalBonusLevels := AFaction.Modifiers.RelayRangeBonus;
  for I := 0 to AGameState.Technologies.Count - 1 do
  begin
    Tech := AGameState.Technologies[I];
    if AFaction.HasUnlockedTech(Tech.ID) then
      Inc(TotalBonusLevels, Tech.RelayRangeBonus);
  end;

  Result := Max(0, TotalBonusLevels) * RELAY_RANGE_BONUS_PIXELS_PER_LEVEL;
end;

procedure TTurnProcessor.RecalculateSubspaceLatency(AGameState: TGameState);
var
  Player: TFaction;
  CoreSys, CurSys, NextSys: TStarSystem;
  N, CoreIdx, I, J, U, V, BestDist, Weight, NewDist: Integer;
  Dist: array of Integer;
  Visited: array of Boolean;
  Lane: TSubspaceLane;
  Relay: TRelayNode;
  RangeBonusPx: Double;
  BestReduction, BaseLat: Integer;
  HasQuantumCover: Boolean;
begin
  if (AGameState = nil) or (AGameState.StarSystems.Count = 0) then
    Exit;

  Player := FindFactionByID(AGameState.Factions, AGameState.PlayerFactionID);
  if Player = nil then
    Player := FindPlayerFaction(AGameState.Factions);

  CoreSys := FindPlayerCoreSystem(AGameState, Player);
  N := AGameState.StarSystems.Count;

  if (Player = nil) or (CoreSys = nil) then
  begin
    for I := 0 to N - 1 do
      AGameState.StarSystems[I].ComputedLatency := LATENCY_UNREACHABLE;
    Exit;
  end;

  CoreIdx := FindSystemIndex(AGameState, CoreSys.ID);
  SetLength(Dist, N);
  SetLength(Visited, N);

  for I := 0 to N - 1 do
  begin
    Dist[I] := LATENCY_UNREACHABLE;
    Visited[I] := False;
  end;

  Dist[CoreIdx] := 0;

  { Dijkstra shortest subspace hop distance from Player Core World }
  for I := 0 to N - 1 do
  begin
    U := -1;
    BestDist := LATENCY_UNREACHABLE;
    for J := 0 to N - 1 do
    begin
      if (not Visited[J]) and (Dist[J] < BestDist) then
      begin
        BestDist := Dist[J];
        U := J;
      end;
    end;

    if U < 0 then
      Break;

    Visited[U] := True;
    CurSys := AGameState.StarSystems[U];

    for J := 0 to CurSys.ConnectedSystemIDs.Count - 1 do
    begin
      V := FindSystemIndex(AGameState, CurSys.ConnectedSystemIDs[J]);
      if (V < 0) or Visited[V] then
        Continue;

      NextSys := AGameState.StarSystems[V];
      Lane := FindLaneBetween(AGameState, CurSys.ID, NextSys.ID);
      if Lane <> nil then
        Weight := Lane.GetEffectiveLatencyWeight
      else
        Weight := 1;

      NewDist := Dist[U] + Weight;
      if NewDist < Dist[V] then
        Dist[V] := NewDist;
    end;
  end;

  RangeBonusPx := GetFactionRelayRangeBonusPixels(AGameState, Player);

  for I := 0 to N - 1 do
  begin
    CurSys := AGameState.StarSystems[I];

    if CurSys.ID = CoreSys.ID then
    begin
      CurSys.ComputedLatency := LATENCY_CORE_WORLD;
      Continue;
    end;

    if Dist[I] >= LATENCY_UNREACHABLE then
    begin
      CurSys.ComputedLatency := LATENCY_UNREACHABLE;
      Continue;
    end;

    BaseLat := Dist[I];
    if CurSys.HasNebula then
      Inc(BaseLat, LATENCY_NEBULA_PENALTY);

    BestReduction := 0;
    HasQuantumCover := False;

    for J := 0 to AGameState.RelayNodes.Count - 1 do
    begin
      Relay := AGameState.RelayNodes[J];
      if (not Relay.IsOwnedBy(Player.ID)) or (not Relay.IsOperational) then
        Continue;

      if (Relay.SystemID = CurSys.ID) or
         Relay.CoversPoint(CurSys.X, CurSys.Y, RangeBonusPx) then
      begin
        if (Relay.IsQuantum or Player.HasQuantumRelayTech) and Relay.IsActive then
        begin
          HasQuantumCover := True;
          Break;
        end;

        if Relay.GetEffectiveLatencyReduction > BestReduction then
          BestReduction := Relay.GetEffectiveLatencyReduction;
      end;
    end;

    if HasQuantumCover then
      CurSys.ComputedLatency := RELAY_QUANTUM_LATENCY
    else
      CurSys.ComputedLatency := EnsureRange(
        BaseLat - BestReduction,
        LATENCY_MIN_TURNS,
        LATENCY_MAX_TURNS
      );
  end;
end;

procedure TTurnProcessor.UpdateFleetVisualPosition(AGameState: TGameState;
  AFleet: TFleet);
var
  OriginSys, TargetSys: TStarSystem;
  Progress: Double;
begin
  if (AGameState = nil) or (AFleet = nil) then
    Exit;

  OriginSys := FindSystemByID(AGameState, AFleet.CurrentSystemID);
  if OriginSys = nil then
    Exit;

  if AFleet.IsMoving then
  begin
    TargetSys := FindSystemByID(AGameState, AFleet.TargetSystemID);
    if TargetSys <> nil then
    begin
      Progress := EnsureRange(1.0 / Max(1, AFleet.ETATurns + 1), 0.25, 0.75);
      AFleet.VisualX := OriginSys.X + ((TargetSys.X - OriginSys.X) * Progress);
      AFleet.VisualY := OriginSys.Y + ((TargetSys.Y - OriginSys.Y) * Progress);
      Exit;
    end;
  end;

  AFleet.VisualX := OriginSys.X;
  AFleet.VisualY := OriginSys.Y;
end;

procedure TTurnProcessor.HandleAnomalySurvey(AGameState: TGameState;
  AFleet: TFleet; ASystem: TStarSystem);
var
  Fac: TFaction;
  Latency: Integer;
begin
  if (AGameState = nil) or (AFleet = nil) or (ASystem = nil) then
    Exit;

  if not ASystem.CanSurveyAnomaly then
    Exit;

  Fac := FindFactionByID(AGameState.Factions, AFleet.OwnerFactionID);
  if (Fac = nil) or Fac.IsEliminated then
    Exit;

  ASystem.AnomalySurveyed := True;
  Fac.AddResources(0.0, 0.0, ANOMALY_SURVEY_RESEARCH_GAIN, ANOMALY_SURVEY_LEVERAGE_GAIN);

  if Fac.IsPlayer then
  begin
    if ASystem.ComputedLatency >= LATENCY_UNREACHABLE then
      Latency := LATENCY_MAX_TURNS
    else
      Latency := Max(0, ASystem.ComputedLatency);
  end
  else
    Latency := 0;

  EmitTelemetry(
    AGameState,
    Fac.ID,
    SEVERITY_SUCCESS,
    CATEGORY_INTEL,
    Format('ANOMALY SURVEYED // %s', [UpperCase(ASystem.Name)]),
    Format('%s ANALYZED %s: +%.0f RESEARCH, +%d SENATE LEVERAGE.',
      [UpperCase(AFleet.Name), UpperCase(ASystem.AnomalyType),
       ANOMALY_SURVEY_RESEARCH_GAIN, ANOMALY_SURVEY_LEVERAGE_GAIN]),
    ASystem.ID,
    Latency
  );
end;

procedure TTurnProcessor.ProcessFleetMovements(AGameState: TGameState);
var
  I, LaneWeight, TransitTurns, Latency: Integer;
  Fleet: TFleet;
  OriginSys, DestSys: TStarSystem;
  Lane: TSubspaceLane;
  Fac: TFaction;
begin
  if AGameState = nil then
    Exit;

  for I := 0 to AGameState.Fleets.Count - 1 do
  begin
    Fleet := AGameState.Fleets[I];
    if Fleet.IsDestroyed then
      Continue;

    { 1. Advance queued subspace command orders waiting in transit }
    if Fleet.HasPendingOrder then
    begin
      LaneWeight := 1;
      Lane := FindLaneBetween(AGameState, Fleet.CurrentSystemID,
        Fleet.PendingTargetSystemID);
      if Lane <> nil then
        LaneWeight := Lane.GetEffectiveLatencyWeight;

      TransitTurns := Fleet.CalculateTransitTurns(LaneWeight, AGameState.Blueprints);
      if Fleet.AdvanceOrderLatency(TransitTurns) then
      begin
        DestSys := FindSystemByID(AGameState, Fleet.TargetSystemID);
        if DestSys <> nil then
          EmitTelemetry(
            AGameState,
            Fleet.OwnerFactionID,
            SEVERITY_INFO,
            CATEGORY_COMMAND,
            Format('FLEET UNDERWAY // %s', [UpperCase(Fleet.Name)]),
            Format('SUBSPACE ORDER RECEIVED. TRANSITING TO %s (ETA %d TURNS).',
              [UpperCase(DestSys.Name), Fleet.ETATurns]),
            DestSys.ID,
            0
          );
      end;
    end;

    { 2. Advance active fleet subspace transit }
    if Fleet.IsMoving then
    begin
      if Fleet.AdvanceTransit then
      begin
        DestSys := FindSystemByID(AGameState, Fleet.CurrentSystemID);
        if DestSys <> nil then
        begin
          Fleet.VisualX := DestSys.X;
          Fleet.VisualY := DestSys.Y;

          Fac := FindFactionByID(AGameState.Factions, Fleet.OwnerFactionID);
          if (Fac <> nil) and Fac.IsPlayer then
          begin
            DestSys.IsExploredByPlayer := True;
            if DestSys.ComputedLatency >= LATENCY_UNREACHABLE then
              Latency := LATENCY_MAX_TURNS
            else
              Latency := Max(0, DestSys.ComputedLatency);
          end
          else
            Latency := 0;

          EmitTelemetry(
            AGameState,
            Fleet.OwnerFactionID,
            SEVERITY_INFO,
            CATEGORY_COMMAND,
            Format('FLEET ARRIVED // %s', [UpperCase(DestSys.Name)]),
            Format('%s ENTERED ORBIT AROUND %s.',
              [UpperCase(Fleet.Name), UpperCase(DestSys.Name)]),
            DestSys.ID,
            Latency
          );

          HandleAnomalySurvey(AGameState, Fleet, DestSys);
        end;
      end
      else
        UpdateFleetVisualPosition(AGameState, Fleet);
    end
    else
    begin
      OriginSys := FindSystemByID(AGameState, Fleet.CurrentSystemID);
      if OriginSys <> nil then
      begin
        Fleet.VisualX := OriginSys.X;
        Fleet.VisualY := OriginSys.Y;
      end;
    end;
  end;
end;

function TTurnProcessor.OpenNextSenateResolution(
  AGameState: TGameState): TSenateResolution;
var
  I: Integer;
  Res: TSenateResolution;
begin
  Result := nil;
  if AGameState = nil then
    Exit;

  for I := 0 to AGameState.Resolutions.Count - 1 do
  begin
    Res := AGameState.Resolutions[I];
    if Res.Status = RES_STATUS_UPCOMING then
    begin
      Res.Status := RES_STATUS_ACTIVE;
      Res.ProposedTurn := AGameState.CurrentTurn;
      Res.VotesFor := 0;
      Res.VotesAgainst := 0;
      Res.Votes.Clear;
      AGameState.ActiveResolutionID := Res.ID;
      Exit(Res);
    end;
  end;

  { Recycle previously expired/rejected resolutions if deck is exhausted }
  for I := 0 to AGameState.Resolutions.Count - 1 do
  begin
    Res := AGameState.Resolutions[I];
    if (Res.Status = RES_STATUS_EXPIRED) or (Res.Status = RES_STATUS_REJECTED) then
    begin
      Res.Status := RES_STATUS_ACTIVE;
      Res.ProposedTurn := AGameState.CurrentTurn;
      Res.EnactedTurn := 0;
      Res.ExpiresTurn := 0;
      Res.VotesFor := 0;
      Res.VotesAgainst := 0;
      Res.Votes.Clear;
      AGameState.ActiveResolutionID := Res.ID;
      Exit(Res);
    end;
  end;
end;

procedure TTurnProcessor.ResolveActiveResolution(AGameState: TGameState;
  AResolution: TSenateResolution; var ASummary: TTurnSummary);
var
  I, TotalFor, TotalAgainst, VoteWeight, BonusVotes: Integer;
  Vote: TSenateVote;
  Fac: TFaction;
  Passed: Boolean;
begin
  if (AGameState = nil) or (AResolution = nil) then
    Exit;

  TotalFor := 0;
  TotalAgainst := 0;

  for I := 0 to AResolution.Votes.Count - 1 do
  begin
    Vote := AResolution.Votes[I];
    Fac := FindFactionByID(AGameState.Factions, Vote.FactionID);
    if (Fac = nil) or Fac.IsEliminated then
      Continue;

    BonusVotes := Vote.LeverageCommitted div LEVERAGE_PER_SENATE_VOTE;
    VoteWeight := Max(1, Fac.SenateVotes) + BonusVotes;

    if SameText(Vote.VoteChoice, VOTE_CHOICE_FOR) then
      Inc(TotalFor, VoteWeight)
    else if SameText(Vote.VoteChoice, VOTE_CHOICE_AGAINST) then
      Inc(TotalAgainst, VoteWeight);
  end;

  AResolution.VotesFor := TotalFor;
  AResolution.VotesAgainst := TotalAgainst;

  Passed := TotalFor > TotalAgainst;
  if Passed then
  begin
    AResolution.Status := RES_STATUS_PASSED;
    AResolution.EnactedTurn := AGameState.CurrentTurn;
    AResolution.ExpiresTurn := AGameState.CurrentTurn + SENATE_RESOLUTION_DURATION;
    ASummary.ResolvedResolutionOutcome := RES_STATUS_PASSED;
  end
  else
  begin
    AResolution.Status := RES_STATUS_REJECTED;
    AResolution.EnactedTurn := 0;
    AResolution.ExpiresTurn := 0;
    ASummary.ResolvedResolutionOutcome := RES_STATUS_REJECTED;
  end;

  ASummary.SenateResolutionResolved := True;
  ASummary.ResolvedResolutionTitle := AResolution.Title;

  AGameState.ActiveResolutionID := '';
  AGameState.NextSenateTurn := AGameState.CurrentTurn + SENATE_SESSION_INTERVAL;

  EmitTelemetry(
    AGameState,
    AGameState.PlayerFactionID,
    SEVERITY_INFO,
    CATEGORY_SENATE,
    Format('SENATE VOTE %s // %s',
      [ASummary.ResolvedResolutionOutcome, UpperCase(AResolution.Code)]),
    Format('"%s" %s (%d FOR vs %d AGAINST). NEXT SESSION AT TURN %d.',
      [UpperCase(AResolution.Title), ASummary.ResolvedResolutionOutcome,
       TotalFor, TotalAgainst, AGameState.NextSenateTurn]),
    '',
    0
  );
end;

procedure TTurnProcessor.ProcessSenateTurn(AGameState: TGameState;
  var ASummary: TTurnSummary);
var
  I: Integer;
  Res, ActiveRes, OpenedRes: TSenateResolution;
begin
  if AGameState = nil then
    Exit;

  { 1. Expire elapsed resolutions }
  for I := 0 to AGameState.Resolutions.Count - 1 do
  begin
    Res := AGameState.Resolutions[I];
    if (Res.Status = RES_STATUS_PASSED) and
       (Res.ExpiresTurn > 0) and
       (Res.ExpiresTurn <= AGameState.CurrentTurn) then
    begin
      Res.Status := RES_STATUS_EXPIRED;
      EmitTelemetry(
        AGameState,
        AGameState.PlayerFactionID,
        SEVERITY_INFO,
        CATEGORY_SENATE,
        Format('MANDATE EXPIRED // %s', [UpperCase(Res.Code)]),
        Format('GALACTIC SENATE RESOLUTION "%s" HAS SUNSET.',
          [UpperCase(Res.Title)]),
        '',
        0
      );
    end;
  end;

  { 2. Resolve active vote when session deadline arrives }
  if AGameState.ActiveResolutionID <> '' then
  begin
    ActiveRes := FindResolutionByID(AGameState.Resolutions,
      AGameState.ActiveResolutionID);
    if ActiveRes = nil then
      AGameState.ActiveResolutionID := ''
    else if AGameState.CurrentTurn >= AGameState.NextSenateTurn then
      ResolveActiveResolution(AGameState, ActiveRes, ASummary);
  end;

  { 3. Open upcoming resolution 2 turns ahead of voting deadline }
  if (AGameState.ActiveResolutionID = '') and
     (AGameState.CurrentTurn >= (AGameState.NextSenateTurn - 2)) then
  begin
    OpenedRes := OpenNextSenateResolution(AGameState);
    if OpenedRes <> nil then
    begin
      ASummary.SenateSessionOpened := True;
      EmitTelemetry(
        AGameState,
        AGameState.PlayerFactionID,
        SEVERITY_WARNING,
        CATEGORY_SENATE,
        Format('SENATE DOCKET OPEN // %s', [UpperCase(OpenedRes.Code)]),
        Format('RESOLUTION "%s" IS ON THE FLOOR. CAST VOTE BEFORE TURN %d.',
          [UpperCase(OpenedRes.Title), AGameState.NextSenateTurn]),
        '',
        0
      );
    end;
  end;
end;

function TTurnProcessor.CalculateFactionNetworkCoverage(AGameState: TGameState;
  AFaction: TFaction): Double;
var
  I, J, TotalSys, CoveredSys: Integer;
  Sys: TStarSystem;
  Relay: TRelayNode;
  RangeBonusPx: Double;
  Covered: Boolean;
begin
  Result := 0.0;
  if (AGameState = nil) or (AFaction = nil) or
     (AGameState.StarSystems.Count = 0) then
    Exit;

  TotalSys := AGameState.StarSystems.Count;
  CoveredSys := 0;
  RangeBonusPx := GetFactionRelayRangeBonusPixels(AGameState, AFaction);

  for I := 0 to TotalSys - 1 do
  begin
    Sys := AGameState.StarSystems[I];
    Covered := Sys.IsCoreWorld and Sys.IsOwnedBy(AFaction.ID);

    if not Covered then
    begin
      for J := 0 to AGameState.RelayNodes.Count - 1 do
      begin
        Relay := AGameState.RelayNodes[J];
        if Relay.IsOwnedBy(AFaction.ID) and Relay.IsOperational then
        begin
          if (Relay.SystemID = Sys.ID) or
             Relay.CoversPoint(Sys.X, Sys.Y, RangeBonusPx) then
          begin
            Covered := True;
            Break;
          end;
        end;
      end;
    end;

    if Covered then
      Inc(CoveredSys);
  end;

  Result := CoveredSys / TotalSys;
end;

function TTurnProcessor.CalculateFactionSenateVoteShare(AGameState: TGameState;
  AFaction: TFaction): Double;
var
  I, TotalVotes, TargetVotes: Integer;
  Fac: TFaction;
begin
  Result := 0.0;
  if (AGameState = nil) or (AFaction = nil) or AFaction.IsEliminated then
    Exit;

  TotalVotes := 0;
  TargetVotes := 0;

  for I := 0 to AGameState.Factions.Count - 1 do
  begin
    Fac := AGameState.Factions[I];
    if Fac.IsEliminated then
      Continue;

    Inc(TotalVotes, Max(1, Fac.SenateVotes));
    if Fac.ID = AFaction.ID then
      TargetVotes := Max(1, Fac.SenateVotes);
  end;

  if TotalVotes > 0 then
    Result := TargetVotes / TotalVotes;
end;

procedure TTurnProcessor.EvaluateVictoryConditions(AGameState: TGameState;
  var ASummary: TTurnSummary);
var
  Player: TFaction;
  Coverage, VoteShare: Double;
begin
  if AGameState = nil then
    Exit;

  Player := FindFactionByID(AGameState.Factions, AGameState.PlayerFactionID);
  if Player = nil then
    Player := FindPlayerFaction(AGameState.Factions);

  if Player = nil then
    Exit;

  Coverage := CalculateFactionNetworkCoverage(AGameState, Player);
  VoteShare := CalculateFactionSenateVoteShare(AGameState, Player);

  ASummary.NetworkCoverageRatio := Coverage;
  ASummary.PlayerSenateVoteShare := VoteShare;

  if AGameState.GameStatus <> STATUS_GAME_ACTIVE then
    Exit;

  { Network Dominance Victory: Quantum Relay Tech + >= 75% Sector Coverage }
  if Player.HasQuantumRelayTech and (Coverage >= VICTORY_NETWORK_COVERAGE) then
  begin
    AGameState.GameStatus := STATUS_GAME_VICTORY;
    AGameState.VictoryType := VICTORY_TYPE_NETWORK;
    AGameState.WinnerFactionID := Player.ID;

    EmitTelemetry(
      AGameState,
      Player.ID,
      SEVERITY_SUCCESS,
      CATEGORY_RELAY,
      'NETWORK DOMINANCE // QUANTUM HEGEMONY ACHIEVED',
      Format('ZERO-LATENCY QUANTUM RELAY COVERAGE REACHED %.0f%% OF THE SECTOR. IMPERIAL SINGULARITY COMPLETE.',
        [Coverage * 100.0]),
      '',
      0
    );
    Exit;
  end;

  { Senate Supremacy Victory: >= 66% of Active Galactic Senate Votes (Turn >= 15) }
  if (AGameState.CurrentTurn >= 15) and (VoteShare >= VICTORY_SENATE_VOTE_RATIO) then
  begin
    AGameState.GameStatus := STATUS_GAME_VICTORY;
    AGameState.VictoryType := VICTORY_TYPE_SENATE;
    AGameState.WinnerFactionID := Player.ID;

    EmitTelemetry(
      AGameState,
      Player.ID,
      SEVERITY_SUCCESS,
      CATEGORY_SENATE,
      'SENATE SUPREMACY // GRAND CHANCELLORATE RATIFIED',
      Format('%s COMMANDS %.0f%% OF GALACTIC SENATE VOTING POWER. PERMANENT EXECUTIVE MANDATE GRANTED.',
        [UpperCase(Player.Name), VoteShare * 100.0]),
      '',
      0
    );
  end;
end;

function TTurnProcessor.CountArrivingTelemetry(AGameState: TGameState;
  const AFactionID: string; ATurn: Integer): Integer;
var
  I: Integer;
  Rep: TTelemetryReport;
begin
  Result := 0;
  if (AGameState = nil) or (AFactionID = '') then
    Exit;

  for I := 0 to AGameState.TelemetryReports.Count - 1 do
  begin
    Rep := AGameState.TelemetryReports[I];
    if (Rep.FactionID = AFactionID) and Rep.IsArrivingAtTurn(ATurn) then
      Inc(Result);
  end;
end;

procedure TTurnProcessor.InitializeCampaignTurnState(AGameState: TGameState);
var
  I: Integer;
begin
  if AGameState = nil then
    Exit;

  RecalculateSubspaceLatency(AGameState);
  FEconomy.RecalculateAllFactions(AGameState);

  for I := 0 to AGameState.Fleets.Count - 1 do
    UpdateFleetVisualPosition(AGameState, AGameState.Fleets[I]);
end;

function TTurnProcessor.ExecuteTurn(AGameState: TGameState): TTurnSummary;
var
  Player: TFaction;
begin
  FillChar(Result, SizeOf(Result), 0);
  FLastError := '';

  if AGameState = nil then
  begin
    FLastError := 'GameState is nil.';
    Exit;
  end;

  Result.PreviousTurn := AGameState.CurrentTurn;
  Result.NewTurn := AGameState.CurrentTurn;
  Result.GameStatus := AGameState.GameStatus;
  Result.VictoryType := AGameState.VictoryType;
  Result.WinnerFactionID := AGameState.WinnerFactionID;

  if AGameState.GameStatus <> STATUS_GAME_ACTIVE then
  begin
    FLastError := 'Campaign is already concluded.';
    Exit;
  end;

  { Phase 1: AI Strategic Decisions }
  NotifyPhase('PROCESSING AI FACTIONS...');
  FAI.ProcessAllAIFactions(AGameState);

  { Phase 2: Subspace Latency Graph Evaluation }
  NotifyPhase('SYNCHRONIZING SUBSPACE RELAYS...');
  RecalculateSubspaceLatency(AGameState);

  { Phase 3: Fleet Command Latency & Subspace Transit }
  NotifyPhase('ADVANCING FLEET VECTORS...');
  ProcessFleetMovements(AGameState);

  { Phase 4: Orbital & Fleet Combat Resolution }
  NotifyPhase('RESOLVING TACTICAL ENGAGEMENTS...');
  FCombat.ProcessTurnCombat(AGameState);

  { Phase 5: Refresh Latency after Relay Raids / Captures }
  RecalculateSubspaceLatency(AGameState);

  { Phase 6: Economy, Research & Shipyard Production }
  NotifyPhase('COMPUTING IMPERIAL ECONOMY...');
  FEconomy.ProcessTurnEconomy(AGameState);

  { Phase 7: Directives, Governor Loyalty & Corruption }
  NotifyPhase('EVALUATING SECTOR GOVERNANCE...');
  FGovernance.ProcessTurnGovernance(AGameState);

  { Phase 8: Galactic Senate Sessions & Resolutions }
  NotifyPhase('TALLYING GALACTIC SENATE...');
  ProcessSenateTurn(AGameState, Result);

  { Phase 9: Check Strategic Victory Conditions }
  NotifyPhase('AUDITING STRATEGIC OBJECTIVES...');
  EvaluateVictoryConditions(AGameState, Result);

  { Phase 10: Advance Turn & Sync Projections }
  if AGameState.GameStatus = STATUS_GAME_ACTIVE then
    AGameState.CurrentTurn := AGameState.CurrentTurn + 1;

  RecalculateSubspaceLatency(AGameState);
  FEconomy.RecalculateAllFactions(AGameState);

  Result.NewTurn := AGameState.CurrentTurn;
  Result.GameStatus := AGameState.GameStatus;
  Result.VictoryType := AGameState.VictoryType;
  Result.WinnerFactionID := AGameState.WinnerFactionID;

  Player := FindFactionByID(AGameState.Factions, AGameState.PlayerFactionID);
  if Player = nil then
    Player := FindPlayerFaction(AGameState.Factions);

  if Player <> nil then
  begin
    Result.PlayerNetCredits := Player.NetCreditsPerTurn;
    Result.PlayerNetAlloy := Player.NetAlloyPerTurn;
    Result.PlayerNetResearch := Player.NetResearchPerTurn;
    Result.PlayerNetLeverage := Player.NetLeveragePerTurn;
    Result.ArrivingTelemetryCount := CountArrivingTelemetry(
      AGameState, Player.ID, AGameState.CurrentTurn);
    Result.HasCriticalAlert := HasCriticalArrival(
      AGameState.TelemetryReports, Player.ID, AGameState.CurrentTurn);
  end;

  { Phase 11: Periodic Autosave & History Persistence }
  if (FSaveLoad <> nil) and (FAutoSaveInterval > 0) and
     (((AGameState.CurrentTurn mod FAutoSaveInterval) = 0) or
      (AGameState.GameStatus <> STATUS_GAME_ACTIVE)) then
  begin
    NotifyPhase('WRITING AUTOSAVE SNAPSHOT...');
    Result.AutoSaved := FSaveLoad.SaveTurnSnapshot(AGameState);
    if not Result.AutoSaved then
      FLastError := FSaveLoad.LastError;
  end;

  NotifyPhase('TURN SYNCHRONIZATION COMPLETE');
end;

function TTurnProcessor.IssueFleetMoveOrder(AGameState: TGameState;
  const AFactionID, AFleetID, ATargetSystemID: string): Boolean;
var
  Fac: TFaction;
  Fleet: TFleet;
  OriginSys, TargetSys: TStarSystem;
  Lane: TSubspaceLane;
  LaneWeight, TransitTurns, EffectiveLatency: Integer;
begin
  Result := False;
  FLastError := '';

  if AGameState = nil then
  begin
    FLastError := 'GameState is nil.';
    Exit;
  end;

  Fac := FindFactionByID(AGameState.Factions, AFactionID);
  Fleet := FindFleetByID(AGameState.Fleets, AFleetID);
  if (Fac = nil) or (Fleet = nil) or (not Fleet.IsOwnedBy(AFactionID)) then
  begin
    FLastError := 'Invalid faction or fleet.';
    Exit;
  end;

  if Fleet.IsDestroyed then
  begin
    FLastError := 'Cannot order a destroyed fleet.';
    Exit;
  end;

  if Fleet.IsMoving then
  begin
    FLastError := 'Fleet is already in subspace transit.';
    Exit;
  end;

  OriginSys := FindSystemByID(AGameState, Fleet.CurrentSystemID);
  TargetSys := FindSystemByID(AGameState, ATargetSystemID);
  if (OriginSys = nil) or (TargetSys = nil) then
  begin
    FLastError := 'Origin or destination star system not found.';
    Exit;
  end;

  if OriginSys.ID = TargetSys.ID then
  begin
    FLastError := 'Fleet is already orbiting the target system.';
    Exit;
  end;

  if not OriginSys.IsConnectedTo(TargetSys.ID) then
  begin
    FLastError := Format('No direct subspace lane between %s and %s.',
      [OriginSys.Name, TargetSys.Name]);
    Exit;
  end;

  LaneWeight := 1;
  Lane := FindLaneBetween(AGameState, OriginSys.ID, TargetSys.ID);
  if Lane <> nil then
    LaneWeight := Lane.GetEffectiveLatencyWeight;

  TransitTurns := Fleet.CalculateTransitTurns(LaneWeight, AGameState.Blueprints);

  if Fac.IsPlayer then
  begin
    if OriginSys.ComputedLatency >= LATENCY_UNREACHABLE then
    begin
      FLastError := Format('SIGNAL LOST: No subspace uplink to %s.', [OriginSys.Name]);
      Exit;
    end;
    EffectiveLatency := Max(0,
      OriginSys.ComputedLatency - Fleet.GetMaxLatencyReduction(AGameState.Blueprints));
  end
  else
    EffectiveLatency := 0;

  Fleet.QueueMoveOrder(TargetSys.ID, EffectiveLatency, TransitTurns);
  UpdateFleetVisualPosition(AGameState, Fleet);

  if EffectiveLatency <= 0 then
    EmitTelemetry(
      AGameState,
      AFactionID,
      SEVERITY_INFO,
      CATEGORY_COMMAND,
      Format('MOVE ORDER CONFIRMED // %s', [UpperCase(Fleet.Name)]),
      Format('VECTOR PLOTTED TO %s (ETA %d TURNS, T-0 SYNC).',
        [UpperCase(TargetSys.Name), TransitTurns]),
      TargetSys.ID,
      0
    )
  else
    EmitTelemetry(
      AGameState,
      AFactionID,
      SEVERITY_INFO,
      CATEGORY_COMMAND,
      Format('ORDER TRANSMITTED // %s', [UpperCase(Fleet.Name)]),
      Format('RELAYING MOVE VECTOR TO %s. SIGNAL ARRIVAL IN T-%d TURNS.',
        [UpperCase(TargetSys.Name), EffectiveLatency]),
      OriginSys.ID,
      0
    );

  Result := True;
end;

function TTurnProcessor.CastSenateVote(AGameState: TGameState;
  const AFactionID, AResolutionID, AVoteChoice: string;
  ALeverageToCommit: Integer): Boolean;
var
  Fac: TFaction;
  Res: TSenateResolution;
  I, ExistingLeverage, AdditionalLeverage, ClampedLeverage: Integer;
  ChoiceKey: string;
begin
  Result := False;
  FLastError := '';

  if AGameState = nil then
  begin
    FLastError := 'GameState is nil.';
    Exit;
  end;

  Fac := FindFactionByID(AGameState.Factions, AFactionID);
  Res := FindResolutionByID(AGameState.Resolutions, AResolutionID);
  if (Fac = nil) or Fac.IsEliminated or (Res = nil) then
  begin
    FLastError := 'Invalid faction or senate resolution.';
    Exit;
  end;

  if Res.Status <> RES_STATUS_ACTIVE then
  begin
    FLastError := 'Resolution is not open for voting.';
    Exit;
  end;

  ChoiceKey := UpperCase(Trim(AVoteChoice));
  if (ChoiceKey <> VOTE_CHOICE_FOR) and
     (ChoiceKey <> VOTE_CHOICE_AGAINST) and
     (ChoiceKey <> VOTE_CHOICE_ABSTAIN) then
  begin
    FLastError := 'Invalid vote choice.';
    Exit;
  end;

  ClampedLeverage := Max(0, ALeverageToCommit);
  if ChoiceKey = VOTE_CHOICE_ABSTAIN then
    ClampedLeverage := 0;

  ExistingLeverage := 0;
  for I := 0 to Res.Votes.Count - 1 do
    if Res.Votes[I].FactionID = AFactionID then
    begin
      ExistingLeverage := Res.Votes[I].LeverageCommitted;
      Break;
    end;

  AdditionalLeverage := ClampedLeverage - ExistingLeverage;
  if AdditionalLeverage > 0 then
  begin
    if not Fac.SpendResources(0.0, 0.0, AdditionalLeverage) then
    begin
      FLastError := Format('Insufficient Leverage (Need %d additional Leverage).',
        [AdditionalLeverage]);
      Exit;
    end;
  end
  else if AdditionalLeverage < 0 then
    Fac.AddResources(0.0, 0.0, 0.0, Abs(AdditionalLeverage));

  Res.SetVote(AFactionID, ChoiceKey, ClampedLeverage);
  Result := True;
end;

function TTurnProcessor.ExecuteCovertSignalSpoof(AGameState: TGameState;
  const AFactionID, ATargetRelayID: string): Boolean;
var
  Fac: TFaction;
  Relay: TRelayNode;
begin
  Result := False;
  FLastError := '';

  if AGameState = nil then
    Exit;

  Fac := FindFactionByID(AGameState.Factions, AFactionID);
  Relay := FindRelayByID(AGameState, ATargetRelayID);
  if (Fac = nil) or (Relay = nil) then
  begin
    FLastError := 'Invalid faction or relay target.';
    Exit;
  end;

  if Relay.IsOwnedBy(AFactionID) then
  begin
    FLastError := 'Cannot spoof your own relay node.';
    Exit;
  end;

  if not Fac.SpendResources(0.0, 0.0, LEVERAGE_COST_SIGNAL_SPOOF) then
  begin
    FLastError := Format('Insufficient Leverage (Need %d Leverage).',
      [LEVERAGE_COST_SIGNAL_SPOOF]);
    Exit;
  end;

  Relay.ApplyDamage(25.0);

  EmitTelemetry(
    AGameState,
    AFactionID,
    SEVERITY_SUCCESS,
    CATEGORY_INTEL,
    Format('SIGNAL SPOOF EXECUTED // %s', [UpperCase(Relay.Name)]),
    Format('COVERT CARRIER INJECTION DEGRADED HOSTILE RELAY TO %.0f%% (%s).',
      [Relay.Integrity, Relay.GetStatusLabel]),
    Relay.SystemID,
    0
  );

  Result := True;
end;

function TTurnProcessor.ExecuteCovertProxyFunding(AGameState: TGameState;
  const AFactionID, ATargetSystemID: string): Boolean;
var
  Fac: TFaction;
  Sys: TStarSystem;
  Gov: TGovernor;
begin
  Result := False;
  FLastError := '';

  if AGameState = nil then
    Exit;

  Fac := FindFactionByID(AGameState.Factions, AFactionID);
  Sys := FindSystemByID(AGameState, ATargetSystemID);
  if (Fac = nil) or (Sys = nil) then
  begin
    FLastError := 'Invalid faction or star system target.';
    Exit;
  end;

  if Sys.IsNeutral or Sys.IsOwnedBy(AFactionID) then
  begin
    FLastError := 'Proxy funding requires a rival-controlled star system.';
    Exit;
  end;

  Gov := FindGovernorAtSystem(AGameState, Sys.ID);
  if Gov = nil then
  begin
    FLastError := 'No rival governor assigned to target system.';
    Exit;
  end;

  if not Fac.SpendResources(0.0, 0.0, LEVERAGE_COST_PROXY_FUNDING) then
  begin
    FLastError := Format('Insufficient Leverage (Need %d Leverage).',
      [LEVERAGE_COST_PROXY_FUNDING]);
    Exit;
  end;

  Gov.Loyalty := Max(GOV_LOYALTY_MIN, Gov.Loyalty - 18.0);
  Gov.Corruption := Min(GOV_CORRUPTION_MAX, Gov.Corruption + 12.0);

  EmitTelemetry(
    AGameState,
    AFactionID,
    SEVERITY_SUCCESS,
    CATEGORY_INTEL,
    Format('PROXY DISSIDENTS FUNDED // %s', [UpperCase(Sys.Name)]),
    Format('COVERT OPERATION DESTABILIZED GOV. %s (EST. LOYALTY %.0f%%, CORRUPTION %.0f%%).',
      [UpperCase(Gov.Name), Gov.Loyalty, Gov.Corruption]),
    Sys.ID,
    0
  );

  Result := True;
end;

end.

