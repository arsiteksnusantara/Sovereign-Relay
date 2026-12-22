unit uSenateRenderer;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, Math, fpjson, jsonparser,
  BGRABitmap, BGRABitmapTypes,
  uConstants, uTypes, uTheme, uGameState,
  uFaction, uSenateResolution, uRenderHelpers;

type
  TSenateDocketFilter = (
    sdfAll,
    sdfEnacted,
    sdfUpcoming,
    sdfArchive
  );

  TSenateHitKind = (
    shkNone,
    shkBtnClose,
    shkVoteFor,
    shkVoteAgainst,
    shkVoteAbstain,
    shkLeverageDec,
    shkLeverageInc,
    shkLeverageReset,
    shkDocketFilterTab,
    shkResolutionCard,
    shkFactionCard
  );

  TSenateHitResult = record
    Kind: TSenateHitKind;
    TargetID: string;
    DocketFilter: TSenateDocketFilter;
  end;

  TSenateHitBox = record
    Rect: TRect;
    Kind: TSenateHitKind;
    TargetID: string;
    DocketFilter: TSenateDocketFilter;
    Disabled: Boolean;
  end;

  TSenateResolutionArray = array of TSenateResolution;

  { TSenateRenderer }

  TSenateRenderer = class
  private
    FBounds: TRect;
    FTopBarRect: TRect;
    FLeftPanelRect: TRect;
    FCenterPanelRect: TRect;
    FRightPanelRect: TRect;
    FDocketViewport: TRect;

    FSelectedResolutionID: string;
    FSelectedFactionID: string;
    FDocketFilter: TSenateDocketFilter;
    FPendingLeverage: Integer;

    FDocketScrollOffset: Integer;
    FDocketContentHeight: Integer;
    FDocketMaxScroll: Integer;
    FAnimationTime: Single;

    FHoveredHitIndex: Integer;
    FHitBoxes: array of TSenateHitBox;

    procedure ClearHitBoxes;
    procedure RegisterHitBox(const ARect: TRect; AKind: TSenateHitKind;
      const ATargetID: string = '';
      ADocketFilter: TSenateDocketFilter = sdfAll;
      ADisabled: Boolean = False; AClipToDocket: Boolean = False);
    function IsBoxHovered(AKind: TSenateHitKind;
      const ATargetID: string = '';
      ADocketFilter: TSenateDocketFilter = sdfAll): Boolean;
    procedure ClampDocketScroll;

    function GetDocketFilterCaption(AFilter: TSenateDocketFilter): string;
    function MatchesDocketFilter(ARes: TSenateResolution): Boolean;
    function CollectFilteredResolutions(
      AGameState: TGameState): TSenateResolutionArray;
    function ResolveFocusedResolution(
      AGameState: TGameState): TSenateResolution;
    function FindFactionVote(ARes: TSenateResolution;
      const AFactionID: string): TSenateVote;

    procedure ComputeTally(AGameState: TGameState; ARes: TSenateResolution;
      out AVotesFor, AVotesAgainst, AAbstainCount: Integer);
    function GetTotalActiveSenateVotes(AGameState: TGameState): Integer;
    procedure GetResolutionStatusStyle(const AStatus: string;
      out ABg, ABorder, AText: TBGRAPixel);
    procedure FormatEffectLines(const AEffectJSON: string; ATarget: TStrings);
    function FormatEffectEntry(const AKey: string; AValue: TJSONData): string;

    function DrawSectionHeader(ABmp: TBGRABitmap; AX, AY, AWidth: Integer;
      const ATitle: string; const ARightNote: string = ''): Integer;
    procedure RenderTopBar(ABmp: TBGRABitmap; AGameState: TGameState;
      APlayer: TFaction; ATotalVotes: Integer);
    procedure RenderFactionsPanel(ABmp: TBGRABitmap; AGameState: TGameState;
      AFocusedRes: TSenateResolution; ATotalVotes: Integer);
    procedure RenderChamberPanel(ABmp: TBGRABitmap; AGameState: TGameState;
      APlayer: TFaction; AFocusedRes: TSenateResolution);
    procedure RenderVotingConsole(ABmp: TBGRABitmap; AGameState: TGameState;
      APlayer: TFaction; ARes: TSenateResolution; const AConsoleRect: TRect);
    procedure RenderDocketPanel(ABmp: TBGRABitmap; AGameState: TGameState;
      AFocusedRes: TSenateResolution);
    procedure RenderDocketScrollbar(ABmp: TBGRABitmap; const ATrackRect: TRect);
  public
    constructor Create;

    procedure Update(ADeltaSeconds: Single);
    procedure Render(ABmp: TBGRABitmap; AGameState: TGameState;
      const ABounds: TRect);

    function HitTest(AX, AY: Integer): TSenateHitResult;
    function UpdateHover(AX, AY: Integer): Boolean;
    procedure ClearHover;

    procedure AdjustPendingLeverage(ADelta, AMaxAvailable: Integer);
    procedure ResetPendingLeverage;
    procedure SyncPendingLeverageFromState(AGameState: TGameState);
    procedure SetDocketFilter(AFilter: TSenateDocketFilter);
    procedure SelectResolution(const AResolutionID: string);
    procedure ScrollDocketBy(ADeltaPixels: Integer);
    procedure ScrollDocketToTop;

    property Bounds: TRect read FBounds;
    property SelectedResolutionID: string read FSelectedResolutionID write SelectResolution;
    property SelectedFactionID: string read FSelectedFactionID write FSelectedFactionID;
    property DocketFilter: TSenateDocketFilter read FDocketFilter write SetDocketFilter;
    property PendingLeverage: Integer read FPendingLeverage write FPendingLeverage;
    property DocketScrollOffset: Integer read FDocketScrollOffset;
    property DocketMaxScroll: Integer read FDocketMaxScroll;
  end;

implementation

const
  TOP_BAR_HEIGHT       = 64;
  PANEL_HEADER_HEIGHT  = 28;
  FILTER_BAR_HEIGHT    = 24;
  DOCKET_CARD_HEIGHT   = 74;
  VOTING_CONSOLE_H     = 148;
  SCROLLBAR_WIDTH      = 6;

{ TSenateRenderer }

constructor TSenateRenderer.Create;
begin
  inherited Create;
  FBounds := MakeRectI(0, 0, 0, 0);
  FTopBarRect := MakeRectI(0, 0, 0, 0);
  FLeftPanelRect := MakeRectI(0, 0, 0, 0);
  FCenterPanelRect := MakeRectI(0, 0, 0, 0);
  FRightPanelRect := MakeRectI(0, 0, 0, 0);
  FDocketViewport := MakeRectI(0, 0, 0, 0);

  FSelectedResolutionID := '';
  FSelectedFactionID := '';
  FDocketFilter := sdfAll;
  FPendingLeverage := 0;

  FDocketScrollOffset := 0;
  FDocketContentHeight := 0;
  FDocketMaxScroll := 0;
  FAnimationTime := 0.0;

  FHoveredHitIndex := -1;
  SetLength(FHitBoxes, 0);
end;

procedure TSenateRenderer.Update(ADeltaSeconds: Single);
begin
  if ADeltaSeconds > 0.0 then
  begin
    FAnimationTime := FAnimationTime + ADeltaSeconds;
    if FAnimationTime > 10000.0 then
      FAnimationTime := FAnimationTime - 10000.0;
  end;
end;

procedure TSenateRenderer.ClearHitBoxes;
begin
  SetLength(FHitBoxes, 0);
end;

procedure TSenateRenderer.RegisterHitBox(const ARect: TRect;
  AKind: TSenateHitKind; const ATargetID: string;
  ADocketFilter: TSenateDocketFilter; ADisabled: Boolean;
  AClipToDocket: Boolean);
var
  FinalRect: TRect;
  Idx: Integer;
begin
  if AKind = shkNone then
    Exit;

  FinalRect := ARect;
  if AClipToDocket then
  begin
    FinalRect.Left := Max(FinalRect.Left, FDocketViewport.Left);
    FinalRect.Top := Max(FinalRect.Top, FDocketViewport.Top);
    FinalRect.Right := Min(FinalRect.Right, FDocketViewport.Right);
    FinalRect.Bottom := Min(FinalRect.Bottom, FDocketViewport.Bottom);
  end;

  if (FinalRect.Right <= FinalRect.Left) or (FinalRect.Bottom <= FinalRect.Top) then
    Exit;

  Idx := Length(FHitBoxes);
  SetLength(FHitBoxes, Idx + 1);
  FHitBoxes[Idx].Rect := FinalRect;
  FHitBoxes[Idx].Kind := AKind;
  FHitBoxes[Idx].TargetID := ATargetID;
  FHitBoxes[Idx].DocketFilter := ADocketFilter;
  FHitBoxes[Idx].Disabled := ADisabled;
