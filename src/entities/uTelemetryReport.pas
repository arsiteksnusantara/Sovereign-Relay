unit uTelemetryReport;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Generics.Collections, uConstants;

type
  { TTelemetryReport }

  TTelemetryReport = class
  private
    FID: string;
    FFactionID: string;
    FSeverity: string;
    FCategory: string;
    FTitle: string;
    FBody: string;
    FSystemID: string;
    FTurnOccurred: Integer;
    FTurnArrival: Integer;
    FIsRead: Boolean;
    FIsArchived: Boolean;

    procedure SetSeverity(const AValue: string);
    procedure SetCategory(const AValue: string);
    procedure SetTurnOccurred(AValue: Integer);
    procedure SetTurnArrival(AValue: Integer);
  public
    constructor Create; overload;
    constructor Create(const AID, AFactionID, ASeverity, ACategory,
      ATitle, ABody, ASystemID: string;
      ATurnOccurred, ALatencyTurns: Integer); overload;

    procedure Reset;

    function GetDelayTurns: Integer;
    function GetDelayTag: string;
    function GetStatusFooter: string;
    function GetSeverityRank: Integer;

    function IsVisibleAtTurn(ACurrentTurn: Integer): Boolean;
    function IsInTransitAtTurn(ACurrentTurn: Integer): Boolean;
    function IsArrivingAtTurn(ACurrentTurn: Integer): Boolean;

    function IsCritical: Boolean;
    function IsWarning: Boolean;
    function IsSuccess: Boolean;
    function IsInfo: Boolean;
    function HasSystemRef: Boolean;

    procedure MarkAsRead;
    procedure Archive;

    function Clone: TTelemetryReport;

    property ID: string read FID write FID;
    property FactionID: string read FFactionID write FFactionID;
    property Severity: string read FSeverity write SetSeverity;
    property Category: string read FCategory write SetCategory;
    property Title: string read FTitle write FTitle;
    property Body: string read FBody write FBody;
    property SystemID: string read FSystemID write FSystemID;
    property TurnOccurred: Integer read FTurnOccurred write SetTurnOccurred;
    property TurnArrival: Integer read FTurnArrival write SetTurnArrival;
    property IsRead: Boolean read FIsRead write FIsRead;
    property IsArchived: Boolean read FIsArchived write FIsArchived;
  end;

  TTelemetryReportList = specialize TObjectList<TTelemetryReport>;

function FindTelemetryReportByID(AList: TTelemetryReportList;
  const AReportID: string): TTelemetryReport;
function CountUnreadTelemetry(AList: TTelemetryReportList;
  const AFactionID: string; ACurrentTurn: Integer): Integer;
function HasCriticalArrival(AList: TTelemetryReportList;
  const AFactionID: string; ACurrentTurn: Integer): Boolean;

implementation

function FindTelemetryReportByID(AList: TTelemetryReportList;
  const AReportID: string): TTelemetryReport;
var
  I: Integer;
begin
  Result := nil;
  if (AList = nil) or (AReportID = '') then
    Exit;
  for I := 0 to AList.Count - 1 do
    if AList[I].ID = AReportID then
      Exit(AList[I]);
end;

function CountUnreadTelemetry(AList: TTelemetryReportList;
  const AFactionID: string; ACurrentTurn: Integer): Integer;
var
  I: Integer;
  Item: TTelemetryReport;
begin
  Result := 0;
  if (AList = nil) or (AFactionID = '') then
    Exit;

  for I := 0 to AList.Count - 1 do
  begin
    Item := AList[I];
    if (Item.FactionID = AFactionID) and
       Item.IsVisibleAtTurn(ACurrentTurn) and
       (not Item.IsRead) then
      Inc(Result);
  end;
end;

function HasCriticalArrival(AList: TTelemetryReportList;
  const AFactionID: string; ACurrentTurn: Integer): Boolean;
var
  I: Integer;
  Item: TTelemetryReport;
begin
  Result := False;
  if (AList = nil) or (AFactionID = '') then
    Exit;

  for I := 0 to AList.Count - 1 do
  begin
    Item := AList[I];
    if (Item.FactionID = AFactionID) and
       Item.IsArrivingAtTurn(ACurrentTurn) and
       Item.IsCritical then
      Exit(True);
  end;
end;

{ TTelemetryReport }

constructor TTelemetryReport.Create;
begin
  inherited Create;
  Reset;
end;

constructor TTelemetryReport.Create(const AID, AFactionID, ASeverity, ACategory,
  ATitle, ABody, ASystemID: string; ATurnOccurred, ALatencyTurns: Integer);
begin
  inherited Create;
  Reset;
  FID := AID;
  FFactionID := AFactionID;
  SetSeverity(ASeverity);
  SetCategory(ACategory);
  FTitle := ATitle;
  FBody := ABody;
  FSystemID := ASystemID;
  SetTurnOccurred(ATurnOccurred);
  SetTurnArrival(FTurnOccurred + Max(0, ALatencyTurns));
end;

