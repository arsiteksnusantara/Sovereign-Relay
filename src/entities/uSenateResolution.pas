unit uSenateResolution;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, fgl, uConstants;

type
  { TSenateVote }

  TSenateVote = class
  private
    FFactionID: string;
    FVoteChoice: string;
    FLeverageCommitted: Integer;

    procedure SetVoteChoice(const AValue: string);
    procedure SetLeverageCommitted(AValue: Integer);
  public
    constructor Create; overload;
    constructor Create(const AFactionID, AVoteChoice: string;
      ALeverageCommitted: Integer = 0); overload;

    function GetBonusVotes: Integer; inline;
    function IsFor: Boolean; inline;
    function IsAgainst: Boolean; inline;
    function IsAbstain: Boolean; inline;

    property FactionID: string read FFactionID write FFactionID;
    property VoteChoice: string read FVoteChoice write SetVoteChoice;
    property LeverageCommitted: Integer read FLeverageCommitted write SetLeverageCommitted;
  end;

  TSenateVoteList = specialize TFPGObjectList<TSenateVote>;

  { TSenateResolution }

  TSenateResolution = class
  private
    FID: string;
    FCode: string;
    FTitle: string;
    FDescription: string;
    FCategory: string;
    FStatus: string;
    FEffectJSON: string;
    FProposedTurn: Integer;
    FEnactedTurn: Integer;
    FExpiresTurn: Integer;
    FVotesFor: Integer;
    FVotesAgainst: Integer;
    FVotes: TSenateVoteList;
  public
    constructor Create; overload;
    constructor Create(const AID, ACode, ATitle, ADescription, ACategory,
      AEffectJSON: string; const AStatus: string = RES_STATUS_UPCOMING); overload;
    destructor Destroy; override;

    function FindVote(const AFactionID: string): TSenateVote;
    function HasFactionVoted(const AFactionID: string): Boolean; inline;
    procedure SetVote(const AFactionID, AVoteChoice: string;
      ALeverageCommitted: Integer = 0);
    function RemoveVote(const AFactionID: string): Boolean;
    procedure ClearVotes; inline;

    function IsActive: Boolean; inline;
    function IsPassed: Boolean; inline;
    function IsUpcoming: Boolean; inline;
    function IsInEffectAtTurn(ATurn: Integer): Boolean; inline;
    function GetRemainingDuration(ACurrentTurn: Integer): Integer; inline;

    property ID: string read FID write FID;
    property Code: string read FCode write FCode;
    property Title: string read FTitle write FTitle;
    property Description: string read FDescription write FDescription;
    property Category: string read FCategory write FCategory;
    property Status: string read FStatus write FStatus;
    property EffectJSON: string read FEffectJSON write FEffectJSON;
    property ProposedTurn: Integer read FProposedTurn write FProposedTurn;
    property EnactedTurn: Integer read FEnactedTurn write FEnactedTurn;
    property ExpiresTurn: Integer read FExpiresTurn write FExpiresTurn;
    property VotesFor: Integer read FVotesFor write FVotesFor;
    property VotesAgainst: Integer read FVotesAgainst write FVotesAgainst;
    property Votes: TSenateVoteList read FVotes;
  end;

  TSenateResolutionList = specialize TFPGObjectList<TSenateResolution>;

function FindResolutionByID(AList: TSenateResolutionList;
  const AResolutionID: string): TSenateResolution;
function FindActiveResolution(AList: TSenateResolutionList): TSenateResolution;

implementation

function FindResolutionByID(AList: TSenateResolutionList;
  const AResolutionID: string): TSenateResolution;
var
  I: Integer;
begin
  Result := nil;
  if (AList = nil) or (AResolutionID = '') then
    Exit;
  for I := 0 to AList.Count - 1 do
    if AList[I].ID = AResolutionID then
      Exit(AList[I]);
end;

function FindActiveResolution(AList: TSenateResolutionList): TSenateResolution;
var
  I: Integer;
begin
  Result := nil;
  if AList = nil then
    Exit;
  for I := 0 to AList.Count - 1 do
    if AList[I].Status = RES_STATUS_ACTIVE then
      Exit(AList[I]);
end;

{ TSenateVote }

constructor TSenateVote.Create;
begin
  inherited Create;
  FFactionID := '';
  FVoteChoice := VOTE_CHOICE_ABSTAIN;
  FLeverageCommitted := 0;
end;

constructor TSenateVote.Create(const AFactionID, AVoteChoice: string;
  ALeverageCommitted: Integer);
begin
  inherited Create;
  FFactionID := AFactionID;
  SetVoteChoice(AVoteChoice);
  SetLeverageCommitted(ALeverageCommitted);
end;

procedure TSenateVote.SetVoteChoice(const AValue: string);
var
  Key: string;
