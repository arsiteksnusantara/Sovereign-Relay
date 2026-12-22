unit uBlueprintRenderer;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, Math,
  BGRABitmap, BGRABitmapTypes,
  uConstants, uTheme, uGameState, uFaction,
  uShipBlueprint, uBlueprintValidator, uRenderHelpers;

type
  TBlueprintCategoryFilter = (
    bcfAll,
    bcfWeapon,
    bcfDefense,
    bcfUtility
  );

  TBlueprintHitKind = (
    bhkNone,
    bhkBlueprintTab,
    bhkHullOption,
    bhkCategoryTab,
    bhkComponentItem,
    bhkGridCell,
    bhkBtnNewBlueprint,
    bhkBtnRotate,
    bhkBtnClearGrid,
    bhkBtnSaveBlueprint,
    bhkBtnClose
  );

  TBlueprintHitResult = record
    Kind: TBlueprintHitKind;
    TargetID: string;
    CategoryFilter: TBlueprintCategoryFilter;
    GridCol: Integer;
    GridRow: Integer;
    ModuleIndex: Integer;
  end;

  TBlueprintHitBox = record
    Rect: TRect;
    Kind: TBlueprintHitKind;
    TargetID: string;
    CategoryFilter: TBlueprintCategoryFilter;
    Disabled: Boolean;
  end;

  TComponentDefArray = array of TComponentDef;

  { TBlueprintRenderer }

  TBlueprintRenderer = class
  private
    FBounds: TRect;
    FTopBarRect: TRect;
    FPalettePanelRect: TRect;
    FPaletteViewport: TRect;
    FGridPanelRect: TRect;
    FGridCanvasRect: TRect;
    FTelemetryPanelRect: TRect;

    FGridOriginX: Integer;
    FGridOriginY: Integer;
    FCellSize: Integer;
    FGridCols: Integer;
    FGridRows: Integer;

    FCategoryFilter: TBlueprintCategoryFilter;
    FSelectedComponentID: string;
    FPlacementRotated: Boolean;

    FPaletteScrollOffset: Integer;
    FPaletteContentHeight: Integer;
    FPaletteMaxScroll: Integer;
    FAnimationTime: Single;

    FHoveredHitIndex: Integer;
    FHoveredCol: Integer;
    FHoveredRow: Integer;
    FHoveredModuleIndex: Integer;
    FHitBoxes: array of TBlueprintHitBox;

    procedure ClearHitBoxes;
    procedure RegisterHitBox(const ARect: TRect; AKind: TBlueprintHitKind;
      const ATargetID: string = '';
      ACatFilter: TBlueprintCategoryFilter = bcfAll;
      ADisabled: Boolean = False; AClipToPalette: Boolean = False);
    function IsBoxHovered(AKind: TBlueprintHitKind;
      const ATargetID: string = '';
      ACatFilter: TBlueprintCategoryFilter = bcfAll): Boolean;
    procedure ClampPaletteScroll;

    function GetCategoryCaption(AFilter: TBlueprintCategoryFilter): string;
    function MatchesCategory(AComp: TComponentDef): Boolean;
    function CollectFilteredComponents(AGameState: TGameState): TComponentDefArray;
    function IsTechUnlocked(AFaction: TFaction; const ATechID: string): Boolean;

    procedure ComputeGridMetrics(AHull: THullDef);
    procedure RenderTopBar(ABmp: TBGRABitmap; AGameState: TGameState;
      ABlueprint: TShipBlueprint; AFaction: TFaction;
      const AValidation: TBlueprintValidationResult);
    procedure RenderComponentPalette(ABmp: TBGRABitmap; AGameState: TGameState;
      AFaction: TFaction);
    procedure RenderComponentCard(ABmp: TBGRABitmap; AComp: TComponentDef;
      const ACardRect: TRect; ASelected, AHovered, ALocked: Boolean);
    procedure RenderPaletteScrollbar(ABmp: TBGRABitmap; const ATrackRect: TRect);

    procedure RenderSchematicCanvas(ABmp: TBGRABitmap; AGameState: TGameState;
      ABlueprint: TShipBlueprint; AHull: THullDef; AFaction: TFaction;
      const AValidation: TBlueprintValidationResult);
    procedure DrawHullSilhouetteEdges(ABmp: TBGRABitmap; AHull: THullDef);
    procedure DrawInstalledModules(ABmp: TBGRABitmap; AGameState: TGameState;
      ABlueprint: TShipBlueprint);
    procedure DrawGhostPreview(ABmp: TBGRABitmap; AGameState: TGameState;
      ABlueprint: TShipBlueprint; AHull: THullDef; AFaction: TFaction);

    procedure RenderTelemetryPanel(ABmp: TBGRABitmap; AGameState: TGameState;
      ABlueprint: TShipBlueprint; AHull: THullDef;
      const AValidation: TBlueprintValidationResult);
    function DrawSectionHeader(ABmp: TBGRABitmap; AX, AY, AWidth: Integer;
      const ATitle: string; const ARightNote: string = ''): Integer;
    function DrawMetricRow(ABmp: TBGRABitmap; AX, AY, AWidth: Integer;
      const ALabel, AValue: string; const AValueColor: TBGRAPixel): Integer;
    procedure RenderModuleSpecBox(ABmp: TBGRABitmap; AComp: TComponentDef;
      const ABoxRect: TRect);
  public
    constructor Create;

    procedure Update(ADeltaSeconds: Single);
    procedure Render(ABmp: TBGRABitmap; AGameState: TGameState;
      ABlueprint: TShipBlueprint; const ABounds: TRect);

    function GetComponentColor(const ACategory, ASubType: string): TBGRAPixel;
    function ScreenToGrid(AX, AY: Integer; out ACol, ARow: Integer): Boolean;
    function HitTest(AX, AY: Integer; ABlueprint: TShipBlueprint = nil;
      AComponents: TComponentDefList = nil): TBlueprintHitResult;
    function UpdateHover(AX, AY: Integer; ABlueprint: TShipBlueprint = nil;
      AComponents: TComponentDefList = nil): Boolean;
    procedure ClearHover;

    procedure SetCategoryFilter(AFilter: TBlueprintCategoryFilter);
    procedure SelectComponent(const AComponentID: string);
    procedure ClearSelectedComponent;
    procedure ToggleRotation;
    procedure ScrollPaletteBy(ADeltaPixels: Integer);
    procedure ScrollPaletteToTop;

    property Bounds: TRect read FBounds;
    property CategoryFilter: TBlueprintCategoryFilter read FCategoryFilter write SetCategoryFilter;
    property SelectedComponentID: string read FSelectedComponentID write SelectComponent;
    property PlacementRotated: Boolean read FPlacementRotated write FPlacementRotated;
    property HoveredCol: Integer read FHoveredCol;
    property HoveredRow: Integer read FHoveredRow;
    property HoveredModuleIndex: Integer read FHoveredModuleIndex;
    property PaletteScrollOffset: Integer read FPaletteScrollOffset;
    property PaletteMaxScroll: Integer read FPaletteMaxScroll;
  end;

implementation

const
  TOP_BAR_HEIGHT        = 70;
  PANEL_HEADER_HEIGHT   = 28;
  FILTER_BAR_HEIGHT     = 24;
  COMPONENT_CARD_HEIGHT = 64;
  VALIDATION_BAR_HEIGHT = 36;
  SCROLLBAR_WIDTH       = 6;

function FormatSignedInt(AVal: Integer): string; inline;
begin
  if AVal >= 0 then
    Result := '+' + IntToStr(AVal)
  else
    Result := IntToStr(AVal);
end;

{ TBlueprintRenderer }

constructor TBlueprintRenderer.Create;
begin
  inherited Create;
  FBounds := MakeRectI(0, 0, 0, 0);
  FTopBarRect := MakeRectI(0, 0, 0, 0);
  FPalettePanelRect := MakeRectI(0, 0, 0, 0);
  FPaletteViewport := MakeRectI(0, 0, 0, 0);
  FGridPanelRect := MakeRectI(0, 0, 0, 0);
  FGridCanvasRect := MakeRectI(0, 0, 0, 0);
  FTelemetryPanelRect := MakeRectI(0, 0, 0, 0);

  FGridOriginX := 0;
  FGridOriginY := 0;
  FCellSize := 44;
  FGridCols := 0;
  FGridRows := 0;

  FCategoryFilter := bcfAll;
  FSelectedComponentID := '';
  FPlacementRotated := False;

  FPaletteScrollOffset := 0;
  FPaletteContentHeight := 0;
  FPaletteMaxScroll := 0;
  FAnimationTime := 0.0;

  FHoveredHitIndex := -1;
  FHoveredCol := -1;
  FHoveredRow := -1;
  FHoveredModuleIndex := -1;
  SetLength(FHitBoxes, 0);
end;

