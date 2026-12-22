unit uSectorInspectorRenderer;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, Math,
  BGRABitmap, BGRABitmapTypes,
  uConstants, uTypes, uTheme, uGameState,
  uStarSystem, uRelayNode, uGovernor, uShipBlueprint,
  uFleet, uFaction, uRenderHelpers;

type
  TSectorInspectorMode = (
    simOverview,
    simSystem,
    simFleet
  );

  TSectorInspectorHitKind = (
    sihkNone,
    sihkDirective,
    sihkCancelDirective,
    sihkDeployRelay,
    sihkRepairRelay,
    sihkSpoofRelay,
    sihkRecruitGovernor,
    sihkAuditGovernor,
    sihkCommendGovernor,
    sihkPurgeGovernor,
    sihkProxyFunding,
    sihkSelectFleet,
    sihkQueueShip,
    sihkCancelShipOrder,
    sihkOpenBlueprintDesigner,
    sihkPlotFleetMove,
    sihkCancelFleetOrder,
    sihkCycleFleetDoctrine,
    sihkSelectParentSystem
  );

  TSectorInspectorHitResult = record
    Kind: TSectorInspectorHitKind;
    TargetID: string;
    SecondaryID: string;
    OrderID: Integer;
  end;

  TInspectorHitBox = record
    Rect: TRect;
    Kind: TSectorInspectorHitKind;
    TargetID: string;
    SecondaryID: string;
    OrderID: Integer;
    Disabled: Boolean;
  end;

  { TSectorInspectorRenderer }

  TSectorInspectorRenderer = class
  private
    FBounds: TRect;
    FContentViewport: TRect;
    FSelectedSystemID: string;
    FSelectedFleetID: string;
    FIsPlottingMove: Boolean;

    FScrollOffset: Integer;
    FContentHeight: Integer;
    FMaxScroll: Integer;
    FAnimationTime: Single;

    FHoveredHitIndex: Integer;
    FHitBoxes: array of TInspectorHitBox;

    FImageBaseDir: string;
    FImageCache: TStringList;

    function FindSystemByID(AGameState: TGameState;
      const ASystemID: string): TStarSystem;
    function FindRelayAtSystem(AGameState: TGameState;
      const ASystemID: string): TRelayNode;
    function FindGovernorAtSystem(AGameState: TGameState;
      const ASystemID: string): TGovernor;
    function FindDirectiveByID(AGameState: TGameState;
      const ADirectiveID: string): TDirectiveDef;
    function FindTechByID(AGameState: TGameState;
      const ATechID: string): TTechDef;
    function FindDefaultPlayerBlueprint(AGameState: TGameState;
      const AFactionID: string): TShipBlueprint;

    function NormalizeAssetKey(const AValue: string): string;
    function ResolveSystemImagePath(ASystem: TStarSystem): string;
    function GetSystemImage(ASystem: TStarSystem): TBGRABitmap;
    procedure RenderSystemVisualCard(ABmp: TBGRABitmap; ASystem: TStarSystem;
      const ACardRect: TRect; const AOwnerColor: TBGRAPixel);
    procedure SetImageBaseDir(const AValue: string);

    procedure ClearHitBoxes;
    function RegisterHitBox(const ARect: TRect; AKind: TSectorInspectorHitKind;
      const ATargetID: string = ''; const ASecondaryID: string = '';
      AOrderID: Integer = 0; ADisabled: Boolean = False): Boolean;
    function IsBoxHovered(AKind: TSectorInspectorHitKind;
      const ATargetID: string = ''; AOrderID: Integer = 0): Boolean;
    procedure ClampScroll;

    function DrawSectionTitle(ABmp: TBGRABitmap; AX, AY, AWidth: Integer;
      const ATitle: string; const ARightNote: string = ''): Integer;
    function DrawKeyValueRow(ABmp: TBGRABitmap; AX, AY, AWidth: Integer;
      const ALabel, AValue: string; const AValueColor: TBGRAPixel): Integer;

    procedure RenderOverviewContent(ABmp: TBGRABitmap; AGameState: TGameState;
      const AArea: TRect; var ACurY: Integer);
    procedure RenderSystemContent(ABmp: TBGRABitmap; AGameState: TGameState;
      ASystem: TStarSystem; const AArea: TRect; var ACurY: Integer);
    procedure RenderFleetContent(ABmp: TBGRABitmap; AGameState: TGameState;
      AFleet: TFleet; const AArea: TRect; var ACurY: Integer);
    procedure RenderScrollbar(ABmp: TBGRABitmap; const ATrackRect: TRect);

    procedure SetSelectedSystemID(const AValue: string);
    procedure SetSelectedFleetID(const AValue: string);
  public
    constructor Create;
    destructor Destroy; override;

    procedure Update(ADeltaSeconds: Single);
    procedure Render(ABmp: TBGRABitmap; AGameState: TGameState;
      const ABounds: TRect);

    function GetActiveMode(AGameState: TGameState): TSectorInspectorMode;
    function HitTest(AX, AY: Integer): TSectorInspectorHitResult;
    function UpdateHover(AX, AY: Integer): Boolean;
    procedure ClearHover;
    procedure ClearImageCache;

    procedure ScrollBy(ADeltaPixels: Integer);
    procedure ScrollToTop;
    procedure SelectSystem(const ASystemID: string);
    procedure SelectFleet(const AFleetID: string);
    procedure ClearSelection;

    property Bounds: TRect read FBounds;
    property ImageBaseDir: string read FImageBaseDir write SetImageBaseDir;
    property SelectedSystemID: string read FSelectedSystemID write SetSelectedSystemID;
    property SelectedFleetID: string read FSelectedFleetID write SetSelectedFleetID;
    property IsPlottingMove: Boolean read FIsPlottingMove write FIsPlottingMove;
    property ScrollOffset: Integer read FScrollOffset;
    property MaxScroll: Integer read FMaxScroll;
  end;

implementation

const
  PANEL_HEADER_HEIGHT = 28;
  SCROLLBAR_WIDTH     = 6;
  SECTOR_IMAGE_HEIGHT = 110;

{ TSectorInspectorRenderer }

constructor TSectorInspectorRenderer.Create;
begin
  inherited Create;
  FBounds := MakeRectI(0, 0, 0, 0);
  FContentViewport := MakeRectI(0, 0, 0, 0);
  FSelectedSystemID := '';
  FSelectedFleetID := '';
  FIsPlottingMove := False;

  FScrollOffset := 0;
  FContentHeight := 0;
  FMaxScroll := 0;
  FAnimationTime := 0.0;

  FHoveredHitIndex := -1;
  SetLength(FHitBoxes, 0);

  FImageBaseDir := IncludeTrailingPathDelimiter(ExtractFilePath(ParamStr(0))) +
    'asset' + PathDelim + 'images' + PathDelim;
  FImageCache := TStringList.Create;
  FImageCache.OwnsObjects := True;
  FImageCache.CaseSensitive := False;
end;

destructor TSectorInspectorRenderer.Destroy;
begin
  FreeAndNil(FImageCache);
  inherited Destroy;
end;

procedure TSectorInspectorRenderer.SetImageBaseDir(const AValue: string);
var
  Normalized: string;
begin
  Normalized := Trim(AValue);
  if Normalized <> '' then
    Normalized := IncludeTrailingPathDelimiter(Normalized);

  if FImageBaseDir <> Normalized then
  begin
    FImageBaseDir := Normalized;
    ClearImageCache;
  end;
end;

procedure TSectorInspectorRenderer.ClearImageCache;
begin
  if FImageCache <> nil then
    FImageCache.Clear;
end;

function TSectorInspectorRenderer.NormalizeAssetKey(const AValue: string): string;
begin
  Result := LowerCase(Trim(AValue));
  Result := StringReplace(Result, ' ', '_', [rfReplaceAll]);
  Result := StringReplace(Result, '-', '_', [rfReplaceAll]);
end;

function TSectorInspectorRenderer.ResolveSystemImagePath(
  ASystem: TStarSystem): string;
var
  Key, PlanetKey, Candidate: string;
begin
  Result := '';
  if (ASystem = nil) or (FImageBaseDir = '') then
    Exit;

  Key := ASystem.GetImageKey;

  { 1. Exact file name if extension is already specified }
  if (Key <> '') and (ExtractFileExt(Key) <> '') then
  begin
    Candidate := FImageBaseDir + Key;
    if FileExists(Candidate) then
      Exit(Candidate);
  end;

  { 2. By system ID / ImageKey (e.g., sys_solis.png or sector_sys_solis.png) }
  if Key <> '' then
  begin
    Candidate := FImageBaseDir + Key + '.png';
    if FileExists(Candidate) then Exit(Candidate);

    Candidate := FImageBaseDir + Key + '.jpg';
    if FileExists(Candidate) then Exit(Candidate);

    Candidate := FImageBaseDir + 'sector_' + Key + '.png';
    if FileExists(Candidate) then Exit(Candidate);

    Candidate := FImageBaseDir + 'sector_' + Key + '.jpg';
    if FileExists(Candidate) then Exit(Candidate);
  end;

  { 3. Fallback by PlanetClass (e.g., terran.png, barren.jpg) }
  PlanetKey := NormalizeAssetKey(ASystem.PlanetClass);
  if PlanetKey <> '' then
  begin
    Candidate := FImageBaseDir + PlanetKey + '.png';
    if FileExists(Candidate) then Exit(Candidate);

    Candidate := FImageBaseDir + PlanetKey + '.jpg';
    if FileExists(Candidate) then Exit(Candidate);
  end;

  { 4. Global fallback image }
  Candidate := FImageBaseDir + 'default.png';
  if FileExists(Candidate) then Exit(Candidate);

  Candidate := FImageBaseDir + 'default.jpg';
  if FileExists(Candidate) then Exit(Candidate);
