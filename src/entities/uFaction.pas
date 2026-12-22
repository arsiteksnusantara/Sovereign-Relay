unit uFaction;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Generics.Collections, uConstants;

type
  TFactionModifiers = record
    CreditsMult: Double;
    AlloyMult: Double;
    ResearchMult: Double;
    ShipMaintenanceMult: Double;
    RelayRangeBonus: Integer;
    GovernorLoyaltyDrift: Double;
  end;

  TFactionAIProfile = record
    WeightAggression: Double;
    WeightExpansion: Double;
    WeightEconomy: Double;
    WeightSenate: Double;
    WeightEspionage: Double;
    PreferredWeapon: string;
    PreferredDefense: string;
    PreferredDoctrine: string;
  end;

  { TFactionTechState }

  TFactionTechState = class
  private
    FTechID: string;
    FStatus: string;
    FProgressPoints: Double;
    FUnlockedTurn: Integer;

    procedure SetStatus(const AValue: string);
    procedure SetProgressPoints(AValue: Double);
    procedure SetUnlockedTurn(AValue: Integer);
  public
    constructor Create; overload;
    constructor Create(const ATechID, AStatus: string;
      AProgressPoints: Double = 0.0; AUnlockedTurn: Integer = 0); overload;

    procedure Reset;
    function IsLocked: Boolean;
    function IsResearching: Boolean;
    function IsUnlocked: Boolean;
    function Clone: TFactionTechState;

    property TechID: string read FTechID write FTechID;
    property Status: string read FStatus write SetStatus;
    property ProgressPoints: Double read FProgressPoints write SetProgressPoints;
    property UnlockedTurn: Integer read FUnlockedTurn write SetUnlockedTurn;
  end;

  TFactionTechStateList = specialize TObjectList<TFactionTechState>;

  { TFaction }

  TFaction = class
  private
    FID: string;
    FCode: string;
    FName: string;
    FShortName: string;
    FIsPlayer: Boolean;

    FColorPrimary: string;
    FColorSecondary: string;

    FIdeology: string;
    FPersonality: string;
    FLeaderTitle: string;
    FLeaderName: string;
    FCoreWorldName: string;
    FDescription: string;

    FCredits: Double;
    FAlloy: Double;
    FResearch: Double;
    FCommandCapacity: Integer;
    FCommandUsed: Integer;
    FLeverage: Integer;
    FSenateVotes: Integer;

    FNetCreditsPerTurn: Double;
    FNetAlloyPerTurn: Double;
    FNetResearchPerTurn: Double;
    FNetLeveragePerTurn: Integer;

    FActiveTechID: string;
    FIsEliminated: Boolean;

    FModifiers: TFactionModifiers;
    FAIProfile: TFactionAIProfile;
    FTechStates: TFactionTechStateList;
    FStartingTechs: TStringList;

    procedure SetAlloy(AValue: Double);
    procedure SetResearch(AValue: Double);
    procedure SetCommandCapacity(AValue: Integer);
    procedure SetCommandUsed(AValue: Integer);
    procedure SetLeverage(AValue: Integer);
    procedure SetSenateVotes(AValue: Integer);
  public
    constructor Create;
    destructor Destroy; override;

    procedure Reset;

    function CanAfford(ACredits, AAlloy: Double; ALeverage: Integer = 0): Boolean;
    function SpendResources(ACredits, AAlloy: Double; ALeverage: Integer = 0): Boolean;
    procedure AddResources(ACredits, AAlloy, AResearch: Double; ALeverage: Integer = 0);

    function GetAvailableCommandCapacity: Integer;
    function IsOverCommandCapacity: Boolean;

    function FindTechState(const ATechID: string): TFactionTechState;
    function EnsureTechState(const ATechID: string): TFactionTechState;
    function HasUnlockedTech(const ATechID: string): Boolean;
    function GetTechProgress(const ATechID: string): Double;
    procedure UnlockTech(const ATechID: string; ATurnNumber: Integer);
    procedure SetActiveResearch(const ATechID: string);
    function AddResearchProgress(const ATechID: string; APoints,
      ATechCost: Double; ACurrentTurn: Integer): Boolean;
    function HasQuantumRelayTech: Boolean;
    function GetUnlockedTechCount: Integer;

    procedure ClearTechStates;
    function Clone: TFaction;

    property ID: string read FID write FID;
    property Code: string read FCode write FCode;
    property Name: string read FName write FName;
    property ShortName: string read FShortName write FShortName;
    property IsPlayer: Boolean read FIsPlayer write FIsPlayer;

    property ColorPrimary: string read FColorPrimary write FColorPrimary;
    property ColorSecondary: string read FColorSecondary write FColorSecondary;

    property Ideology: string read FIdeology write FIdeology;
    property Personality: string read FPersonality write FPersonality;
    property LeaderTitle: string read FLeaderTitle write FLeaderTitle;
    property LeaderName: string read FLeaderName write FLeaderName;
    property CoreWorldName: string read FCoreWorldName write FCoreWorldName;
    property Description: string read FDescription write FDescription;

    property Credits: Double read FCredits write FCredits;
    property Alloy: Double read FAlloy write SetAlloy;
    property Research: Double read FResearch write SetResearch;
    property CommandCapacity: Integer read FCommandCapacity write SetCommandCapacity;
    property CommandUsed: Integer read FCommandUsed write SetCommandUsed;
    property Leverage: Integer read FLeverage write SetLeverage;
    property SenateVotes: Integer read FSenateVotes write SetSenateVotes;

    property NetCreditsPerTurn: Double read FNetCreditsPerTurn write FNetCreditsPerTurn;
    property NetAlloyPerTurn: Double read FNetAlloyPerTurn write FNetAlloyPerTurn;
    property NetResearchPerTurn: Double read FNetResearchPerTurn write FNetResearchPerTurn;
    property NetLeveragePerTurn: Integer read FNetLeveragePerTurn write FNetLeveragePerTurn;

    property ActiveTechID: string read FActiveTechID write FActiveTechID;
    property IsEliminated: Boolean read FIsEliminated write FIsEliminated;

    property Modifiers: TFactionModifiers read FModifiers write FModifiers;
    property AIProfile: TFactionAIProfile read FAIProfile write FAIProfile;
    property TechStates: TFactionTechStateList read FTechStates;
    property StartingTechs: TStringList read FStartingTechs;
  end;

  TFactionList = specialize TObjectList<TFaction>;

