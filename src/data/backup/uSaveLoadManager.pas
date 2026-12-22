unit uSaveLoadManager;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, DB, SQLDB,
  uConstants, uTypes, uGameState, uDatabaseManager, uJsonLoader,
  uStarSystem, uRelayNode, uGovernor, uShipBlueprint,
  uFleet, uFaction, uTelemetryReport, uSenateResolution;

type
  { TSaveLoadManager }

  TSaveLoadManager = class
  private
    FDB: TDatabaseManager;
    FLastError: string;

    function BoolToInt(AValue: Boolean): Integer; inline;
    function IntToBool(AValue: Integer): Boolean; inline;
    function CheckReady(AGameState: TGameState): Boolean;

    procedure SaveGameStateMeta(AGameState: TGameState);
    procedure SaveFactionsAndTechs(AGameState: TGameState);
    procedure SaveStarSystemsAndLanes(AGameState: TGameState);
    procedure SaveRelayNodes(AGameState: TGameState);
    procedure SaveGovernors(AGameState: TGameState);
    procedure SaveBlueprints(AGameState: TGameState);
    procedure SaveFleetsAndShips(AGameState: TGameState);
    procedure SaveShipyardQueue(AGameState: TGameState);
    procedure SaveTelemetryReports(AGameState: TGameState);
    procedure SaveSenateResolutionsAndVotes(AGameState: TGameState);
    procedure SaveTurnHistory(AGameState: TGameState);

    procedure LoadGameStateMeta(AGameState: TGameState);
    procedure LoadFactionsAndTechs(AGameState: TGameState);
    procedure HydrateFactionStaticMetadata(AGameState: TGameState;
      const AConfigDir: string);
    procedure LoadStarSystemsAndLanes(AGameState: TGameState);
    procedure LoadRelayNodes(AGameState: TGameState);
    procedure LoadGovernors(AGameState: TGameState);
    procedure LoadBlueprints(AGameState: TGameState);
    procedure LoadFleetsAndShips(AGameState: TGameState);
    procedure LoadShipyardQueue(AGameState: TGameState);
    procedure LoadTelemetryReports(AGameState: TGameState);
    procedure LoadSenateResolutionsAndVotes(AGameState: TGameState);
    procedure LoadTurnHistory(AGameState: TGameState);

    procedure LinkSystemAdjacency(AGameState: TGameState);
    procedure SyncFleetVisualPositions(AGameState: TGameState);
    function CountFactionSystems(AGameState: TGameState;
      const AFactionID: string): Integer;
    function SumFactionFleetPower(AGameState: TGameState;
      const AFactionID: string): Double;
  public
    constructor Create(ADatabaseManager: TDatabaseManager);

    function SaveGame(AGameState: TGameState): Boolean;
    function LoadGame(AGameState: TGameState;
      const AConfigDir: string = ''): Boolean;
    function SaveTurnSnapshot(AGameState: TGameState): Boolean;
    function AppendTurnHistory(AGameState: TGameState): Boolean;

    function HasSavedGame: Boolean;
    function GetSaveSummary(out ASectorName: string; out ACurrentTurn: Integer;
      out ADifficulty, AGameStatus, AUpdatedAt: string): Boolean;
    function DeleteSavedGame: Boolean;

    property DatabaseManager: TDatabaseManager read FDB write FDB;
    property LastError: string read FLastError;
  end;

implementation

{ TSaveLoadManager }

constructor TSaveLoadManager.Create(ADatabaseManager: TDatabaseManager);
begin
  inherited Create;
  FDB := ADatabaseManager;
  FLastError := '';
end;

function TSaveLoadManager.BoolToInt(AValue: Boolean): Integer;
begin
  if AValue then
    Result := 1
  else
    Result := 0;
end;

function TSaveLoadManager.IntToBool(AValue: Integer): Boolean;
begin
  Result := AValue <> 0;
end;

function TSaveLoadManager.CheckReady(AGameState: TGameState): Boolean;
begin
  Result := False;
  FLastError := '';

  if FDB = nil then
  begin
    FLastError := 'DatabaseManager is nil.';
    Exit;
  end;

  if not FDB.Connected then
  begin
    FLastError := 'Database is not connected.';
    Exit;
  end;

  if AGameState = nil then
  begin
    FLastError := 'GameState instance is nil.';
    Exit;
  end;

  Result := True;
end;

procedure TSaveLoadManager.SaveGameStateMeta(AGameState: TGameState);
var
  Query: TSQLQuery;
begin
  Query := FDB.CreateQuery(
    'INSERT INTO game_state (' +
    '  id, sector_name, current_turn, next_senate_turn, active_resolution_id,' +
    '  player_faction_id, difficulty, game_status, victory_type, winner_faction_id,' +
    '  updated_at' +
    ') VALUES (' +
    '  1, :sector_name, :current_turn, :next_senate_turn, :active_resolution_id,' +
    '  :player_faction_id, :difficulty, :game_status, :victory_type, :winner_faction_id,' +
    '  datetime(''now'')' +
    ');'
  );
  try
    Query.ParamByName('sector_name').AsString := AGameState.SectorName;
    Query.ParamByName('current_turn').AsInteger := AGameState.CurrentTurn;
    Query.ParamByName('next_senate_turn').AsInteger := AGameState.NextSenateTurn;
    Query.ParamByName('active_resolution_id').AsString := AGameState.ActiveResolutionID;
    Query.ParamByName('player_faction_id').AsString := AGameState.PlayerFactionID;
    Query.ParamByName('difficulty').AsString := AGameState.Difficulty;
    Query.ParamByName('game_status').AsString := AGameState.GameStatus;
    Query.ParamByName('victory_type').AsString := AGameState.VictoryType;
    Query.ParamByName('winner_faction_id').AsString := AGameState.WinnerFactionID;
    Query.ExecSQL;
  finally
    Query.Free;
  end;
end;

procedure TSaveLoadManager.SaveFactionsAndTechs(AGameState: TGameState);
var
  FacQuery, TechQuery: TSQLQuery;
  I, J: Integer;
  Fac: TFaction;
  Tech: TFactionTechState;
begin
  FacQuery := FDB.CreateQuery(
    'INSERT INTO factions (' +
    '  id, code, name, short_name, is_player, color_primary, color_secondary,' +
    '  ideology, personality, leader_title, leader_name, core_world_name,' +
    '  credits, alloy, research, command_capacity, command_used, leverage,' +
    '  senate_votes, active_tech_id, is_eliminated' +
    ') VALUES (' +
    '  :id, :code, :name, :short_name, :is_player, :color_primary, :color_secondary,' +
    '  :ideology, :personality, :leader_title, :leader_name, :core_world_name,' +
    '  :credits, :alloy, :research, :command_capacity, :command_used, :leverage,' +
    '  :senate_votes, :active_tech_id, :is_eliminated' +
    ');'
  );
  TechQuery := FDB.CreateQuery(
    'INSERT INTO faction_techs (' +
    '  faction_id, tech_id, status, progress_points, unlocked_turn' +
    ') VALUES (' +
    '  :faction_id, :tech_id, :status, :progress_points, :unlocked_turn' +
    ');'
  );
  try
    FacQuery.Prepare;
    TechQuery.Prepare;

    for I := 0 to AGameState.Factions.Count - 1 do
    begin
      Fac := AGameState.Factions[I];
      FacQuery.ParamByName('id').AsString := Fac.ID;
      FacQuery.ParamByName('code').AsString := Fac.Code;
      FacQuery.ParamByName('name').AsString := Fac.Name;
      FacQuery.ParamByName('short_name').AsString := Fac.ShortName;
      FacQuery.ParamByName('is_player').AsInteger := BoolToInt(Fac.IsPlayer);
      FacQuery.ParamByName('color_primary').AsString := Fac.ColorPrimary;
      FacQuery.ParamByName('color_secondary').AsString := Fac.ColorSecondary;
      FacQuery.ParamByName('ideology').AsString := Fac.Ideology;
      FacQuery.ParamByName('personality').AsString := Fac.Personality;
      FacQuery.ParamByName('leader_title').AsString := Fac.LeaderTitle;
      FacQuery.ParamByName('leader_name').AsString := Fac.LeaderName;
      FacQuery.ParamByName('core_world_name').AsString := Fac.CoreWorldName;
      FacQuery.ParamByName('credits').AsFloat := Fac.Credits;
      FacQuery.ParamByName('alloy').AsFloat := Fac.Alloy;
      FacQuery.ParamByName('research').AsFloat := Fac.Research;
      FacQuery.ParamByName('command_capacity').AsInteger := Fac.CommandCapacity;
      FacQuery.ParamByName('command_used').AsInteger := Fac.CommandUsed;
      FacQuery.ParamByName('leverage').AsInteger := Fac.Leverage;
      FacQuery.ParamByName('senate_votes').AsInteger := Fac.SenateVotes;
      FacQuery.ParamByName('active_tech_id').AsString := Fac.ActiveTechID;
      FacQuery.ParamByName('is_eliminated').AsInteger := BoolToInt(Fac.IsEliminated);
      FacQuery.ExecSQL;

      for J := 0 to Fac.TechStates.Count - 1 do
      begin
        Tech := Fac.TechStates[J];
        TechQuery.ParamByName('faction_id').AsString := Fac.ID;
        TechQuery.ParamByName('tech_id').AsString := Tech.TechID;
        TechQuery.ParamByName('status').AsString := Tech.Status;
        TechQuery.ParamByName('progress_points').AsFloat := Tech.ProgressPoints;
        TechQuery.ParamByName('unlocked_turn').AsInteger := Tech.UnlockedTurn;
        TechQuery.ExecSQL;
      end;
    end;
  finally
    TechQuery.Free;
    FacQuery.Free;
  end;
