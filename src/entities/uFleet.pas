unit uFleet;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Generics.Collections, uConstants, uShipBlueprint;

type
  { TFleetShipGroup }

  TFleetShipGroup = class
  private
    FID: Integer;
    FBlueprintID: string;
    FShipCount: Integer;
    FCurrentHP: Double;
    FCurrentShield: Double;

    procedure SetShipCount(AValue: Integer);
    procedure SetCurrentHP(AValue: Double);
    procedure SetCurrentShield(AValue: Double);
  public
    constructor Create; overload;
    constructor Create(const ABlueprintID: string; ACount: Integer;
      ACurrentHP: Double = 100.0; ACurrentShield: Double = 0.0); overload;

    procedure Reset;
    procedure SyncToBlueprint(ABlueprint: TShipBlueprint; AFullRestore: Boolean = False);
    function GetMaxTotalHP(ABlueprint: TShipBlueprint): Double;
    function GetMaxTotalShield(ABlueprint: TShipBlueprint): Double;
    function IsDestroyed: Boolean;
    function Clone: TFleetShipGroup;

    property ID: Integer read FID write FID;
    property BlueprintID: string read FBlueprintID write FBlueprintID;
    property ShipCount: Integer read FShipCount write SetShipCount;
    property CurrentHP: Double read FCurrentHP write SetCurrentHP;
    property CurrentShield: Double read FCurrentShield write SetCurrentShield;
  end;

  TFleetShipGroupList = specialize TObjectList<TFleetShipGroup>;

  { TFleet }

  TFleet = class
  private
    FID: string;
    FName: string;
    FOwnerFactionID: string;
    FCurrentSystemID: string;
    FTargetSystemID: string;
    FETATurns: Integer;
    FDoctrine: string;
    FPendingTargetSystemID: string;
    FOrderLatencyRemaining: Integer;
    FVisualX: Double;
    FVisualY: Double;
    FShips: TFleetShipGroupList;

    procedure SetETATurns(AValue: Integer);
    procedure SetOrderLatencyRemaining(AValue: Integer);
  public
    constructor Create;
    destructor Destroy; override;

    procedure Reset;
    procedure ClearShips;

    function IsOwnedBy(const AFactionID: string): Boolean;
    function IsMoving: Boolean;
    function HasPendingOrder: Boolean;
    function IsDestroyed: Boolean;

    function FindShipGroup(const ABlueprintID: string): TFleetShipGroup;
    function AddShips(const ABlueprintID: string; ACount: Integer;
      ABlueprints: TShipBlueprintList = nil): TFleetShipGroup;
    function RemoveShips(const ABlueprintID: string; ACount: Integer;
      ABlueprints: TShipBlueprintList = nil): Boolean;
    procedure PruneDestroyedGroups;

    function GetTotalShipCount: Integer;
    function GetTotalCommandCost(ABlueprints: TShipBlueprintList): Integer;
    function GetTotalMaintenance(ABlueprints: TShipBlueprintList): Double;
    function GetTotalCombatPower(ABlueprints: TShipBlueprintList): Double;
    function GetSlowestSpeedRating(ABlueprints: TShipBlueprintList): Double;
    function GetMaxLatencyReduction(ABlueprints: TShipBlueprintList): Integer;
    function GetMaxSensorRange(ABlueprints: TShipBlueprintList): Integer;
    function CalculateTransitTurns(AHopWeight: Integer;
      ABlueprints: TShipBlueprintList): Integer;

    procedure QueueMoveOrder(const ATargetSystemID: string;
      ALatencyTurns: Integer; ATransitTurns: Integer = FLEET_BASE_TRANSIT_TURNS);
    procedure IssueImmediateMoveOrder(const ATargetSystemID: string;
      ATransitTurns: Integer = FLEET_BASE_TRANSIT_TURNS);
    procedure CancelOrders;

    function AdvanceOrderLatency(ATransitTurns: Integer = FLEET_BASE_TRANSIT_TURNS): Boolean;
    function AdvanceTransit: Boolean;

    procedure RegenerateShields(ABlueprints: TShipBlueprintList);
    procedure RepairFleet(ARepairRatio: Double; ABlueprints: TShipBlueprintList);

    function GetStatusLabel: string;
    function Clone: TFleet;

    property ID: string read FID write FID;
    property Name: string read FName write FName;
    property OwnerFactionID: string read FOwnerFactionID write FOwnerFactionID;
    property CurrentSystemID: string read FCurrentSystemID write FCurrentSystemID;
    property TargetSystemID: string read FTargetSystemID write FTargetSystemID;
    property ETATurns: Integer read FETATurns write SetETATurns;
    property Doctrine: string read FDoctrine write FDoctrine;
    property PendingTargetSystemID: string read FPendingTargetSystemID write FPendingTargetSystemID;
    property OrderLatencyRemaining: Integer read FOrderLatencyRemaining write SetOrderLatencyRemaining;
    property VisualX: Double read FVisualX write FVisualX;
    property VisualY: Double read FVisualY write FVisualY;
    property Ships: TFleetShipGroupList read FShips;
  end;

  TFleetList = specialize TObjectList<TFleet>;

