unit uTelemetryInboxRenderer;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, Math,
  BGRABitmap, BGRABitmapTypes,
  uConstants, uTheme, uGameState, uStarSystem, uTelemetryReport, uRenderHelpers;

type
  TTelemetryFilterMode = (
    tfmAll,
    tfmUnread,
    tfmCritical,
    tfmCombat,
    tfmRelay,
    tfmGovernance
  );

  TTelemetryHitKind = (
    thkNone,
    thkFilterTab,
    thkMarkAllRead,
    thkArchiveRead,
    thkReportCard,
    thkReportLocate,
    thkReportArchive
  );

  TTelemetryHitResult = record
    Kind: TTelemetryHitKind;
    FilterMode: TTelemetryFilterMode;
    ReportID: string;
    SystemID: string;
  end;

  TTelemetryFilterHitBox = record
    Rect: TRect;
    Mode: TTelemetryFilterMode;
    Caption: string;
  end;

  TTelemetryCardHitBox = record
    CardRect: TRect;
    LocateRect: TRect;
    ArchiveRect: TRect;
    ReportID: string;
    SystemID: string;
  end;

  { TTelemetryInboxRenderer }

  TTelemetryInboxRenderer = class
  private
    FBounds: TRect;
    FListViewport: TRect;
    FMarkAllReadRect: TRect;
    FArchiveReadRect: TRect;

    FFilterMode: TTelemetryFilterMode;
    FSelectedReportID: string;
    FHoveredReportID: string;
    FHoveredHitKind: TTelemetryHitKind;
    FHoveredFilterMode: TTelemetryFilterMode;

    FScrollOffset: Integer;
    FContentHeight: Integer;
    FMaxScroll: Integer;
    FCardHeight: Integer;
    FAnimationTime: Single;

    FFilterBoxes: array of TTelemetryFilterHitBox;
    FCardBoxes: array of TTelemetryCardHitBox;

    function MatchesFilter(AReport: TTelemetryReport): Boolean;
    function CollectVisibleReports(AGameState: TGameState;
      const AFactionID: string;
      out AInTransitCount, AUnreadCount: Integer): specialize TArray<TTelemetryReport>;
    procedure SortReports(var AReports: specialize TArray<TTelemetryReport>);
    function FindSystemName(AGameState: TGameState;
      const ASystemID: string): string;
    function GetFilterCaption(AMode: TTelemetryFilterMode): string;

    procedure ClampScroll;
    procedure RenderFilterBar(ABmp: TBGRABitmap; const ABarRect: TRect);
    procedure RenderActionBar(ABmp: TBGRABitmap; const ABarRect: TRect;
      AVisibleCount, AInTransitCount, AUnreadCount: Integer);
    procedure RenderReportCard(ABmp: TBGRABitmap; AGameState: TGameState;
      AReport: TTelemetryReport; const ACardRect: TRect;
      out ALocateRect, AArchiveRect: TRect);
    procedure RenderScrollbar(ABmp: TBGRABitmap; const ATrackRect: TRect);
    procedure RenderEmptyState(ABmp: TBGRABitmap; const AViewport: TRect;
      AInTransitCount: Integer);
  public
    constructor Create;

    procedure Update(ADeltaSeconds: Single);
    procedure Render(ABmp: TBGRABitmap; AGameState: TGameState;
      const ABounds: TRect);

    function HitTest(AX, AY: Integer): TTelemetryHitResult;
    function UpdateHover(AX, AY: Integer): Boolean;
    procedure ClearHover;

    procedure ScrollBy(ADeltaPixels: Integer);
    procedure ScrollToTop;
    procedure SetFilterMode(AMode: TTelemetryFilterMode);

    function MarkAllVisibleRead(AGameState: TGameState): Integer;
    function ArchiveAllRead(AGameState: TGameState): Integer;
    function ArchiveReportByID(AGameState: TGameState;
      const AReportID: string): Boolean;

    property Bounds: TRect read FBounds;
    property FilterMode: TTelemetryFilterMode read FFilterMode write SetFilterMode;
    property SelectedReportID: string read FSelectedReportID write FSelectedReportID;
    property HoveredReportID: string read FHoveredReportID;
    property ScrollOffset: Integer read FScrollOffset;
    property MaxScroll: Integer read FMaxScroll;
    property CardHeight: Integer read FCardHeight write FCardHeight;
  end;

implementation

const
  PANEL_HEADER_HEIGHT = 28;
  FILTER_BAR_HEIGHT   = 26;
  ACTION_BAR_HEIGHT   = 24;
  DEFAULT_CARD_HEIGHT = 96;
  SCROLLBAR_WIDTH     = 6;