end;

procedure TSaveLoadManager.SaveStarSystemsAndLanes(AGameState: TGameState);
var
  SysQuery, LaneQuery: TSQLQuery;
  I: Integer;
  Sys: TStarSystem;
  Lane: TSubspaceLane;
begin
  SysQuery := FDB.CreateQuery(
    'INSERT INTO star_systems (' +
    '  id, name, star_class, planet_class, x, y, owner_faction_id, is_core_world,' +
    '  population_billions, base_credits, base_alloy, base_research, orbital_defense,' +
    '  has_anomaly, anomaly_type, anomaly_surveyed, has_nebula, active_directive_id,' +
    '  governor_id, computed_latency, is_explored_by_player' +
    ') VALUES (' +
    '  :id, :name, :star_class, :planet_class, :x, :y, :owner_faction_id, :is_core_world,' +
    '  :population_billions, :base_credits, :base_alloy, :base_research, :orbital_defense,' +
    '  :has_anomaly, :anomaly_type, :anomaly_surveyed, :has_nebula, :active_directive_id,' +
    '  :governor_id, :computed_latency, :is_explored_by_player' +
    ');'
  );
  LaneQuery := FDB.CreateQuery(
    'INSERT INTO subspace_lanes (' +
    '  from_system_id, to_system_id, latency_weight, is_disrupted' +
    ') VALUES (' +
    '  :from_system_id, :to_system_id, :latency_weight, :is_disrupted' +
    ');'
  );
  try
    SysQuery.Prepare;
    for I := 0 to AGameState.StarSystems.Count - 1 do
    begin
      Sys := AGameState.StarSystems[I];
      SysQuery.ParamByName('id').AsString := Sys.ID;
      SysQuery.ParamByName('name').AsString := Sys.Name;
      SysQuery.ParamByName('star_class').AsString := Sys.StarClass;
      SysQuery.ParamByName('planet_class').AsString := Sys.PlanetClass;
      SysQuery.ParamByName('x').AsFloat := Sys.X;
      SysQuery.ParamByName('y').AsFloat := Sys.Y;
      SysQuery.ParamByName('owner_faction_id').AsString := Sys.OwnerFactionID;
      SysQuery.ParamByName('is_core_world').AsInteger := BoolToInt(Sys.IsCoreWorld);
      SysQuery.ParamByName('population_billions').AsFloat := Sys.PopulationBillions;
      SysQuery.ParamByName('base_credits').AsFloat := Sys.BaseCredits;
      SysQuery.ParamByName('base_alloy').AsFloat := Sys.BaseAlloy;
      SysQuery.ParamByName('base_research').AsFloat := Sys.BaseResearch;
      SysQuery.ParamByName('orbital_defense').AsFloat := Sys.OrbitalDefense;
      SysQuery.ParamByName('has_anomaly').AsInteger := BoolToInt(Sys.HasAnomaly);
      SysQuery.ParamByName('anomaly_type').AsString := Sys.AnomalyType;
      SysQuery.ParamByName('anomaly_surveyed').AsInteger := BoolToInt(Sys.AnomalySurveyed);
      SysQuery.ParamByName('has_nebula').AsInteger := BoolToInt(Sys.HasNebula);
      SysQuery.ParamByName('active_directive_id').AsString := Sys.ActiveDirectiveID;
      SysQuery.ParamByName('governor_id').AsString := Sys.GovernorID;
      SysQuery.ParamByName('computed_latency').AsInteger := Sys.ComputedLatency;
      SysQuery.ParamByName('is_explored_by_player').AsInteger := BoolToInt(Sys.IsExploredByPlayer);
      SysQuery.ExecSQL;
    end;

    LaneQuery.Prepare;
    for I := 0 to AGameState.SubspaceLanes.Count - 1 do
    begin
      Lane := AGameState.SubspaceLanes[I];
      LaneQuery.ParamByName('from_system_id').AsString := Lane.FromSystemID;
      LaneQuery.ParamByName('to_system_id').AsString := Lane.ToSystemID;
      LaneQuery.ParamByName('latency_weight').AsInteger := Lane.LatencyWeight;
      LaneQuery.ParamByName('is_disrupted').AsInteger := BoolToInt(Lane.IsDisrupted);
      LaneQuery.ExecSQL;
      Lane.ID := Integer(FDB.GetLastInsertRowID);
    end;
  finally
    LaneQuery.Free;
    SysQuery.Free;
  end;
end;

procedure TSaveLoadManager.SaveRelayNodes(AGameState: TGameState);
var
  Query: TSQLQuery;
  I: Integer;
  Relay: TRelayNode;
begin
  Query := FDB.CreateQuery(
    'INSERT INTO relay_nodes (' +
    '  id, name, owner_faction_id, system_id, x, y, signal_radius,' +
    '  latency_reduction, integrity, status, maintenance_credits' +
    ') VALUES (' +
    '  :id, :name, :owner_faction_id, :system_id, :x, :y, :signal_radius,' +
    '  :latency_reduction, :integrity, :status, :maintenance_credits' +
    ');'
  );
  try
    Query.Prepare;
    for I := 0 to AGameState.RelayNodes.Count - 1 do
    begin
      Relay := AGameState.RelayNodes[I];
      Query.ParamByName('id').AsString := Relay.ID;
      Query.ParamByName('name').AsString := Relay.Name;
      Query.ParamByName('owner_faction_id').AsString := Relay.OwnerFactionID;
      Query.ParamByName('system_id').AsString := Relay.SystemID;
      Query.ParamByName('x').AsFloat := Relay.X;
      Query.ParamByName('y').AsFloat := Relay.Y;
      Query.ParamByName('signal_radius').AsFloat := Relay.SignalRadius;
      Query.ParamByName('latency_reduction').AsInteger := Relay.LatencyReduction;
      Query.ParamByName('integrity').AsFloat := Relay.Integrity;
      Query.ParamByName('status').AsString := Relay.Status;
      Query.ParamByName('maintenance_credits').AsFloat := Relay.MaintenanceCredits;
      Query.ExecSQL;
    end;
  finally
    Query.Free;
  end;
end;

procedure TSaveLoadManager.SaveGovernors(AGameState: TGameState);
var
  Query: TSQLQuery;
  I: Integer;
  Gov: TGovernor;
begin
  Query := FDB.CreateQuery(
    'INSERT INTO governors (' +
    '  id, name, faction_id, assigned_system_id, competence,' +
    '  ideology, loyalty, corruption, is_rebellious' +
    ') VALUES (' +
    '  :id, :name, :faction_id, :assigned_system_id, :competence,' +
    '  :ideology, :loyalty, :corruption, :is_rebellious' +
    ');'
  );
  try
    Query.Prepare;
    for I := 0 to AGameState.Governors.Count - 1 do
    begin
      Gov := AGameState.Governors[I];
      Query.ParamByName('id').AsString := Gov.ID;
      Query.ParamByName('name').AsString := Gov.Name;
      Query.ParamByName('faction_id').AsString := Gov.FactionID;
      Query.ParamByName('assigned_system_id').AsString := Gov.AssignedSystemID;
      Query.ParamByName('competence').AsInteger := Gov.Competence;
      Query.ParamByName('ideology').AsString := Gov.Ideology;
      Query.ParamByName('loyalty').AsFloat := Gov.Loyalty;
      Query.ParamByName('corruption').AsFloat := Gov.Corruption;
      Query.ParamByName('is_rebellious').AsInteger := BoolToInt(Gov.IsRebellious);
      Query.ExecSQL;
    end;
  finally
    Query.Free;
  end;