function FindFactionByID(AList: TFactionList; const AFactionID: string): TFaction;
function FindPlayerFaction(AList: TFactionList): TFaction;

implementation

function FindFactionByID(AList: TFactionList; const AFactionID: string): TFaction;
var
  I: Integer;
begin
  Result := nil;
  if (AList = nil) or (AFactionID = '') then
    Exit;
  for I := 0 to AList.Count - 1 do
    if AList[I].ID = AFactionID then
      Exit(AList[I]);
end;

function FindPlayerFaction(AList: TFactionList): TFaction;
var
  I: Integer;
begin
  Result := nil;
  if AList = nil then
    Exit;
  for I := 0 to AList.Count - 1 do
    if AList[I].IsPlayer then
      Exit(AList[I]);
end;

{ TFactionTechState }

constructor TFactionTechState.Create;
begin
  inherited Create;
  Reset;
end;

constructor TFactionTechState.Create(const ATechID, AStatus: string;
  AProgressPoints: Double; AUnlockedTurn: Integer);
begin
  inherited Create;
  Reset;
  FTechID := ATechID;
  SetStatus(AStatus);
  SetProgressPoints(AProgressPoints);
  SetUnlockedTurn(AUnlockedTurn);
end;

procedure TFactionTechState.Reset;
begin
  FTechID := '';
  FStatus := TECH_STATUS_LOCKED;
  FProgressPoints := 0.0;
  FUnlockedTurn := 0;
