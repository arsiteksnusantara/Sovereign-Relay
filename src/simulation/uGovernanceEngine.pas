unit uGovernanceEngine;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, fpjson, jsonparser,
  uConstants, uTypes, uGameState,
  uStarSystem, uRelayNode, uGovernor, uFaction,
  uTelemetryReport, uSenateResolution;

const
  GOV_ACTION_RECRUIT_CREDITS  = 150.0;
  GOV_ACTION_AUDIT_CREDITS    = 80.0;
  GOV_ACTION_AUDIT_LEVERAGE   = 10;
  GOV_ACTION_COMMEND_CREDITS  = 100.0;
  GOV_ACTION_COMMEND_LEVERAGE = 10;
  GOV_ACTION_PURGE_CREDITS    = 120.0;
  GOV_ACTION_PURGE_LEVERAGE   = 25;

type
  TSenateGovernanceModifiers = record
    LoyaltyDrift: Double;
    CorruptionDrift: Double;
    CorruptionMult: Double;
    LatencyPenaltyMult: Double;
  end;

  TGovernorDriftPreview = record
    GovernorID: string;
    SystemID: string;
    DirectiveLoyaltyDelta: Double;
    IdeologyAffinityDelta: Double;
    FactionLoyaltyDrift: Double;
    SenateLoyaltyDrift: Double;
    IsolationLoyaltyPenalty: Double;
    TotalLoyaltyDelta: Double;

    DirectiveCorruptionDelta: Double;
    LatencyCorruptionDelta: Double;
    OversightCleanseDelta: Double;
    SenateCorruptionDelta: Double;
    TotalCorruptionDelta: Double;

    RebellionRisk: Boolean;
    StatusLabel: string;
  end;

  TFactionGovernanceSummary = record
    FactionID: string;
    TotalGovernors: Integer;
    AssignedGovernors: Integer;
    RebelliousGovernors: Integer;
    UnrestGovernors: Integer;
    AverageLoyalty: Double;
    AverageCorruption: Double;
    RebellionRatio: Double;
    IsCoupRisk: Boolean;
    IsCoupTriggered: Boolean;
  end;

  { TGovernanceEngine }

  TGovernanceEngine = class
  private
    FLastError: string;
    FTelemetrySeq: Integer;
    FGovernorNameIdx: Integer;

    function FindSystemByID(AGameState: TGameState;
      const ASystemID: string): TStarSystem;
    function FindDirectiveByID(AGameState: TGameState;
      const ADirectiveID: string): TDirectiveDef;
    function FindGovernorByID(AGameState: TGameState;
      const AGovernorID: string): TGovernor;
    function FindGovernorAtSystem(AGameState: TGameState;
      const ASystemID: string): TGovernor;
    function FindRelayAtSystem(AGameState: TGameState;
      const ASystemID: string): TRelayNode;

    function GenerateTelemetryID(ATurn: Integer; const APrefix: string): string;
    function GenerateGovernorID(AGameState: TGameState;
      const AFactionCode: string): string;
    function GenerateGovernorName: string;

    procedure EmitTelemetry(AGameState: TGameState;
      const AFactionID, ASeverity, ACategory, ATitle, ABody, ASystemID: string;
      ALatencyTurns: Integer);

    procedure ClampGovernorStats(AGov: TGovernor);
    procedure ApplyDirectiveOnEnact(AGameState: TGameState;
      ASystem: TStarSystem; ADirective: TDirectiveDef);
    procedure ProcessPendingDirectives(AGameState: TGameState);
    procedure ProcessGovernorTurn(AGameState: TGameState;
      AGov: TGovernor; const ASenateMods: TSenateGovernanceModifiers);
    procedure ProcessDirectiveRelayMaintenance(AGameState: TGameState);
    procedure EvaluateEmpireStability(AGameState: TGameState);
  public
    constructor Create;

    function GetSenateGovernanceModifiers(
      AGameState: TGameState): TSenateGovernanceModifiers;

    function GetDirectiveIdeologyAffinity(ADirective: TDirectiveDef;
      const AIdeology: string): Double;

    function PreviewGovernorTurnDrift(AGameState: TGameState;
      AGov: TGovernor): TGovernorDriftPreview;

    function CalculateFactionGovernance(AGameState: TGameState;
      AFaction: TFaction): TFactionGovernanceSummary;

    function IssueDirective(AGameState: TGameState;
      const AFactionID, ASystemID, ADirectiveID: string): Boolean;
    function CancelPendingDirective(AGameState: TGameState;
      const AFactionID, ASystemID: string): Boolean;

    function AssignGovernor(AGameState: TGameState;
      const AFactionID, AGovernorID, ASystemID: string): Boolean;
    function UnassignGovernor(AGameState: TGameState;
      const AFactionID, AGovernorID: string): Boolean;

    function RecruitGovernor(AGameState: TGameState;
      const AFactionID: string; const AAssignSystemID: string = '';
      const APreferredIdeology: string = ''): TGovernor;
    function AuditGovernor(AGameState: TGameState;
      const AFactionID, AGovernorID: string): Boolean;
    function CommendGovernor(AGameState: TGameState;
      const AFactionID, AGovernorID: string): Boolean;
    function PurgeGovernor(AGameState: TGameState;
      const AFactionID, AGovernorID: string): Boolean;

    procedure ProcessTurnGovernance(AGameState: TGameState);

    property LastError: string read FLastError;
  end;

implementation

