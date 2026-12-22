unit uJsonLoader;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fpjson, jsonparser,
  uConstants, uTypes, uGameState,
  uStarSystem, uRelayNode, uGovernor, uShipBlueprint,
  uFleet, uFaction, uTelemetryReport, uSenateResolution;

type
  { TJsonLoader }

  TJsonLoader = class
  private
    FLastError: string;

    function ParseJsonFile(const AFileName: string; out ARootObj: TJSONObject): Boolean;
    function ReadStr(AObj: TJSONObject; const AKey: string; const ADefault: string = ''): string;
    function ReadInt(AObj: TJSONObject; const AKey: string; ADefault: Integer = 0): Integer;
    function ReadFloat(AObj: TJSONObject; const AKey: string; ADefault: Double = 0.0): Double;
    function ReadBool(AObj: TJSONObject; const AKey: string; ADefault: Boolean = False): Boolean;
    function ReadObj(AObj: TJSONObject; const AKey: string): TJSONObject;
    function ReadArr(AObj: TJSONObject; const AKey: string): TJSONArray;
    procedure ReadStringArray(AArr: TJSONArray; ATarget: TStrings);

    function BuildPath(const AConfigDir, AFileName: string): string;
    procedure LinkSystemAdjacency(AGameState: TGameState);
    procedure SyncFleetInitialPositions(AGameState: TGameState);
  public
    constructor Create;

    function LoadFactions(const AFileName: string; ATarget: TFactionList): Boolean;
    function LoadHulls(const AFileName: string; ATarget: THullDefList): Boolean;
    function LoadComponents(const AFileName: string; ATarget: TComponentDefList): Boolean;
    function LoadDirectives(const AFileName: string; ATarget: TDirectiveDefList): Boolean;
    function LoadResolutions(const AFileName: string; ATarget: TSenateResolutionList): Boolean;
    function LoadTechTree(const AFileName: string; ABranches: TTechBranchDefList;
      ATechs: TTechDefList): Boolean;
    function LoadSectorInit(const AFileName: string; AGameState: TGameState): Boolean;

    function LoadAllStaticData(const AConfigDir: string; AGameState: TGameState): Boolean;
    function InitializeNewGameFromConfig(const AConfigDir: string; AGameState: TGameState): Boolean;

    property LastError: string read FLastError;
  end;

implementation

{ TJsonLoader }

constructor TJsonLoader.Create;
begin
  inherited Create;
  FLastError := '';
end;

function TJsonLoader.BuildPath(const AConfigDir, AFileName: string): string;
begin
  if AConfigDir = '' then
    Result := AFileName
  else
    Result := IncludeTrailingPathDelimiter(AConfigDir) + AFileName;
end;

function TJsonLoader.ParseJsonFile(const AFileName: string;
  out ARootObj: TJSONObject): Boolean;
var
  Stream: TFileStream;
  Data: TJSONData;
begin
  Result := False;
  ARootObj := nil;
  FLastError := '';

  if not FileExists(AFileName) then
  begin
    FLastError := 'JSON file not found: ' + AFileName;
    Exit;
  end;

  Stream := nil;
  Data := nil;
  try
    try
      Stream := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyNone);
      Data := GetJSON(Stream);
      if (Data = nil) or (Data.JSONType <> jtObject) then
      begin
        FLastError := 'Invalid JSON root object in: ' + AFileName;
        FreeAndNil(Data);
        Exit;
      end;
      ARootObj := TJSONObject(Data);
      Result := True;
    except
      on E: Exception do
      begin
        FLastError := Format('Failed parsing "%s": %s', [AFileName, E.Message]);
        FreeAndNil(Data);
        ARootObj := nil;
        Result := False;
      end;
    end;
  finally
    FreeAndNil(Stream);
  end;
end;

function TJsonLoader.ReadStr(AObj: TJSONObject; const AKey: string;
  const ADefault: string): string;
var
  Data: TJSONData;
begin
  Result := ADefault;
  if AObj = nil then
    Exit;
  Data := AObj.Find(AKey);
  if (Data <> nil) and (Data.JSONType = jtString) then
    Result := Data.AsString;
end;

function TJsonLoader.ReadInt(AObj: TJSONObject; const AKey: string;
  ADefault: Integer): Integer;
var
  Data: TJSONData;
begin
  Result := ADefault;
  if AObj = nil then
    Exit;
  Data := AObj.Find(AKey);
  if (Data <> nil) and (Data.JSONType = jtNumber) then
    Result := Data.AsInteger;
end;

function TJsonLoader.ReadFloat(AObj: TJSONObject; const AKey: string;
  ADefault: Double): Double;
var
  Data: TJSONData;
begin
  Result := ADefault;
  if AObj = nil then
    Exit;
  Data := AObj.Find(AKey);
  if (Data <> nil) and (Data.JSONType = jtNumber) then
    Result := Data.AsFloat;
end;

function TJsonLoader.ReadBool(AObj: TJSONObject; const AKey: string;
  ADefault: Boolean): Boolean;
var
  Data: TJSONData;
begin
  Result := ADefault;
  if AObj = nil then
    Exit;
  Data := AObj.Find(AKey);
  if (Data <> nil) and (Data.JSONType = jtBoolean) then
    Result := Data.AsBoolean;
end;

function TJsonLoader.ReadObj(AObj: TJSONObject; const AKey: string): TJSONObject;
var
  Data: TJSONData;
begin
  Result := nil;
  if AObj = nil then
    Exit;
  Data := AObj.Find(AKey);
  if (Data <> nil) and (Data.JSONType = jtObject) then
    Result := TJSONObject(Data);
end;