end;

procedure TFactionTechState.SetStatus(const AValue: string);
var
  Key: string;
begin
  Key := UpperCase(Trim(AValue));
  if (Key = TECH_STATUS_LOCKED) or
     (Key = TECH_STATUS_RESEARCHING) or
     (Key = TECH_STATUS_UNLOCKED) then
    FStatus := Key
  else
    FStatus := TECH_STATUS_LOCKED;
end;

procedure TFactionTechState.SetProgressPoints(AValue: Double);
begin
  if AValue < 0.0 then
    FProgressPoints := 0.0
  else
    FProgressPoints := AValue;
end;

procedure TFactionTechState.SetUnlockedTurn(AValue: Integer);
begin
  if AValue < 0 then
    FUnlockedTurn := 0
  else
    FUnlockedTurn := AValue;
end;

function TFactionTechState.IsLocked: Boolean;
begin
  Result := FStatus = TECH_STATUS_LOCKED;
end;

function TFactionTechState.IsResearching: Boolean;
begin
  Result := FStatus = TECH_STATUS_RESEARCHING;
end;

function TFactionTechState.IsUnlocked: Boolean;
begin
  Result := FStatus = TECH_STATUS_UNLOCKED;
end;

function TFactionTechState.Clone: TFactionTechState;
begin
  Result := TFactionTechState.Create(
    FTechID,
    FStatus,
    FProgressPoints,
    FUnlockedTurn
  );
end;

{ TFaction }

constructor TFaction.Create;
begin
  inherited Create;
  FTechStates := TFactionTechStateList.Create(True);
  FStartingTechs := TStringList.Create;
  FStartingTechs.Sorted := True;
  FStartingTechs.Duplicates := dupIgnore;
  Reset;
end;

destructor TFaction.Destroy;
begin
  FreeAndNil(FTechStates);
  FreeAndNil(FStartingTechs);
  inherited Destroy;
end;

procedure TFaction.Reset;
begin
  FID := '';
  FCode := '';
  FName := '';
  FShortName := '';
  FIsPlayer := False;

  FColorPrimary := '#38BDF8';
  FColorSecondary := '#0E202E';

  FIdeology := '';
  FPersonality := '';
  FLeaderTitle := '';
  FLeaderName := '';
  FCoreWorldName := '';
  FDescription := '';

  FCredits := 0.0;
  FAlloy := 0.0;
  FResearch := 0.0;
  FCommandCapacity := 10;
  FCommandUsed := 0;
  FLeverage := 0;
  FSenateVotes := 1;

  FNetCreditsPerTurn := 0.0;
  FNetAlloyPerTurn := 0.0;
  FNetResearchPerTurn := 0.0;
  FNetLeveragePerTurn := LEVERAGE_BASE_PER_TURN;

  FActiveTechID := '';
  FIsEliminated := False;

  FModifiers.CreditsMult := 1.0;
  FModifiers.AlloyMult := 1.0;
  FModifiers.ResearchMult := 1.0;
  FModifiers.ShipMaintenanceMult := 1.0;
  FModifiers.RelayRangeBonus := 0;
  FModifiers.GovernorLoyaltyDrift := 0.0;

  FAIProfile.WeightAggression := 0.50;
  FAIProfile.WeightExpansion := 0.50;
  FAIProfile.WeightEconomy := 0.50;
  FAIProfile.WeightSenate := 0.50;
  FAIProfile.WeightEspionage := 0.50;
  FAIProfile.PreferredWeapon := 'Kinetic';
  FAIProfile.PreferredDefense := 'Armor';
  FAIProfile.PreferredDoctrine := 'DefensiveScreen';

  FTechStates.Clear;
  FStartingTechs.Clear;
end;

