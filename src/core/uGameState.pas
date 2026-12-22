unit uGameState;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils,
  uConstants, uTypes,
  uStarSystem, uRelayNode, uGovernor, uShipBlueprint,
  uFleet, uFaction, uTelemetryReport, uSenateResolution;

type
  { TGameState }

  TGameState = class
  private
    FSectorName: string;
    FCurrentTurn: Integer;
    FNextSenateTurn: Integer;
    FActiveResolutionID: string;
    FPlayerFactionID: string;
    FDifficulty: string;
    FGameStatus: string;
    FVictoryType: string;
    FWinnerFactionID: string;
    FRadarBounds: TRadarBounds;

    FHulls: THullDefList;
    FComponents: TComponentDefList;
    FDirectives: TDirectiveDefList;
    FTechBranches: TTechBranchDefList;
    FTechnologies: TTechDefList;

    FFactions: TFactionList;
    FStarSystems: TStarSystemList;
    FSubspaceLanes: TSubspaceLaneList;
    FRelayNodes: TRelayNodeList;
    FGovernors: TGovernorList;
    FBlueprints: TShipBlueprintList;
    FFleets: TFleetList;
    FShipyardQueue: TShipyardOrderList;
    FTelemetryReports: TTelemetryReportList;
    FResolutions: TSenateResolutionList;
    FTurnHistory: TTurnHistoryEntryList;

    procedure SetCurrentTurn(AValue: Integer);
    procedure SetNextSenateTurn(AValue: Integer);
  public
    constructor Create;
    destructor Destroy; override;

    procedure Reset;
    procedure ClearStaticData;
    procedure ClearDynamicData;

    function IsGameActive: Boolean; inline;
    function IsVictory: Boolean; inline;
    function IsDefeat: Boolean; inline;

    function FindStarSystem(const ASystemID: string): TStarSystem;
    function FindSubspaceLane(const ASysA, ASysB: string): TSubspaceLane;
    function FindRelayNode(const ARelayID: string): TRelayNode;
    function FindRelayAtSystem(const ASystemID: string): TRelayNode;
    function FindGovernor(const AGovernorID: string): TGovernor;
    function FindGovernorAtSystem(const ASystemID: string): TGovernor;
    function FindFaction(const AFactionID: string): TFaction;
    function GetPlayerFaction: TFaction;
    function FindFleet(const AFleetID: string): TFleet;
    function FindBlueprint(const ABlueprintID: string): TShipBlueprint;
    function FindHullDef(const AHullID: string): THullDef;
    function FindComponentDef(const AComponentID: string): TComponentDef;
    function FindDirectiveDef(const ADirectiveID: string): TDirectiveDef;
    function FindTechDef(const ATechID: string): TTechDef;
    function FindTechBranchDef(const ABranchID: string): TTechBranchDef;
    function FindResolution(const AResolutionID: string): TSenateResolution;
    function FindTelemetryReport(const AReportID: string): TTelemetryReport;

    property SectorName: string read FSectorName write FSectorName;
    property CurrentTurn: Integer read FCurrentTurn write SetCurrentTurn;
    property NextSenateTurn: Integer read FNextSenateTurn write SetNextSenateTurn;
    property ActiveResolutionID: string read FActiveResolutionID write FActiveResolutionID;
    property PlayerFactionID: string read FPlayerFactionID write FPlayerFactionID;
    property Difficulty: string read FDifficulty write FDifficulty;
    property GameStatus: string read FGameStatus write FGameStatus;
    property VictoryType: string read FVictoryType write FVictoryType;
    property WinnerFactionID: string read FWinnerFactionID write FWinnerFactionID;
    property RadarBounds: TRadarBounds read FRadarBounds write FRadarBounds;

    property Hulls: THullDefList read FHulls;
    property Components: TComponentDefList read FComponents;
    property Directives: TDirectiveDefList read FDirectives;
    property TechBranches: TTechBranchDefList read FTechBranches;
    property Technologies: TTechDefList read FTechnologies;

    property Factions: TFactionList read FFactions;
    property StarSystems: TStarSystemList read FStarSystems;
    property SubspaceLanes: TSubspaceLaneList read FSubspaceLanes;
    property RelayNodes: TRelayNodeList read FRelayNodes;
    property Governors: TGovernorList read FGovernors;
    property Blueprints: TShipBlueprintList read FBlueprints;
    property Fleets: TFleetList read FFleets;
    property ShipyardQueue: TShipyardOrderList read FShipyardQueue;
    property TelemetryReports: TTelemetryReportList read FTelemetryReports;
    property Resolutions: TSenateResolutionList read FResolutions;
    property TurnHistory: TTurnHistoryEntryList read FTurnHistory;
  end;

