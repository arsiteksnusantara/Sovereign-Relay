unit uTypes;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, fgl, uConstants;

type
  TRadarBounds = record
    MinX: Double;
    MaxX: Double;
    MinY: Double;
    MaxY: Double;
  end;

  TPointD = record
    X: Double;
    Y: Double;
  end;

  { TDirectiveDef }

  TDirectiveDef = class
  private
    FID: string;
    FCode: string;
    FName: string;
    FDescription: string;
    FShortSummary: string;
    FCommandCost: Integer;
    FCreditsMult: Double;
    FCreditsFlat: Double;
    FAlloyMult: Double;
    FResearchMult: Double;
    FCreditsUpkeep: Double;
    FOrbitalDefenseMult: Double;
    FShipBuildSpeedMult: Double;
    FLoyaltyDelta: Double;
    FCorruptionDelta: Double;
    FOnEnactLoyaltyDelta: Double;
    FOnEnactCorruptionDelta: Double;
    FRelayIntegrityBonus: Double;
    FAffinityMilitarist: Double;
    FAffinityTechnocrat: Double;
    FAffinityMercantilist: Double;
    FAffinityAutonomist: Double;
  public
    constructor Create;

    property ID: string read FID write FID;
    property Code: string read FCode write FCode;
    property Name: string read FName write FName;
    property Description: string read FDescription write FDescription;
    property ShortSummary: string read FShortSummary write FShortSummary;
    property CommandCost: Integer read FCommandCost write FCommandCost;
    property CreditsMult: Double read FCreditsMult write FCreditsMult;
    property CreditsFlat: Double read FCreditsFlat write FCreditsFlat;
    property AlloyMult: Double read FAlloyMult write FAlloyMult;
    property ResearchMult: Double read FResearchMult write FResearchMult;
    property CreditsUpkeep: Double read FCreditsUpkeep write FCreditsUpkeep;
    property OrbitalDefenseMult: Double read FOrbitalDefenseMult write FOrbitalDefenseMult;
    property ShipBuildSpeedMult: Double read FShipBuildSpeedMult write FShipBuildSpeedMult;
    property LoyaltyDelta: Double read FLoyaltyDelta write FLoyaltyDelta;
    property CorruptionDelta: Double read FCorruptionDelta write FCorruptionDelta;
    property OnEnactLoyaltyDelta: Double read FOnEnactLoyaltyDelta write FOnEnactLoyaltyDelta;
    property OnEnactCorruptionDelta: Double read FOnEnactCorruptionDelta write FOnEnactCorruptionDelta;
    property RelayIntegrityBonus: Double read FRelayIntegrityBonus write FRelayIntegrityBonus;
    property AffinityMilitarist: Double read FAffinityMilitarist write FAffinityMilitarist;
    property AffinityTechnocrat: Double read FAffinityTechnocrat write FAffinityTechnocrat;
    property AffinityMercantilist: Double read FAffinityMercantilist write FAffinityMercantilist;
    property AffinityAutonomist: Double read FAffinityAutonomist write FAffinityAutonomist;
  end;

  TDirectiveDefList = specialize TFPGObjectList<TDirectiveDef>;

  { TTechBranchDef }

  TTechBranchDef = class
  private
    FID: string;
    FName: string;
    FColorHex: string;
    FDescription: string;
  public
    constructor Create;

    property ID: string read FID write FID;
    property Name: string read FName write FName;
    property ColorHex: string read FColorHex write FColorHex;
    property Description: string read FDescription write FDescription;
  end;

  TTechBranchDefList = specialize TFPGObjectList<TTechBranchDef>;

  { TTechDef }

  TTechDef = class
  private
    FID: string;
    FCode: string;
    FName: string;
    FDescription: string;
    FBranch: string;
    FTier: Integer;
    FGridCol: Integer;
    FGridRow: Integer;
    FResearchCost: Double;
    FPrerequisites: TStringList;
    FUnlockComponents: TStringList;
    FUnlockHulls: TStringList;
    FRelayRangeBonus: Integer;
    FCommandCapacityBonus: Integer;
    FLeveragePerTurn: Integer;
    FQuantumRelayUnlocked: Boolean;
  public
    constructor Create;
    destructor Destroy; override;

    function HasPrerequisite(const ATechID: string): Boolean;
    function UnlocksComponent(const AComponentID: string): Boolean;
    function UnlocksHull(const AHullID: string): Boolean;

    property ID: string read FID write FID;
    property Code: string read FCode write FCode;
    property Name: string read FName write FName;
    property Description: string read FDescription write FDescription;
    property Branch: string read FBranch write FBranch;
    property Tier: Integer read FTier write FTier;
    property GridCol: Integer read FGridCol write FGridCol;
    property GridRow: Integer read FGridRow write FGridRow;
    property ResearchCost: Double read FResearchCost write FResearchCost;
    property Prerequisites: TStringList read FPrerequisites;
    property UnlockComponents: TStringList read FUnlockComponents;
    property UnlockHulls: TStringList read FUnlockHulls;
    property RelayRangeBonus: Integer read FRelayRangeBonus write FRelayRangeBonus;
    property CommandCapacityBonus: Integer read FCommandCapacityBonus write FCommandCapacityBonus;
    property LeveragePerTurn: Integer read FLeveragePerTurn write FLeveragePerTurn;
    property QuantumRelayUnlocked: Boolean read FQuantumRelayUnlocked write FQuantumRelayUnlocked;
  end;

  TTechDefList = specialize TFPGObjectList<TTechDef>;

  { TShipyardOrder }

  TShipyardOrder = class
  private
    FID: Integer;
    FFactionID: string;
    FSystemID: string;
    FBlueprintID: string;
    FTargetFleetID: string;
    FTurnsRemaining: Integer;
    FTotalTurns: Integer;
  public
    constructor Create;

    property ID: Integer read FID write FID;
    property FactionID: string read FFactionID write FFactionID;
    property SystemID: string read FSystemID write FSystemID;
    property BlueprintID: string read FBlueprintID write FBlueprintID;
    property TargetFleetID: string read FTargetFleetID write FTargetFleetID;
    property TurnsRemaining: Integer read FTurnsRemaining write FTurnsRemaining;
    property TotalTurns: Integer read FTotalTurns write FTotalTurns;
  end;

  TShipyardOrderList = specialize TFPGObjectList<TShipyardOrder>;

  { TTurnHistoryEntry }

  TTurnHistoryEntry = class
  private
    FTurnNumber: Integer;
    FFactionID: string;
    FCredits: Double;
    FAlloy: Double;
    FResearch: Double;
    FLeverage: Integer;
    FNetCredits: Double;
    FNetAlloy: Double;
    FNetResearch: Double;
    FSystemsOwned: Integer;
    FTotalFleetPower: Double;
    FNetworkCoverage: Double;
    FSenateVotes: Integer;
    FTimestampISO: string;
  public
    constructor Create;

    property TurnNumber: Integer read FTurnNumber write FTurnNumber;
    property FactionID: string read FFactionID write FFactionID;
    property Credits: Double read FCredits write FCredits;
    property Alloy: Double read FAlloy write FAlloy;
    property Research: Double read FResearch write FResearch;
    property Leverage: Integer read FLeverage write FLeverage;
    property NetCredits: Double read FNetCredits write FNetCredits;
    property NetAlloy: Double read FNetAlloy write FNetAlloy;
    property NetResearch: Double read FNetResearch write FNetResearch;
    property SystemsOwned: Integer read FSystemsOwned write FSystemsOwned;
    property TotalFleetPower: Double read FTotalFleetPower write FTotalFleetPower;
    property NetworkCoverage: Double read FNetworkCoverage write FNetworkCoverage;
    property SenateVotes: Integer read FSenateVotes write FSenateVotes;
    property TimestampISO: string read FTimestampISO write FTimestampISO;
  end;

  TTurnHistoryEntryList = specialize TFPGObjectList<TTurnHistoryEntry>;

