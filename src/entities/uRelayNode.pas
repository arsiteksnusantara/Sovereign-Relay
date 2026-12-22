unit uRelayNode;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Generics.Collections, uConstants;

type
  { TRelayNode }

  TRelayNode = class
  private
    FID: string;
    FName: string;
    FOwnerFactionID: string;
    FSystemID: string;
    FX: Double;
    FY: Double;
    FSignalRadius: Double;
    FLatencyReduction: Integer;
    FIntegrity: Double;
    FStatus: string;
    FMaintenanceCredits: Double;
    FIsQuantum: Boolean;

    procedure SetIntegrity(AValue: Double);
    procedure SetSignalRadius(AValue: Double);
    procedure SetLatencyReduction(AValue: Integer);
    procedure SetStatus(const AValue: string);
  public
    constructor Create;
    procedure Reset;

    procedure RefreshStatus;
    procedure ApplyDamage(AAmount: Double);
    procedure Repair(AAmount: Double = RELAY_REPAIR_AMOUNT);
    procedure CaptureBy(const ANewOwnerFactionID: string;
      AIntegrityPenalty: Double = 25.0);

    function IsOwnedBy(const AFactionID: string): Boolean;
    function IsActive: Boolean;
    function IsDegraded: Boolean;
    function IsOffline: Boolean;
    function IsOperational: Boolean;

    function DistanceTo(AX, AY: Double): Double;
    function CoversPoint(AX, AY: Double; ARangeBonus: Double = 0.0): Boolean;
    function GetEffectiveRadius(ARangeBonus: Double = 0.0): Double;
    function GetEffectiveLatencyReduction: Integer;
    function GetStatusLabel: string;

    function Clone: TRelayNode;

    property ID: string read FID write FID;
    property Name: string read FName write FName;
    property OwnerFactionID: string read FOwnerFactionID write FOwnerFactionID;
    property SystemID: string read FSystemID write FSystemID;
    property X: Double read FX write FX;
    property Y: Double read FY write FY;
    property SignalRadius: Double read FSignalRadius write SetSignalRadius;
    property LatencyReduction: Integer read FLatencyReduction write SetLatencyReduction;
    property Integrity: Double read FIntegrity write SetIntegrity;
    property Status: string read FStatus write SetStatus;
    property MaintenanceCredits: Double read FMaintenanceCredits write FMaintenanceCredits;
    property IsQuantum: Boolean read FIsQuantum write FIsQuantum;
  end;

  TRelayNodeList = specialize TObjectList<TRelayNode>;

implementation

{ TRelayNode }

constructor TRelayNode.Create;
begin
  inherited Create;
  Reset;
end;

procedure TRelayNode.Reset;
begin
  FID := '';
  FName := '';
  FOwnerFactionID := '';
  FSystemID := '';
  FX := 0.0;
  FY := 0.0;
  FSignalRadius := RELAY_DEFAULT_RADIUS;
  FLatencyReduction := RELAY_DEFAULT_REDUCTION;
  FIntegrity := 100.0;
  FStatus := STATUS_RELAY_ACTIVE;
  FMaintenanceCredits := RELAY_DEFAULT_MAINTENANCE;
  FIsQuantum := False;
end;

procedure TRelayNode.SetIntegrity(AValue: Double);
begin
  if AValue < 0.0 then
    FIntegrity := 0.0
  else if AValue > 100.0 then
    FIntegrity := 100.0
  else
    FIntegrity := AValue;

  RefreshStatus;
end;

procedure TRelayNode.SetSignalRadius(AValue: Double);
begin
  if AValue < 0.0 then
    FSignalRadius := 0.0
  else
    FSignalRadius := AValue;
end;

procedure TRelayNode.SetLatencyReduction(AValue: Integer);
begin
  if AValue < 0 then
    FLatencyReduction := 0
  else
    FLatencyReduction := AValue;
end;

procedure TRelayNode.SetStatus(const AValue: string);
var
  Key: string;