{ TTelemetryInboxRenderer }

constructor TTelemetryInboxRenderer.Create;
begin
  inherited Create;
  FBounds := MakeRectI(0, 0, 0, 0);
  FListViewport := MakeRectI(0, 0, 0, 0);
  FMarkAllReadRect := MakeRectI(0, 0, 0, 0);
  FArchiveReadRect := MakeRectI(0, 0, 0, 0);

  FFilterMode := tfmAll;
  FSelectedReportID := '';
  FHoveredReportID := '';
  FHoveredHitKind := thkNone;
  FHoveredFilterMode := tfmAll;

  FScrollOffset := 0;
  FContentHeight := 0;
  FMaxScroll := 0;
  FCardHeight := DEFAULT_CARD_HEIGHT;
  FAnimationTime := 0.0;

  SetLength(FFilterBoxes, 0);
  SetLength(FCardBoxes, 0);
end;

procedure TTelemetryInboxRenderer.Update(ADeltaSeconds: Single);
begin
  if ADeltaSeconds > 0.0 then
  begin
    FAnimationTime := FAnimationTime + ADeltaSeconds;
    if FAnimationTime > 10000.0 then
      FAnimationTime := FAnimationTime - 10000.0;
  end;
end;

function TTelemetryInboxRenderer.GetFilterCaption(
  AMode: TTelemetryFilterMode): string;
begin
  case AMode of
    tfmAll:        Result := 'ALL';
    tfmUnread:     Result := 'NEW';
    tfmCritical:   Result := 'CRIT';
    tfmCombat:     Result := 'CBT';
    tfmRelay:      Result := 'RLY';
    tfmGovernance: Result := 'GOV';
  else
    Result := 'ALL';
  end;
end;

function TTelemetryInboxRenderer.MatchesFilter(AReport: TTelemetryReport): Boolean;
begin
  Result := False;
  if AReport = nil then
    Exit;

  case FFilterMode of
    tfmAll:
      Result := True;
    tfmUnread:
      Result := not AReport.IsRead;
    tfmCritical:
      Result := AReport.IsCritical or AReport.IsWarning;
    tfmCombat:
      Result := AReport.Category = CATEGORY_COMBAT;
    tfmRelay:
      Result := AReport.Category = CATEGORY_RELAY;
    tfmGovernance:
      Result := (AReport.Category = CATEGORY_GOVERNANCE) or
                (AReport.Category = CATEGORY_SENATE);
  else
    Result := True;
  end;
end;

function TTelemetryInboxRenderer.CollectVisibleReports(AGameState: TGameState;
  const AFactionID: string;
  out AInTransitCount, AUnreadCount: Integer): specialize TArray<TTelemetryReport>;
var
  I, Count: Integer;
  Rep: TTelemetryReport;
begin
  Result := nil;
  AInTransitCount := 0;
  AUnreadCount := 0;

  if (AGameState = nil) or (AFactionID = '') then
    Exit;

  Count := 0;
  SetLength(Result, AGameState.TelemetryReports.Count);

  for I := 0 to AGameState.TelemetryReports.Count - 1 do
  begin
    Rep := AGameState.TelemetryReports[I];
    if Rep.FactionID <> AFactionID then
      Continue;

    if Rep.IsInTransitAtTurn(AGameState.CurrentTurn) then
    begin
      Inc(AInTransitCount);
      Continue;
    end;

    if not Rep.IsVisibleAtTurn(AGameState.CurrentTurn) then
      Continue;

    if not Rep.IsRead then
      Inc(AUnreadCount);

    if MatchesFilter(Rep) then
    begin
      Result[Count] := Rep;
      Inc(Count);
    end;
  end;

  SetLength(Result, Count);
  SortReports(Result);
end;

procedure TTelemetryInboxRenderer.SortReports(
  var AReports: specialize TArray<TTelemetryReport>);
var
  I, J: Integer;
  Key: TTelemetryReport;

  function ShouldComeBefore(A, B: TTelemetryReport): Boolean;
  begin
    if A.TurnArrival <> B.TurnArrival then
      Exit(A.TurnArrival > B.TurnArrival);
    if A.IsRead <> B.IsRead then
      Exit(not A.IsRead);
    if A.GetSeverityRank <> B.GetSeverityRank then
      Exit(A.GetSeverityRank > B.GetSeverityRank);
    if A.TurnOccurred <> B.TurnOccurred then
      Exit(A.TurnOccurred > B.TurnOccurred);
    Result := A.ID > B.ID;
  end;