function FindFleetByID(AList: TFleetList; const AFleetID: string): TFleet;

implementation

function FindFleetByID(AList: TFleetList; const AFleetID: string): TFleet;
var
  I: Integer;
begin
  Result := nil;
  if (AList = nil) or (AFleetID = '') then
    Exit;
  for I := 0 to AList.Count - 1 do
    if AList[I].ID = AFleetID then
      Exit(AList[I]);
end;

{ TFleetShipGroup }

constructor TFleetShipGroup.Create;
begin
  inherited Create;
  Reset;
end;

constructor TFleetShipGroup.Create(const ABlueprintID: string; ACount: Integer;
  ACurrentHP: Double; ACurrentShield: Double);
begin
  inherited Create;
  Reset;
  FBlueprintID := ABlueprintID;
  SetShipCount(ACount);
  SetCurrentHP(ACurrentHP);
  SetCurrentShield(ACurrentShield);
end;

procedure TFleetShipGroup.Reset;
begin
  FID := 0;
  FBlueprintID := '';
  FShipCount := 0;
  FCurrentHP := 0.0;
  FCurrentShield := 0.0;
end;

procedure TFleetShipGroup.SetShipCount(AValue: Integer);
begin
  if AValue < 0 then
    FShipCount := 0
  else
    FShipCount := AValue;

  if FShipCount = 0 then
  begin
    FCurrentHP := 0.0;
    FCurrentShield := 0.0;
  end;
end;

procedure TFleetShipGroup.SetCurrentHP(AValue: Double);
begin
  if AValue < 0.0 then
    FCurrentHP := 0.0
  else
    FCurrentHP := AValue;
end;

procedure TFleetShipGroup.SetCurrentShield(AValue: Double);
begin
  if AValue < 0.0 then
    FCurrentShield := 0.0
  else
    FCurrentShield := AValue;
end;

function TFleetShipGroup.GetMaxTotalHP(ABlueprint: TShipBlueprint): Double;
begin
  if (ABlueprint = nil) or (FShipCount <= 0) then
    Exit(0.0);
  Result := (ABlueprint.HullHP + ABlueprint.ArmorHP) * FShipCount;
end;

function TFleetShipGroup.GetMaxTotalShield(ABlueprint: TShipBlueprint): Double;
begin
  if (ABlueprint = nil) or (FShipCount <= 0) then
    Exit(0.0);
  Result := ABlueprint.ShieldHP * FShipCount;
end;

procedure TFleetShipGroup.SyncToBlueprint(ABlueprint: TShipBlueprint;
  AFullRestore: Boolean);
var
  MaxHP, MaxShield: Double;
begin
  if ABlueprint = nil then
    Exit;

  MaxHP := GetMaxTotalHP(ABlueprint);
  MaxShield := GetMaxTotalShield(ABlueprint);

  if AFullRestore then
  begin
    FCurrentHP := MaxHP;
    FCurrentShield := MaxShield;
  end
  else
  begin
    if FCurrentHP > MaxHP then
      FCurrentHP := MaxHP;
    if FCurrentShield > MaxShield then
      FCurrentShield := MaxShield;
  end;
end;

function TFleetShipGroup.IsDestroyed: Boolean;
begin
  Result := (FShipCount <= 0) or (FCurrentHP <= 0.0);
end;

function TFleetShipGroup.Clone: TFleetShipGroup;
begin
  Result := TFleetShipGroup.Create;
  Result.FID := FID;
  Result.FBlueprintID := FBlueprintID;
  Result.FShipCount := FShipCount;
  Result.FCurrentHP := FCurrentHP;
  Result.FCurrentShield := FCurrentShield;
end;

{ TFleet }

constructor TFleet.Create;
begin
  inherited Create;
  FShips := TFleetShipGroupList.Create(True);
  Reset;
end;

destructor TFleet.Destroy;
begin
  FreeAndNil(FShips);
  inherited Destroy;
end;

