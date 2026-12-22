unit uTechRenderer;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, Math,
  BGRABitmap, BGRABitmapTypes,
  uConstants, uTypes, uTheme, uGameState,
  uFaction, uShipBlueprint, uRenderHelpers;

type
  TTechNodeState = (
    tnsLocked,
    tnsAvailable,
    tnsResearching,
    tnsUnlocked
  );

  TTechHitKind = (
    tkhNone,
    tkhBtnClose,
    tkhBranchTab,
    tkhTechNode,
    tkhPrereqLink,
    tkhBtnStartResearch
  );

  TTechHitResult = record
    Kind: TTechHitKind;
    TargetID: string;
    BranchID: string;
  end;

  TTechHitBox = record
    Rect: TRect;
    Kind: TTechHitKind;
    TargetID: string;
    BranchID: string;
    Disabled: Boolean;
  end;

  TTechNodeLayout = record
    Tech: TTechDef;
    Rect: TRect;
    State: TTechNodeState;
    BranchColor: TBGRAPixel;
  end;

  { TTechRenderer }

  TTechRenderer = class
  private
    FBounds: TRect;
    FTopBarRect: TRect;
    FTreePanelRect: TRect;
    FTreeViewport: TRect;
    FInspectorPanelRect: TRect;

    FSelectedTechID: string;
    FBranchFilterID: string;
    FScrollX: Integer;
    FScrollY: Integer;
    FMaxScrollX: Integer;
    FMaxScrollY: Integer;
    FContentWidth: Integer;
    FContentHeight: Integer;
    FAnimationTime: Single;

    FHoveredHitIndex: Integer;
    FHitBoxes: array of TTechHitBox;
    FNodeLayouts: array of TTechNodeLayout;

    procedure ClearHitBoxes;
    procedure RegisterHitBox(const ARect: TRect; AKind: TTechHitKind;
      const ATargetID: string = ''; const ABranchID: string = '';
      ADisabled: Boolean = False; AClipToTree: Boolean = False);
    function IsBoxHovered(AKind: TTechHitKind;
      const ATargetID: string = ''; const ABranchID: string = ''): Boolean;
    procedure ClampScroll;

    function FindTechByID(AGameState: TGameState;
      const ATechID: string): TTechDef;
    function FindBranchByID(AGameState: TGameState;
      const ABranchID: string): TTechBranchDef;
    function FindNodeLayoutIndex(const ATechID: string): Integer;
    function GetBranchColor(AGameState: TGameState;
      const ABranchID: string): TBGRAPixel;
    function EvaluateTechState(AFaction: TFaction;
      ATech: TTechDef): TTechNodeState;
    function EstimateTurnsRemaining(AFaction: TFaction;
      ATech: TTechDef): Integer;
    function ResolveFocusedTech(AGameState: TGameState;
      AFaction: TFaction): TTechDef;

    procedure BuildNodeLayouts(AGameState: TGameState; AFaction: TFaction);
    function DrawSectionHeader(ABmp: TBGRABitmap; AX, AY, AWidth: Integer;
      const ATitle: string; const ARightNote: string = ''): Integer;
    function DrawKeyValueRow(ABmp: TBGRABitmap; AX, AY, AWidth: Integer;
      const ALabel, AValue: string; const AValueColor: TBGRAPixel): Integer;

    procedure RenderTopBar(ABmp: TBGRABitmap; AGameState: TGameState;
      APlayer: TFaction);
    procedure RenderTreePanel(ABmp: TBGRABitmap; AGameState: TGameState;
      APlayer: TFaction; AFocusedTech: TTechDef);
    procedure RenderPrerequisiteConnectors(ABmp: TBGRABitmap;
      AFocusedTech: TTechDef);
    procedure RenderTechNodeCard(ABmp: TBGRABitmap; APlayer: TFaction;
      const ANode: TTechNodeLayout; ASelected, AHovered: Boolean);
    procedure RenderTreeScrollbars(ABmp: TBGRABitmap);
    procedure RenderInspectorPanel(ABmp: TBGRABitmap; AGameState: TGameState;
      APlayer: TFaction; AFocusedTech: TTechDef);
  public
    constructor Create;

    procedure Update(ADeltaSeconds: Single);
    procedure Render(ABmp: TBGRABitmap; AGameState: TGameState;
      const ABounds: TRect);

    function HitTest(AX, AY: Integer): TTechHitResult;
    function UpdateHover(AX, AY: Integer): Boolean;
    procedure ClearHover;

    procedure SelectTech(const ATechID: string);
    procedure SetBranchFilter(const ABranchID: string);
    procedure ScrollBy(ADX, ADY: Integer);
    procedure ResetScroll;

    property Bounds: TRect read FBounds;
    property SelectedTechID: string read FSelectedTechID write SelectTech;
    property BranchFilterID: string read FBranchFilterID write SetBranchFilter;
    property ScrollX: Integer read FScrollX;
    property ScrollY: Integer read FScrollY;
    property MaxScrollX: Integer read FMaxScrollX;
    property MaxScrollY: Integer read FMaxScrollY;
  end;

implementation

const
  TOP_BAR_HEIGHT      = 72;
  PANEL_HEADER_HEIGHT = 28;
  NODE_WIDTH          = 186;
  NODE_HEIGHT         = 82;
  NODE_GAP_X          = 46;
  NODE_GAP_Y          = 24;
  TREE_PAD_X          = 24;
  TREE_PAD_Y          = 34;
  SCROLLBAR_SIZE      = 6;

{ TTechRenderer }

constructor TTechRenderer.Create;
begin
  inherited Create;
  FBounds := MakeRectI(0, 0, 0, 0);
  FTopBarRect := MakeRectI(0, 0, 0, 0);
  FTreePanelRect := MakeRectI(0, 0, 0, 0);
  FTreeViewport := MakeRectI(0, 0, 0, 0);
  FInspectorPanelRect := MakeRectI(0, 0, 0, 0);

  FSelectedTechID := '';
  FBranchFilterID := '';
  FScrollX := 0;
  FScrollY := 0;
  FMaxScrollX := 0;
  FMaxScrollY := 0;
  FContentWidth := 0;
  FContentHeight := 0;
  FAnimationTime := 0.0;

  FHoveredHitIndex := -1;
  SetLength(FHitBoxes, 0);
  SetLength(FNodeLayouts, 0);
end;

procedure TTechRenderer.Update(ADeltaSeconds: Single);
begin
  if ADeltaSeconds > 0.0 then
  begin
    FAnimationTime := FAnimationTime + ADeltaSeconds;
    if FAnimationTime > 10000.0 then
      FAnimationTime := FAnimationTime - 10000.0;
  end;
end;

procedure TTechRenderer.ClearHitBoxes;
begin
  SetLength(FHitBoxes, 0);
end;

procedure TTechRenderer.RegisterHitBox(const ARect: TRect; AKind: TTechHitKind;
  const ATargetID, ABranchID: string; ADisabled: Boolean;
  AClipToTree: Boolean);
var
  FinalRect: TRect;
  Idx: Integer;
