unit uSenateEngine;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, fpjson, jsonparser,
  uConstants, uTypes, uGameState,
  uStarSystem, uFaction, uSenateResolution;

type
  TSenateEffects = record
    CreditsMult: Double;
    AlloyMult: Double;
    ResearchMult: Double;
    ShipMaintenanceMult: Double;
    RelayMaintenanceMult: Double;
    WeaponDamageMult: Double;
    ShieldMult: Double;
    ArmorMult: Double;
    OrbitalDefenseMult: Double;
    CorruptionMult: Double;
    LatencyPenaltyMult: Double;
    LeveragePerTurn: Integer;
    LoyaltyDrift: Double;
    CorruptionDrift: Double;
  end;

  TSenateResolutionOutcome = record
    Resolved: Boolean;
    ResolutionID: string;
    ResolutionTitle: string;
    Passed: Boolean;
    VotesFor: Integer;
    VotesAgainst: Integer;
    OutcomeLabel: string;
  end;

  { TSenateEngine }

  TSenateEngine = class
  private
    FLastError: string;

    function ScoreResolutionForFaction(AFaction: TFaction;
      ARes: TSenateResolution): Double;
    procedure ApplyEffectJSONToRecord(const AEffectJSON: string;
      var AEffects: TSenateEffects);
  public
    constructor Create;

    class function DefaultEffects: TSenateEffects; static;

    procedure RecalculateSenateVotes(AGameState: TGameState);
    function GetTotalActiveVotes(AGameState: TGameState): Integer;
    function GetFactionVoteShare(AGameState: TGameState;
      const AFactionID: string): Double;
    function CheckDiplomaticSupremacy(AGameState: TGameState;
      out AWinnerFactionID: string): Boolean;

    function CastVote(AGameState: TGameState; const AFactionID,
      AResolutionID, AVoteChoice: string;
      ALeverageCommitted: Integer = 0): Boolean;
    procedure ComputeTally(AGameState: TGameState; ARes: TSenateResolution;
      out AVotesFor, AVotesAgainst, AAbstainCount: Integer);
    procedure EvaluateAIVotes(AGameState: TGameState; ARes: TSenateResolution);

    function ExpireResolutions(AGameState: TGameState): Integer;
    function OpenNextResolution(AGameState: TGameState): TSenateResolution;
    function ResolveActiveResolution(
      AGameState: TGameState): TSenateResolutionOutcome;
    function ProcessSenateTurn(
      AGameState: TGameState): TSenateResolutionOutcome;

    function GetActiveEffects(AGameState: TGameState): TSenateEffects;

    property LastError: string read FLastError;
  end;

implementation

{ TSenateEngine }

constructor TSenateEngine.Create;
begin
  inherited Create;
  FLastError := '';
end;

class function TSenateEngine.DefaultEffects: TSenateEffects;
begin
  Result.CreditsMult := 1.0;
  Result.AlloyMult := 1.0;
  Result.ResearchMult := 1.0;
  Result.ShipMaintenanceMult := 1.0;
  Result.RelayMaintenanceMult := 1.0;
  Result.WeaponDamageMult := 1.0;
  Result.ShieldMult := 1.0;
  Result.ArmorMult := 1.0;
  Result.OrbitalDefenseMult := 1.0;
  Result.CorruptionMult := 1.0;
  Result.LatencyPenaltyMult := 1.0;
  Result.LeveragePerTurn := 0;
  Result.LoyaltyDrift := 0.0;
  Result.CorruptionDrift := 0.0;
end;

procedure TSenateEngine.RecalculateSenateVotes(AGameState: TGameState);
var
  I, J, Votes: Integer;
  Fac: TFaction;
  Sys: TStarSystem;
begin
  if AGameState = nil then
    Exit;

  for I := 0 to AGameState.Factions.Count - 1 do
  begin
    Fac := AGameState.Factions[I];
    if Fac.IsEliminated then
    begin
      Fac.SenateVotes := 0;
      Continue;
    end;

    Votes := 1;
    for J := 0 to AGameState.StarSystems.Count - 1 do
    begin
      Sys := AGameState.StarSystems[J];
      if Sys.IsOwnedBy(Fac.ID) then
      begin
        if Sys.IsCoreWorld then
          Inc(Votes, 3)
        else
          Inc(Votes, 1);

        if Sys.PopulationBillions >= 8.0 then
          Inc(Votes, 1);
      end;
    end;

    Fac.SenateVotes := Max(1, Votes);
  end;