procedure TFleet.Reset;
begin
  FID := '';
  FName := '';
  FOwnerFactionID := '';
  FCurrentSystemID := '';
  FTargetSystemID := '';
  FETATurns := 0;
  FDoctrine := 'DefensiveScreen';
  FPendingTargetSystemID := '';
  FOrderLatencyRemaining := 0;
  FVisualX := 0.0;
  FVisualY := 0.0;
  FShips.Clear;
end;

procedure TFleet.ClearShips;
begin
  FShips.Clear;
end;

procedure TFleet.SetETATurns(AValue: Integer);
begin
  if AValue < 0 then
    FETATurns := 0
  else
    FETATurns := AValue;
end;

procedure TFleet.SetOrderLatencyRemaining(AValue: Integer);
begin
  if AValue < 0 then
    FOrderLatencyRemaining := 0
  else
    FOrderLatencyRemaining := AValue;
end;

function TFleet.IsOwnedBy(const AFactionID: string): Boolean;
begin
  Result := (AFactionID <> '') and (FOwnerFactionID = AFactionID);
end;

function TFleet.IsMoving: Boolean;
begin
  Result := (FTargetSystemID <> '') and (FTargetSystemID <> FCurrentSystemID) and (FETATurns > 0);
end;

function TFleet.HasPendingOrder: Boolean;
begin
  Result := (FPendingTargetSystemID <> '') and (FOrderLatencyRemaining > 0);
end;

function TFleet.IsDestroyed: Boolean;
var
  I: Integer;
begin
  Result := True;
  for I := 0 to FShips.Count - 1 do
    if not FShips[I].IsDestroyed then
      Exit(False);
end;

function TFleet.FindShipGroup(const ABlueprintID: string): TFleetShipGroup;
var
  I: Integer;
begin
  Result := nil;
  if ABlueprintID = '' then
    Exit;
  for I := 0 to FShips.Count - 1 do
    if FShips[I].BlueprintID = ABlueprintID then
      Exit(FShips[I]);
end;

function TFleet.AddShips(const ABlueprintID: string; ACount: Integer;
  ABlueprints: TShipBlueprintList): TFleetShipGroup;
var
  BP: TShipBlueprint;
  UnitHP, UnitShield: Double;
begin
  Result := nil;
  if (ABlueprintID = '') or (ACount <= 0) then
    Exit;

  BP := FindBlueprintByID(ABlueprints, ABlueprintID);
  if BP <> nil then
  begin
    UnitHP := BP.HullHP + BP.ArmorHP;
    UnitShield := BP.ShieldHP;
  end
  else
  begin
    UnitHP := 100.0;
    UnitShield := 0.0;
  end;

  Result := FindShipGroup(ABlueprintID);
  if Result = nil then
  begin
    Result := TFleetShipGroup.Create(
      ABlueprintID,
      ACount,
      UnitHP * ACount,
      UnitShield * ACount
    );
    FShips.Add(Result);
  end
  else
  begin
    Result.ShipCount := Result.ShipCount + ACount;
    Result.CurrentHP := Result.CurrentHP + (UnitHP * ACount);
    Result.CurrentShield := Result.CurrentShield + (UnitShield * ACount);
    if BP <> nil then
      Result.SyncToBlueprint(BP, False);
  end;
end;

function TFleet.RemoveShips(const ABlueprintID: string; ACount: Integer;
  ABlueprints: TShipBlueprintList): Boolean;
var
  Group: TFleetShipGroup;
  BP: TShipBlueprint;
  OldCount: Integer;
  Ratio: Double;
begin
  Result := False;
  if (ABlueprintID = '') or (ACount <= 0) then
    Exit;

  Group := FindShipGroup(ABlueprintID);
  if Group = nil then
    Exit;

  OldCount := Group.ShipCount;
  if ACount >= OldCount then
  begin
    FShips.Remove(Group);
    Exit(True);
  end;

  Ratio := (OldCount - ACount) / OldCount;
  Group.ShipCount := OldCount - ACount;
  Group.CurrentHP := Group.CurrentHP * Ratio;
  Group.CurrentShield := Group.CurrentShield * Ratio;

  BP := FindBlueprintByID(ABlueprints, ABlueprintID);
  if BP <> nil then
    Group.SyncToBlueprint(BP, False);

  Result := True;
end;

procedure TFleet.PruneDestroyedGroups;
var
  I: Integer;
begin
  for I := FShips.Count - 1 downto 0 do
    if FShips[I].IsDestroyed then
      FShips.Delete(I);
end;

function TFleet.GetTotalShipCount: Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to FShips.Count - 1 do
    if not FShips[I].IsDestroyed then
      Inc(Result, FShips[I].ShipCount);