procedure TFaction.SetAlloy(AValue: Double);
begin
  if AValue < 0.0 then
    FAlloy := 0.0
  else
    FAlloy := AValue;
end;

procedure TFaction.SetResearch(AValue: Double);
begin
  if AValue < 0.0 then
    FResearch := 0.0
  else
    FResearch := AValue;
end;

procedure TFaction.SetCommandCapacity(AValue: Integer);
begin
  if AValue < 0 then
    FCommandCapacity := 0
  else
    FCommandCapacity := AValue;
end;

procedure TFaction.SetCommandUsed(AValue: Integer);
begin
  if AValue < 0 then
    FCommandUsed := 0
  else
    FCommandUsed := AValue;
end;

procedure TFaction.SetLeverage(AValue: Integer);
begin
  if AValue < 0 then
    FLeverage := 0
  else
    FLeverage := AValue;
end;

procedure TFaction.SetSenateVotes(AValue: Integer);
begin
  if AValue < 0 then
    FSenateVotes := 0
  else
    FSenateVotes := AValue;
end;

function TFaction.CanAfford(ACredits, AAlloy: Double; ALeverage: Integer): Boolean;
begin
  Result :=
    (FCredits >= ACredits) and
    (FAlloy >= AAlloy) and
    (FLeverage >= ALeverage);
end;

function TFaction.SpendResources(ACredits, AAlloy: Double;
  ALeverage: Integer): Boolean;
begin
  Result := False;
  if not CanAfford(ACredits, AAlloy, ALeverage) then
    Exit;

  FCredits := FCredits - Max(0.0, ACredits);
  SetAlloy(FAlloy - Max(0.0, AAlloy));
  SetLeverage(FLeverage - Max(0, ALeverage));
  Result := True;
end;

procedure TFaction.AddResources(ACredits, AAlloy, AResearch: Double;
  ALeverage: Integer);
begin
  FCredits := FCredits + ACredits;
  SetAlloy(FAlloy + AAlloy);
  SetResearch(FResearch + AResearch);
  SetLeverage(FLeverage + ALeverage);
end;

function TFaction.GetAvailableCommandCapacity: Integer;
begin
  Result := FCommandCapacity - FCommandUsed;
end;

function TFaction.IsOverCommandCapacity: Boolean;
begin
  Result := FCommandUsed > FCommandCapacity;
end;

function TFaction.FindTechState(const ATechID: string): TFactionTechState;
var
  I: Integer;
begin
  Result := nil;
  if ATechID = '' then
    Exit;
  for I := 0 to FTechStates.Count - 1 do
    if FTechStates[I].TechID = ATechID then
      Exit(FTechStates[I]);
end;

function TFaction.EnsureTechState(const ATechID: string): TFactionTechState;
begin
  Result := FindTechState(ATechID);
  if (Result = nil) and (ATechID <> '') then
  begin
    Result := TFactionTechState.Create(ATechID, TECH_STATUS_LOCKED, 0.0, 0);
    FTechStates.Add(Result);
  end;
end;

function TFaction.HasUnlockedTech(const ATechID: string): Boolean;
var
  State: TFactionTechState;
begin
  if ATechID = '' then
    Exit(True);
  State := FindTechState(ATechID);
  Result := (State <> nil) and State.IsUnlocked;
end;

function TFaction.GetTechProgress(const ATechID: string): Double;
var
  State: TFactionTechState;
begin
  State := FindTechState(ATechID);
  if State <> nil then
    Result := State.ProgressPoints
  else
    Result := 0.0;
end;

procedure TFaction.UnlockTech(const ATechID: string; ATurnNumber: Integer);
var
  State: TFactionTechState;
begin
  if ATechID = '' then
    Exit;
  State := EnsureTechState(ATechID);
  State.Status := TECH_STATUS_UNLOCKED;
  if State.UnlockedTurn = 0 then
    State.UnlockedTurn := Max(1, ATurnNumber);

  if FActiveTechID = ATechID then
    FActiveTechID := '';