end;

function TSectorInspectorRenderer.GetSystemImage(
  ASystem: TStarSystem): TBGRABitmap;
var
  CacheKey, FilePath: string;
  Idx: Integer;
  LoadedBmp: TBGRABitmap;
begin
  Result := nil;
  if (ASystem = nil) or (FImageCache = nil) then
    Exit;

  CacheKey := ASystem.ID + '|' + ASystem.ImageFile;
  Idx := FImageCache.IndexOf(CacheKey);
  if Idx >= 0 then
    Exit(TBGRABitmap(FImageCache.Objects[Idx]));

  LoadedBmp := nil;
  FilePath := ResolveSystemImagePath(ASystem);
  if FilePath <> '' then
  begin
    try
      LoadedBmp := TBGRABitmap.Create(FilePath);
      if (LoadedBmp.Width <= 0) or (LoadedBmp.Height <= 0) then
        FreeAndNil(LoadedBmp);
    except
      FreeAndNil(LoadedBmp);
    end;
  end;

  { Cache both found bitmaps and nil misses to avoid repeated disk I/O }
  FImageCache.AddObject(CacheKey, LoadedBmp);
  Result := LoadedBmp;
end;

procedure TSectorInspectorRenderer.RenderSystemVisualCard(ABmp: TBGRABitmap;
  ASystem: TStarSystem; const ACardRect: TRect; const AOwnerColor: TBGRAPixel);
var
  Pal: TThemePalette;
  Typo: TThemeTypography;
  SectorBmp: TBGRABitmap;
  ImgRect, ClipRect, DestRect, FooterRect: TRect;
  SrcAspect, DstAspect: Double;
  DrawW, DrawH, DrawX, DrawY, CenterX, CenterY, PlanetR: Integer;
begin
  Pal := GameTheme.Palette;
  Typo := GameTheme.Typography;

  DrawTacticalCard(ABmp, ACardRect, Pal.BgInput, Pal.BorderDefault, AOwnerColor, False, False);

  ImgRect := MakeRectI(
    ACardRect.Left + 2,
    ACardRect.Top + 2,
    Max(0, RectWidthI(ACardRect) - 4),
    Max(0, RectHeightI(ACardRect) - 4)
  );

  if (RectWidthI(ImgRect) <= 4) or (RectHeightI(ImgRect) <= 4) then
    Exit;

  if not Types.IntersectRect(ClipRect, FContentViewport, ImgRect) then
    Exit;

  SectorBmp := GetSystemImage(ASystem);

  ABmp.ClipRect := ClipRect;
  try
    if SectorBmp <> nil then
    begin
      { Aspect-fill (cover) inside ImgRect }
      SrcAspect := SectorBmp.Width / Max(1, SectorBmp.Height);
      DstAspect := RectWidthI(ImgRect) / Max(1, RectHeightI(ImgRect));

      if SrcAspect > DstAspect then
      begin
        DrawH := RectHeightI(ImgRect);
        DrawW := Round(DrawH * SrcAspect);
      end
      else
      begin
        DrawW := RectWidthI(ImgRect);
        DrawH := Round(DrawW / SrcAspect);
      end;

      DrawX := ImgRect.Left + ((RectWidthI(ImgRect) - DrawW) div 2);
      DrawY := ImgRect.Top + ((RectHeightI(ImgRect) - DrawH) div 2);
      DestRect := MakeRectI(DrawX, DrawY, DrawW, DrawH);

      ABmp.StretchPutImage(DestRect, SectorBmp, dmDrawWithTransparency);
    end
    else
    begin
      { Procedural sci-fi fallback when image file is not yet placed }
      ABmp.FillRect(ImgRect, DarkenColor(AOwnerColor, 0.86), dmSet);

      CenterX := ImgRect.Left + (RectWidthI(ImgRect) div 2);
      CenterY := ImgRect.Top + (RectHeightI(ImgRect) div 2) - 4;
      PlanetR := Min(26, (RectHeightI(ImgRect) div 3));

      ABmp.EllipseAntialias(CenterX, CenterY, PlanetR + 12, PlanetR div 2,
        WithAlpha(AOwnerColor, 85), 1.0);
      ABmp.FillEllipseAntialias(CenterX, CenterY, PlanetR, PlanetR,
        WithAlpha(AOwnerColor, 140));
      ABmp.EllipseAntialias(CenterX, CenterY, PlanetR, PlanetR,
        LightenColor(AOwnerColor, 0.20), 1.2);

      ApplyConsoleFont(ABmp, Typo.SizeMicro, False, False);
      DrawTextCenter(ABmp, CenterX, ImgRect.Top + 6,
        Format('NO FEED // %s.png', [ASystem.GetImageKey]), Pal.TextSecondary);
    end;

    { Subtle bottom overlay caption }
    FooterRect := MakeRectI(ImgRect.Left, ImgRect.Bottom - 20, RectWidthI(ImgRect), 20);
    ABmp.FillRect(FooterRect, BGRA(6, 12, 22, 185), dmDrawWithTransparency);
    ABmp.DrawHorizLine(FooterRect.Left, FooterRect.Top, FooterRect.Right - 1,
      WithAlpha(AOwnerColor, 120));

    ApplyConsoleFont(ABmp, Typo.SizeMicro, True, False);
    DrawTextTruncated(ABmp, FooterRect.Left + 8, FooterRect.Top + 4,
      Max(40, RectWidthI(FooterRect) - 104),
      UpperCase(ASystem.PlanetClass), Pal.TextPrimary);

    ApplyConsoleFont(ABmp, Typo.SizeMicro, False, False);
    DrawTextRight(ABmp, FooterRect.Right - 8, FooterRect.Top + 4,
      'ORBITAL FEED', LightenColor(AOwnerColor, 0.25));
  finally
    ABmp.ClipRect := FContentViewport;
  end;
end;

procedure TSectorInspectorRenderer.Update(ADeltaSeconds: Single);
begin
  if ADeltaSeconds > 0.0 then
  begin
    FAnimationTime := FAnimationTime + ADeltaSeconds;
    if FAnimationTime > 10000.0 then
      FAnimationTime := FAnimationTime - 10000.0;
  end;
end;

function TSectorInspectorRenderer.FindSystemByID(AGameState: TGameState;
  const ASystemID: string): TStarSystem;
var
  I: Integer;
begin
  Result := nil;
  if (AGameState = nil) or (ASystemID = '') then
    Exit;
  for I := 0 to AGameState.StarSystems.Count - 1 do
    if AGameState.StarSystems[I].ID = ASystemID then
      Exit(AGameState.StarSystems[I]);
end;

function TSectorInspectorRenderer.FindRelayAtSystem(AGameState: TGameState;
  const ASystemID: string): TRelayNode;
var
  I: Integer;
begin
  Result := nil;
  if (AGameState = nil) or (ASystemID = '') then
    Exit;
  for I := 0 to AGameState.RelayNodes.Count - 1 do
    if AGameState.RelayNodes[I].SystemID = ASystemID then
      Exit(AGameState.RelayNodes[I]);
end;

function TSectorInspectorRenderer.FindGovernorAtSystem(AGameState: TGameState;
  const ASystemID: string): TGovernor;
var
  I: Integer;
begin
  Result := nil;
  if (AGameState = nil) or (ASystemID = '') then
    Exit;
  for I := 0 to AGameState.Governors.Count - 1 do
    if AGameState.Governors[I].AssignedSystemID = ASystemID then
      Exit(AGameState.Governors[I]);
end;

function TSectorInspectorRenderer.FindDirectiveByID(AGameState: TGameState;
  const ADirectiveID: string): TDirectiveDef;
var
  I: Integer;
begin
  Result := nil;
  if (AGameState = nil) or (ADirectiveID = '') then
    Exit;
  for I := 0 to AGameState.Directives.Count - 1 do
    if AGameState.Directives[I].ID = ADirectiveID then
      Exit(AGameState.Directives[I]);
end;

function TSectorInspectorRenderer.FindTechByID(AGameState: TGameState;
  const ATechID: string): TTechDef;
var
  I: Integer;
begin
  Result := nil;
  if (AGameState = nil) or (ATechID = '') then
    Exit;
  for I := 0 to AGameState.Technologies.Count - 1 do
    if AGameState.Technologies[I].ID = ATechID then
      Exit(AGameState.Technologies[I]);
end;

function TSectorInspectorRenderer.FindDefaultPlayerBlueprint(
  AGameState: TGameState; const AFactionID: string): TShipBlueprint;
var
  I: Integer;
  BP: TShipBlueprint;
begin
  Result := nil;
  if (AGameState = nil) or (AFactionID = '') then
    Exit;
  for I := 0 to AGameState.Blueprints.Count - 1 do
  begin
    BP := AGameState.Blueprints[I];
    if (BP.FactionID = AFactionID) and BP.IsActive and BP.IsValid then
      Exit(BP);
  end;
end;

procedure TSectorInspectorRenderer.ClearHitBoxes;
begin
  SetLength(FHitBoxes, 0);
end;

function TSectorInspectorRenderer.RegisterHitBox(const ARect: TRect;
  AKind: TSectorInspectorHitKind; const ATargetID, ASecondaryID: string;
  AOrderID: Integer; ADisabled: Boolean): Boolean;
var
  Clipped: TRect;
  Idx: Integer;