end;

function TFleet.GetTotalCommandCost(ABlueprints: TShipBlueprintList): Integer;
var
  I: Integer;
  BP: TShipBlueprint;
begin
  Result := 0;
  for I := 0 to FShips.Count - 1 do
  begin
    if FShips[I].IsDestroyed then
      Continue;
    BP := FindBlueprintByID(ABlueprints, FShips[I].BlueprintID);
    if BP <> nil then
      Inc(Result, BP.CommandCost * FShips[I].ShipCount)
    else
      Inc(Result, FShips[I].ShipCount);
  end;
end;

function TFleet.GetTotalMaintenance(ABlueprints: TShipBlueprintList): Double;
var
  I: Integer;
  BP: TShipBlueprint;
begin
  Result := 0.0;
  for I := 0 to FShips.Count - 1 do
  begin
    if FShips[I].IsDestroyed then
      Continue;
    BP := FindBlueprintByID(ABlueprints, FShips[I].BlueprintID);
    if BP <> nil then
      Result := Result + (BP.MaintenanceCredits * FShips[I].ShipCount);
  end;
end;

function TFleet.GetTotalCombatPower(ABlueprints: TShipBlueprintList): Double;
var
  I: Integer;
  BP: TShipBlueprint;
  MaxHP, HealthRatio: Double;
begin
  Result := 0.0;
  for I := 0 to FShips.Count - 1 do
  begin
    if FShips[I].IsDestroyed then
      Continue;
    BP := FindBlueprintByID(ABlueprints, FShips[I].BlueprintID);
    if BP <> nil then
    begin
      MaxHP := FShips[I].GetMaxTotalHP(BP);
      if MaxHP > 0.0 then
        HealthRatio := EnsureRange(FShips[I].CurrentHP / MaxHP, 0.20, 1.0)
      else
        HealthRatio := 1.0;
      Result := Result + (BP.GetCombatRating * FShips[I].ShipCount * HealthRatio);
    end
    else
      Result := Result + (50.0 * FShips[I].ShipCount);
  end;
end;

function TFleet.GetSlowestSpeedRating(ABlueprints: TShipBlueprintList): Double;
var
  I: Integer;
  BP: TShipBlueprint;
  Spd: Double;
  HasAny: Boolean;
begin
  Result := 1.0;
  HasAny := False;

  for I := 0 to FShips.Count - 1 do
  begin
    if FShips[I].IsDestroyed then
      Continue;
    BP := FindBlueprintByID(ABlueprints, FShips[I].BlueprintID);
    if BP <> nil then
    begin
      Spd := BP.GetSpeedRating;
      if (not HasAny) or (Spd < Result) then
      begin
        Result := Spd;
        HasAny := True;
      end;
    end;
  end;
end;

function TFleet.GetMaxLatencyReduction(ABlueprints: TShipBlueprintList): Integer;
var
  I: Integer;
  BP: TShipBlueprint;
begin
  Result := 0;
  for I := 0 to FShips.Count - 1 do
  begin
    if FShips[I].IsDestroyed then
      Continue;
    BP := FindBlueprintByID(ABlueprints, FShips[I].BlueprintID);
    if (BP <> nil) and (BP.LatencyReduction > Result) then
      Result := BP.LatencyReduction;
  end;
end;

function TFleet.GetMaxSensorRange(ABlueprints: TShipBlueprintList): Integer;
var
  I: Integer;
  BP: TShipBlueprint;
begin
  Result := 2;
  for I := 0 to FShips.Count - 1 do
  begin
    if FShips[I].IsDestroyed then
      Continue;
    BP := FindBlueprintByID(ABlueprints, FShips[I].BlueprintID);
    if (BP <> nil) and (BP.SensorRange > Result) then
      Result := BP.SensorRange;
  end;
end;

function TFleet.CalculateTransitTurns(AHopWeight: Integer;
  ABlueprints: TShipBlueprintList): Integer;
var
  Speed: Double;
  RawTurns: Double;
begin
  Speed := Max(0.5, GetSlowestSpeedRating(ABlueprints));
  RawTurns := Max(1, AHopWeight) / Speed;
  Result := Max(FLEET_BASE_TRANSIT_TURNS, Ceil(RawTurns));
end;

procedure TFleet.QueueMoveOrder(const ATargetSystemID: string;
  ALatencyTurns: Integer; ATransitTurns: Integer);
begin
  if (ATargetSystemID = '') or (ATargetSystemID = FCurrentSystemID) then
    Exit;

  if ALatencyTurns <= 0 then
    IssueImmediateMoveOrder(ATargetSystemID, ATransitTurns)
  else
  begin
    FPendingTargetSystemID := ATargetSystemID;
    FOrderLatencyRemaining := ALatencyTurns;
  end;