function TJsonLoader.ReadArr(AObj: TJSONObject; const AKey: string): TJSONArray;
var
  Data: TJSONData;
begin
  Result := nil;
  if AObj = nil then
    Exit;
  Data := AObj.Find(AKey);
  if (Data <> nil) and (Data.JSONType = jtArray) then
    Result := TJSONArray(Data);
end;

procedure TJsonLoader.ReadStringArray(AArr: TJSONArray; ATarget: TStrings);
var
  I: Integer;
begin
  if (AArr = nil) or (ATarget = nil) then
    Exit;
  ATarget.Clear;
  for I := 0 to AArr.Count - 1 do
    if AArr.Items[I].JSONType = jtString then
      ATarget.Add(AArr.Items[I].AsString);
end;

function TJsonLoader.LoadFactions(const AFileName: string;
  ATarget: TFactionList): Boolean;
var
  Root, ItemObj, SubObj: TJSONObject;
  Arr: TJSONArray;
  I: Integer;
  Faction: TFaction;
  Mods: TFactionModifiers;
  AI: TFactionAIProfile;
begin
  Result := False;
  if ATarget = nil then
  begin
    FLastError := 'Target faction list is nil.';
    Exit;
  end;

  ATarget.Clear;
  if not ParseJsonFile(AFileName, Root) then
    Exit;

  try
    Arr := ReadArr(Root, 'factions');
    if Arr = nil then
    begin
      FLastError := 'Missing "factions" array in: ' + AFileName;
      Exit;
    end;

    for I := 0 to Arr.Count - 1 do
    begin
      if Arr.Items[I].JSONType <> jtObject then
        Continue;

      ItemObj := TJSONObject(Arr.Items[I]);
      Faction := TFaction.Create;
      try
        Faction.ID := ReadStr(ItemObj, 'id');
        Faction.Code := ReadStr(ItemObj, 'code');
        Faction.Name := ReadStr(ItemObj, 'name');
        Faction.ShortName := ReadStr(ItemObj, 'short_name', Faction.Name);
        Faction.IsPlayer := ReadBool(ItemObj, 'is_player_default', False);
        Faction.ColorPrimary := ReadStr(ItemObj, 'color_primary', '#38BDF8');
        Faction.ColorSecondary := ReadStr(ItemObj, 'color_secondary', '#0E202E');
        Faction.Ideology := ReadStr(ItemObj, 'ideology');
        Faction.Personality := ReadStr(ItemObj, 'personality');
        Faction.LeaderTitle := ReadStr(ItemObj, 'leader_title');
        Faction.LeaderName := ReadStr(ItemObj, 'leader_name');
        Faction.CoreWorldName := ReadStr(ItemObj, 'core_world_name');
        Faction.Description := ReadStr(ItemObj, 'description');

        SubObj := ReadObj(ItemObj, 'starting_resources');
        if SubObj <> nil then
        begin
          Faction.Credits := ReadFloat(SubObj, 'credits', 1000.0);
          Faction.Alloy := ReadFloat(SubObj, 'alloy', 400.0);
          Faction.Research := ReadFloat(SubObj, 'research', 100.0);
          Faction.CommandCapacity := ReadInt(SubObj, 'command_capacity', 12);
          Faction.Leverage := ReadInt(SubObj, 'leverage', 50);
        end;

        Mods := Faction.Modifiers;
        SubObj := ReadObj(ItemObj, 'modifiers');
        if SubObj <> nil then
        begin
          Mods.CreditsMult := ReadFloat(SubObj, 'credits_mult', 1.0);
          Mods.AlloyMult := ReadFloat(SubObj, 'alloy_mult', 1.0);
          Mods.ResearchMult := ReadFloat(SubObj, 'research_mult', 1.0);
          Mods.ShipMaintenanceMult := ReadFloat(SubObj, 'ship_maintenance_mult', 1.0);
          Mods.RelayRangeBonus := ReadInt(SubObj, 'relay_range_bonus', 0);
          Mods.GovernorLoyaltyDrift := ReadFloat(SubObj, 'governor_loyalty_drift', 0.0);
          Faction.Modifiers := Mods;
        end;

        AI := Faction.AIProfile;
        SubObj := ReadObj(ItemObj, 'ai_profile');
        if SubObj <> nil then
        begin
          AI.WeightAggression := ReadFloat(SubObj, 'weight_aggression', 0.5);
          AI.WeightExpansion := ReadFloat(SubObj, 'weight_expansion', 0.5);
          AI.WeightEconomy := ReadFloat(SubObj, 'weight_economy', 0.5);
          AI.WeightSenate := ReadFloat(SubObj, 'weight_senate', 0.5);
          AI.WeightEspionage := ReadFloat(SubObj, 'weight_espionage', 0.5);
          AI.PreferredWeapon := ReadStr(SubObj, 'preferred_weapon', 'Kinetic');
          AI.PreferredDefense := ReadStr(SubObj, 'preferred_defense', 'Armor');
          AI.PreferredDoctrine := ReadStr(SubObj, 'preferred_doctrine', 'DefensiveScreen');
          Faction.AIProfile := AI;
        end;

        ReadStringArray(ReadArr(ItemObj, 'starting_techs'), Faction.StartingTechs);

        if Faction.ID <> '' then
          ATarget.Add(Faction)
        else
          Faction.Free;
      except
        Faction.Free;
        raise;
      end;
    end;

    Result := True;
  finally
    Root.Free;
  end;
end;

function TJsonLoader.LoadHulls(const AFileName: string;
  ATarget: THullDefList): Boolean;