function MakeRadarBounds(AMinX, AMaxX, AMinY, AMaxY: Double): TRadarBounds; inline;
function MakePointD(AX, AY: Double): TPointD; inline;
function FindDirectiveDefByID(AList: TDirectiveDefList;
  const ADirectiveID: string): TDirectiveDef;
function FindTechBranchDefByID(AList: TTechBranchDefList;
  const ABranchID: string): TTechBranchDef;
function FindTechDefByID(AList: TTechDefList;
  const ATechID: string): TTechDef;

implementation

function MakeRadarBounds(AMinX, AMaxX, AMinY, AMaxY: Double): TRadarBounds;
begin
  Result.MinX := AMinX;
  Result.MaxX := AMaxX;
  Result.MinY := AMinY;
  Result.MaxY := AMaxY;
end;

function MakePointD(AX, AY: Double): TPointD;
begin
  Result.X := AX;
  Result.Y := AY;
end;

function FindDirectiveDefByID(AList: TDirectiveDefList;
  const ADirectiveID: string): TDirectiveDef;
var
  I: Integer;
begin
  Result := nil;
  if (AList = nil) or (ADirectiveID = '') then
    Exit;
  for I := 0 to AList.Count - 1 do
    if AList[I].ID = ADirectiveID then
      Exit(AList[I]);