end;

function TSenateRenderer.IsBoxHovered(AKind: TSenateHitKind;
  const ATargetID: string; ADocketFilter: TSenateDocketFilter): Boolean;
begin
  Result := False;
  if (FHoveredHitIndex < 0) or (FHoveredHitIndex > High(FHitBoxes)) then
    Exit;

  if FHitBoxes[FHoveredHitIndex].Disabled then
    Exit;

  if FHitBoxes[FHoveredHitIndex].Kind <> AKind then
    Exit;

  if AKind = shkDocketFilterTab then
    Result := FHitBoxes[FHoveredHitIndex].DocketFilter = ADocketFilter
  else
    Result := FHitBoxes[FHoveredHitIndex].TargetID = ATargetID;
end;

procedure TSenateRenderer.ClampDocketScroll;
begin
  if FDocketMaxScroll < 0 then
    FDocketMaxScroll := 0;

  if FDocketScrollOffset < 0 then
    FDocketScrollOffset := 0
  else if FDocketScrollOffset > FDocketMaxScroll then
    FDocketScrollOffset := FDocketMaxScroll;
end;

function TSenateRenderer.GetDocketFilterCaption(
  AFilter: TSenateDocketFilter): string;
begin
  case AFilter of
    sdfAll:      Result := 'ALL';
    sdfEnacted:  Result := 'LAW';
    sdfUpcoming: Result := 'NEXT';
    sdfArchive:  Result := 'LOG';
  else
    Result := 'ALL';
  end;
end;

function TSenateRenderer.MatchesDocketFilter(ARes: TSenateResolution): Boolean;
begin
  Result := False;
  if ARes = nil then
    Exit;

  case FDocketFilter of
    sdfAll:
      Result := True;
    sdfEnacted:
      Result := (ARes.Status = RES_STATUS_PASSED) or (ARes.Status = RES_STATUS_ACTIVE);
    sdfUpcoming:
      Result := ARes.Status = RES_STATUS_UPCOMING;
    sdfArchive:
      Result := (ARes.Status = RES_STATUS_REJECTED) or (ARes.Status = RES_STATUS_EXPIRED);
  else
    Result := True;
  end;
end;

function TSenateRenderer.CollectFilteredResolutions(
  AGameState: TGameState): TSenateResolutionArray;
var
  I, J, Count: Integer;
  Res, Key: TSenateResolution;

  function StatusOrder(const AStatus: string): Integer;
  begin
    if AStatus = RES_STATUS_ACTIVE then
      Result := 1
    else if AStatus = RES_STATUS_PASSED then
      Result := 2
    else if AStatus = RES_STATUS_UPCOMING then
      Result := 3
    else if AStatus = RES_STATUS_REJECTED then
      Result := 4
    else
      Result := 5;
  end;

begin
  Result := nil;
  if AGameState = nil then
    Exit;

  Count := 0;
  SetLength(Result, AGameState.Resolutions.Count);
  for I := 0 to AGameState.Resolutions.Count - 1 do
  begin
    Res := AGameState.Resolutions[I];
    if MatchesDocketFilter(Res) then
    begin
      Result[Count] := Res;
      Inc(Count);
    end;
  end;
  SetLength(Result, Count);

  for I := 1 to High(Result) do
  begin
    Key := Result[I];
    J := I - 1;
    while (J >= 0) and (StatusOrder(Key.Status) < StatusOrder(Result[J].Status)) do
    begin
      Result[J + 1] := Result[J];
      Dec(J);
    end;
    Result[J + 1] := Key;
  end;
end;

function TSenateRenderer.ResolveFocusedResolution(
  AGameState: TGameState): TSenateResolution;
var
  I: Integer;
begin
  Result := nil;
  if AGameState = nil then
    Exit;

  if FSelectedResolutionID <> '' then
  begin
    Result := FindResolutionByID(AGameState.Resolutions, FSelectedResolutionID);
    if Result <> nil then
      Exit;
  end;

  if AGameState.ActiveResolutionID <> '' then
  begin
    Result := FindResolutionByID(AGameState.Resolutions, AGameState.ActiveResolutionID);
    if Result <> nil then
      Exit;
  end;

  for I := 0 to AGameState.Resolutions.Count - 1 do
    if AGameState.Resolutions[I].Status = RES_STATUS_PASSED then
      Exit(AGameState.Resolutions[I]);

  if AGameState.Resolutions.Count > 0 then
    Result := AGameState.Resolutions[0];
end;

function TSenateRenderer.FindFactionVote(ARes: TSenateResolution;
  const AFactionID: string): TSenateVote;
var
  I: Integer;
begin
  Result := nil;
  if (ARes = nil) or (AFactionID = '') then
    Exit;
  for I := 0 to ARes.Votes.Count - 1 do
    if ARes.Votes[I].FactionID = AFactionID then
      Exit(ARes.Votes[I]);
end;

procedure TSenateRenderer.ComputeTally(AGameState: TGameState;
  ARes: TSenateResolution; out AVotesFor, AVotesAgainst,
  AAbstainCount: Integer);
var
  I, Weight, BonusVotes: Integer;
  Vote: TSenateVote;
  Fac: TFaction;
begin
  AVotesFor := 0;
  AVotesAgainst := 0;
  AAbstainCount := 0;

  if (AGameState = nil) or (ARes = nil) then
    Exit;

  if (ARes.Status <> RES_STATUS_ACTIVE) and
     ((ARes.VotesFor > 0) or (ARes.VotesAgainst > 0)) then
  begin
    AVotesFor := ARes.VotesFor;
    AVotesAgainst := ARes.VotesAgainst;
    Exit;
  end;

  for I := 0 to ARes.Votes.Count - 1 do
  begin
    Vote := ARes.Votes[I];
    Fac := FindFactionByID(AGameState.Factions, Vote.FactionID);
    if (Fac = nil) or Fac.IsEliminated then
      Continue;

    BonusVotes := Vote.LeverageCommitted div LEVERAGE_PER_SENATE_VOTE;
    Weight := Max(1, Fac.SenateVotes) + BonusVotes;

    if SameText(Vote.VoteChoice, VOTE_CHOICE_FOR) then
      Inc(AVotesFor, Weight)
    else if SameText(Vote.VoteChoice, VOTE_CHOICE_AGAINST) then
      Inc(AVotesAgainst, Weight)
    else
      Inc(AAbstainCount);
  end;
end;

function TSenateRenderer.GetTotalActiveSenateVotes(
  AGameState: TGameState): Integer;
var
  I: Integer;
  Fac: TFaction;
begin
  Result := 0;
  if AGameState = nil then
    Exit;

  for I := 0 to AGameState.Factions.Count - 1 do
  begin
    Fac := AGameState.Factions[I];
    if not Fac.IsEliminated then
      Inc(Result, Max(1, Fac.SenateVotes));
  end;
end;

procedure TSenateRenderer.GetResolutionStatusStyle(const AStatus: string;
  out ABg, ABorder, AText: TBGRAPixel);
var
  Pal: TThemePalette;
begin
  Pal := GameTheme.Palette;

  if AStatus = RES_STATUS_ACTIVE then
  begin
    ABg := Pal.StatusWarningBg;
    ABorder := Pal.AccentAmber;
    AText := Pal.StatusWarningText;
  end
  else if AStatus = RES_STATUS_PASSED then
  begin
    ABg := Pal.StatusSuccessBg;
    ABorder := Pal.AccentEmerald;
    AText := Pal.StatusSuccessText;
  end
  else if AStatus = RES_STATUS_REJECTED then
  begin
    ABg := Pal.StatusCriticalBg;
    ABorder := Pal.AccentCrimson;
    AText := Pal.StatusCriticalText;
  end
  else if AStatus = RES_STATUS_UPCOMING then
  begin
    ABg := Pal.StatusInfoBg;
    ABorder := Pal.AccentCyan;
    AText := Pal.StatusInfoText;
  end
  else
  begin
    ABg := Pal.BgInput;
    ABorder := Pal.BorderSubtle;
    AText := Pal.TextMuted;
  end;