var
  Root, ItemObj, StatsObj, GridObj: TJSONObject;
  Arr, LayoutArr: TJSONArray;
  I, R, Cols, Rows: Integer;
  Hull: THullDef;
begin
  Result := False;
  if ATarget = nil then
  begin
    FLastError := 'Target hull list is nil.';
    Exit;
  end;

  ATarget.Clear;
  if not ParseJsonFile(AFileName, Root) then
    Exit;

  try
    Arr := ReadArr(Root, 'hulls');
    if Arr = nil then
    begin
      FLastError := 'Missing "hulls" array in: ' + AFileName;
      Exit;
    end;

    for I := 0 to Arr.Count - 1 do
    begin
      if Arr.Items[I].JSONType <> jtObject then
        Continue;

      ItemObj := TJSONObject(Arr.Items[I]);
      Hull := THullDef.Create;
      try
        Hull.ID := ReadStr(ItemObj, 'id');
        Hull.Code := ReadStr(ItemObj, 'code');
        Hull.Name := ReadStr(ItemObj, 'name');
        Hull.Role := ReadStr(ItemObj, 'role');
        Hull.Description := ReadStr(ItemObj, 'description');
        Hull.UnlockTech := ReadStr(ItemObj, 'unlock_tech');
        Hull.CostAlloy := ReadFloat(ItemObj, 'cost_alloy', 80.0);
        Hull.CostCredits := ReadFloat(ItemObj, 'cost_credits', 120.0);
        Hull.MaintenanceCredits := ReadFloat(ItemObj, 'maintenance_credits', 8.0);
        Hull.CommandCost := ReadInt(ItemObj, 'command_cost', 1);
        Hull.BuildTurns := ReadInt(ItemObj, 'build_turns', 2);

        StatsObj := ReadObj(ItemObj, 'base_stats');
        if StatsObj <> nil then
        begin
          Hull.HullHP := ReadFloat(StatsObj, 'hull_hp', 120.0);
          Hull.BaseMass := ReadFloat(StatsObj, 'base_mass', 40.0);
          Hull.BasePower := ReadInt(StatsObj, 'base_power', 10);
          Hull.BaseThermalCap := ReadInt(StatsObj, 'base_thermal_cap', 15);
          Hull.BaseEvasion := ReadFloat(StatsObj, 'base_evasion', 15.0);
          Hull.SensorRange := ReadInt(StatsObj, 'sensor_range', 2);
        end;

        GridObj := ReadObj(ItemObj, 'grid');
        if GridObj <> nil then
        begin
          Cols := ReadInt(GridObj, 'cols', 0);
          Rows := ReadInt(GridObj, 'rows', 0);
          Hull.SetGridSize(Cols, Rows);

          LayoutArr := ReadArr(GridObj, 'layout');
          if LayoutArr <> nil then
          begin
            for R := 0 to LayoutArr.Count - 1 do
              if (R < Hull.GridRows) and (LayoutArr.Items[R].JSONType = jtString) then
                Hull.SetGridRowFromString(R, LayoutArr.Items[R].AsString);
          end;
        end;

        if Hull.ID <> '' then
          ATarget.Add(Hull)
        else
          Hull.Free;
      except
        Hull.Free;
        raise;
      end;
    end;

    Result := True;
  finally
    Root.Free;
  end;
end;

function TJsonLoader.LoadComponents(const AFileName: string;
  ATarget: TComponentDefList): Boolean;
var
  Root, ItemObj, StatsObj: TJSONObject;
  Arr: TJSONArray;
  I: Integer;
  Comp: TComponentDef;
begin
  Result := False;
  if ATarget = nil then
  begin
    FLastError := 'Target component list is nil.';
    Exit;
  end;

  ATarget.Clear;
  if not ParseJsonFile(AFileName, Root) then
    Exit;

  try
    Arr := ReadArr(Root, 'components');
    if Arr = nil then
    begin
      FLastError := 'Missing "components" array in: ' + AFileName;
      Exit;
    end;

    for I := 0 to Arr.Count - 1 do
    begin
      if Arr.Items[I].JSONType <> jtObject then
        Continue;

      ItemObj := TJSONObject(Arr.Items[I]);
      Comp := TComponentDef.Create;
      try
        Comp.ID := ReadStr(ItemObj, 'id');
        Comp.Code := ReadStr(ItemObj, 'code');
        Comp.Name := ReadStr(ItemObj, 'name');
        Comp.Category := ReadStr(ItemObj, 'category');
        Comp.SubType := ReadStr(ItemObj, 'sub_type');
        Comp.UnlockTech := ReadStr(ItemObj, 'unlock_tech');
        Comp.Description := ReadStr(ItemObj, 'description');

        Comp.SlotWidth := ReadInt(ItemObj, 'slot_width', 1);
        Comp.SlotHeight := ReadInt(ItemObj, 'slot_height', 1);

        Comp.CostAlloy := ReadFloat(ItemObj, 'cost_alloy', 0.0);
        Comp.CostCredits := ReadFloat(ItemObj, 'cost_credits', 0.0);
        Comp.MaintenanceCredits := ReadFloat(ItemObj, 'maintenance_credits', 0.0);

        Comp.PowerDelta := ReadInt(ItemObj, 'power_delta', 0);
        Comp.ThermalDelta := ReadInt(ItemObj, 'thermal_delta', 0);
        Comp.Mass := ReadFloat(ItemObj, 'mass', 0.0);
        Comp.Thrust := ReadFloat(ItemObj, 'thrust', 0.0);

        StatsObj := ReadObj(ItemObj, 'stats');
        if StatsObj <> nil then
        begin
          Comp.Damage := ReadFloat(StatsObj, 'damage', 0.0);
          Comp.Accuracy := ReadFloat(StatsObj, 'accuracy', 0.0);
          Comp.Range := ReadInt(StatsObj, 'range', 0);
          Comp.Cooldown := ReadInt(StatsObj, 'cooldown', 1);
          Comp.ShieldMult := ReadFloat(StatsObj, 'shield_mult', 1.0);
          Comp.ArmorMult := ReadFloat(StatsObj, 'armor_mult', 1.0);
          Comp.HullMult := ReadFloat(StatsObj, 'hull_mult', 1.0);

          Comp.ArmorHP := ReadFloat(StatsObj, 'armor_hp', 0.0);
          Comp.ShieldHP := ReadFloat(StatsObj, 'shield_hp', 0.0);
          Comp.ShieldRegen := ReadFloat(StatsObj, 'shield_regen', 0.0);
          Comp.PDRating := ReadFloat(StatsObj, 'pd_rating', 0.0);

          Comp.SensorBonus := ReadInt(StatsObj, 'sensor_bonus', 0);
          Comp.LatencyReduction := ReadInt(StatsObj, 'latency_reduction', 0);
        end;

        if Comp.ID <> '' then
          ATarget.Add(Comp)
        else
          Comp.Free;
      except
        Comp.Free;
        raise;
      end;
    end;

    Result := True;
  finally
    Root.Free;
  end;