end;

procedure TSaveLoadManager.SaveBlueprints(AGameState: TGameState);
var
  Query: TSQLQuery;
  I: Integer;
  BP: TShipBlueprint;
begin
  Query := FDB.CreateQuery(
    'INSERT INTO ship_blueprints (' +
    '  id, faction_id, name, hull_id, is_active, cost_alloy, cost_credits,' +
    '  maintenance_credits, command_cost, build_turns, hull_hp, armor_hp,' +
    '  shield_hp, shield_regen, pd_rating, power_output, power_draw,' +
    '  thermal_load, thermal_cap, total_mass, total_thrust, evasion,' +
    '  sensor_range, latency_reduction, modules_json' +
    ') VALUES (' +
    '  :id, :faction_id, :name, :hull_id, :is_active, :cost_alloy, :cost_credits,' +
    '  :maintenance_credits, :command_cost, :build_turns, :hull_hp, :armor_hp,' +
    '  :shield_hp, :shield_regen, :pd_rating, :power_output, :power_draw,' +
    '  :thermal_load, :thermal_cap, :total_mass, :total_thrust, :evasion,' +
    '  :sensor_range, :latency_reduction, :modules_json' +
    ');'
  );
  try
    Query.Prepare;
    for I := 0 to AGameState.Blueprints.Count - 1 do
    begin
      BP := AGameState.Blueprints[I];
      Query.ParamByName('id').AsString := BP.ID;
      Query.ParamByName('faction_id').AsString := BP.FactionID;
      Query.ParamByName('name').AsString := BP.Name;
      Query.ParamByName('hull_id').AsString := BP.HullID;
      Query.ParamByName('is_active').AsInteger := BoolToInt(BP.IsActive);
      Query.ParamByName('cost_alloy').AsFloat := BP.CostAlloy;
      Query.ParamByName('cost_credits').AsFloat := BP.CostCredits;
      Query.ParamByName('maintenance_credits').AsFloat := BP.MaintenanceCredits;
      Query.ParamByName('command_cost').AsInteger := BP.CommandCost;
      Query.ParamByName('build_turns').AsInteger := BP.BuildTurns;
      Query.ParamByName('hull_hp').AsFloat := BP.HullHP;
      Query.ParamByName('armor_hp').AsFloat := BP.ArmorHP;
      Query.ParamByName('shield_hp').AsFloat := BP.ShieldHP;
      Query.ParamByName('shield_regen').AsFloat := BP.ShieldRegen;
      Query.ParamByName('pd_rating').AsFloat := BP.PDRating;
      Query.ParamByName('power_output').AsInteger := BP.PowerOutput;
      Query.ParamByName('power_draw').AsInteger := BP.PowerDraw;
      Query.ParamByName('thermal_load').AsInteger := BP.ThermalLoad;
      Query.ParamByName('thermal_cap').AsInteger := BP.ThermalCap;
      Query.ParamByName('total_mass').AsFloat := BP.TotalMass;
      Query.ParamByName('total_thrust').AsFloat := BP.TotalThrust;
      Query.ParamByName('evasion').AsFloat := BP.Evasion;
      Query.ParamByName('sensor_range').AsInteger := BP.SensorRange;
      Query.ParamByName('latency_reduction').AsInteger := BP.LatencyReduction;
      Query.ParamByName('modules_json').AsString := BP.ModulesToJSON;
      Query.ExecSQL;
    end;
  finally
    Query.Free;
  end;
end;

procedure TSaveLoadManager.SaveFleetsAndShips(AGameState: TGameState);
var
  FleetQuery, ShipQuery: TSQLQuery;
  I, J: Integer;
  Fleet: TFleet;
  ShipGrp: TFleetShipGroup;
begin
  FleetQuery := FDB.CreateQuery(
    'INSERT INTO fleets (' +
    '  id, name, owner_faction_id, current_system_id, target_system_id,' +
    '  eta_turns, doctrine, pending_target_system_id, order_latency_remaining' +
    ') VALUES (' +
    '  :id, :name, :owner_faction_id, :current_system_id, :target_system_id,' +
    '  :eta_turns, :doctrine, :pending_target_system_id, :order_latency_remaining' +
    ');'
  );
  ShipQuery := FDB.CreateQuery(
    'INSERT INTO fleet_ships (' +
    '  fleet_id, blueprint_id, ship_count, current_hp, current_shield' +
    ') VALUES (' +
    '  :fleet_id, :blueprint_id, :ship_count, :current_hp, :current_shield' +
    ');'
  );
  try
    FleetQuery.Prepare;
    ShipQuery.Prepare;

    for I := 0 to AGameState.Fleets.Count - 1 do
    begin
      Fleet := AGameState.Fleets[I];
      FleetQuery.ParamByName('id').AsString := Fleet.ID;
      FleetQuery.ParamByName('name').AsString := Fleet.Name;
      FleetQuery.ParamByName('owner_faction_id').AsString := Fleet.OwnerFactionID;
      FleetQuery.ParamByName('current_system_id').AsString := Fleet.CurrentSystemID;
      FleetQuery.ParamByName('target_system_id').AsString := Fleet.TargetSystemID;
      FleetQuery.ParamByName('eta_turns').AsInteger := Fleet.ETATurns;
      FleetQuery.ParamByName('doctrine').AsString := Fleet.Doctrine;
      FleetQuery.ParamByName('pending_target_system_id').AsString := Fleet.PendingTargetSystemID;
      FleetQuery.ParamByName('order_latency_remaining').AsInteger := Fleet.OrderLatencyRemaining;
      FleetQuery.ExecSQL;

      for J := 0 to Fleet.Ships.Count - 1 do
      begin
        ShipGrp := Fleet.Ships[J];
        if ShipGrp.IsDestroyed then
          Continue;
        ShipQuery.ParamByName('fleet_id').AsString := Fleet.ID;
        ShipQuery.ParamByName('blueprint_id').AsString := ShipGrp.BlueprintID;
        ShipQuery.ParamByName('ship_count').AsInteger := ShipGrp.ShipCount;
        ShipQuery.ParamByName('current_hp').AsFloat := ShipGrp.CurrentHP;
        ShipQuery.ParamByName('current_shield').AsFloat := ShipGrp.CurrentShield;
        ShipQuery.ExecSQL;
        ShipGrp.ID := Integer(FDB.GetLastInsertRowID);
      end;
    end;
  finally
    ShipQuery.Free;
    FleetQuery.Free;
  end;
end;

procedure TSaveLoadManager.SaveShipyardQueue(AGameState: TGameState);
var
  Query: TSQLQuery;
  I: Integer;
  Order: TShipyardOrder;
begin
  Query := FDB.CreateQuery(
    'INSERT INTO shipyard_queue (' +
    '  faction_id, system_id, blueprint_id, target_fleet_id, turns_remaining' +
    ') VALUES (' +
    '  :faction_id, :system_id, :blueprint_id, :target_fleet_id, :turns_remaining' +
    ');'
  );
  try
    Query.Prepare;
    for I := 0 to AGameState.ShipyardQueue.Count - 1 do
    begin
      Order := AGameState.ShipyardQueue[I];
      Query.ParamByName('faction_id').AsString := Order.FactionID;
      Query.ParamByName('system_id').AsString := Order.SystemID;
      Query.ParamByName('blueprint_id').AsString := Order.BlueprintID;
      Query.ParamByName('target_fleet_id').AsString := Order.TargetFleetID;
      Query.ParamByName('turns_remaining').AsInteger := Order.TurnsRemaining;
      Query.ExecSQL;
      Order.ID := Integer(FDB.GetLastInsertRowID);
    end;
  finally
    Query.Free;
  end;
end;

procedure TSaveLoadManager.SaveTelemetryReports(AGameState: TGameState);
var
  Query: TSQLQuery;
  I: Integer;
  Rep: TTelemetryReport;