begin
  for I := 1 to High(AReports) do
  begin
    Key := AReports[I];
    J := I - 1;
    while (J >= 0) and ShouldComeBefore(Key, AReports[J]) do
    begin
      AReports[J + 1] := AReports[J];
      Dec(J);
    end;
    AReports[J + 1] := Key;
  end;
end;

function TTelemetryInboxRenderer.FindSystemName(AGameState: TGameState;
  const ASystemID: string): string;
var
  I: Integer;
begin
  Result := '';
  if (AGameState = nil) or (ASystemID = '') then
    Exit;

  for I := 0 to AGameState.StarSystems.Count - 1 do
    if AGameState.StarSystems[I].ID = ASystemID then
      Exit(AGameState.StarSystems[I].Name);
end;

procedure TTelemetryInboxRenderer.ClampScroll;
begin
  if FMaxScroll < 0 then
    FMaxScroll := 0;

  if FScrollOffset < 0 then
    FScrollOffset := 0
  else if FScrollOffset > FMaxScroll then
    FScrollOffset := FMaxScroll;
end;

procedure TTelemetryInboxRenderer.RenderFilterBar(ABmp: TBGRABitmap;
  const ABarRect: TRect);
const
  MODES: array[0..5] of TTelemetryFilterMode = (
    tfmAll, tfmUnread, tfmCritical, tfmCombat, tfmRelay, tfmGovernance
  );
var
  Pal: TThemePalette;
  I, Count, Gap, TabW, CurX: Integer;
  TabRect: TRect;
  IsActive, IsHov: Boolean;
  BgCol, BorderCol, TextCol: TBGRAPixel;
begin
  Pal := GameTheme.Palette;
  Count := Length(MODES);
  SetLength(FFilterBoxes, Count);

  Gap := 4;
  TabW := Max(28, (RectWidthI(ABarRect) - (Gap * (Count - 1))) div Count);
  CurX := ABarRect.Left;

  ApplyConsoleFont(ABmp, GameTheme.Typography.SizeMicro, True, False);

  for I := 0 to Count - 1 do
  begin
    if I = Count - 1 then
      TabRect := MakeRectI(CurX, ABarRect.Top, Max(24, ABarRect.Right - CurX), RectHeightI(ABarRect))
    else
      TabRect := MakeRectI(CurX, ABarRect.Top, TabW, RectHeightI(ABarRect));

    FFilterBoxes[I].Rect := TabRect;
    FFilterBoxes[I].Mode := MODES[I];
    FFilterBoxes[I].Caption := GetFilterCaption(MODES[I]);

    IsActive := (FFilterMode = MODES[I]);
    IsHov := (FHoveredHitKind = thkFilterTab) and (FHoveredFilterMode = MODES[I]);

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
    DrawTextCenterRect(ABmp, TabRect, FFilterBoxes[I].Caption, TextCol);

    Inc(CurX, TabW + Gap);
  end;
end;

procedure TTelemetryInboxRenderer.RenderActionBar(ABmp: TBGRABitmap;
  const ABarRect: TRect; AVisibleCount, AInTransitCount, AUnreadCount: Integer);
var
  Pal: TThemePalette;
  InfoStr: string;
  BtnW, BtnH, RightX: Integer;
  BgCol, BorderCol, TextCol: TBGRAPixel;
  TextY: Integer;