begin
  Result := False;
  if AKind = sihkNone then
    Exit;

  Clipped.Left := Max(ARect.Left, FContentViewport.Left);
  Clipped.Top := Max(ARect.Top, FContentViewport.Top);
  Clipped.Right := Min(ARect.Right, FContentViewport.Right);
  Clipped.Bottom := Min(ARect.Bottom, FContentViewport.Bottom);

  if (Clipped.Right <= Clipped.Left) or (Clipped.Bottom <= Clipped.Top) then
    Exit;

  Idx := Length(FHitBoxes);
  SetLength(FHitBoxes, Idx + 1);
  FHitBoxes[Idx].Rect := Clipped;
  FHitBoxes[Idx].Kind := AKind;
  FHitBoxes[Idx].TargetID := ATargetID;
  FHitBoxes[Idx].SecondaryID := ASecondaryID;
  FHitBoxes[Idx].OrderID := AOrderID;
  FHitBoxes[Idx].Disabled := ADisabled;
  Result := True;
end;

function TSectorInspectorRenderer.IsBoxHovered(AKind: TSectorInspectorHitKind;
  const ATargetID: string; AOrderID: Integer): Boolean;
begin
  Result := False;
  if (FHoveredHitIndex < 0) or (FHoveredHitIndex > High(FHitBoxes)) then
    Exit;

  Result :=
    (FHitBoxes[FHoveredHitIndex].Kind = AKind) and
    (FHitBoxes[FHoveredHitIndex].TargetID = ATargetID) and
    (FHitBoxes[FHoveredHitIndex].OrderID = AOrderID) and
    (not FHitBoxes[FHoveredHitIndex].Disabled);
end;

procedure TSectorInspectorRenderer.ClampScroll;
begin
  if FMaxScroll < 0 then
    FMaxScroll := 0;

  if FScrollOffset < 0 then
    FScrollOffset := 0
  else if FScrollOffset > FMaxScroll then
    FScrollOffset := FMaxScroll;
end;

procedure TSectorInspectorRenderer.SetSelectedSystemID(const AValue: string);
begin
  if FSelectedSystemID <> AValue then
  begin
    FSelectedSystemID := AValue;
    FScrollOffset := 0;
    FHoveredHitIndex := -1;
  end;
end;

procedure TSectorInspectorRenderer.SetSelectedFleetID(const AValue: string);
begin
  if FSelectedFleetID <> AValue then
  begin
    FSelectedFleetID := AValue;
    FScrollOffset := 0;
    FHoveredHitIndex := -1;
  end;
end;

procedure TSectorInspectorRenderer.SelectSystem(const ASystemID: string);
begin
  FSelectedFleetID := '';
  FIsPlottingMove := False;
  SetSelectedSystemID(ASystemID);
end;

procedure TSectorInspectorRenderer.SelectFleet(const AFleetID: string);
begin
  FIsPlottingMove := False;
  SetSelectedFleetID(AFleetID);
end;

procedure TSectorInspectorRenderer.ClearSelection;
begin
  FSelectedSystemID := '';
  FSelectedFleetID := '';
  FIsPlottingMove := False;
  FScrollOffset := 0;
  FHoveredHitIndex := -1;
end;

function TSectorInspectorRenderer.GetActiveMode(
  AGameState: TGameState): TSectorInspectorMode;
begin
  Result := simOverview;
  if AGameState = nil then
    Exit;

  if (FSelectedFleetID <> '') and
     (FindFleetByID(AGameState.Fleets, FSelectedFleetID) <> nil) then
    Exit(simFleet);

  if (FSelectedSystemID <> '') and
     (FindSystemByID(AGameState, FSelectedSystemID) <> nil) then
    Exit(simSystem);
end;

function TSectorInspectorRenderer.DrawSectionTitle(ABmp: TBGRABitmap;
  AX, AY, AWidth: Integer; const ATitle, ARightNote: string): Integer;
var
  Pal: TThemePalette;
  Typo: TThemeTypography;
begin
  Pal := GameTheme.Palette;
  Typo := GameTheme.Typography;

  ABmp.FillRect(AX, AY + 2, AX + 3, AY + 14, Pal.AccentCyan, dmSet);

  ApplyConsoleFont(ABmp, Typo.SizeSmall, True, False);
  DrawTextLeft(ABmp, AX + 8, AY + 1, ATitle, Pal.AccentCyan);

  if ARightNote <> '' then
  begin
    ApplyConsoleFont(ABmp, Typo.SizeMicro, False, False);
    DrawTextRight(ABmp, AX + AWidth, AY + 2, ARightNote, Pal.TextMuted);
  end;

  DrawHorizontalDivider(ABmp, AX, AX + AWidth - 1, AY + 18, Pal.BorderSubtle, False);
  Result := AY + 24;
end;

function TSectorInspectorRenderer.DrawKeyValueRow(ABmp: TBGRABitmap;
  AX, AY, AWidth: Integer; const ALabel, AValue: string;
  const AValueColor: TBGRAPixel): Integer;
var
  Pal: TThemePalette;
  Typo: TThemeTypography;
begin
  Pal := GameTheme.Palette;
  Typo := GameTheme.Typography;

  ApplyConsoleFont(ABmp, Typo.SizeSmall, False, False);
  DrawTextLeft(ABmp, AX, AY, ALabel, Pal.TextSecondary);

  ApplyConsoleFont(ABmp, Typo.SizeSmall, True, False);
  DrawTextRight(ABmp, AX + AWidth, AY, AValue, AValueColor);

  Result := AY + 17;
end;

procedure TSectorInspectorRenderer.RenderOverviewContent(ABmp: TBGRABitmap;
  AGameState: TGameState; const AArea: TRect; var ACurY: Integer);
var
  Pal: TThemePalette;
  Typo: TThemeTypography;
  Player: TFaction;
  SystemsOwned, RelaysOnline, TotalFleets, TotalShips, I: Integer;
  ActiveTech: TTechDef;
  TechProg, TechRatio: Double;
  CardRect, BarRect, BtnRect: TRect;
  X, W: Integer;
begin
  Pal := GameTheme.Palette;
  Typo := GameTheme.Typography;
  X := AArea.Left;
  W := RectWidthI(AArea);

  if AGameState = nil then
    Exit;

  Player := FindFactionByID(AGameState.Factions, AGameState.PlayerFactionID);
  if Player = nil then
    Player := FindPlayerFaction(AGameState.Factions);

  ACurY := DrawSectionTitle(ABmp, X, ACurY, W, 'IMPERIAL COMMAND SUMMARY',
    Format('TURN %d', [AGameState.CurrentTurn]));

  if Player = nil then
    Exit;

  SystemsOwned := 0;
  for I := 0 to AGameState.StarSystems.Count - 1 do
    if AGameState.StarSystems[I].IsOwnedBy(Player.ID) then
      Inc(SystemsOwned);

  RelaysOnline := 0;
  for I := 0 to AGameState.RelayNodes.Count - 1 do
    if AGameState.RelayNodes[I].IsOwnedBy(Player.ID) and
       AGameState.RelayNodes[I].IsOperational then
      Inc(RelaysOnline);

  TotalFleets := 0;
  TotalShips := 0;
  for I := 0 to AGameState.Fleets.Count - 1 do
    if AGameState.Fleets[I].IsOwnedBy(Player.ID) and
       (not AGameState.Fleets[I].IsDestroyed) then
    begin
      Inc(TotalFleets);
      Inc(TotalShips, AGameState.Fleets[I].GetTotalShipCount);
    end;

  CardRect := MakeRectI(X, ACurY, W, 118);
  DrawTacticalCard(ABmp, CardRect, Pal.BgCard, Pal.BorderDefault, Pal.AccentCyan, False, False);
  Inc(ACurY, 8);
  ACurY := DrawKeyValueRow(ABmp, X + 10, ACurY, W - 18, 'DIRECTORATE',
    UpperCase(Player.ShortName), Pal.AccentCyan);
  ACurY := DrawKeyValueRow(ABmp, X + 10, ACurY, W - 18, 'SYSTEMS CONTROLLED',
    Format('%d / %d', [SystemsOwned, AGameState.StarSystems.Count]), Pal.TextPrimary);
  ACurY := DrawKeyValueRow(ABmp, X + 10, ACurY, W - 18, 'ACTIVE RELAY NODES',
    IntToStr(RelaysOnline), Pal.AccentEmerald);
  ACurY := DrawKeyValueRow(ABmp, X + 10, ACurY, W - 18, 'NAVAL ASSETS',
    Format('%d FLEETS (%d SHIPS)', [TotalFleets, TotalShips]), Pal.TextPrimary);
  ACurY := DrawKeyValueRow(ABmp, X + 10, ACurY, W - 18, 'SENATE WEIGHT',
    Format('%d VOTES // NEXT T-%d', [Player.SenateVotes,
      Max(0, AGameState.NextSenateTurn - AGameState.CurrentTurn)]), Pal.AccentAmber);
  ACurY := DrawKeyValueRow(ABmp, X + 10, ACurY, W - 18, 'COMMAND CAPACITY',
    Format('%d / %d', [Player.CommandUsed, Player.CommandCapacity]),
    Pal.TextPrimary);

  ACurY := CardRect.Bottom + 12;

  { Active Research Block }
  ACurY := DrawSectionTitle(ABmp, X, ACurY, W, 'RESEARCH TELEMETRY',
    Format('+%.0f/T', [Player.NetResearchPerTurn]));

  ActiveTech := FindTechByID(AGameState, Player.ActiveTechID);
  CardRect := MakeRectI(X, ACurY, W, 58);
  DrawTacticalCard(ABmp, CardRect, Pal.BgCard, Pal.BorderDefault, Pal.AccentPurple, False, False);

  if ActiveTech <> nil then
  begin
    TechProg := Player.GetTechProgress(ActiveTech.ID);
    if ActiveTech.ResearchCost > 0.0 then
      TechRatio := TechProg / ActiveTech.ResearchCost
    else
      TechRatio := 1.0;

    ApplyConsoleFont(ABmp, Typo.SizeSmall, True, False);
    DrawTextTruncated(ABmp, X + 10, ACurY + 8, W - 18,
      Format('[%s] %s', [ActiveTech.Code, UpperCase(ActiveTech.Name)]), Pal.TextPrimary);

    ApplyConsoleFont(ABmp, Typo.SizeMicro, False, False);
    DrawTextLeft(ABmp, X + 10, ACurY + 25,
      Format('PROGRESS: %.0f / %.0f PTS', [TechProg, ActiveTech.ResearchCost]),
      Pal.TextSecondary);

    BarRect := MakeRectI(X + 10, ACurY + 41, W - 18, 9);
    DrawProgressBar(ABmp, BarRect, TechRatio, Pal.AccentPurple, Pal.BgInput,
      Pal.BorderSubtle, 10);
  end
  else
  begin
    ApplyConsoleFont(ABmp, Typo.SizeSmall, True, False);
    DrawTextLeft(ABmp, X + 10, ACurY + 12, 'NO ACTIVE RESEARCH PROJECT', Pal.AccentAmber);
    ApplyConsoleFont(ABmp, Typo.SizeMicro, False, False);
    DrawTextLeft(ABmp, X + 10, ACurY + 30, 'OPEN TECH MATRIX TO ASSIGN LABS', Pal.TextMuted);
  end;

  ACurY := CardRect.Bottom + 12;

  { Quick Ship Engineering Button }
  BtnRect := MakeRectI(X, ACurY, W, 34);
  DrawTacticalButton(
    ABmp,
    BtnRect,
    'OPEN ENGINEERING BLUEPRINT BAY',
    Pal.AccentCyan,
    IsBoxHovered(sihkOpenBlueprintDesigner),
    False,
    False
  );
  RegisterHitBox(BtnRect, sihkOpenBlueprintDesigner);
  Inc(ACurY, 44);

  { Tactical Hint Card }
  CardRect := MakeRectI(X, ACurY, W, 56);
  DrawTacticalCard(ABmp, CardRect, Pal.BgInput, Pal.BorderSubtle, Pal.TextMuted, False, False);
  ApplyConsoleFont(ABmp, Typo.SizeMicro, False, False);
  DrawTextWrapped(
    ABmp,
    MakeRectI(X + 10, ACurY + 8, W - 18, 42),
    'SELECT ANY STAR SYSTEM OR FLEET ON THE SECTOR RADAR TO INSPECT TELEMETRY, ISSUE DIRECTIVES, OR DEPLOY RELAYS.',
    Pal.TextMuted,
    3,
    3
  );
  ACurY := CardRect.Bottom + 8;