begin
  if AKind = tkhNone then
    Exit;

  FinalRect := ARect;
  if AClipToTree then
  begin
    FinalRect.Left := Max(FinalRect.Left, FTreeViewport.Left);
    FinalRect.Top := Max(FinalRect.Top, FTreeViewport.Top);
    FinalRect.Right := Min(FinalRect.Right, FTreeViewport.Right);
    FinalRect.Bottom := Min(FinalRect.Bottom, FTreeViewport.Bottom);
  end;

  if (FinalRect.Right <= FinalRect.Left) or (FinalRect.Bottom <= FinalRect.Top) then
    Exit;

  Idx := Length(FHitBoxes);
  SetLength(FHitBoxes, Idx + 1);
  FHitBoxes[Idx].Rect := FinalRect;
  FHitBoxes[Idx].Kind := AKind;
  FHitBoxes[Idx].TargetID := ATargetID;
  FHitBoxes[Idx].BranchID := ABranchID;
  FHitBoxes[Idx].Disabled := ADisabled;
end;

function TTechRenderer.IsBoxHovered(AKind: TTechHitKind;
  const ATargetID, ABranchID: string): Boolean;
begin
  Result := False;
  if (FHoveredHitIndex < 0) or (FHoveredHitIndex > High(FHitBoxes)) then
    Exit;

  if FHitBoxes[FHoveredHitIndex].Disabled then
    Exit;

  if FHitBoxes[FHoveredHitIndex].Kind <> AKind then
    Exit;

  if AKind = tkhBranchTab then
    Result := SameText(FHitBoxes[FHoveredHitIndex].BranchID, ABranchID)
  else
    Result := FHitBoxes[FHoveredHitIndex].TargetID = ATargetID;
end;

procedure TTechRenderer.ClampScroll;
begin
  if FMaxScrollX < 0 then
    FMaxScrollX := 0;
  if FMaxScrollY < 0 then
    FMaxScrollY := 0;

  if FScrollX < 0 then
    FScrollX := 0
  else if FScrollX > FMaxScrollX then
    FScrollX := FMaxScrollX;

  if FScrollY < 0 then
    FScrollY := 0
  else if FScrollY > FMaxScrollY then
    FScrollY := FMaxScrollY;
end;