begin
  Pal := GameTheme.Palette;

  ApplyConsoleFont(ABmp, GameTheme.Typography.SizeMicro, False, False);
  TextY := ABarRect.Top + ((RectHeightI(ABarRect) - ABmp.TextSize('A').cy) div 2);

  if AInTransitCount > 0 then
    InfoStr := Format('%d LOGS // %d IN TRANSIT', [AVisibleCount, AInTransitCount])
  else
    InfoStr := Format('%d LOGS // LINK SYNCED', [AVisibleCount]);

  if AInTransitCount > 0 then
    DrawTextLeft(ABmp, ABarRect.Left, TextY, InfoStr, Pal.AccentAmber)
  else
    DrawTextLeft(ABmp, ABarRect.Left, TextY, InfoStr, Pal.TextMuted);

  BtnH := Min(20, RectHeightI(ABarRect));
  RightX := ABarRect.Right;

  { ARCHIVE READ Button }
  BtnW := 56;
  FArchiveReadRect := MakeRectI(RightX - BtnW, ABarRect.Top + ((RectHeightI(ABarRect) - BtnH) div 2),
    BtnW, BtnH);
  Dec(RightX, BtnW + 4);

  if FHoveredHitKind = thkArchiveRead then
  begin
    BgCol := BlendColor(Pal.BgCardHover, Pal.AccentAmber, 0.16);
    BorderCol := Pal.AccentAmber;
    TextCol := Pal.TextPrimary;
  end
  else
  begin
    BgCol := Pal.BgInput;
    BorderCol := Pal.BorderSubtle;
    TextCol := Pal.TextSecondary;
  end;
  ABmp.FillRect(FArchiveReadRect, BgCol, dmDrawWithTransparency);
  ABmp.Rectangle(FArchiveReadRect.Left, FArchiveReadRect.Top,
    FArchiveReadRect.Right, FArchiveReadRect.Bottom, BorderCol, dmDrawWithTransparency);
  DrawTextCenterRect(ABmp, FArchiveReadRect, 'CLEAR', TextCol);

  { MARK ALL READ Button }
  BtnW := 66;
  FMarkAllReadRect := MakeRectI(RightX - BtnW, ABarRect.Top + ((RectHeightI(ABarRect) - BtnH) div 2),
    BtnW, BtnH);

  if AUnreadCount <= 0 then
  begin
    BgCol := DarkenColor(Pal.BgInput, 0.20);
    BorderCol := Pal.BorderSubtle;
    TextCol := Pal.TextMuted;
  end
  else if FHoveredHitKind = thkMarkAllRead then
  begin
    BgCol := BlendColor(Pal.BgCardHover, Pal.AccentCyan, 0.20);
    BorderCol := Pal.AccentCyan;
    TextCol := Pal.TextPrimary;
  end
  else
  begin
    BgCol := Pal.BgInput;
    BorderCol := WithAlpha(Pal.AccentCyan, 140);
    TextCol := Pal.AccentCyan;
  end;
  ABmp.FillRect(FMarkAllReadRect, BgCol, dmDrawWithTransparency);
  ABmp.Rectangle(FMarkAllReadRect.Left, FMarkAllReadRect.Top,
    FMarkAllReadRect.Right, FMarkAllReadRect.Bottom, BorderCol, dmDrawWithTransparency);
  DrawTextCenterRect(ABmp, FMarkAllReadRect, 'READ ALL', TextCol);
end;

procedure TTelemetryInboxRenderer.RenderReportCard(ABmp: TBGRABitmap;
  AGameState: TGameState; AReport: TTelemetryReport; const ACardRect: TRect;
  out ALocateRect, AArchiveRect: TRect);
var
  Pal: TThemePalette;
  Typo: TThemeTypography;
  SevBg, SevBorder, SevText: TBGRAPixel;
  CardBg, CardBorder, StripCol, TitleCol, BodyCol: TBGRAPixel;
  IsSelected, IsHovered, IsLocHov, IsArchHov: Boolean;
  InnerL, InnerR, CurY, DelayW, FooterY: Integer;
  BodyRect: TRect;
  DelayText, TurnStamp, SysName, FooterLabel: string;
  PulseAlpha: Byte;