end;

function TJsonLoader.LoadDirectives(const AFileName: string;
  ATarget: TDirectiveDefList): Boolean;
var
  Root, ItemObj, SubObj: TJSONObject;
  Arr: TJSONArray;
  I: Integer;
  DirDef: TDirectiveDef;
begin
  Result := False;
  if ATarget = nil then
  begin
    FLastError := 'Target directive list is nil.';
    Exit;
  end;

  ATarget.Clear;
  if not ParseJsonFile(AFileName, Root) then
    Exit;

  try
    Arr := ReadArr(Root, 'directives');
    if Arr = nil then
    begin
      FLastError := 'Missing "directives" array in: ' + AFileName;
      Exit;
    end;

    for I := 0 to Arr.Count - 1 do
    begin
      if Arr.Items[I].JSONType <> jtObject then
        Continue;

      ItemObj := TJSONObject(Arr.Items[I]);
      DirDef := TDirectiveDef.Create;
      try
        DirDef.ID := ReadStr(ItemObj, 'id');
        DirDef.Code := ReadStr(ItemObj, 'code');
        DirDef.Name := ReadStr(ItemObj, 'name');
        DirDef.ShortSummary := ReadStr(ItemObj, 'short_summary');
        DirDef.Description := ReadStr(ItemObj, 'description');
        DirDef.CommandCost := ReadInt(ItemObj, 'command_cost', 1);
        DirDef.CreditsUpkeep := ReadFloat(ItemObj, 'credits_upkeep', 0.0);

        SubObj := ReadObj(ItemObj, 'on_enact');
        if SubObj <> nil then
        begin
          DirDef.OnEnactLoyaltyDelta := ReadFloat(SubObj, 'loyalty_delta', 0.0);
          DirDef.OnEnactCorruptionDelta := ReadFloat(SubObj, 'corruption_delta', 0.0);
        end;

        SubObj := ReadObj(ItemObj, 'effects');
        if SubObj <> nil then
        begin
          DirDef.CreditsMult := ReadFloat(SubObj, 'credits_mult', 1.0);
          DirDef.CreditsFlat := ReadFloat(SubObj, 'credits_flat', 0.0);
          DirDef.AlloyMult := ReadFloat(SubObj, 'alloy_mult', 1.0);
          DirDef.ResearchMult := ReadFloat(SubObj, 'research_mult', 1.0);
          DirDef.ShipBuildSpeedMult := ReadFloat(SubObj, 'ship_build_speed_mult', 1.0);
          DirDef.OrbitalDefenseMult := ReadFloat(SubObj, 'orbital_defense_mult', 1.0);
          DirDef.RelayIntegrityBonus := ReadInt(SubObj, 'relay_integrity_bonus', 0);
          DirDef.EspionageVulnerability := ReadFloat(SubObj, 'espionage_vulnerability', 0.0);
          DirDef.LoyaltyDelta := ReadFloat(SubObj, 'loyalty_delta', 0.0);
          DirDef.CorruptionDelta := ReadFloat(SubObj, 'corruption_delta', 0.0);
        end;

        SubObj := ReadObj(ItemObj, 'ideology_affinity');
        if SubObj <> nil then
        begin
          DirDef.AffinityMilitarist := ReadFloat(SubObj, 'Militarist', 0.0);
          DirDef.AffinityTechnocrat := ReadFloat(SubObj, 'Technocrat', 0.0);
          DirDef.AffinityMercantilist := ReadFloat(SubObj, 'Mercantilist', 0.0);
          DirDef.AffinityAutonomist := ReadFloat(SubObj, 'Autonomist', 0.0);
        end;

        if DirDef.ID <> '' then
          ATarget.Add(DirDef)
        else
          DirDef.Free;
      except
        DirDef.Free;
        raise;
      end;
    end;

    Result := True;
  finally
    Root.Free;
  end;
end;

function TJsonLoader.LoadResolutions(const AFileName: string;
  ATarget: TSenateResolutionList): Boolean;
var
  Root, ItemObj, EffectsObj: TJSONObject;
  Arr: TJSONArray;
  I: Integer;
  Res: TSenateResolution;