procedure TTelemetryReport.Reset;
begin
  FID := '';
  FFactionID := '';
  FSeverity := SEVERITY_INFO;
  FCategory := CATEGORY_COMMAND;
  FTitle := '';
  FBody := '';
  FSystemID := '';
  FTurnOccurred := DEFAULT_STARTING_TURN;
  FTurnArrival := DEFAULT_STARTING_TURN;
  FIsRead := False;
  FIsArchived := False;
end;

procedure TTelemetryReport.SetSeverity(const AValue: string);
var
  Key: string;
begin
  Key := UpperCase(Trim(AValue));
  if (Key = SEVERITY_INFO) or
     (Key = SEVERITY_SUCCESS) or
     (Key = SEVERITY_WARNING) or
     (Key = SEVERITY_CRITICAL) then
    FSeverity := Key
  else
    FSeverity := SEVERITY_INFO;
end;

procedure TTelemetryReport.SetCategory(const AValue: string);
var
  Key: string;
begin
  Key := UpperCase(Trim(AValue));
  if (Key = CATEGORY_COMMAND) or
     (Key = CATEGORY_COMBAT) or
     (Key = CATEGORY_GOVERNANCE) or
     (Key = CATEGORY_RELAY) or
     (Key = CATEGORY_ECONOMY) or
     (Key = CATEGORY_INTEL) or
     (Key = CATEGORY_SENATE) then
    FCategory := Key
  else
    FCategory := CATEGORY_COMMAND;
end;

procedure TTelemetryReport.SetTurnOccurred(AValue: Integer);
begin
  if AValue < 1 then
    FTurnOccurred := 1
  else
    FTurnOccurred := AValue;

  if FTurnArrival < FTurnOccurred then
    FTurnArrival := FTurnOccurred;
end;

procedure TTelemetryReport.SetTurnArrival(AValue: Integer);
begin
  if AValue < FTurnOccurred then
    FTurnArrival := FTurnOccurred
  else
    FTurnArrival := AValue;
end;

function TTelemetryReport.GetDelayTurns: Integer;
begin
  Result := Max(0, FTurnArrival - FTurnOccurred);
end;

function TTelemetryReport.GetDelayTag: string;
var
  Delay: Integer;
begin
  Delay := GetDelayTurns;
  if Delay <= 0 then
    Result := '[T-0 SYNC]'
  else
    Result := Format('[T-%d DELAY]', [Delay]);
end;

function TTelemetryReport.GetStatusFooter: string;
begin
  if FSeverity = SEVERITY_CRITICAL then
    Result := 'RED / CRITICAL'
  else if FSeverity = SEVERITY_WARNING then
    Result := 'AMBER / ' + FCategory
  else if FSeverity = SEVERITY_SUCCESS then
    Result := 'GREEN / ' + FCategory
  else
    Result := 'CYAN / ' + FCategory;
end;

function TTelemetryReport.GetSeverityRank: Integer;
begin
  if FSeverity = SEVERITY_CRITICAL then
    Result := 4
  else if FSeverity = SEVERITY_WARNING then
    Result := 3
  else if FSeverity = SEVERITY_SUCCESS then
    Result := 2
  else
    Result := 1;
end;

function TTelemetryReport.IsVisibleAtTurn(ACurrentTurn: Integer): Boolean;
begin
  Result := (not FIsArchived) and (FTurnArrival <= ACurrentTurn);
end;

function TTelemetryReport.IsInTransitAtTurn(ACurrentTurn: Integer): Boolean;
begin
  Result := (not FIsArchived) and (FTurnArrival > ACurrentTurn);
end;

function TTelemetryReport.IsArrivingAtTurn(ACurrentTurn: Integer): Boolean;
begin
  Result := (not FIsArchived) and (FTurnArrival = ACurrentTurn);
end;

function TTelemetryReport.IsCritical: Boolean;
begin
  Result := FSeverity = SEVERITY_CRITICAL;
end;

function TTelemetryReport.IsWarning: Boolean;
begin
  Result := FSeverity = SEVERITY_WARNING;
end;

function TTelemetryReport.IsSuccess: Boolean;
begin
  Result := FSeverity = SEVERITY_SUCCESS;
end;

function TTelemetryReport.IsInfo: Boolean;
begin
  Result := FSeverity = SEVERITY_INFO;
end;

function TTelemetryReport.HasSystemRef: Boolean;
begin
  Result := Trim(FSystemID) <> '';
end;

procedure TTelemetryReport.MarkAsRead;
begin
  FIsRead := True;
end;

procedure TTelemetryReport.Archive;
begin
  FIsArchived := True;
  FIsRead := True;
end;

function TTelemetryReport.Clone: TTelemetryReport;
begin
  Result := TTelemetryReport.Create;
  Result.FID := FID;
  Result.FFactionID := FFactionID;
  Result.FSeverity := FSeverity;
  Result.FCategory := FCategory;
  Result.FTitle := FTitle;
  Result.FBody := FBody;
  Result.FSystemID := FSystemID;
  Result.FTurnOccurred := FTurnOccurred;
  Result.FTurnArrival := FTurnArrival;
  Result.FIsRead := FIsRead;
  Result.FIsArchived := FIsArchived;
end;

end.