begin
  ALocateRect := MakeRectI(0, 0, 0, 0);
  AArchiveRect := MakeRectI(0, 0, 0, 0);

  if (ABmp = nil) or (AReport = nil) then
    Exit;

  Pal := GameTheme.Palette;
  Typo := GameTheme.Typography;
  GameTheme.GetSeverityColors(AReport.Severity, SevBg, SevBorder, SevText);

  IsSelected := (FSelectedReportID <> '') and (FSelectedReportID = AReport.ID);
  IsHovered := (FHoveredReportID <> '') and (FHoveredReportID = AReport.ID);

  if AReport.IsRead then
  begin
    CardBg := BlendColor(Pal.BgCard, SevBg, 0.30);
    CardBorder := BlendColor(Pal.BorderSubtle, SevBorder, 0.35);
    StripCol := WithAlpha(SevBorder, 165);
    TitleCol := Pal.TextSecondary;
    BodyCol := Pal.TextMuted;
  end
  else
  begin
    CardBg := BlendColor(Pal.BgCard, SevBg, 0.72);
    CardBorder := WithAlpha(SevBorder, 220);
    StripCol := SevBorder;
    TitleCol := Pal.TextPrimary;
    BodyCol := Pal.TextSecondary;
  end;

  DrawTacticalCard(ABmp, ACardRect, CardBg, CardBorder, StripCol, IsSelected, IsHovered);

  InnerL := ACardRect.Left + 10;
  InnerR := ACardRect.Right - 8;
  CurY := ACardRect.Top + 6;

  { Row 1: Delay badge + Turn stamp + Unread indicator + Archive [X] }
  DelayText := AReport.GetDelayTag;
  DelayW := DrawStatusBadge(ABmp, InnerL, CurY, DelayText,
    DarkenColor(SevBg, 0.15), WithAlpha(SevBorder, 190), SevText, 16);

  ApplyConsoleFont(ABmp, Typo.SizeMicro, False, False);
  if AReport.GetDelayTurns > 0 then
    TurnStamp := Format('T%d->T%d', [AReport.TurnOccurred, AReport.TurnArrival])
  else
    TurnStamp := Format('TURN %d', [AReport.TurnArrival]);
  DrawTextLeft(ABmp, InnerL + DelayW + 6, CurY + 2, TurnStamp, Pal.TextMuted);

  { Archive button [X] at top-right }
  AArchiveRect := MakeRectI(InnerR - 16, CurY, 16, 16);
  IsArchHov := IsHovered and (FHoveredHitKind = thkReportArchive);
  if IsArchHov then
  begin
    ABmp.FillRect(AArchiveRect, Pal.StatusCriticalBg, dmDrawWithTransparency);
    ABmp.Rectangle(AArchiveRect.Left, AArchiveRect.Top,
      AArchiveRect.Right, AArchiveRect.Bottom, Pal.AccentCrimson, dmDrawWithTransparency);
    DrawTextCenterRect(ABmp, AArchiveRect, 'X', Pal.StatusCriticalText);
  end
  else if IsHovered or IsSelected then
  begin
    ABmp.Rectangle(AArchiveRect.Left, AArchiveRect.Top,
      AArchiveRect.Right, AArchiveRect.Bottom, Pal.BorderSubtle, dmDrawWithTransparency);
    DrawTextCenterRect(ABmp, AArchiveRect, 'X', Pal.TextMuted);
  end;

  { Unread pulse dot }
  if not AReport.IsRead then
  begin
    PulseAlpha := Byte(Round(170.0 + (85.0 * Sin(FAnimationTime * 4.5))));
    ABmp.FillEllipseAntialias(
      AArchiveRect.Left - 8,
      CurY + 8,
      3.5,
      3.5,
      WithAlpha(SevBorder, PulseAlpha)
    );
  end;

  { Row 2: Title }
  Inc(CurY, 20);
  ApplyConsoleFont(ABmp, Typo.SizeSmall, True, False);
  DrawTextTruncated(ABmp, InnerL, CurY, InnerR - InnerL, AReport.Title, TitleCol);

  { Row 3: Body text (wrapped, max 2 lines) }
  Inc(CurY, 16);
  FooterY := ACardRect.Bottom - 20;
  BodyRect := MakeRectI(InnerL, CurY, InnerR - InnerL, Max(12, FooterY - CurY - 2));
  ApplyConsoleFont(ABmp, Typo.SizeMicro, False, False);
  DrawTextWrapped(ABmp, BodyRect, AReport.Body, BodyCol, 2, 2);

  { Row 4: Footer status + optional Locate System button }
  ABmp.DrawHorizLine(InnerL, FooterY - 3, InnerR - 1, WithAlpha(Pal.BorderSubtle, 160));
  ApplyConsoleFont(ABmp, Typo.SizeMicro, True, False);
  FooterLabel := AReport.GetStatusFooter;
  DrawTextLeft(ABmp, InnerL, FooterY + 2, FooterLabel, SevText);

  if AReport.HasSystemRef then
  begin
    SysName := FindSystemName(AGameState, AReport.SystemID);
    if SysName = '' then
      SysName := 'LOCATE'
    else
      SysName := UpperCase(SysName);

    SysName := TruncateTextToWidth(ABmp, '> ' + SysName, 118);
    ALocateRect := MakeRectI(
      InnerR - Max(56, ABmp.TextSize(SysName).cx + 10),
      FooterY,
      Max(56, ABmp.TextSize(SysName).cx + 10),
      16
    );
    IsLocHov := IsHovered and (FHoveredHitKind = thkReportLocate);
    if IsLocHov then
    begin
      ABmp.FillRect(ALocateRect, BlendColor(Pal.BgCardHover, Pal.AccentCyan, 0.25),
        dmDrawWithTransparency);
      ABmp.Rectangle(ALocateRect.Left, ALocateRect.Top,
        ALocateRect.Right, ALocateRect.Bottom, Pal.AccentCyan, dmDrawWithTransparency);
      DrawTextCenterRect(ABmp, ALocateRect, SysName, Pal.TextPrimary);
    end
    else
    begin
      ABmp.FillRect(ALocateRect, Pal.BgInput, dmDrawWithTransparency);
      ABmp.Rectangle(ALocateRect.Left, ALocateRect.Top,
        ALocateRect.Right, ALocateRect.Bottom, WithAlpha(Pal.AccentCyan, 150),
        dmDrawWithTransparency);
      DrawTextCenterRect(ABmp, ALocateRect, SysName, Pal.AccentCyan);
    end;
  end;