begin
  Result := False;
  if ATarget = nil then
  begin
    FLastError := 'Target resolution list is nil.';
    Exit;
  end;

  ATarget.Clear;
  if not ParseJsonFile(AFileName, Root) then
    Exit;

  try
    Arr := ReadArr(Root, 'resolutions');
    if Arr = nil then
    begin
      FLastError := 'Missing "resolutions" array in: ' + AFileName;
      Exit;
    end;

    for I := 0 to Arr.Count - 1 do
    begin
      if Arr.Items[I].JSONType <> jtObject then
        Continue;

      ItemObj := TJSONObject(Arr.Items[I]);
      Res := TSenateResolution.Create;
      try
        Res.ID := ReadStr(ItemObj, 'id');
        Res.Code := ReadStr(ItemObj, 'code');
        Res.Title := ReadStr(ItemObj, 'title');
        Res.Description := ReadStr(ItemObj, 'description');
        Res.Category := ReadStr(ItemObj, 'category', 'POLICY');
        Res.Status := ReadStr(ItemObj, 'status', RES_STATUS_UPCOMING);
        Res.ProposedTurn := ReadInt(ItemObj, 'proposed_turn', 0);
        Res.EnactedTurn := ReadInt(ItemObj, 'enacted_turn', 0);
        Res.ExpiresTurn := ReadInt(ItemObj, 'expires_turn', 0);

        EffectsObj := ReadObj(ItemObj, 'effects');
        if EffectsObj <> nil then
          Res.EffectJSON := EffectsObj.AsJSON
        else
          Res.EffectJSON := ReadStr(ItemObj, 'effect_json', '{}');

        if Res.ID <> '' then
          ATarget.Add(Res)
        else
          Res.Free;
      except
        Res.Free;
        raise;
      end;
    end;

    Result := True;
  finally
    Root.Free;
  end;
end;

function TJsonLoader.LoadTechTree(const AFileName: string;
  ABranches: TTechBranchDefList; ATechs: TTechDefList): Boolean;
var
  Root, ItemObj, PosObj, UnlocksObj, ModObj: TJSONObject;
  BranchArr, TechArr: TJSONArray;
  I: Integer;
  Branch: TTechBranchDef;
  Tech: TTechDef;
begin
  Result := False;
  if (ABranches = nil) or (ATechs = nil) then
  begin
    FLastError := 'Target tech tree lists cannot be nil.';
    Exit;
  end;

  ABranches.Clear;
  ATechs.Clear;
  if not ParseJsonFile(AFileName, Root) then
    Exit;

  try
    BranchArr := ReadArr(Root, 'branches');
    if BranchArr <> nil then
    begin
      for I := 0 to BranchArr.Count - 1 do
      begin
        if BranchArr.Items[I].JSONType <> jtObject then
          Continue;

        ItemObj := TJSONObject(BranchArr.Items[I]);
        Branch := TTechBranchDef.Create;
        try
          Branch.ID := ReadStr(ItemObj, 'id');
          Branch.Name := ReadStr(ItemObj, 'name');
          Branch.ColorHex := ReadStr(ItemObj, 'color', '#38BDF8');

          if Branch.ID <> '' then
            ABranches.Add(Branch)
          else
            Branch.Free;
        except
          Branch.Free;
          raise;
        end;
      end;
    end;

    TechArr := ReadArr(Root, 'technologies');
    if TechArr = nil then
    begin
      FLastError := 'Missing "technologies" array in: ' + AFileName;
      Exit;
    end;

    for I := 0 to TechArr.Count - 1 do
    begin
      if TechArr.Items[I].JSONType <> jtObject then
        Continue;

      ItemObj := TJSONObject(TechArr.Items[I]);
      Tech := TTechDef.Create;
      try
        Tech.ID := ReadStr(ItemObj, 'id');
        Tech.Code := ReadStr(ItemObj, 'code');
        Tech.Name := ReadStr(ItemObj, 'name');
        Tech.Branch := ReadStr(ItemObj, 'branch');
        Tech.Tier := ReadInt(ItemObj, 'tier', 1);
        Tech.ResearchCost := ReadFloat(ItemObj, 'research_cost', 100.0);
        Tech.Description := ReadStr(ItemObj, 'description');

        PosObj := ReadObj(ItemObj, 'grid_pos');
        if PosObj <> nil then
        begin
          Tech.GridCol := ReadInt(PosObj, 'col', 1);
          Tech.GridRow := ReadInt(PosObj, 'row', 1);
        end;

        ReadStringArray(ReadArr(ItemObj, 'prerequisites'), Tech.Prerequisites);

        UnlocksObj := ReadObj(ItemObj, 'unlocks');
        if UnlocksObj <> nil then
        begin
          ReadStringArray(ReadArr(UnlocksObj, 'hulls'), Tech.UnlockHulls);
          ReadStringArray(ReadArr(UnlocksObj, 'components'), Tech.UnlockComponents);

          ModObj := ReadObj(UnlocksObj, 'modifiers');
          if ModObj <> nil then
          begin
            Tech.RelayRangeBonus := ReadInt(ModObj, 'relay_range_bonus', 0);
            Tech.CommandCapacityBonus := ReadInt(ModObj, 'command_capacity_bonus', 0);
            Tech.LeveragePerTurn := ReadInt(ModObj, 'leverage_per_turn', 0);
            Tech.QuantumRelayUnlocked := ReadBool(ModObj, 'quantum_relay_unlocked', False);
          end;
        end;

        if Tech.ID <> '' then
          ATechs.Add(Tech)
        else
          Tech.Free;
      except
        Tech.Free;
        raise;
      end;
    end;

    Result := True;
  finally
    Root.Free;
  end;
end;

procedure TJsonLoader.LinkSystemAdjacency(AGameState: TGameState);
var
  I: Integer;
  Lane: TSubspaceLane;
  SysA, SysB: TStarSystem;