procedure TBlueprintRenderer.Update(ADeltaSeconds: Single);
begin
  if ADeltaSeconds > 0.0 then
  begin
    FAnimationTime := FAnimationTime + ADeltaSeconds;
    if FAnimationTime > 10000.0 then
      FAnimationTime := FAnimationTime - 10000.0;
  end;
end;

procedure TBlueprintRenderer.ClearHitBoxes;
begin
  SetLength(FHitBoxes, 0);
end;

procedure TBlueprintRenderer.RegisterHitBox(const ARect: TRect;
  AKind: TBlueprintHitKind; const ATargetID: string;
  ACatFilter: TBlueprintCategoryFilter; ADisabled: Boolean;
  AClipToPalette: Boolean);
var
  FinalRect: TRect;
  Idx: Integer;
begin
  if AKind = bhkNone then
    Exit;

  FinalRect := ARect;
  if AClipToPalette then
  begin
    FinalRect.Left := Max(FinalRect.Left, FPaletteViewport.Left);
    FinalRect.Top := Max(FinalRect.Top, FPaletteViewport.Top);
    FinalRect.Right := Min(FinalRect.Right, FPaletteViewport.Right);
    FinalRect.Bottom := Min(FinalRect.Bottom, FPaletteViewport.Bottom);
  end;

  if (FinalRect.Right <= FinalRect.Left) or (FinalRect.Bottom <= FinalRect.Top) then
    Exit;

  Idx := Length(FHitBoxes);
  SetLength(FHitBoxes, Idx + 1);
  FHitBoxes[Idx].Rect := FinalRect;
  FHitBoxes[Idx].Kind := AKind;
  FHitBoxes[Idx].TargetID := ATargetID;
  FHitBoxes[Idx].CategoryFilter := ACatFilter;
  FHitBoxes[Idx].Disabled := ADisabled;
end;

function TBlueprintRenderer.IsBoxHovered(AKind: TBlueprintHitKind;
  const ATargetID: string; ACatFilter: TBlueprintCategoryFilter): Boolean;
begin
  Result := False;
  if (FHoveredHitIndex < 0) or (FHoveredHitIndex > High(FHitBoxes)) then
    Exit;

  if FHitBoxes[FHoveredHitIndex].Disabled then
    Exit;

  if FHitBoxes[FHoveredHitIndex].Kind <> AKind then
    Exit;

  if AKind = bhkCategoryTab then
    Result := FHitBoxes[FHoveredHitIndex].CategoryFilter = ACatFilter
  else
    Result := FHitBoxes[FHoveredHitIndex].TargetID = ATargetID;
end;

procedure TBlueprintRenderer.ClampPaletteScroll;
begin
  if FPaletteMaxScroll < 0 then
    FPaletteMaxScroll := 0;

  if FPaletteScrollOffset < 0 then
    FPaletteScrollOffset := 0
  else if FPaletteScrollOffset > FPaletteMaxScroll then
    FPaletteScrollOffset := FPaletteMaxScroll;
end;

function TBlueprintRenderer.GetCategoryCaption(
  AFilter: TBlueprintCategoryFilter): string;
begin
  case AFilter of
    bcfAll:     Result := 'ALL';
    bcfWeapon:  Result := 'WPN';
    bcfDefense: Result := 'DEF';
    bcfUtility: Result := 'UTL';
  else
    Result := 'ALL';
  end;
end;

function TBlueprintRenderer.MatchesCategory(AComp: TComponentDef): Boolean;
begin
  Result := False;
  if AComp = nil then
    Exit;

  case FCategoryFilter of
    bcfAll:     Result := True;
    bcfWeapon:  Result := AComp.IsWeapon;
    bcfDefense: Result := AComp.IsDefense;
    bcfUtility: Result := AComp.IsUtility;
  else
    Result := True;
  end;
end;

function TBlueprintRenderer.CollectFilteredComponents(
  AGameState: TGameState): TComponentDefArray;
var
  I, Count: Integer;
  Comp: TComponentDef;
begin
  Result := nil;
  if AGameState = nil then
    Exit;

  Count := 0;
  SetLength(Result, AGameState.Components.Count);
  for I := 0 to AGameState.Components.Count - 1 do
  begin
    Comp := AGameState.Components[I];
    if MatchesCategory(Comp) then
    begin
      Result[Count] := Comp;
      Inc(Count);
    end;
  end;
  SetLength(Result, Count);
end;

function TBlueprintRenderer.IsTechUnlocked(AFaction: TFaction;
  const ATechID: string): Boolean;
begin
  if (AFaction = nil) or (Trim(ATechID) = '') then
    Exit(True);
  Result := AFaction.HasUnlockedTech(ATechID);
end;

function TBlueprintRenderer.GetComponentColor(const ACategory,
  ASubType: string): TBGRAPixel;
var
  Pal: TThemePalette;
begin
  Pal := GameTheme.Palette;

  if SameText(ACategory, 'Weapon') then
  begin
    if SameText(ASubType, 'Beam') then
      Result := Pal.AccentPurple
    else if SameText(ASubType, 'Missile') then
      Result := Pal.AccentAmber
    else
      Result := Pal.AccentCrimson;
  end
  else if SameText(ACategory, 'Defense') then
  begin
    if SameText(ASubType, 'Shield') then
      Result := Pal.AccentCyan
    else if SameText(ASubType, 'PointDefense') or SameText(ASubType, 'PD') then
      Result := Pal.AccentTeal
    else
      Result := Pal.AccentEmerald;
  end
  else
  begin
    if SameText(ASubType, 'Reactor') then
      Result := Pal.AccentGold
    else if SameText(ASubType, 'Thruster') then
      Result := Pal.AccentCyan
    else if SameText(ASubType, 'Radiator') then
      Result := Pal.AccentTeal
    else
      Result := Pal.AccentPurple;
  end;
end;

procedure TBlueprintRenderer.ComputeGridMetrics(AHull: THullDef);
var
  AvailW, AvailH, MaxCellW, MaxCellH, TotalW, TotalH: Integer;
begin
  if (AHull = nil) or (AHull.GridCols <= 0) or (AHull.GridRows <= 0) then
  begin
    FGridCols := 0;
    FGridRows := 0;
    FCellSize := 40;
    FGridOriginX := FGridCanvasRect.Left;
    FGridOriginY := FGridCanvasRect.Top;
    Exit;
  end;

  FGridCols := AHull.GridCols;
  FGridRows := AHull.GridRows;

  AvailW := Max(60, RectWidthI(FGridCanvasRect) - 56);
  AvailH := Max(60, RectHeightI(FGridCanvasRect) - 56);

  MaxCellW := AvailW div FGridCols;
  MaxCellH := AvailH div FGridRows;
  FCellSize := EnsureRange(Min(MaxCellW, MaxCellH), 26, 68);

  TotalW := FGridCols * FCellSize;
  TotalH := FGridRows * FCellSize;

  FGridOriginX := FGridCanvasRect.Left + ((RectWidthI(FGridCanvasRect) - TotalW) div 2) + 8;
  FGridOriginY := FGridCanvasRect.Top + ((RectHeightI(FGridCanvasRect) - TotalH) div 2) + 8;
end;

procedure TBlueprintRenderer.RenderTopBar(ABmp: TBGRABitmap;
  AGameState: TGameState; ABlueprint: TShipBlueprint; AFaction: TFaction;
  const AValidation: TBlueprintValidationResult);
var
  Pal: TThemePalette;
  Typo: TThemeTypography;
  Row1Y, Row2Y, CurX, RightX, BtnW, I: Integer;
  BtnRect: TRect;
  BP: TShipBlueprint;
  Hull: THullDef;
  IsActive, IsLocked, SaveDisabled: Boolean;
  AccentCol: TBGRAPixel;
  CaptionStr: string;