begin
  Query := FDB.CreateQuery(
    'INSERT INTO telemetry_reports (' +
    '  id, faction_id, severity, category, title, body, system_id,' +
    '  turn_occurred, turn_arrival, is_read, is_archived' +
    ') VALUES (' +
    '  :id, :faction_id, :severity, :category, :title, :body, :system_id,' +
    '  :turn_occurred, :turn_arrival, :is_read, :is_archived' +
    ');'
  );
  try
    Query.Prepare;
    for I := 0 to AGameState.TelemetryReports.Count - 1 do
    begin
      Rep := AGameState.TelemetryReports[I];
      Query.ParamByName('id').AsString := Rep.ID;
      Query.ParamByName('faction_id').AsString := Rep.FactionID;
      Query.ParamByName('severity').AsString := Rep.Severity;
      Query.ParamByName('category').AsString := Rep.Category;
      Query.ParamByName('title').AsString := Rep.Title;
      Query.ParamByName('body').AsString := Rep.Body;
      Query.ParamByName('system_id').AsString := Rep.SystemID;
      Query.ParamByName('turn_occurred').AsInteger := Rep.TurnOccurred;
      Query.ParamByName('turn_arrival').AsInteger := Rep.TurnArrival;
      Query.ParamByName('is_read').AsInteger := BoolToInt(Rep.IsRead);
      Query.ParamByName('is_archived').AsInteger := BoolToInt(Rep.IsArchived);
      Query.ExecSQL;
    end;
  finally
    Query.Free;
  end;
end;

procedure TSaveLoadManager.SaveSenateResolutionsAndVotes(AGameState: TGameState);
var
  ResQuery, VoteQuery: TSQLQuery;
  I, J: Integer;
  Res: TSenateResolution;
  Vote: TSenateVote;
begin
  ResQuery := FDB.CreateQuery(
    'INSERT INTO senate_resolutions (' +
    '  id, code, title, description, category, status, proposed_turn,' +
    '  enacted_turn, expires_turn, votes_for, votes_against, effect_json' +
    ') VALUES (' +
    '  :id, :code, :title, :description, :category, :status, :proposed_turn,' +
    '  :enacted_turn, :expires_turn, :votes_for, :votes_against, :effect_json' +
    ');'
  );
  VoteQuery := FDB.CreateQuery(
    'INSERT INTO senate_votes (' +
    '  resolution_id, faction_id, vote_choice, leverage_committed' +
    ') VALUES (' +
    '  :resolution_id, :faction_id, :vote_choice, :leverage_committed' +
    ');'
  );
  try
    ResQuery.Prepare;
    VoteQuery.Prepare;

    for I := 0 to AGameState.Resolutions.Count - 1 do
    begin
      Res := AGameState.Resolutions[I];
      ResQuery.ParamByName('id').AsString := Res.ID;
      ResQuery.ParamByName('code').AsString := Res.Code;
      ResQuery.ParamByName('title').AsString := Res.Title;
      ResQuery.ParamByName('description').AsString := Res.Description;
      ResQuery.ParamByName('category').AsString := Res.Category;
      ResQuery.ParamByName('status').AsString := Res.Status;
      ResQuery.ParamByName('proposed_turn').AsInteger := Res.ProposedTurn;
      ResQuery.ParamByName('enacted_turn').AsInteger := Res.EnactedTurn;
      ResQuery.ParamByName('expires_turn').AsInteger := Res.ExpiresTurn;
      ResQuery.ParamByName('votes_for').AsInteger := Res.VotesFor;
      ResQuery.ParamByName('votes_against').AsInteger := Res.VotesAgainst;
      ResQuery.ParamByName('effect_json').AsString := Res.EffectJSON;
      ResQuery.ExecSQL;

      for J := 0 to Res.Votes.Count - 1 do
      begin
        Vote := Res.Votes[J];
        VoteQuery.ParamByName('resolution_id').AsString := Res.ID;
        VoteQuery.ParamByName('faction_id').AsString := Vote.FactionID;
        VoteQuery.ParamByName('vote_choice').AsString := Vote.VoteChoice;
        VoteQuery.ParamByName('leverage_committed').AsInteger := Vote.LeverageCommitted;
        VoteQuery.ExecSQL;
      end;
    end;
  finally
    VoteQuery.Free;
    ResQuery.Free;
  end;
end;

procedure TSaveLoadManager.SaveTurnHistory(AGameState: TGameState);
var
  Query: TSQLQuery;
  I: Integer;
  Entry: TTurnHistoryEntry;
begin
  Query := FDB.CreateQuery(
    'INSERT INTO turn_history (' +
    '  turn_number, faction_id, credits, alloy, research, leverage,' +
    '  systems_owned, fleet_power' +
    ') VALUES (' +
    '  :turn_number, :faction_id, :credits, :alloy, :research, :leverage,' +
    '  :systems_owned, :fleet_power' +
    ');'
  );
  try
    Query.Prepare;
    for I := 0 to AGameState.TurnHistory.Count - 1 do
    begin
      Entry := AGameState.TurnHistory[I];
      Query.ParamByName('turn_number').AsInteger := Entry.TurnNumber;
      Query.ParamByName('faction_id').AsString := Entry.FactionID;
      Query.ParamByName('credits').AsFloat := Entry.Credits;
      Query.ParamByName('alloy').AsFloat := Entry.Alloy;
      Query.ParamByName('research').AsFloat := Entry.Research;
      Query.ParamByName('leverage').AsInteger := Entry.Leverage;
      Query.ParamByName('systems_owned').AsInteger := Entry.SystemsOwned;
      Query.ParamByName('fleet_power').AsFloat := Entry.FleetPower;
      Query.ExecSQL;
      Entry.ID := Integer(FDB.GetLastInsertRowID);
    end;
  finally
    Query.Free;
  end;
end;

procedure TSaveLoadManager.LoadGameStateMeta(AGameState: TGameState);
var
  Query: TSQLQuery;
begin
  Query := FDB.CreateQuery(
    'SELECT sector_name, current_turn, next_senate_turn, active_resolution_id,' +
    '       player_faction_id, difficulty, game_status, victory_type, winner_faction_id ' +
    'FROM game_state WHERE id = 1;'
  );
  try
    Query.Open;
    if Query.EOF then
      raise Exception.Create('No saved game_state record found.');

    AGameState.SectorName := Query.FieldByName('sector_name').AsString;
    AGameState.CurrentTurn := Query.FieldByName('current_turn').AsInteger;
    AGameState.NextSenateTurn := Query.FieldByName('next_senate_turn').AsInteger;
    AGameState.ActiveResolutionID := Query.FieldByName('active_resolution_id').AsString;
    AGameState.PlayerFactionID := Query.FieldByName('player_faction_id').AsString;
    AGameState.Difficulty := Query.FieldByName('difficulty').AsString;
    AGameState.GameStatus := Query.FieldByName('game_status').AsString;
    AGameState.VictoryType := Query.FieldByName('victory_type').AsString;
    AGameState.WinnerFactionID := Query.FieldByName('winner_faction_id').AsString;
    Query.Close;
  finally
    Query.Free;
  end;
end;

procedure TSaveLoadManager.LoadFactionsAndTechs(AGameState: TGameState);
var
  FacQuery, TechQuery: TSQLQuery;
  Fac: TFaction;
  Tech: TFactionTechState;