end;

function FindTechBranchDefByID(AList: TTechBranchDefList;
  const ABranchID: string): TTechBranchDef;
var
  I: Integer;
begin
  Result := nil;
  if (AList = nil) or (ABranchID = '') then
    Exit;
  for I := 0 to AList.Count - 1 do
    if SameText(AList[I].ID, ABranchID) then
      Exit(AList[I]);
end;

function FindTechDefByID(AList: TTechDefList;
  const ATechID: string): TTechDef;
var
  I: Integer;
begin
  Result := nil;
  if (AList = nil) or (ATechID = '') then
    Exit;
  for I := 0 to AList.Count - 1 do
    if AList[I].ID = ATechID then
      Exit(AList[I]);
end;

{ TDirectiveDef }

constructor TDirectiveDef.Create;
begin
  inherited Create;
  FID := '';
  FCode := '';
  FName := '';
  FDescription := '';
  FShortSummary := '';
  FCommandCost := 0;
  FCreditsMult := 1.0;
  FCreditsFlat := 0.0;
  FAlloyMult := 1.0;
  FResearchMult := 1.0;
  FCreditsUpkeep := 0.0;
  FOrbitalDefenseMult := 1.0;
  FShipBuildSpeedMult := 1.0;
  FLoyaltyDelta := 0.0;
  FCorruptionDelta := 0.0;
  FOnEnactLoyaltyDelta := 0.0;
  FOnEnactCorruptionDelta := 0.0;
  FRelayIntegrityBonus := 0.0;
  FAffinityMilitarist := 0.0;
  FAffinityTechnocrat := 0.0;
  FAffinityMercantilist := 0.0;
  FAffinityAutonomist := 0.0;
end;

{ TTechBranchDef }

constructor TTechBranchDef.Create;
begin
  inherited Create;
  FID := '';
  FName := '';
  FColorHex := '#00E5FF';
  FDescription := '';
end;

{ TTechDef }

constructor TTechDef.Create;
begin
  inherited Create;
  FID := '';
  FCode := '';
  FName := '';
  FDescription := '';
  FBranch := '';
  FTier := 1;
  FGridCol := 1;
  FGridRow := 1;
  FResearchCost := 100.0;
  FPrerequisites := TStringList.Create;
  FPrerequisites.Duplicates := dupIgnore;
  FUnlockComponents := TStringList.Create;
  FUnlockComponents.Duplicates := dupIgnore;
  FUnlockHulls := TStringList.Create;
  FUnlockHulls.Duplicates := dupIgnore;
  FRelayRangeBonus := 0;
  FCommandCapacityBonus := 0;
  FLeveragePerTurn := 0;
  FQuantumRelayUnlocked := False;
end;

destructor TTechDef.Destroy;
begin
  FreeAndNil(FUnlockHulls);
  FreeAndNil(FUnlockComponents);
  FreeAndNil(FPrerequisites);
  inherited Destroy;
end;

function TTechDef.HasPrerequisite(const ATechID: string): Boolean;
begin
  Result := (ATechID <> '') and (FPrerequisites.IndexOf(ATechID) >= 0);
end;

function TTechDef.UnlocksComponent(const AComponentID: string): Boolean;
begin
  Result := (AComponentID <> '') and (FUnlockComponents.IndexOf(AComponentID) >= 0);
end;

function TTechDef.UnlocksHull(const AHullID: string): Boolean;
begin
  Result := (AHullID <> '') and (FUnlockHulls.IndexOf(AHullID) >= 0);
end;

{ TShipyardOrder }

constructor TShipyardOrder.Create;
begin
  inherited Create;
  FID := 0;
  FFactionID := '';
  FSystemID := '';
  FBlueprintID := '';
  FTargetFleetID := '';
  FTurnsRemaining := 1;
  FTotalTurns := 1;
end;

{ TTurnHistoryEntry }

constructor TTurnHistoryEntry.Create;
begin
  inherited Create;
  FTurnNumber := DEFAULT_STARTING_TURN;
  FFactionID := '';
  FCredits := 0.0;
  FAlloy := 0.0;
  FResearch := 0.0;
  FLeverage := 0;
  FNetCredits := 0.0;
  FNetAlloy := 0.0;
  FNetResearch := 0.0;
  FSystemsOwned := 0;
  FTotalFleetPower := 0.0;
  FNetworkCoverage := 0.0;
  FSenateVotes := 0;
  FTimestampISO := '';
end;

end.