begin
  Pal := GameTheme.Palette;
  Typo := GameTheme.Typography;

  DrawTacticalPanel(ABmp, FTopBarRect, '', True, '', 0);

  Row1Y := FTopBarRect.Top + 7;
  Row2Y := FTopBarRect.Top + 38;

  { Row 1 Left: Title + Player Blueprint Tabs + New Blueprint }
  ApplyConsoleFont(ABmp, Typo.SizeSection, True, False);
  DrawTextLeft(ABmp, FTopBarRect.Left + 12, Row1Y + 3, 'ENGINEERING BLUEPRINT BAY', Pal.AccentCyan);

  CurX := FTopBarRect.Left + 256;
  if AGameState <> nil then
  begin
    for I := 0 to AGameState.Blueprints.Count - 1 do
    begin
      BP := AGameState.Blueprints[I];
      if (AFaction <> nil) and (BP.FactionID <> AFaction.ID) then
        Continue;

      CaptionStr := UpperCase(BP.Name);
      ApplyConsoleFont(ABmp, Typo.SizeMicro, True, False);
      BtnW := EnsureRange(ABmp.TextSize(CaptionStr).cx + 18, 72, 136);
      if CurX + BtnW > FTopBarRect.Right - 360 then
        Break;

      BtnRect := MakeRectI(CurX, Row1Y, BtnW, 24);
      IsActive := (ABlueprint <> nil) and (ABlueprint.ID = BP.ID);
      if IsActive then
        AccentCol := Pal.AccentCyan
      else
        AccentCol := Pal.TextSecondary;

      DrawTacticalButton(
        ABmp,
        BtnRect,
        TruncateTextToWidth(ABmp, CaptionStr, BtnW - 10),
        AccentCol,
        IsBoxHovered(bhkBlueprintTab, BP.ID),
        IsActive,
        False
      );
      RegisterHitBox(BtnRect, bhkBlueprintTab, BP.ID);
      Inc(CurX, BtnW + 5);
    end;
  end;

  { + NEW Button }
  if CurX + 68 <= FTopBarRect.Right - 340 then
  begin
    BtnRect := MakeRectI(CurX, Row1Y, 66, 24);
    DrawTacticalButton(
      ABmp,
      BtnRect,
      '+ NEW',
      Pal.AccentEmerald,
      IsBoxHovered(bhkBtnNewBlueprint),
      False,
      False
    );
    RegisterHitBox(BtnRect, bhkBtnNewBlueprint);
  end;

  { Row 1 Right: Action Controls (ROTATE, CLEAR, SAVE, CLOSE) }
  RightX := FTopBarRect.Right - 10;

  BtnRect := MakeRectI(RightX - 66, Row1Y, 66, 24);
  DrawTacticalButton(
    ABmp,
    BtnRect,
    'CLOSE',
    Pal.TextSecondary,
    IsBoxHovered(bhkBtnClose),
    False,
    False
  );
  RegisterHitBox(BtnRect, bhkBtnClose);
  Dec(RightX, 72);

  SaveDisabled := (ABlueprint = nil) or (not AValidation.IsValid);
  BtnRect := MakeRectI(RightX - 96, Row1Y, 96, 24);
  DrawTacticalButton(
    ABmp,
    BtnRect,
    'SAVE DESIGN',
    Pal.AccentEmerald,
    IsBoxHovered(bhkBtnSaveBlueprint),
    False,
    SaveDisabled
  );
  RegisterHitBox(BtnRect, bhkBtnSaveBlueprint, '', bcfAll, SaveDisabled);
  Dec(RightX, 102);

  BtnRect := MakeRectI(RightX - 68, Row1Y, 68, 24);
  DrawTacticalButton(
    ABmp,
    BtnRect,
    'CLEAR',
    Pal.AccentCrimson,
    IsBoxHovered(bhkBtnClearGrid),
    False,
    ABlueprint = nil
  );
  RegisterHitBox(BtnRect, bhkBtnClearGrid, '', bcfAll, ABlueprint = nil);
  Dec(RightX, 74);

  if FPlacementRotated then
    CaptionStr := 'ROT: 90'
  else
    CaptionStr := 'ROT: 0';
  BtnRect := MakeRectI(RightX - 78, Row1Y, 78, 24);
  DrawTacticalButton(
    ABmp,
    BtnRect,
    CaptionStr,
    Pal.AccentAmber,
    IsBoxHovered(bhkBtnRotate),
    FPlacementRotated,
    False
  );
  RegisterHitBox(BtnRect, bhkBtnRotate);

  { Row 2: Hull Chassis Selector }
  DrawHorizontalDivider(ABmp, FTopBarRect.Left + 10, FTopBarRect.Right - 10,
    Row2Y - 4, Pal.BorderSubtle, False);

  ApplyConsoleFont(ABmp, Typo.SizeMicro, True, False);
  DrawTextLeft(ABmp, FTopBarRect.Left + 12, Row2Y + 6, 'HULL CHASSIS:', Pal.TextMuted);

  CurX := FTopBarRect.Left + 112;
  if AGameState <> nil then
  begin
    for I := 0 to AGameState.Hulls.Count - 1 do
    begin
      Hull := AGameState.Hulls[I];
      IsLocked := not IsTechUnlocked(AFaction, Hull.UnlockTech);
      IsActive := (ABlueprint <> nil) and (ABlueprint.HullID = Hull.ID);

      if IsLocked then
        CaptionStr := Format('[LOCK] %s', [UpperCase(Hull.Name)])
      else
        CaptionStr := Format('%s (%d SLOTS)', [UpperCase(Hull.Name), Hull.GetTotalValidSlots]);

      BtnW := EnsureRange(ABmp.TextSize(CaptionStr).cx + 20, 98, 178);
      if CurX + BtnW > FTopBarRect.Right - 14 then
        Break;

      BtnRect := MakeRectI(CurX, Row2Y, BtnW, 24);
      if IsActive then
        AccentCol := Pal.AccentCyan
      else if IsLocked then
        AccentCol := Pal.TextMuted
      else
        AccentCol := Pal.AccentTeal;

      DrawTacticalButton(
        ABmp,
        BtnRect,
        TruncateTextToWidth(ABmp, CaptionStr, BtnW - 10),
        AccentCol,
        IsBoxHovered(bhkHullOption, Hull.ID),
        IsActive,
        IsLocked
      );
      RegisterHitBox(BtnRect, bhkHullOption, Hull.ID, bcfAll, IsLocked);
      Inc(CurX, BtnW + 6);
    end;
  end;
end;

procedure TBlueprintRenderer.RenderComponentCard(ABmp: TBGRABitmap;
  AComp: TComponentDef; const ACardRect: TRect;
  ASelected, AHovered, ALocked: Boolean);
var
  Pal: TThemePalette;
  Typo: TThemeTypography;
  StripCol, BgCol, BorderCol, TitleCol, SubCol: TBGRAPixel;
  InnerL, InnerR, CurY, MiniCell, FootX, FootY, CX, CY: Integer;
  StatLine, SecondaryLine, PwrStr, ThmStr: string;
begin
  if (ABmp = nil) or (AComp = nil) then
    Exit;

  Pal := GameTheme.Palette;
  Typo := GameTheme.Typography;

  if ALocked then
  begin
    StripCol := Pal.TextMuted;
    BgCol := DarkenColor(Pal.BgCard, 0.30);
    BorderCol := Pal.BorderSubtle;
    TitleCol := Pal.TextMuted;
    SubCol := Pal.AccentAmber;
  end
  else
  begin
    StripCol := GetComponentColor(AComp.Category, AComp.SubType);
    BgCol := Pal.BgCard;
    BorderCol := Pal.BorderSubtle;
    TitleCol := Pal.TextPrimary;
    SubCol := Pal.TextSecondary;
  end;

  DrawTacticalCard(ABmp, ACardRect, BgCol, BorderCol, StripCol, ASelected, AHovered and (not ALocked));

  InnerL := ACardRect.Left + 10;
  InnerR := ACardRect.Right - 8;
  CurY := ACardRect.Top + 6;

  { Name + Footprint Mini Icon }
  ApplyConsoleFont(ABmp, Typo.SizeSmall, True, False);
  DrawTextTruncated(ABmp, InnerL, CurY, InnerR - InnerL - 36, UpperCase(AComp.Name), TitleCol);

  { Mini Footprint Preview Top-Right }
  MiniCell := 7;
  FootX := InnerR - (Max(1, AComp.SlotWidth) * (MiniCell + 1));
  FootY := CurY + 1;
  for CY := 0 to Max(1, AComp.SlotHeight) - 1 do
    for CX := 0 to Max(1, AComp.SlotWidth) - 1 do
    begin
      ABmp.FillRect(
        FootX + (CX * (MiniCell + 1)),
        FootY + (CY * (MiniCell + 1)),
        FootX + (CX * (MiniCell + 1)) + MiniCell,
        FootY + (CY * (MiniCell + 1)) + MiniCell,
        WithAlpha(StripCol, 180),
        dmDrawWithTransparency
      );
      ABmp.Rectangle(
        FootX + (CX * (MiniCell + 1)),
        FootY + (CY * (MiniCell + 1)),
        FootX + (CX * (MiniCell + 1)) + MiniCell,
        FootY + (CY * (MiniCell + 1)) + MiniCell,
        StripCol,
        dmDrawWithTransparency
      );
    end;

  { Row 2: Code, SubType, Footprint Size }
  Inc(CurY, 18);
  ApplyConsoleFont(ABmp, Typo.SizeMicro, False, False);
  if ALocked then
    SecondaryLine := Format('[LOCKED] REQUIRES %s', [UpperCase(AComp.UnlockTech)])
  else
    SecondaryLine := Format('%s // %s // %dx%d',
      [UpperCase(AComp.Code), UpperCase(AComp.SubType), AComp.SlotWidth, AComp.SlotHeight]);
  DrawTextTruncated(ABmp, InnerL, CurY, InnerR - InnerL - 34, SecondaryLine, SubCol);

  { Row 3: Key Engineering Metrics }
  Inc(CurY, 17);
  if AComp.PowerDelta >= 0 then
    PwrStr := Format('PWR +%d', [AComp.PowerDelta])
  else
    PwrStr := Format('PWR %d', [AComp.PowerDelta]);

  if AComp.ThermalDelta >= 0 then
    ThmStr := Format('THM +%d', [AComp.ThermalDelta])
  else
    ThmStr := Format('THM %d', [AComp.ThermalDelta]);

  StatLine := Format('%s  %s  ALY %.0f', [PwrStr, ThmStr, AComp.CostAlloy]);
  DrawTextTruncated(ABmp, InnerL, CurY, InnerR - InnerL, StatLine, Pal.TextMuted);