end;

procedure TTelemetryInboxRenderer.RenderScrollbar(ABmp: TBGRABitmap;
  const ATrackRect: TRect);
var
  Pal: TThemePalette;
  TrackH, ThumbH, ThumbY: Integer;
  ThumbRect: TRect;
  Ratio: Double;
begin
  if (ABmp = nil) or (FMaxScroll <= 0) or (FContentHeight <= 0) then
    Exit;

  Pal := GameTheme.Palette;
  TrackH := RectHeightI(ATrackRect);
  if TrackH <= 12 then
    Exit;

  ABmp.FillRect(ATrackRect, Pal.BgInput, dmDrawWithTransparency);

  ThumbH := Max(24, Round(TrackH * (RectHeightI(FListViewport) / FContentHeight)));
  ThumbH := Min(TrackH, ThumbH);

  Ratio := FScrollOffset / FMaxScroll;
  ThumbY := ATrackRect.Top + Round((TrackH - ThumbH) * Ratio);
  ThumbRect := MakeRectI(ATrackRect.Left + 1, ThumbY,
    Max(2, RectWidthI(ATrackRect) - 2), ThumbH);

  ABmp.FillRect(ThumbRect, WithAlpha(Pal.AccentCyan, 175), dmDrawWithTransparency);
end;

procedure TTelemetryInboxRenderer.RenderEmptyState(ABmp: TBGRABitmap;
  const AViewport: TRect; AInTransitCount: Integer);
var
  Pal: TThemePalette;
  Typo: TThemeTypography;
  CX, CY: Integer;
  SubMsg: string;
begin
  Pal := GameTheme.Palette;
  Typo := GameTheme.Typography;
  CX := (AViewport.Left + AViewport.Right) div 2;
  CY := AViewport.Top + (RectHeightI(AViewport) div 2) - 18;

  ApplyConsoleFont(ABmp, Typo.SizeSubtitle, True, False);
  DrawTextCenter(ABmp, CX, CY, 'NO TELEMETRY DISPATCHES', Pal.TextSecondary);

  ApplyConsoleFont(ABmp, Typo.SizeSmall, False, False);
  if AInTransitCount > 0 then
    SubMsg := Format('%d ENCRYPTED PACKETS IN SUBSPACE TRANSIT', [AInTransitCount])
  else
    SubMsg := 'SUBSPACE CHANNELS CLEAR // AWAITING SIGNALS';
  DrawTextCenter(ABmp, CX, CY + 20, SubMsg, Pal.TextMuted);
end;

procedure TTelemetryInboxRenderer.Render(ABmp: TBGRABitmap;
  AGameState: TGameState; const ABounds: TRect);
var
  Pal: TThemePalette;
  Lay: TThemeLayout;
  Pad, Gap, CurY, ListW, I, VisibleIdx: Integer;
  HeaderRight: string;
  FilterRect, ActionRect, TrackRect, CardRect, LocRect, ArchRect: TRect;
  Reports: specialize TArray<TTelemetryReport>;
  InTransitCount, UnreadCount: Integer;
  PrevClip: TRect;
  FactionID: string;