end;

function TSenateRenderer.FormatEffectEntry(const AKey: string;
  AValue: TJSONData): string;
var
  V: Double;
  Pct: Double;
  LabelStr: string;
begin
  Result := '';
  if AValue = nil then
    Exit;

  if AValue.JSONType = jtNumber then
  begin
    V := AValue.AsFloat;
    if Pos('_mult', LowerCase(AKey)) > 0 then
    begin
      Pct := (V - 1.0) * 100.0;
      if SameText(AKey, 'credits_mult') then
        LabelStr := 'IMPERIAL CREDITS YIELD'
      else if SameText(AKey, 'alloy_mult') then
        LabelStr := 'ALLOY PRODUCTION'
      else if SameText(AKey, 'research_mult') then
        LabelStr := 'RESEARCH OUTPUT'
      else if SameText(AKey, 'ship_maintenance_mult') then
        LabelStr := 'FLEET MAINTENANCE UPKEEP'
      else if SameText(AKey, 'relay_maintenance_mult') then
        LabelStr := 'RELAY NETWORK UPKEEP'
      else if SameText(AKey, 'weapon_damage_mult') then
        LabelStr := 'FLEET WEAPON OUTPUT'
      else if SameText(AKey, 'shield_mult') then
        LabelStr := 'SHIELD CAPACITY'
      else if SameText(AKey, 'armor_mult') then
        LabelStr := 'ARMOR INTEGRITY'
      else if SameText(AKey, 'orbital_defense_mult') then
        LabelStr := 'ORBITAL FORTIFICATIONS'
      else if SameText(AKey, 'corruption_mult') then
        LabelStr := 'CORRUPTION GROWTH RATE'
      else if SameText(AKey, 'latency_penalty_mult') then
        LabelStr := 'LATENCY GOVERNANCE PENALTY'
      else
        LabelStr := UpperCase(StringReplace(AKey, '_', ' ', [rfReplaceAll]));

      Result := Format('%s: %+.0f%%', [LabelStr, Pct]);
    end
    else
    begin
      if SameText(AKey, 'leverage_per_turn') then
        Result := Format('SENATE LEVERAGE GAIN: %+.0f / TURN', [V])
      else if SameText(AKey, 'loyalty_drift') or SameText(AKey, 'governor_loyalty_delta') then
        Result := Format('GOVERNOR LOYALTY DRIFT: %+.1f / TURN', [V])
      else if SameText(AKey, 'corruption_drift') then
        Result := Format('GOVERNOR CORRUPTION DRIFT: %+.1f / TURN', [V])
      else
        Result := Format('%s: %+.1f',
          [UpperCase(StringReplace(AKey, '_', ' ', [rfReplaceAll])), V]);
    end;
  end
  else
    Result := Format('%s: %s',
      [UpperCase(StringReplace(AKey, '_', ' ', [rfReplaceAll])), UpperCase(AValue.AsString)]);
end;

procedure TSenateRenderer.FormatEffectLines(const AEffectJSON: string;
  ATarget: TStrings);
var
  Data: TJSONData;
  Obj: TJSONObject;
  I: Integer;
  LineStr: string;
begin
  if ATarget = nil then
    Exit;
  ATarget.Clear;

  if Trim(AEffectJSON) = '' then
    Exit;

  Data := nil;
  try
    try
      Data := GetJSON(AEffectJSON);
      if (Data <> nil) and (Data.JSONType = jtObject) then
      begin
        Obj := TJSONObject(Data);
        for I := 0 to Obj.Count - 1 do
        begin
          LineStr := FormatEffectEntry(Obj.Names[I], Obj.Items[I]);
          if LineStr <> '' then
            ATarget.Add(LineStr);
        end;
      end;
    except
    end;
  finally
    FreeAndNil(Data);
  end;
end;

function TSenateRenderer.DrawSectionHeader(ABmp: TBGRABitmap;
  AX, AY, AWidth: Integer; const ATitle, ARightNote: string): Integer;
var
  Pal: TThemePalette;
  Typo: TThemeTypography;
begin
  Pal := GameTheme.Palette;
  Typo := GameTheme.Typography;

  ABmp.FillRect(AX, AY + 2, AX + 3, AY + 13, Pal.AccentCyan, dmSet);
  ApplyConsoleFont(ABmp, Typo.SizeMicro, True, False);
  DrawTextLeft(ABmp, AX + 8, AY + 1, ATitle, Pal.AccentCyan);

  if ARightNote <> '' then
    DrawTextRight(ABmp, AX + AWidth, AY + 1, ARightNote, Pal.TextMuted);

  DrawHorizontalDivider(ABmp, AX, AX + AWidth - 1, AY + 16, Pal.BorderSubtle, False);
  Result := AY + 22;
end;

procedure TSenateRenderer.RenderTopBar(ABmp: TBGRABitmap;
  AGameState: TGameState; APlayer: TFaction; ATotalVotes: Integer);
var
  Pal: TThemePalette;
  Typo: TThemeTypography;
  TurnsLeft, PlayerVotes, PlayerLev: Integer;
  ShareRatio: Double;
  SessionStr: string;
  SessionBg, SessionBorder, SessionText: TBGRAPixel;
  CloseRect, BarRect: TRect;
  RightX, MidX, BarW: Integer;
begin
  Pal := GameTheme.Palette;
  Typo := GameTheme.Typography;

  DrawTacticalPanel(ABmp, FTopBarRect, '', True, '', 0);

  { Left: Assembly Title & Session Countdown }
  ApplyConsoleFont(ABmp, Typo.SizeTitle - 2, True, True);
  DrawTextLeft(ABmp, FTopBarRect.Left + 14, FTopBarRect.Top + 10,
    'GALACTIC SENATE ASSEMBLY', Pal.AccentCyan);

  TurnsLeft := 0;
  if AGameState <> nil then
    TurnsLeft := Max(0, AGameState.NextSenateTurn - AGameState.CurrentTurn);

  if (AGameState <> nil) and (AGameState.ActiveResolutionID <> '') then
  begin
    SessionStr := Format('FLOOR OPEN // VOTE CLOSES IN T-%d', [TurnsLeft]);
    SessionBg := Pal.StatusWarningBg;
    SessionBorder := Pal.AccentAmber;
    SessionText := Pal.StatusWarningText;
  end
  else
  begin
    SessionStr := Format('RECESS // NEXT SESSION IN T-%d', [TurnsLeft]);
    SessionBg := Pal.StatusInfoBg;
    SessionBorder := Pal.AccentCyan;
    SessionText := Pal.StatusInfoText;
  end;

  DrawStatusBadge(ABmp, FTopBarRect.Left + 14, FTopBarRect.Top + 36,
    SessionStr, SessionBg, SessionBorder, SessionText, 18);

  { Center: Player Supremacy Progress Meter }
  PlayerVotes := 0;
  PlayerLev := 0;
  if APlayer <> nil then
  begin
    PlayerVotes := Max(1, APlayer.SenateVotes);
    PlayerLev := APlayer.Leverage;
  end;

  if ATotalVotes > 0 then
    ShareRatio := PlayerVotes / ATotalVotes
  else
    ShareRatio := 0.0;

  MidX := FTopBarRect.Left + 335;
  BarW := EnsureRange(RectWidthI(FTopBarRect) - 670, 160, 320);

  ApplyConsoleFont(ABmp, Typo.SizeMicro, True, False);
  DrawTextLeft(ABmp, MidX, FTopBarRect.Top + 12,
    Format('IMPERIAL VOTE SHARE: %d / %d (%.0f%%)',
      [PlayerVotes, ATotalVotes, ShareRatio * 100.0]),
    Pal.TextPrimary);
  DrawTextRight(ABmp, MidX + BarW, FTopBarRect.Top + 12,
    Format('SUPREMACY %.0f%%', [VICTORY_SENATE_VOTE_RATIO * 100.0]),
    Pal.AccentGold);

  BarRect := MakeRectI(MidX, FTopBarRect.Top + 30, BarW, 12);
  if ShareRatio >= VICTORY_SENATE_VOTE_RATIO then
    DrawProgressBar(ABmp, BarRect, ShareRatio, Pal.AccentEmerald, Pal.BgInput, Pal.BorderDefault, 12)
  else
    DrawProgressBar(ABmp, BarRect, ShareRatio, Pal.AccentCyan, Pal.BgInput, Pal.BorderDefault, 12);

  { 66% Supremacy Target Tick }
  ABmp.DrawVertLine(
    BarRect.Left + Round(BarW * VICTORY_SENATE_VOTE_RATIO),
    BarRect.Top - 3,
    BarRect.Bottom + 3,
    Pal.AccentGold
  );

  ApplyConsoleFont(ABmp, Typo.SizeMicro, False, False);
  DrawTextLeft(ABmp, MidX, FTopBarRect.Top + 46,
    Format('LEVERAGE RESERVE: %d  (%d LEV = +1 BONUS VOTE)',
      [PlayerLev, LEVERAGE_PER_SENATE_VOTE]),
    Pal.AccentGold);

  { Right: Close Button }
  RightX := FTopBarRect.Right - 12;
  CloseRect := MakeRectI(RightX - 88, FTopBarRect.Top + 16, 88, 32);
  DrawTacticalButton(
    ABmp,
    CloseRect,
    'CLOSE',
    Pal.TextSecondary,
    IsBoxHovered(shkBtnClose),
    False,
    False,
    '[ESC]'
  );
  RegisterHitBox(CloseRect, shkBtnClose);