end;

procedure TBlueprintRenderer.RenderPaletteScrollbar(ABmp: TBGRABitmap;
  const ATrackRect: TRect);
var
  Pal: TThemePalette;
  TrackH, ThumbH, ThumbY: Integer;
  ThumbRect: TRect;
  Ratio: Double;
begin
  if (ABmp = nil) or (FPaletteMaxScroll <= 0) or (FPaletteContentHeight <= 0) then
    Exit;

  Pal := GameTheme.Palette;
  TrackH := RectHeightI(ATrackRect);
  if TrackH <= 12 then
    Exit;

  ABmp.FillRect(ATrackRect, Pal.BgInput, dmDrawWithTransparency);
  ThumbH := Max(24, Round(TrackH * (RectHeightI(FPaletteViewport) / FPaletteContentHeight)));
  ThumbH := Min(TrackH, ThumbH);
  Ratio := FPaletteScrollOffset / FPaletteMaxScroll;
  ThumbY := ATrackRect.Top + Round((TrackH - ThumbH) * Ratio);

  ThumbRect := MakeRectI(ATrackRect.Left + 1, ThumbY,
    Max(2, RectWidthI(ATrackRect) - 2), ThumbH);
  ABmp.FillRect(ThumbRect, WithAlpha(Pal.AccentCyan, 175), dmDrawWithTransparency);
end;

procedure TBlueprintRenderer.RenderComponentPalette(ABmp: TBGRABitmap;
  AGameState: TGameState; AFaction: TFaction);
const
  FILTERS: array[0..3] of TBlueprintCategoryFilter = (
    bcfAll, bcfWeapon, bcfDefense, bcfUtility
  );
var
  Pal: TThemePalette;
  Lay: TThemeLayout;
  Pad, Gap, CurY, TabW, TabX, ListW, I: Integer;
  Comps: TComponentDefArray;
  FilterRect, TabRect, CardRect, TrackRect, PrevClip: TRect;
  IsActive, IsHov, IsLocked, IsSel: Boolean;
  BgCol, BorderCol, TextCol: TBGRAPixel;
begin
  Pal := GameTheme.Palette;
  Lay := GameTheme.Layout;
  Pad := 8;
  Gap := 6;

  Comps := CollectFilteredComponents(AGameState);

  DrawTacticalPanel(
    ABmp,
    FPalettePanelRect,
    'MODULE CATALOG',
    FSelectedComponentID <> '',
    Format('%d ITEMS', [Length(Comps)]),
    PANEL_HEADER_HEIGHT
  );

  CurY := FPalettePanelRect.Top + PANEL_HEADER_HEIGHT + 8;

  { Category Filter Bar }
  FilterRect := MakeRectI(
    FPalettePanelRect.Left + Pad,
    CurY,
    Max(0, RectWidthI(FPalettePanelRect) - (Pad * 2)),
    FILTER_BAR_HEIGHT
  );

  TabW := Max(28, (RectWidthI(FilterRect) - (4 * 3)) div 4);
  TabX := FilterRect.Left;
  ApplyConsoleFont(ABmp, GameTheme.Typography.SizeMicro, True, False);

  for I := 0 to High(FILTERS) do
  begin
    if I = High(FILTERS) then
      TabRect := MakeRectI(TabX, FilterRect.Top, Max(24, FilterRect.Right - TabX), FILTER_BAR_HEIGHT)
    else
      TabRect := MakeRectI(TabX, FilterRect.Top, TabW, FILTER_BAR_HEIGHT);

    IsActive := FCategoryFilter = FILTERS[I];
    IsHov := IsBoxHovered(bhkCategoryTab, '', FILTERS[I]);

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
    DrawTextCenterRect(ABmp, TabRect, GetCategoryCaption(FILTERS[I]), TextCol);

    RegisterHitBox(TabRect, bhkCategoryTab, '', FILTERS[I]);
    Inc(TabX, TabW + 4);
  end;

  Inc(CurY, FILTER_BAR_HEIGHT + 8);

  FPaletteViewport := MakeRectI(
    FPalettePanelRect.Left + Pad,
    CurY,
    Max(0, RectWidthI(FPalettePanelRect) - (Pad * 2)),
    Max(0, FPalettePanelRect.Bottom - CurY - Pad)
  );

  if Length(Comps) = 0 then
  begin
    FPaletteContentHeight := 0;
    FPaletteMaxScroll := 0;
    FPaletteScrollOffset := 0;
    ApplyConsoleFont(ABmp, GameTheme.Typography.SizeSmall, False, False);
    DrawTextCenterRect(ABmp, FPaletteViewport, 'NO MODULES AVAILABLE', Pal.TextMuted);
    Exit;
  end;

  FPaletteContentHeight := (Length(Comps) * COMPONENT_CARD_HEIGHT) +
    ((Length(Comps) - 1) * Gap);
  FPaletteMaxScroll := Max(0, FPaletteContentHeight - RectHeightI(FPaletteViewport));
  ClampPaletteScroll;

  if FPaletteMaxScroll > 0 then
    ListW := Max(60, RectWidthI(FPaletteViewport) - SCROLLBAR_WIDTH - 4)
  else
    ListW := RectWidthI(FPaletteViewport);

  PrevClip := ABmp.ClipRect;
  ABmp.ClipRect := FPaletteViewport;
  try
    for I := 0 to High(Comps) do
    begin
      CardRect := MakeRectI(
        FPaletteViewport.Left,
        FPaletteViewport.Top + (I * (COMPONENT_CARD_HEIGHT + Gap)) - FPaletteScrollOffset,
        ListW,
        COMPONENT_CARD_HEIGHT
      );

      if (CardRect.Bottom < FPaletteViewport.Top) or
         (CardRect.Top > FPaletteViewport.Bottom) then
        Continue;

      IsLocked := not IsTechUnlocked(AFaction, Comps[I].UnlockTech);
      IsSel := (FSelectedComponentID <> '') and (FSelectedComponentID = Comps[I].ID);
      IsHov := IsBoxHovered(bhkComponentItem, Comps[I].ID);

      RenderComponentCard(ABmp, Comps[I], CardRect, IsSel, IsHov, IsLocked);
      RegisterHitBox(CardRect, bhkComponentItem, Comps[I].ID, bcfAll, IsLocked, True);
    end;
  finally
    ABmp.ClipRect := PrevClip;
  end;

  if FPaletteMaxScroll > 0 then
  begin
    TrackRect := MakeRectI(
      FPaletteViewport.Right - SCROLLBAR_WIDTH,
      FPaletteViewport.Top,
      SCROLLBAR_WIDTH,
      RectHeightI(FPaletteViewport)
    );
    RenderPaletteScrollbar(ABmp, TrackRect);
  end;

  DrawScanlines(ABmp, FPalettePanelRect, Lay.ScanlineAlpha, 4);
end;

procedure TBlueprintRenderer.DrawHullSilhouetteEdges(ABmp: TBGRABitmap;
  AHull: THullDef);
var
  Pal: TThemePalette;
  C, R, X1, Y1, X2, Y2: Integer;
  OutlineCol: TBGRAPixel;
begin
  if (ABmp = nil) or (AHull = nil) then
    Exit;

  Pal := GameTheme.Palette;
  OutlineCol := WithAlpha(Pal.AccentCyan, 215);

  for R := 0 to AHull.GridRows - 1 do
    for C := 0 to AHull.GridCols - 1 do
    begin
      if not AHull.IsCellValid(C, R) then
        Continue;

      X1 := FGridOriginX + (C * FCellSize);
      Y1 := FGridOriginY + (R * FCellSize);
      X2 := X1 + FCellSize;
      Y2 := Y1 + FCellSize;

      { Top border }
      if not AHull.IsCellValid(C, R - 1) then
        ABmp.DrawLineAntialias(X1, Y1, X2, Y1, OutlineCol, 2.0);
      { Bottom border }
      if not AHull.IsCellValid(C, R + 1) then
        ABmp.DrawLineAntialias(X1, Y2, X2, Y2, OutlineCol, 2.0);
      { Left border }
      if not AHull.IsCellValid(C - 1, R) then
        ABmp.DrawLineAntialias(X1, Y1, X1, Y2, OutlineCol, 2.0);
      { Right border }
      if not AHull.IsCellValid(C + 1, R) then
        ABmp.DrawLineAntialias(X2, Y1, X2, Y2, OutlineCol, 2.0);
    end;
end;

procedure TBlueprintRenderer.DrawInstalledModules(ABmp: TBGRABitmap;
  AGameState: TGameState; ABlueprint: TShipBlueprint);