begin
  if AGameState = nil then
    Exit;

  for I := 0 to AGameState.StarSystems.Count - 1 do
    AGameState.StarSystems[I].ClearConnectedSystemIDs;

  for I := 0 to AGameState.SubspaceLanes.Count - 1 do
  begin
    Lane := AGameState.SubspaceLanes[I];
    SysA := AGameState.FindStarSystem(Lane.FromSystemID);
    SysB := AGameState.FindStarSystem(Lane.ToSystemID);
    if (SysA <> nil) and (SysB <> nil) then
    begin
      SysA.AddConnectedSystemID(SysB.ID);
      SysB.AddConnectedSystemID(SysA.ID);
    end;
  end;
end;

procedure TJsonLoader.SyncFleetInitialPositions(AGameState: TGameState);
var
  I: Integer;
  Fleet: TFleet;
  Sys: TStarSystem;
begin
  if AGameState = nil then
    Exit;

  for I := 0 to AGameState.Fleets.Count - 1 do
  begin
    Fleet := AGameState.Fleets[I];
    Sys := AGameState.FindStarSystem(Fleet.CurrentSystemID);
    if Sys <> nil then
    begin
      Fleet.VisualX := Sys.X;
      Fleet.VisualY := Sys.Y;
    end;
  end;
end;

function TJsonLoader.LoadSectorInit(const AFileName: string;
  AGameState: TGameState): Boolean;
var
  Root, MetaObj, BoundsObj, ItemObj, SubItemObj: TJSONObject;
  Arr, SubArr: TJSONArray;
  I, J: Integer;
  Sys: TStarSystem;
  Lane: TSubspaceLane;
  Relay: TRelayNode;
  Gov: TGovernor;
  BP: TShipBlueprint;
  HullDef: THullDef;
  Fleet: TFleet;
  Report: TTelemetryReport;
  Bounds: TRadarBounds;
  DefVal: Double;