end;

procedure TSenateRenderer.RenderFactionsPanel(ABmp: TBGRABitmap;
  AGameState: TGameState; AFocusedRes: TSenateResolution; ATotalVotes: Integer);
var
  Pal: TThemePalette;
  Typo: TThemeTypography;
  Lay: TThemeLayout;
  X, W, CurY, SegX, SegW, BarW, I, VoteCnt: Integer;
  Fac: TFaction;
  FacCol, VoteBg, VoteBorder, VoteText: TBGRAPixel;
  VoteRec: TSenateVote;
  BarRect, CardRect: TRect;
  SharePct: Double;
  VoteLabel, LeaderLine: string;
  IsSel, IsHov: Boolean;
begin
  Pal := GameTheme.Palette;
  Typo := GameTheme.Typography;
  Lay := GameTheme.Layout;

  DrawTacticalPanel(
    ABmp,
    FLeftPanelRect,
    'SENATE BLOCS',
    False,
    Format('%d VOTES', [ATotalVotes]),
    PANEL_HEADER_HEIGHT
  );

  if AGameState = nil then
    Exit;

  X := FLeftPanelRect.Left + 10;
  W := Max(60, RectWidthI(FLeftPanelRect) - 20);
  CurY := FLeftPanelRect.Top + PANEL_HEADER_HEIGHT + 10;

  { 1. Segmented Chamber Seat Bar }
  CurY := DrawSectionHeader(ABmp, X, CurY, W, 'SEAT DISTRIBUTION', '66% THRESHOLD');

  BarRect := MakeRectI(X, CurY, W, 16);
  ABmp.FillRect(BarRect, Pal.BgInput, dmSet);

  BarW := RectWidthI(BarRect) - 2;
  SegX := BarRect.Left + 1;
  if ATotalVotes > 0 then
  begin
    for I := 0 to AGameState.Factions.Count - 1 do
    begin
      Fac := AGameState.Factions[I];
      if Fac.IsEliminated then
        Continue;

      VoteCnt := Max(1, Fac.SenateVotes);
      SegW := Max(2, Round((VoteCnt / ATotalVotes) * BarW));
      if SegX + SegW > BarRect.Right - 1 then
        SegW := Max(0, (BarRect.Right - 1) - SegX);

      if SegW > 0 then
      begin
        FacCol := HexToBGRA(Fac.ColorPrimary, Pal.AccentCyan);
        ABmp.FillRect(SegX, BarRect.Top + 1, SegX + SegW, BarRect.Bottom - 1,
          FacCol, dmSet);
        Inc(SegX, SegW);
      end;
    end;
  end;

  ABmp.Rectangle(BarRect.Left, BarRect.Top, BarRect.Right, BarRect.Bottom,
    Pal.BorderDefault, dmDrawWithTransparency);

  { Supremacy line marker }
  ABmp.DrawVertLine(
    BarRect.Left + Round(RectWidthI(BarRect) * VICTORY_SENATE_VOTE_RATIO),
    BarRect.Top - 2,
    BarRect.Bottom + 2,
    Pal.AccentGold
  );

  Inc(CurY, 26);

  { 2. Member Factions List }
  CurY := DrawSectionHeader(ABmp, X, CurY, W, 'DELEGATIONS & STANCE');

  for I := 0 to AGameState.Factions.Count - 1 do
  begin
    Fac := AGameState.Factions[I];
    if CurY + 70 > FLeftPanelRect.Bottom - 8 then
      Break;

    CardRect := MakeRectI(X, CurY, W, 68);
    if Fac.IsEliminated then
      FacCol := Pal.TextMuted
    else
      FacCol := HexToBGRA(Fac.ColorPrimary, Pal.AccentCyan);

    IsSel := (FSelectedFactionID <> '') and (FSelectedFactionID = Fac.ID);
    IsHov := IsBoxHovered(shkFactionCard, Fac.ID);

    DrawTacticalCard(
      ABmp,
      CardRect,
      Pal.BgCard,
      Pal.BorderSubtle,
      FacCol,
      IsSel,
      IsHov and (not Fac.IsEliminated)
    );

    ApplyConsoleFont(ABmp, Typo.SizeSmall, True, False);
    if Fac.IsPlayer then
      DrawTextTruncated(ABmp, X + 10, CurY + 6, W - 78,
        UpperCase(Fac.ShortName) + ' [YOU]', Pal.TextPrimary)
    else
      DrawTextTruncated(ABmp, X + 10, CurY + 6, W - 78,
        UpperCase(Fac.ShortName), Pal.TextPrimary);

    if Fac.IsEliminated then
    begin
      DrawTextRight(ABmp, X + W - 8, CurY + 6, 'COLLAPSED', Pal.AccentCrimson);
    end
    else
    begin
      VoteCnt := Max(1, Fac.SenateVotes);
      if ATotalVotes > 0 then
        SharePct := (VoteCnt / ATotalVotes) * 100.0
      else
        SharePct := 0.0;
      DrawTextRight(ABmp, X + W - 8, CurY + 6,
        Format('%dV (%.0f%%)', [VoteCnt, SharePct]), FacCol);
    end;

    ApplyConsoleFont(ABmp, Typo.SizeMicro, False, False);
    LeaderLine := Trim(Fac.LeaderTitle + ' ' + Fac.LeaderName);
    if LeaderLine = '' then
      LeaderLine := Fac.Ideology
    else
      LeaderLine := LeaderLine + ' // ' + Fac.Ideology;
    DrawTextTruncated(ABmp, X + 10, CurY + 24, W - 18, UpperCase(LeaderLine), Pal.TextSecondary);

    { Current Resolution Vote Stance }
    if Fac.IsEliminated then
    begin
      DrawTextLeft(ABmp, X + 10, CurY + 45, 'DELEGATION EXPELLED', Pal.TextMuted);
    end
    else if AFocusedRes <> nil then
    begin
      VoteRec := FindFactionVote(AFocusedRes, Fac.ID);
      if VoteRec <> nil then
      begin
        if SameText(VoteRec.VoteChoice, VOTE_CHOICE_FOR) then
        begin
          VoteBg := Pal.StatusSuccessBg;
          VoteBorder := Pal.AccentEmerald;
          VoteText := Pal.StatusSuccessText;
          VoteLabel := 'FOR';
        end
        else if SameText(VoteRec.VoteChoice, VOTE_CHOICE_AGAINST) then
        begin
          VoteBg := Pal.StatusCriticalBg;
          VoteBorder := Pal.AccentCrimson;
          VoteText := Pal.StatusCriticalText;
          VoteLabel := 'AGAINST';
        end
        else
        begin
          VoteBg := Pal.BgInput;
          VoteBorder := Pal.BorderDefault;
          VoteText := Pal.TextSecondary;
          VoteLabel := 'ABSTAIN';
        end;

        if VoteRec.LeverageCommitted > 0 then
          VoteLabel := Format('%s (+%dV)',
            [VoteLabel, VoteRec.LeverageCommitted div LEVERAGE_PER_SENATE_VOTE]);

        DrawStatusBadge(ABmp, X + 10, CurY + 43, VoteLabel,
          VoteBg, VoteBorder, VoteText, 17);
      end
      else
        DrawStatusBadge(ABmp, X + 10, CurY + 43, 'UNDECIDED',
          Pal.BgInput, Pal.BorderSubtle, Pal.TextMuted, 17);

      DrawTextRight(ABmp, X + W - 8, CurY + 45,
        Format('LEV %d', [Fac.Leverage]), Pal.AccentGold);
    end
    else
      DrawTextLeft(ABmp, X + 10, CurY + 45,
        Format('LEVERAGE %d', [Fac.Leverage]), Pal.AccentGold);

    RegisterHitBox(CardRect, shkFactionCard, Fac.ID, sdfAll, Fac.IsEliminated);
    Inc(CurY, 74);
  end;

  DrawScanlines(ABmp, FLeftPanelRect, Lay.ScanlineAlpha, 4);
