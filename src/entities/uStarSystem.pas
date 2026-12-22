unit uStarSystem;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Generics.Collections, uConstants;

type
  { TSubspaceLane }

  TSubspaceLane = class
  private
    FID: Integer;
    FFromSystemID: string;
    FToSystemID: string;
    FLatencyWeight: Integer;
    FIsDisrupted: Boolean;
  public
    constructor Create; overload;
    constructor Create(AID: Integer; const AFromID, AToID: string;
      ALatencyWeight: Integer = 1; AIsDisrupted: Boolean = False); overload;

    function Connects(const ASysA, ASysB: string): Boolean;
    function Involves(const ASystemID: string): Boolean;
    function GetOtherSystemID(const ASystemID: string): string;
    function GetEffectiveLatencyWeight: Integer;
    function Clone: TSubspaceLane;

    property ID: Integer read FID write FID;
    property FromSystemID: string read FFromSystemID write FFromSystemID;
    property ToSystemID: string read FToSystemID write FToSystemID;
    property LatencyWeight: Integer read FLatencyWeight write FLatencyWeight;
    property IsDisrupted: Boolean read FIsDisrupted write FIsDisrupted;
  end;

  TSubspaceLaneList = specialize TObjectList<TSubspaceLane>;

  { TStarSystem }

  TStarSystem = class
  private
    FID: string;
    FName: string;
    FStarClass: string;
    FPlanetClass: string;
    FImageFile: string;
    FX: Double;
    FY: Double;

    FOwnerFactionID: string;
    FIsCoreWorld: Boolean;
    FPopulationBillions: Double;

    FBaseCredits: Double;
    FBaseAlloy: Double;
    FBaseResearch: Double;

    FEffectiveCredits: Double;
    FEffectiveAlloy: Double;
    FEffectiveResearch: Double;

    FOrbitalDefense: Double;
    FMaxOrbitalDefense: Double;

    FHasAnomaly: Boolean;
    FAnomalyType: string;
    FAnomalySurveyed: Boolean;
    FHasNebula: Boolean;

    FActiveDirectiveID: string;
    FPendingDirectiveID: string;
    FDirectiveLatencyRemaining: Integer;
    FGovernorID: string;

    FComputedLatency: Integer;
    FIsExploredByPlayer: Boolean;

    FConnectedSystemIDs: TStringList;

    procedure SetOrbitalDefense(AValue: Double);
    procedure SetMaxOrbitalDefense(AValue: Double);
    procedure SetComputedLatency(AValue: Integer);
  public
    constructor Create;
    destructor Destroy; override;

    procedure Reset;

    function IsNeutral: Boolean;
    function IsOwnedBy(const AFactionID: string): Boolean;
    function CanSurveyAnomaly: Boolean;
    function HasPendingDirective: Boolean;
    function GetLatencyLabel: string;
    function GetImageKey: string;

    procedure QueueDirective(const ADirectiveID: string; ALatencyTurns: Integer);
    function AdvancePendingDirective: Boolean;
    procedure CancelPendingDirective;

    procedure DamageOrbitalDefense(AAmount: Double);
    procedure RegenerateOrbitalDefense(AMultiplier: Double = 1.0);
    procedure CaptureBy(const ANewOwnerFactionID: string);

    function DistanceTo(AOther: TStarSystem): Double; overload;
    function DistanceTo(AX, AY: Double): Double; overload;

    procedure AddConnectedSystemID(const ASystemID: string);
    procedure ClearConnectedSystemIDs;
    function IsConnectedTo(const ASystemID: string): Boolean;

    function Clone: TStarSystem;

    property ID: string read FID write FID;
    property Name: string read FName write FName;
    property StarClass: string read FStarClass write FStarClass;
    property PlanetClass: string read FPlanetClass write FPlanetClass;
    property ImageFile: string read FImageFile write FImageFile;
    property X: Double read FX write FX;
    property Y: Double read FY write FY;

    property OwnerFactionID: string read FOwnerFactionID write FOwnerFactionID;
    property IsCoreWorld: Boolean read FIsCoreWorld write FIsCoreWorld;
    property PopulationBillions: Double read FPopulationBillions write FPopulationBillions;

    property BaseCredits: Double read FBaseCredits write FBaseCredits;
    property BaseAlloy: Double read FBaseAlloy write FBaseAlloy;
    property BaseResearch: Double read FBaseResearch write FBaseResearch;

    property EffectiveCredits: Double read FEffectiveCredits write FEffectiveCredits;
    property EffectiveAlloy: Double read FEffectiveAlloy write FEffectiveAlloy;
    property EffectiveResearch: Double read FEffectiveResearch write FEffectiveResearch;

    property OrbitalDefense: Double read FOrbitalDefense write SetOrbitalDefense;
    property MaxOrbitalDefense: Double read FMaxOrbitalDefense write SetMaxOrbitalDefense;

    property HasAnomaly: Boolean read FHasAnomaly write FHasAnomaly;
    property AnomalyType: string read FAnomalyType write FAnomalyType;
    property AnomalySurveyed: Boolean read FAnomalySurveyed write FAnomalySurveyed;
    property HasNebula: Boolean read FHasNebula write FHasNebula;

    property ActiveDirectiveID: string read FActiveDirectiveID write FActiveDirectiveID;
    property PendingDirectiveID: string read FPendingDirectiveID write FPendingDirectiveID;
    property DirectiveLatencyRemaining: Integer read FDirectiveLatencyRemaining write FDirectiveLatencyRemaining;
    property GovernorID: string read FGovernorID write FGovernorID;

    property ComputedLatency: Integer read FComputedLatency write SetComputedLatency;
    property IsExploredByPlayer: Boolean read FIsExploredByPlayer write FIsExploredByPlayer;
    property ConnectedSystemIDs: TStringList read FConnectedSystemIDs;
  end;

  TStarSystemList = specialize TObjectList<TStarSystem>;