end;

procedure TSectorInspectorRenderer.RenderSystemContent(ABmp: TBGRABitmap;
  AGameState: TGameState; ASystem: TStarSystem; const AArea: TRect;
  var ACurY: Integer);
var
  Pal: TThemePalette;
  Typo: TThemeTypography;
  OwnerFac, Player: TFaction;
  Relay: TRelayNode;
  Gov: TGovernor;
  DirDef, PendingDir: TDirectiveDef;
  BP: TShipBlueprint;
  Fleet: TFleet;
  Order: TShipyardOrder;
  IsPlayerOwned, IsHostile, IsBtnDisabled: Boolean;
  OwnerColor, LatBg, LatBorder, LatText, LoyColor, CorColor, StatusCol: TBGRAPixel;
  OwnerTag, RelayNote, DirCaption, DirSub, GovStatus: string;
  X, W, I, BadgeX, BadgeW, HalfW, CardH: Integer;
  CardRect, VisualRect, BarRect, BtnRect, BtnRect2: TRect;
  OrbRatio: Double;
  StationedCount, QueueCount: Integer;
begin
  Pal := GameTheme.Palette;
  Typo := GameTheme.Typography;
  X := AArea.Left;
  W := RectWidthI(AArea);

  Player := FindFactionByID(AGameState.Factions, AGameState.PlayerFactionID);
  OwnerFac := FindFactionByID(AGameState.Factions, ASystem.OwnerFactionID);
  IsPlayerOwned := ASystem.IsOwnedBy(AGameState.PlayerFactionID);
  IsHostile := (not ASystem.IsNeutral) and (not IsPlayerOwned);

  if OwnerFac <> nil then
  begin
    OwnerColor := HexToBGRA(OwnerFac.ColorPrimary, Pal.AccentCyan);
    OwnerTag := UpperCase(OwnerFac.Code);
  end
  else
  begin
    OwnerColor := Pal.TextSecondary;
    OwnerTag := 'NEUTRAL';
  end;

  { 1. System Header Card }
  CardRect := MakeRectI(X, ACurY, W, 86);
  DrawTacticalCard(ABmp, CardRect, Pal.BgCard, Pal.BorderDefault, OwnerColor, True, False);

  ApplyConsoleFont(ABmp, Typo.SizeSection, True, False);
  DrawTextTruncated(ABmp, X + 10, ACurY + 7, W - 96, UpperCase(ASystem.Name), Pal.TextPrimary);

  { Owner badge top-right }
  DrawStatusBadge(
    ABmp,
    X + W - 78,
    ACurY + 7,
    OwnerTag,
    DarkenColor(OwnerColor, 0.72),
    OwnerColor,
    LightenColor(OwnerColor, 0.25),
    18
  );

  ApplyConsoleFont(ABmp, Typo.SizeMicro, False, False);
  DrawTextTruncated(ABmp, X + 10, ACurY + 27, W - 18,
    Format('%s // %s', [UpperCase(ASystem.StarClass), UpperCase(ASystem.PlanetClass)]),
    Pal.TextSecondary);

  { Status Badges Row: Latency, Core, Anomaly, Nebula }
  BadgeX := X + 10;
  if ASystem.ComputedLatency >= LATENCY_UNREACHABLE then
  begin
    LatBg := Pal.StatusCriticalBg;
    LatBorder := Pal.StatusCriticalBorder;
    LatText := Pal.StatusCriticalText;
  end
  else if ASystem.ComputedLatency = 0 then
  begin
    LatBg := Pal.StatusSuccessBg;
    LatBorder := Pal.StatusSuccessBorder;
    LatText := Pal.StatusSuccessText;
  end
  else if ASystem.ComputedLatency = 1 then
  begin
    LatBg := Pal.StatusInfoBg;
    LatBorder := Pal.StatusInfoBorder;
    LatText := Pal.StatusInfoText;
  end
  else
  begin
    LatBg := Pal.StatusWarningBg;
    LatBorder := Pal.StatusWarningBorder;
    LatText := Pal.StatusWarningText;
  end;

  BadgeW := DrawStatusBadge(ABmp, BadgeX, ACurY + 46, ASystem.GetLatencyLabel,
    LatBg, LatBorder, LatText, 17);
  Inc(BadgeX, BadgeW + 5);

  if ASystem.IsCoreWorld then
  begin
    BadgeW := DrawStatusBadge(ABmp, BadgeX, ACurY + 46, 'CORE WORLD',
      Pal.StatusInfoBg, Pal.AccentCyan, Pal.AccentCyan, 17);
    Inc(BadgeX, BadgeW + 5);
  end;

  if ASystem.CanSurveyAnomaly then
  begin
    BadgeW := DrawStatusBadge(ABmp, BadgeX, ACurY + 46, 'ANOMALY',
      DarkenColor(Pal.AccentPurple, 0.72), Pal.AccentPurple, Pal.AccentPurple, 17);
    Inc(BadgeX, BadgeW + 5);
  end;

  if ASystem.HasNebula then
  begin
    DrawStatusBadge(ABmp, BadgeX, ACurY + 46, 'NEBULA +1T',
      Pal.StatusWarningBg, Pal.AccentAmber, Pal.AccentAmber, 17);
  end;

  { Population & Coords footer }
  ApplyConsoleFont(ABmp, Typo.SizeMicro, False, False);
  DrawTextLeft(ABmp, X + 10, ACurY + 68,
    Format('POP %.1fB  //  POS (%.0f, %.0f)',
      [ASystem.PopulationBillions, ASystem.X, ASystem.Y]),
    Pal.TextMuted);

  ACurY := CardRect.Bottom + 8;

  { 1B. Sector Visual Preview Card }
  VisualRect := MakeRectI(X, ACurY, W, SECTOR_IMAGE_HEIGHT);
  RenderSystemVisualCard(ABmp, ASystem, VisualRect, OwnerColor);
  ACurY := VisualRect.Bottom + 10;

  { 2. Yield & Orbital Defense Telemetry }
  ACurY := DrawSectionTitle(ABmp, X, ACurY, W, 'SECTOR OUTPUT & DEFENSE',
    Format('DEF %.0f', [ASystem.OrbitalDefense]));

  CardRect := MakeRectI(X, ACurY, W, 86);
  DrawTacticalCard(ABmp, CardRect, Pal.BgCard, Pal.BorderSubtle, Pal.AccentTeal, False, False);

  Inc(ACurY, 7);
  ACurY := DrawKeyValueRow(ABmp, X + 10, ACurY, W - 18, 'CREDITS YIELD',
    Format('+%.0f / T  (BASE %.0f)', [ASystem.EffectiveCredits, ASystem.BaseCredits]),
    Pal.AccentGold);
  ACurY := DrawKeyValueRow(ABmp, X + 10, ACurY, W - 18, 'ALLOY OUTPUT',
    Format('+%.0f / T  (BASE %.0f)', [ASystem.EffectiveAlloy, ASystem.BaseAlloy]),
    Pal.AccentCyan);
  ACurY := DrawKeyValueRow(ABmp, X + 10, ACurY, W - 18, 'RESEARCH OUTPUT',
    Format('+%.0f / T  (BASE %.0f)', [ASystem.EffectiveResearch, ASystem.BaseResearch]),
    Pal.AccentPurple);

  if ASystem.MaxOrbitalDefense > 0.0 then
    OrbRatio := ASystem.OrbitalDefense / ASystem.MaxOrbitalDefense
  else
    OrbRatio := 0.0;

  ApplyConsoleFont(ABmp, Typo.SizeMicro, False, False);
  DrawTextLeft(ABmp, X + 10, ACurY + 1, 'ORBITAL DEF', Pal.TextSecondary);
  BarRect := MakeRectI(X + 108, ACurY + 2, W - 116, 9);
  DrawProgressBar(ABmp, BarRect, OrbRatio, Pal.AccentTeal, Pal.BgInput, Pal.BorderSubtle, 8);

  ACurY := CardRect.Bottom + 10;

  { 3. Subspace Relay Node Section }
  Relay := FindRelayAtSystem(AGameState, ASystem.ID);
  if Relay <> nil then
    RelayNote := Relay.GetStatusLabel
  else
    RelayNote := 'NO UPLINK';

  ACurY := DrawSectionTitle(ABmp, X, ACurY, W, 'SUBSPACE RELAY NODE', RelayNote);

  if Relay <> nil then
  begin
    StatusCol := GameTheme.GetRelayStatusColor(Relay.Status);
    CardH := 82;
    CardRect := MakeRectI(X, ACurY, W, CardH);
    DrawTacticalCard(ABmp, CardRect, Pal.BgCard, Pal.BorderSubtle, StatusCol, False, False);

    ApplyConsoleFont(ABmp, Typo.SizeSmall, True, False);
    DrawTextTruncated(ABmp, X + 10, ACurY + 7, W - 95, UpperCase(Relay.Name), Pal.TextPrimary);
    DrawTextRight(ABmp, X + W - 8, ACurY + 7,
      Format('INT %.0f%%', [Relay.Integrity]), StatusCol);

    BarRect := MakeRectI(X + 10, ACurY + 26, W - 18, 9);
    DrawProgressBar(ABmp, BarRect, Relay.Integrity / 100.0, StatusCol,
      Pal.BgInput, Pal.BorderSubtle, 10);

    ApplyConsoleFont(ABmp, Typo.SizeMicro, False, False);
    DrawTextLeft(ABmp, X + 10, ACurY + 39,
      Format('RADIUS %.0f  //  LATENCY -%dT  //  UPKEEP %.0f CR',
        [Relay.SignalRadius, Relay.LatencyReduction, Relay.MaintenanceCredits]),
      Pal.TextMuted);

    BtnRect := MakeRectI(X + 10, ACurY + 54, W - 18, 22);
    if Relay.IsOwnedBy(AGameState.PlayerFactionID) then
    begin
      IsBtnDisabled := (Relay.Integrity >= 100.0) or
        (Player = nil) or (not Player.CanAfford(0.0, RELAY_REPAIR_COST_ALLOY));
      DrawTacticalButton(
        ABmp,
        BtnRect,
        Format('REPAIR RELAY (%.0f ALLOY)', [RELAY_REPAIR_COST_ALLOY]),
        Pal.AccentEmerald,
        IsBoxHovered(sihkRepairRelay, Relay.ID),
        False,
        IsBtnDisabled
      );
      RegisterHitBox(BtnRect, sihkRepairRelay, Relay.ID, ASystem.ID, 0, IsBtnDisabled);
    end
    else
    begin
      IsBtnDisabled := (Player = nil) or
        (not Player.CanAfford(0.0, 0.0, LEVERAGE_COST_SIGNAL_SPOOF));
      DrawTacticalButton(
        ABmp,
        BtnRect,
        Format('COVERT SIGNAL SPOOF (%d LEV)', [LEVERAGE_COST_SIGNAL_SPOOF]),
        Pal.AccentAmber,
        IsBoxHovered(sihkSpoofRelay, Relay.ID),
        False,
        IsBtnDisabled
      );
      RegisterHitBox(BtnRect, sihkSpoofRelay, Relay.ID, ASystem.ID, 0, IsBtnDisabled);
    end;

    ACurY := CardRect.Bottom + 10;
  end
  else if IsPlayerOwned then
  begin
    IsBtnDisabled := (Player = nil) or
      (not Player.CanAfford(RELAY_BUILD_COST_CREDITS, RELAY_BUILD_COST_ALLOY));
    BtnRect := MakeRectI(X, ACurY, W, 34);
    DrawTacticalButton(
      ABmp,
      BtnRect,
      'DEPLOY SUBSPACE RELAY NODE',
      Pal.AccentCyan,
      IsBoxHovered(sihkDeployRelay, ASystem.ID),
      False,
      IsBtnDisabled,
      Format('%.0f CR  //  %.0f ALLOY', [RELAY_BUILD_COST_CREDITS, RELAY_BUILD_COST_ALLOY])
    );
    RegisterHitBox(BtnRect, sihkDeployRelay, ASystem.ID, '', 0, IsBtnDisabled);
    Inc(ACurY, 44);
  end
  else
  begin
    ApplyConsoleFont(ABmp, Typo.SizeMicro, False, False);
    DrawTextLeft(ABmp, X + 4, ACurY, 'NO SUBSPACE RELAY INSTALLED IN THIS SECTOR.', Pal.TextMuted);
    Inc(ACurY, 20);
  end;

  { 4. Sector Governor Section }
  Gov := FindGovernorAtSystem(AGameState, ASystem.ID);
  if (Gov <> nil) or IsPlayerOwned then
  begin
    if Gov <> nil then
    begin
      if Gov.IsRebellious then
        GovStatus := 'REBELLIOUS'
      else if Gov.Loyalty < GOV_LOYALTY_UNREST_MAX then
        GovStatus := 'UNREST'
      else if Gov.Loyalty < GOV_LOYALTY_STABLE_MIN then
        GovStatus := 'WAVERING'
      else
        GovStatus := 'LOYAL';
    end
    else
      GovStatus := 'VACANT';

    ACurY := DrawSectionTitle(ABmp, X, ACurY, W, 'SECTOR GOVERNOR', GovStatus);

    if Gov <> nil then
    begin
      if Gov.IsRebellious or (Gov.Loyalty < GOV_LOYALTY_UNREST_MAX) then
        LoyColor := Pal.AccentCrimson
      else if Gov.Loyalty < GOV_LOYALTY_STABLE_MIN then
        LoyColor := Pal.AccentAmber
      else
        LoyColor := Pal.AccentEmerald;

      if Gov.Corruption >= 50.0 then
        CorColor := Pal.AccentCrimson
      else if Gov.Corruption >= 25.0 then
        CorColor := Pal.AccentAmber
      else
        CorColor := Pal.AccentCyan;

      CardH := 112;
      CardRect := MakeRectI(X, ACurY, W, CardH);
      DrawTacticalCard(ABmp, CardRect, Pal.BgCard, Pal.BorderSubtle, LoyColor, False, False);

      ApplyConsoleFont(ABmp, Typo.SizeSmall, True, False);
      DrawTextTruncated(ABmp, X + 10, ACurY + 7, W - 110,
        'GOV. ' + UpperCase(Gov.Name), Pal.TextPrimary);

      ApplyConsoleFont(ABmp, Typo.SizeMicro, True, False);
      DrawTextRight(ABmp, X + W - 8, ACurY + 8, UpperCase(Gov.Ideology), Pal.AccentCyan);

      { Competence Segmented Meter }
      ApplyConsoleFont(ABmp, Typo.SizeMicro, False, False);
      DrawTextLeft(ABmp, X + 10, ACurY + 26,
        Format('COMPETENCE [%d/5]', [Gov.Competence]), Pal.TextSecondary);
      DrawSegmentedMeter(
        ABmp,
        MakeRectI(X + 124, ACurY + 27, W - 132, 8),
        Gov.Competence,
        GOV_COMPETENCE_MAX,
        Pal.AccentCyan,
        Pal.BgInput
      );

      { Loyalty Progress Bar }
      DrawTextLeft(ABmp, X + 10, ACurY + 42,
        Format('LOYALTY %.0f%%', [Gov.Loyalty]), Pal.TextSecondary);
      DrawProgressBar(
        ABmp,
        MakeRectI(X + 124, ACurY + 43, W - 132, 8),
        Gov.Loyalty / 100.0,
        LoyColor,
        Pal.BgInput,
        Pal.BorderSubtle,
        10
      );

      { Corruption Progress Bar }
      DrawTextLeft(ABmp, X + 10, ACurY + 58,
        Format('CORRUPTION %.0f%%', [Gov.Corruption]), Pal.TextSecondary);
      DrawProgressBar(
        ABmp,
        MakeRectI(X + 124, ACurY + 59, W - 132, 8),
        Gov.Corruption / 100.0,
        CorColor,
        Pal.BgInput,
        Pal.BorderSubtle,
        10
      );

      { Action Buttons }
      if IsPlayerOwned then
      begin
        HalfW := (W - 26) div 3;
        BtnRect := MakeRectI(X + 10, ACurY + 78, HalfW, 24);
        IsBtnDisabled := (Player = nil) or (not Player.CanAfford(80.0, 0.0, 10));
        DrawTacticalButton(ABmp, BtnRect, 'AUDIT', Pal.AccentCyan,
          IsBoxHovered(sihkAuditGovernor, Gov.ID), False, IsBtnDisabled);
        RegisterHitBox(BtnRect, sihkAuditGovernor, Gov.ID, ASystem.ID, 0, IsBtnDisabled);

        BtnRect := MakeRectI(X + 10 + HalfW + 4, ACurY + 78, HalfW, 24);
        IsBtnDisabled := (Player = nil) or (not Player.CanAfford(100.0, 0.0, 10));
        DrawTacticalButton(ABmp, BtnRect, 'COMMEND', Pal.AccentEmerald,
          IsBoxHovered(sihkCommendGovernor, Gov.ID), False, IsBtnDisabled);
        RegisterHitBox(BtnRect, sihkCommendGovernor, Gov.ID, ASystem.ID, 0, IsBtnDisabled);

        BtnRect := MakeRectI(X + 10 + (HalfW + 4) * 2, ACurY + 78,
          W - 18 - ((HalfW + 4) * 2), 24);
        IsBtnDisabled := (Player = nil) or (not Player.CanAfford(120.0, 0.0, 25));
        DrawTacticalButton(ABmp, BtnRect, 'PURGE', Pal.AccentCrimson,
          IsBoxHovered(sihkPurgeGovernor, Gov.ID), False, IsBtnDisabled);
        RegisterHitBox(BtnRect, sihkPurgeGovernor, Gov.ID, ASystem.ID, 0, IsBtnDisabled);
      end
      else if IsHostile then
      begin
        BtnRect := MakeRectI(X + 10, ACurY + 78, W - 18, 24);
        IsBtnDisabled := (Player = nil) or
          (not Player.CanAfford(0.0, 0.0, LEVERAGE_COST_PROXY_FUNDING));
        DrawTacticalButton(
          ABmp,
          BtnRect,
          Format('FUND PROXY DISSIDENTS (%d LEV)', [LEVERAGE_COST_PROXY_FUNDING]),
          Pal.AccentCrimson,
          IsBoxHovered(sihkProxyFunding, ASystem.ID),
          False,
          IsBtnDisabled
        );
        RegisterHitBox(BtnRect, sihkProxyFunding, ASystem.ID, Gov.ID, 0, IsBtnDisabled);
      end;

      ACurY := CardRect.Bottom + 10;
    end
    else if IsPlayerOwned then
    begin
      IsBtnDisabled := (Player = nil) or (not Player.CanAfford(150.0, 0.0, 0));
      BtnRect := MakeRectI(X, ACurY, W, 32);
      DrawTacticalButton(
        ABmp,
        BtnRect,
        'RECRUIT & APPOINT GOVERNOR',
        Pal.AccentEmerald,
        IsBoxHovered(sihkRecruitGovernor, ASystem.ID),
        False,
        IsBtnDisabled,
        '150 CREDITS'
      );
      RegisterHitBox(BtnRect, sihkRecruitGovernor, ASystem.ID, '', 0, IsBtnDisabled);
      Inc(ACurY, 42);
    end;
  end;

  { 5. Executive Directives Section (Player Owned Only) }
  if IsPlayerOwned then
  begin
    if ASystem.HasPendingDirective then
    begin
      PendingDir := FindDirectiveByID(AGameState, ASystem.PendingDirectiveID);
      if PendingDir <> nil then
        DirSub := Format('IN TRANSIT: %s (T-%d)',
          [PendingDir.Code, ASystem.DirectiveLatencyRemaining])
      else
        DirSub := Format('IN TRANSIT (T-%d)', [ASystem.DirectiveLatencyRemaining]);
    end
    else
      DirSub := 'EXECUTIVE MANDATES';

    ACurY := DrawSectionTitle(ABmp, X, ACurY, W, 'DIRECTIVE GOVERNANCE', DirSub);

    if ASystem.HasPendingDirective then
    begin
      BtnRect := MakeRectI(X, ACurY, W, 24);
      DrawTacticalButton(
        ABmp,
        BtnRect,
        Format('ABORT PENDING TRANSMISSION (T-%d)', [ASystem.DirectiveLatencyRemaining]),
        Pal.AccentAmber,
        IsBoxHovered(sihkCancelDirective, ASystem.ID),
        False,
        False
      );
      RegisterHitBox(BtnRect, sihkCancelDirective, ASystem.ID);
      Inc(ACurY, 30);
    end;

    for I := 0 to AGameState.Directives.Count - 1 do
    begin
      DirDef := AGameState.Directives[I];
      BtnRect := MakeRectI(X, ACurY, W, 36);

      if ASystem.ActiveDirectiveID = DirDef.ID then
      begin
        DirCaption := '[ACTIVE] ' + DirDef.Name;
        StatusCol := Pal.AccentEmerald;
      end
      else if ASystem.PendingDirectiveID = DirDef.ID then
      begin
        DirCaption := Format('[T-%d] %s', [ASystem.DirectiveLatencyRemaining, DirDef.Name]);
        StatusCol := Pal.AccentAmber;
      end
      else
      begin
        DirCaption := DirDef.Name;
        StatusCol := Pal.AccentCyan;
      end;

      IsBtnDisabled := (ASystem.ComputedLatency >= LATENCY_UNREACHABLE) or
        ((ASystem.ActiveDirectiveID = DirDef.ID) and (not ASystem.HasPendingDirective));

      DrawTacticalButton(
        ABmp,
        BtnRect,
        DirCaption,
        StatusCol,
        IsBoxHovered(sihkDirective, DirDef.ID),
        ASystem.ActiveDirectiveID = DirDef.ID,
        IsBtnDisabled,
        Format('%s  //  CMD %d', [DirDef.ShortSummary, DirDef.CommandCost])
      );
      RegisterHitBox(BtnRect, sihkDirective, DirDef.ID, ASystem.ID, 0, IsBtnDisabled);
      Inc(ACurY, 42);
    end;

    Inc(ACurY, 4);
  end;

  { 6. Stationed Fleets Section }
  StationedCount := 0;
  for I := 0 to AGameState.Fleets.Count - 1 do
  begin
    Fleet := AGameState.Fleets[I];
    if (not Fleet.IsDestroyed) and (not Fleet.IsMoving) and
       (Fleet.CurrentSystemID = ASystem.ID) then
      Inc(StationedCount);
  end;

  ACurY := DrawSectionTitle(ABmp, X, ACurY, W, 'ORBITING FLEETS',
    Format('%d PRESENT', [StationedCount]));

  if StationedCount = 0 then
  begin
    ApplyConsoleFont(ABmp, Typo.SizeMicro, False, False);
    DrawTextLeft(ABmp, X + 4, ACurY, 'NO FLEETS CURRENTLY IN ORBIT.', Pal.TextMuted);
    Inc(ACurY, 18);
  end
  else
  begin
    for I := 0 to AGameState.Fleets.Count - 1 do
    begin
      Fleet := AGameState.Fleets[I];
      if Fleet.IsDestroyed or Fleet.IsMoving or (Fleet.CurrentSystemID <> ASystem.ID) then
        Continue;

      if Fleet.IsOwnedBy(AGameState.PlayerFactionID) then
        StatusCol := Pal.AccentCyan
      else
        StatusCol := Pal.AccentCrimson;

      CardRect := MakeRectI(X, ACurY, W, 40);
      DrawTacticalCard(
        ABmp,
        CardRect,
        Pal.BgCard,
        Pal.BorderSubtle,
        StatusCol,
        False,
        IsBoxHovered(sihkSelectFleet, Fleet.ID)
      );

      ApplyConsoleFont(ABmp, Typo.SizeSmall, True, False);
      DrawTextTruncated(ABmp, X + 10, ACurY + 5, W - 90, UpperCase(Fleet.Name), Pal.TextPrimary);
      DrawTextRight(ABmp, X + W - 8, ACurY + 5,
        Format('PWR %.0f', [Fleet.GetTotalCombatPower(AGameState.Blueprints)]), StatusCol);

      ApplyConsoleFont(ABmp, Typo.SizeMicro, False, False);
      DrawTextLeft(ABmp, X + 10, ACurY + 23,
        Format('%d SHIPS  //  %s  //  %s',
          [Fleet.GetTotalShipCount, UpperCase(Fleet.Doctrine), Fleet.GetStatusLabel]),
        Pal.TextSecondary);

      RegisterHitBox(CardRect, sihkSelectFleet, Fleet.ID, ASystem.ID);
      Inc(ACurY, 46);
    end;
  end;

  { 7. Orbital Shipyard Section (Player Owned Only) }
  if IsPlayerOwned then
  begin
    Inc(ACurY, 4);
    QueueCount := 0;
    for I := 0 to AGameState.ShipyardQueue.Count - 1 do
      if (AGameState.ShipyardQueue[I].FactionID = AGameState.PlayerFactionID) and
         (AGameState.ShipyardQueue[I].SystemID = ASystem.ID) then
        Inc(QueueCount);

    ACurY := DrawSectionTitle(ABmp, X, ACurY, W, 'ORBITAL SHIPYARD',
      Format('%d IN QUEUE', [QueueCount]));

    for I := 0 to AGameState.ShipyardQueue.Count - 1 do
    begin
      Order := AGameState.ShipyardQueue[I];
      if (Order.FactionID <> AGameState.PlayerFactionID) or
         (Order.SystemID <> ASystem.ID) then
        Continue;

      BP := FindBlueprintByID(AGameState.Blueprints, Order.BlueprintID);
      CardRect := MakeRectI(X, ACurY, W, 28);
      DrawTacticalCard(ABmp, CardRect, Pal.BgInput, Pal.BorderSubtle, Pal.AccentGold, False, False);

      ApplyConsoleFont(ABmp, Typo.SizeMicro, True, False);
      if BP <> nil then
        DrawTextTruncated(ABmp, X + 10, ACurY + 7, W - 98, UpperCase(BP.Name), Pal.TextPrimary)
      else
        DrawTextTruncated(ABmp, X + 10, ACurY + 7, W - 98, Order.BlueprintID, Pal.TextPrimary);

      DrawTextRight(ABmp, X + W - 30, ACurY + 7,
        Format('%dT', [Order.TurnsRemaining]), Pal.AccentGold);

      BtnRect2 := MakeRectI(X + W - 22, ACurY + 5, 18, 18);
      DrawTacticalButton(ABmp, BtnRect2, 'X', Pal.AccentCrimson,
        IsBoxHovered(sihkCancelShipOrder, '', Order.ID), False, False);
      RegisterHitBox(BtnRect2, sihkCancelShipOrder, '', ASystem.ID, Order.ID);

      Inc(ACurY, 34);
    end;

    BP := FindDefaultPlayerBlueprint(AGameState, AGameState.PlayerFactionID);
    if BP <> nil then
    begin
      IsBtnDisabled := (Player = nil) or
        (not Player.CanAfford(BP.CostCredits, BP.CostAlloy));
      BtnRect := MakeRectI(X, ACurY, W, 36);
      DrawTacticalButton(
        ABmp,
        BtnRect,
        'COMMISSION ' + UpperCase(BP.Name),
        Pal.AccentCyan,
        IsBoxHovered(sihkQueueShip, BP.ID),
        False,
        IsBtnDisabled,
        Format('%.0f CR  //  %.0f ALLOY  //  %d TURNS',
          [BP.CostCredits, BP.CostAlloy, BP.BuildTurns])
      );
      RegisterHitBox(BtnRect, sihkQueueShip, BP.ID, ASystem.ID, 0, IsBtnDisabled);
      Inc(ACurY, 42);
    end;

    BtnRect := MakeRectI(X, ACurY, W, 28);
    DrawTacticalButton(
      ABmp,
      BtnRect,
      'OPEN SHIP BLUEPRINT DESIGNER',
      Pal.AccentTeal,
      IsBoxHovered(sihkOpenBlueprintDesigner),
      False,
      False
    );
    RegisterHitBox(BtnRect, sihkOpenBlueprintDesigner);
    Inc(ACurY, 36);
  end;