end;

function TSenateEngine.GetTotalActiveVotes(AGameState: TGameState): Integer;
var
  I: Integer;
  Fac: TFaction;
begin
  Result := 0;
  if AGameState = nil then
    Exit;

  for I := 0 to AGameState.Factions.Count - 1 do
  begin
    Fac := AGameState.Factions[I];
    if not Fac.IsEliminated then
      Inc(Result, Max(1, Fac.SenateVotes));
  end;
end;

function TSenateEngine.GetFactionVoteShare(AGameState: TGameState;
  const AFactionID: string): Double;
var
  TotalVotes: Integer;
  Fac: TFaction;
begin
  Result := 0.0;
  if (AGameState = nil) or (AFactionID = '') then
    Exit;

  Fac := AGameState.FindFaction(AFactionID);
  if (Fac = nil) or Fac.IsEliminated then
    Exit;

  TotalVotes := GetTotalActiveVotes(AGameState);
  if TotalVotes > 0 then
    Result := Max(1, Fac.SenateVotes) / TotalVotes;
end;

function TSenateEngine.CheckDiplomaticSupremacy(AGameState: TGameState;
  out AWinnerFactionID: string): Boolean;
var
  I, TotalVotes: Integer;
  Fac: TFaction;
begin
  Result := False;
  AWinnerFactionID := '';
  if AGameState = nil then
    Exit;

  TotalVotes := GetTotalActiveVotes(AGameState);
  if TotalVotes <= 0 then
    Exit;

  for I := 0 to AGameState.Factions.Count - 1 do
  begin
    Fac := AGameState.Factions[I];
    if (not Fac.IsEliminated) and
       ((Max(1, Fac.SenateVotes) / TotalVotes) >= VICTORY_SENATE_VOTE_RATIO) then
    begin
      AWinnerFactionID := Fac.ID;
      Exit(True);
    end;
  end;
end;

function TSenateEngine.CastVote(AGameState: TGameState; const AFactionID,
  AResolutionID, AVoteChoice: string; ALeverageCommitted: Integer): Boolean;
var
  Fac: TFaction;
  Res: TSenateResolution;
  Existing: TSenateVote;
  ChoiceKey: string;
  PrevLev, FinalLev, AvailLev: Integer;
begin
  Result := False;
  FLastError := '';

  if AGameState = nil then
  begin
    FLastError := 'Invalid game state.';
    Exit;
  end;

  Fac := AGameState.FindFaction(AFactionID);
  if (Fac = nil) or Fac.IsEliminated then
  begin
    FLastError := 'Faction is not eligible to vote.';
    Exit;
  end;

  Res := AGameState.FindResolution(AResolutionID);
  if (Res = nil) or (not Res.IsActive) then
  begin
    FLastError := 'Resolution is not currently active on the Senate floor.';
    Exit;
  end;

  ChoiceKey := UpperCase(Trim(AVoteChoice));
  if (ChoiceKey <> VOTE_CHOICE_FOR) and
     (ChoiceKey <> VOTE_CHOICE_AGAINST) and
     (ChoiceKey <> VOTE_CHOICE_ABSTAIN) then
    ChoiceKey := VOTE_CHOICE_ABSTAIN;

  PrevLev := 0;
  Existing := Res.FindVote(AFactionID);
  if Existing <> nil then
    PrevLev := Existing.LeverageCommitted;

  AvailLev := Fac.Leverage + PrevLev;

  if ChoiceKey = VOTE_CHOICE_ABSTAIN then
    FinalLev := 0
  else
  begin
    FinalLev := Max(0, ALeverageCommitted);
    if LEVERAGE_PER_SENATE_VOTE > 0 then
      FinalLev := (FinalLev div LEVERAGE_PER_SENATE_VOTE) * LEVERAGE_PER_SENATE_VOTE;

    if FinalLev > AvailLev then
    begin
      FLastError := Format('Insufficient leverage (need %d, available %d).',
        [FinalLev, AvailLev]);
      Exit;
    end;
  end;

  Fac.Leverage := AvailLev - FinalLev;
  Res.SetVote(AFactionID, ChoiceKey, FinalLev);
  Result := True;
end;

procedure TSenateEngine.ComputeTally(AGameState: TGameState;
  ARes: TSenateResolution; out AVotesFor, AVotesAgainst,
  AAbstainCount: Integer);