function TTechRenderer.FindTechByID(AGameState: TGameState;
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

function TTechRenderer.FindBranchByID(AGameState: TGameState;
  const ABranchID: string): TTechBranchDef;
var
  I: Integer;
begin
  Result := nil;
  if (AGameState = nil) or (ABranchID = '') then
    Exit;
  for I := 0 to AGameState.TechBranches.Count - 1 do
    if SameText(AGameState.TechBranches[I].ID, ABranchID) then
      Exit(AGameState.TechBranches[I]);
end;

function TTechRenderer.FindNodeLayoutIndex(const ATechID: string): Integer;
var
  I: Integer;
begin
  Result := -1;
  if ATechID = '' then
    Exit;
  for I := 0 to High(FNodeLayouts) do
    if (FNodeLayouts[I].Tech <> nil) and (FNodeLayouts[I].Tech.ID = ATechID) then
      Exit(I);
end;

function TTechRenderer.GetBranchColor(AGameState: TGameState;
  const ABranchID: string): TBGRAPixel;
var
  Pal: TThemePalette;
  Branch: TTechBranchDef;
begin
  Pal := GameTheme.Palette;
  Branch := FindBranchByID(AGameState, ABranchID);
  if Branch <> nil then
    Exit(HexToBGRA(Branch.ColorHex, Pal.AccentCyan));

  if SameText(ABranchID, 'Weapons') then
    Result := Pal.AccentCrimson
  else if SameText(ABranchID, 'Hulls') then
    Result := Pal.AccentEmerald
  else if SameText(ABranchID, 'Subspace') then
    Result := Pal.AccentCyan
  else if SameText(ABranchID, 'Systems') then
    Result := Pal.AccentPurple
  else
    Result := Pal.AccentCyan;
end;

function TTechRenderer.EvaluateTechState(AFaction: TFaction;
  ATech: TTechDef): TTechNodeState;
var
  I: Integer;
begin
  if (AFaction = nil) or (ATech = nil) then
    Exit(tnsLocked);

  if AFaction.HasUnlockedTech(ATech.ID) then
    Exit(tnsUnlocked);

  if SameText(AFaction.ActiveTechID, ATech.ID) then
    Exit(tnsResearching);

  for I := 0 to ATech.Prerequisites.Count - 1 do
    if not AFaction.HasUnlockedTech(ATech.Prerequisites[I]) then
      Exit(tnsLocked);

  Result := tnsAvailable;
end;

function TTechRenderer.EstimateTurnsRemaining(AFaction: TFaction;
  ATech: TTechDef): Integer;
var
  Prog, Rem, Rate: Double;
begin
  Result := 0;
  if (AFaction = nil) or (ATech = nil) then
    Exit;

  if AFaction.HasUnlockedTech(ATech.ID) then
    Exit(0);

  Prog := AFaction.GetTechProgress(ATech.ID);
  Rem := Max(0.0, ATech.ResearchCost - Prog);
  if Rem <= 0.0 then
    Exit(1);

  Rate := AFaction.NetResearchPerTurn;
  if Rate <= 0.0 then
    Exit(999);

  Result := Max(1, Ceil(Rem / Rate));
end;

function TTechRenderer.ResolveFocusedTech(AGameState: TGameState;
  AFaction: TFaction): TTechDef;
var
  I: Integer;
  Tech: TTechDef;
begin
  Result := nil;
  if AGameState = nil then
    Exit;

  if FSelectedTechID <> '' then
  begin
    Result := FindTechByID(AGameState, FSelectedTechID);
    if Result <> nil then
      Exit;
  end;

  if (AFaction <> nil) and (AFaction.ActiveTechID <> '') then
  begin
    Result := FindTechByID(AGameState, AFaction.ActiveTechID);
    if Result <> nil then
      Exit;
  end;

  for I := 0 to AGameState.Technologies.Count - 1 do
  begin
    Tech := AGameState.Technologies[I];
    if EvaluateTechState(AFaction, Tech) = tnsAvailable then
      Exit(Tech);
  end;

  if AGameState.Technologies.Count > 0 then
    Result := AGameState.Technologies[0];
end;

procedure TTechRenderer.BuildNodeLayouts(AGameState: TGameState;
  AFaction: TFaction);
var
  I, Count, MaxCol, MaxRow, ColIdx, RowIdx, NodeX, NodeY: Integer;
  Tech: TTechDef;
  RowMap: array of Integer;
  DistinctRow, R: Integer;
  Found: Boolean;
begin
  SetLength(FNodeLayouts, 0);
  FContentWidth := 0;
  FContentHeight := 0;

  if AGameState = nil then
    Exit;

  Count := 0;
  MaxCol := 1;
  MaxRow := 1;
  SetLength(RowMap, 0);

  { Collect filtered techs and remap rows when filtered to a single branch }
  for I := 0 to AGameState.Technologies.Count - 1 do
  begin
    Tech := AGameState.Technologies[I];
    if (FBranchFilterID <> '') and (not SameText(Tech.Branch, FBranchFilterID)) then
      Continue;

    Inc(Count);
    ColIdx := Max(1, Tech.GridCol);
    if ColIdx > MaxCol then
      MaxCol := ColIdx;

    RowIdx := Max(1, Tech.GridRow);
    if FBranchFilterID = '' then
    begin
      if RowIdx > MaxRow then
        MaxRow := RowIdx;
    end
    else
    begin
      Found := False;
      for R := 0 to High(RowMap) do
        if RowMap[R] = RowIdx then
        begin
          Found := True;
          Break;
        end;
      if not Found then
      begin
        SetLength(RowMap, Length(RowMap) + 1);
        RowMap[High(RowMap)] := RowIdx;
      end;
    end;
  end;

  if Count = 0 then
    Exit;

  if FBranchFilterID <> '' then
  begin
    { Sort distinct rows ascending }
    for I := 0 to High(RowMap) - 1 do
      for R := I + 1 to High(RowMap) do
        if RowMap[R] < RowMap[I] then
        begin
          DistinctRow := RowMap[I];
          RowMap[I] := RowMap[R];
          RowMap[R] := DistinctRow;
        end;
    MaxRow := Max(1, Length(RowMap));
  end;

  FContentWidth := (TREE_PAD_X * 2) + (MaxCol * NODE_WIDTH) + ((MaxCol - 1) * NODE_GAP_X);
  FContentHeight := (TREE_PAD_Y * 2) + (MaxRow * NODE_HEIGHT) + ((MaxRow - 1) * NODE_GAP_Y);

  FMaxScrollX := Max(0, FContentWidth - RectWidthI(FTreeViewport) + SCROLLBAR_SIZE + 4);
  FMaxScrollY := Max(0, FContentHeight - RectHeightI(FTreeViewport) + SCROLLBAR_SIZE + 4);
  ClampScroll;

  SetLength(FNodeLayouts, Count);
  Count := 0;

  for I := 0 to AGameState.Technologies.Count - 1 do
  begin
    Tech := AGameState.Technologies[I];
    if (FBranchFilterID <> '') and (not SameText(Tech.Branch, FBranchFilterID)) then
      Continue;

    ColIdx := Max(1, Tech.GridCol) - 1;
    if FBranchFilterID = '' then
      RowIdx := Max(1, Tech.GridRow) - 1
    else
    begin
      RowIdx := 0;
      for R := 0 to High(RowMap) do
        if RowMap[R] = Max(1, Tech.GridRow) then
        begin
          RowIdx := R;
          Break;
        end;
    end;

    NodeX := FTreeViewport.Left + TREE_PAD_X + (ColIdx * (NODE_WIDTH + NODE_GAP_X)) - FScrollX;
    NodeY := FTreeViewport.Top + TREE_PAD_Y + (RowIdx * (NODE_HEIGHT + NODE_GAP_Y)) - FScrollY;

    FNodeLayouts[Count].Tech := Tech;
    FNodeLayouts[Count].Rect := MakeRectI(NodeX, NodeY, NODE_WIDTH, NODE_HEIGHT);
    FNodeLayouts[Count].State := EvaluateTechState(AFaction, Tech);
    FNodeLayouts[Count].BranchColor := GetBranchColor(AGameState, Tech.Branch);
    Inc(Count);
  end;
end;

function TTechRenderer.DrawSectionHeader(ABmp: TBGRABitmap;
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

function TTechRenderer.DrawKeyValueRow(ABmp: TBGRABitmap;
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

  Result := AY + 16;
end;

procedure TTechRenderer.RenderTopBar(ABmp: TBGRABitmap;
  AGameState: TGameState; APlayer: TFaction);
var
  Pal: TThemePalette;
  Typo: TThemeTypography;
  Row1Y, Row2Y, CurX, BtnW, I, UnlockedCnt, TotalCnt, TurnsLeft: Integer;
  BtnRect, CloseRect: TRect;
  Branch: TTechBranchDef;
  ActiveTech: TTechDef;
  BranchCol, AccentCol: TBGRAPixel;
  IsActive: Boolean;
  ActiveStr, CapStr: string;
begin
  Pal := GameTheme.Palette;
  Typo := GameTheme.Typography;

  DrawTacticalPanel(ABmp, FTopBarRect, '', True, '', 0);

  Row1Y := FTopBarRect.Top + 8;
  Row2Y := FTopBarRect.Top + 40;

  { Row 1 Left: Title }
  ApplyConsoleFont(ABmp, Typo.SizeTitle - 2, True, True);
  DrawTextLeft(ABmp, FTopBarRect.Left + 14, Row1Y, 'TECHNOLOGY MATRIX', Pal.AccentCyan);

  { Row 1 Center: Active Research Telemetry }
  UnlockedCnt := 0;
  TotalCnt := 0;
  ActiveTech := nil;
  if AGameState <> nil then
    TotalCnt := AGameState.Technologies.Count;
  if APlayer <> nil then
  begin
    UnlockedCnt := APlayer.GetUnlockedTechCount;
    ActiveTech := FindTechByID(AGameState, APlayer.ActiveTechID);
  end;

  ApplyConsoleFont(ABmp, Typo.SizeSmall, True, False);
  if ActiveTech <> nil then
  begin
    TurnsLeft := EstimateTurnsRemaining(APlayer, ActiveTech);
    if TurnsLeft >= 999 then
      ActiveStr := Format('ACTIVE: [%s] %s (STALLED)', [ActiveTech.Code, UpperCase(ActiveTech.Name)])
    else
      ActiveStr := Format('ACTIVE: [%s] %s (ETA %dT)',
        [ActiveTech.Code, UpperCase(ActiveTech.Name), TurnsLeft]);
    DrawTextTruncated(ABmp, FTopBarRect.Left + 250, Row1Y + 4,
      Max(120, RectWidthI(FTopBarRect) - 540), ActiveStr, Pal.AccentPurple);
  end
  else
  begin
    DrawTextLeft(ABmp, FTopBarRect.Left + 250, Row1Y + 4,
      'ACTIVE PROJECT: NONE // SELECT A NODE TO BEGIN', Pal.AccentAmber);
  end;

  { Row 1 Right Telemetry + Close Button }
  ApplyConsoleFont(ABmp, Typo.SizeMicro, True, False);
  if APlayer <> nil then
    DrawTextRight(
      ABmp,
      FTopBarRect.Right - 110,
      Row1Y + 6,
      Format('OUTPUT +%.0f/T  //  UNLOCKED %d/%d',
        [APlayer.NetResearchPerTurn, UnlockedCnt, TotalCnt]),
      Pal.AccentCyan
    );

  CloseRect := MakeRectI(FTopBarRect.Right - 96, Row1Y, 84, 26);
  DrawTacticalButton(
    ABmp,
    CloseRect,
    'CLOSE [ESC]',
    Pal.TextSecondary,
    IsBoxHovered(tkhBtnClose),
    False,
    False
  );
  RegisterHitBox(CloseRect, tkhBtnClose);

  { Row 2: Branch Filter Tabs }
  DrawHorizontalDivider(ABmp, FTopBarRect.Left + 10, FTopBarRect.Right - 10,
    Row2Y - 5, Pal.BorderSubtle, False);

  ApplyConsoleFont(ABmp, Typo.SizeMicro, True, False);
  DrawTextLeft(ABmp, FTopBarRect.Left + 14, Row2Y + 6, 'BRANCH FILTER:', Pal.TextMuted);

  CurX := FTopBarRect.Left + 124;

  { ALL BRANCHES tab }
  BtnRect := MakeRectI(CurX, Row2Y, 96, 24);
  IsActive := (FBranchFilterID = '');
  if IsActive then
    AccentCol := Pal.AccentCyan
  else
    AccentCol := Pal.TextSecondary;
  DrawTacticalButton(
    ABmp,
    BtnRect,
    'ALL MATRIX',
    AccentCol,
    IsBoxHovered(tkhBranchTab, '', ''),
    IsActive,
    False
  );
  RegisterHitBox(BtnRect, tkhBranchTab, '', '');
  Inc(CurX, 102);

  if AGameState <> nil then
  begin
    for I := 0 to AGameState.TechBranches.Count - 1 do
    begin
      Branch := AGameState.TechBranches[I];
      CapStr := UpperCase(Branch.Name);
      BtnW := EnsureRange(ABmp.TextSize(CapStr).cx + 22, 96, 176);
      if CurX + BtnW > FTopBarRect.Right - 14 then
        Break;

      BranchCol := HexToBGRA(Branch.ColorHex, Pal.AccentCyan);
      IsActive := SameText(FBranchFilterID, Branch.ID);
      if IsActive then
        AccentCol := BranchCol
      else
        AccentCol := WithAlpha(BranchCol, 180);

      BtnRect := MakeRectI(CurX, Row2Y, BtnW, 24);
      DrawTacticalButton(
        ABmp,
        BtnRect,
        TruncateTextToWidth(ABmp, CapStr, BtnW - 10),
        AccentCol,
        IsBoxHovered(tkhBranchTab, '', Branch.ID),
        IsActive,
        False
      );
      RegisterHitBox(BtnRect, tkhBranchTab, '', Branch.ID);
      Inc(CurX, BtnW + 6);
    end;
  end;
end;

procedure TTechRenderer.RenderPrerequisiteConnectors(ABmp: TBGRABitmap;
  AFocusedTech: TTechDef);
var
  Pal: TThemePalette;
  I, P, PreIdx: Integer;
  Node, PreNode: TTechNodeLayout;
  X1, Y1, X2, Y2, MidX: Single;
  LineCol: TBGRAPixel;
  IsHighlighted: Boolean;
  LineW: Single;
begin
  if ABmp = nil then
    Exit;

  Pal := GameTheme.Palette;

  for I := 0 to High(FNodeLayouts) do
  begin
    Node := FNodeLayouts[I];
    if Node.Tech = nil then
      Continue;

    for P := 0 to Node.Tech.Prerequisites.Count - 1 do
    begin
      PreIdx := FindNodeLayoutIndex(Node.Tech.Prerequisites[P]);
      if PreIdx < 0 then
        Continue;

      PreNode := FNodeLayouts[PreIdx];

      X1 := PreNode.Rect.Right;
      Y1 := (PreNode.Rect.Top + PreNode.Rect.Bottom) * 0.5;
      X2 := Node.Rect.Left;
      Y2 := (Node.Rect.Top + Node.Rect.Bottom) * 0.5;
      MidX := X1 + ((X2 - X1) * 0.5);

      IsHighlighted :=
        (AFocusedTech <> nil) and
        ((AFocusedTech.ID = Node.Tech.ID) or (AFocusedTech.ID = PreNode.Tech.ID));

      if (Node.State = tnsUnlocked) and (PreNode.State = tnsUnlocked) then
        LineCol := WithAlpha(Pal.AccentEmerald, 210)
      else if (Node.State = tnsResearching) then
        LineCol := Pal.AccentPurple
      else if (PreNode.State = tnsUnlocked) and (Node.State = tnsAvailable) then
        LineCol := WithAlpha(Pal.AccentCyan, 200)
      else
        LineCol := WithAlpha(Pal.BorderDefault, 160);

      if IsHighlighted then
      begin
        LineCol := LightenColor(LineCol, 0.25);
        LineW := 2.2;
      end
      else
        LineW := 1.4;

      { Orthogonal 3-segment schematic link }
      ABmp.DrawLineAntialias(X1, Y1, MidX, Y1, LineCol, LineW);
      ABmp.DrawLineAntialias(MidX, Y1, MidX, Y2, LineCol, LineW);
      DrawVectorArrow(ABmp, MidX, Y2, X2 - 1.0, Y2, LineCol, False, 6.0);
    end;
  end;
end;

procedure TTechRenderer.RenderTechNodeCard(ABmp: TBGRABitmap;
  APlayer: TFaction; const ANode: TTechNodeLayout;
  ASelected, AHovered: Boolean);
var
  Pal: TThemePalette;
  Typo: TThemeTypography;
  R, BarRect: TRect;
  CardBg, CardBorder, StripCol, TitleCol, BadgeBg, BadgeBorder, BadgeText: TBGRAPixel;
  StatusStr, CostStr: string;
  Prog, Ratio: Double;
  TurnsLeft, InnerL, InnerR: Integer;
  PulseVal: Single;
begin
  if (ABmp = nil) or (ANode.Tech = nil) then
    Exit;

  Pal := GameTheme.Palette;
  Typo := GameTheme.Typography;
  R := ANode.Rect;

  case ANode.State of
    tnsUnlocked:
      begin
        CardBg := BlendColor(Pal.BgCard, Pal.AccentEmerald, 0.14);
        CardBorder := WithAlpha(Pal.AccentEmerald, 210);
        StripCol := Pal.AccentEmerald;
        TitleCol := Pal.TextPrimary;
        BadgeBg := Pal.StatusSuccessBg;
        BadgeBorder := Pal.AccentEmerald;
        BadgeText := Pal.StatusSuccessText;
        StatusStr := 'UNLOCKED';
      end;
    tnsResearching:
      begin
        PulseVal := 0.14 + (0.08 * (0.5 + 0.5 * Sin(FAnimationTime * 4.5)));
        CardBg := BlendColor(Pal.BgCard, Pal.AccentPurple, PulseVal);
        CardBorder := Pal.AccentPurple;
        StripCol := Pal.AccentPurple;
        TitleCol := Pal.TextPrimary;
        BadgeBg := DarkenColor(Pal.AccentPurple, 0.70);
        BadgeBorder := Pal.AccentPurple;
        BadgeText := LightenColor(Pal.AccentPurple, 0.25);
        StatusStr := 'ACTIVE';
      end;
    tnsAvailable:
      begin
        CardBg := Pal.BgCard;
        CardBorder := WithAlpha(ANode.BranchColor, 195);
        StripCol := ANode.BranchColor;
        TitleCol := Pal.TextPrimary;
        BadgeBg := Pal.StatusInfoBg;
        BadgeBorder := Pal.AccentCyan;
        BadgeText := Pal.StatusInfoText;
        StatusStr := 'READY';
      end;
  else
    begin
      CardBg := DarkenColor(Pal.BgCard, 0.28);
      CardBorder := Pal.BorderSubtle;
      StripCol := WithAlpha(ANode.BranchColor, 90);
      TitleCol := Pal.TextMuted;
      BadgeBg := Pal.BgInput;
      BadgeBorder := Pal.BorderSubtle;
      BadgeText := Pal.TextMuted;
      StatusStr := 'LOCKED';
    end;
  end;

  DrawTacticalCard(ABmp, R, CardBg, CardBorder, StripCol, ASelected, AHovered);

  InnerL := R.Left + 10;
  InnerR := R.Right - 8;

  { Row 1: Code + Tier + Status Badge }
  ApplyConsoleFont(ABmp, Typo.SizeMicro, True, False);
  DrawTextLeft(ABmp, InnerL, R.Top + 7,
    Format('%s // T%d', [UpperCase(ANode.Tech.Code), ANode.Tech.Tier]),
    ANode.BranchColor);

  DrawStatusBadge(
    ABmp,
    InnerR - 62,
    R.Top + 5,
    StatusStr,
    BadgeBg,
    BadgeBorder,
    BadgeText,
    16
  );

  { Row 2: Tech Name }
  ApplyConsoleFont(ABmp, Typo.SizeSmall, True, False);
  DrawTextTruncated(ABmp, InnerL, R.Top + 26, InnerR - InnerL,
    UpperCase(ANode.Tech.Name), TitleCol);

  { Row 3: Progress / Cost Footer }
  Prog := 0.0;
  if APlayer <> nil then
    Prog := APlayer.GetTechProgress(ANode.Tech.ID);

  if ANode.Tech.ResearchCost > 0.0 then
    Ratio := EnsureRange(Prog / ANode.Tech.ResearchCost, 0.0, 1.0)
  else
    Ratio := 1.0;

  if ANode.State = tnsUnlocked then
    Ratio := 1.0;

  ApplyConsoleFont(ABmp, Typo.SizeMicro, False, False);
  if ANode.State = tnsUnlocked then
    CostStr := 'DEPLOYED IN NETWORK'
  else
  begin
    TurnsLeft := EstimateTurnsRemaining(APlayer, ANode.Tech);
    if TurnsLeft >= 999 then
      CostStr := Format('%.0f / %.0f RES', [Prog, ANode.Tech.ResearchCost])
    else
      CostStr := Format('%.0f/%.0f RES  (~%dT)', [Prog, ANode.Tech.ResearchCost, TurnsLeft]);
  end;
  DrawTextTruncated(ABmp, InnerL, R.Top + 47, InnerR - InnerL, CostStr, Pal.TextSecondary);

  BarRect := MakeRectI(InnerL, R.Bottom - 15, InnerR - InnerL, 7);
  if ANode.State = tnsUnlocked then
    DrawProgressBar(ABmp, BarRect, 1.0, Pal.AccentEmerald, Pal.BgInput, Pal.BorderSubtle, 8)
  else if ANode.State = tnsResearching then
    DrawProgressBar(ABmp, BarRect, Ratio, Pal.AccentPurple, Pal.BgInput, Pal.BorderSubtle, 8)
  else if Ratio > 0.0 then
    DrawProgressBar(ABmp, BarRect, Ratio, Pal.AccentCyan, Pal.BgInput, Pal.BorderSubtle, 8)
  else
    DrawProgressBar(ABmp, BarRect, 0.0, ANode.BranchColor, Pal.BgInput, Pal.BorderSubtle, 8);
end;

procedure TTechRenderer.RenderTreeScrollbars(ABmp: TBGRABitmap);
var
  Pal: TThemePalette;
  TrackRect, ThumbRect: TRect;
  TrackLen, ThumbLen, ThumbPos: Integer;
  Ratio: Double;
begin
  if ABmp = nil then
    Exit;

  Pal := GameTheme.Palette;

  if (FMaxScrollX > 0) and (FContentWidth > 0) then
  begin
    TrackRect := MakeRectI(
      FTreeViewport.Left,
      FTreeViewport.Bottom - SCROLLBAR_SIZE,
      Max(0, RectWidthI(FTreeViewport) - SCROLLBAR_SIZE - 2),
      SCROLLBAR_SIZE
    );
    TrackLen := RectWidthI(TrackRect);
    if TrackLen > 16 then
    begin
      ABmp.FillRect(TrackRect, Pal.BgInput, dmDrawWithTransparency);
      ThumbLen := EnsureRange(Round(TrackLen * (RectWidthI(FTreeViewport) / FContentWidth)), 24, TrackLen);
      Ratio := FScrollX / FMaxScrollX;
      ThumbPos := TrackRect.Left + Round((TrackLen - ThumbLen) * Ratio);
      ThumbRect := MakeRectI(ThumbPos, TrackRect.Top + 1, ThumbLen, Max(2, SCROLLBAR_SIZE - 2));
      ABmp.FillRect(ThumbRect, WithAlpha(Pal.AccentCyan, 175), dmDrawWithTransparency);
    end;
  end;

  if (FMaxScrollY > 0) and (FContentHeight > 0) then
  begin
    TrackRect := MakeRectI(
      FTreeViewport.Right - SCROLLBAR_SIZE,
      FTreeViewport.Top,
      SCROLLBAR_SIZE,
      Max(0, RectHeightI(FTreeViewport) - SCROLLBAR_SIZE - 2)
    );
    TrackLen := RectHeightI(TrackRect);
    if TrackLen > 16 then
    begin
      ABmp.FillRect(TrackRect, Pal.BgInput, dmDrawWithTransparency);
      ThumbLen := EnsureRange(Round(TrackLen * (RectHeightI(FTreeViewport) / FContentHeight)), 24, TrackLen);
      Ratio := FScrollY / FMaxScrollY;
      ThumbPos := TrackRect.Top + Round((TrackLen - ThumbLen) * Ratio);
      ThumbRect := MakeRectI(TrackRect.Left + 1, ThumbPos, Max(2, SCROLLBAR_SIZE - 2), ThumbLen);
      ABmp.FillRect(ThumbRect, WithAlpha(Pal.AccentCyan, 175), dmDrawWithTransparency);
    end;
  end;
end;

procedure TTechRenderer.RenderTreePanel(ABmp: TBGRABitmap;
  AGameState: TGameState; APlayer: TFaction; AFocusedTech: TTechDef);
var
  Pal: TThemePalette;
  Typo: TThemeTypography;
  Lay: TThemeLayout;
  HeaderRight: string;
  GridCol, X, Y, StepPx, I, MaxTierCol, TierCenterX, DivX: Integer;
  GridLineCol: TBGRAPixel;
  PrevClip: TRect;
  IsSel, IsHov: Boolean;
begin
  Pal := GameTheme.Palette;
  Typo := GameTheme.Typography;
  Lay := GameTheme.Layout;

  if FBranchFilterID <> '' then
    HeaderRight := 'BRANCH: ' + UpperCase(FBranchFilterID)
  else
    HeaderRight := Format('%d TECHNOLOGIES', [Length(FNodeLayouts)]);

  DrawTacticalPanel(
    ABmp,
    FTreePanelRect,
    'RESEARCH PROGRESSION TREE',
    True,
    HeaderRight,
    PANEL_HEADER_HEIGHT
  );

  FTreeViewport := MakeRectI(
    FTreePanelRect.Left + 8,
    FTreePanelRect.Top + PANEL_HEADER_HEIGHT + 8,
    Max(0, RectWidthI(FTreePanelRect) - 16),
    Max(0, RectHeightI(FTreePanelRect) - PANEL_HEADER_HEIGHT - 16)
  );

  BuildNodeLayouts(AGameState, APlayer);

  { CAD Blueprint Background }
  ABmp.FillRect(FTreeViewport, DarkenColor(Pal.BgInput, 0.14), dmSet);

  PrevClip := ABmp.ClipRect;
  ABmp.ClipRect := FTreeViewport;
  try
    GridLineCol := WithAlpha(Pal.AccentCyan, 16);
    StepPx := 28;

    X := FTreeViewport.Left + StepPx - (FScrollX mod StepPx);
    while X < FTreeViewport.Right do
    begin
      ABmp.DrawVertLine(X, FTreeViewport.Top, FTreeViewport.Bottom - 1, GridLineCol);
      Inc(X, StepPx);
    end;

    Y := FTreeViewport.Top + StepPx - (FScrollY mod StepPx);
    while Y < FTreeViewport.Bottom do
    begin
      ABmp.DrawHorizLine(FTreeViewport.Left, Y, FTreeViewport.Right - 1, GridLineCol);
      Inc(Y, StepPx);
    end;

    if Length(FNodeLayouts) = 0 then
    begin
      ApplyConsoleFont(ABmp, Typo.SizeSubtitle, True, False);
      DrawTextCenterRect(ABmp, FTreeViewport, 'NO TECHNOLOGIES IN SELECTED BRANCH', Pal.TextMuted);
    end
    else
    begin
      { Tier Column Headers & Dividers }
      MaxTierCol := 1;
      for I := 0 to High(FNodeLayouts) do
        if FNodeLayouts[I].Tech.GridCol > MaxTierCol then
          MaxTierCol := FNodeLayouts[I].Tech.GridCol;

      ApplyConsoleFont(ABmp, Typo.SizeMicro, True, False);
      for GridCol := 1 to MaxTierCol do
      begin
        TierCenterX := FTreeViewport.Left + TREE_PAD_X +
          ((GridCol - 1) * (NODE_WIDTH + NODE_GAP_X)) + (NODE_WIDTH div 2) - FScrollX;
        DrawTextCenter(
          ABmp,
          TierCenterX,
          FTreeViewport.Top + 10,
          Format('TIER 0%d', [GridCol]),
          WithAlpha(Pal.AccentCyan, 155)
        );

        if GridCol < MaxTierCol then
        begin
          DivX := FTreeViewport.Left + TREE_PAD_X +
            (GridCol * NODE_WIDTH) + ((GridCol - 1) * NODE_GAP_X) + (NODE_GAP_X div 2) - FScrollX;
          DrawDashedLine(
            ABmp,
            DivX,
            FTreeViewport.Top + 24,
            DivX,
            FTreeViewport.Bottom - 10,
            WithAlpha(Pal.BorderSubtle, 110),
            5.0,
            6.0,
            1.0
          );
        end;
      end;

      { Prerequisite Arrows (behind cards) }
      RenderPrerequisiteConnectors(ABmp, AFocusedTech);

      { Tech Node Cards }
      for I := 0 to High(FNodeLayouts) do
      begin
        if (FNodeLayouts[I].Rect.Right < FTreeViewport.Left) or
           (FNodeLayouts[I].Rect.Left > FTreeViewport.Right) or
           (FNodeLayouts[I].Rect.Bottom < FTreeViewport.Top) or
           (FNodeLayouts[I].Rect.Top > FTreeViewport.Bottom) then
          Continue;

        IsSel := (AFocusedTech <> nil) and (AFocusedTech.ID = FNodeLayouts[I].Tech.ID);
        IsHov := IsBoxHovered(tkhTechNode, FNodeLayouts[I].Tech.ID);

        RenderTechNodeCard(ABmp, APlayer, FNodeLayouts[I], IsSel, IsHov);
        RegisterHitBox(FNodeLayouts[I].Rect, tkhTechNode,
          FNodeLayouts[I].Tech.ID, '', False, True);
      end;
    end;
  finally
    ABmp.ClipRect := PrevClip;
  end;

  ABmp.Rectangle(FTreeViewport.Left, FTreeViewport.Top,
    FTreeViewport.Right, FTreeViewport.Bottom, Pal.BorderSubtle, dmDrawWithTransparency);

  RenderTreeScrollbars(ABmp);
  DrawScanlines(ABmp, FTreePanelRect, Lay.ScanlineAlpha, 4);
end;

procedure TTechRenderer.RenderInspectorPanel(ABmp: TBGRABitmap;
  AGameState: TGameState; APlayer: TFaction; AFocusedTech: TTechDef);
var
  Pal: TThemePalette;
  Typo: TThemeTypography;
  Lay: TThemeLayout;
  X, W, CurY, BadgeX, BadgeW, I, TurnsLeft, UnlocksCount: Integer;
  NodeState: TTechNodeState;
  BranchCol, StBg, StBorder, StText, BtnAccent: TBGRAPixel;
  StatusStr, EtaStr, BtnCaption, BtnSub: string;
  CardRect, DescRect, BarRect, PreRect, BtnRect: TRect;
  Prog, Rem, Ratio: Double;
  PreTech: TTechDef;
  HullDef: THullDef;
  CompDef: TComponentDef;
  PreMet, BtnDisabled: Boolean;
begin
  Pal := GameTheme.Palette;
  Typo := GameTheme.Typography;
  Lay := GameTheme.Layout;

  if AFocusedTech <> nil then
    StatusStr := Format('%s // TIER %d', [UpperCase(AFocusedTech.Code), AFocusedTech.Tier])
  else
    StatusStr := 'STANDBY';

  DrawTacticalPanel(
    ABmp,
    FInspectorPanelRect,
    'SPECIFICATION BRIEFING',
    AFocusedTech <> nil,
    StatusStr,
    PANEL_HEADER_HEIGHT
  );

  if AFocusedTech = nil then
  begin
    ApplyConsoleFont(ABmp, Typo.SizeSmall, False, False);
    DrawTextCenterRect(ABmp, FInspectorPanelRect, 'SELECT A TECHNOLOGY NODE', Pal.TextMuted);
    DrawScanlines(ABmp, FInspectorPanelRect, Lay.ScanlineAlpha, 4);
    Exit;
  end;

  X := FInspectorPanelRect.Left + 10;
  W := Max(80, RectWidthI(FInspectorPanelRect) - 20);
  CurY := FInspectorPanelRect.Top + PANEL_HEADER_HEIGHT + 10;

  NodeState := EvaluateTechState(APlayer, AFocusedTech);
  BranchCol := GetBranchColor(AGameState, AFocusedTech.Branch);

  case NodeState of
    tnsUnlocked:
      begin
        StBg := Pal.StatusSuccessBg;
        StBorder := Pal.AccentEmerald;
        StText := Pal.StatusSuccessText;
        StatusStr := 'UNLOCKED';
      end;
    tnsResearching:
      begin
        StBg := DarkenColor(Pal.AccentPurple, 0.70);
        StBorder := Pal.AccentPurple;
        StText := LightenColor(Pal.AccentPurple, 0.25);
        StatusStr := 'RESEARCHING';
      end;
    tnsAvailable:
      begin
        StBg := Pal.StatusInfoBg;
        StBorder := Pal.AccentCyan;
        StText := Pal.StatusInfoText;
        StatusStr := 'AVAILABLE';
      end;
  else
    begin
      StBg := Pal.StatusCriticalBg;
      StBorder := Pal.AccentCrimson;
      StText := Pal.StatusCriticalText;
      StatusStr := 'LOCKED';
    end;
  end;

  { 1. Overview Card }
  CardRect := MakeRectI(X, CurY, W, 114);
  DrawTacticalCard(ABmp, CardRect, Pal.BgCard, Pal.BorderDefault, BranchCol, False, False);

  BadgeX := X + 10;
  BadgeW := DrawStatusBadge(ABmp, BadgeX, CurY + 8, StatusStr,
    StBg, StBorder, StText, 17);
  Inc(BadgeX, BadgeW + 6);
  DrawStatusBadge(ABmp, BadgeX, CurY + 8, UpperCase(AFocusedTech.Branch),
    DarkenColor(BranchCol, 0.72), BranchCol, LightenColor(BranchCol, 0.20), 17);

  ApplyConsoleFont(ABmp, Typo.SizeSection, True, False);
  DrawTextTruncated(ABmp, X + 10, CurY + 31, W - 18,
    UpperCase(AFocusedTech.Name), Pal.TextPrimary);

  DescRect := MakeRectI(X + 10, CurY + 54, W - 18, 54);
  ApplyConsoleFont(ABmp, Typo.SizeMicro, False, False);
  DrawTextWrapped(ABmp, DescRect, AFocusedTech.Description, Pal.TextSecondary, 3, 4);

  CurY := CardRect.Bottom + 10;

  { 2. Progress Telemetry }
  CurY := DrawSectionHeader(ABmp, X, CurY, W, 'RESEARCH TELEMETRY',
    Format('COST %.0f', [AFocusedTech.ResearchCost]));

  Prog := 0.0;
  if APlayer <> nil then
    Prog := APlayer.GetTechProgress(AFocusedTech.ID);
  if NodeState = tnsUnlocked then
    Prog := AFocusedTech.ResearchCost;

  Rem := Max(0.0, AFocusedTech.ResearchCost - Prog);
  if AFocusedTech.ResearchCost > 0.0 then
    Ratio := EnsureRange(Prog / AFocusedTech.ResearchCost, 0.0, 1.0)
  else
    Ratio := 1.0;

  TurnsLeft := EstimateTurnsRemaining(APlayer, AFocusedTech);
  if NodeState = tnsUnlocked then
    EtaStr := 'COMPLETE'
  else if TurnsLeft >= 999 then
    EtaStr := 'NO LAB OUTPUT'
  else
    EtaStr := Format('%d TURNS', [TurnsLeft]);

  CurY := DrawKeyValueRow(ABmp, X, CurY, W, 'ACCUMULATED',
    Format('%.0f / %.0f PTS', [Prog, AFocusedTech.ResearchCost]), Pal.TextPrimary);
  CurY := DrawKeyValueRow(ABmp, X, CurY, W, 'REMAINING',
    Format('%.0f PTS', [Rem]), Pal.AccentCyan);
  CurY := DrawKeyValueRow(ABmp, X, CurY, W, 'ESTIMATED TIME',
    EtaStr, Pal.AccentPurple);

  BarRect := MakeRectI(X, CurY + 2, W, 10);
  DrawProgressBar(ABmp, BarRect, Ratio, StBorder, Pal.BgInput, Pal.BorderSubtle, 10);
  Inc(CurY, 20);

  { 3. Prerequisites Section }
  CurY := DrawSectionHeader(ABmp, X, CurY, W, 'PREREQUISITES',
    Format('%d REQ', [AFocusedTech.Prerequisites.Count]));

  if AFocusedTech.Prerequisites.Count = 0 then
  begin
    ApplyConsoleFont(ABmp, Typo.SizeMicro, False, False);
    DrawTextLeft(ABmp, X + 2, CurY, 'NONE // TIER 1 FOUNDATION', Pal.TextMuted);
    Inc(CurY, 20);
  end
  else
  begin
    for I := 0 to AFocusedTech.Prerequisites.Count - 1 do
    begin
      if CurY + 28 > FInspectorPanelRect.Bottom - 120 then
        Break;

      PreTech := FindTechByID(AGameState, AFocusedTech.Prerequisites[I]);
      PreMet := (APlayer <> nil) and APlayer.HasUnlockedTech(AFocusedTech.Prerequisites[I]);
      PreRect := MakeRectI(X, CurY, W, 24);

      if PreMet then
      begin
        DrawTacticalCard(ABmp, PreRect, Pal.BgInput, Pal.BorderSubtle, Pal.AccentEmerald,
          False, IsBoxHovered(tkhPrereqLink, AFocusedTech.Prerequisites[I]));
        ApplyConsoleFont(ABmp, Typo.SizeMicro, True, False);
        if PreTech <> nil then
          DrawTextTruncated(ABmp, X + 10, CurY + 6, W - 56,
            Format('[%s] %s', [PreTech.Code, UpperCase(PreTech.Name)]), Pal.TextPrimary)
        else
          DrawTextTruncated(ABmp, X + 10, CurY + 6, W - 56,
            UpperCase(AFocusedTech.Prerequisites[I]), Pal.TextPrimary);
        DrawTextRight(ABmp, X + W - 8, CurY + 6, 'MET', Pal.AccentEmerald);
      end
      else
      begin
        DrawTacticalCard(ABmp, PreRect, Pal.BgInput, Pal.BorderSubtle, Pal.AccentCrimson,
          False, IsBoxHovered(tkhPrereqLink, AFocusedTech.Prerequisites[I]));
        ApplyConsoleFont(ABmp, Typo.SizeMicro, True, False);
        if PreTech <> nil then
          DrawTextTruncated(ABmp, X + 10, CurY + 6, W - 56,
            Format('[%s] %s', [PreTech.Code, UpperCase(PreTech.Name)]), Pal.TextSecondary)
        else
          DrawTextTruncated(ABmp, X + 10, CurY + 6, W - 56,
            UpperCase(AFocusedTech.Prerequisites[I]), Pal.TextSecondary);
        DrawTextRight(ABmp, X + W - 8, CurY + 6, 'REQ', Pal.AccentCrimson);
      end;

      RegisterHitBox(PreRect, tkhPrereqLink, AFocusedTech.Prerequisites[I]);
      Inc(CurY, 28);
    end;
    Inc(CurY, 4);
  end;

  { 4. Unlocks & Modifiers }
  CurY := DrawSectionHeader(ABmp, X, CurY, W, 'UNLOCKS & BONUSES');
  UnlocksCount := 0;
  ApplyConsoleFont(ABmp, Typo.SizeMicro, True, False);

  for I := 0 to AFocusedTech.UnlockHulls.Count - 1 do
  begin
    if CurY + 16 > FInspectorPanelRect.Bottom - 68 then
      Break;
    HullDef := FindHullDefByID(AGameState.Hulls, AFocusedTech.UnlockHulls[I]);
    if HullDef <> nil then
      DrawTextTruncated(ABmp, X + 4, CurY, W - 8,
        '+ HULL CHASSIS: ' + UpperCase(HullDef.Name), Pal.AccentEmerald)
    else
      DrawTextTruncated(ABmp, X + 4, CurY, W - 8,
        '+ HULL: ' + UpperCase(AFocusedTech.UnlockHulls[I]), Pal.AccentEmerald);
    Inc(CurY, 16);
    Inc(UnlocksCount);
  end;

  for I := 0 to AFocusedTech.UnlockComponents.Count - 1 do
  begin
    if CurY + 16 > FInspectorPanelRect.Bottom - 68 then
      Break;
    CompDef := FindComponentDefByID(AGameState.Components, AFocusedTech.UnlockComponents[I]);
    if CompDef <> nil then
      DrawTextTruncated(ABmp, X + 4, CurY, W - 8,
        '+ MODULE: ' + UpperCase(CompDef.Name), Pal.AccentCyan)
    else
      DrawTextTruncated(ABmp, X + 4, CurY, W - 8,
        '+ MODULE: ' + UpperCase(AFocusedTech.UnlockComponents[I]), Pal.AccentCyan);
    Inc(CurY, 16);
    Inc(UnlocksCount);
  end;

  if (AFocusedTech.RelayRangeBonus <> 0) and (CurY + 16 <= FInspectorPanelRect.Bottom - 68) then
  begin
    DrawTextTruncated(ABmp, X + 4, CurY, W - 8,
      Format('+ RELAY SIGNAL RANGE LEVEL +%d', [AFocusedTech.RelayRangeBonus]), Pal.AccentTeal);
    Inc(CurY, 16);
    Inc(UnlocksCount);
  end;

  if (AFocusedTech.CommandCapacityBonus <> 0) and (CurY + 16 <= FInspectorPanelRect.Bottom - 68) then
  begin
    DrawTextTruncated(ABmp, X + 4, CurY, W - 8,
      Format('+ IMPERIAL COMMAND CAPACITY +%d', [AFocusedTech.CommandCapacityBonus]), Pal.AccentGold);
    Inc(CurY, 16);
    Inc(UnlocksCount);
  end;

  if (AFocusedTech.LeveragePerTurn <> 0) and (CurY + 16 <= FInspectorPanelRect.Bottom - 68) then
  begin
    DrawTextTruncated(ABmp, X + 4, CurY, W - 8,
      Format('+ SENATE LEVERAGE +%d / TURN', [AFocusedTech.LeveragePerTurn]), Pal.AccentGold);
    Inc(CurY, 16);
    Inc(UnlocksCount);
  end;

  if AFocusedTech.QuantumRelayUnlocked and (CurY + 16 <= FInspectorPanelRect.Bottom - 68) then
  begin
    DrawTextTruncated(ABmp, X + 4, CurY, W - 8,
      '+ QUANTUM RELAYS: T-0 SYNC NETWORK', Pal.AccentPurple);
    Inc(CurY, 16);
    Inc(UnlocksCount);
  end;

  if UnlocksCount = 0 then
  begin
    ApplyConsoleFont(ABmp, Typo.SizeMicro, False, False);
    DrawTextLeft(ABmp, X + 4, CurY, 'THEORETICAL FOUNDATION FOR ADVANCED TIERS.', Pal.TextMuted);
  end;

  { 5. Bottom Action Button }
  BtnRect := MakeRectI(X, FInspectorPanelRect.Bottom - 54, W, 42);
  case NodeState of
    tnsAvailable:
      begin
        BtnCaption := 'INITIATE RESEARCH';
        BtnSub := Format('EST. %s', [EtaStr]);
        BtnAccent := Pal.AccentCyan;
        BtnDisabled := False;
      end;
    tnsResearching:
      begin
        BtnCaption := 'CURRENTLY RESEARCHING';
        BtnSub := Format('%.0f%% COMPLETE', [Ratio * 100.0]);
        BtnAccent := Pal.AccentPurple;
        BtnDisabled := True;
      end;
    tnsUnlocked:
      begin
        BtnCaption := 'TECHNOLOGY DEPLOYED';
        BtnSub := 'ACTIVE ACROSS EMPIRE';
        BtnAccent := Pal.AccentEmerald;
        BtnDisabled := True;
      end;
  else
    begin
      BtnCaption := 'PREREQUISITES LOCKED';
      BtnSub := 'RESEARCH PRIOR NODES FIRST';
      BtnAccent := Pal.TextMuted;
      BtnDisabled := True;
    end;
  end;

  DrawTacticalButton(
    ABmp,
    BtnRect,
    BtnCaption,
    BtnAccent,
    IsBoxHovered(tkhBtnStartResearch, AFocusedTech.ID),
    NodeState = tnsResearching,
    BtnDisabled,
    BtnSub
  );
  RegisterHitBox(BtnRect, tkhBtnStartResearch, AFocusedTech.ID, '', BtnDisabled);

  DrawScanlines(ABmp, FInspectorPanelRect, Lay.ScanlineAlpha, 4);
end;

procedure TTechRenderer.Render(ABmp: TBGRABitmap; AGameState: TGameState;
  const ABounds: TRect);
var
  Pal: TThemePalette;
  Gap, BodyTop, BodyH, RightW, TreeW: Integer;
  Player: TFaction;
  FocusedTech: TTechDef;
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

  FocusedTech := ResolveFocusedTech(AGameState, Player);

  FTopBarRect := MakeRectI(
    ABounds.Left + Gap,
    ABounds.Top + Gap,
    Max(0, RectWidthI(ABounds) - (Gap * 2)),
    TOP_BAR_HEIGHT
  );

  BodyTop := FTopBarRect.Bottom + Gap;
  BodyH := Max(0, ABounds.Bottom - BodyTop - Gap);

  RightW := EnsureRange(Round(RectWidthI(ABounds) * 0.27), 270, 350);
  TreeW := Max(260, RectWidthI(ABounds) - RightW - (Gap * 3));

  FTreePanelRect := MakeRectI(ABounds.Left + Gap, BodyTop, TreeW, BodyH);
  FInspectorPanelRect := MakeRectI(FTreePanelRect.Right + Gap, BodyTop, RightW, BodyH);

  RenderTopBar(ABmp, AGameState, Player);
  RenderTreePanel(ABmp, AGameState, Player, FocusedTech);
  RenderInspectorPanel(ABmp, AGameState, Player, FocusedTech);
end;

function TTechRenderer.HitTest(AX, AY: Integer): TTechHitResult;
var
  I: Integer;
begin
  Result.Kind := tkhNone;
  Result.TargetID := '';
  Result.BranchID := '';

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
      Result.BranchID := FHitBoxes[I].BranchID;
      Exit;
    end;
  end;
end;

function TTechRenderer.UpdateHover(AX, AY: Integer): Boolean;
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

procedure TTechRenderer.ClearHover;
begin
  FHoveredHitIndex := -1;
end;

procedure TTechRenderer.SelectTech(const ATechID: string);
begin
  FSelectedTechID := ATechID;
end;

procedure TTechRenderer.SetBranchFilter(const ABranchID: string);
begin
  if not SameText(FBranchFilterID, ABranchID) then
  begin
    FBranchFilterID := ABranchID;
    ResetScroll;
  end;
end;

procedure TTechRenderer.ScrollBy(ADX, ADY: Integer);
begin
  FScrollX := FScrollX + ADX;
  FScrollY := FScrollY + ADY;
  ClampScroll;
end;

procedure TTechRenderer.ResetScroll;
begin
  FScrollX := 0;
  FScrollY := 0;
end;

end.