end;

procedure TFleet.IssueImmediateMoveOrder(const ATargetSystemID: string;
  ATransitTurns: Integer);
begin
  if (ATargetSystemID = '') or (ATargetSystemID = FCurrentSystemID) then
    Exit;

  FTargetSystemID := ATargetSystemID;
  FETATurns := Max(FLEET_BASE_TRANSIT_TURNS, ATransitTurns);
  FPendingTargetSystemID := '';
  FOrderLatencyRemaining := 0;
end;

procedure TFleet.CancelOrders;
begin
  FTargetSystemID := '';
  FETATurns := 0;
  FPendingTargetSystemID := '';
  FOrderLatencyRemaining := 0;
end;

function TFleet.AdvanceOrderLatency(ATransitTurns: Integer): Boolean;
begin
  Result := False;
  if not HasPendingOrder then
    Exit;

  Dec(FOrderLatencyRemaining);
  if FOrderLatencyRemaining <= 0 then
  begin
    IssueImmediateMoveOrder(FPendingTargetSystemID, ATransitTurns);
    Result := True;
  end;
end;

function TFleet.AdvanceTransit: Boolean;
begin
  Result := False;
  if not IsMoving then
    Exit;

  Dec(FETATurns);
  if FETATurns <= 0 then
  begin
    FCurrentSystemID := FTargetSystemID;
    FTargetSystemID := '';
    FETATurns := 0;
    Result := True;
  end;
end;

procedure TFleet.RegenerateShields(ABlueprints: TShipBlueprintList);
var
  I: Integer;
  BP: TShipBlueprint;
  MaxShield, RegenAmt: Double;
begin
  for I := 0 to FShips.Count - 1 do
  begin
    if FShips[I].IsDestroyed then
      Continue;
    BP := FindBlueprintByID(ABlueprints, FShips[I].BlueprintID);
    if BP = nil then
      Continue;
    MaxShield := FShips[I].GetMaxTotalShield(BP);
    if MaxShield <= 0.0 then
      Continue;
    RegenAmt := Max(BP.ShieldRegen * FShips[I].ShipCount, MaxShield * 0.25);
    FShips[I].CurrentShield := Min(MaxShield, FShips[I].CurrentShield + RegenAmt);
  end;
end;

procedure TFleet.RepairFleet(ARepairRatio: Double;
  ABlueprints: TShipBlueprintList);
var
  I: Integer;
  BP: TShipBlueprint;
  MaxHP, MaxShield: Double;
  ClampedRatio: Double;
begin
  ClampedRatio := EnsureRange(ARepairRatio, 0.0, 1.0);
  if ClampedRatio <= 0.0 then
    Exit;

  for I := 0 to FShips.Count - 1 do
  begin
    if FShips[I].IsDestroyed then
      Continue;
    BP := FindBlueprintByID(ABlueprints, FShips[I].BlueprintID);
    if BP = nil then
      Continue;

    MaxHP := FShips[I].GetMaxTotalHP(BP);
    MaxShield := FShips[I].GetMaxTotalShield(BP);

    FShips[I].CurrentHP := Min(MaxHP, FShips[I].CurrentHP + (MaxHP * ClampedRatio));
    FShips[I].CurrentShield := MaxShield;
  end;
end;

function TFleet.GetStatusLabel: string;
begin
  if IsDestroyed then
    Result := 'DESTROYED'
  else if IsMoving then
    Result := Format('ETA %d TURNS', [FETATurns])
  else if HasPendingOrder then
    Result := Format('ORDER T-%d', [FOrderLatencyRemaining])
  else
    Result := 'ORBITING';
end;

function TFleet.Clone: TFleet;
var
  I: Integer;
begin
  Result := TFleet.Create;
  Result.FID := FID;
  Result.FName := FName;
  Result.FOwnerFactionID := FOwnerFactionID;
  Result.FCurrentSystemID := FCurrentSystemID;
  Result.FTargetSystemID := FTargetSystemID;
  Result.FETATurns := FETATurns;
  Result.FDoctrine := FDoctrine;
  Result.FPendingTargetSystemID := FPendingTargetSystemID;
  Result.FOrderLatencyRemaining := FOrderLatencyRemaining;
  Result.FVisualX := FVisualX;
  Result.FVisualY := FVisualY;

  for I := 0 to FShips.Count - 1 do
    Result.FShips.Add(FShips[I].Clone);
end;

end.