var
  Pal: TThemePalette;
  Typo: TThemeTypography;
  I, W, H, Pad: Integer;
  ModItem: TBlueprintModule;
  Comp: TComponentDef;
  ModRect: TRect;
  BaseCol, FillCol, BorderCol: TBGRAPixel;
  IsHov: Boolean;
  LabelText, SubText: string;
begin
  if (ABmp = nil) or (AGameState = nil) or (ABlueprint = nil) then
    Exit;

  Pal := GameTheme.Palette;
  Typo := GameTheme.Typography;
  Pad := 3;

  for I := 0 to ABlueprint.Modules.Count - 1 do
  begin
    ModItem := ABlueprint.Modules[I];
    Comp := FindComponentDefByID(AGameState.Components, ModItem.ComponentID);
    W := 1;
    H := 1;
    if Comp <> nil then
    begin
      Comp.GetFootprintSize(ModItem.Rotated, W, H);
      BaseCol := GetComponentColor(Comp.Category, Comp.SubType);
      LabelText := UpperCase(Comp.Code);
      SubText := UpperCase(Copy(Comp.SubType, 1, 4));
    end
    else
    begin
      BaseCol := Pal.AccentAmber;
      LabelText := 'ERR';
      SubText := 'UNK';
    end;

    ModRect := MakeRectI(
      FGridOriginX + (ModItem.Col * FCellSize) + Pad,
      FGridOriginY + (ModItem.Row * FCellSize) + Pad,
      (W * FCellSize) - (Pad * 2),
      (H * FCellSize) - (Pad * 2)
    );

    IsHov := (FHoveredModuleIndex = I) and (FSelectedComponentID = '');
    if IsHov then
    begin
      FillCol := BlendColor(Pal.BgCard, BaseCol, 0.36);
      BorderCol := LightenColor(BaseCol, 0.25);
    end
    else
    begin
      FillCol := BlendColor(Pal.BgCard, BaseCol, 0.22);
      BorderCol := BaseCol;
    end;

    ABmp.FillRect(ModRect, FillCol, dmDrawWithTransparency);
    ABmp.Rectangle(ModRect.Left, ModRect.Top, ModRect.Right, ModRect.Bottom,
      BorderCol, dmDrawWithTransparency);
    DrawCornerBrackets(ABmp, ModRect, BorderCol, Min(6, FCellSize div 5), 1);

    { Top accent bar }
    ABmp.FillRect(
      ModRect.Left + 2,
      ModRect.Top + 2,
      ModRect.Right - 2,
      ModRect.Top + 4,
      WithAlpha(BaseCol, 200),
      dmDrawWithTransparency
    );

    if RectHeightI(ModRect) >= 34 then
    begin
      ApplyConsoleFont(ABmp, Typo.SizeMicro, True, False);
      DrawTextCenter(
        ABmp,
        (ModRect.Left + ModRect.Right) div 2,
        ModRect.Top + (RectHeightI(ModRect) div 2) - 10,
        TruncateTextToWidth(ABmp, LabelText, RectWidthI(ModRect) - 6),
        Pal.TextPrimary
      );
      ApplyConsoleFont(ABmp, Max(7, Typo.SizeMicro - 1), False, False);
      DrawTextCenter(
        ABmp,
        (ModRect.Left + ModRect.Right) div 2,
        ModRect.Top + (RectHeightI(ModRect) div 2) + 2,
        TruncateTextToWidth(ABmp, SubText, RectWidthI(ModRect) - 6),
        LightenColor(BaseCol, 0.15)
      );
    end
    else
    begin
      ApplyConsoleFont(ABmp, Typo.SizeMicro, True, False);
      DrawTextCenterRect(
        ABmp,
        ModRect,
        TruncateTextToWidth(ABmp, LabelText, RectWidthI(ModRect) - 4),
        Pal.TextPrimary
      );
    end;

    if ModItem.Rotated then
    begin
      ABmp.FillRect(
        ModRect.Right - 6,
        ModRect.Bottom - 6,
        ModRect.Right - 3,
        ModRect.Bottom - 3,
        Pal.AccentAmber,
        dmSet
      );
    end;
  end;
end;

procedure TBlueprintRenderer.DrawGhostPreview(ABmp: TBGRABitmap;
  AGameState: TGameState; ABlueprint: TShipBlueprint; AHull: THullDef;
  AFaction: TFaction);
var
  Pal: TThemePalette;
  Comp: TComponentDef;
  Check: TPlacementCheckResult;
  W, H: Integer;
  GhostRect: TRect;
  FillCol, BorderCol: TBGRAPixel;
  PulseAlpha: Byte;
begin
  if (ABmp = nil) or (AGameState = nil) or (ABlueprint = nil) or
     (AHull = nil) or (FSelectedComponentID = '') or
     (FHoveredCol < 0) or (FHoveredRow < 0) then
    Exit;

  Comp := FindComponentDefByID(AGameState.Components, FSelectedComponentID);
  if Comp = nil then
    Exit;

  Pal := GameTheme.Palette;
  Comp.GetFootprintSize(FPlacementRotated, W, H);

  Check := TBlueprintValidator.CheckPlacement(
    AHull,
    ABlueprint,
    AGameState.Components,
    Comp,
    FHoveredCol,
    FHoveredRow,
    FPlacementRotated,
    -1,
    AFaction
  );

  GhostRect := MakeRectI(
    FGridOriginX + (FHoveredCol * FCellSize) + 2,
    FGridOriginY + (FHoveredRow * FCellSize) + 2,
    (W * FCellSize) - 4,
    (H * FCellSize) - 4
  );

  PulseAlpha := Byte(Round(75.0 + (35.0 * Sin(FAnimationTime * 6.0))));
  if Check.Valid then
  begin
    FillCol := WithAlpha(Pal.AccentEmerald, PulseAlpha);
    BorderCol := Pal.AccentEmerald;
  end
  else
  begin
    FillCol := WithAlpha(Pal.AccentCrimson, PulseAlpha + 15);
    BorderCol := Pal.AccentCrimson;
  end;

  ABmp.FillRect(GhostRect, FillCol, dmDrawWithTransparency);
  ABmp.Rectangle(GhostRect.Left, GhostRect.Top, GhostRect.Right, GhostRect.Bottom,
    BorderCol, dmDrawWithTransparency);

  ApplyConsoleFont(ABmp, GameTheme.Typography.SizeMicro, True, False);
  DrawTextCenterRect(ABmp, GhostRect, UpperCase(Comp.Code), Pal.TextPrimary);
end;

procedure TBlueprintRenderer.RenderSchematicCanvas(ABmp: TBGRABitmap;
  AGameState: TGameState; ABlueprint: TShipBlueprint; AHull: THullDef;
  AFaction: TFaction; const AValidation: TBlueprintValidationResult);
var
  Pal: TThemePalette;
  Typo: TThemeTypography;
  Lay: TThemeLayout;
  HeaderRight, ColLabel, RowLabel, ValText: string;
  ValBarRect, CellRect: TRect;
  R, C, X, Y, StepPx: Integer;
  ValBg, ValBorder, ValTextCol, GridLineCol: TBGRAPixel;