implementation

{ TGameState }

constructor TGameState.Create;
begin
  inherited Create;

  FHulls := THullDefList.Create(True);
  FComponents := TComponentDefList.Create(True);
  FDirectives := TDirectiveDefList.Create(True);
  FTechBranches := TTechBranchDefList.Create(True);
  FTechnologies := TTechDefList.Create(True);

  FFactions := TFactionList.Create(True);
  FStarSystems := TStarSystemList.Create(True);
  FSubspaceLanes := TSubspaceLaneList.Create(True);
  FRelayNodes := TRelayNodeList.Create(True);
  FGovernors := TGovernorList.Create(True);
  FBlueprints := TShipBlueprintList.Create(True);
  FFleets := TFleetList.Create(True);
  FShipyardQueue := TShipyardOrderList.Create(True);
  FTelemetryReports := TTelemetryReportList.Create(True);
  FResolutions := TSenateResolutionList.Create(True);
  FTurnHistory := TTurnHistoryEntryList.Create(True);

  Reset;
end;

destructor TGameState.Destroy;
begin
  FreeAndNil(FTurnHistory);
  FreeAndNil(FResolutions);
  FreeAndNil(FTelemetryReports);
  FreeAndNil(FShipyardQueue);
  FreeAndNil(FFleets);
  FreeAndNil(FBlueprints);
  FreeAndNil(FGovernors);
  FreeAndNil(FRelayNodes);
  FreeAndNil(FSubspaceLanes);
  FreeAndNil(FStarSystems);
  FreeAndNil(FFactions);

  FreeAndNil(FTechnologies);
  FreeAndNil(FTechBranches);
  FreeAndNil(FDirectives);
  FreeAndNil(FComponents);
  FreeAndNil(FHulls);

  inherited Destroy;
end;

procedure TGameState.SetCurrentTurn(AValue: Integer);
begin
  if AValue < 1 then
    FCurrentTurn := 1
  else
    FCurrentTurn := AValue;
end;

procedure TGameState.SetNextSenateTurn(AValue: Integer);
begin
  if AValue < 1 then
    FNextSenateTurn := 1
  else
    FNextSenateTurn := AValue;
end;

procedure TGameState.ClearStaticData;
begin
  FHulls.Clear;
  FComponents.Clear;
  FDirectives.Clear;
  FTechBranches.Clear;
  FTechnologies.Clear;
end;

procedure TGameState.ClearDynamicData;
begin
  FFactions.Clear;
  FStarSystems.Clear;
  FSubspaceLanes.Clear;
  FRelayNodes.Clear;
  FGovernors.Clear;
  FBlueprints.Clear;
  FFleets.Clear;
  FShipyardQueue.Clear;
  FTelemetryReports.Clear;
  FResolutions.Clear;
  FTurnHistory.Clear;
end;

procedure TGameState.Reset;
begin
  FSectorName := 'SECTOR ALPHA-01';
  FCurrentTurn := DEFAULT_STARTING_TURN;
  FNextSenateTurn := SENATE_SESSION_INTERVAL;
  FActiveResolutionID := '';
  FPlayerFactionID := FACTION_ID_PLAYER_DEFAULT;
  FDifficulty := DIFFICULTY_STANDARD;
  FGameStatus := STATUS_GAME_ACTIVE;
  FVictoryType := VICTORY_TYPE_NONE;
  FWinnerFactionID := '';

  FRadarBounds.MinX := RADAR_WORLD_MIN_X;
  FRadarBounds.MaxX := RADAR_WORLD_MAX_X;
  FRadarBounds.MinY := RADAR_WORLD_MIN_Y;
  FRadarBounds.MaxY := RADAR_WORLD_MAX_Y;

  ClearStaticData;
  ClearDynamicData;
end;

function TGameState.IsGameActive: Boolean;
begin
  Result := FGameStatus = STATUS_GAME_ACTIVE;
end;

function TGameState.IsVictory: Boolean;
begin
  Result := FGameStatus = STATUS_GAME_VICTORY;
end;

function TGameState.IsDefeat: Boolean;
begin
  Result := FGameStatus = STATUS_GAME_DEFEAT;
end;