var
  I, Weight: Integer;
  Vote: TSenateVote;
  Fac: TFaction;
begin
  AVotesFor := 0;
  AVotesAgainst := 0;
  AAbstainCount := 0;

  if (AGameState = nil) or (ARes = nil) then
    Exit;

  for I := 0 to ARes.Votes.Count - 1 do
  begin
    Vote := ARes.Votes[I];
    Fac := AGameState.FindFaction(Vote.FactionID);
    if (Fac = nil) or Fac.IsEliminated then
      Continue;

    Weight := Max(1, Fac.SenateVotes) + Vote.GetBonusVotes;
    if Vote.IsFor then
      Inc(AVotesFor, Weight)
    else if Vote.IsAgainst then
      Inc(AVotesAgainst, Weight)
    else
      Inc(AAbstainCount);
  end;
end;

function TSenateEngine.ScoreResolutionForFaction(AFaction: TFaction;
  ARes: TSenateResolution): Double;
var
  Eff: TSenateEffects;
  Ideo: string;
begin
  Result := 0.0;
  if (AFaction = nil) or (ARes = nil) then
    Exit;

  Eff := DefaultEffects;
  ApplyEffectJSONToRecord(ARes.EffectJSON, Eff);

  Ideo := LowerCase(AFaction.Ideology);

  { Base pragmatic utility }
  Result := Result + ((Eff.CreditsMult - 1.0) * 18.0);
  Result := Result + ((Eff.AlloyMult - 1.0) * 16.0);
  Result := Result + ((Eff.ResearchMult - 1.0) * 15.0);
  Result := Result + ((1.0 - Eff.ShipMaintenanceMult) * 14.0);
  Result := Result + ((1.0 - Eff.RelayMaintenanceMult) * 10.0);
  Result := Result + ((Eff.WeaponDamageMult - 1.0) * 16.0);
  Result := Result + ((Eff.ShieldMult - 1.0) * 12.0);
  Result := Result + ((Eff.ArmorMult - 1.0) * 12.0);
  Result := Result + ((Eff.OrbitalDefenseMult - 1.0) * 10.0);
  Result := Result + ((1.0 - Eff.CorruptionMult) * 8.0);
  Result := Result + (Eff.LeveragePerTurn * 1.5);
  Result := Result + (Eff.LoyaltyDrift * 2.0);
  Result := Result - (Eff.CorruptionDrift * 2.0);

  { Ideology weights }
  if Pos('militarist', Ideo) > 0 then
  begin
    Result := Result + ((Eff.WeaponDamageMult - 1.0) * 20.0);
    Result := Result + ((Eff.AlloyMult - 1.0) * 14.0);
    Result := Result - ((Eff.ShipMaintenanceMult - 1.0) * 18.0);
  end
  else if Pos('technocrat', Ideo) > 0 then
  begin
    Result := Result + ((Eff.ResearchMult - 1.0) * 24.0);
    Result := Result + ((1.0 - Eff.LatencyPenaltyMult) * 14.0);
  end
  else if Pos('mercantil', Ideo) > 0 then
  begin
    Result := Result + ((Eff.CreditsMult - 1.0) * 26.0);
    Result := Result + ((1.0 - Eff.ShipMaintenanceMult) * 12.0);
  end
  else if Pos('autonom', Ideo) > 0 then
  begin
    Result := Result + ((Eff.OrbitalDefenseMult - 1.0) * 16.0);
    Result := Result + ((1.0 - Eff.CorruptionMult) * 10.0);
    Result := Result + (Eff.LoyaltyDrift * 3.0);
  end;
end;

procedure TSenateEngine.EvaluateAIVotes(AGameState: TGameState;
  ARes: TSenateResolution);
var
  I, CommitLev: Integer;
  Fac: TFaction;
  Score: Double;
  Choice: string;