begin
  Pal := GameTheme.Palette;
  Typo := GameTheme.Typography;
  Lay := GameTheme.Layout;

  if AHull <> nil then
    HeaderRight := Format('%s // %dx%d GRID // %d/%d SLOTS',
      [UpperCase(AHull.Name), AHull.GridCols, AHull.GridRows,
       AValidation.UsedSlots, AValidation.TotalSlots])
  else
    HeaderRight := 'NO HULL SELECTED';

  DrawTacticalPanel(
    ABmp,
    FGridPanelRect,
    '2D ENGINEERING SCHEMATIC',
    True,
    HeaderRight,
    PANEL_HEADER_HEIGHT
  );

  FGridCanvasRect := MakeRectI(
    FGridPanelRect.Left + 8,
    FGridPanelRect.Top + PANEL_HEADER_HEIGHT + 8,
    Max(0, RectWidthI(FGridPanelRect) - 16),
    Max(0, RectHeightI(FGridPanelRect) - PANEL_HEADER_HEIGHT - VALIDATION_BAR_HEIGHT - 22)
  );

  { CAD Blueprint Background & Subtle Millimeter Grid }
  ABmp.FillRect(FGridCanvasRect, DarkenColor(Pal.BgInput, 0.15), dmSet);
  GridLineCol := WithAlpha(Pal.AccentCyan, 18);
  StepPx := 24;

  X := FGridCanvasRect.Left + StepPx;
  while X < FGridCanvasRect.Right do
  begin
    ABmp.DrawVertLine(X, FGridCanvasRect.Top, FGridCanvasRect.Bottom - 1, GridLineCol);
    Inc(X, StepPx);
  end;

  Y := FGridCanvasRect.Top + StepPx;
  while Y < FGridCanvasRect.Bottom do
  begin
    ABmp.DrawHorizLine(FGridCanvasRect.Left, Y, FGridCanvasRect.Right - 1, GridLineCol);
    Inc(Y, StepPx);
  end;

  ABmp.Rectangle(
    FGridCanvasRect.Left,
    FGridCanvasRect.Top,
    FGridCanvasRect.Right,
    FGridCanvasRect.Bottom,
    Pal.BorderSubtle,
    dmDrawWithTransparency
  );

  { Center-line axis guide }
  DrawDashedLine(
    ABmp,
    (FGridCanvasRect.Left + FGridCanvasRect.Right) * 0.5,
    FGridCanvasRect.Top + 8,
    (FGridCanvasRect.Left + FGridCanvasRect.Right) * 0.5,
    FGridCanvasRect.Bottom - 8,
    WithAlpha(Pal.AccentCyan, 38),
    6.0,
    6.0,
    1.0
  );

  if (ABlueprint = nil) or (AHull = nil) then
  begin
    ApplyConsoleFont(ABmp, Typo.SizeSubtitle, True, False);
    DrawTextCenterRect(ABmp, FGridCanvasRect, 'SELECT OR CREATE A SHIP BLUEPRINT', Pal.TextMuted);
  end
  else
  begin
    ComputeGridMetrics(AHull);

    { Axis Ruler Labels (Columns A..H, Rows 1..8) }
    ApplyConsoleFont(ABmp, Typo.SizeMicro, False, False);
    for C := 0 to AHull.GridCols - 1 do
    begin
      ColLabel := Chr(Ord('A') + C);
      DrawTextCenter(
        ABmp,
        FGridOriginX + (C * FCellSize) + (FCellSize div 2),
        FGridOriginY - 16,
        ColLabel,
        Pal.TextMuted
      );
    end;

    for R := 0 to AHull.GridRows - 1 do
    begin
      RowLabel := IntToStr(R + 1);
      DrawTextRight(
        ABmp,
        FGridOriginX - 8,
        FGridOriginY + (R * FCellSize) + ((FCellSize - ABmp.TextSize('1').cy) div 2),
        RowLabel,
        Pal.TextMuted
      );
    end;

    { Hull Grid Cells }
    for R := 0 to AHull.GridRows - 1 do
      for C := 0 to AHull.GridCols - 1 do
      begin
        CellRect := MakeRectI(
          FGridOriginX + (C * FCellSize),
          FGridOriginY + (R * FCellSize),
          FCellSize,
          FCellSize
        );

        if AHull.IsCellValid(C, R) then
        begin
          ABmp.FillRect(CellRect, BlendColor(Pal.BgPanel, Pal.AccentCyan, 0.08),
            dmDrawWithTransparency);
          ABmp.Rectangle(CellRect.Left, CellRect.Top, CellRect.Right, CellRect.Bottom,
            WithAlpha(Pal.AccentCyan, 75), dmDrawWithTransparency);

          { Hardpoint center crosshair dot }
          ABmp.DrawHorizLine(
            CellRect.Left + (FCellSize div 2) - 3,
            CellRect.Top + (FCellSize div 2),
            CellRect.Left + (FCellSize div 2) + 3,
            WithAlpha(Pal.AccentCyan, 65)
          );
          ABmp.DrawVertLine(
            CellRect.Left + (FCellSize div 2),
            CellRect.Top + (FCellSize div 2) - 3,
            CellRect.Top + (FCellSize div 2) + 3,
            WithAlpha(Pal.AccentCyan, 65)
          );
        end
        else
        begin
          ABmp.Rectangle(CellRect.Left, CellRect.Top, CellRect.Right, CellRect.Bottom,
            WithAlpha(Pal.BorderSubtle, 45), dmDrawWithTransparency);
        end;
      end;

    { Hull Outer Silhouette Perimeter }
    DrawHullSilhouetteEdges(ABmp, AHull);

    { Installed Modules }
    DrawInstalledModules(ABmp, AGameState, ABlueprint);

    { Interactive Placement Ghost Preview }
    DrawGhostPreview(ABmp, AGameState, ABlueprint, AHull, AFaction);

    { Bow Orientation Indicator }
    ApplyConsoleFont(ABmp, Typo.SizeMicro, True, False);
    DrawTextCenter(
      ABmp,
      FGridOriginX + ((AHull.GridCols * FCellSize) div 2),
      FGridOriginY - 30,
      '^ FORE / BOW ^',
      WithAlpha(Pal.AccentCyan, 140)
    );
  end;

  { Bottom Validation & Controls Strip }
  ValBarRect := MakeRectI(
    FGridPanelRect.Left + 8,
    FGridCanvasRect.Bottom + 6,
    Max(0, RectWidthI(FGridPanelRect) - 16),
    VALIDATION_BAR_HEIGHT
  );

  if not AValidation.IsValid then
  begin
    ValBg := Pal.StatusCriticalBg;
    ValBorder := Pal.StatusCriticalBorder;
    ValTextCol := Pal.StatusCriticalText;
    ValText := 'INVALID // ' + UpperCase(AValidation.Summary);
  end
  else if AValidation.HasWarnings then
  begin
    ValBg := Pal.StatusWarningBg;
    ValBorder := Pal.StatusWarningBorder;
    ValTextCol := Pal.StatusWarningText;
    ValText := UpperCase(AValidation.Summary);
  end
  else
  begin
    ValBg := Pal.StatusSuccessBg;
    ValBorder := Pal.StatusSuccessBorder;
    ValTextCol := Pal.StatusSuccessText;
    ValText := UpperCase(AValidation.Summary);
  end;

  ABmp.FillRect(ValBarRect, ValBg, dmDrawWithTransparency);
  ABmp.Rectangle(ValBarRect.Left, ValBarRect.Top, ValBarRect.Right, ValBarRect.Bottom,
    ValBorder, dmDrawWithTransparency);

  ApplyConsoleFont(ABmp, Typo.SizeMicro, True, False);
  DrawTextTruncated(ABmp, ValBarRect.Left + 10, ValBarRect.Top + 5,
    RectWidthI(ValBarRect) - 20, ValText, ValTextCol);

  ApplyConsoleFont(ABmp, Typo.SizeMicro, False, False);
  DrawTextLeft(ABmp, ValBarRect.Left + 10, ValBarRect.Top + 20,
    'LMB: PLACE MODULE  //  RMB: REMOVE MODULE  //  R: ROTATE', Pal.TextMuted);

  DrawScanlines(ABmp, FGridPanelRect, Lay.ScanlineAlpha, 4);
end;