begin
  FBounds := ABounds;
  SetLength(FCardBoxes, 0);

  if ABmp = nil then
    Exit;

  Pal := GameTheme.Palette;
  Lay := GameTheme.Layout;
  Pad := Max(8, Lay.PanelPadding - 2);
  Gap := Max(6, Lay.CardSpacing);

  if AGameState <> nil then
    FactionID := AGameState.PlayerFactionID
  else
    FactionID := '';

  Reports := CollectVisibleReports(AGameState, FactionID, InTransitCount, UnreadCount);

  if UnreadCount > 0 then
    HeaderRight := Format('%d UNREAD', [UnreadCount])
  else
    HeaderRight := 'SYNCED';

  DrawTacticalPanel(
    ABmp,
    ABounds,
    'INCOMING TELEMETRY',
    UnreadCount > 0,
    HeaderRight,
    PANEL_HEADER_HEIGHT
  );

  CurY := ABounds.Top + PANEL_HEADER_HEIGHT + 8;

  { Filter Tabs }
  FilterRect := MakeRectI(
    ABounds.Left + Pad,
    CurY,
    Max(0, RectWidthI(ABounds) - (Pad * 2)),
    FILTER_BAR_HEIGHT
  );
  RenderFilterBar(ABmp, FilterRect);
  Inc(CurY, FILTER_BAR_HEIGHT + 6);

  { Status & Quick Action Bar }
  ActionRect := MakeRectI(
    ABounds.Left + Pad,
    CurY,
    Max(0, RectWidthI(ABounds) - (Pad * 2)),
    ACTION_BAR_HEIGHT
  );
  RenderActionBar(ABmp, ActionRect, Length(Reports), InTransitCount, UnreadCount);
  Inc(CurY, ACTION_BAR_HEIGHT + 4);

  DrawHorizontalDivider(ABmp, ABounds.Left + Pad, ABounds.Right - Pad - 1, CurY,
    Pal.BorderSubtle, True);
  Inc(CurY, 6);

  { Scrollable List Viewport }
  FListViewport := MakeRectI(
    ABounds.Left + Pad,
    CurY,
    Max(0, RectWidthI(ABounds) - (Pad * 2)),
    Max(0, ABounds.Bottom - CurY - Pad)
  );

  if Length(Reports) = 0 then
  begin
    FContentHeight := 0;
    FMaxScroll := 0;
    FScrollOffset := 0;
    RenderEmptyState(ABmp, FListViewport, InTransitCount);
    DrawScanlines(ABmp, ABounds, Lay.ScanlineAlpha, 4);
    Exit;
  end;

  FContentHeight := (Length(Reports) * FCardHeight) + ((Length(Reports) - 1) * Gap);
  FMaxScroll := Max(0, FContentHeight - RectHeightI(FListViewport));
  ClampScroll;

  if FMaxScroll > 0 then
    ListW := Max(40, RectWidthI(FListViewport) - SCROLLBAR_WIDTH - 4)
  else
    ListW := RectWidthI(FListViewport);

  SetLength(FCardBoxes, Length(Reports));
  VisibleIdx := 0;

  PrevClip := ABmp.ClipRect;
  ABmp.ClipRect := FListViewport;
  try
    for I := 0 to High(Reports) do
    begin
      CardRect := MakeRectI(
        FListViewport.Left,
        FListViewport.Top + (I * (FCardHeight + Gap)) - FScrollOffset,
        ListW,
        FCardHeight
      );

      if (CardRect.Bottom < FListViewport.Top) or
         (CardRect.Top > FListViewport.Bottom) then
        Continue;

      RenderReportCard(ABmp, AGameState, Reports[I], CardRect, LocRect, ArchRect);

      FCardBoxes[VisibleIdx].CardRect := CardRect;
      FCardBoxes[VisibleIdx].LocateRect := LocRect;
      FCardBoxes[VisibleIdx].ArchiveRect := ArchRect;
      FCardBoxes[VisibleIdx].ReportID := Reports[I].ID;
      FCardBoxes[VisibleIdx].SystemID := Reports[I].SystemID;
      Inc(VisibleIdx);
    end;
  finally
    ABmp.ClipRect := PrevClip;
  end;

  SetLength(FCardBoxes, VisibleIdx);

  if FMaxScroll > 0 then
  begin
    TrackRect := MakeRectI(
      FListViewport.Right - SCROLLBAR_WIDTH,
      FListViewport.Top,
      SCROLLBAR_WIDTH,
      RectHeightI(FListViewport)
    );
    RenderScrollbar(ABmp, TrackRect);
  end;

  DrawScanlines(ABmp, ABounds, Lay.ScanlineAlpha, 4);
end;

function TTelemetryInboxRenderer.HitTest(AX, AY: Integer): TTelemetryHitResult;
var
  I: Integer;