begin
  AGameState.Factions.Clear;

  FacQuery := FDB.CreateQuery(
    'SELECT id, code, name, short_name, is_player, color_primary, color_secondary,' +
    '       ideology, personality, leader_title, leader_name, core_world_name,' +
    '       credits, alloy, research, command_capacity, command_used, leverage,' +
    '       senate_votes, active_tech_id, is_eliminated ' +
    'FROM factions ORDER BY is_player DESC, id ASC;'
  );
  TechQuery := FDB.CreateQuery(
    'SELECT faction_id, tech_id, status, progress_points, unlocked_turn ' +
    'FROM faction_techs;'
  );
  try
    FacQuery.Open;
    while not FacQuery.EOF do
    begin
      Fac := TFaction.Create;
      try
        Fac.ID := FacQuery.FieldByName('id').AsString;
        Fac.Code := FacQuery.FieldByName('code').AsString;
        Fac.Name := FacQuery.FieldByName('name').AsString;
        Fac.ShortName := FacQuery.FieldByName('short_name').AsString;
        Fac.IsPlayer := IntToBool(FacQuery.FieldByName('is_player').AsInteger);
        Fac.ColorPrimary := FacQuery.FieldByName('color_primary').AsString;
        Fac.ColorSecondary := FacQuery.FieldByName('color_secondary').AsString;
        Fac.Ideology := FacQuery.FieldByName('ideology').AsString;
        Fac.Personality := FacQuery.FieldByName('personality').AsString;
        Fac.LeaderTitle := FacQuery.FieldByName('leader_title').AsString;
        Fac.LeaderName := FacQuery.FieldByName('leader_name').AsString;
        Fac.CoreWorldName := FacQuery.FieldByName('core_world_name').AsString;
        Fac.Credits := FacQuery.FieldByName('credits').AsFloat;
        Fac.Alloy := FacQuery.FieldByName('alloy').AsFloat;
        Fac.Research := FacQuery.FieldByName('research').AsFloat;
        Fac.CommandCapacity := FacQuery.FieldByName('command_capacity').AsInteger;
        Fac.CommandUsed := FacQuery.FieldByName('command_used').AsInteger;
        Fac.Leverage := FacQuery.FieldByName('leverage').AsInteger;
        Fac.SenateVotes := FacQuery.FieldByName('senate_votes').AsInteger;
        Fac.ActiveTechID := FacQuery.FieldByName('active_tech_id').AsString;
        Fac.IsEliminated := IntToBool(FacQuery.FieldByName('is_eliminated').AsInteger);
        AGameState.Factions.Add(Fac);
      except
        Fac.Free;
        raise;
      end;
      FacQuery.Next;
    end;
    FacQuery.Close;

    TechQuery.Open;
    while not TechQuery.EOF do
    begin
      Fac := FindFactionByID(AGameState.Factions,
        TechQuery.FieldByName('faction_id').AsString);
      if Fac <> nil then
      begin
        Tech := Fac.EnsureTechState(TechQuery.FieldByName('tech_id').AsString);
        if Tech <> nil then
        begin
          Tech.Status := TechQuery.FieldByName('status').AsString;
          Tech.ProgressPoints := TechQuery.FieldByName('progress_points').AsFloat;
          Tech.UnlockedTurn := TechQuery.FieldByName('unlocked_turn').AsInteger;
        end;
      end;
      TechQuery.Next;
    end;
    TechQuery.Close;
  finally
    TechQuery.Free;
    FacQuery.Free;
  end;
end;

procedure TSaveLoadManager.HydrateFactionStaticMetadata(AGameState: TGameState;
  const AConfigDir: string);
var
  Loader: TJsonLoader;
  TemplateFactions: TFactionList;
  FacPath: string;
  I: Integer;
  SavedFac, TplFac: TFaction;
begin
  if AConfigDir = '' then
    Exit;

  FacPath := IncludeTrailingPathDelimiter(AConfigDir) + FILE_FACTIONS_JSON;
  if not FileExists(FacPath) then
    Exit;

  Loader := TJsonLoader.Create;
  TemplateFactions := TFactionList.Create(True);
  try
    if Loader.LoadFactions(FacPath, TemplateFactions) then
    begin
      for I := 0 to AGameState.Factions.Count - 1 do
      begin
        SavedFac := AGameState.Factions[I];
        TplFac := FindFactionByID(TemplateFactions, SavedFac.ID);
        if TplFac <> nil then
        begin
          SavedFac.Description := TplFac.Description;
          SavedFac.Modifiers := TplFac.Modifiers;
          SavedFac.AIProfile := TplFac.AIProfile;
          SavedFac.StartingTechs.Assign(TplFac.StartingTechs);
        end;
      end;
    end;
  finally
    TemplateFactions.Free;
    Loader.Free;
  end;
end;

procedure TSaveLoadManager.LoadStarSystemsAndLanes(AGameState: TGameState);
var
  SysQuery, LaneQuery: TSQLQuery;
  Sys: TStarSystem;
  Lane: TSubspaceLane;
  OrbDef: Double;
begin
  AGameState.StarSystems.Clear;
  AGameState.SubspaceLanes.Clear;

  SysQuery := FDB.CreateQuery(
    'SELECT id, name, star_class, planet_class, x, y, owner_faction_id, is_core_world,' +
    '       population_billions, base_credits, base_alloy, base_research, orbital_defense,' +
    '       has_anomaly, anomaly_type, anomaly_surveyed, has_nebula, active_directive_id,' +
    '       governor_id, computed_latency, is_explored_by_player ' +
    'FROM star_systems ORDER BY id ASC;'
  );
  LaneQuery := FDB.CreateQuery(
    'SELECT id, from_system_id, to_system_id, latency_weight, is_disrupted ' +
    'FROM subspace_lanes ORDER BY id ASC;'
  );
  try
    SysQuery.Open;
    while not SysQuery.EOF do
    begin
      Sys := TStarSystem.Create;
      try
        Sys.ID := SysQuery.FieldByName('id').AsString;
        Sys.Name := SysQuery.FieldByName('name').AsString;
        Sys.StarClass := SysQuery.FieldByName('star_class').AsString;
        Sys.PlanetClass := SysQuery.FieldByName('planet_class').AsString;
        Sys.X := SysQuery.FieldByName('x').AsFloat;
        Sys.Y := SysQuery.FieldByName('y').AsFloat;
        Sys.OwnerFactionID := SysQuery.FieldByName('owner_faction_id').AsString;
        Sys.IsCoreWorld := IntToBool(SysQuery.FieldByName('is_core_world').AsInteger);
        Sys.PopulationBillions := SysQuery.FieldByName('population_billions').AsFloat;
        Sys.BaseCredits := SysQuery.FieldByName('base_credits').AsFloat;
        Sys.BaseAlloy := SysQuery.FieldByName('base_alloy').AsFloat;
        Sys.BaseResearch := SysQuery.FieldByName('base_research').AsFloat;
        OrbDef := SysQuery.FieldByName('orbital_defense').AsFloat;
        Sys.MaxOrbitalDefense := OrbDef;
        Sys.OrbitalDefense := OrbDef;
        Sys.HasAnomaly := IntToBool(SysQuery.FieldByName('has_anomaly').AsInteger);
        Sys.AnomalyType := SysQuery.FieldByName('anomaly_type').AsString;
        Sys.AnomalySurveyed := IntToBool(SysQuery.FieldByName('anomaly_surveyed').AsInteger);
        Sys.HasNebula := IntToBool(SysQuery.FieldByName('has_nebula').AsInteger);
        Sys.ActiveDirectiveID := SysQuery.FieldByName('active_directive_id').AsString;
        Sys.GovernorID := SysQuery.FieldByName('governor_id').AsString;
        Sys.ComputedLatency := SysQuery.FieldByName('computed_latency').AsInteger;
        Sys.IsExploredByPlayer := IntToBool(SysQuery.FieldByName('is_explored_by_player').AsInteger);
        AGameState.StarSystems.Add(Sys);
      except
        Sys.Free;
        raise;
      end;
      SysQuery.Next;
    end;
    SysQuery.Close;

    LaneQuery.Open;
    while not LaneQuery.EOF do
    begin
      Lane := TSubspaceLane.Create(
        LaneQuery.FieldByName('id').AsInteger,
        LaneQuery.FieldByName('from_system_id').AsString,
        LaneQuery.FieldByName('to_system_id').AsString,
        LaneQuery.FieldByName('latency_weight').AsInteger,
        IntToBool(LaneQuery.FieldByName('is_disrupted').AsInteger)
      );
      AGameState.SubspaceLanes.Add(Lane);
      LaneQuery.Next;
    end;
    LaneQuery.Close;

    LinkSystemAdjacency(AGameState);
  finally
    LaneQuery.Free;
    SysQuery.Free;
  end;
end;

procedure TSaveLoadManager.LoadRelayNodes(AGameState: TGameState);
var
  Query: TSQLQuery;
  Relay: TRelayNode;
  OwnerFac: TFaction;