begin
  Result := False;
  if AGameState = nil then
  begin
    FLastError := 'GameState instance is nil.';
    Exit;
  end;

  if not ParseJsonFile(AFileName, Root) then
    Exit;

  try
    AGameState.StarSystems.Clear;
    AGameState.SubspaceLanes.Clear;
    AGameState.RelayNodes.Clear;
    AGameState.Governors.Clear;
    AGameState.Blueprints.Clear;
    AGameState.Fleets.Clear;
    AGameState.TelemetryReports.Clear;

    MetaObj := ReadObj(Root, 'meta');
    if MetaObj <> nil then
    begin
      AGameState.SectorName := ReadStr(MetaObj, 'sector_name', 'SECTOR ALPHA-01');
      AGameState.CurrentTurn := ReadInt(MetaObj, 'starting_turn', DEFAULT_STARTING_TURN);
      AGameState.NextSenateTurn := ReadInt(MetaObj, 'starting_senate_session_turn', SENATE_SESSION_INTERVAL);

      BoundsObj := ReadObj(MetaObj, 'radar_bounds');
      if BoundsObj <> nil then
      begin
        Bounds.MinX := ReadFloat(BoundsObj, 'min_x', RADAR_WORLD_MIN_X);
        Bounds.MaxX := ReadFloat(BoundsObj, 'max_x', RADAR_WORLD_MAX_X);
        Bounds.MinY := ReadFloat(BoundsObj, 'min_y', RADAR_WORLD_MIN_Y);
        Bounds.MaxY := ReadFloat(BoundsObj, 'max_y', RADAR_WORLD_MAX_Y);
        AGameState.RadarBounds := Bounds;
      end;
    end;

    { Star Systems }
    Arr := ReadArr(Root, 'star_systems');
    if Arr <> nil then
    begin
      for I := 0 to Arr.Count - 1 do
      begin
        if Arr.Items[I].JSONType <> jtObject then
          Continue;

        ItemObj := TJSONObject(Arr.Items[I]);
        Sys := TStarSystem.Create;
        try
          Sys.ID := ReadStr(ItemObj, 'id');
          Sys.Name := ReadStr(ItemObj, 'name');
          Sys.StarClass := ReadStr(ItemObj, 'star_class');
          Sys.PlanetClass := ReadStr(ItemObj, 'planet_class');
          Sys.X := ReadFloat(ItemObj, 'x', 0.0);
          Sys.Y := ReadFloat(ItemObj, 'y', 0.0);
          Sys.OwnerFactionID := ReadStr(ItemObj, 'owner_faction_id');
          Sys.IsCoreWorld := ReadBool(ItemObj, 'is_core_world', False);
          Sys.PopulationBillions := ReadFloat(ItemObj, 'population_billions', 0.0);
          Sys.BaseCredits := ReadFloat(ItemObj, 'base_credits', 0.0);
          Sys.BaseAlloy := ReadFloat(ItemObj, 'base_alloy', 0.0);
          Sys.BaseResearch := ReadFloat(ItemObj, 'base_research', 0.0);
          DefVal := ReadFloat(ItemObj, 'orbital_defense', 0.0);
          Sys.MaxOrbitalDefense := DefVal;
          Sys.OrbitalDefense := DefVal;
          Sys.HasAnomaly := ReadBool(ItemObj, 'has_anomaly', False);
          Sys.AnomalyType := ReadStr(ItemObj, 'anomaly_type');
          Sys.HasNebula := ReadBool(ItemObj, 'has_nebula', False);
          Sys.ActiveDirectiveID := ReadStr(ItemObj, 'active_directive_id');
          Sys.GovernorID := ReadStr(ItemObj, 'governor_id');

          if Sys.ID <> '' then
            AGameState.StarSystems.Add(Sys)
          else
            Sys.Free;
        except
          Sys.Free;
          raise;
        end;
      end;
    end;

    { Subspace Lanes }
    Arr := ReadArr(Root, 'subspace_lanes');
    if Arr <> nil then
    begin
      for I := 0 to Arr.Count - 1 do
      begin
        if Arr.Items[I].JSONType <> jtObject then
          Continue;

        ItemObj := TJSONObject(Arr.Items[I]);
        Lane := TSubspaceLane.Create(
          I + 1,
          ReadStr(ItemObj, 'from'),
          ReadStr(ItemObj, 'to'),
          ReadInt(ItemObj, 'latency_weight', 1),
          ReadBool(ItemObj, 'is_disrupted', False)
        );
        if (Lane.FromSystemID <> '') and (Lane.ToSystemID <> '') then
          AGameState.SubspaceLanes.Add(Lane)
        else
          Lane.Free;
      end;
    end;

    LinkSystemAdjacency(AGameState);

    { Relay Nodes }
    Arr := ReadArr(Root, 'relay_nodes');
    if Arr <> nil then
    begin
      for I := 0 to Arr.Count - 1 do
      begin
        if Arr.Items[I].JSONType <> jtObject then
          Continue;

        ItemObj := TJSONObject(Arr.Items[I]);
        Relay := TRelayNode.Create;
        try
          Relay.ID := ReadStr(ItemObj, 'id');
          Relay.Name := ReadStr(ItemObj, 'name');
          Relay.OwnerFactionID := ReadStr(ItemObj, 'owner_faction_id');
          Relay.SystemID := ReadStr(ItemObj, 'system_id');
          Relay.X := ReadFloat(ItemObj, 'x', 0.0);
          Relay.Y := ReadFloat(ItemObj, 'y', 0.0);
          Relay.SignalRadius := ReadFloat(ItemObj, 'signal_radius', RELAY_DEFAULT_RADIUS);
          Relay.LatencyReduction := ReadInt(ItemObj, 'latency_reduction', RELAY_DEFAULT_REDUCTION);
          Relay.Integrity := ReadFloat(ItemObj, 'integrity', 100.0);
          if ReadStr(ItemObj, 'status') <> '' then
            Relay.Status := ReadStr(ItemObj, 'status');
          Relay.MaintenanceCredits := ReadFloat(ItemObj, 'maintenance_credits', RELAY_DEFAULT_MAINTENANCE);

          if Relay.ID <> '' then
            AGameState.RelayNodes.Add(Relay)
          else
            Relay.Free;
        except
          Relay.Free;
          raise;
        end;
      end;
    end;

    { Governors }
    Arr := ReadArr(Root, 'governors');
    if Arr <> nil then
    begin
      for I := 0 to Arr.Count - 1 do
      begin
        if Arr.Items[I].JSONType <> jtObject then
          Continue;

        ItemObj := TJSONObject(Arr.Items[I]);
        Gov := TGovernor.Create;
        try
          Gov.ID := ReadStr(ItemObj, 'id');
          Gov.Name := ReadStr(ItemObj, 'name');
          Gov.FactionID := ReadStr(ItemObj, 'faction_id');
          Gov.AssignedSystemID := ReadStr(ItemObj, 'assigned_system_id');
          Gov.Competence := ReadInt(ItemObj, 'competence', 3);
          Gov.Ideology := ReadStr(ItemObj, 'ideology', 'Technocrat');
          Gov.Loyalty := ReadFloat(ItemObj, 'loyalty', 75.0);
          Gov.Corruption := ReadFloat(ItemObj, 'corruption', 10.0);

          if Gov.ID <> '' then
            AGameState.Governors.Add(Gov)
          else
            Gov.Free;
        except
          Gov.Free;
          raise;
        end;
      end;
    end;

    { Starting Blueprints }
    Arr := ReadArr(Root, 'starting_blueprints');
    if Arr <> nil then
    begin
      for I := 0 to Arr.Count - 1 do
      begin
        if Arr.Items[I].JSONType <> jtObject then
          Continue;

        ItemObj := TJSONObject(Arr.Items[I]);
        BP := TShipBlueprint.Create;
        try
          BP.ID := ReadStr(ItemObj, 'id');
          BP.FactionID := ReadStr(ItemObj, 'faction_id');
          BP.Name := ReadStr(ItemObj, 'name');
          BP.HullID := ReadStr(ItemObj, 'hull_id');
          BP.IsActive := ReadBool(ItemObj, 'is_active', True);

          SubArr := ReadArr(ItemObj, 'modules');
          if SubArr <> nil then
          begin
            for J := 0 to SubArr.Count - 1 do
            begin
              if SubArr.Items[J].JSONType <> jtObject then
                Continue;
              SubItemObj := TJSONObject(SubArr.Items[J]);
              BP.AddModule(
                ReadStr(SubItemObj, 'component_id'),
                ReadInt(SubItemObj, 'col', 0),
                ReadInt(SubItemObj, 'row', 0),
                ReadBool(SubItemObj, 'rotated', False)
              );
            end;
          end;

          HullDef := FindHullDefByID(AGameState.Hulls, BP.HullID);
          if HullDef <> nil then
            BP.RecalculateStats(HullDef, AGameState.Components);

          if BP.ID <> '' then
            AGameState.Blueprints.Add(BP)
          else
            BP.Free;
        except
          BP.Free;
          raise;
        end;
      end;
    end;

    { Starting Fleets }
    Arr := ReadArr(Root, 'starting_fleets');
    if Arr <> nil then
    begin
      for I := 0 to Arr.Count - 1 do
      begin
        if Arr.Items[I].JSONType <> jtObject then
          Continue;

        ItemObj := TJSONObject(Arr.Items[I]);
        Fleet := TFleet.Create;
        try
          Fleet.ID := ReadStr(ItemObj, 'id');
          Fleet.Name := ReadStr(ItemObj, 'name');
          Fleet.OwnerFactionID := ReadStr(ItemObj, 'owner_faction_id');
          Fleet.CurrentSystemID := ReadStr(ItemObj, 'current_system_id');
          Fleet.TargetSystemID := ReadStr(ItemObj, 'target_system_id');
          Fleet.ETATurns := ReadInt(ItemObj, 'eta_turns', 0);
          Fleet.Doctrine := ReadStr(ItemObj, 'doctrine', 'DefensiveScreen');

          SubArr := ReadArr(ItemObj, 'ships');
          if SubArr <> nil then
          begin
            for J := 0 to SubArr.Count - 1 do
            begin
              if SubArr.Items[J].JSONType <> jtObject then
                Continue;
              SubItemObj := TJSONObject(SubArr.Items[J]);
              Fleet.AddShips(
                ReadStr(SubItemObj, 'blueprint_id'),
                ReadInt(SubItemObj, 'count', 1),
                AGameState.Blueprints
              );
            end;
          end;

          if Fleet.ID <> '' then
            AGameState.Fleets.Add(Fleet)
          else
            Fleet.Free;
        except
          Fleet.Free;
          raise;
        end;
      end;
    end;

    SyncFleetInitialPositions(AGameState);

    { Initial Telemetry }
    Arr := ReadArr(Root, 'initial_telemetry');
    if Arr <> nil then
    begin
      for I := 0 to Arr.Count - 1 do
      begin
        if Arr.Items[I].JSONType <> jtObject then
          Continue;

        ItemObj := TJSONObject(Arr.Items[I]);
        Report := TTelemetryReport.Create;
        try
          Report.ID := ReadStr(ItemObj, 'id');
          Report.FactionID := ReadStr(ItemObj, 'faction_id');
          Report.Severity := ReadStr(ItemObj, 'severity', SEVERITY_INFO);
          Report.Category := ReadStr(ItemObj, 'category', CATEGORY_COMMAND);
          Report.Title := ReadStr(ItemObj, 'title');
          Report.Body := ReadStr(ItemObj, 'body');
          Report.SystemID := ReadStr(ItemObj, 'system_id');
          Report.TurnOccurred := ReadInt(ItemObj, 'turn_occurred', AGameState.CurrentTurn);
          Report.TurnArrival := ReadInt(ItemObj, 'turn_arrival', Report.TurnOccurred);
          Report.IsRead := ReadBool(ItemObj, 'is_read', False);

          if Report.ID <> '' then
            AGameState.TelemetryReports.Add(Report)
          else
            Report.Free;
        except
          Report.Free;
          raise;
        end;
      end;
    end;

    Result := True;
  finally
    Root.Free;
  end;