end;

procedure TSenateRenderer.RenderVotingConsole(ABmp: TBGRABitmap;
  AGameState: TGameState; APlayer: TFaction; ARes: TSenateResolution;
  const AConsoleRect: TRect);
var
  Pal: TThemePalette;
  Typo: TThemeTypography;
  PlayerVote: TSenateVote;
  ExistingLev, MaxAvailLev, BonusVotes, EffectiveWeight: Integer;
  X, W, CurY, BtnW, StepX: Integer;
  StepRect, BtnRect: TRect;
  CurrentChoice, StatusLine: string;
  CanVote: Boolean;
begin
  Pal := GameTheme.Palette;
  Typo := GameTheme.Typography;

  DrawTacticalCard(ABmp, AConsoleRect, Pal.BgCard, Pal.BorderActive, Pal.AccentAmber, False, False);

  X := AConsoleRect.Left + 12;
  W := Max(80, RectWidthI(AConsoleRect) - 24);
  CurY := AConsoleRect.Top + 8;

  CanVote := (APlayer <> nil) and (not APlayer.IsEliminated) and
    (ARes <> nil) and (ARes.Status = RES_STATUS_ACTIVE);

  PlayerVote := nil;
  ExistingLev := 0;
  CurrentChoice := 'NONE';
  if (APlayer <> nil) and (ARes <> nil) then
  begin
    PlayerVote := FindFactionVote(ARes, APlayer.ID);
    if PlayerVote <> nil then
    begin
      ExistingLev := PlayerVote.LeverageCommitted;
      CurrentChoice := UpperCase(PlayerVote.VoteChoice);
    end;
  end;

  if APlayer <> nil then
    MaxAvailLev := APlayer.Leverage + ExistingLev
  else
    MaxAvailLev := 0;

  if FPendingLeverage > MaxAvailLev then
    FPendingLeverage := (MaxAvailLev div LEVERAGE_PER_SENATE_VOTE) * LEVERAGE_PER_SENATE_VOTE;
  if FPendingLeverage < 0 then
    FPendingLeverage := 0;

  BonusVotes := FPendingLeverage div LEVERAGE_PER_SENATE_VOTE;
  if APlayer <> nil then
    EffectiveWeight := Max(1, APlayer.SenateVotes) + BonusVotes
  else
    EffectiveWeight := 0;

  { Header line }
  ApplyConsoleFont(ABmp, Typo.SizeSmall, True, False);
  DrawTextLeft(ABmp, X, CurY, 'EXECUTIVE VOTING CONSOLE', Pal.AccentAmber);

  if PlayerVote <> nil then
    StatusLine := Format('CURRENT BALLOT: %s (%d LEV)', [CurrentChoice, ExistingLev])
  else
    StatusLine := 'BALLOT NOT YET CAST';
  ApplyConsoleFont(ABmp, Typo.SizeMicro, True, False);
  DrawTextRight(ABmp, X + W, CurY + 2, StatusLine, Pal.AccentCyan);
  Inc(CurY, 22);

  if not CanVote then
  begin
    ApplyConsoleFont(ABmp, Typo.SizeSmall, False, False);
    DrawTextCenterRect(
      ABmp,
      MakeRectI(X, CurY + 12, W, 72),
      'VOTING LOCKED // SELECT THE ACTIVE FLOOR RESOLUTION TO CAST YOUR BALLOT',
      Pal.TextMuted
    );
    Exit;
  end;

  { Row 1: Leverage Commitment Stepper }
  DrawHorizontalDivider(ABmp, X, X + W - 1, CurY, Pal.BorderSubtle, False);
  Inc(CurY, 8);

  ApplyConsoleFont(ABmp, Typo.SizeMicro, False, False);
  DrawTextLeft(ABmp, X, CurY + 7, 'COMMIT LEVERAGE:', Pal.TextSecondary);

  StepX := X + 122;

  StepRect := MakeRectI(StepX, CurY, 44, 26);
  DrawTacticalButton(ABmp, StepRect, Format('-%d', [LEVERAGE_PER_SENATE_VOTE]),
    Pal.AccentAmber, IsBoxHovered(shkLeverageDec), False, FPendingLeverage <= 0);
  RegisterHitBox(StepRect, shkLeverageDec, '', sdfAll, FPendingLeverage <= 0);
  Inc(StepX, 48);

  { Readout Box }
  StepRect := MakeRectI(StepX, CurY, Max(120, W - 268), 26);
  ABmp.FillRect(StepRect, Pal.BgInput, dmSet);
  ABmp.Rectangle(StepRect.Left, StepRect.Top, StepRect.Right, StepRect.Bottom,
    Pal.BorderDefault, dmDrawWithTransparency);
  ApplyConsoleFont(ABmp, Typo.SizeMicro, True, False);
  DrawTextCenterRect(
    ABmp,
    StepRect,
    Format('%d LEV  //  +%d BONUS  (%d TOTAL VOTES)',
      [FPendingLeverage, BonusVotes, EffectiveWeight]),
    Pal.AccentGold
  );
  Inc(StepX, RectWidthI(StepRect) + 4);

  StepRect := MakeRectI(StepX, CurY, 44, 26);
  DrawTacticalButton(ABmp, StepRect, Format('+%d', [LEVERAGE_PER_SENATE_VOTE]),
    Pal.AccentGold, IsBoxHovered(shkLeverageInc), False,
    (FPendingLeverage + LEVERAGE_PER_SENATE_VOTE) > MaxAvailLev);
  RegisterHitBox(StepRect, shkLeverageInc, '', sdfAll,
    (FPendingLeverage + LEVERAGE_PER_SENATE_VOTE) > MaxAvailLev);
  Inc(StepX, 48);

  StepRect := MakeRectI(StepX, CurY, Max(42, (X + W) - StepX), 26);
  DrawTacticalButton(ABmp, StepRect, 'CLR', Pal.TextSecondary,
    IsBoxHovered(shkLeverageReset), False, FPendingLeverage <= 0);
  RegisterHitBox(StepRect, shkLeverageReset, '', sdfAll, FPendingLeverage <= 0);

  Inc(CurY, 36);

  { Row 2: FOR / AGAINST / ABSTAIN Buttons }
  BtnW := (W - 16) div 3;

  BtnRect := MakeRectI(X, CurY, BtnW, 42);
  DrawTacticalButton(
    ABmp,
    BtnRect,
    'VOTE FOR',
    Pal.AccentEmerald,
    IsBoxHovered(shkVoteFor, ARes.ID),
    SameText(CurrentChoice, VOTE_CHOICE_FOR),
    False,
    Format('+%d VOTES', [EffectiveWeight])
  );
  RegisterHitBox(BtnRect, shkVoteFor, ARes.ID);

  BtnRect := MakeRectI(X + BtnW + 8, CurY, BtnW, 42);
  DrawTacticalButton(
    ABmp,
    BtnRect,
    'VOTE AGAINST',
    Pal.AccentCrimson,
    IsBoxHovered(shkVoteAgainst, ARes.ID),
    SameText(CurrentChoice, VOTE_CHOICE_AGAINST),
    False,
    Format('+%d VOTES', [EffectiveWeight])
  );
  RegisterHitBox(BtnRect, shkVoteAgainst, ARes.ID);

  BtnRect := MakeRectI(X + ((BtnW + 8) * 2), CurY, W - ((BtnW + 8) * 2), 42);
  DrawTacticalButton(
    ABmp,
    BtnRect,
    'ABSTAIN',
    Pal.TextSecondary,
    IsBoxHovered(shkVoteAbstain, ARes.ID),
    SameText(CurrentChoice, VOTE_CHOICE_ABSTAIN),
    False,
    '0 LEV COST'
  );
  RegisterHitBox(BtnRect, shkVoteAbstain, ARes.ID);

  if AGameState = nil then
    Exit;