end;

procedure TSectorInspectorRenderer.RenderFleetContent(ABmp: TBGRABitmap;
  AGameState: TGameState; AFleet: TFleet; const AArea: TRect;
  var ACurY: Integer);
var
  Pal: TThemePalette;
  Typo: TThemeTypography;
  OwnerFac: TFaction;
  CurSys, DestSys: TStarSystem;
  Grp: TFleetShipGroup;
  BP: TShipBlueprint;
  IsPlayerOwned, IsBtnDisabled: Boolean;
  OwnerColor, BarCol: TBGRAPixel;
  OwnerTag, LocText, TargetText, MoveCaption: string;
  X, W, I: Integer;
  CardRect, BtnRect, BarRect: TRect;
  MaxHP, MaxShield, HPRatio, ShdRatio: Double;
begin
  Pal := GameTheme.Palette;
  Typo := GameTheme.Typography;
  X := AArea.Left;
  W := RectWidthI(AArea);

  OwnerFac := FindFactionByID(AGameState.Factions, AFleet.OwnerFactionID);
  IsPlayerOwned := AFleet.IsOwnedBy(AGameState.PlayerFactionID);

  if OwnerFac <> nil then
  begin
    OwnerColor := HexToBGRA(OwnerFac.ColorPrimary, Pal.AccentCyan);
    OwnerTag := UpperCase(OwnerFac.Code);
  end
  else
  begin
    OwnerColor := Pal.AccentCrimson;
    OwnerTag := 'HOSTILE';
  end;

  CurSys := FindSystemByID(AGameState, AFleet.CurrentSystemID);
  if CurSys <> nil then
    LocText := UpperCase(CurSys.Name)
  else
    LocText := UpperCase(AFleet.CurrentSystemID);

  { 1. Fleet Header Card }
  CardRect := MakeRectI(X, ACurY, W, 76);
  DrawTacticalCard(ABmp, CardRect, Pal.BgCard, Pal.BorderDefault, OwnerColor, True, False);

  ApplyConsoleFont(ABmp, Typo.SizeSection, True, False);
  DrawTextTruncated(ABmp, X + 10, ACurY + 7, W - 92, UpperCase(AFleet.Name), Pal.TextPrimary);

  DrawStatusBadge(
    ABmp,
    X + W - 76,
    ACurY + 7,
    OwnerTag,
    DarkenColor(OwnerColor, 0.72),
    OwnerColor,
    LightenColor(OwnerColor, 0.25),
    18
  );

  ApplyConsoleFont(ABmp, Typo.SizeMicro, False, False);
  DrawTextLeft(ABmp, X + 10, ACurY + 29, 'LOCATION: ' + LocText, Pal.TextSecondary);

  if AFleet.IsMoving then
  begin
    DestSys := FindSystemByID(AGameState, AFleet.TargetSystemID);
    if DestSys <> nil then
      TargetText := UpperCase(DestSys.Name)
    else
      TargetText := UpperCase(AFleet.TargetSystemID);
    DrawTextLeft(ABmp, X + 10, ACurY + 46,
      Format('VECTOR -> %s (ETA %dT)', [TargetText, AFleet.ETATurns]), Pal.AccentCyan);
  end
  else if AFleet.HasPendingOrder then
  begin
    DestSys := FindSystemByID(AGameState, AFleet.PendingTargetSystemID);
    if DestSys <> nil then
      TargetText := UpperCase(DestSys.Name)
    else
      TargetText := UpperCase(AFleet.PendingTargetSystemID);
    DrawTextLeft(ABmp, X + 10, ACurY + 46,
      Format('QUEUED -> %s (SIGNAL T-%d)', [TargetText, AFleet.OrderLatencyRemaining]),
      Pal.AccentAmber);
  end
  else
    DrawTextLeft(ABmp, X + 10, ACurY + 46, 'STATUS: STATIONARY ORBIT', Pal.AccentEmerald);

  ACurY := CardRect.Bottom + 10;

  { 2. Fleet Telemetry Metrics }
  ACurY := DrawSectionTitle(ABmp, X, ACurY, W, 'TASK FORCE TELEMETRY',
    Format('%d SHIPS', [AFleet.GetTotalShipCount]));

  CardRect := MakeRectI(X, ACurY, W, 94);
  DrawTacticalCard(ABmp, CardRect, Pal.BgCard, Pal.BorderSubtle, Pal.AccentCyan, False, False);
  Inc(ACurY, 7);
  ACurY := DrawKeyValueRow(ABmp, X + 10, ACurY, W - 18, 'COMBAT RATING',
    Format('%.0f', [AFleet.GetTotalCombatPower(AGameState.Blueprints)]), Pal.AccentCyan);
  ACurY := DrawKeyValueRow(ABmp, X + 10, ACurY, W - 18, 'TRANSIT SPEED',
    Format('%.2fx', [AFleet.GetSlowestSpeedRating(AGameState.Blueprints)]), Pal.TextPrimary);
  ACurY := DrawKeyValueRow(ABmp, X + 10, ACurY, W - 18, 'UPLINK REDUCTION',
    Format('-%d TURNS', [AFleet.GetMaxLatencyReduction(AGameState.Blueprints)]), Pal.AccentTeal);
  ACurY := DrawKeyValueRow(ABmp, X + 10, ACurY, W - 18, 'COMMAND / UPKEEP',
    Format('%d CMD  //  %.0f CR',
      [AFleet.GetTotalCommandCost(AGameState.Blueprints),
       AFleet.GetTotalMaintenance(AGameState.Blueprints)]),
    Pal.AccentAmber);
  ACurY := DrawKeyValueRow(ABmp, X + 10, ACurY, W - 18, 'COMBAT DOCTRINE',
    UpperCase(AFleet.Doctrine), Pal.TextPrimary);

  ACurY := CardRect.Bottom + 10;

  { 3. Fleet Command Actions }
  if IsPlayerOwned then
  begin
    ACurY := DrawSectionTitle(ABmp, X, ACurY, W, 'COMMAND ORDERS');

    IsBtnDisabled := AFleet.IsMoving;
    if FIsPlottingMove then
      MoveCaption := 'SELECT TARGET SYSTEM ON RADAR...'
    else
      MoveCaption := 'PLOT SUBSPACE MOVE VECTOR';

    BtnRect := MakeRectI(X, ACurY, W, 34);
    DrawTacticalButton(
      ABmp,
      BtnRect,
      MoveCaption,
      Pal.AccentCyan,
      IsBoxHovered(sihkPlotFleetMove, AFleet.ID),
      FIsPlottingMove,
      IsBtnDisabled
    );
    RegisterHitBox(BtnRect, sihkPlotFleetMove, AFleet.ID, '', 0, IsBtnDisabled);
    Inc(ACurY, 40);

    if AFleet.HasPendingOrder or AFleet.IsMoving then
    begin
      BtnRect := MakeRectI(X, ACurY, W, 28);
      DrawTacticalButton(
        ABmp,
        BtnRect,
        'ABORT / CLEAR ORDERS',
        Pal.AccentAmber,
        IsBoxHovered(sihkCancelFleetOrder, AFleet.ID),
        False,
        False
      );
      RegisterHitBox(BtnRect, sihkCancelFleetOrder, AFleet.ID);
      Inc(ACurY, 34);
    end;

    BtnRect := MakeRectI(X, ACurY, W, 28);
    DrawTacticalButton(
      ABmp,
      BtnRect,
      'CYCLE DOCTRINE: ' + UpperCase(AFleet.Doctrine),
      Pal.AccentTeal,
      IsBoxHovered(sihkCycleFleetDoctrine, AFleet.ID),
      False,
      False
    );
    RegisterHitBox(BtnRect, sihkCycleFleetDoctrine, AFleet.ID);
    Inc(ACurY, 38);
  end;

  { 4. Ship Class Roster }
  ACurY := DrawSectionTitle(ABmp, X, ACurY, W, 'SQUADRON COMPOSITION',
    Format('%d CLASSES', [AFleet.Ships.Count]));

  for I := 0 to AFleet.Ships.Count - 1 do
  begin
    Grp := AFleet.Ships[I];
    if Grp.IsDestroyed then
      Continue;

    BP := FindBlueprintByID(AGameState.Blueprints, Grp.BlueprintID);
    CardRect := MakeRectI(X, ACurY, W, 56);
    DrawTacticalCard(ABmp, CardRect, Pal.BgCard, Pal.BorderSubtle, OwnerColor, False, False);

    ApplyConsoleFont(ABmp, Typo.SizeSmall, True, False);
    if BP <> nil then
      DrawTextTruncated(ABmp, X + 10, ACurY + 6, W - 74, UpperCase(BP.Name), Pal.TextPrimary)
    else
      DrawTextTruncated(ABmp, X + 10, ACurY + 6, W - 74, UpperCase(Grp.BlueprintID), Pal.TextPrimary);

    DrawTextRight(ABmp, X + W - 8, ACurY + 6, Format('x%d', [Grp.ShipCount]), Pal.AccentCyan);

    MaxHP := 100.0 * Grp.ShipCount;
    MaxShield := 0.0;
    if BP <> nil then
    begin
      MaxHP := Max(1.0, Grp.GetMaxTotalHP(BP));
      MaxShield := Grp.GetMaxTotalShield(BP);
    end;
    HPRatio := EnsureRange(Grp.CurrentHP / MaxHP, 0.0, 1.0);

    if HPRatio >= 0.65 then
      BarCol := Pal.AccentEmerald
    else if HPRatio >= 0.35 then
      BarCol := Pal.AccentAmber
    else
      BarCol := Pal.AccentCrimson;

    ApplyConsoleFont(ABmp, Typo.SizeMicro, False, False);
    DrawTextLeft(ABmp, X + 10, ACurY + 24, 'HULL', Pal.TextMuted);
    BarRect := MakeRectI(X + 54, ACurY + 25, W - 62, 7);
    DrawProgressBar(ABmp, BarRect, HPRatio, BarCol, Pal.BgInput, Pal.BorderSubtle, 8);

    if MaxShield > 0.0 then
      ShdRatio := EnsureRange(Grp.CurrentShield / MaxShield, 0.0, 1.0)
    else
      ShdRatio := 0.0;

    DrawTextLeft(ABmp, X + 10, ACurY + 38, 'SHLD', Pal.TextMuted);
    BarRect := MakeRectI(X + 54, ACurY + 39, W - 62, 7);
    DrawProgressBar(ABmp, BarRect, ShdRatio, Pal.AccentCyan, Pal.BgInput, Pal.BorderSubtle, 8);

    Inc(ACurY, 62);
  end;

  { Return to System button }
  if CurSys <> nil then
  begin
    Inc(ACurY, 4);
    BtnRect := MakeRectI(X, ACurY, W, 28);
    DrawTacticalButton(
      ABmp,
      BtnRect,
      'INSPECT SYSTEM: ' + UpperCase(CurSys.Name),
      Pal.TextSecondary,
      IsBoxHovered(sihkSelectParentSystem, CurSys.ID),
      False,
      False
    );
    RegisterHitBox(BtnRect, sihkSelectParentSystem, CurSys.ID);
    Inc(ACurY, 34);
  end;