begin
  AGameState.RelayNodes.Clear;

  Query := FDB.CreateQuery(
    'SELECT id, name, owner_faction_id, system_id, x, y, signal_radius,' +
    '       latency_reduction, integrity, status, maintenance_credits ' +
    'FROM relay_nodes ORDER BY id ASC;'
  );
  try
    Query.Open;
    while not Query.EOF do
    begin
      Relay := TRelayNode.Create;
      try
        Relay.ID := Query.FieldByName('id').AsString;
        Relay.Name := Query.FieldByName('name').AsString;
        Relay.OwnerFactionID := Query.FieldByName('owner_faction_id').AsString;
        Relay.SystemID := Query.FieldByName('system_id').AsString;
        Relay.X := Query.FieldByName('x').AsFloat;
        Relay.Y := Query.FieldByName('y').AsFloat;
        Relay.SignalRadius := Query.FieldByName('signal_radius').AsFloat;
        Relay.LatencyReduction := Query.FieldByName('latency_reduction').AsInteger;
        Relay.Integrity := Query.FieldByName('integrity').AsFloat;
        Relay.Status := Query.FieldByName('status').AsString;
        Relay.MaintenanceCredits := Query.FieldByName('maintenance_credits').AsFloat;

        OwnerFac := FindFactionByID(AGameState.Factions, Relay.OwnerFactionID);
        if OwnerFac <> nil then
          Relay.IsQuantum := OwnerFac.HasQuantumRelayTech;

        AGameState.RelayNodes.Add(Relay);
      except
        Relay.Free;
        raise;
      end;
      Query.Next;
    end;
    Query.Close;
  finally
    Query.Free;
  end;
end;

procedure TSaveLoadManager.LoadGovernors(AGameState: TGameState);
var
  Query: TSQLQuery;
  Gov: TGovernor;
begin
  AGameState.Governors.Clear;

  Query := FDB.CreateQuery(
    'SELECT id, name, faction_id, assigned_system_id, competence,' +
    '       ideology, loyalty, corruption, is_rebellious ' +
    'FROM governors ORDER BY id ASC;'
  );
  try
    Query.Open;
    while not Query.EOF do
    begin
      Gov := TGovernor.Create;
      try
        Gov.ID := Query.FieldByName('id').AsString;
        Gov.Name := Query.FieldByName('name').AsString;
        Gov.FactionID := Query.FieldByName('faction_id').AsString;
        Gov.AssignedSystemID := Query.FieldByName('assigned_system_id').AsString;
        Gov.Competence := Query.FieldByName('competence').AsInteger;
        Gov.Ideology := Query.FieldByName('ideology').AsString;
        Gov.Loyalty := Query.FieldByName('loyalty').AsFloat;
        Gov.Corruption := Query.FieldByName('corruption').AsFloat;
        Gov.IsRebellious := IntToBool(Query.FieldByName('is_rebellious').AsInteger);
        AGameState.Governors.Add(Gov);
      except
        Gov.Free;
        raise;
      end;
      Query.Next;
    end;
    Query.Close;
  finally
    Query.Free;
  end;
end;

procedure TSaveLoadManager.LoadBlueprints(AGameState: TGameState);
var
  Query: TSQLQuery;
  BP: TShipBlueprint;
  HullDef: THullDef;
begin
  AGameState.Blueprints.Clear;

  Query := FDB.CreateQuery(
    'SELECT id, faction_id, name, hull_id, is_active, cost_alloy, cost_credits,' +
    '       maintenance_credits, command_cost, build_turns, hull_hp, armor_hp,' +
    '       shield_hp, shield_regen, pd_rating, power_output, power_draw,' +
    '       thermal_load, thermal_cap, total_mass, total_thrust, evasion,' +
    '       sensor_range, latency_reduction, modules_json ' +
    'FROM ship_blueprints ORDER BY id ASC;'
  );
  try
    Query.Open;
    while not Query.EOF do
    begin
      BP := TShipBlueprint.Create;
      try
        BP.ID := Query.FieldByName('id').AsString;
        BP.FactionID := Query.FieldByName('faction_id').AsString;
        BP.Name := Query.FieldByName('name').AsString;
        BP.HullID := Query.FieldByName('hull_id').AsString;
        BP.IsActive := IntToBool(Query.FieldByName('is_active').AsInteger);
        BP.CostAlloy := Query.FieldByName('cost_alloy').AsFloat;
        BP.CostCredits := Query.FieldByName('cost_credits').AsFloat;
        BP.MaintenanceCredits := Query.FieldByName('maintenance_credits').AsFloat;
        BP.CommandCost := Query.FieldByName('command_cost').AsInteger;
        BP.BuildTurns := Query.FieldByName('build_turns').AsInteger;
        BP.HullHP := Query.FieldByName('hull_hp').AsFloat;
        BP.ArmorHP := Query.FieldByName('armor_hp').AsFloat;
        BP.ShieldHP := Query.FieldByName('shield_hp').AsFloat;
        BP.ShieldRegen := Query.FieldByName('shield_regen').AsFloat;
        BP.PDRating := Query.FieldByName('pd_rating').AsFloat;
        BP.PowerOutput := Query.FieldByName('power_output').AsInteger;
        BP.PowerDraw := Query.FieldByName('power_draw').AsInteger;
        BP.ThermalLoad := Query.FieldByName('thermal_load').AsInteger;
        BP.ThermalCap := Query.FieldByName('thermal_cap').AsInteger;
        BP.TotalMass := Query.FieldByName('total_mass').AsFloat;
        BP.TotalThrust := Query.FieldByName('total_thrust').AsFloat;
        BP.Evasion := Query.FieldByName('evasion').AsFloat;
        BP.SensorRange := Query.FieldByName('sensor_range').AsInteger;
        BP.LatencyReduction := Query.FieldByName('latency_reduction').AsInteger;
        BP.LoadModulesFromJSON(Query.FieldByName('modules_json').AsString);

        HullDef := FindHullDefByID(AGameState.Hulls, BP.HullID);
        if (HullDef <> nil) and (AGameState.Components.Count > 0) then
          BP.RecalculateStats(HullDef, AGameState.Components);

        AGameState.Blueprints.Add(BP);
      except
        BP.Free;
        raise;
      end;
      Query.Next;
    end;
    Query.Close;
  finally
    Query.Free;
  end;
end;

procedure TSaveLoadManager.LoadFleetsAndShips(AGameState: TGameState);
var
  FleetQuery, ShipQuery: TSQLQuery;
  Fleet: TFleet;
  ShipGrp: TFleetShipGroup;
begin
  AGameState.Fleets.Clear;

  FleetQuery := FDB.CreateQuery(
    'SELECT id, name, owner_faction_id, current_system_id, target_system_id,' +
    '       eta_turns, doctrine, pending_target_system_id, order_latency_remaining ' +
    'FROM fleets ORDER BY id ASC;'
  );
  ShipQuery := FDB.CreateQuery(
    'SELECT id, fleet_id, blueprint_id, ship_count, current_hp, current_shield ' +
    'FROM fleet_ships ORDER BY id ASC;'
  );
  try
    FleetQuery.Open;
    while not FleetQuery.EOF do
    begin
      Fleet := TFleet.Create;
      try
        Fleet.ID := FleetQuery.FieldByName('id').AsString;
        Fleet.Name := FleetQuery.FieldByName('name').AsString;
        Fleet.OwnerFactionID := FleetQuery.FieldByName('owner_faction_id').AsString;
        Fleet.CurrentSystemID := FleetQuery.FieldByName('current_system_id').AsString;
        Fleet.TargetSystemID := FleetQuery.FieldByName('target_system_id').AsString;
        Fleet.ETATurns := FleetQuery.FieldByName('eta_turns').AsInteger;
        Fleet.Doctrine := FleetQuery.FieldByName('doctrine').AsString;
        Fleet.PendingTargetSystemID := FleetQuery.FieldByName('pending_target_system_id').AsString;
        Fleet.OrderLatencyRemaining := FleetQuery.FieldByName('order_latency_remaining').AsInteger;
        AGameState.Fleets.Add(Fleet);
      except
        Fleet.Free;
        raise;
      end;
      FleetQuery.Next;
    end;
    FleetQuery.Close;

    ShipQuery.Open;
    while not ShipQuery.EOF do
    begin
      Fleet := FindFleetByID(AGameState.Fleets,
        ShipQuery.FieldByName('fleet_id').AsString);
      if Fleet <> nil then
      begin
        ShipGrp := TFleetShipGroup.Create(
          ShipQuery.FieldByName('blueprint_id').AsString,
          ShipQuery.FieldByName('ship_count').AsInteger,
          ShipQuery.FieldByName('current_hp').AsFloat,
          ShipQuery.FieldByName('current_shield').AsFloat
        );
        ShipGrp.ID := ShipQuery.FieldByName('id').AsInteger;
        Fleet.Ships.Add(ShipGrp);
      end;
      ShipQuery.Next;
    end;
    ShipQuery.Close;

    SyncFleetVisualPositions(AGameState);
  finally
    ShipQuery.Free;
    FleetQuery.Free;
  end;