end;

procedure TSenateRenderer.RenderChamberPanel(ABmp: TBGRABitmap;
  AGameState: TGameState; APlayer: TFaction; AFocusedRes: TSenateResolution);
var
  Pal: TThemePalette;
  Typo: TThemeTypography;
  Lay: TThemeLayout;
  X, W, CurY, BadgeW, VotesFor, VotesAgainst, AbstainCnt, TotalCast: Integer;
  HeaderRight, TurnMeta, TallyLabel: string;
  StBg, StBorder, StText, StripCol: TBGRAPixel;
  CardRect, DescRect, EffectsRect, BarRect, ConsoleRect: TRect;
  EffectLines: TStringList;
  I, ForW: Integer;
  ForRatio: Double;
begin
  Pal := GameTheme.Palette;
  Typo := GameTheme.Typography;
  Lay := GameTheme.Layout;

  if AFocusedRes <> nil then
    HeaderRight := Format('%s // %s', [UpperCase(AFocusedRes.Code), UpperCase(AFocusedRes.Status)])
  else
    HeaderRight := 'CHAMBER IDLE';

  DrawTacticalPanel(
    ABmp,
    FCenterPanelRect,
    'LEGISLATIVE CHAMBER',
    (AFocusedRes <> nil) and (AFocusedRes.Status = RES_STATUS_ACTIVE),
    HeaderRight,
    PANEL_HEADER_HEIGHT
  );

  X := FCenterPanelRect.Left + 12;
  W := Max(100, RectWidthI(FCenterPanelRect) - 24);
  CurY := FCenterPanelRect.Top + PANEL_HEADER_HEIGHT + 12;

  if AFocusedRes = nil then
  begin
    ApplyConsoleFont(ABmp, Typo.SizeSubtitle, True, False);
    DrawTextCenterRect(ABmp, FCenterPanelRect,
      'NO RESOLUTIONS REGISTERED IN GALACTIC ARCHIVE', Pal.TextMuted);
    DrawScanlines(ABmp, FCenterPanelRect, Lay.ScanlineAlpha, 4);
    Exit;
  end;

  GetResolutionStatusStyle(AFocusedRes.Status, StBg, StBorder, StText);
  StripCol := StBorder;

  { 1. Resolution Briefing Card }
  CardRect := MakeRectI(X, CurY, W, 118);
  DrawTacticalCard(ABmp, CardRect, Pal.BgCard, Pal.BorderDefault, StripCol, False, False);

  BadgeW := DrawStatusBadge(ABmp, X + 12, CurY + 10, UpperCase(AFocusedRes.Status),
    StBg, StBorder, StText, 18);
  DrawStatusBadge(ABmp, X + 18 + BadgeW, CurY + 10, UpperCase(AFocusedRes.Category),
    Pal.BgInput, Pal.BorderSubtle, Pal.TextSecondary, 18);

  ApplyConsoleFont(ABmp, Typo.SizeMicro, False, False);
  if (AFocusedRes.Status = RES_STATUS_PASSED) and (AFocusedRes.ExpiresTurn > 0) then
    TurnMeta := Format('ENACTED T%d // EXPIRES T%d',
      [AFocusedRes.EnactedTurn, AFocusedRes.ExpiresTurn])
  else if AFocusedRes.Status = RES_STATUS_ACTIVE then
    TurnMeta := Format('PROPOSED T%d // VOTE CLOSES T%d',
      [AFocusedRes.ProposedTurn, AGameState.NextSenateTurn])
  else if AFocusedRes.ProposedTurn > 0 then
    TurnMeta := Format('PROPOSED T%d', [AFocusedRes.ProposedTurn])
  else
    TurnMeta := 'PENDING DOCKET';
  DrawTextRight(ABmp, X + W - 10, CurY + 13, TurnMeta, Pal.TextMuted);

  ApplyConsoleFont(ABmp, Typo.SizeSection + 1, True, False);
  DrawTextTruncated(ABmp, X + 12, CurY + 34, W - 24,
    UpperCase(AFocusedRes.Title), Pal.TextPrimary);

  DescRect := MakeRectI(X + 12, CurY + 58, W - 24, 52);
  ApplyConsoleFont(ABmp, Typo.SizeSmall, False, False);
  DrawTextWrapped(ABmp, DescRect, AFocusedRes.Description, Pal.TextSecondary, 3, 3);

  CurY := CardRect.Bottom + 12;

  { 2. Legislative Effects Panel }
  CurY := DrawSectionHeader(ABmp, X, CurY, W, 'GALACTIC STATUTE EFFECTS',
    Format('DURATION %d TURNS', [SENATE_RESOLUTION_DURATION]));

  EffectLines := TStringList.Create;
  try
    FormatEffectLines(AFocusedRes.EffectJSON, EffectLines);
    EffectsRect := MakeRectI(X, CurY, W, Max(54, 16 + (Max(1, EffectLines.Count) * 18)));
    DrawTacticalCard(ABmp, EffectsRect, Pal.BgInput, Pal.BorderSubtle, Pal.AccentCyan, False, False);

    ApplyConsoleFont(ABmp, Typo.SizeSmall, True, False);
    if EffectLines.Count = 0 then
      DrawTextLeft(ABmp, X + 12, CurY + 18, 'NO DIRECT ECONOMIC OR MILITARY MODIFIERS.', Pal.TextMuted)
    else
    begin
      for I := 0 to EffectLines.Count - 1 do
      begin
        if CurY + 10 + (I * 18) + 14 > EffectsRect.Bottom then
          Break;
        DrawTextTruncated(ABmp, X + 12, CurY + 10 + (I * 18), W - 24,
          '> ' + EffectLines[I], Pal.AccentCyan);
      end;
    end;
    CurY := EffectsRect.Bottom + 12;
  finally
    EffectLines.Free;
  end;

  { 3. Live Vote Tally Telemetry }
  ComputeTally(AGameState, AFocusedRes, VotesFor, VotesAgainst, AbstainCnt);
  TotalCast := VotesFor + VotesAgainst;

  if AFocusedRes.Status = RES_STATUS_ACTIVE then
    TallyLabel := 'PROJECTED FLOOR TALLY'
  else
    TallyLabel := 'RECORDED ASSEMBLY TALLY';

  CurY := DrawSectionHeader(ABmp, X, CurY, W, TallyLabel,
    Format('%d ABSTAIN', [AbstainCnt]));

  ApplyConsoleFont(ABmp, Typo.SizeSmall, True, False);
  DrawTextLeft(ABmp, X, CurY, Format('FOR: %d VOTES', [VotesFor]), Pal.AccentEmerald);
  DrawTextRight(ABmp, X + W, CurY, Format('AGAINST: %d VOTES', [VotesAgainst]), Pal.AccentCrimson);
  Inc(CurY, 20);

  BarRect := MakeRectI(X, CurY, W, 18);
  ABmp.FillRect(BarRect, Pal.BgInput, dmSet);

  if TotalCast > 0 then
  begin
    ForRatio := VotesFor / TotalCast;
    ForW := Round((RectWidthI(BarRect) - 2) * ForRatio);
    if ForW > 0 then
      ABmp.FillRect(BarRect.Left + 1, BarRect.Top + 1,
        BarRect.Left + 1 + ForW, BarRect.Bottom - 1, Pal.AccentEmerald, dmSet);
    if ForW < (RectWidthI(BarRect) - 2) then
      ABmp.FillRect(BarRect.Left + 1 + ForW, BarRect.Top + 1,
        BarRect.Right - 1, BarRect.Bottom - 1, Pal.AccentCrimson, dmSet);
  end
  else
  begin
    ApplyConsoleFont(ABmp, Typo.SizeMicro, False, False);
    DrawTextCenterRect(ABmp, BarRect, 'AWAITING DELEGATION BALLOTS', Pal.TextMuted);
  end;

  { 50% Majority Center Line }
  ABmp.DrawVertLine(
    (BarRect.Left + BarRect.Right) div 2,
    BarRect.Top - 3,
    BarRect.Bottom + 3,
    Pal.TextPrimary
  );
  ABmp.Rectangle(BarRect.Left, BarRect.Top, BarRect.Right, BarRect.Bottom,
    Pal.BorderDefault, dmDrawWithTransparency);

  Inc(CurY, 24);
  ApplyConsoleFont(ABmp, Typo.SizeMicro, True, False);
  if TotalCast > 0 then
  begin
    if VotesFor > VotesAgainst then
      DrawTextCenter(ABmp, X + (W div 2), CurY,
        Format('MOTION LEADING TO PASS (+%d MARGIN)', [VotesFor - VotesAgainst]),
        Pal.AccentEmerald)
    else if VotesAgainst > VotesFor then
      DrawTextCenter(ABmp, X + (W div 2), CurY,
        Format('MOTION FACING REJECTION (-%d MARGIN)', [VotesAgainst - VotesFor]),
        Pal.AccentCrimson)
    else
      DrawTextCenter(ABmp, X + (W div 2), CurY,
        'TIED BALLOT // TIES REJECT MOTION',
        Pal.AccentAmber);
  end;

  { 4. Player Voting Console Anchored at Bottom }
  ConsoleRect := MakeRectI(
    X,
    Max(CurY + 22, FCenterPanelRect.Bottom - VOTING_CONSOLE_H - 12),
    W,
    Min(VOTING_CONSOLE_H, Max(60, FCenterPanelRect.Bottom - (CurY + 22) - 12))
  );
  if RectHeightI(ConsoleRect) >= 96 then
    RenderVotingConsole(ABmp, AGameState, APlayer, AFocusedRes, ConsoleRect);

  DrawScanlines(ABmp, FCenterPanelRect, Lay.ScanlineAlpha, 4);