end;

function TJsonLoader.LoadAllStaticData(const AConfigDir: string;
  AGameState: TGameState): Boolean;
begin
  Result := False;
  if AGameState = nil then
  begin
    FLastError := 'GameState instance is nil.';
    Exit;
  end;

  if not LoadHulls(BuildPath(AConfigDir, FILE_HULLS_JSON), AGameState.Hulls) then
    Exit;

  if not LoadComponents(BuildPath(AConfigDir, FILE_COMPONENTS_JSON), AGameState.Components) then
    Exit;

  if not LoadDirectives(BuildPath(AConfigDir, FILE_DIRECTIVES_JSON), AGameState.Directives) then
    Exit;

  if not LoadTechTree(
    BuildPath(AConfigDir, FILE_TECH_TREE_JSON),
    AGameState.TechBranches,
    AGameState.Technologies
  ) then
    Exit;

  if FileExists(BuildPath(AConfigDir, FILE_RESOLUTIONS_JSON)) then
  begin
    if not LoadResolutions(BuildPath(AConfigDir, FILE_RESOLUTIONS_JSON), AGameState.Resolutions) then
      Exit;
  end;

  Result := True;
end;

function TJsonLoader.InitializeNewGameFromConfig(const AConfigDir: string;
  AGameState: TGameState): Boolean;
var
  I, J: Integer;
  Faction: TFaction;
begin
  Result := False;
  if AGameState = nil then
  begin
    FLastError := 'GameState instance is nil.';
    Exit;
  end;

  AGameState.Reset;

  if not LoadAllStaticData(AConfigDir, AGameState) then
    Exit;

  if not LoadFactions(BuildPath(AConfigDir, FILE_FACTIONS_JSON), AGameState.Factions) then
    Exit;

  if not LoadSectorInit(BuildPath(AConfigDir, FILE_SECTOR_INIT_JSON), AGameState) then
    Exit;

  AGameState.PlayerFactionID := FACTION_ID_PLAYER_DEFAULT;
  for I := 0 to AGameState.Factions.Count - 1 do
  begin
    Faction := AGameState.Factions[I];
    if Faction.IsPlayer then
      AGameState.PlayerFactionID := Faction.ID;

    for J := 0 to Faction.StartingTechs.Count - 1 do
      Faction.UnlockTech(Faction.StartingTechs[J], AGameState.CurrentTurn);
  end;

  AGameState.GameStatus := STATUS_GAME_ACTIVE;
  AGameState.VictoryType := VICTORY_TYPE_NONE;
  AGameState.WinnerFactionID := '';
  Result := True;
end;

end.