implementation

{ TSubspaceLane }

constructor TSubspaceLane.Create;
begin
  inherited Create;
  FID := 0;
  FFromSystemID := '';
  FToSystemID := '';
  FLatencyWeight := 1;
  FIsDisrupted := False;
end;

constructor TSubspaceLane.Create(AID: Integer; const AFromID, AToID: string;
  ALatencyWeight: Integer; AIsDisrupted: Boolean);
begin
  inherited Create;
  FID := AID;
  FFromSystemID := AFromID;
  FToSystemID := AToID;
  FLatencyWeight := Max(1, ALatencyWeight);
  FIsDisrupted := AIsDisrupted;
end;

function TSubspaceLane.Connects(const ASysA, ASysB: string): Boolean;
begin
  Result :=
    ((FFromSystemID = ASysA) and (FToSystemID = ASysB)) or
    ((FFromSystemID = ASysB) and (FToSystemID = ASysA));
end;

function TSubspaceLane.Involves(const ASystemID: string): Boolean;
begin
  Result := (FFromSystemID = ASystemID) or (FToSystemID = ASystemID);
end;

function TSubspaceLane.GetOtherSystemID(const ASystemID: string): string;
begin
  if FFromSystemID = ASystemID then
    Result := FToSystemID
  else if FToSystemID = ASystemID then
    Result := FFromSystemID
  else
    Result := '';
end;

function TSubspaceLane.GetEffectiveLatencyWeight: Integer;
begin
  Result := Max(1, FLatencyWeight);
  if FIsDisrupted then
    Inc(Result, 1);
end;

function TSubspaceLane.Clone: TSubspaceLane;
begin
  Result := TSubspaceLane.Create(
    FID,
    FFromSystemID,
    FToSystemID,
    FLatencyWeight,
    FIsDisrupted
  );
end;

{ TStarSystem }

constructor TStarSystem.Create;
begin
  inherited Create;
  FConnectedSystemIDs := TStringList.Create;
  FConnectedSystemIDs.Sorted := True;
  FConnectedSystemIDs.Duplicates := dupIgnore;
  Reset;
end;

destructor TStarSystem.Destroy;
begin
  FreeAndNil(FConnectedSystemIDs);
  inherited Destroy;
end;