begin
  Key := UpperCase(Trim(AValue));
  if (Key = STATUS_RELAY_ACTIVE) or
     (Key = STATUS_RELAY_DEGRADED) or
     (Key = STATUS_RELAY_OFFLINE) then
    FStatus := Key
  else
    RefreshStatus;
end;

procedure TRelayNode.RefreshStatus;
begin
  if FIntegrity < RELAY_THRESHOLD_OFFLINE then
    FStatus := STATUS_RELAY_OFFLINE
  else if FIntegrity < RELAY_THRESHOLD_DEGRADED then
    FStatus := STATUS_RELAY_DEGRADED
  else
    FStatus := STATUS_RELAY_ACTIVE;
end;

procedure TRelayNode.ApplyDamage(AAmount: Double);
begin
  if AAmount <= 0.0 then
    Exit;
  SetIntegrity(FIntegrity - AAmount);
end;

procedure TRelayNode.Repair(AAmount: Double);
begin
  if AAmount <= 0.0 then
    Exit;
  SetIntegrity(FIntegrity + AAmount);
end;

procedure TRelayNode.CaptureBy(const ANewOwnerFactionID: string;
  AIntegrityPenalty: Double);
begin
  FOwnerFactionID := ANewOwnerFactionID;
  if AIntegrityPenalty > 0.0 then
    SetIntegrity(FIntegrity - AIntegrityPenalty);
end;

function TRelayNode.IsOwnedBy(const AFactionID: string): Boolean;
begin
  Result := (AFactionID <> '') and (FOwnerFactionID = AFactionID);
end;

function TRelayNode.IsActive: Boolean;
begin
  Result := FStatus = STATUS_RELAY_ACTIVE;
end;

function TRelayNode.IsDegraded: Boolean;
begin
  Result := FStatus = STATUS_RELAY_DEGRADED;
end;

function TRelayNode.IsOffline: Boolean;
begin
  Result := FStatus = STATUS_RELAY_OFFLINE;
end;

function TRelayNode.IsOperational: Boolean;
begin
  Result := not IsOffline;
end;

function TRelayNode.DistanceTo(AX, AY: Double): Double;
var
  DX, DY: Double;
begin
  DX := FX - AX;
  DY := FY - AY;
  Result := Sqrt((DX * DX) + (DY * DY));
end;

function TRelayNode.GetEffectiveRadius(ARangeBonus: Double): Double;
var
  BaseRadius: Double;
begin
  if IsOffline then
    Exit(0.0);

  BaseRadius := Max(0.0, FSignalRadius + ARangeBonus);
  if IsDegraded then
    Result := BaseRadius * 0.70
  else
    Result := BaseRadius;
end;

function TRelayNode.CoversPoint(AX, AY: Double; ARangeBonus: Double): Boolean;
var
  EffRadius: Double;
begin
  EffRadius := GetEffectiveRadius(ARangeBonus);
  if EffRadius <= 0.0 then
    Exit(False);
  Result := DistanceTo(AX, AY) <= EffRadius;
end;

function TRelayNode.GetEffectiveLatencyReduction: Integer;
begin
  if IsOffline then
    Exit(0);

  if FIsQuantum and IsActive then
    Exit(LATENCY_MAX_TURNS);

  if IsDegraded then
    Result := Max(0, FLatencyReduction - 1)
  else
    Result := FLatencyReduction;
end;

function TRelayNode.GetStatusLabel: string;
begin
  if FIsQuantum and IsActive then
    Result := 'QUANTUM ACTIVE'
  else
    Result := FStatus;
end;

function TRelayNode.Clone: TRelayNode;
begin
  Result := TRelayNode.Create;
  Result.FID := FID;
  Result.FName := FName;
  Result.FOwnerFactionID := FOwnerFactionID;
  Result.FSystemID := FSystemID;
  Result.FX := FX;
  Result.FY := FY;
  Result.FSignalRadius := FSignalRadius;
  Result.FLatencyReduction := FLatencyReduction;
  Result.FIntegrity := FIntegrity;
  Result.FStatus := FStatus;
  Result.FMaintenanceCredits := FMaintenanceCredits;
  Result.FIsQuantum := FIsQuantum;
end;

end.