begin
  if (AGameState = nil) or (ARes = nil) or (not ARes.IsActive) then
    Exit;

  for I := 0 to AGameState.Factions.Count - 1 do
  begin
    Fac := AGameState.Factions[I];
    if Fac.IsPlayer or Fac.IsEliminated then
      Continue;

    Score := ScoreResolutionForFaction(Fac, ARes);
    CommitLev := 0;

    if Score >= 1.5 then
      Choice := VOTE_CHOICE_FOR
    else if Score <= -1.5 then
      Choice := VOTE_CHOICE_AGAINST
    else
      Choice := VOTE_CHOICE_ABSTAIN;

    if (Choice <> VOTE_CHOICE_ABSTAIN) and
       (Abs(Score) >= 6.0) and
       (Fac.Leverage >= LEVERAGE_PER_SENATE_VOTE) then
    begin
      if Abs(Score) >= 12.0 then
        CommitLev := Min(Fac.Leverage, LEVERAGE_PER_SENATE_VOTE * 2)
      else
        CommitLev := LEVERAGE_PER_SENATE_VOTE;
    end;

    CastVote(AGameState, Fac.ID, ARes.ID, Choice, CommitLev);
  end;
end;

function TSenateEngine.ExpireResolutions(AGameState: TGameState): Integer;
var
  I: Integer;
  Res: TSenateResolution;
begin
  Result := 0;
  if AGameState = nil then
    Exit;

  for I := 0 to AGameState.Resolutions.Count - 1 do
  begin
    Res := AGameState.Resolutions[I];
    if Res.IsPassed and (Res.ExpiresTurn > 0) and
       (AGameState.CurrentTurn >= Res.ExpiresTurn) then
    begin
      Res.Status := RES_STATUS_EXPIRED;
      Inc(Result);
    end;
  end;
end;

function TSenateEngine.OpenNextResolution(
  AGameState: TGameState): TSenateResolution;
var
  I: Integer;
  Res, Candidate: TSenateResolution;
begin
  Result := nil;
  if (AGameState = nil) or (AGameState.Resolutions.Count = 0) then
    Exit;

  { Return existing active resolution if present }
  if AGameState.ActiveResolutionID <> '' then
  begin
    Res := AGameState.FindResolution(AGameState.ActiveResolutionID);
    if (Res <> nil) and Res.IsActive then
      Exit(Res);
  end;

  Candidate := nil;
  for I := 0 to AGameState.Resolutions.Count - 1 do
  begin
    Res := AGameState.Resolutions[I];
    if Res.IsUpcoming then
    begin
      Candidate := Res;
      Break;
    end;
  end;

  { Recycle oldest expired or rejected resolution if docket is exhausted }
  if Candidate = nil then
  begin
    for I := 0 to AGameState.Resolutions.Count - 1 do
    begin
      Res := AGameState.Resolutions[I];
      if (Res.Status = RES_STATUS_EXPIRED) or (Res.Status = RES_STATUS_REJECTED) then
      begin
        if (Candidate = nil) or (Res.ProposedTurn < Candidate.ProposedTurn) then
          Candidate := Res;
      end;
    end;
  end;

  if Candidate <> nil then
  begin
    Candidate.Status := RES_STATUS_ACTIVE;
    Candidate.ProposedTurn := AGameState.CurrentTurn;
    Candidate.VotesFor := 0;
    Candidate.VotesAgainst := 0;
    Candidate.ClearVotes;

    AGameState.ActiveResolutionID := Candidate.ID;
    EvaluateAIVotes(AGameState, Candidate);
    Result := Candidate;
  end;
end;

function TSenateEngine.ResolveActiveResolution(
  AGameState: TGameState): TSenateResolutionOutcome;
var
  Res: TSenateResolution;
  VotesFor, VotesAgainst, AbstainCnt: Integer;
begin
  FillChar(Result, SizeOf(Result), 0);
  if (AGameState = nil) or (AGameState.ActiveResolutionID = '') then
    Exit;

  Res := AGameState.FindResolution(AGameState.ActiveResolutionID);
  if (Res = nil) or (not Res.IsActive) then
  begin
    AGameState.ActiveResolutionID := '';
    Exit;
  end;

  EvaluateAIVotes(AGameState, Res);
  ComputeTally(AGameState, Res, VotesFor, VotesAgainst, AbstainCnt);

  Res.VotesFor := VotesFor;
  Res.VotesAgainst := VotesAgainst;

  Result.Resolved := True;
  Result.ResolutionID := Res.ID;
  Result.ResolutionTitle := Res.Title;
  Result.VotesFor := VotesFor;
  Result.VotesAgainst := VotesAgainst;

  if VotesFor > VotesAgainst then
  begin
    Res.Status := RES_STATUS_PASSED;
    Res.EnactedTurn := AGameState.CurrentTurn;
    Res.ExpiresTurn := AGameState.CurrentTurn + SENATE_RESOLUTION_DURATION;
    Result.Passed := True;
    Result.OutcomeLabel := 'PASSED';
  end
  else
  begin
    Res.Status := RES_STATUS_REJECTED;
    Res.EnactedTurn := 0;
    Res.ExpiresTurn := 0;
    Result.Passed := False;
    Result.OutcomeLabel := 'REJECTED';
  end;

  AGameState.ActiveResolutionID := '';
  AGameState.NextSenateTurn := AGameState.CurrentTurn + SENATE_SESSION_INTERVAL;