end;

procedure TSaveLoadManager.LoadShipyardQueue(AGameState: TGameState);
var
  Query: TSQLQuery;
  Order: TShipyardOrder;
begin
  AGameState.ShipyardQueue.Clear;

  Query := FDB.CreateQuery(
    'SELECT id, faction_id, system_id, blueprint_id, target_fleet_id, turns_remaining ' +
    'FROM shipyard_queue ORDER BY id ASC;'
  );
  try
    Query.Open;
    while not Query.EOF do
    begin
      Order := TShipyardOrder.Create;
      try
        Order.ID := Query.FieldByName('id').AsInteger;
        Order.FactionID := Query.FieldByName('faction_id').AsString;
        Order.SystemID := Query.FieldByName('system_id').AsString;
        Order.BlueprintID := Query.FieldByName('blueprint_id').AsString;
        Order.TargetFleetID := Query.FieldByName('target_fleet_id').AsString;
        Order.TurnsRemaining := Query.FieldByName('turns_remaining').AsInteger;
        AGameState.ShipyardQueue.Add(Order);
      except
        Order.Free;
        raise;
      end;
      Query.Next;
    end;
    Query.Close;
  finally
    Query.Free;
  end;
end;

procedure TSaveLoadManager.LoadTelemetryReports(AGameState: TGameState);
var
  Query: TSQLQuery;
  Rep: TTelemetryReport;
begin
  AGameState.TelemetryReports.Clear;

  Query := FDB.CreateQuery(
    'SELECT id, faction_id, severity, category, title, body, system_id,' +
    '       turn_occurred, turn_arrival, is_read, is_archived ' +
    'FROM telemetry_reports ORDER BY turn_arrival DESC, turn_occurred DESC, id ASC;'
  );
  try
    Query.Open;
    while not Query.EOF do
    begin
      Rep := TTelemetryReport.Create;
      try
        Rep.ID := Query.FieldByName('id').AsString;
        Rep.FactionID := Query.FieldByName('faction_id').AsString;
        Rep.Severity := Query.FieldByName('severity').AsString;
        Rep.Category := Query.FieldByName('category').AsString;
        Rep.Title := Query.FieldByName('title').AsString;
        Rep.Body := Query.FieldByName('body').AsString;
        Rep.SystemID := Query.FieldByName('system_id').AsString;
        Rep.TurnOccurred := Query.FieldByName('turn_occurred').AsInteger;
        Rep.TurnArrival := Query.FieldByName('turn_arrival').AsInteger;
        Rep.IsRead := IntToBool(Query.FieldByName('is_read').AsInteger);
        Rep.IsArchived := IntToBool(Query.FieldByName('is_archived').AsInteger);
        AGameState.TelemetryReports.Add(Rep);
      except
        Rep.Free;
        raise;
      end;
      Query.Next;
    end;
    Query.Close;
  finally
    Query.Free;
  end;
end;

procedure TSaveLoadManager.LoadSenateResolutionsAndVotes(AGameState: TGameState);
var
  ResQuery, VoteQuery: TSQLQuery;
  Res: TSenateResolution;
begin
  AGameState.Resolutions.Clear;

  ResQuery := FDB.CreateQuery(
    'SELECT id, code, title, description, category, status, proposed_turn,' +
    '       enacted_turn, expires_turn, votes_for, votes_against, effect_json ' +
    'FROM senate_resolutions ORDER BY id ASC;'
  );
  VoteQuery := FDB.CreateQuery(
    'SELECT resolution_id, faction_id, vote_choice, leverage_committed ' +
    'FROM senate_votes;'
  );
  try
    ResQuery.Open;
    while not ResQuery.EOF do
    begin
      Res := TSenateResolution.Create;
      try
        Res.ID := ResQuery.FieldByName('id').AsString;
        Res.Code := ResQuery.FieldByName('code').AsString;
        Res.Title := ResQuery.FieldByName('title').AsString;
        Res.Description := ResQuery.FieldByName('description').AsString;
        Res.Category := ResQuery.FieldByName('category').AsString;
        Res.Status := ResQuery.FieldByName('status').AsString;
        Res.ProposedTurn := ResQuery.FieldByName('proposed_turn').AsInteger;
        Res.EnactedTurn := ResQuery.FieldByName('enacted_turn').AsInteger;
        Res.ExpiresTurn := ResQuery.FieldByName('expires_turn').AsInteger;
        Res.VotesFor := ResQuery.FieldByName('votes_for').AsInteger;
        Res.VotesAgainst := ResQuery.FieldByName('votes_against').AsInteger;
        Res.EffectJSON := ResQuery.FieldByName('effect_json').AsString;
        AGameState.Resolutions.Add(Res);
      except
        Res.Free;
        raise;
      end;
      ResQuery.Next;
    end;
    ResQuery.Close;

    VoteQuery.Open;
    while not VoteQuery.EOF do
    begin
      Res := FindResolutionByID(AGameState.Resolutions,
        VoteQuery.FieldByName('resolution_id').AsString);
      if Res <> nil then
      begin
        Res.SetVote(
          VoteQuery.FieldByName('faction_id').AsString,
          VoteQuery.FieldByName('vote_choice').AsString,
          VoteQuery.FieldByName('leverage_committed').AsInteger
        );
      end;
      VoteQuery.Next;
    end;
    VoteQuery.Close;
  finally
    VoteQuery.Free;
    ResQuery.Free;
  end;
end;

procedure TSaveLoadManager.LoadTurnHistory(AGameState: TGameState);
var
  Query: TSQLQuery;
  Entry: TTurnHistoryEntry;
begin
  AGameState.TurnHistory.Clear;

  Query := FDB.CreateQuery(
    'SELECT id, turn_number, faction_id, credits, alloy, research, leverage,' +
    '       systems_owned, fleet_power ' +
    'FROM turn_history ORDER BY turn_number ASC, id ASC;'
  );
  try
    Query.Open;
    while not Query.EOF do
    begin
      Entry := TTurnHistoryEntry.Create;
      try
        Entry.ID := Query.FieldByName('id').AsInteger;
        Entry.TurnNumber := Query.FieldByName('turn_number').AsInteger;
        Entry.FactionID := Query.FieldByName('faction_id').AsString;
        Entry.Credits := Query.FieldByName('credits').AsFloat;
        Entry.Alloy := Query.FieldByName('alloy').AsFloat;
        Entry.Research := Query.FieldByName('research').AsFloat;
        Entry.Leverage := Query.FieldByName('leverage').AsInteger;
        Entry.SystemsOwned := Query.FieldByName('systems_owned').AsInteger;
        Entry.FleetPower := Query.FieldByName('fleet_power').AsFloat;
        AGameState.TurnHistory.Add(Entry);
      except
        Entry.Free;
        raise;
      end;
      Query.Next;
    end;
    Query.Close;
  finally
    Query.Free;
  end;
end;

procedure TSaveLoadManager.LinkSystemAdjacency(AGameState: TGameState);
var
  I: Integer;
  Lane: TSubspaceLane;
  SysA, SysB: TStarSystem;
begin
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

procedure TSaveLoadManager.SyncFleetVisualPositions(AGameState: TGameState);
var
  I: Integer;
  Fleet: TFleet;
  Sys: TStarSystem;
begin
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

function TSaveLoadManager.CountFactionSystems(AGameState: TGameState;
  const AFactionID: string): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to AGameState.StarSystems.Count - 1 do
    if AGameState.StarSystems[I].IsOwnedBy(AFactionID) then
      Inc(Result);
end;

function TSaveLoadManager.SumFactionFleetPower(AGameState: TGameState;
  const AFactionID: string): Double;
var
  I: Integer;
begin
  Result := 0.0;
  for I := 0 to AGameState.Fleets.Count - 1 do
    if AGameState.Fleets[I].IsOwnedBy(AFactionID) then
      Result := Result + AGameState.Fleets[I].GetTotalCombatPower(AGameState.Blueprints);
end;