begin
  Key := UpperCase(Trim(AValue));
  if (Key = VOTE_CHOICE_FOR) or (Key = VOTE_CHOICE_AGAINST) then
    FVoteChoice := Key
  else
    FVoteChoice := VOTE_CHOICE_ABSTAIN;
end;

procedure TSenateVote.SetLeverageCommitted(AValue: Integer);
begin
  if AValue < 0 then
    FLeverageCommitted := 0
  else
    FLeverageCommitted := AValue;
end;

function TSenateVote.GetBonusVotes: Integer;
begin
  if LEVERAGE_PER_SENATE_VOTE > 0 then
    Result := FLeverageCommitted div LEVERAGE_PER_SENATE_VOTE
  else
    Result := 0;
end;

function TSenateVote.IsFor: Boolean;
begin
  Result := FVoteChoice = VOTE_CHOICE_FOR;
end;

function TSenateVote.IsAgainst: Boolean;
begin
  Result := FVoteChoice = VOTE_CHOICE_AGAINST;
end;

function TSenateVote.IsAbstain: Boolean;
begin
  Result := FVoteChoice = VOTE_CHOICE_ABSTAIN;
end;

{ TSenateResolution }

constructor TSenateResolution.Create;
begin
  inherited Create;
  FID := '';
  FCode := '';
  FTitle := '';
  FDescription := '';
  FCategory := 'ECONOMY';
  FStatus := RES_STATUS_UPCOMING;
  FEffectJSON := '{}';
  FProposedTurn := 0;
  FEnactedTurn := 0;
  FExpiresTurn := 0;
  FVotesFor := 0;
  FVotesAgainst := 0;
  FVotes := TSenateVoteList.Create(True);
end;

constructor TSenateResolution.Create(const AID, ACode, ATitle, ADescription,
  ACategory, AEffectJSON: string; const AStatus: string);
begin
  Create;
  FID := AID;
  FCode := ACode;
  FTitle := ATitle;
  FDescription := ADescription;
  FCategory := ACategory;
  FEffectJSON := AEffectJSON;
  if AStatus <> '' then
    FStatus := AStatus;
end;

destructor TSenateResolution.Destroy;
begin
  FreeAndNil(FVotes);
  inherited Destroy;
end;

function TSenateResolution.FindVote(const AFactionID: string): TSenateVote;
var
  I: Integer;
begin
  Result := nil;
  if AFactionID = '' then
    Exit;
  for I := 0 to FVotes.Count - 1 do
    if FVotes[I].FactionID = AFactionID then
      Exit(FVotes[I]);
end;

function TSenateResolution.HasFactionVoted(const AFactionID: string): Boolean;
begin
  Result := FindVote(AFactionID) <> nil;
end;

procedure TSenateResolution.SetVote(const AFactionID, AVoteChoice: string;
  ALeverageCommitted: Integer);
var
  Existing: TSenateVote;
  Lev: Integer;
begin
  if AFactionID = '' then
    Exit;

  Lev := Max(0, ALeverageCommitted);
  if SameText(Trim(AVoteChoice), VOTE_CHOICE_ABSTAIN) then
    Lev := 0;

  Existing := FindVote(AFactionID);
  if Existing <> nil then
  begin
    Existing.VoteChoice := AVoteChoice;
    Existing.LeverageCommitted := Lev;
  end
  else
    FVotes.Add(TSenateVote.Create(AFactionID, AVoteChoice, Lev));
end;

function TSenateResolution.RemoveVote(const AFactionID: string): Boolean;
var
  I: Integer;
begin
  Result := False;
  if AFactionID = '' then
    Exit;
  for I := 0 to FVotes.Count - 1 do
    if FVotes[I].FactionID = AFactionID then
    begin
      FVotes.Delete(I);
      Exit(True);
    end;
end;

procedure TSenateResolution.ClearVotes;
begin
  FVotes.Clear;
end;

function TSenateResolution.IsActive: Boolean;
begin
  Result := FStatus = RES_STATUS_ACTIVE;
end;

function TSenateResolution.IsPassed: Boolean;
begin
  Result := FStatus = RES_STATUS_PASSED;
end;

function TSenateResolution.IsUpcoming: Boolean;
begin
  Result := FStatus = RES_STATUS_UPCOMING;
end;

function TSenateResolution.IsInEffectAtTurn(ATurn: Integer): Boolean;
begin
  Result :=
    ((FStatus = RES_STATUS_PASSED) or (FStatus = RES_STATUS_ACTIVE)) and
    ((FExpiresTurn <= 0) or (FExpiresTurn >= ATurn));
end;

function TSenateResolution.GetRemainingDuration(ACurrentTurn: Integer): Integer;
begin
  if (FStatus = RES_STATUS_PASSED) and (FExpiresTurn > ACurrentTurn) then
    Result := FExpiresTurn - ACurrentTurn
  else
    Result := 0;
end;

end.