end;

procedure TSectorInspectorRenderer.RenderScrollbar(ABmp: TBGRABitmap;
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

  ThumbH := Max(24, Round(TrackH * (RectHeightI(FContentViewport) / FContentHeight)));
  ThumbH := Min(TrackH, ThumbH);

  Ratio := FScrollOffset / FMaxScroll;
  ThumbY := ATrackRect.Top + Round((TrackH - ThumbH) * Ratio);
  ThumbRect := MakeRectI(ATrackRect.Left + 1, ThumbY,
    Max(2, RectWidthI(ATrackRect) - 2), ThumbH);

  ABmp.FillRect(ThumbRect, WithAlpha(Pal.AccentCyan, 175), dmDrawWithTransparency);
end;

procedure TSectorInspectorRenderer.Render(ABmp: TBGRABitmap;
  AGameState: TGameState; const ABounds: TRect);
var
  Lay: TThemeLayout;
  Pad, CurY, ContentW: Integer;
  Mode: TSectorInspectorMode;
  HeaderTitle, HeaderRight: string;
  SelSys: TStarSystem;
  SelFleet: TFleet;
  ContentArea, TrackRect, PrevClip: TRect;
begin
  FBounds := ABounds;
  ClearHitBoxes;

  if ABmp = nil then
    Exit;

  Lay := GameTheme.Layout;
  Pad := Max(8, Lay.PanelPadding - 2);
  Mode := GetActiveMode(AGameState);

  case Mode of
    simSystem:
      begin
        HeaderTitle := 'SECTOR INSPECTOR';
        HeaderRight := 'SYSTEM LOCK';
      end;
    simFleet:
      begin
        HeaderTitle := 'FLEET INSPECTOR';
        HeaderRight := 'TASK FORCE';
      end;
  else
    begin
      HeaderTitle := 'SECTOR INSPECTOR';
      HeaderRight := 'OVERVIEW';
    end;
  end;

  DrawTacticalPanel(
    ABmp,
    ABounds,
    HeaderTitle,
    Mode <> simOverview,
    HeaderRight,
    PANEL_HEADER_HEIGHT
  );

  FContentViewport := MakeRectI(
    ABounds.Left + Pad,
    ABounds.Top + PANEL_HEADER_HEIGHT + 8,
    Max(0, RectWidthI(ABounds) - (Pad * 2)),
    Max(0, RectHeightI(ABounds) - PANEL_HEADER_HEIGHT - Pad - 8)
  );

  if FMaxScroll > 0 then
    ContentW := Max(60, RectWidthI(FContentViewport) - SCROLLBAR_WIDTH - 4)
  else
    ContentW := RectWidthI(FContentViewport);

  ContentArea := MakeRectI(
    FContentViewport.Left,
    FContentViewport.Top,
    ContentW,
    RectHeightI(FContentViewport)
  );

  CurY := FContentViewport.Top - FScrollOffset;

  PrevClip := ABmp.ClipRect;
  ABmp.ClipRect := FContentViewport;
  try
    case Mode of
      simSystem:
        begin
          SelSys := FindSystemByID(AGameState, FSelectedSystemID);
          if SelSys <> nil then
            RenderSystemContent(ABmp, AGameState, SelSys, ContentArea, CurY)
          else
            RenderOverviewContent(ABmp, AGameState, ContentArea, CurY);
        end;
      simFleet:
        begin
          SelFleet := FindFleetByID(AGameState.Fleets, FSelectedFleetID);
          if SelFleet <> nil then
            RenderFleetContent(ABmp, AGameState, SelFleet, ContentArea, CurY)
          else
            RenderOverviewContent(ABmp, AGameState, ContentArea, CurY);
        end;
    else
      RenderOverviewContent(ABmp, AGameState, ContentArea, CurY);
    end;
  finally
    ABmp.ClipRect := PrevClip;
  end;

  FContentHeight := Max(0, (CurY + FScrollOffset) - FContentViewport.Top + 6);
  FMaxScroll := Max(0, FContentHeight - RectHeightI(FContentViewport));
  ClampScroll;

  if FMaxScroll > 0 then
  begin
    TrackRect := MakeRectI(
      FContentViewport.Right - SCROLLBAR_WIDTH,
      FContentViewport.Top,
      SCROLLBAR_WIDTH,
      RectHeightI(FContentViewport)
    );
    RenderScrollbar(ABmp, TrackRect);
  end;

  DrawScanlines(ABmp, ABounds, Lay.ScanlineAlpha, 4);
end;

function TSectorInspectorRenderer.HitTest(AX, AY: Integer): TSectorInspectorHitResult;
var
  I: Integer;
begin
  Result.Kind := sihkNone;
  Result.TargetID := '';
  Result.SecondaryID := '';
  Result.OrderID := 0;

  if not PtInRectI(FContentViewport, AX, AY) then
    Exit;

  for I := High(FHitBoxes) downto 0 do
  begin
    if PtInRectI(FHitBoxes[I].Rect, AX, AY) then
    begin
      if FHitBoxes[I].Disabled then
        Exit;

      Result.Kind := FHitBoxes[I].Kind;
      Result.TargetID := FHitBoxes[I].TargetID;
      Result.SecondaryID := FHitBoxes[I].SecondaryID;
      Result.OrderID := FHitBoxes[I].OrderID;
      Exit;
    end;
  end;
end;

function TSectorInspectorRenderer.UpdateHover(AX, AY: Integer): Boolean;
var
  I, NewIdx: Integer;
begin
  NewIdx := -1;
  if PtInRectI(FContentViewport, AX, AY) then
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

procedure TSectorInspectorRenderer.ClearHover;
begin
  FHoveredHitIndex := -1;
end;

procedure TSectorInspectorRenderer.ScrollBy(ADeltaPixels: Integer);
begin
  FScrollOffset := FScrollOffset + ADeltaPixels;
  ClampScroll;
end;

procedure TSectorInspectorRenderer.ScrollToTop;
begin
  FScrollOffset := 0;
end;

end.