end;

function TSenateEngine.ProcessSenateTurn(
  AGameState: TGameState): TSenateResolutionOutcome;
begin
  FillChar(Result, SizeOf(Result), 0);
  if AGameState = nil then
    Exit;

  RecalculateSenateVotes(AGameState);
  ExpireResolutions(AGameState);

  if (AGameState.ActiveResolutionID <> '') and
     (AGameState.CurrentTurn >= AGameState.NextSenateTurn) then
    Result := ResolveActiveResolution(AGameState);

  if AGameState.ActiveResolutionID = '' then
    OpenNextResolution(AGameState);
end;

procedure TSenateEngine.ApplyEffectJSONToRecord(const AEffectJSON: string;
  var AEffects: TSenateEffects);
var
  Data: TJSONData;
  Obj: TJSONObject;
  I: Integer;
  Key: string;
  Val: Double;
begin
  if Trim(AEffectJSON) = '' then
    Exit;

  Data := nil;
  try
    try
      Data := GetJSON(AEffectJSON);
      if (Data <> nil) and (Data.JSONType = jtObject) then
      begin
        Obj := TJSONObject(Data);
        for I := 0 to Obj.Count - 1 do
        begin
          if Obj.Items[I].JSONType <> jtNumber then
            Continue;

          Key := LowerCase(Obj.Names[I]);
          Val := Obj.Items[I].AsFloat;

          if Key = 'credits_mult' then
            AEffects.CreditsMult := AEffects.CreditsMult * Val
          else if Key = 'alloy_mult' then
            AEffects.AlloyMult := AEffects.AlloyMult * Val
          else if Key = 'research_mult' then
            AEffects.ResearchMult := AEffects.ResearchMult * Val
          else if Key = 'ship_maintenance_mult' then
            AEffects.ShipMaintenanceMult := AEffects.ShipMaintenanceMult * Val
          else if Key = 'relay_maintenance_mult' then
            AEffects.RelayMaintenanceMult := AEffects.RelayMaintenanceMult * Val
          else if Key = 'weapon_damage_mult' then
            AEffects.WeaponDamageMult := AEffects.WeaponDamageMult * Val
          else if Key = 'shield_mult' then
            AEffects.ShieldMult := AEffects.ShieldMult * Val
          else if Key = 'armor_mult' then
            AEffects.ArmorMult := AEffects.ArmorMult * Val
          else if Key = 'orbital_defense_mult' then
            AEffects.OrbitalDefenseMult := AEffects.OrbitalDefenseMult * Val
          else if Key = 'corruption_mult' then
            AEffects.CorruptionMult := AEffects.CorruptionMult * Val
          else if Key = 'latency_penalty_mult' then
            AEffects.LatencyPenaltyMult := AEffects.LatencyPenaltyMult * Val
          else if Key = 'leverage_per_turn' then
            Inc(AEffects.LeveragePerTurn, Round(Val))
          else if (Key = 'loyalty_drift') or (Key = 'governor_loyalty_delta') then
            AEffects.LoyaltyDrift := AEffects.LoyaltyDrift + Val
          else if Key = 'corruption_drift' then
            AEffects.CorruptionDrift := AEffects.CorruptionDrift + Val;
        end;
      end;
    except
    end;
  finally
    FreeAndNil(Data);
  end;
end;

function TSenateEngine.GetActiveEffects(AGameState: TGameState): TSenateEffects;
var
  I: Integer;
  Res: TSenateResolution;
begin
  Result := DefaultEffects;
  if AGameState = nil then
    Exit;

  for I := 0 to AGameState.Resolutions.Count - 1 do
  begin
    Res := AGameState.Resolutions[I];
    if Res.IsPassed and
       ((Res.ExpiresTurn <= 0) or (Res.ExpiresTurn > AGameState.CurrentTurn)) then
      ApplyEffectJSONToRecord(Res.EffectJSON, Result);
  end;
end;

end.