function TBlueprintRenderer.DrawSectionHeader(ABmp: TBGRABitmap;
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
  Result := AY + 21;
end;

function TBlueprintRenderer.DrawMetricRow(ABmp: TBGRABitmap;
  AX, AY, AWidth: Integer; const ALabel, AValue: string;
  const AValueColor: TBGRAPixel): Integer;
var
  Pal: TThemePalette;
  Typo: TThemeTypography;
begin
  Pal := GameTheme.Palette;
  Typo := GameTheme.Typography;

  ApplyConsoleFont(ABmp, Typo.SizeMicro, False, False);
  DrawTextLeft(ABmp, AX, AY, ALabel, Pal.TextSecondary);

  ApplyConsoleFont(ABmp, Typo.SizeMicro, True, False);
  DrawTextRight(ABmp, AX + AWidth, AY, AValue, AValueColor);

  Result := AY + 15;
end;

procedure TBlueprintRenderer.RenderModuleSpecBox(ABmp: TBGRABitmap;
  AComp: TComponentDef; const ABoxRect: TRect);
var
  Pal: TThemePalette;
  Typo: TThemeTypography;
  StripCol: TBGRAPixel;
  InnerL, InnerW, CurY: Integer;
  SpecStr: string;
begin
  if (ABmp = nil) or (RectHeightI(ABoxRect) < 52) then
    Exit;

  Pal := GameTheme.Palette;
  Typo := GameTheme.Typography;

  if AComp = nil then
  begin
    DrawTacticalCard(ABmp, ABoxRect, Pal.BgInput, Pal.BorderSubtle, Pal.TextMuted, False, False);
    ApplyConsoleFont(ABmp, Typo.SizeMicro, False, False);
    DrawTextWrapped(
      ABmp,
      MakeRectI(ABoxRect.Left + 10, ABoxRect.Top + 10, RectWidthI(ABoxRect) - 18, RectHeightI(ABoxRect) - 16),
      'SELECT A MODULE FROM THE CATALOG OR HOVER AN INSTALLED HARDPOINT TO INSPECT TECHNICAL SPECS.',
      Pal.TextMuted,
      2,
      3
    );
    Exit;
  end;

  StripCol := GetComponentColor(AComp.Category, AComp.SubType);
  DrawTacticalCard(ABmp, ABoxRect, Pal.BgCard, Pal.BorderSubtle, StripCol, False, False);

  InnerL := ABoxRect.Left + 10;
  InnerW := RectWidthI(ABoxRect) - 18;
  CurY := ABoxRect.Top + 6;

  ApplyConsoleFont(ABmp, Typo.SizeSmall, True, False);
  DrawTextTruncated(ABmp, InnerL, CurY, InnerW, UpperCase(AComp.Name), Pal.TextPrimary);
  Inc(CurY, 17);

  ApplyConsoleFont(ABmp, Typo.SizeMicro, False, False);
  if AComp.IsWeapon then
    SpecStr := Format('DMG %.0f  ACC %.0f%%  RNG %d  CD %dT  DPS %.1f',
      [AComp.Damage, AComp.Accuracy, AComp.Range, AComp.Cooldown, AComp.GetEffectiveDPS])
  else if AComp.IsDefense then
    SpecStr := Format('ARM +%.0f  SHD +%.0f (R%.0f)  PD +%.0f',
      [AComp.ArmorHP, AComp.ShieldHP, AComp.ShieldRegen, AComp.PDRating])
  else
    SpecStr := Format('PWR %s  THM %s  THR +%.0f  MASS %.0f',
      [FormatSignedInt(AComp.PowerDelta), FormatSignedInt(AComp.ThermalDelta),
       AComp.Thrust, AComp.Mass]);

  DrawTextTruncated(ABmp, InnerL, CurY, InnerW, SpecStr, StripCol);
  Inc(CurY, 15);

  if (AComp.Description <> '') and (CurY + 12 < ABoxRect.Bottom) then
    DrawTextWrapped(
      ABmp,
      MakeRectI(InnerL, CurY, InnerW, Max(12, ABoxRect.Bottom - CurY - 4)),
      AComp.Description,
      Pal.TextSecondary,
      2,
      3
    );
end;

procedure TBlueprintRenderer.RenderTelemetryPanel(ABmp: TBGRABitmap;
  AGameState: TGameState; ABlueprint: TShipBlueprint; AHull: THullDef;
  const AValidation: TBlueprintValidationResult);
var
  Pal: TThemePalette;
  Lay: TThemeLayout;
  X, W, CurY: Integer;
  HeaderRight: string;
  PwrRatio, ThmRatio, ThrustRatio: Double;
  PwrCol, ThmCol, ThrCol, DpsCol: TBGRAPixel;
  BarRect, SpecRect: TRect;
  InspectComp: TComponentDef;
begin
  Pal := GameTheme.Palette;
  Lay := GameTheme.Layout;

  if ABlueprint <> nil then
    HeaderRight := Format('RATING %.0f', [ABlueprint.GetCombatRating])
  else
    HeaderRight := 'OFFLINE';

  DrawTacticalPanel(
    ABmp,
    FTelemetryPanelRect,
    'ENGINEERING TELEMETRY',
    (ABlueprint <> nil) and AValidation.IsValid,
    HeaderRight,
    PANEL_HEADER_HEIGHT
  );

  if ABlueprint = nil then
    Exit;

  X := FTelemetryPanelRect.Left + 10;
  W := Max(60, RectWidthI(FTelemetryPanelRect) - 20);
  CurY := FTelemetryPanelRect.Top + PANEL_HEADER_HEIGHT + 10;

  { 1. Cost & Construction Profile }
  CurY := DrawSectionHeader(ABmp, X, CurY, W, 'COMMISSION COST',
    Format('%dT BUILD', [ABlueprint.BuildTurns]));
  CurY := DrawMetricRow(ABmp, X, CurY, W, 'ALLOY COST',
    Format('%.0f', [ABlueprint.CostAlloy]), Pal.AccentCyan);
  CurY := DrawMetricRow(ABmp, X, CurY, W, 'CREDITS COST',
    Format('%.0f CR', [ABlueprint.CostCredits]), Pal.AccentGold);
  CurY := DrawMetricRow(ABmp, X, CurY, W, 'UPKEEP / COMMAND',
    Format('%.0f CR  //  %d CMD', [ABlueprint.MaintenanceCredits, ABlueprint.CommandCost]),
    Pal.TextPrimary);
  Inc(CurY, 6);

  { 2. Power, Thermal & Propulsion }
  CurY := DrawSectionHeader(ABmp, X, CurY, W, 'CORE SYSTEMS');

  { Power Bar }
  if ABlueprint.PowerOutput > 0 then
    PwrRatio := EnsureRange(ABlueprint.PowerDraw / ABlueprint.PowerOutput, 0.0, 1.0)
  else
    PwrRatio := 1.0;

  if ABlueprint.IsPowerDeficit then
    PwrCol := Pal.AccentCrimson
  else if PwrRatio > 0.85 then
    PwrCol := Pal.AccentAmber
  else
    PwrCol := Pal.AccentEmerald;

  CurY := DrawMetricRow(ABmp, X, CurY, W, 'POWER DRAW / OUT',
    Format('%d / %d (%s)', [ABlueprint.PowerDraw, ABlueprint.PowerOutput,
      FormatSignedInt(ABlueprint.GetPowerBalance)]), PwrCol);
  BarRect := MakeRectI(X, CurY, W, 8);
  DrawProgressBar(ABmp, BarRect, PwrRatio, PwrCol, Pal.BgInput, Pal.BorderSubtle, 10);
  Inc(CurY, 13);

  { Thermal Bar }
  if ABlueprint.ThermalCap > 0 then
    ThmRatio := EnsureRange(ABlueprint.ThermalLoad / ABlueprint.ThermalCap, 0.0, 1.0)
  else
    ThmRatio := 1.0;

  if ABlueprint.IsOverheated then
    ThmCol := Pal.AccentCrimson
  else if ThmRatio > 0.80 then
    ThmCol := Pal.AccentAmber
  else
    ThmCol := Pal.AccentCyan;

  CurY := DrawMetricRow(ABmp, X, CurY, W, 'THERMAL LOAD / CAP',
    Format('%d / %d', [ABlueprint.ThermalLoad, ABlueprint.ThermalCap]), ThmCol);
  BarRect := MakeRectI(X, CurY, W, 8);
  DrawProgressBar(ABmp, BarRect, ThmRatio, ThmCol, Pal.BgInput, Pal.BorderSubtle, 10);
  Inc(CurY, 13);

  { Thrust-to-Mass }
  ThrustRatio := ABlueprint.GetThrustToMassRatio;
  if ABlueprint.TotalThrust <= 0.0 then
    ThrCol := Pal.AccentCrimson
  else if ThrustRatio < BP_MIN_THRUST_MASS_RATIO then
    ThrCol := Pal.AccentAmber
  else
    ThrCol := Pal.AccentTeal;

  CurY := DrawMetricRow(ABmp, X, CurY, W, 'THRUST / MASS',
    Format('%.0f / %.0f (%.2f)', [ABlueprint.TotalThrust, ABlueprint.TotalMass, ThrustRatio]),
    ThrCol);
  CurY := DrawMetricRow(ABmp, X, CurY, W, 'SPEED / EVASION',
    Format('%.2fx  //  %.0f%%', [ABlueprint.GetSpeedRating, ABlueprint.Evasion]),
    Pal.TextPrimary);
  Inc(CurY, 6);

  { 3. Survivability & Utility }
  CurY := DrawSectionHeader(ABmp, X, CurY, W, 'HULL & DEFENSES');
  CurY := DrawMetricRow(ABmp, X, CurY, W, 'HULL / ARMOR HP',
    Format('%.0f  /  %.0f', [ABlueprint.HullHP, ABlueprint.ArmorHP]), Pal.AccentEmerald);
  CurY := DrawMetricRow(ABmp, X, CurY, W, 'SHIELD HP (REGEN)',
    Format('%.0f (+%.0f/R)', [ABlueprint.ShieldHP, ABlueprint.ShieldRegen]), Pal.AccentCyan);
  CurY := DrawMetricRow(ABmp, X, CurY, W, 'POINT DEFENSE',
    Format('%.0f PD', [ABlueprint.PDRating]), Pal.AccentTeal);
  CurY := DrawMetricRow(ABmp, X, CurY, W, 'SENSORS / UPLINK',
    Format('RNG %d  //  -%dT LAT', [ABlueprint.SensorRange, ABlueprint.LatencyReduction]),
    Pal.AccentPurple);
  Inc(CurY, 6);

  { 4. Ordnance Profile }
  CurY := DrawSectionHeader(ABmp, X, CurY, W, 'ORDNANCE OUTPUT',
    Format('RNG %d', [ABlueprint.MaxWeaponRange]));
  CurY := DrawMetricRow(ABmp, X, CurY, W, 'KINETIC DPS',
    Format('%.1f', [ABlueprint.KineticDPS]), Pal.AccentCrimson);
  CurY := DrawMetricRow(ABmp, X, CurY, W, 'BEAM DPS',
    Format('%.1f', [ABlueprint.BeamDPS]), Pal.AccentPurple);
  CurY := DrawMetricRow(ABmp, X, CurY, W, 'MISSILE DPS',
    Format('%.1f', [ABlueprint.MissileDPS]), Pal.AccentAmber);

  if ABlueprint.IsOverheated then
    DpsCol := Pal.AccentAmber
  else
    DpsCol := Pal.TextPrimary;

  CurY := DrawMetricRow(ABmp, X, CurY, W, 'TOTAL EFFECTIVE DPS',
    Format('%.1f', [ABlueprint.GetTotalDPS]), DpsCol);
  Inc(CurY, 8);

  { 5. Focused Module Inspector at bottom }
  InspectComp := nil;
  if (AGameState <> nil) then
  begin
    if FSelectedComponentID <> '' then
      InspectComp := FindComponentDefByID(AGameState.Components, FSelectedComponentID)
    else if (FHoveredModuleIndex >= 0) and (FHoveredModuleIndex < ABlueprint.Modules.Count) then
      InspectComp := FindComponentDefByID(AGameState.Components,
        ABlueprint.Modules[FHoveredModuleIndex].ComponentID);
  end;

  SpecRect := MakeRectI(X, CurY, W, Max(0, FTelemetryPanelRect.Bottom - CurY - 10));
  RenderModuleSpecBox(ABmp, InspectComp, SpecRect);

  if AHull = nil then
    Exit;

  DrawScanlines(ABmp, FTelemetryPanelRect, Lay.ScanlineAlpha, 4);
end;

procedure TBlueprintRenderer.Render(ABmp: TBGRABitmap; AGameState: TGameState;
  ABlueprint: TShipBlueprint; const ABounds: TRect);
var
  Pal: TThemePalette;
  Gap, BodyTop, BodyH, LeftW, RightW, CenterW: Integer;
  Player: TFaction;
  Hull: THullDef;
  Validation: TBlueprintValidationResult;
begin
  FBounds := ABounds;
  ClearHitBoxes;

  if ABmp = nil then
    Exit;

  Pal := GameTheme.Palette;
  Gap := 8;

  ABmp.FillRect(ABounds, DarkenColor(Pal.BgPanel, 0.25), dmSet);

  Player := nil;
  Hull := nil;
  if AGameState <> nil then
  begin
    Player := FindFactionByID(AGameState.Factions, AGameState.PlayerFactionID);
    if Player = nil then
      Player := FindPlayerFaction(AGameState.Factions);

    if ABlueprint <> nil then
      Hull := FindHullDefByID(AGameState.Hulls, ABlueprint.HullID);
  end;

  if (AGameState <> nil) and (ABlueprint <> nil) then
    Validation := TBlueprintValidator.Validate(ABlueprint, Hull,
      AGameState.Components, Player)
  else
  begin
    FillChar(Validation, SizeOf(Validation), 0);
    Validation.Summary := 'NO BLUEPRINT LOADED';
  end;

  FTopBarRect := MakeRectI(
    ABounds.Left + Gap,
    ABounds.Top + Gap,
    Max(0, RectWidthI(ABounds) - (Gap * 2)),
    TOP_BAR_HEIGHT
  );

  BodyTop := FTopBarRect.Bottom + Gap;
  BodyH := Max(0, ABounds.Bottom - BodyTop - Gap);

  LeftW := EnsureRange(Round(RectWidthI(ABounds) * 0.24), 230, 300);
  RightW := EnsureRange(Round(RectWidthI(ABounds) * 0.25), 240, 310);
  CenterW := Max(200, RectWidthI(ABounds) - LeftW - RightW - (Gap * 4));

  FPalettePanelRect := MakeRectI(ABounds.Left + Gap, BodyTop, LeftW, BodyH);
  FGridPanelRect := MakeRectI(FPalettePanelRect.Right + Gap, BodyTop, CenterW, BodyH);
  FTelemetryPanelRect := MakeRectI(FGridPanelRect.Right + Gap, BodyTop, RightW, BodyH);

  RenderTopBar(ABmp, AGameState, ABlueprint, Player, Validation);
  RenderComponentPalette(ABmp, AGameState, Player);
  RenderSchematicCanvas(ABmp, AGameState, ABlueprint, Hull, Player, Validation);
  RenderTelemetryPanel(ABmp, AGameState, ABlueprint, Hull, Validation);
end;

function TBlueprintRenderer.ScreenToGrid(AX, AY: Integer;
  out ACol, ARow: Integer): Boolean;
var
  LocalX, LocalY: Integer;
begin
  Result := False;
  ACol := -1;
  ARow := -1;

  if (FCellSize <= 0) or (FGridCols <= 0) or (FGridRows <= 0) then
    Exit;

  LocalX := AX - FGridOriginX;
  LocalY := AY - FGridOriginY;

  if (LocalX < 0) or (LocalY < 0) then
    Exit;

  ACol := LocalX div FCellSize;
  ARow := LocalY div FCellSize;

  if (ACol >= 0) and (ACol < FGridCols) and
     (ARow >= 0) and (ARow < FGridRows) then
    Result := True
  else
  begin
    ACol := -1;
    ARow := -1;
  end;
end;

function TBlueprintRenderer.HitTest(AX, AY: Integer;
  ABlueprint: TShipBlueprint;
  AComponents: TComponentDefList): TBlueprintHitResult;
var
  I, Col, Row: Integer;
  ModItem: TBlueprintModule;
begin
  Result.Kind := bhkNone;
  Result.TargetID := '';
  Result.CategoryFilter := FCategoryFilter;
  Result.GridCol := -1;
  Result.GridRow := -1;
  Result.ModuleIndex := -1;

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
      Result.CategoryFilter := FHitBoxes[I].CategoryFilter;
      Exit;
    end;
  end;

  if PtInRectI(FGridCanvasRect, AX, AY) and ScreenToGrid(AX, AY, Col, Row) then
  begin
    Result.Kind := bhkGridCell;
    Result.GridCol := Col;
    Result.GridRow := Row;

    if (ABlueprint <> nil) and (AComponents <> nil) then
    begin
      ModItem := ABlueprint.FindModuleAt(Col, Row, AComponents);
      if ModItem <> nil then
      begin
        Result.ModuleIndex := ABlueprint.Modules.IndexOf(ModItem);
        Result.TargetID := ModItem.ComponentID;
      end;
    end;
  end;
end;

function TBlueprintRenderer.UpdateHover(AX, AY: Integer;
  ABlueprint: TShipBlueprint; AComponents: TComponentDefList): Boolean;
var
  I, NewHitIdx, NewCol, NewRow, NewModIdx: Integer;
  ModItem: TBlueprintModule;
begin
  NewHitIdx := -1;
  NewCol := -1;
  NewRow := -1;
  NewModIdx := -1;

  if PtInRectI(FBounds, AX, AY) then
  begin
    for I := High(FHitBoxes) downto 0 do
    begin
      if PtInRectI(FHitBoxes[I].Rect, AX, AY) then
      begin
        if not FHitBoxes[I].Disabled then
          NewHitIdx := I;
        Break;
      end;
    end;

    if (NewHitIdx < 0) and PtInRectI(FGridCanvasRect, AX, AY) then
    begin
      if ScreenToGrid(AX, AY, NewCol, NewRow) then
      begin
        if (ABlueprint <> nil) and (AComponents <> nil) then
        begin
          ModItem := ABlueprint.FindModuleAt(NewCol, NewRow, AComponents);
          if ModItem <> nil then
            NewModIdx := ABlueprint.Modules.IndexOf(ModItem);
        end;
      end;
    end;
  end;

  Result :=
    (NewHitIdx <> FHoveredHitIndex) or
    (NewCol <> FHoveredCol) or
    (NewRow <> FHoveredRow) or
    (NewModIdx <> FHoveredModuleIndex);

  FHoveredHitIndex := NewHitIdx;
  FHoveredCol := NewCol;
  FHoveredRow := NewRow;
  FHoveredModuleIndex := NewModIdx;
end;

procedure TBlueprintRenderer.ClearHover;
begin
  FHoveredHitIndex := -1;
  FHoveredCol := -1;
  FHoveredRow := -1;
  FHoveredModuleIndex := -1;
end;

procedure TBlueprintRenderer.SetCategoryFilter(AFilter: TBlueprintCategoryFilter);
begin
  if FCategoryFilter <> AFilter then
  begin
    FCategoryFilter := AFilter;
    FPaletteScrollOffset := 0;
  end;
end;

procedure TBlueprintRenderer.SelectComponent(const AComponentID: string);
begin
  FSelectedComponentID := AComponentID;
end;

procedure TBlueprintRenderer.ClearSelectedComponent;
begin
  FSelectedComponentID := '';
end;

procedure TBlueprintRenderer.ToggleRotation;
begin
  FPlacementRotated := not FPlacementRotated;
end;

procedure TBlueprintRenderer.ScrollPaletteBy(ADeltaPixels: Integer);
begin
  FPaletteScrollOffset := FPaletteScrollOffset + ADeltaPixels;
  ClampPaletteScroll;
end;

procedure TBlueprintRenderer.ScrollPaletteToTop;
begin
  FPaletteScrollOffset := 0;
end;

end.