const
  PROCEDURAL_GOV_NAMES: array[0..15] of string = (
    'A. Thorne',
    'K. Lindholm',
    'S. Takahashi',
    'M. Delacroix',
    'R. Orlov',
    'C. Mercer',
    'N. Al-Mansoor',
    'T. Halvorsen',
    'E. Sterling',
    'V. Kowalski',
    'L. Castellanos',
    'D. Okafor',
    'H. Lindqvist',
    'J. Ashford',
    'I. Solberg',
    'P. Vasconcelos'
  );

  PROCEDURAL_IDEOLOGIES: array[0..3] of string = (
    'Technocrat',
    'Militarist',
    'Mercantilist',
    'Autonomist'
  );

{ TGovernanceEngine }

constructor TGovernanceEngine.Create;
begin
  inherited Create;
  FLastError := '';
  FTelemetrySeq := 0;
  FGovernorNameIdx := 0;
end;

function TGovernanceEngine.FindSystemByID(AGameState: TGameState;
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

function TGovernanceEngine.FindDirectiveByID(AGameState: TGameState;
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

function TGovernanceEngine.FindGovernorByID(AGameState: TGameState;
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

function TGovernanceEngine.FindGovernorAtSystem(AGameState: TGameState;
  const ASystemID: string): TGovernor;
var
  I: Integer;
  Sys: TStarSystem;
begin
  Result := nil;
  if (AGameState = nil) or (ASystemID = '') then
    Exit;

  Sys := FindSystemByID(AGameState, ASystemID);
  if (Sys <> nil) and (Sys.GovernorID <> '') then
  begin
    Result := FindGovernorByID(AGameState, Sys.GovernorID);
    if Result <> nil then
      Exit;
  end;

  for I := 0 to AGameState.Governors.Count - 1 do
    if AGameState.Governors[I].AssignedSystemID = ASystemID then
      Exit(AGameState.Governors[I]);
end;

function TGovernanceEngine.FindRelayAtSystem(AGameState: TGameState;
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

function TGovernanceEngine.GenerateTelemetryID(ATurn: Integer;
  const APrefix: string): string;
begin
  Inc(FTelemetrySeq);
  Result := Format('tel_%s_t%d_%d', [APrefix, ATurn, FTelemetrySeq]);
end;

function TGovernanceEngine.GenerateGovernorID(AGameState: TGameState;
  const AFactionCode: string): string;
var
  Idx: Integer;
  Candidate: string;
begin
  Idx := AGameState.Governors.Count + 1;
  repeat
    Candidate := Format('gov_%s_%3.3d', [LowerCase(AFactionCode), Idx]);
    Inc(Idx);
  until FindGovernorByID(AGameState, Candidate) = nil;
  Result := Candidate;
end;

function TGovernanceEngine.GenerateGovernorName: string;
begin
  Result := PROCEDURAL_GOV_NAMES[FGovernorNameIdx mod Length(PROCEDURAL_GOV_NAMES)];
  Inc(FGovernorNameIdx);
end;

procedure TGovernanceEngine.EmitTelemetry(AGameState: TGameState;
  const AFactionID, ASeverity, ACategory, ATitle, ABody, ASystemID: string;
  ALatencyTurns: Integer);
var
  Report: TTelemetryReport;
begin
  if (AGameState = nil) or (AFactionID = '') then
    Exit;

  Report := TTelemetryReport.Create(
    GenerateTelemetryID(AGameState.CurrentTurn, 'gov'),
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

procedure TGovernanceEngine.ClampGovernorStats(AGov: TGovernor);
begin
  if AGov = nil then
    Exit;

  AGov.Competence := EnsureRange(AGov.Competence, GOV_COMPETENCE_MIN, GOV_COMPETENCE_MAX);
  AGov.Loyalty := EnsureRange(AGov.Loyalty, GOV_LOYALTY_MIN, GOV_LOYALTY_MAX);
  AGov.Corruption := EnsureRange(AGov.Corruption, GOV_CORRUPTION_MIN, GOV_CORRUPTION_MAX);
end;

function TGovernanceEngine.GetSenateGovernanceModifiers(
  AGameState: TGameState): TSenateGovernanceModifiers;
var
  I: Integer;
  Res: TSenateResolution;
  Data: TJSONData;
  Obj: TJSONObject;
  Val: TJSONData;
begin
  Result.LoyaltyDrift := 0.0;
  Result.CorruptionDrift := 0.0;
  Result.CorruptionMult := 1.0;
  Result.LatencyPenaltyMult := 1.0;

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

          Val := Obj.Find('loyalty_drift');
          if (Val <> nil) and (Val.JSONType = jtNumber) then
            Result.LoyaltyDrift := Result.LoyaltyDrift + Val.AsFloat;

          Val := Obj.Find('governor_loyalty_delta');
          if (Val <> nil) and (Val.JSONType = jtNumber) then
            Result.LoyaltyDrift := Result.LoyaltyDrift + Val.AsFloat;

          Val := Obj.Find('corruption_drift');
          if (Val <> nil) and (Val.JSONType = jtNumber) then
            Result.CorruptionDrift := Result.CorruptionDrift + Val.AsFloat;

          Val := Obj.Find('corruption_mult');
          if (Val <> nil) and (Val.JSONType = jtNumber) then
            Result.CorruptionMult := Result.CorruptionMult * Val.AsFloat;

          Val := Obj.Find('latency_penalty_mult');
          if (Val <> nil) and (Val.JSONType = jtNumber) then
            Result.LatencyPenaltyMult := Result.LatencyPenaltyMult * Val.AsFloat;
        end;
      except
      end;
    finally
      FreeAndNil(Data);
    end;
  end;

  Result.CorruptionMult := EnsureRange(Result.CorruptionMult, 0.25, 2.5);
  Result.LatencyPenaltyMult := EnsureRange(Result.LatencyPenaltyMult, 0.25, 2.5);
end;

function TGovernanceEngine.GetDirectiveIdeologyAffinity(
  ADirective: TDirectiveDef; const AIdeology: string): Double;
begin
  Result := 0.0;
  if ADirective = nil then
    Exit;

  if SameText(AIdeology, 'Militarist') then
    Result := ADirective.AffinityMilitarist
  else if SameText(AIdeology, 'Technocrat') then
    Result := ADirective.AffinityTechnocrat
  else if SameText(AIdeology, 'Mercantilist') then
    Result := ADirective.AffinityMercantilist
  else if SameText(AIdeology, 'Autonomist') then
    Result := ADirective.AffinityAutonomist;
end;

function TGovernanceEngine.PreviewGovernorTurnDrift(AGameState: TGameState;
  AGov: TGovernor): TGovernorDriftPreview;
var
  Sys: TStarSystem;
  Fac: TFaction;
  DirDef: TDirectiveDef;
  SenateMods: TSenateGovernanceModifiers;
  EffLatency: Integer;
  ProjectedLoyalty: Double;
begin
  Result.GovernorID := '';
  Result.SystemID := '';
  Result.DirectiveLoyaltyDelta := 0.0;
  Result.IdeologyAffinityDelta := 0.0;
  Result.FactionLoyaltyDrift := 0.0;
  Result.SenateLoyaltyDrift := 0.0;
  Result.IsolationLoyaltyPenalty := 0.0;
  Result.TotalLoyaltyDelta := 0.0;

  Result.DirectiveCorruptionDelta := 0.0;
  Result.LatencyCorruptionDelta := 0.0;
  Result.OversightCleanseDelta := 0.0;
  Result.SenateCorruptionDelta := 0.0;
  Result.TotalCorruptionDelta := 0.0;

  Result.RebellionRisk := False;
  Result.StatusLabel := 'UNASSIGNED';

  if (AGameState = nil) or (AGov = nil) then
    Exit;

  Result.GovernorID := AGov.ID;
  Result.SystemID := AGov.AssignedSystemID;

  if AGov.AssignedSystemID = '' then
    Exit;

  Sys := FindSystemByID(AGameState, AGov.AssignedSystemID);
  if (Sys = nil) or (not Sys.IsOwnedBy(AGov.FactionID)) then
    Exit;

  Fac := FindFactionByID(AGameState.Factions, AGov.FactionID);
  SenateMods := GetSenateGovernanceModifiers(AGameState);
  DirDef := FindDirectiveByID(AGameState, Sys.ActiveDirectiveID);

  if DirDef <> nil then
  begin
    Result.DirectiveLoyaltyDelta := DirDef.LoyaltyDelta;
    Result.IdeologyAffinityDelta := GetDirectiveIdeologyAffinity(DirDef, AGov.Ideology);
    Result.DirectiveCorruptionDelta := DirDef.CorruptionDelta;
  end;

  if Fac <> nil then
    Result.FactionLoyaltyDrift := Fac.Modifiers.GovernorLoyaltyDrift;

  Result.SenateLoyaltyDrift := SenateMods.LoyaltyDrift;
  Result.SenateCorruptionDelta := SenateMods.CorruptionDrift;

  if Sys.IsCoreWorld then
    EffLatency := 0
  else if Sys.ComputedLatency >= LATENCY_UNREACHABLE then
    EffLatency := LATENCY_MAX_TURNS
  else
    EffLatency := Max(0, Sys.ComputedLatency);

  if EffLatency >= GOV_REBELLION_MIN_LATENCY then
    Result.IsolationLoyaltyPenalty :=
      -((EffLatency - 1) * 1.25 * SenateMods.LatencyPenaltyMult);

  if AGov.Corruption >= 50.0 then
    Result.IsolationLoyaltyPenalty := Result.IsolationLoyaltyPenalty - 0.75;

  if EffLatency > 0 then
  begin
    Result.LatencyCorruptionDelta :=
      EffLatency * GOV_LATENCY_CORRUPTION_RATE *
      (1.15 - (AGov.Competence * 0.06)) *
      SenateMods.CorruptionMult * SenateMods.LatencyPenaltyMult;
  end
  else
  begin
    Result.OversightCleanseDelta := -0.75;
  end;

  Result.TotalLoyaltyDelta :=
    Result.DirectiveLoyaltyDelta +
    Result.IdeologyAffinityDelta +
    Result.FactionLoyaltyDrift +
    Result.SenateLoyaltyDrift +
    Result.IsolationLoyaltyPenalty;

  Result.TotalCorruptionDelta :=
    Result.DirectiveCorruptionDelta +
    Result.LatencyCorruptionDelta +
    Result.OversightCleanseDelta +
    Result.SenateCorruptionDelta;

  ProjectedLoyalty := EnsureRange(
    AGov.Loyalty + Result.TotalLoyaltyDelta,
    GOV_LOYALTY_MIN,
    GOV_LOYALTY_MAX
  );

  Result.RebellionRisk :=
    (not Sys.IsCoreWorld) and
    (ProjectedLoyalty <= GOV_REBELLION_LOYALTY_LIMIT) and
    (EffLatency >= GOV_REBELLION_MIN_LATENCY);

  if AGov.IsRebellious then
    Result.StatusLabel := 'REBELLIOUS'
  else if Result.RebellionRisk then
    Result.StatusLabel := 'COUP IMMINENT'
  else if AGov.Loyalty < GOV_LOYALTY_UNREST_MAX then
    Result.StatusLabel := 'UNREST'
  else if AGov.Loyalty < GOV_LOYALTY_STABLE_MIN then
    Result.StatusLabel := 'WAVERING'
  else
    Result.StatusLabel := 'LOYAL';
end;

function TGovernanceEngine.CalculateFactionGovernance(AGameState: TGameState;
  AFaction: TFaction): TFactionGovernanceSummary;
var
  I: Integer;
  Gov: TGovernor;
  SumLoyalty, SumCorruption: Double;
begin
  Result.FactionID := '';
  Result.TotalGovernors := 0;
  Result.AssignedGovernors := 0;
  Result.RebelliousGovernors := 0;
  Result.UnrestGovernors := 0;
  Result.AverageLoyalty := 0.0;
  Result.AverageCorruption := 0.0;
  Result.RebellionRatio := 0.0;
  Result.IsCoupRisk := False;
  Result.IsCoupTriggered := False;

  if (AGameState = nil) or (AFaction = nil) then
    Exit;

  Result.FactionID := AFaction.ID;
  SumLoyalty := 0.0;
  SumCorruption := 0.0;

  for I := 0 to AGameState.Governors.Count - 1 do
  begin
    Gov := AGameState.Governors[I];
    if Gov.FactionID <> AFaction.ID then
      Continue;

    Inc(Result.TotalGovernors);
    if Gov.AssignedSystemID <> '' then
    begin
      Inc(Result.AssignedGovernors);
      SumLoyalty := SumLoyalty + Gov.Loyalty;
      SumCorruption := SumCorruption + Gov.Corruption;

      if Gov.IsRebellious then
        Inc(Result.RebelliousGovernors)
      else if Gov.Loyalty < GOV_LOYALTY_UNREST_MAX then
        Inc(Result.UnrestGovernors);
    end;
  end;

  if Result.AssignedGovernors > 0 then
  begin
    Result.AverageLoyalty := SumLoyalty / Result.AssignedGovernors;
    Result.AverageCorruption := SumCorruption / Result.AssignedGovernors;
    Result.RebellionRatio := Result.RebelliousGovernors / Result.AssignedGovernors;
    Result.IsCoupRisk :=
      (Result.RebellionRatio >= (GOV_EMPIRE_COUP_RATIO * 0.65)) or
      ((Result.RebelliousGovernors > 0) and (Result.AverageLoyalty < GOV_LOYALTY_UNREST_MAX));
    Result.IsCoupTriggered :=
      (Result.AssignedGovernors >= 2) and
      (Result.RebellionRatio >= GOV_EMPIRE_COUP_RATIO);
  end;
end;

procedure TGovernanceEngine.ApplyDirectiveOnEnact(AGameState: TGameState;
  ASystem: TStarSystem; ADirective: TDirectiveDef);
var
  Gov: TGovernor;
begin
  if (AGameState = nil) or (ASystem = nil) or (ADirective = nil) then
    Exit;

  Gov := FindGovernorAtSystem(AGameState, ASystem.ID);
  if Gov = nil then
    Exit;

  Gov.Loyalty := Gov.Loyalty + ADirective.OnEnactLoyaltyDelta;
  Gov.Corruption := Gov.Corruption + ADirective.OnEnactCorruptionDelta;
  ClampGovernorStats(Gov);
end;

function TGovernanceEngine.IssueDirective(AGameState: TGameState;
  const AFactionID, ASystemID, ADirectiveID: string): Boolean;
var
  Fac: TFaction;
  Sys: TStarSystem;
  DirDef: TDirectiveDef;
  Latency: Integer;
  DirTitle: string;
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
    FLastError := 'Target star system is not controlled by this faction.';
    Exit;
  end;

  DirDef := nil;
  if ADirectiveID <> '' then
  begin
    DirDef := FindDirectiveByID(AGameState, ADirectiveID);
    if DirDef = nil then
    begin
      FLastError := Format('Unknown directive "%s".', [ADirectiveID]);
      Exit;
    end;
    DirTitle := DirDef.Name;
  end
  else
    DirTitle := 'STAND DOWN (NONE)';

  if Fac.IsPlayer then
  begin
    if Sys.ComputedLatency >= LATENCY_UNREACHABLE then
    begin
      FLastError := Format('SIGNAL LOST: Cannot transmit directive to %s without relay coverage.',
        [Sys.Name]);
      Exit;
    end;
    Latency := Max(0, Sys.ComputedLatency);
  end
  else
    Latency := 0;

  if (Sys.ActiveDirectiveID = ADirectiveID) and (not Sys.HasPendingDirective) then
  begin
    FLastError := Format('Directive "%s" is already active in %s.',
      [DirTitle, Sys.Name]);
    Exit;
  end;

  Sys.QueueDirective(ADirectiveID, Latency);

  if Latency <= 0 then
  begin
    if DirDef <> nil then
      ApplyDirectiveOnEnact(AGameState, Sys, DirDef);

    EmitTelemetry(
      AGameState,
      AFactionID,
      SEVERITY_INFO,
      CATEGORY_GOVERNANCE,
      Format('DIRECTIVE ENACTED // %s', [UpperCase(Sys.Name)]),
      Format('%s IS NOW ACTIVE IN %s (T-0 SYNC).',
        [UpperCase(DirTitle), UpperCase(Sys.Name)]),
      Sys.ID,
      0
    );
  end
  else
  begin
    EmitTelemetry(
      AGameState,
      AFactionID,
      SEVERITY_INFO,
      CATEGORY_COMMAND,
      Format('DIRECTIVE TRANSMITTED // %s', [UpperCase(Sys.Name)]),
      Format('%s QUEUED VIA SUBSPACE RELAY. ARRIVAL IN T-%d TURNS.',
        [UpperCase(DirTitle), Latency]),
      Sys.ID,
      0
    );
  end;

  Result := True;
end;

function TGovernanceEngine.CancelPendingDirective(AGameState: TGameState;
  const AFactionID, ASystemID: string): Boolean;
var
  Sys: TStarSystem;
begin
  Result := False;
  FLastError := '';

  if AGameState = nil then
    Exit;

  Sys := FindSystemByID(AGameState, ASystemID);
  if (Sys = nil) or (not Sys.IsOwnedBy(AFactionID)) then
  begin
    FLastError := 'System not controlled by faction.';
    Exit;
  end;

  if not Sys.HasPendingDirective then
  begin
    FLastError := 'No pending directive in transit for this system.';
    Exit;
  end;

  Sys.CancelPendingDirective;
  Result := True;
end;

function TGovernanceEngine.AssignGovernor(AGameState: TGameState;
  const AFactionID, AGovernorID, ASystemID: string): Boolean;
var
  Gov, PrevGov: TGovernor;
  Sys, OldSys: TStarSystem;
begin
  Result := False;
  FLastError := '';

  if AGameState = nil then
    Exit;

  Gov := FindGovernorByID(AGameState, AGovernorID);
  if (Gov = nil) or (Gov.FactionID <> AFactionID) then
  begin
    FLastError := 'Governor not found or belongs to another faction.';
    Exit;
  end;

  Sys := FindSystemByID(AGameState, ASystemID);
  if (Sys = nil) or (not Sys.IsOwnedBy(AFactionID)) then
  begin
    FLastError := 'Target star system is not controlled by faction.';
    Exit;
  end;

  if Gov.AssignedSystemID <> '' then
  begin
    OldSys := FindSystemByID(AGameState, Gov.AssignedSystemID);
    if (OldSys <> nil) and (OldSys.GovernorID = Gov.ID) then
      OldSys.GovernorID := '';
  end;

  if (Sys.GovernorID <> '') and (Sys.GovernorID <> Gov.ID) then
  begin
    PrevGov := FindGovernorByID(AGameState, Sys.GovernorID);
    if PrevGov <> nil then
      PrevGov.AssignedSystemID := '';
  end;

  Gov.AssignedSystemID := Sys.ID;
  Sys.GovernorID := Gov.ID;

  EmitTelemetry(
    AGameState,
    AFactionID,
    SEVERITY_INFO,
    CATEGORY_GOVERNANCE,
    Format('GOVERNOR APPOINTED // %s', [UpperCase(Sys.Name)]),
    Format('GOV. %s (%s, COMP %d) ASSUMED ADMINISTRATION OF %s.',
      [UpperCase(Gov.Name), UpperCase(Gov.Ideology), Gov.Competence, UpperCase(Sys.Name)]),
    Sys.ID,
    0
  );

  Result := True;
end;

function TGovernanceEngine.UnassignGovernor(AGameState: TGameState;
  const AFactionID, AGovernorID: string): Boolean;
var
  Gov: TGovernor;
  Sys: TStarSystem;
begin
  Result := False;
  FLastError := '';

  if AGameState = nil then
    Exit;

  Gov := FindGovernorByID(AGameState, AGovernorID);
  if (Gov = nil) or (Gov.FactionID <> AFactionID) then
  begin
    FLastError := 'Governor not found or belongs to another faction.';
    Exit;
  end;

  if Gov.AssignedSystemID <> '' then
  begin
    Sys := FindSystemByID(AGameState, Gov.AssignedSystemID);
    if (Sys <> nil) and (Sys.GovernorID = Gov.ID) then
      Sys.GovernorID := '';
    Gov.AssignedSystemID := '';
  end;

  Result := True;
end;

function TGovernanceEngine.RecruitGovernor(AGameState: TGameState;
  const AFactionID: string; const AAssignSystemID: string;
  const APreferredIdeology: string): TGovernor;
var
  Fac: TFaction;
  NewGov: TGovernor;
  IdeologyChoice: string;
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

  if not Fac.SpendResources(GOV_ACTION_RECRUIT_CREDITS, 0.0, 0) then
  begin
    FLastError := Format('Insufficient Credits (Need %.0f Cr).',
      [GOV_ACTION_RECRUIT_CREDITS]);
    Exit;
  end;

  if Trim(APreferredIdeology) <> '' then
    IdeologyChoice := APreferredIdeology
  else
    IdeologyChoice := PROCEDURAL_IDEOLOGIES[
      (AGameState.Governors.Count + AGameState.CurrentTurn) mod Length(PROCEDURAL_IDEOLOGIES)
    ];

  NewGov := TGovernor.Create;
  NewGov.ID := GenerateGovernorID(AGameState, Fac.Code);
  NewGov.Name := GenerateGovernorName;
  NewGov.FactionID := AFactionID;
  NewGov.AssignedSystemID := '';
  NewGov.Competence := 2 + ((AGameState.CurrentTurn + AGameState.Governors.Count) mod 3);
  NewGov.Ideology := IdeologyChoice;
  NewGov.Loyalty := 78.0;
  NewGov.Corruption := 8.0;
  NewGov.IsRebellious := False;
  ClampGovernorStats(NewGov);

  AGameState.Governors.Add(NewGov);

  if AAssignSystemID <> '' then
    AssignGovernor(AGameState, AFactionID, NewGov.ID, AAssignSystemID);

  Result := NewGov;
end;

function TGovernanceEngine.AuditGovernor(AGameState: TGameState;
  const AFactionID, AGovernorID: string): Boolean;
var
  Fac: TFaction;
  Gov: TGovernor;
  Sys: TStarSystem;
  Latency: Integer;
begin
  Result := False;
  FLastError := '';

  if AGameState = nil then
    Exit;

  Fac := FindFactionByID(AGameState.Factions, AFactionID);
  Gov := FindGovernorByID(AGameState, AGovernorID);
  if (Fac = nil) or (Gov = nil) or (Gov.FactionID <> AFactionID) then
  begin
    FLastError := 'Invalid faction or governor.';
    Exit;
  end;

  if not Fac.SpendResources(GOV_ACTION_AUDIT_CREDITS, 0.0, GOV_ACTION_AUDIT_LEVERAGE) then
  begin
    FLastError := Format('Insufficient resources (Need %.0f Cr, %d Leverage).',
      [GOV_ACTION_AUDIT_CREDITS, GOV_ACTION_AUDIT_LEVERAGE]);
    Exit;
  end;

  Gov.Corruption := Gov.Corruption - 22.0;
  Gov.Loyalty := Gov.Loyalty - 6.0;
  ClampGovernorStats(Gov);

  Latency := 0;
  Sys := FindSystemByID(AGameState, Gov.AssignedSystemID);
  if (Sys <> nil) and Fac.IsPlayer and (Sys.ComputedLatency < LATENCY_UNREACHABLE) then
    Latency := Sys.ComputedLatency;

  EmitTelemetry(
    AGameState,
    AFactionID,
    SEVERITY_SUCCESS,
    CATEGORY_GOVERNANCE,
    Format('IMPERIAL AUDIT // GOV. %s', [UpperCase(Gov.Name)]),
    Format('INTERNAL AFFAIRS AUDIT COMPLETE. CORRUPTION REDUCED TO %.0f%% (LOYALTY %.0f%%).',
      [Gov.Corruption, Gov.Loyalty]),
    Gov.AssignedSystemID,
    Latency
  );

  Result := True;
end;

function TGovernanceEngine.CommendGovernor(AGameState: TGameState;
  const AFactionID, AGovernorID: string): Boolean;
var
  Fac: TFaction;
  Gov: TGovernor;
  Sys: TStarSystem;
  Latency: Integer;
begin
  Result := False;
  FLastError := '';

  if AGameState = nil then
    Exit;

  Fac := FindFactionByID(AGameState.Factions, AFactionID);
  Gov := FindGovernorByID(AGameState, AGovernorID);
  if (Fac = nil) or (Gov = nil) or (Gov.FactionID <> AFactionID) then
  begin
    FLastError := 'Invalid faction or governor.';
    Exit;
  end;

  if not Fac.SpendResources(GOV_ACTION_COMMEND_CREDITS, 0.0, GOV_ACTION_COMMEND_LEVERAGE) then
  begin
    FLastError := Format('Insufficient resources (Need %.0f Cr, %d Leverage).',
      [GOV_ACTION_COMMEND_CREDITS, GOV_ACTION_COMMEND_LEVERAGE]);
    Exit;
  end;

  Gov.Loyalty := Gov.Loyalty + 18.0;
  ClampGovernorStats(Gov);
  if Gov.IsRebellious and (Gov.Loyalty >= GOV_LOYALTY_STABLE_MIN) then
    Gov.IsRebellious := False;

  Latency := 0;
  Sys := FindSystemByID(AGameState, Gov.AssignedSystemID);
  if (Sys <> nil) and Fac.IsPlayer and (Sys.ComputedLatency < LATENCY_UNREACHABLE) then
    Latency := Sys.ComputedLatency;

  EmitTelemetry(
    AGameState,
    AFactionID,
    SEVERITY_SUCCESS,
    CATEGORY_GOVERNANCE,
    Format('EXECUTIVE COMMENDATION // GOV. %s', [UpperCase(Gov.Name)]),
    Format('SECTOR STIPEND AND HONORS DISPATCHED. LOYALTY RESTORED TO %.0f%%.',
      [Gov.Loyalty]),
    Gov.AssignedSystemID,
    Latency
  );

  Result := True;
end;

function TGovernanceEngine.PurgeGovernor(AGameState: TGameState;
  const AFactionID, AGovernorID: string): Boolean;
var
  Fac: TFaction;
  Gov: TGovernor;
  Sys: TStarSystem;
  OldName, SysID, SysName: string;
  Idx: Integer;
begin
  Result := False;
  FLastError := '';

  if AGameState = nil then
    Exit;

  Fac := FindFactionByID(AGameState.Factions, AFactionID);
  Gov := FindGovernorByID(AGameState, AGovernorID);
  if (Fac = nil) or (Gov = nil) or (Gov.FactionID <> AFactionID) then
  begin
    FLastError := 'Invalid faction or governor.';
    Exit;
  end;

  if not Fac.SpendResources(GOV_ACTION_PURGE_CREDITS, 0.0, GOV_ACTION_PURGE_LEVERAGE) then
  begin
    FLastError := Format('Insufficient resources (Need %.0f Cr, %d Leverage).',
      [GOV_ACTION_PURGE_CREDITS, GOV_ACTION_PURGE_LEVERAGE]);
    Exit;
  end;

  OldName := Gov.Name;
  SysID := Gov.AssignedSystemID;
  SysName := 'UNASSIGNED SECTOR';
  Sys := FindSystemByID(AGameState, SysID);
  if Sys <> nil then
  begin
    SysName := Sys.Name;
    if Sys.GovernorID = Gov.ID then
      Sys.GovernorID := '';
  end;

  Idx := AGameState.Governors.IndexOf(Gov);
  if Idx >= 0 then
    AGameState.Governors.Delete(Idx);

  EmitTelemetry(
    AGameState,
    AFactionID,
    SEVERITY_WARNING,
    CATEGORY_GOVERNANCE,
    Format('GOVERNOR REMOVED // %s', [UpperCase(SysName)]),
    Format('GOV. %s RELIEVED OF COMMAND BY EXECUTIVE ORDER. APPOINT A REPLACEMENT ADMINISTRATOR.',
      [UpperCase(OldName)]),
    SysID,
    0
  );

  Result := True;
end;

procedure TGovernanceEngine.ProcessPendingDirectives(AGameState: TGameState);
var
  I: Integer;
  Sys: TStarSystem;
  DirDef: TDirectiveDef;
  DirTitle: string;
begin
  if AGameState = nil then
    Exit;

  for I := 0 to AGameState.StarSystems.Count - 1 do
  begin
    Sys := AGameState.StarSystems[I];
    if Sys.IsNeutral or (not Sys.HasPendingDirective) then
      Continue;

    if Sys.AdvancePendingDirective then
    begin
      DirDef := FindDirectiveByID(AGameState, Sys.ActiveDirectiveID);
      if DirDef <> nil then
      begin
        ApplyDirectiveOnEnact(AGameState, Sys, DirDef);
        DirTitle := DirDef.Name;
      end
      else
        DirTitle := 'STAND DOWN (NONE)';

      EmitTelemetry(
        AGameState,
        Sys.OwnerFactionID,
        SEVERITY_SUCCESS,
        CATEGORY_GOVERNANCE,
        Format('DIRECTIVE ARRIVED // %s', [UpperCase(Sys.Name)]),
        Format('SUBSPACE MANDATE CONFIRMED: %s NOW IN EFFECT AT %s.',
          [UpperCase(DirTitle), UpperCase(Sys.Name)]),
        Sys.ID,
        Sys.ComputedLatency
      );
    end;
  end;
end;

procedure TGovernanceEngine.ProcessGovernorTurn(AGameState: TGameState;
  AGov: TGovernor; const ASenateMods: TSenateGovernanceModifiers);
var
  Sys: TStarSystem;
  Fac: TFaction;
  Preview: TGovernorDriftPreview;
  PrevLoyalty, PrevCorruption: Double;
  WasRebellious: Boolean;
  ReportLatency: Integer;
begin
  if (AGameState = nil) or (AGov = nil) or (AGov.AssignedSystemID = '') then
    Exit;

  Sys := FindSystemByID(AGameState, AGov.AssignedSystemID);
  if (Sys = nil) or (not Sys.IsOwnedBy(AGov.FactionID)) then
  begin
    AGov.AssignedSystemID := '';
    AGov.IsRebellious := False;
    Exit;
  end;

  Fac := FindFactionByID(AGameState.Factions, AGov.FactionID);
  if (Fac = nil) or Fac.IsEliminated then
    Exit;

  PrevLoyalty := AGov.Loyalty;
  PrevCorruption := AGov.Corruption;
  WasRebellious := AGov.IsRebellious;

  Preview := PreviewGovernorTurnDrift(AGameState, AGov);

  AGov.Loyalty := AGov.Loyalty + Preview.TotalLoyaltyDelta;
  AGov.Corruption := AGov.Corruption + Preview.TotalCorruptionDelta;
  ClampGovernorStats(AGov);

  if Fac.IsPlayer then
  begin
    if Sys.ComputedLatency >= LATENCY_UNREACHABLE then
      ReportLatency := LATENCY_MAX_TURNS
    else
      ReportLatency := Max(0, Sys.ComputedLatency);
  end
  else
    ReportLatency := 0;

  { Rebellion State Transitions }
  if (not Sys.IsCoreWorld) and
     (AGov.Loyalty <= GOV_REBELLION_LOYALTY_LIMIT) and
     (Sys.ComputedLatency >= GOV_REBELLION_MIN_LATENCY) then
  begin
    AGov.IsRebellious := True;
    if not WasRebellious then
    begin
      EmitTelemetry(
        AGameState,
        Fac.ID,
        SEVERITY_CRITICAL,
        CATEGORY_GOVERNANCE,
        Format('GOVERNOR REBELLION // %s', [UpperCase(Sys.Name)]),
        Format('GOV. %s HAS DEFIED CENTRAL AUTHORITY (LOYALTY %.0f%%, LATENCY T-%d). OUTPUT SEVERELY DISRUPTED.',
          [UpperCase(AGov.Name), AGov.Loyalty, Sys.ComputedLatency]),
        Sys.ID,
        ReportLatency
      );
    end;
  end
  else if WasRebellious and (AGov.Loyalty >= GOV_LOYALTY_STABLE_MIN) then
  begin
    AGov.IsRebellious := False;
    EmitTelemetry(
      AGameState,
      Fac.ID,
      SEVERITY_SUCCESS,
      CATEGORY_GOVERNANCE,
      Format('ORDER RESTORED // %s', [UpperCase(Sys.Name)]),
      Format('GOV. %s REAFFIRMED COMPLIANCE WITH IMPERIAL COMMAND (LOYALTY %.0f%%).',
        [UpperCase(AGov.Name), AGov.Loyalty]),
      Sys.ID,
      ReportLatency
    );
  end
  else if (not AGov.IsRebellious) and
          (PrevLoyalty >= GOV_LOYALTY_UNREST_MAX) and
          (AGov.Loyalty < GOV_LOYALTY_UNREST_MAX) then
  begin
    EmitTelemetry(
      AGameState,
      Fac.ID,
      SEVERITY_WARNING,
      CATEGORY_GOVERNANCE,
      Format('LOYALTY UNREST // %s', [UpperCase(Sys.Name)]),
      Format('GOV. %s LOYALTY DROPPED TO %.0f%%. EXTEND RELAY COVERAGE OR ADJUST DIRECTIVES.',
        [UpperCase(AGov.Name), AGov.Loyalty]),
      Sys.ID,
      ReportLatency
    );
  end;

  { Corruption Threshold Alert }
  if (PrevCorruption < 50.0) and (AGov.Corruption >= 50.0) then
  begin
    EmitTelemetry(
      AGameState,
      Fac.ID,
      SEVERITY_WARNING,
      CATEGORY_GOVERNANCE,
      Format('GRAFT ALERT // %s', [UpperCase(Sys.Name)]),
      Format('ADMINISTRATIVE CORRUPTION UNDER GOV. %s REACHED %.0f%%. CREDIT EXTRACTION IMPAIRED.',
        [UpperCase(AGov.Name), AGov.Corruption]),
      Sys.ID,
      ReportLatency
    );
  end;

  if ASenateMods.CorruptionMult < 0.0 then
    Exit;
end;

procedure TGovernanceEngine.ProcessDirectiveRelayMaintenance(
  AGameState: TGameState);
var
  I: Integer;
  Sys: TStarSystem;
  DirDef: TDirectiveDef;
  Relay: TRelayNode;
begin
  if AGameState = nil then
    Exit;

  for I := 0 to AGameState.StarSystems.Count - 1 do
  begin
    Sys := AGameState.StarSystems[I];
    if Sys.IsNeutral or (Sys.ActiveDirectiveID = '') then
      Continue;

    DirDef := FindDirectiveByID(AGameState, Sys.ActiveDirectiveID);
    if (DirDef = nil) or (DirDef.RelayIntegrityBonus <= 0) then
      Continue;

    Relay := FindRelayAtSystem(AGameState, Sys.ID);
    if (Relay <> nil) and Relay.IsOwnedBy(Sys.OwnerFactionID) and
       (Relay.Integrity < 100.0) then
      Relay.Repair(Max(5.0, DirDef.RelayIntegrityBonus * 0.25));
  end;
end;

procedure TGovernanceEngine.EvaluateEmpireStability(AGameState: TGameState);
var
  I: Integer;
  Fac: TFaction;
  Summary: TFactionGovernanceSummary;
begin
  if (AGameState = nil) or (AGameState.GameStatus <> STATUS_GAME_ACTIVE) then
    Exit;

  for I := 0 to AGameState.Factions.Count - 1 do
  begin
    Fac := AGameState.Factions[I];
    if Fac.IsEliminated then
      Continue;

    Summary := CalculateFactionGovernance(AGameState, Fac);
    if Summary.IsCoupTriggered then
    begin
      EmitTelemetry(
        AGameState,
        Fac.ID,
        SEVERITY_CRITICAL,
        CATEGORY_GOVERNANCE,
        'INTERNAL COUP // CENTRAL AUTHORITY COLLAPSED',
        Format('%d OF %d SECTOR GOVERNORS IN OPEN REBELLION (%.0f%%). EXECUTIVE COMMAND OVERTHROWN.',
          [Summary.RebelliousGovernors, Summary.AssignedGovernors,
           Summary.RebellionRatio * 100.0]),
        '',
        0
      );

      if Fac.IsPlayer then
      begin
        AGameState.GameStatus := STATUS_GAME_DEFEAT;
        AGameState.VictoryType := DEFEAT_TYPE_COUP;
        AGameState.WinnerFactionID := '';
      end;
    end;
  end;
end;

procedure TGovernanceEngine.ProcessTurnGovernance(AGameState: TGameState);
var
  I: Integer;
  SenateMods: TSenateGovernanceModifiers;
begin
  if AGameState = nil then
    Exit;

  ProcessPendingDirectives(AGameState);

  SenateMods := GetSenateGovernanceModifiers(AGameState);
  for I := 0 to AGameState.Governors.Count - 1 do
    ProcessGovernorTurn(AGameState, AGameState.Governors[I], SenateMods);

  ProcessDirectiveRelayMaintenance(AGameState);
  EvaluateEmpireStability(AGameState);
end;

end.

