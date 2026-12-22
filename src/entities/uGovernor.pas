unit uGovernor;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, fgl, uConstants;

type
  { TGovernor }

  TGovernor = class
  private
    FID: string;
    FName: string;
    FFactionID: string;
    FAssignedSystemID: string;
    FCompetence: Integer;
    FIdeology: string;
    FLoyalty: Double;
    FCorruption: Double;
    FIsRebellious: Boolean;

    procedure SetCompetence(AValue: Integer);
    procedure SetLoyalty(AValue: Double);
    procedure SetCorruption(AValue: Double);
  public
    constructor Create; overload;
    constructor Create(const AID, AName, AFactionID, AAssignedSystemID,
      AIdeology: string; ACompetence: Integer; ALoyalty, ACorruption: Double;
      AIsRebellious: Boolean = False); overload;

    function IsAssigned: Boolean; inline;
    function IsOwnedBy(const AFactionID: string): Boolean; inline;
    function IsUnrest: Boolean; inline;
    function IsStable: Boolean; inline;
    function GetStatusLabel: string;
    function GetSalaryCredits: Double; inline;
    function GetCompetenceFactor: Double; inline;
    function GetCorruptionTaxFactor: Double; inline;

    procedure ApplyLoyaltyDelta(ADelta: Double); inline;
    procedure ApplyCorruptionDelta(ADelta: Double); inline;
    procedure AssignToSystem(const ASystemID: string); inline;
    procedure Unassign; inline;

    property ID: string read FID write FID;
    property Name: string read FName write FName;
    property FactionID: string read FFactionID write FFactionID;
    property AssignedSystemID: string read FAssignedSystemID write FAssignedSystemID;
    property Competence: Integer read FCompetence write SetCompetence;
    property Ideology: string read FIdeology write FIdeology;
    property Loyalty: Double read FLoyalty write SetLoyalty;
    property Corruption: Double read FCorruption write SetCorruption;
    property IsRebellious: Boolean read FIsRebellious write FIsRebellious;
  end;

  TGovernorList = specialize TFPGObjectList<TGovernor>;

function FindGovernorByID(AList: TGovernorList;
  const AGovernorID: string): TGovernor;
function FindGovernorBySystemID(AList: TGovernorList;
  const ASystemID: string): TGovernor;

implementation

function FindGovernorByID(AList: TGovernorList;
  const AGovernorID: string): TGovernor;
var
  I: Integer;
begin
  Result := nil;
  if (AList = nil) or (AGovernorID = '') then
    Exit;
  for I := 0 to AList.Count - 1 do
    if AList[I].ID = AGovernorID then
      Exit(AList[I]);
end;

function FindGovernorBySystemID(AList: TGovernorList;
  const ASystemID: string): TGovernor;
var
  I: Integer;
begin
  Result := nil;
  if (AList = nil) or (ASystemID = '') then
    Exit;
  for I := 0 to AList.Count - 1 do
    if AList[I].AssignedSystemID = ASystemID then
      Exit(AList[I]);
end;

{ TGovernor }

constructor TGovernor.Create;
begin
  inherited Create;
  FID := '';
  FName := '';
  FFactionID := '';
  FAssignedSystemID := '';
  FCompetence := 3;
  FIdeology := 'Technocrat';
  FLoyalty := 75.0;
  FCorruption := 10.0;
  FIsRebellious := False;
end;

constructor TGovernor.Create(const AID, AName, AFactionID, AAssignedSystemID,
  AIdeology: string; ACompetence: Integer; ALoyalty, ACorruption: Double;
  AIsRebellious: Boolean);
begin
  inherited Create;
  FID := AID;
  FName := AName;
  FFactionID := AFactionID;
  FAssignedSystemID := AAssignedSystemID;
  FIdeology := AIdeology;
  SetCompetence(ACompetence);
  SetLoyalty(ALoyalty);
  SetCorruption(ACorruption);
  FIsRebellious := AIsRebellious;
end;

procedure TGovernor.SetCompetence(AValue: Integer);
begin
  FCompetence := EnsureRange(AValue, GOV_COMPETENCE_MIN, GOV_COMPETENCE_MAX);
end;

procedure TGovernor.SetLoyalty(AValue: Double);
begin
  FLoyalty := EnsureRange(AValue, GOV_LOYALTY_MIN, GOV_LOYALTY_MAX);
end;

procedure TGovernor.SetCorruption(AValue: Double);
begin
  FCorruption := EnsureRange(AValue, GOV_CORRUPTION_MIN, GOV_CORRUPTION_MAX);
end;

function TGovernor.IsAssigned: Boolean;
begin
  Result := FAssignedSystemID <> '';
end;

function TGovernor.IsOwnedBy(const AFactionID: string): Boolean;
begin
  Result := (AFactionID <> '') and (FFactionID = AFactionID);
end;

function TGovernor.IsUnrest: Boolean;
begin
  Result := (not FIsRebellious) and (FLoyalty < GOV_LOYALTY_UNREST_MAX);
end;

function TGovernor.IsStable: Boolean;
begin
  Result := (not FIsRebellious) and (FLoyalty >= GOV_LOYALTY_STABLE_MIN);
end;

function TGovernor.GetStatusLabel: string;
begin
  if FAssignedSystemID = '' then
    Result := 'UNASSIGNED'
  else if FIsRebellious then
    Result := 'REBELLIOUS'
  else if FLoyalty < GOV_LOYALTY_UNREST_MAX then
    Result := 'UNREST'
  else if FLoyalty < GOV_LOYALTY_STABLE_MIN then
    Result := 'WAVERING'
  else
    Result := 'LOYAL';
end;

function TGovernor.GetSalaryCredits: Double;
begin
  Result := GOV_BASE_SALARY_CREDITS + (FCompetence * 4.0);
end;

function TGovernor.GetCompetenceFactor: Double;
begin
  Result := 1.0 + ((FCompetence - 2) * GOV_COMPETENCE_OUTPUT_STEP);
end;

function TGovernor.GetCorruptionTaxFactor: Double;
begin
  Result := 1.0 - EnsureRange(FCorruption * GOV_CORRUPTION_TAX_PENALTY, 0.0, 0.65);
end;

procedure TGovernor.ApplyLoyaltyDelta(ADelta: Double);
begin
  SetLoyalty(FLoyalty + ADelta);
end;

procedure TGovernor.ApplyCorruptionDelta(ADelta: Double);
begin
  SetCorruption(FCorruption + ADelta);
end;

procedure TGovernor.AssignToSystem(const ASystemID: string);
begin
  FAssignedSystemID := ASystemID;
end;

procedure TGovernor.Unassign;
begin
  FAssignedSystemID := '';
  FIsRebellious := False;
end;

end.

