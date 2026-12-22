unit uCombatEngine;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, fpjson, jsonparser,
  uConstants, uTypes, uGameState,
  uStarSystem, uRelayNode, uGovernor, uShipBlueprint,
  uFleet, uFaction, uTelemetryReport, uSenateResolution;

type
  TSenateCombatModifiers = record
    WeaponDamageMult: Double;
    ShieldMult: Double;
    ArmorMult: Double;
    OrbitalDefenseMult: Double;
  end;

  TDoctrineModifiers = record
    OffenseMult: Double;
    MissileOpeningBonus: Double;
    ShieldMitigationMult: Double;
    PDMult: Double;
    EvasionBonus: Double;
    RelayRaidMult: Double;
  end;

  TCombatShipStack = record
    GroupRef: TFleetShipGroup;
    Blueprint: TShipBlueprint;
    InitialCount: Integer;
    RemainingCount: Integer;
    UnitHullMax: Double;
    UnitArmorMax: Double;
    UnitShieldMax: Double;
    CurrentHullTotal: Double;
    CurrentArmorTotal: Double;
    CurrentShieldTotal: Double;
    ShieldRegenPerShip: Double;
    PDRatingPerShip: Double;
    Evasion: Double;
    IsOverheated: Boolean;
    IsPowerDeficit: Boolean;
  end;

  TCombatSideState = record
    FactionID: string;
    Fleet: TFleet;
    Doctrine: TDoctrineModifiers;
    Stacks: array of TCombatShipStack;
    OrbitalDefenseHP: Double;
    OrbitalDefenseMax: Double;
    InitialShips: Integer;
    SurvivingShips: Integer;
    TotalDamageDealt: Double;
    TotalShieldMitigated: Double;
    TotalPDIntercepted: Double;
  end;

  TCombatEngagementResult = record
    SystemID: string;
    SystemName: string;
    AttackerFactionID: string;
    DefenderFactionID: string;
    AttackerFleetID: string;
    DefenderFleetID: string;
    WinnerFactionID: string;
    RoundsFought: Integer;
    AttackerInitialShips: Integer;
    AttackerLosses: Integer;
    DefenderInitialShips: Integer;
    DefenderLosses: Integer;
    OrbitalDefenseDamage: Double;
    SystemCaptured: Boolean;
    RelayDamaged: Boolean;
    RelayDamageDealt: Double;
    IsDraw: Boolean;
    SummaryText: string;
  end;

  TEngagementOdds = record
    AttackerPower: Double;
    DefenderPower: Double;
    OrbitalPower: Double;
    WinProbability: Double;
    Verdict: string;
  end;

  { TCombatEngine }

  TCombatEngine = class
  private
    FLastError: string;
    FTelemetrySeq: Integer;

    function FindSystemByID(AGameState: TGameState;
      const ASystemID: string): TStarSystem;
    function FindRelayAtSystem(AGameState: TGameState;
      const ASystemID: string): TRelayNode;
    function FindDirectiveByID(AGameState: TGameState;
      const ADirectiveID: string): TDirectiveDef;
    function GenerateTelemetryID(ATurn: Integer; const APrefix: string): string;

    procedure EmitTelemetry(AGameState: TGameState;
      const AFactionID, ASeverity, ACategory, ATitle, ABody, ASystemID: string;
      ALatencyTurns: Integer);

    function GetDoctrineModifiers(const ADoctrine: string): TDoctrineModifiers;
    procedure InitSideFromFleet(var ASide: TCombatSideState;
      AGameState: TGameState; AFleet: TFleet;
      const ASenateMods: TSenateCombatModifiers;
      AOrbitalDefenseHP: Double = 0.0);
    procedure SyncSideBackToFleet(var ASide: TCombatSideState);

    function CountSideShips(const ASide: TCombatSideState): Integer;
    function IsSideDefeated(const ASide: TCombatSideState): Boolean;
    function GetSideTotalPD(const ASide: TCombatSideState): Double;
    function PickTargetStackIndex(const ADefender: TCombatSideState;
      ARound: Integer): Integer;

    procedure ApplyDamageToStack(var ATarget: TCombatShipStack;
      const ADefDoctrine: TDoctrineModifiers;
      ARawDamage, AShieldMult, AArmorMult, AHullMult: Double;
      out AShieldAbsorbed: Double);

    procedure FireSideVolley(var AAttacker, ADefender: TCombatSideState;
      AGameState: TGameState; ARound: Integer;
      const ASenateMods: TSenateCombatModifiers);

    procedure RegenerateSideShields(var ASide: TCombatSideState);
    procedure HandleSystemCapture(AGameState: TGameState; ASystem: TStarSystem;
      const ANewOwnerFactionID: string; AAttackerFleet: TFleet);
    procedure EvaluateCoreWorldEliminations(AGameState: TGameState);
    procedure PruneDestroyedFleets(AGameState: TGameState);
    function GetFactionReportLatency(AGameState: TGameState;
      const AFactionID: string; ASystem: TStarSystem): Integer;
  public
    constructor Create;

    function GetSenateCombatModifiers(
      AGameState: TGameState): TSenateCombatModifiers;

    function EstimateEngagementOdds(AGameState: TGameState;
      AAttackerFleet, ADefenderFleet: TFleet;
      ASystem: TStarSystem = nil): TEngagementOdds;

    function ResolveFleetBattle(AGameState: TGameState;
      AAttackerFleet, ADefenderFleet: TFleet;
      ASystem: TStarSystem = nil;
      AAssaultOrbitalDefense: Boolean = False): TCombatEngagementResult;

    function ResolveOrbitalAssault(AGameState: TGameState;
      AAttackerFleet: TFleet; ASystem: TStarSystem): TCombatEngagementResult;

    function RaidRelayNode(AGameState: TGameState;
      ARaiderFleet: TFleet; ASystem: TStarSystem): Boolean;

    procedure ResolveSystemConflicts(AGameState: TGameState;
      ASystem: TStarSystem);

    procedure ProcessTurnCombat(AGameState: TGameState);

    property LastError: string read FLastError;
  end;

implementation

{ TCombatEngine }

constructor TCombatEngine.Create;
begin
  inherited Create;
  FLastError := '';
  FTelemetrySeq := 0;
end;