begin
  Result.Kind := thkNone;
  Result.FilterMode := FFilterMode;
  Result.ReportID := '';
  Result.SystemID := '';

  if not PtInRectI(FBounds, AX, AY) then
    Exit;

  for I := 0 to High(FFilterBoxes) do
  begin
    if PtInRectI(FFilterBoxes[I].Rect, AX, AY) then
    begin
      Result.Kind := thkFilterTab;
      Result.FilterMode := FFilterBoxes[I].Mode;
      Exit;
    end;
  end;

  if PtInRectI(FMarkAllReadRect, AX, AY) then
  begin
    Result.Kind := thkMarkAllRead;
    Exit;
  end;

  if PtInRectI(FArchiveReadRect, AX, AY) then
  begin
    Result.Kind := thkArchiveRead;
    Exit;
  end;

  if not PtInRectI(FListViewport, AX, AY) then
    Exit;

  for I := 0 to High(FCardBoxes) do
  begin
    if PtInRectI(FCardBoxes[I].CardRect, AX, AY) then
    begin
      Result.ReportID := FCardBoxes[I].ReportID;
      Result.SystemID := FCardBoxes[I].SystemID;

      if (RectWidthI(FCardBoxes[I].ArchiveRect) > 0) and
         PtInRectI(FCardBoxes[I].ArchiveRect, AX, AY) then
        Result.Kind := thkReportArchive
      else if (RectWidthI(FCardBoxes[I].LocateRect) > 0) and
              PtInRectI(FCardBoxes[I].LocateRect, AX, AY) then
        Result.Kind := thkReportLocate
      else
        Result.Kind := thkReportCard;

      Exit;
    end;
  end;
end;

function TTelemetryInboxRenderer.UpdateHover(AX, AY: Integer): Boolean;
var
  Hit: TTelemetryHitResult;
  PrevKind: TTelemetryHitKind;
  PrevRepID: string;
  PrevFilter: TTelemetryFilterMode;
begin
  PrevKind := FHoveredHitKind;
  PrevRepID := FHoveredReportID;
  PrevFilter := FHoveredFilterMode;

  Hit := HitTest(AX, AY);
  FHoveredHitKind := Hit.Kind;
  FHoveredReportID := Hit.ReportID;
  if Hit.Kind = thkFilterTab then
    FHoveredFilterMode := Hit.FilterMode;

  Result :=
    (PrevKind <> FHoveredHitKind) or
    (PrevRepID <> FHoveredReportID) or
    ((FHoveredHitKind = thkFilterTab) and (PrevFilter <> FHoveredFilterMode));
end;

procedure TTelemetryInboxRenderer.ClearHover;
begin
  FHoveredHitKind := thkNone;
  FHoveredReportID := '';
end;

procedure TTelemetryInboxRenderer.ScrollBy(ADeltaPixels: Integer);
begin
  FScrollOffset := FScrollOffset + ADeltaPixels;
  ClampScroll;
end;

procedure TTelemetryInboxRenderer.ScrollToTop;
begin
  FScrollOffset := 0;
end;

procedure TTelemetryInboxRenderer.SetFilterMode(AMode: TTelemetryFilterMode);
begin
  if FFilterMode <> AMode then
  begin
    FFilterMode := AMode;
    FScrollOffset := 0;
  end;
end;

function TTelemetryInboxRenderer.MarkAllVisibleRead(
  AGameState: TGameState): Integer;
var
  I: Integer;
  Rep: TTelemetryReport;
begin
  Result := 0;
  if AGameState = nil then
    Exit;

  for I := 0 to AGameState.TelemetryReports.Count - 1 do
  begin
    Rep := AGameState.TelemetryReports[I];
    if (Rep.FactionID = AGameState.PlayerFactionID) and
       Rep.IsVisibleAtTurn(AGameState.CurrentTurn) and
       (not Rep.IsRead) then
    begin
      Rep.MarkAsRead;
      Inc(Result);
    end;
  end;
end;

function TTelemetryInboxRenderer.ArchiveAllRead(AGameState: TGameState): Integer;
var
  I: Integer;
  Rep: TTelemetryReport;
begin
  Result := 0;
  if AGameState = nil then
    Exit;

  for I := 0 to AGameState.TelemetryReports.Count - 1 do
  begin
    Rep := AGameState.TelemetryReports[I];
    if (Rep.FactionID = AGameState.PlayerFactionID) and
       Rep.IsVisibleAtTurn(AGameState.CurrentTurn) and
       Rep.IsRead then
    begin
      Rep.Archive;
      if FSelectedReportID = Rep.ID then
        FSelectedReportID := '';
      Inc(Result);
    end;
  end;

  ClampScroll;
end;

function TTelemetryInboxRenderer.ArchiveReportByID(AGameState: TGameState;
  const AReportID: string): Boolean;
var
  Rep: TTelemetryReport;
begin
  Result := False;
  if (AGameState = nil) or (AReportID = '') then
    Exit;

  Rep := FindTelemetryReportByID(AGameState.TelemetryReports, AReportID);
  if Rep <> nil then
  begin
    Rep.Archive;
    if FSelectedReportID = AReportID then
      FSelectedReportID := '';
    Result := True;
  end;
end;

end.