end;

procedure TSenateRenderer.RenderDocketScrollbar(ABmp: TBGRABitmap;
  const ATrackRect: TRect);
var
  Pal: TThemePalette;
  TrackH, ThumbH, ThumbY: Integer;
  ThumbRect: TRect;
  Ratio: Double;
begin
  if (ABmp = nil) or (FDocketMaxScroll <= 0) or (FDocketContentHeight <= 0) then
    Exit;

  Pal := GameTheme.Palette;
  TrackH := RectHeightI(ATrackRect);
  if TrackH <= 12 then
    Exit;

  ABmp.FillRect(ATrackRect, Pal.BgInput, dmDrawWithTransparency);
  ThumbH := Max(24, Round(TrackH * (RectHeightI(FDocketViewport) / FDocketContentHeight)));
  ThumbH := Min(TrackH, ThumbH);
  Ratio := FDocketScrollOffset / FDocketMaxScroll;
  ThumbY := ATrackRect.Top + Round((TrackH - ThumbH) * Ratio);

  ThumbRect := MakeRectI(ATrackRect.Left + 1, ThumbY,
    Max(2, RectWidthI(ATrackRect) - 2), ThumbH);
  ABmp.FillRect(ThumbRect, WithAlpha(Pal.AccentCyan, 175), dmDrawWithTransparency);
end;

procedure TSenateRenderer.RenderDocketPanel(ABmp: TBGRABitmap;
  AGameState: TGameState; AFocusedRes: TSenateResolution);
const
  FILTERS: array[0..3] of TSenateDocketFilter = (
    sdfAll, sdfEnacted, sdfUpcoming, sdfArchive
  );
var
  Pal: TThemePalette;
  Typo: TThemeTypography;
  Lay: TThemeLayout;
  Pad, Gap, CurY, TabW, TabX, ListW, I: Integer;
  Items: TSenateResolutionArray;
  FilterRect, TabRect, CardRect, TrackRect, PrevClip: TRect;
  IsActive, IsHov, IsSel: Boolean;
  BgCol, BorderCol, TextCol, StBg, StBorder, StText: TBGRAPixel;
  Res: TSenateResolution;
  MetaStr: string;
begin
  Pal := GameTheme.Palette;
  Typo := GameTheme.Typography;
  Lay := GameTheme.Layout;
  Pad := 8;
  Gap := 6;

  Items := CollectFilteredResolutions(AGameState);

  DrawTacticalPanel(
    ABmp,
    FRightPanelRect,
    'SENATE DOCKET',
    False,
    Format('%d ITEMS', [Length(Items)]),
    PANEL_HEADER_HEIGHT
  );

  CurY := FRightPanelRect.Top + PANEL_HEADER_HEIGHT + 8;

  { Filter Tabs }
  FilterRect := MakeRectI(
    FRightPanelRect.Left + Pad,
    CurY,
    Max(0, RectWidthI(FRightPanelRect) - (Pad * 2)),
    FILTER_BAR_HEIGHT
  );

  TabW := Max(28, (RectWidthI(FilterRect) - (4 * 3)) div 4);
  TabX := FilterRect.Left;
  ApplyConsoleFont(ABmp, Typo.SizeMicro, True, False);

  for I := 0 to High(FILTERS) do
  begin
    if I = High(FILTERS) then
      TabRect := MakeRectI(TabX, FilterRect.Top, Max(24, FilterRect.Right - TabX), FILTER_BAR_HEIGHT)
    else
      TabRect := MakeRectI(TabX, FilterRect.Top, TabW, FILTER_BAR_HEIGHT);

    IsActive := FDocketFilter = FILTERS[I];
    IsHov := IsBoxHovered(shkDocketFilterTab, '', FILTERS[I]);

    if IsActive then
    begin
      BgCol := BlendColor(Pal.BgCard, Pal.AccentCyan, 0.24);
      BorderCol := Pal.AccentCyan;
      TextCol := Pal.TextPrimary;
    end
    else if IsHov then
    begin
      BgCol := Pal.BgCardHover;
      BorderCol := WithAlpha(Pal.AccentCyan, 160);
      TextCol := Pal.TextPrimary;
    end
    else
    begin
      BgCol := Pal.BgInput;
      BorderCol := Pal.BorderSubtle;
      TextCol := Pal.TextSecondary;
    end;

    ABmp.FillRect(TabRect, BgCol, dmDrawWithTransparency);
    ABmp.Rectangle(TabRect.Left, TabRect.Top, TabRect.Right, TabRect.Bottom,
      BorderCol, dmDrawWithTransparency);
    DrawTextCenterRect(ABmp, TabRect, GetDocketFilterCaption(FILTERS[I]), TextCol);

    RegisterHitBox(TabRect, shkDocketFilterTab, '', FILTERS[I]);
    Inc(TabX, TabW + 4);
  end;

  Inc(CurY, FILTER_BAR_HEIGHT + 8);

  FDocketViewport := MakeRectI(
    FRightPanelRect.Left + Pad,
    CurY,
    Max(0, RectWidthI(FRightPanelRect) - (Pad * 2)),
    Max(0, FRightPanelRect.Bottom - CurY - Pad)
  );

  if Length(Items) = 0 then
  begin
    FDocketContentHeight := 0;
    FDocketMaxScroll := 0;
    FDocketScrollOffset := 0;
    ApplyConsoleFont(ABmp, Typo.SizeSmall, False, False);
    DrawTextCenterRect(ABmp, FDocketViewport, 'NO RESOLUTIONS IN FILTER', Pal.TextMuted);
    DrawScanlines(ABmp, FRightPanelRect, Lay.ScanlineAlpha, 4);
    Exit;
  end;

  FDocketContentHeight := (Length(Items) * DOCKET_CARD_HEIGHT) +
    ((Length(Items) - 1) * Gap);
  FDocketMaxScroll := Max(0, FDocketContentHeight - RectHeightI(FDocketViewport));
  ClampDocketScroll;

  if FDocketMaxScroll > 0 then
    ListW := Max(60, RectWidthI(FDocketViewport) - SCROLLBAR_WIDTH - 4)
  else
    ListW := RectWidthI(FDocketViewport);

  PrevClip := ABmp.ClipRect;
  ABmp.ClipRect := FDocketViewport;
  try
    for I := 0 to High(Items) do
    begin
      Res := Items[I];
      CardRect := MakeRectI(
        FDocketViewport.Left,
        FDocketViewport.Top + (I * (DOCKET_CARD_HEIGHT + Gap)) - FDocketScrollOffset,
        ListW,
        DOCKET_CARD_HEIGHT
      );

      if (CardRect.Bottom < FDocketViewport.Top) or
         (CardRect.Top > FDocketViewport.Bottom) then
        Continue;

      GetResolutionStatusStyle(Res.Status, StBg, StBorder, StText);
      IsSel := (AFocusedRes <> nil) and (AFocusedRes.ID = Res.ID);
      IsHov := IsBoxHovered(shkResolutionCard, Res.ID);

      DrawTacticalCard(ABmp, CardRect, Pal.BgCard, Pal.BorderSubtle, StBorder, IsSel, IsHov);

      DrawStatusBadge(ABmp, CardRect.Left + 10, CardRect.Top + 6,
        UpperCase(Res.Status), StBg, StBorder, StText, 16);

      ApplyConsoleFont(ABmp, Typo.SizeMicro, False, False);
      DrawTextRight(ABmp, CardRect.Right - 8, CardRect.Top + 8,
        UpperCase(Res.Code), Pal.TextMuted);

      ApplyConsoleFont(ABmp, Typo.SizeSmall, True, False);
      DrawTextTruncated(ABmp, CardRect.Left + 10, CardRect.Top + 27,
        RectWidthI(CardRect) - 18, UpperCase(Res.Title), Pal.TextPrimary);

      ApplyConsoleFont(ABmp, Typo.SizeMicro, False, False);
      if Res.Status = RES_STATUS_PASSED then
        MetaStr := Format('ACTIVE LAW // EXPIRES TURN %d', [Res.ExpiresTurn])
      else if Res.Status = RES_STATUS_ACTIVE then
        MetaStr := Format('ON THE FLOOR // CLOSES TURN %d', [AGameState.NextSenateTurn])
      else if Res.Status = RES_STATUS_REJECTED then
        MetaStr := Format('REJECTED (%d FOR / %d AGAINST)', [Res.VotesFor, Res.VotesAgainst])
      else if Res.Status = RES_STATUS_EXPIRED then
        MetaStr := Format('EXPIRED TURN %d', [Res.ExpiresTurn])
      else
        MetaStr := UpperCase(Res.Category) + ' // QUEUED FOR FLOOR';

      DrawTextTruncated(ABmp, CardRect.Left + 10, CardRect.Top + 50,
        RectWidthI(CardRect) - 18, MetaStr, Pal.TextSecondary);

      RegisterHitBox(CardRect, shkResolutionCard, Res.ID, sdfAll, False, True);
    end;
  finally
    ABmp.ClipRect := PrevClip;
  end;

  if FDocketMaxScroll > 0 then
  begin
    TrackRect := MakeRectI(
      FDocketViewport.Right - SCROLLBAR_WIDTH,
      FDocketViewport.Top,
      SCROLLBAR_WIDTH,
      RectHeightI(FDocketViewport)
    );
    RenderDocketScrollbar(ABmp, TrackRect);
  end;

  DrawScanlines(ABmp, FRightPanelRect, Lay.ScanlineAlpha, 4);