procedure TStarSystem.Reset;
begin
  FID := '';
  FName := '';
  FStarClass := '';
  FPlanetClass := '';
  FImageFile := '';
  FX := 0.0;
  FY := 0.0;

  FOwnerFactionID := '';
  FIsCoreWorld := False;
  FPopulationBillions := 0.0;

  FBaseCredits := 0.0;
  FBaseAlloy := 0.0;
  FBaseResearch := 0.0;

  FEffectiveCredits := 0.0;
  FEffectiveAlloy := 0.0;
  FEffectiveResearch := 0.0;

  FOrbitalDefense := 0.0;
  FMaxOrbitalDefense := 0.0;

  FHasAnomaly := False;
  FAnomalyType := '';
  FAnomalySurveyed := False;
  FHasNebula := False;

  FActiveDirectiveID := '';
  FPendingDirectiveID := '';
  FDirectiveLatencyRemaining := 0;
  FGovernorID := '';

  FComputedLatency := LATENCY_CORE_WORLD;
  FIsExploredByPlayer := True;

  FConnectedSystemIDs.Clear;
end;

procedure TStarSystem.SetOrbitalDefense(AValue: Double);
begin
  if AValue < 0.0 then
    FOrbitalDefense := 0.0
  else
    FOrbitalDefense := AValue;

  if FOrbitalDefense > FMaxOrbitalDefense then
    FMaxOrbitalDefense := FOrbitalDefense;
end;

procedure TStarSystem.SetMaxOrbitalDefense(AValue: Double);
begin
  if AValue < 0.0 then
    FMaxOrbitalDefense := 0.0
  else
    FMaxOrbitalDefense := AValue;

  if FOrbitalDefense > FMaxOrbitalDefense then
    FOrbitalDefense := FMaxOrbitalDefense;
end;

procedure TStarSystem.SetComputedLatency(AValue: Integer);
begin
  if AValue >= LATENCY_UNREACHABLE then
    FComputedLatency := LATENCY_UNREACHABLE
  else if AValue < LATENCY_MIN_TURNS then
    FComputedLatency := LATENCY_MIN_TURNS
  else if AValue > LATENCY_MAX_TURNS then
    FComputedLatency := LATENCY_MAX_TURNS
  else
    FComputedLatency := AValue;
end;

function TStarSystem.IsNeutral: Boolean;
begin
  Result := Trim(FOwnerFactionID) = '';
end;

function TStarSystem.IsOwnedBy(const AFactionID: string): Boolean;
begin
  Result := (AFactionID <> '') and (FOwnerFactionID = AFactionID);
end;

function TStarSystem.CanSurveyAnomaly: Boolean;
begin
  Result := FHasAnomaly and (not FAnomalySurveyed);
end;

function TStarSystem.HasPendingDirective: Boolean;
begin
  Result := (FPendingDirectiveID <> '') and (FDirectiveLatencyRemaining > 0);
end;

function TStarSystem.GetLatencyLabel: string;
begin
  if FComputedLatency >= LATENCY_UNREACHABLE then
    Result := 'SIGNAL LOST'
  else if FComputedLatency <= 0 then
    Result := 'T-0 SYNC'
  else
    Result := Format('T-%d DELAY', [FComputedLatency]);
end;

function TStarSystem.GetImageKey: string;
var
  Key: string;
begin
  if Trim(FImageFile) <> '' then
    Exit(Trim(FImageFile));

  Key := LowerCase(Trim(FID));
  Key := StringReplace(Key, ' ', '_', [rfReplaceAll]);
  Key := StringReplace(Key, '-', '_', [rfReplaceAll]);
  Result := Key;
end;

procedure TStarSystem.QueueDirective(const ADirectiveID: string;
  ALatencyTurns: Integer);
begin
  if ALatencyTurns <= 0 then
  begin
    FActiveDirectiveID := ADirectiveID;
    FPendingDirectiveID := '';
    FDirectiveLatencyRemaining := 0;
  end
  else
  begin
    FPendingDirectiveID := ADirectiveID;
    FDirectiveLatencyRemaining := ALatencyTurns;
  end;
end;

function TStarSystem.AdvancePendingDirective: Boolean;
begin
  Result := False;
  if not HasPendingDirective then
    Exit;

  Dec(FDirectiveLatencyRemaining);
  if FDirectiveLatencyRemaining <= 0 then
  begin
    FActiveDirectiveID := FPendingDirectiveID;
    FPendingDirectiveID := '';
    FDirectiveLatencyRemaining := 0;
    Result := True;
  end;