function TSaveLoadManager.SaveGame(AGameState: TGameState): Boolean;
begin
  Result := False;
  if not CheckReady(AGameState) then
    Exit;

  if not FDB.BeginTransaction then
  begin
    FLastError := 'Failed to start save transaction: ' + FDB.LastError;
    Exit;
  end;

  try
    if not FDB.ClearAllGameData then
      raise Exception.Create(FDB.LastError);

    SaveGameStateMeta(AGameState);
    SaveFactionsAndTechs(AGameState);
    SaveStarSystemsAndLanes(AGameState);
    SaveRelayNodes(AGameState);
    SaveGovernors(AGameState);
    SaveBlueprints(AGameState);
    SaveFleetsAndShips(AGameState);
    SaveShipyardQueue(AGameState);
    SaveTelemetryReports(AGameState);
    SaveSenateResolutionsAndVotes(AGameState);
    SaveTurnHistory(AGameState);

    if not FDB.CommitTransaction then
    begin
      FLastError := 'Failed to commit save transaction: ' + FDB.LastError;
      Exit(False);
    end;

    Result := True;
  except
    on E: Exception do
    begin
      FDB.RollbackTransaction;
      FLastError := 'SaveGame failed: ' + E.Message;
      Result := False;
    end;
  end;
end;

function TSaveLoadManager.LoadGame(AGameState: TGameState;
  const AConfigDir: string): Boolean;
var
  Loader: TJsonLoader;
begin
  Result := False;
  if not CheckReady(AGameState) then
    Exit;

  if not FDB.HasSavedGame then
  begin
    FLastError := 'No saved campaign exists in database.';
    Exit;
  end;

  try
    if AConfigDir <> '' then
    begin
      Loader := TJsonLoader.Create;
      try
        if not Loader.LoadAllStaticData(AConfigDir, AGameState) then
        begin
          FLastError := 'Failed loading static config data: ' + Loader.LastError;
          Exit(False);
        end;
      finally
        Loader.Free;
      end;
    end;

    LoadGameStateMeta(AGameState);
    LoadFactionsAndTechs(AGameState);
    HydrateFactionStaticMetadata(AGameState, AConfigDir);
    LoadStarSystemsAndLanes(AGameState);
    LoadRelayNodes(AGameState);
    LoadGovernors(AGameState);
    LoadBlueprints(AGameState);
    LoadFleetsAndShips(AGameState);
    LoadShipyardQueue(AGameState);
    LoadTelemetryReports(AGameState);
    LoadSenateResolutionsAndVotes(AGameState);
    LoadTurnHistory(AGameState);

    Result := True;
  except
    on E: Exception do
    begin
      FLastError := 'LoadGame failed: ' + E.Message;
      Result := False;
    end;
  end;
end;

function TSaveLoadManager.AppendTurnHistory(AGameState: TGameState): Boolean;
var
  I: Integer;
  Fac: TFaction;
  Entry: TTurnHistoryEntry;
  Query: TSQLQuery;
  StartedLocalTx: Boolean;
begin
  Result := False;
  if not CheckReady(AGameState) then
    Exit;

  StartedLocalTx := False;
  Query := FDB.CreateQuery(
    'INSERT INTO turn_history (' +
    '  turn_number, faction_id, credits, alloy, research, leverage,' +
    '  systems_owned, fleet_power' +
    ') VALUES (' +
    '  :turn_number, :faction_id, :credits, :alloy, :research, :leverage,' +
    '  :systems_owned, :fleet_power' +
    ');'
  );
  try
    try
      if not FDB.InTransaction then
      begin
        if not FDB.BeginTransaction then
        begin
          FLastError := 'Failed to start history transaction: ' + FDB.LastError;
          Exit(False);
        end;
        StartedLocalTx := True;
      end;

      Query.Prepare;
      for I := 0 to AGameState.Factions.Count - 1 do
      begin
        Fac := AGameState.Factions[I];
        Entry := TTurnHistoryEntry.Create;
        Entry.TurnNumber := AGameState.CurrentTurn;
        Entry.FactionID := Fac.ID;
        Entry.Credits := Fac.Credits;
        Entry.Alloy := Fac.Alloy;
        Entry.Research := Fac.Research;
        Entry.Leverage := Fac.Leverage;
        Entry.SystemsOwned := CountFactionSystems(AGameState, Fac.ID);
        Entry.FleetPower := SumFactionFleetPower(AGameState, Fac.ID);

        Query.ParamByName('turn_number').AsInteger := Entry.TurnNumber;
        Query.ParamByName('faction_id').AsString := Entry.FactionID;
        Query.ParamByName('credits').AsFloat := Entry.Credits;
        Query.ParamByName('alloy').AsFloat := Entry.Alloy;
        Query.ParamByName('research').AsFloat := Entry.Research;
        Query.ParamByName('leverage').AsInteger := Entry.Leverage;
        Query.ParamByName('systems_owned').AsInteger := Entry.SystemsOwned;
        Query.ParamByName('fleet_power').AsFloat := Entry.FleetPower;
        Query.ExecSQL;

        Entry.ID := Integer(FDB.GetLastInsertRowID);
        AGameState.TurnHistory.Add(Entry);
      end;

      if StartedLocalTx then
      begin
        if not FDB.CommitTransaction then
        begin
          FLastError := 'Failed to commit turn history: ' + FDB.LastError;
          Exit(False);
        end;
      end;

      Result := True;
    except
      on E: Exception do
      begin
        if StartedLocalTx then
          FDB.RollbackTransaction;
        FLastError := 'AppendTurnHistory failed: ' + E.Message;
        Result := False;
      end;
    end;
  finally
    Query.Free;
  end;
end;

function TSaveLoadManager.SaveTurnSnapshot(AGameState: TGameState): Boolean;
var
  I: Integer;
  Fac: TFaction;
  Entry: TTurnHistoryEntry;
  HasTurnEntry: Boolean;
begin
  Result := False;
  if not CheckReady(AGameState) then
    Exit;

  HasTurnEntry := False;
  for I := AGameState.TurnHistory.Count - 1 downto 0 do
  begin
    if AGameState.TurnHistory[I].TurnNumber = AGameState.CurrentTurn then
    begin
      HasTurnEntry := True;
      Break;
    end;
  end;

  if not HasTurnEntry then
  begin
    for I := 0 to AGameState.Factions.Count - 1 do
    begin
      Fac := AGameState.Factions[I];
      Entry := TTurnHistoryEntry.Create;
      Entry.TurnNumber := AGameState.CurrentTurn;
      Entry.FactionID := Fac.ID;
      Entry.Credits := Fac.Credits;
      Entry.Alloy := Fac.Alloy;
      Entry.Research := Fac.Research;
      Entry.Leverage := Fac.Leverage;
      Entry.SystemsOwned := CountFactionSystems(AGameState, Fac.ID);
      Entry.FleetPower := SumFactionFleetPower(AGameState, Fac.ID);
      AGameState.TurnHistory.Add(Entry);
    end;
  end;

  Result := SaveGame(AGameState);
end;

function TSaveLoadManager.HasSavedGame: Boolean;
begin
  Result := (FDB <> nil) and FDB.Connected and FDB.HasSavedGame;
end;

function TSaveLoadManager.GetSaveSummary(out ASectorName: string;
  out ACurrentTurn: Integer; out ADifficulty, AGameStatus,
  AUpdatedAt: string): Boolean;
var
  Query: TSQLQuery;
begin
  Result := False;
  ASectorName := '';
  ACurrentTurn := 0;
  ADifficulty := '';
  AGameStatus := '';
  AUpdatedAt := '';
  FLastError := '';

  if not HasSavedGame then
    Exit;

  Query := FDB.CreateQuery(
    'SELECT sector_name, current_turn, difficulty, game_status, updated_at ' +
    'FROM game_state WHERE id = 1;'
  );
  try
    try
      Query.Open;
      if not Query.EOF then
      begin
        ASectorName := Query.FieldByName('sector_name').AsString;
        ACurrentTurn := Query.FieldByName('current_turn').AsInteger;
        ADifficulty := Query.FieldByName('difficulty').AsString;
        AGameStatus := Query.FieldByName('game_status').AsString;
        AUpdatedAt := Query.FieldByName('updated_at').AsString;
        Result := True;
      end;
      Query.Close;
    except
      on E: Exception do
      begin
        FLastError := 'GetSaveSummary failed: ' + E.Message;
        Result := False;
      end;
    end;
  finally
    Query.Free;
  end;
end;

function TSaveLoadManager.DeleteSavedGame: Boolean;
begin
  Result := False;
  FLastError := '';

  if (FDB = nil) or (not FDB.Connected) then
  begin
    FLastError := 'Database is not connected.';
    Exit;
  end;

  Result := FDB.ClearAllGameData;
  if not Result then
    FLastError := FDB.LastError;
end;

end.