function TGameState.FindStarSystem(const ASystemID: string): TStarSystem;
var
  I: Integer;
begin
  Result := nil;
  if ASystemID = '' then
    Exit;
  for I := 0 to FStarSystems.Count - 1 do
    if FStarSystems[I].ID = ASystemID then
      Exit(FStarSystems[I]);
end;

function TGameState.FindSubspaceLane(const ASysA, ASysB: string): TSubspaceLane;
var
  I: Integer;
begin
  Result := nil;
  if (ASysA = '') or (ASysB = '') then
    Exit;
  for I := 0 to FSubspaceLanes.Count - 1 do
    if FSubspaceLanes[I].Connects(ASysA, ASysB) then
      Exit(FSubspaceLanes[I]);
end;

function TGameState.FindRelayNode(const ARelayID: string): TRelayNode;
var
  I: Integer;
begin
  Result := nil;
  if ARelayID = '' then
    Exit;
  for I := 0 to FRelayNodes.Count - 1 do
    if FRelayNodes[I].ID = ARelayID then
      Exit(FRelayNodes[I]);
end;

function TGameState.FindRelayAtSystem(const ASystemID: string): TRelayNode;
var
  I: Integer;
begin
  Result := nil;
  if ASystemID = '' then
    Exit;
  for I := 0 to FRelayNodes.Count - 1 do
    if FRelayNodes[I].SystemID = ASystemID then
      Exit(FRelayNodes[I]);
end;

function TGameState.FindGovernor(const AGovernorID: string): TGovernor;
var
  I: Integer;
begin
  Result := nil;
  if AGovernorID = '' then
    Exit;
  for I := 0 to FGovernors.Count - 1 do
    if FGovernors[I].ID = AGovernorID then
      Exit(FGovernors[I]);
end;

function TGameState.FindGovernorAtSystem(const ASystemID: string): TGovernor;
var
  I: Integer;
begin
  Result := nil;
  if ASystemID = '' then
    Exit;
  for I := 0 to FGovernors.Count - 1 do
    if FGovernors[I].AssignedSystemID = ASystemID then
      Exit(FGovernors[I]);
end;

function TGameState.FindFaction(const AFactionID: string): TFaction;
begin
  Result := FindFactionByID(FFactions, AFactionID);
end;

function TGameState.GetPlayerFaction: TFaction;
begin
  Result := FindFactionByID(FFactions, FPlayerFactionID);
  if Result = nil then
    Result := FindPlayerFaction(FFactions);
end;

function TGameState.FindFleet(const AFleetID: string): TFleet;
begin
  Result := FindFleetByID(FFleets, AFleetID);
end;

function TGameState.FindBlueprint(const ABlueprintID: string): TShipBlueprint;
begin
  Result := FindBlueprintByID(FBlueprints, ABlueprintID);
end;

function TGameState.FindHullDef(const AHullID: string): THullDef;
begin
  Result := FindHullDefByID(FHulls, AHullID);
end;

function TGameState.FindComponentDef(const AComponentID: string): TComponentDef;
begin
  Result := FindComponentDefByID(FComponents, AComponentID);
end;

function TGameState.FindDirectiveDef(const ADirectiveID: string): TDirectiveDef;
var
  I: Integer;
begin
  Result := nil;
  if ADirectiveID = '' then
    Exit;
  for I := 0 to FDirectives.Count - 1 do
    if FDirectives[I].ID = ADirectiveID then
      Exit(FDirectives[I]);
end;

function TGameState.FindTechDef(const ATechID: string): TTechDef;
var
  I: Integer;
begin
  Result := nil;
  if ATechID = '' then
    Exit;
  for I := 0 to FTechnologies.Count - 1 do
    if FTechnologies[I].ID = ATechID then
      Exit(FTechnologies[I]);
end;

function TGameState.FindTechBranchDef(const ABranchID: string): TTechBranchDef;
var
  I: Integer;
begin
  Result := nil;
  if ABranchID = '' then
    Exit;
  for I := 0 to FTechBranches.Count - 1 do
    if SameText(FTechBranches[I].ID, ABranchID) then
      Exit(FTechBranches[I]);
end;

function TGameState.FindResolution(const AResolutionID: string): TSenateResolution;
begin
  Result := FindResolutionByID(FResolutions, AResolutionID);
end;

function TGameState.FindTelemetryReport(const AReportID: string): TTelemetryReport;
begin
  Result := FindTelemetryReportByID(FTelemetryReports, AReportID);
end;

end.