end;

procedure TStarSystem.CancelPendingDirective;
begin
  FPendingDirectiveID := '';
  FDirectiveLatencyRemaining := 0;
end;

procedure TStarSystem.DamageOrbitalDefense(AAmount: Double);
begin
  if AAmount <= 0.0 then
    Exit;
  FOrbitalDefense := Max(0.0, FOrbitalDefense - AAmount);
end;

procedure TStarSystem.RegenerateOrbitalDefense(AMultiplier: Double);
var
  TargetMax: Double;
begin
  if FMaxOrbitalDefense <= 0.0 then
    Exit;

  TargetMax := FMaxOrbitalDefense * Max(0.5, AMultiplier);
  if FOrbitalDefense < TargetMax then
    FOrbitalDefense := Min(TargetMax, FOrbitalDefense + COMBAT_ORBITAL_DEF_REGEN);
end;

procedure TStarSystem.CaptureBy(const ANewOwnerFactionID: string);
begin
  FOwnerFactionID := ANewOwnerFactionID;
  FActiveDirectiveID := '';
  FPendingDirectiveID := '';
  FDirectiveLatencyRemaining := 0;
  FGovernorID := '';
  FOrbitalDefense := 0.0;
end;

function TStarSystem.DistanceTo(AOther: TStarSystem): Double;
begin
  if AOther = nil then
    Exit(0.0);
  Result := DistanceTo(AOther.X, AOther.Y);
end;

function TStarSystem.DistanceTo(AX, AY: Double): Double;
var
  DX, DY: Double;
begin
  DX := FX - AX;
  DY := FY - AY;
  Result := Sqrt((DX * DX) + (DY * DY));
end;

procedure TStarSystem.AddConnectedSystemID(const ASystemID: string);
begin
  if (ASystemID <> '') and (ASystemID <> FID) then
    FConnectedSystemIDs.Add(ASystemID);
end;

procedure TStarSystem.ClearConnectedSystemIDs;
begin
  FConnectedSystemIDs.Clear;
end;

function TStarSystem.IsConnectedTo(const ASystemID: string): Boolean;
begin
  Result := FConnectedSystemIDs.IndexOf(ASystemID) >= 0;
end;

function TStarSystem.Clone: TStarSystem;
var
  I: Integer;
begin
  Result := TStarSystem.Create;
  Result.FID := FID;
  Result.FName := FName;
  Result.FStarClass := FStarClass;
  Result.FPlanetClass := FPlanetClass;
  Result.FImageFile := FImageFile;
  Result.FX := FX;
  Result.FY := FY;

  Result.FOwnerFactionID := FOwnerFactionID;
  Result.FIsCoreWorld := FIsCoreWorld;
  Result.FPopulationBillions := FPopulationBillions;

  Result.FBaseCredits := FBaseCredits;
  Result.FBaseAlloy := FBaseAlloy;
  Result.FBaseResearch := FBaseResearch;

  Result.FEffectiveCredits := FEffectiveCredits;
  Result.FEffectiveAlloy := FEffectiveAlloy;
  Result.FEffectiveResearch := FEffectiveResearch;

  Result.FMaxOrbitalDefense := FMaxOrbitalDefense;
  Result.FOrbitalDefense := FOrbitalDefense;

  Result.FHasAnomaly := FHasAnomaly;
  Result.FAnomalyType := FAnomalyType;
  Result.FAnomalySurveyed := FAnomalySurveyed;
  Result.FHasNebula := FHasNebula;

  Result.FActiveDirectiveID := FActiveDirectiveID;
  Result.FPendingDirectiveID := FPendingDirectiveID;
  Result.FDirectiveLatencyRemaining := FDirectiveLatencyRemaining;
  Result.FGovernorID := FGovernorID;

  Result.FComputedLatency := FComputedLatency;
  Result.FIsExploredByPlayer := FIsExploredByPlayer;

  for I := 0 to FConnectedSystemIDs.Count - 1 do
    Result.FConnectedSystemIDs.Add(FConnectedSystemIDs[I]);
end;

end.