function TCombatEngine.FindSystemByID(AGameState: TGameState;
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

function TCombatEngine.FindRelayAtSystem(AGameState: TGameState;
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

function TCombatEngine.FindDirectiveByID(AGameState: TGameState;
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

function TCombatEngine.GenerateTelemetryID(ATurn: Integer;
  const APrefix: string): string;
begin
  Inc(FTelemetrySeq);
  Result := Format('tel_%s_t%d_%d', [APrefix, ATurn, FTelemetrySeq]);
end;

procedure TCombatEngine.EmitTelemetry(AGameState: TGameState;
  const AFactionID, ASeverity, ACategory, ATitle, ABody, ASystemID: string;
  ALatencyTurns: Integer);
var
  Report: TTelemetryReport;
begin
  if (AGameState = nil) or (AFactionID = '') then
    Exit;

  Report := TTelemetryReport.Create(
    GenerateTelemetryID(AGameState.CurrentTurn, 'cbt'),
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

function TCombatEngine.GetFactionReportLatency(AGameState: TGameState;
  const AFactionID: string; ASystem: TStarSystem): Integer;
var
  Fac: TFaction;
begin
  Result := 0;
  if (AGameState = nil) or (ASystem = nil) or (AFactionID = '') then
    Exit;

  Fac := FindFactionByID(AGameState.Factions, AFactionID);
  if (Fac <> nil) and Fac.IsPlayer then
  begin
    if ASystem.ComputedLatency >= LATENCY_UNREACHABLE then
      Result := LATENCY_MAX_TURNS
    else
      Result := Max(0, ASystem.ComputedLatency);
  end;
end;

function TCombatEngine.GetSenateCombatModifiers(
  AGameState: TGameState): TSenateCombatModifiers;
var
  I: Integer;
  Res: TSenateResolution;
  Data: TJSONData;
  Obj: TJSONObject;
  Val: TJSONData;
begin
  Result.WeaponDamageMult := 1.0;
  Result.ShieldMult := 1.0;
  Result.ArmorMult := 1.0;
  Result.OrbitalDefenseMult := 1.0;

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

          Val := Obj.Find('weapon_damage_mult');
          if (Val <> nil) and (Val.JSONType = jtNumber) then
            Result.WeaponDamageMult := Result.WeaponDamageMult * Val.AsFloat;

          Val := Obj.Find('shield_mult');
          if (Val <> nil) and (Val.JSONType = jtNumber) then
            Result.ShieldMult := Result.ShieldMult * Val.AsFloat;

          Val := Obj.Find('armor_mult');
          if (Val <> nil) and (Val.JSONType = jtNumber) then
            Result.ArmorMult := Result.ArmorMult * Val.AsFloat;

          Val := Obj.Find('orbital_defense_mult');
          if (Val <> nil) and (Val.JSONType = jtNumber) then
            Result.OrbitalDefenseMult := Result.OrbitalDefenseMult * Val.AsFloat;
        end;
      except
      end;
    finally
      FreeAndNil(Data);
    end;
  end;

  Result.WeaponDamageMult := EnsureRange(Result.WeaponDamageMult, 0.5, 2.0);
  Result.ShieldMult := EnsureRange(Result.ShieldMult, 0.5, 2.0);
  Result.ArmorMult := EnsureRange(Result.ArmorMult, 0.5, 2.0);
  Result.OrbitalDefenseMult := EnsureRange(Result.OrbitalDefenseMult, 0.5, 2.5);
end;

function TCombatEngine.GetDoctrineModifiers(
  const ADoctrine: string): TDoctrineModifiers;
begin
  Result.OffenseMult := 1.0;
  Result.MissileOpeningBonus := 1.0;
  Result.ShieldMitigationMult := 1.0;
  Result.PDMult := 1.0;
  Result.EvasionBonus := 0.0;
  Result.RelayRaidMult := 1.0;

  if SameText(ADoctrine, 'DefensiveScreen') then
  begin
    Result.OffenseMult := 0.95;
    Result.ShieldMitigationMult := 1.12;
    Result.PDMult := 1.25;
    Result.EvasionBonus := 3.0;
  end
  else if SameText(ADoctrine, 'RelayRaider') then
  begin
    Result.OffenseMult := 1.05;
    Result.EvasionBonus := 7.0;
    Result.RelayRaidMult := 1.50;
  end
  else if SameText(ADoctrine, 'LongRangeBarrage') then
  begin
    Result.OffenseMult := 1.02;
    Result.MissileOpeningBonus := 1.30;
    Result.PDMult := 1.10;
  end
  else if SameText(ADoctrine, 'AssaultLine') then
  begin
    Result.OffenseMult := 1.12;
    Result.ShieldMitigationMult := 0.95;
  end;
end;

procedure TCombatEngine.InitSideFromFleet(var ASide: TCombatSideState;
  AGameState: TGameState; AFleet: TFleet;
  const ASenateMods: TSenateCombatModifiers; AOrbitalDefenseHP: Double);
var
  I, Idx: Integer;
  Grp: TFleetShipGroup;
  BP: TShipBlueprint;
  MaxHullArmor, TotalHP, ArmorShare: Double;
begin
  ASide.FactionID := '';
  ASide.Fleet := AFleet;
  ASide.Doctrine := GetDoctrineModifiers('');
  SetLength(ASide.Stacks, 0);
  ASide.OrbitalDefenseHP := Max(0.0, AOrbitalDefenseHP);
  ASide.OrbitalDefenseMax := ASide.OrbitalDefenseHP;
  ASide.InitialShips := 0;
  ASide.SurvivingShips := 0;
  ASide.TotalDamageDealt := 0.0;
  ASide.TotalShieldMitigated := 0.0;
  ASide.TotalPDIntercepted := 0.0;

  if AFleet = nil then
    Exit;

  ASide.FactionID := AFleet.OwnerFactionID;
  ASide.Doctrine := GetDoctrineModifiers(AFleet.Doctrine);

  for I := 0 to AFleet.Ships.Count - 1 do
  begin
    Grp := AFleet.Ships[I];
    if Grp.IsDestroyed then
      Continue;

    BP := FindBlueprintByID(AGameState.Blueprints, Grp.BlueprintID);
    if BP = nil then
      Continue;

    Idx := Length(ASide.Stacks);
    SetLength(ASide.Stacks, Idx + 1);

    ASide.Stacks[Idx].GroupRef := Grp;
    ASide.Stacks[Idx].Blueprint := BP;
    ASide.Stacks[Idx].InitialCount := Grp.ShipCount;
    ASide.Stacks[Idx].RemainingCount := Grp.ShipCount;

    ASide.Stacks[Idx].UnitHullMax := Max(10.0, BP.HullHP);
    ASide.Stacks[Idx].UnitArmorMax := Max(0.0, BP.ArmorHP * ASenateMods.ArmorMult);
    ASide.Stacks[Idx].UnitShieldMax := Max(0.0, BP.ShieldHP * ASenateMods.ShieldMult);

    MaxHullArmor := (ASide.Stacks[Idx].UnitHullMax + ASide.Stacks[Idx].UnitArmorMax) *
      Grp.ShipCount;
    TotalHP := EnsureRange(Grp.CurrentHP, 1.0, Max(1.0, MaxHullArmor));

    if (ASide.Stacks[Idx].UnitHullMax + ASide.Stacks[Idx].UnitArmorMax) > 0.0 then
      ArmorShare := ASide.Stacks[Idx].UnitArmorMax /
        (ASide.Stacks[Idx].UnitHullMax + ASide.Stacks[Idx].UnitArmorMax)
    else
      ArmorShare := 0.0;

    ASide.Stacks[Idx].CurrentArmorTotal := TotalHP * ArmorShare;
    ASide.Stacks[Idx].CurrentHullTotal := TotalHP * (1.0 - ArmorShare);
    ASide.Stacks[Idx].CurrentShieldTotal := EnsureRange(
      Grp.CurrentShield * ASenateMods.ShieldMult,
      0.0,
      ASide.Stacks[Idx].UnitShieldMax * Grp.ShipCount
    );

    ASide.Stacks[Idx].ShieldRegenPerShip := BP.ShieldRegen;
    ASide.Stacks[Idx].PDRatingPerShip := BP.PDRating;
    ASide.Stacks[Idx].Evasion := BP.Evasion;
    ASide.Stacks[Idx].IsOverheated := BP.IsOverheated;
    ASide.Stacks[Idx].IsPowerDeficit := BP.IsPowerDeficit;

    Inc(ASide.InitialShips, Grp.ShipCount);
  end;

  ASide.SurvivingShips := ASide.InitialShips;
end;

procedure TCombatEngine.SyncSideBackToFleet(var ASide: TCombatSideState);
var
  I: Integer;
  Grp: TFleetShipGroup;
  TotalHP: Double;
begin
  ASide.SurvivingShips := CountSideShips(ASide);

  if ASide.Fleet = nil then
    Exit;

  for I := 0 to High(ASide.Stacks) do
  begin
    Grp := ASide.Stacks[I].GroupRef;
    if Grp = nil then
      Continue;

    if ASide.Stacks[I].RemainingCount <= 0 then
    begin
      Grp.ShipCount := 0;
      Grp.CurrentHP := 0.0;
      Grp.CurrentShield := 0.0;
    end
    else
    begin
      TotalHP := Max(1.0,
        ASide.Stacks[I].CurrentHullTotal + ASide.Stacks[I].CurrentArmorTotal);
      Grp.ShipCount := ASide.Stacks[I].RemainingCount;
      Grp.CurrentHP := TotalHP;
      Grp.CurrentShield := Max(0.0, ASide.Stacks[I].CurrentShieldTotal);
    end;
  end;

  ASide.Fleet.PruneDestroyedGroups;
end;

function TCombatEngine.CountSideShips(const ASide: TCombatSideState): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to High(ASide.Stacks) do
    if ASide.Stacks[I].RemainingCount > 0 then
      Inc(Result, ASide.Stacks[I].RemainingCount);
end;

function TCombatEngine.IsSideDefeated(const ASide: TCombatSideState): Boolean;
begin
  Result := (CountSideShips(ASide) <= 0) and (ASide.OrbitalDefenseHP <= 0.0);
end;

function TCombatEngine.GetSideTotalPD(const ASide: TCombatSideState): Double;
var
  I: Integer;
begin
  Result := 0.0;
  for I := 0 to High(ASide.Stacks) do
    if ASide.Stacks[I].RemainingCount > 0 then
      Result := Result +
        (ASide.Stacks[I].PDRatingPerShip * ASide.Stacks[I].RemainingCount);

  Result := Result * ASide.Doctrine.PDMult;
  if ASide.OrbitalDefenseHP > 0.0 then
    Result := Result + (ASide.OrbitalDefenseHP * 0.12);
end;

function TCombatEngine.PickTargetStackIndex(const ADefender: TCombatSideState;
  ARound: Integer): Integer;
var
  I, AliveCount, PickOrdinal, Seen: Integer;
begin
  Result := -1;
  AliveCount := 0;
  for I := 0 to High(ADefender.Stacks) do
    if ADefender.Stacks[I].RemainingCount > 0 then
      Inc(AliveCount);

  if AliveCount <= 0 then
    Exit;

  PickOrdinal := (ARound - 1) mod AliveCount;
  Seen := 0;
  for I := 0 to High(ADefender.Stacks) do
  begin
    if ADefender.Stacks[I].RemainingCount > 0 then
    begin
      if Seen = PickOrdinal then
        Exit(I);
      Inc(Seen);
    end;
  end;
end;

procedure TCombatEngine.ApplyDamageToStack(var ATarget: TCombatShipStack;
  const ADefDoctrine: TDoctrineModifiers;
  ARawDamage, AShieldMult, AArmorMult, AHullMult: Double;
  out AShieldAbsorbed: Double);
var
  RemainingRaw, EffectiveDmg, ShieldDamage, ArmorDamage, HullDamage: Double;
  UnitTotalHP: Double;
  NewCount: Integer;
begin
  AShieldAbsorbed := 0.0;
  if (ARawDamage <= 0.0) or (ATarget.RemainingCount <= 0) then
    Exit;

  RemainingRaw := ARawDamage;

  { 1. Shield Layer }
  if (ATarget.CurrentShieldTotal > 0.0) and (RemainingRaw > 0.0) then
  begin
    EffectiveDmg := (RemainingRaw * Max(0.1, AShieldMult)) /
      Max(0.5, ADefDoctrine.ShieldMitigationMult);
    if EffectiveDmg >= ATarget.CurrentShieldTotal then
    begin
      ShieldDamage := ATarget.CurrentShieldTotal;
      AShieldAbsorbed := ShieldDamage;
      RemainingRaw := RemainingRaw * (1.0 - (ShieldDamage / EffectiveDmg));
      ATarget.CurrentShieldTotal := 0.0;
    end
    else
    begin
      AShieldAbsorbed := EffectiveDmg;
      ATarget.CurrentShieldTotal := ATarget.CurrentShieldTotal - EffectiveDmg;
      RemainingRaw := 0.0;
    end;
  end;

  { 2. Armor Layer }
  if (ATarget.CurrentArmorTotal > 0.0) and (RemainingRaw > 0.0) then
  begin
    EffectiveDmg := RemainingRaw * Max(0.1, AArmorMult);
    if EffectiveDmg >= ATarget.CurrentArmorTotal then
    begin
      ArmorDamage := ATarget.CurrentArmorTotal;
      RemainingRaw := RemainingRaw * (1.0 - (ArmorDamage / EffectiveDmg));
      ATarget.CurrentArmorTotal := 0.0;
    end
    else
    begin
      ATarget.CurrentArmorTotal := ATarget.CurrentArmorTotal - EffectiveDmg;
      RemainingRaw := 0.0;
    end;
  end;

  { 3. Hull Layer }
  if (ATarget.CurrentHullTotal > 0.0) and (RemainingRaw > 0.0) then
  begin
    HullDamage := RemainingRaw * Max(0.1, AHullMult);
    ATarget.CurrentHullTotal := Max(0.0, ATarget.CurrentHullTotal - HullDamage);
  end;

  { Update Surviving Ship Count }
  if ATarget.CurrentHullTotal <= 0.0 then
  begin
    ATarget.RemainingCount := 0;
    ATarget.CurrentArmorTotal := 0.0;
    ATarget.CurrentShieldTotal := 0.0;
  end
  else
  begin
    UnitTotalHP := Max(1.0, ATarget.UnitHullMax);
    NewCount := Ceil(ATarget.CurrentHullTotal / UnitTotalHP);
    ATarget.RemainingCount := EnsureRange(NewCount, 1, ATarget.RemainingCount);

    if ATarget.CurrentShieldTotal > (ATarget.UnitShieldMax * ATarget.RemainingCount) then
      ATarget.CurrentShieldTotal := ATarget.UnitShieldMax * ATarget.RemainingCount;
    if ATarget.CurrentArmorTotal > (ATarget.UnitArmorMax * ATarget.RemainingCount) then
      ATarget.CurrentArmorTotal := ATarget.UnitArmorMax * ATarget.RemainingCount;
  end;
end;

procedure TCombatEngine.FireSideVolley(var AAttacker, ADefender: TCombatSideState;
  AGameState: TGameState; ARound: Integer;
  const ASenateMods: TSenateCombatModifiers);
var
  I, M, TargetIdx: Integer;
  Stack: TCombatShipStack;
  ModItem: TBlueprintModule;
  Comp: TComponentDef;
  Acc, TargetEvasion, HitChance, VolleyDamage: Double;
  DefTotalPD, PDMitigation, Intercepted, ShieldAbsorbed: Double;
  OrbitalBatteryDmg: Double;
begin
  DefTotalPD := GetSideTotalPD(ADefender);

  { Ship Weapon Volleys }
  for I := 0 to High(AAttacker.Stacks) do
  begin
    Stack := AAttacker.Stacks[I];
    if (Stack.RemainingCount <= 0) or (Stack.Blueprint = nil) then
      Continue;

    for M := 0 to Stack.Blueprint.Modules.Count - 1 do
    begin
      ModItem := Stack.Blueprint.Modules[M];
      Comp := FindComponentDefByID(AGameState.Components, ModItem.ComponentID);
      if (Comp = nil) or (not Comp.IsWeapon) then
        Continue;

      { Cooldown gate }
      if (Comp.Cooldown > 1) and (((ARound - 1) mod Comp.Cooldown) <> 0) then
        Continue;

      { Long-range opening salvo advantage: Round 1 only Range >= 3 fires at full, shorter range closes in at 70% }
      VolleyDamage := Comp.Damage * Stack.RemainingCount *
        AAttacker.Doctrine.OffenseMult * ASenateMods.WeaponDamageMult;

      if ARound = 1 then
      begin
        if Comp.Range >= 3 then
          VolleyDamage := VolleyDamage * AAttacker.Doctrine.MissileOpeningBonus
        else
          VolleyDamage := VolleyDamage * 0.70;
      end;

      if Stack.IsOverheated then
        VolleyDamage := VolleyDamage * (1.0 - BP_OVERHEAT_DMG_PENALTY);

      if Stack.IsPowerDeficit then
        VolleyDamage := VolleyDamage * 0.30;

      TargetIdx := PickTargetStackIndex(ADefender, ARound + I + M);

      if TargetIdx >= 0 then
      begin
        Acc := Comp.Accuracy / 100.0;
        if Stack.IsOverheated then
          Acc := Acc * (1.0 - BP_OVERHEAT_ACC_PENALTY);

        TargetEvasion := (ADefender.Stacks[TargetIdx].Evasion +
          ADefender.Doctrine.EvasionBonus) / 100.0;
        HitChance := EnsureRange(
          Acc - (TargetEvasion * 0.65),
          COMBAT_MIN_HIT_CHANCE,
          COMBAT_MAX_HIT_CHANCE
        );

        VolleyDamage := VolleyDamage * HitChance;

        { Missile interception by Point Defense }
        if SameText(Comp.SubType, 'Missile') and (DefTotalPD > 0.0) then
        begin
          PDMitigation := Min(COMBAT_PD_MAX_MITIGATION,
            DefTotalPD * COMBAT_PD_MITIGATION_SCALE);
          Intercepted := VolleyDamage * PDMitigation;
          VolleyDamage := VolleyDamage - Intercepted;
          ADefender.TotalPDIntercepted := ADefender.TotalPDIntercepted + Intercepted;
        end;

        ApplyDamageToStack(
          ADefender.Stacks[TargetIdx],
          ADefender.Doctrine,
          VolleyDamage,
          Comp.ShieldMult,
          Comp.ArmorMult,
          Comp.HullMult,
          ShieldAbsorbed
        );

        AAttacker.TotalDamageDealt := AAttacker.TotalDamageDealt + VolleyDamage;
        ADefender.TotalShieldMitigated := ADefender.TotalShieldMitigated + ShieldAbsorbed;
      end
      else if ADefender.OrbitalDefenseHP > 0.0 then
      begin
        { Target planetary orbital batteries once escort ships are eliminated }
        VolleyDamage := VolleyDamage * EnsureRange(Comp.Accuracy / 100.0, 0.40, 0.98);
        if SameText(Comp.SubType, 'Missile') and (DefTotalPD > 0.0) then
        begin
          PDMitigation := Min(COMBAT_PD_MAX_MITIGATION * 0.60,
            DefTotalPD * COMBAT_PD_MITIGATION_SCALE);
          Intercepted := VolleyDamage * PDMitigation;
          VolleyDamage := VolleyDamage - Intercepted;
          ADefender.TotalPDIntercepted := ADefender.TotalPDIntercepted + Intercepted;
        end;

        ADefender.OrbitalDefenseHP := Max(0.0, ADefender.OrbitalDefenseHP - VolleyDamage);
        AAttacker.TotalDamageDealt := AAttacker.TotalDamageDealt + VolleyDamage;
      end;
    end;
  end;

  { Orbital Defense Return Fire (if this side has planetary fortifications) }
  if AAttacker.OrbitalDefenseHP > 0.0 then
  begin
    TargetIdx := PickTargetStackIndex(ADefender, ARound);
    if TargetIdx >= 0 then
    begin
      OrbitalBatteryDmg := Max(8.0, AAttacker.OrbitalDefenseHP * 0.22) *
        ASenateMods.OrbitalDefenseMult;
      TargetEvasion := (ADefender.Stacks[TargetIdx].Evasion +
        ADefender.Doctrine.EvasionBonus) / 100.0;
      HitChance := EnsureRange(0.82 - (TargetEvasion * 0.50),
        COMBAT_MIN_HIT_CHANCE, COMBAT_MAX_HIT_CHANCE);

      OrbitalBatteryDmg := OrbitalBatteryDmg * HitChance;
      ApplyDamageToStack(
        ADefender.Stacks[TargetIdx],
        ADefender.Doctrine,
        OrbitalBatteryDmg,
        1.05,
        1.10,
        1.00,
        ShieldAbsorbed
      );
      AAttacker.TotalDamageDealt := AAttacker.TotalDamageDealt + OrbitalBatteryDmg;
      ADefender.TotalShieldMitigated := ADefender.TotalShieldMitigated + ShieldAbsorbed;
    end;
  end;
end;

procedure TCombatEngine.RegenerateSideShields(var ASide: TCombatSideState);
var
  I: Integer;
  MaxShield, RegenAmt: Double;
begin
  for I := 0 to High(ASide.Stacks) do
  begin
    if (ASide.Stacks[I].RemainingCount <= 0) or
       ASide.Stacks[I].IsPowerDeficit or
       (ASide.Stacks[I].ShieldRegenPerShip <= 0.0) then
      Continue;

    MaxShield := ASide.Stacks[I].UnitShieldMax * ASide.Stacks[I].RemainingCount;
    if ASide.Stacks[I].CurrentShieldTotal < MaxShield then
    begin
      RegenAmt := ASide.Stacks[I].ShieldRegenPerShip * ASide.Stacks[I].RemainingCount;
      ASide.Stacks[I].CurrentShieldTotal := Min(MaxShield,
        ASide.Stacks[I].CurrentShieldTotal + RegenAmt);
    end;
  end;
end;

function TCombatEngine.EstimateEngagementOdds(AGameState: TGameState;
  AAttackerFleet, ADefenderFleet: TFleet;
  ASystem: TStarSystem): TEngagementOdds;
var
  TotalDef, Ratio: Double;
  DirDef: TDirectiveDef;
  OrbMult: Double;
begin
  Result.AttackerPower := 0.0;
  Result.DefenderPower := 0.0;
  Result.OrbitalPower := 0.0;
  Result.WinProbability := 0.50;
  Result.Verdict := 'CONTESTED';

  if AGameState = nil then
    Exit;

  if (AAttackerFleet <> nil) and (not AAttackerFleet.IsDestroyed) then
    Result.AttackerPower := AAttackerFleet.GetTotalCombatPower(AGameState.Blueprints);

  if (ADefenderFleet <> nil) and (not ADefenderFleet.IsDestroyed) then
    Result.DefenderPower := ADefenderFleet.GetTotalCombatPower(AGameState.Blueprints);

  if (ASystem <> nil) and (ASystem.OrbitalDefense > 0.0) and
     ((AAttackerFleet = nil) or (not ASystem.IsOwnedBy(AAttackerFleet.OwnerFactionID))) then
  begin
    OrbMult := 1.0;
    DirDef := FindDirectiveByID(AGameState, ASystem.ActiveDirectiveID);
    if DirDef <> nil then
      OrbMult := DirDef.OrbitalDefenseMult;
    Result.OrbitalPower := ASystem.OrbitalDefense * 1.40 * OrbMult;
  end;

  TotalDef := Result.DefenderPower + Result.OrbitalPower;
  if (Result.AttackerPower <= 0.0) and (TotalDef <= 0.0) then
    Exit;

  if TotalDef <= 0.0 then
  begin
    Result.WinProbability := 0.99;
    Result.Verdict := 'DECISIVE ADVANTAGE';
    Exit;
  end;

  Ratio := Result.AttackerPower / Max(1.0, Result.AttackerPower + TotalDef);
  Result.WinProbability := EnsureRange(Ratio, 0.02, 0.98);

  if Result.WinProbability >= 0.72 then
    Result.Verdict := 'DECISIVE ADVANTAGE'
  else if Result.WinProbability >= 0.56 then
    Result.Verdict := 'FAVORABLE'
  else if Result.WinProbability >= 0.44 then
    Result.Verdict := 'CONTESTED'
  else if Result.WinProbability >= 0.28 then
    Result.Verdict := 'UNFAVORABLE'
  else
    Result.Verdict := 'CRITICAL RISK';
end;

function TCombatEngine.ResolveFleetBattle(AGameState: TGameState;
  AAttackerFleet, ADefenderFleet: TFleet; ASystem: TStarSystem;
  AAssaultOrbitalDefense: Boolean): TCombatEngagementResult;
var
  SenateMods: TSenateCombatModifiers;
  AttSide, DefSide: TCombatSideState;
  DirDef: TDirectiveDef;
  OrbMult, InitialOrbitalHP: Double;
  RoundNum: Integer;
begin
  FillChar(Result, SizeOf(Result), 0);
  if (AGameState = nil) or (AAttackerFleet = nil) then
    Exit;

  SenateMods := GetSenateCombatModifiers(AGameState);

  if ASystem <> nil then
  begin
    Result.SystemID := ASystem.ID;
    Result.SystemName := ASystem.Name;
  end
  else
  begin
    Result.SystemID := AAttackerFleet.CurrentSystemID;
    Result.SystemName := AAttackerFleet.CurrentSystemID;
  end;

  Result.AttackerFactionID := AAttackerFleet.OwnerFactionID;
  Result.AttackerFleetID := AAttackerFleet.ID;

  if ADefenderFleet <> nil then
  begin
    Result.DefenderFactionID := ADefenderFleet.OwnerFactionID;
    Result.DefenderFleetID := ADefenderFleet.ID;
  end
  else if ASystem <> nil then
    Result.DefenderFactionID := ASystem.OwnerFactionID;

  InitialOrbitalHP := 0.0;
  if AAssaultOrbitalDefense and (ASystem <> nil) and
     (ASystem.OrbitalDefense > 0.0) and
     (not ASystem.IsOwnedBy(AAttackerFleet.OwnerFactionID)) then
  begin
    OrbMult := 1.0;
    DirDef := FindDirectiveByID(AGameState, ASystem.ActiveDirectiveID);
    if DirDef <> nil then
      OrbMult := DirDef.OrbitalDefenseMult;
    InitialOrbitalHP := ASystem.OrbitalDefense * OrbMult * SenateMods.OrbitalDefenseMult;
  end;

  InitSideFromFleet(AttSide, AGameState, AAttackerFleet, SenateMods, 0.0);
  InitSideFromFleet(DefSide, AGameState, ADefenderFleet, SenateMods, InitialOrbitalHP);
  if DefSide.FactionID = '' then
    DefSide.FactionID := Result.DefenderFactionID;

  Result.AttackerInitialShips := AttSide.InitialShips;
  Result.DefenderInitialShips := DefSide.InitialShips;

  RoundNum := 0;
  while (RoundNum < COMBAT_MAX_ROUNDS) and
        (not IsSideDefeated(AttSide)) and
        (not IsSideDefeated(DefSide)) do
  begin
    Inc(RoundNum);

    { Simultaneous salvo exchange }
    FireSideVolley(AttSide, DefSide, AGameState, RoundNum, SenateMods);
    FireSideVolley(DefSide, AttSide, AGameState, RoundNum, SenateMods);

    RegenerateSideShields(AttSide);
    RegenerateSideShields(DefSide);
  end;

  Result.RoundsFought := RoundNum;

  SyncSideBackToFleet(AttSide);
  SyncSideBackToFleet(DefSide);

  Result.AttackerLosses := Max(0, Result.AttackerInitialShips - AttSide.SurvivingShips);
  Result.DefenderLosses := Max(0, Result.DefenderInitialShips - DefSide.SurvivingShips);

  if AAssaultOrbitalDefense and (ASystem <> nil) and (InitialOrbitalHP > 0.0) then
  begin
    Result.OrbitalDefenseDamage := Max(0.0, InitialOrbitalHP - DefSide.OrbitalDefenseHP);
    ASystem.OrbitalDefense := ASystem.OrbitalDefense *
      EnsureRange(DefSide.OrbitalDefenseHP / InitialOrbitalHP, 0.0, 1.0);
  end;

  if IsSideDefeated(DefSide) and (not IsSideDefeated(AttSide)) then
  begin
    Result.WinnerFactionID := Result.AttackerFactionID;
    Result.IsDraw := False;
  end
  else if IsSideDefeated(AttSide) and (not IsSideDefeated(DefSide)) then
  begin
    Result.WinnerFactionID := Result.DefenderFactionID;
    Result.IsDraw := False;
  end
  else
  begin
    Result.WinnerFactionID := '';
    Result.IsDraw := True;
  end;

  Result.SummaryText := Format(
    '%s: %d ROUNDS // ATK LOSS %d/%d, DEF LOSS %d/%d (SHD ABS %.0f, PD INT %.0f).',
    [UpperCase(Result.SystemName), Result.RoundsFought,
     Result.AttackerLosses, Result.AttackerInitialShips,
     Result.DefenderLosses, Result.DefenderInitialShips,
     AttSide.TotalShieldMitigated + DefSide.TotalShieldMitigated,
     AttSide.TotalPDIntercepted + DefSide.TotalPDIntercepted]
  );
end;

function TCombatEngine.ResolveOrbitalAssault(AGameState: TGameState;
  AAttackerFleet: TFleet; ASystem: TStarSystem): TCombatEngagementResult;
begin
  Result := ResolveFleetBattle(AGameState, AAttackerFleet, nil, ASystem, True);

  if (AGameState = nil) or (AAttackerFleet = nil) or (ASystem = nil) then
    Exit;

  if (Result.WinnerFactionID = AAttackerFleet.OwnerFactionID) and
     (not AAttackerFleet.IsDestroyed) and
     (ASystem.OrbitalDefense <= 0.0) then
  begin
    HandleSystemCapture(AGameState, ASystem, AAttackerFleet.OwnerFactionID, AAttackerFleet);
    Result.SystemCaptured := True;
  end;
end;

function TCombatEngine.RaidRelayNode(AGameState: TGameState;
  ARaiderFleet: TFleet; ASystem: TStarSystem): Boolean;
var
  Relay: TRelayNode;
  Doc: TDoctrineModifiers;
  Dmg: Double;
  OldStatus: string;
  DefLatency, AtkLatency: Integer;
begin
  Result := False;
  if (AGameState = nil) or (ARaiderFleet = nil) or (ASystem = nil) or
     ARaiderFleet.IsDestroyed then
    Exit;

  Relay := FindRelayAtSystem(AGameState, ASystem.ID);
  if (Relay = nil) or Relay.IsOwnedBy(ARaiderFleet.OwnerFactionID) or
     Relay.IsOffline then
    Exit;

  Doc := GetDoctrineModifiers(ARaiderFleet.Doctrine);
  Dmg := COMBAT_RELAY_RAID_DAMAGE * Doc.RelayRaidMult;
  OldStatus := Relay.Status;

  Relay.ApplyDamage(Dmg);
  Result := True;

  DefLatency := GetFactionReportLatency(AGameState, Relay.OwnerFactionID, ASystem);
  AtkLatency := GetFactionReportLatency(AGameState, ARaiderFleet.OwnerFactionID, ASystem);

  EmitTelemetry(
    AGameState,
    Relay.OwnerFactionID,
    SEVERITY_CRITICAL,
    CATEGORY_RELAY,
    Format('RELAY SABOTAGED // %s', [UpperCase(Relay.Name)]),
    Format('HOSTILE RAID AT %s DEALT %.0f%% DAMAGE. INTEGRITY NOW %.0f%% (%s -> %s).',
      [UpperCase(ASystem.Name), Dmg, Relay.Integrity, OldStatus, Relay.GetStatusLabel]),
    ASystem.ID,
    DefLatency
  );

  EmitTelemetry(
    AGameState,
    ARaiderFleet.OwnerFactionID,
    SEVERITY_SUCCESS,
    CATEGORY_RELAY,
    Format('RELAY RAID SUCCESS // %s', [UpperCase(ASystem.Name)]),
    Format('%s STRUCK ENEMY RELAY %s (INTEGRITY REDUCED TO %.0f%%).',
      [UpperCase(ARaiderFleet.Name), UpperCase(Relay.Name), Relay.Integrity]),
    ASystem.ID,
    AtkLatency
  );
end;

procedure TCombatEngine.HandleSystemCapture(AGameState: TGameState;
  ASystem: TStarSystem; const ANewOwnerFactionID: string;
  AAttackerFleet: TFleet);
var
  PrevOwnerID: string;
  I: Integer;
  Gov: TGovernor;
  Relay: TRelayNode;
  NewFac, OldFac: TFaction;
  AtkLatency, DefLatency: Integer;
begin
  if (AGameState = nil) or (ASystem = nil) or (ANewOwnerFactionID = '') then
    Exit;

  PrevOwnerID := ASystem.OwnerFactionID;

  { Detach previous governor }
  if ASystem.GovernorID <> '' then
  begin
    for I := 0 to AGameState.Governors.Count - 1 do
    begin
      Gov := AGameState.Governors[I];
      if (Gov.ID = ASystem.GovernorID) or (Gov.AssignedSystemID = ASystem.ID) then
      begin
        Gov.AssignedSystemID := '';
        Gov.IsRebellious := False;
      end;
    end;
  end;

  ASystem.CaptureBy(ANewOwnerFactionID);

  { Capture any relay node stationed in this system }
  Relay := FindRelayAtSystem(AGameState, ASystem.ID);
  if (Relay <> nil) and (not Relay.IsOwnedBy(ANewOwnerFactionID)) then
  begin
    Relay.CaptureBy(ANewOwnerFactionID, 25.0);
    NewFac := FindFactionByID(AGameState.Factions, ANewOwnerFactionID);
    if NewFac <> nil then
      Relay.IsQuantum := NewFac.HasQuantumRelayTech;
  end;

  AtkLatency := GetFactionReportLatency(AGameState, ANewOwnerFactionID, ASystem);
  EmitTelemetry(
    AGameState,
    ANewOwnerFactionID,
    SEVERITY_SUCCESS,
    CATEGORY_COMBAT,
    Format('SYSTEM CAPTURED // %s', [UpperCase(ASystem.Name)]),
    Format('%s SECURED ORBITAL SUPREMACY OVER %s. SECTOR INTEGRATED INTO EMPIRE.',
      [UpperCase(AAttackerFleet.Name), UpperCase(ASystem.Name)]),
    ASystem.ID,
    AtkLatency
  );

  if (PrevOwnerID <> '') and (PrevOwnerID <> ANewOwnerFactionID) then
  begin
    OldFac := FindFactionByID(AGameState.Factions, PrevOwnerID);
    DefLatency := GetFactionReportLatency(AGameState, PrevOwnerID, ASystem);
    if OldFac <> nil then
    begin
      EmitTelemetry(
        AGameState,
        PrevOwnerID,
        SEVERITY_CRITICAL,
        CATEGORY_COMBAT,
        Format('SYSTEM LOST // %s', [UpperCase(ASystem.Name)]),
        Format('ORBITAL DEFENSES AT %s OVERRUN BY HOSTILE FORCES. TERRITORIAL CONTROL LOST.',
          [UpperCase(ASystem.Name)]),
        ASystem.ID,
        DefLatency
      );
    end;
  end;
end;

procedure TCombatEngine.ResolveSystemConflicts(AGameState: TGameState;
  ASystem: TStarSystem);
var
  I, J: Integer;
  StationedFleets: array of TFleet;
  FleetA, FleetB: TFleet;
  Res: TCombatEngagementResult;
  AtkLatency, DefLatency: Integer;
  HasHostilePresence: Boolean;
begin
  if (AGameState = nil) or (ASystem = nil) then
    Exit;

  SetLength(StationedFleets, 0);
  for I := 0 to AGameState.Fleets.Count - 1 do
  begin
    FleetA := AGameState.Fleets[I];
    if (not FleetA.IsDestroyed) and
       (not FleetA.IsMoving) and
       (FleetA.CurrentSystemID = ASystem.ID) then
    begin
      SetLength(StationedFleets, Length(StationedFleets) + 1);
      StationedFleets[High(StationedFleets)] := FleetA;
    end;
  end;

  if Length(StationedFleets) = 0 then
    Exit;

  { 1. Fleet-vs-Fleet Engagements }
  for I := 0 to High(StationedFleets) do
  begin
    FleetA := StationedFleets[I];
    if (FleetA = nil) or FleetA.IsDestroyed then
      Continue;

    for J := I + 1 to High(StationedFleets) do
    begin
      FleetB := StationedFleets[J];
      if (FleetB = nil) or FleetB.IsDestroyed then
        Continue;

      if FleetA.OwnerFactionID = FleetB.OwnerFactionID then
        Continue;

      Res := ResolveFleetBattle(AGameState, FleetA, FleetB, ASystem, False);

      AtkLatency := GetFactionReportLatency(AGameState, FleetA.OwnerFactionID, ASystem);
      DefLatency := GetFactionReportLatency(AGameState, FleetB.OwnerFactionID, ASystem);

      if Res.WinnerFactionID = FleetA.OwnerFactionID then
      begin
        EmitTelemetry(
          AGameState,
          FleetA.OwnerFactionID,
          SEVERITY_SUCCESS,
          CATEGORY_COMBAT,
          Format('FLEET VICTORY // %s', [UpperCase(ASystem.Name)]),
          Res.SummaryText,
          ASystem.ID,
          AtkLatency
        );
        EmitTelemetry(
          AGameState,
          FleetB.OwnerFactionID,
          SEVERITY_CRITICAL,
          CATEGORY_COMBAT,
          Format('FLEET DEFEATED // %s', [UpperCase(ASystem.Name)]),
          Res.SummaryText,
          ASystem.ID,
          DefLatency
        );
      end
      else if Res.WinnerFactionID = FleetB.OwnerFactionID then
      begin
        EmitTelemetry(
          AGameState,
          FleetB.OwnerFactionID,
          SEVERITY_SUCCESS,
          CATEGORY_COMBAT,
          Format('FLEET VICTORY // %s', [UpperCase(ASystem.Name)]),
          Res.SummaryText,
          ASystem.ID,
          DefLatency
        );
        EmitTelemetry(
          AGameState,
          FleetA.OwnerFactionID,
          SEVERITY_CRITICAL,
          CATEGORY_COMBAT,
          Format('FLEET DEFEATED // %s', [UpperCase(ASystem.Name)]),
          Res.SummaryText,
          ASystem.ID,
          AtkLatency
        );
      end
      else
      begin
        EmitTelemetry(
          AGameState,
          FleetA.OwnerFactionID,
          SEVERITY_WARNING,
          CATEGORY_COMBAT,
          Format('STALEMATE ENGAGEMENT // %s', [UpperCase(ASystem.Name)]),
          Res.SummaryText,
          ASystem.ID,
          AtkLatency
        );
        EmitTelemetry(
          AGameState,
          FleetB.OwnerFactionID,
          SEVERITY_WARNING,
          CATEGORY_COMBAT,
          Format('STALEMATE ENGAGEMENT // %s', [UpperCase(ASystem.Name)]),
          Res.SummaryText,
          ASystem.ID,
          DefLatency
        );
      end;

      if FleetA.IsDestroyed then
        Break;
    end;
  end;

  { 2. Unopposed Hostile Fleet Assaults Orbital Defense & Raids Relays }
  for I := 0 to High(StationedFleets) do
  begin
    FleetA := StationedFleets[I];
    if (FleetA = nil) or FleetA.IsDestroyed then
      Continue;

    if ASystem.IsOwnedBy(FleetA.OwnerFactionID) then
      Continue;

    { Verify no surviving hostile fleet opposes this attacker }
    HasHostilePresence := False;
    for J := 0 to High(StationedFleets) do
    begin
      FleetB := StationedFleets[J];
      if (FleetB <> nil) and (not FleetB.IsDestroyed) and
         (FleetB.OwnerFactionID <> FleetA.OwnerFactionID) then
      begin
        HasHostilePresence := True;
        Break;
      end;
    end;

    if HasHostilePresence then
      Continue;

    { Raid any enemy relay before or during orbital siege }
    RaidRelayNode(AGameState, FleetA, ASystem);

    { Neutral or enemy system assault }
    if ASystem.OrbitalDefense <= 0.0 then
      HandleSystemCapture(AGameState, ASystem, FleetA.OwnerFactionID, FleetA)
    else
    begin
      Res := ResolveOrbitalAssault(AGameState, FleetA, ASystem);
      if not Res.SystemCaptured then
      begin
        AtkLatency := GetFactionReportLatency(AGameState, FleetA.OwnerFactionID, ASystem);
        EmitTelemetry(
          AGameState,
          FleetA.OwnerFactionID,
          SEVERITY_WARNING,
          CATEGORY_COMBAT,
          Format('ORBITAL SIEGE REPELLED // %s', [UpperCase(ASystem.Name)]),
          Format('%s (DEFENSES REMAINING: %.0f).',
            [Res.SummaryText, ASystem.OrbitalDefense]),
          ASystem.ID,
          AtkLatency
        );
      end;
    end;

    Break;
  end;
end;

procedure TCombatEngine.EvaluateCoreWorldEliminations(AGameState: TGameState);
var
  I, J, OwnedCount: Integer;
  Fac: TFaction;
  HasCore: Boolean;
  Sys: TStarSystem;
  ActiveFactions: Integer;
  LastStandingFactionID: string;
begin
  if (AGameState = nil) or (AGameState.GameStatus <> STATUS_GAME_ACTIVE) then
    Exit;

  ActiveFactions := 0;
  LastStandingFactionID := '';

  for I := 0 to AGameState.Factions.Count - 1 do
  begin
    Fac := AGameState.Factions[I];
    if Fac.IsEliminated then
      Continue;

    OwnedCount := 0;
    HasCore := False;
    for J := 0 to AGameState.StarSystems.Count - 1 do
    begin
      Sys := AGameState.StarSystems[J];
      if Sys.IsOwnedBy(Fac.ID) then
      begin
        Inc(OwnedCount);
        if Sys.IsCoreWorld and SameText(Sys.Name, Fac.CoreWorldName) then
          HasCore := True;
      end;
    end;

    if (OwnedCount = 0) or (not HasCore) then
    begin
      Fac.IsEliminated := True;
      if Fac.IsPlayer then
      begin
        AGameState.GameStatus := STATUS_GAME_DEFEAT;
        AGameState.VictoryType := DEFEAT_TYPE_CORE_LOST;
        AGameState.WinnerFactionID := '';
        EmitTelemetry(
          AGameState,
          Fac.ID,
          SEVERITY_CRITICAL,
          CATEGORY_COMBAT,
          Format('FALL OF CORE WORLD // %s', [UpperCase(Fac.CoreWorldName)]),
          'CENTRAL COMMAND LINK SEVERED. IMPERIAL CONTINUITY TERMINATED.',
          '',
          0
        );
      end
      else
      begin
        EmitTelemetry(
          AGameState,
          AGameState.PlayerFactionID,
          SEVERITY_SUCCESS,
          CATEGORY_INTEL,
          Format('FACTION COLLAPSED // %s', [UpperCase(Fac.ShortName)]),
          Format('%s CORE WORLD (%s) HAS FALLEN. FACTION ELIMINATED FROM SECTOR POLITICS.',
            [UpperCase(Fac.Name), UpperCase(Fac.CoreWorldName)]),
          '',
          0
        );
      end;
    end
    else
    begin
      Inc(ActiveFactions);
      LastStandingFactionID := Fac.ID;
    end;
  end;

  if (AGameState.GameStatus = STATUS_GAME_ACTIVE) and
     (ActiveFactions = 1) and
     (LastStandingFactionID = AGameState.PlayerFactionID) then
  begin
    AGameState.GameStatus := STATUS_GAME_VICTORY;
    AGameState.VictoryType := VICTORY_TYPE_HEGEMONY;
    AGameState.WinnerFactionID := AGameState.PlayerFactionID;
    EmitTelemetry(
      AGameState,
      AGameState.PlayerFactionID,
      SEVERITY_SUCCESS,
      CATEGORY_COMMAND,
      'SECTOR HEGEMONY ACHIEVED // TOTAL VICTORY',
      'ALL RIVAL CORE WORLDS NEUTRALIZED. SOVEREIGN RELAY NETWORK STANDS UNCHALLENGED.',
      '',
      0
    );
  end;
end;

procedure TCombatEngine.PruneDestroyedFleets(AGameState: TGameState);
var
  I: Integer;
begin
  if AGameState = nil then
    Exit;

  for I := AGameState.Fleets.Count - 1 downto 0 do
  begin
    AGameState.Fleets[I].PruneDestroyedGroups;
    if AGameState.Fleets[I].IsDestroyed then
      AGameState.Fleets.Delete(I);
  end;
end;

procedure TCombatEngine.ProcessTurnCombat(AGameState: TGameState);
var
  I: Integer;
  Fleet: TFleet;
  Sys: TStarSystem;
begin
  if AGameState = nil then
    Exit;

  for I := 0 to AGameState.StarSystems.Count - 1 do
    ResolveSystemConflicts(AGameState, AGameState.StarSystems[I]);

  PruneDestroyedFleets(AGameState);

  { Passive fleet repair and shield recharge when orbiting friendly worlds }
  for I := 0 to AGameState.Fleets.Count - 1 do
  begin
    Fleet := AGameState.Fleets[I];
    if Fleet.IsDestroyed or Fleet.IsMoving then
      Continue;

    Sys := FindSystemByID(AGameState, Fleet.CurrentSystemID);
    if (Sys <> nil) and Sys.IsOwnedBy(Fleet.OwnerFactionID) then
      Fleet.RepairFleet(0.15, AGameState.Blueprints)
    else
      Fleet.RegenerateShields(AGameState.Blueprints);
  end;

  EvaluateCoreWorldEliminations(AGameState);
end;

end.