end;

procedure TSenateRenderer.Render(ABmp: TBGRABitmap; AGameState: TGameState;
  const ABounds: TRect);
var
  Pal: TThemePalette;
  Gap, BodyTop, BodyH, LeftW, RightW, CenterW, TotalVotes: Integer;
  Player: TFaction;
  FocusedRes: TSenateResolution;
begin
  FBounds := ABounds;
  ClearHitBoxes;

  if ABmp = nil then
    Exit;

  Pal := GameTheme.Palette;
  Gap := 8;

  ABmp.FillRect(ABounds, DarkenColor(Pal.BgPanel, 0.25), dmSet);

  Player := nil;
  if AGameState <> nil then
  begin
    Player := FindFactionByID(AGameState.Factions, AGameState.PlayerFactionID);
    if Player = nil then
      Player := FindPlayerFaction(AGameState.Factions);
  end;

  TotalVotes := GetTotalActiveSenateVotes(AGameState);
  FocusedRes := ResolveFocusedResolution(AGameState);

  FTopBarRect := MakeRectI(
    ABounds.Left + Gap,
    ABounds.Top + Gap,
    Max(0, RectWidthI(ABounds) - (Gap * 2)),
    TOP_BAR_HEIGHT
  );

  BodyTop := FTopBarRect.Bottom + Gap;
  BodyH := Max(0, ABounds.Bottom - BodyTop - Gap);

  LeftW := EnsureRange(Round(RectWidthI(ABounds) * 0.27), 250, 340);
  RightW := EnsureRange(Round(RectWidthI(ABounds) * 0.25), 240, 320);
  CenterW := Max(280, RectWidthI(ABounds) - LeftW - RightW - (Gap * 4));

  FLeftPanelRect := MakeRectI(ABounds.Left + Gap, BodyTop, LeftW, BodyH);
  FCenterPanelRect := MakeRectI(FLeftPanelRect.Right + Gap, BodyTop, CenterW, BodyH);
  FRightPanelRect := MakeRectI(FCenterPanelRect.Right + Gap, BodyTop, RightW, BodyH);

  RenderTopBar(ABmp, AGameState, Player, TotalVotes);
  RenderFactionsPanel(ABmp, AGameState, FocusedRes, TotalVotes);
  RenderChamberPanel(ABmp, AGameState, Player, FocusedRes);
  RenderDocketPanel(ABmp, AGameState, FocusedRes);
end;

function TSenateRenderer.HitTest(AX, AY: Integer): TSenateHitResult;
var
  I: Integer;
begin
  Result.Kind := shkNone;
  Result.TargetID := '';
  Result.DocketFilter := FDocketFilter;

  if not PtInRectI(FBounds, AX, AY) then
    Exit;

  for I := High(FHitBoxes) downto 0 do
  begin
    if PtInRectI(FHitBoxes[I].Rect, AX, AY) then
    begin
      if FHitBoxes[I].Disabled then
        Exit;

      Result.Kind := FHitBoxes[I].Kind;
      Result.TargetID := FHitBoxes[I].TargetID;
      Result.DocketFilter := FHitBoxes[I].DocketFilter;
      Exit;
    end;
  end;
end;

function TSenateRenderer.UpdateHover(AX, AY: Integer): Boolean;
var
  I, NewIdx: Integer;
begin
  NewIdx := -1;
  if PtInRectI(FBounds, AX, AY) then
  begin
    for I := High(FHitBoxes) downto 0 do
    begin
      if PtInRectI(FHitBoxes[I].Rect, AX, AY) then
      begin
        if not FHitBoxes[I].Disabled then
          NewIdx := I;
        Break;
      end;
    end;
  end;

  Result := (NewIdx <> FHoveredHitIndex);
  FHoveredHitIndex := NewIdx;
end;

procedure TSenateRenderer.ClearHover;
begin
  FHoveredHitIndex := -1;
end;

procedure TSenateRenderer.AdjustPendingLeverage(ADelta,
  AMaxAvailable: Integer);
var
  StepMax: Integer;
begin
  StepMax := (Max(0, AMaxAvailable) div LEVERAGE_PER_SENATE_VOTE) * LEVERAGE_PER_SENATE_VOTE;
  FPendingLeverage := EnsureRange(FPendingLeverage + ADelta, 0, StepMax);
end;

procedure TSenateRenderer.ResetPendingLeverage;
begin
  FPendingLeverage := 0;
end;

procedure TSenateRenderer.SyncPendingLeverageFromState(AGameState: TGameState);
var
  ActiveRes: TSenateResolution;
  Vote: TSenateVote;
begin
  FPendingLeverage := 0;
  if (AGameState = nil) or (AGameState.ActiveResolutionID = '') then
    Exit;

  ActiveRes := FindResolutionByID(AGameState.Resolutions, AGameState.ActiveResolutionID);
  if ActiveRes = nil then
    Exit;

  Vote := FindFactionVote(ActiveRes, AGameState.PlayerFactionID);
  if Vote <> nil then
    FPendingLeverage := Vote.LeverageCommitted;
end;

procedure TSenateRenderer.SetDocketFilter(AFilter: TSenateDocketFilter);
begin
  if FDocketFilter <> AFilter then
  begin
    FDocketFilter := AFilter;
    FDocketScrollOffset := 0;
  end;
end;

procedure TSenateRenderer.SelectResolution(const AResolutionID: string);
begin
  FSelectedResolutionID := AResolutionID;
end;

procedure TSenateRenderer.ScrollDocketBy(ADeltaPixels: Integer);
begin
  FDocketScrollOffset := FDocketScrollOffset + ADeltaPixels;
  ClampDocketScroll;
end;

procedure TSenateRenderer.ScrollDocketToTop;
begin
  FDocketScrollOffset := 0;
end;

end.