end;

procedure TFaction.SetActiveResearch(const ATechID: string);
var
  OldState, NewState: TFactionTechState;
begin
  if (FActiveTechID <> '') and (FActiveTechID <> ATechID) then
  begin
    OldState := FindTechState(FActiveTechID);
    if (OldState <> nil) and OldState.IsResearching then
      OldState.Status := TECH_STATUS_LOCKED;
  end;

  if ATechID = '' then
  begin
    FActiveTechID := '';
    Exit;
  end;

  NewState := EnsureTechState(ATechID);
  if NewState.IsUnlocked then
    Exit;

  NewState.Status := TECH_STATUS_RESEARCHING;
  FActiveTechID := ATechID;
end;

function TFaction.AddResearchProgress(const ATechID: string; APoints,
  ATechCost: Double; ACurrentTurn: Integer): Boolean;
var
  State: TFactionTechState;
begin
  Result := False;
  if (ATechID = '') or (APoints <= 0.0) then
    Exit;

  State := EnsureTechState(ATechID);
  if State.IsUnlocked then
    Exit;

  State.Status := TECH_STATUS_RESEARCHING;
  State.ProgressPoints := State.ProgressPoints + APoints;

  if (ATechCost > 0.0) and (State.ProgressPoints >= ATechCost) then
  begin
    State.ProgressPoints := ATechCost;
    State.Status := TECH_STATUS_UNLOCKED;
    State.UnlockedTurn := Max(1, ACurrentTurn);
    if FActiveTechID = ATechID then
      FActiveTechID := '';
    Result := True;
  end;
end;

function TFaction.HasQuantumRelayTech: Boolean;
begin
  Result := HasUnlockedTech(TECH_ID_QUANTUM_RELAY);
end;

function TFaction.GetUnlockedTechCount: Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to FTechStates.Count - 1 do
    if FTechStates[I].IsUnlocked then
      Inc(Result);
end;

procedure TFaction.ClearTechStates;
begin
  FTechStates.Clear;
  FActiveTechID := '';
end;

function TFaction.Clone: TFaction;
var
  I: Integer;
begin
  Result := TFaction.Create;
  Result.FID := FID;
  Result.FCode := FCode;
  Result.FName := FName;
  Result.FShortName := FShortName;
  Result.FIsPlayer := FIsPlayer;

  Result.FColorPrimary := FColorPrimary;
  Result.FColorSecondary := FColorSecondary;

  Result.FIdeology := FIdeology;
  Result.FPersonality := FPersonality;
  Result.FLeaderTitle := FLeaderTitle;
  Result.FLeaderName := FLeaderName;
  Result.FCoreWorldName := FCoreWorldName;
  Result.FDescription := FDescription;

  Result.FCredits := FCredits;
  Result.FAlloy := FAlloy;
  Result.FResearch := FResearch;
  Result.FCommandCapacity := FCommandCapacity;
  Result.FCommandUsed := FCommandUsed;
  Result.FLeverage := FLeverage;
  Result.FSenateVotes := FSenateVotes;

  Result.FNetCreditsPerTurn := FNetCreditsPerTurn;
  Result.FNetAlloyPerTurn := FNetAlloyPerTurn;
  Result.FNetResearchPerTurn := FNetResearchPerTurn;
  Result.FNetLeveragePerTurn := FNetLeveragePerTurn;

  Result.FActiveTechID := FActiveTechID;
  Result.FIsEliminated := FIsEliminated;

  Result.FModifiers := FModifiers;
  Result.FAIProfile := FAIProfile;

  for I := 0 to FTechStates.Count - 1 do
    Result.FTechStates.Add(FTechStates[I].Clone);

  for I := 0 to FStartingTechs.Count - 1 do
    Result.FStartingTechs.Add(FStartingTechs[I]);
end;

end.

