unit uRadarMapRenderer;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, Math,
  BGRABitmap, BGRABitmapTypes,
  uConstants, uTypes, uTheme, uGameState,
  uStarSystem, uRelayNode, uFleet, uFaction, uRenderHelpers;

const
  RADAR_MAP_HEADER_HEIGHT = 28;
  RADAR_MAP_MIN_ZOOM      = 0.55;
  RADAR_MAP_MAX_ZOOM      = 2.60;

type
  TRadarHitKind = (
    rhkNone,
    rhkResetCamera,
    rhkFleet,
    rhkSystem,
    rhkEmptySpace
  );

  TRadarHitResult = record
    Kind: TRadarHitKind;
    TargetID: string;
    WorldX: Double;
    WorldY: Double;
  end;

  { TRadarMapRenderer }

  TRadarMapRenderer = class
  private
    FBounds: TRect;
    FViewport: TRect;
    FResetBtnRect: TRect;

    FCamX: Double;
    FCamY: Double;
    FZoom: Double;
    FSweepAngle: Double;
    FAnimationTime: Single;

    FSelectedSystemID: string;
    FSelectedFleetID: string;
    FHoveredSystemID: string;
    FHoveredFleetID: string;
    FHoveredResetBtn: Boolean;
    FIsPlottingMove: Boolean;
    FShowRelayCoverage: Boolean;
    FShowRadarSweep: Boolean;

    function GetPlayerRelayRangeBonusPx(AGameState: TGameState): Double;
    procedure RenderBackgroundGrid(ABmp: TBGRABitmap);
    procedure RenderRelayCoverage(ABmp: TBGRABitmap; AGameState: TGameState);
    procedure RenderSubspaceLanes(ABmp: TBGRABitmap; AGameState: TGameState;
      APlotOriginSys: TStarSystem);
    procedure RenderFleetVectors(ABmp: TBGRABitmap; AGameState: TGameState);
    procedure RenderStarSystems(ABmp: TBGRABitmap; AGameState: TGameState;
      APlotOriginSys: TStarSystem);
    procedure RenderFleets(ABmp: TBGRABitmap; AGameState: TGameState);
    procedure RenderOverlayControls(ABmp: TBGRABitmap);
  public
    constructor Create;

    procedure Update(ADeltaSeconds: Single);
    procedure Render(ABmp: TBGRABitmap; AGameState: TGameState;
      const ABounds: TRect);

    procedure ResetCamera(AGameState: TGameState);
    procedure CenterOnSystem(AGameState: TGameState; const ASystemID: string);
    procedure PanByScreenDelta(ADX, ADY: Integer);
    procedure ZoomByFactor(AFactor: Double);

    function WorldToScreen(AWX, AWY: Double; out ASX, ASY: Single): Boolean; inline;
    function ScreenToWorld(ASX, ASY: Integer; out AWX, AWY: Double): Boolean; inline;

    function HitTestFleet(AGameState: TGameState; AX, AY: Integer): TFleet;
    function HitTestSystem(AGameState: TGameState; AX, AY: Integer): TStarSystem;
    function HitTest(AGameState: TGameState; AX, AY: Integer): TRadarHitResult;
    function UpdateHover(AGameState: TGameState; AX, AY: Integer): Boolean;
    procedure ClearHover;

    property Bounds: TRect read FBounds;
    property Viewport: TRect read FViewport;
    property CamX: Double read FCamX write FCamX;
    property CamY: Double read FCamY write FCamY;
    property Zoom: Double read FZoom write FZoom;

    property SelectedSystemID: string read FSelectedSystemID write FSelectedSystemID;
    property SelectedFleetID: string read FSelectedFleetID write FSelectedFleetID;
    property HoveredSystemID: string read FHoveredSystemID;
    property HoveredFleetID: string read FHoveredFleetID;
    property IsPlottingMove: Boolean read FIsPlottingMove write FIsPlottingMove;
    property ShowRelayCoverage: Boolean read FShowRelayCoverage write FShowRelayCoverage;
    property ShowRadarSweep: Boolean read FShowRadarSweep write FShowRadarSweep;
  end;

implementation

{ TRadarMapRenderer }

constructor TRadarMapRenderer.Create;
begin
  inherited Create;
  FBounds := MakeRectI(0, 0, 0, 0);
  FViewport := MakeRectI(0, 0, 0, 0);
  FResetBtnRect := MakeRectI(0, 0, 0, 0);

  FCamX := 500.0;
  FCamY := 350.0;
  FZoom := 1.0;
  FSweepAngle := 0.0;
  FAnimationTime := 0.0;

  FSelectedSystemID := '';
  FSelectedFleetID := '';
  FHoveredSystemID := '';
  FHoveredFleetID := '';
  FHoveredResetBtn := False;
  FIsPlottingMove := False;
  FShowRelayCoverage := True;
  FShowRadarSweep := True;
end;

procedure TRadarMapRenderer.Update(ADeltaSeconds: Single);
begin
  if ADeltaSeconds <= 0.0 then
    Exit;

  FAnimationTime := FAnimationTime + ADeltaSeconds;
  if FAnimationTime > 10000.0 then
    FAnimationTime := FAnimationTime - 10000.0;

  if FShowRadarSweep then
  begin
    FSweepAngle := FSweepAngle + (ADeltaSeconds * 0.65);
    if FSweepAngle > (Pi * 2.0) then
      FSweepAngle := FSweepAngle - (Pi * 2.0);
  end;
end;

procedure TRadarMapRenderer.ResetCamera(AGameState: TGameState);
var
  B: TRadarBounds;
  WorldW, WorldH, FitX, FitY: Double;
begin
  if AGameState <> nil then
    B := AGameState.RadarBounds
  else
    B := MakeRadarBounds(RADAR_WORLD_MIN_X, RADAR_WORLD_MAX_X,
      RADAR_WORLD_MIN_Y, RADAR_WORLD_MAX_Y);

  WorldW := Max(100.0, B.MaxX - B.MinX);
  WorldH := Max(100.0, B.MaxY - B.MinY);

  FCamX := (B.MinX + B.MaxX) * 0.5;
  FCamY := (B.MinY + B.MaxY) * 0.5;

  if (RectWidthI(FViewport) > 40) and (RectHeightI(FViewport) > 40) then
  begin
    FitX := (RectWidthI(FViewport) - 64) / WorldW;
    FitY := (RectHeightI(FViewport) - 64) / WorldH;
    FZoom := EnsureRange(Min(FitX, FitY), RADAR_MAP_MIN_ZOOM, RADAR_MAP_MAX_ZOOM);
  end
  else
    FZoom := 0.85;
end;

procedure TRadarMapRenderer.CenterOnSystem(AGameState: TGameState;
  const ASystemID: string);
var
  Sys: TStarSystem;
begin
  if (AGameState = nil) or (ASystemID = '') then
    Exit;
  Sys := AGameState.FindStarSystem(ASystemID);
  if Sys <> nil then
  begin
    FCamX := Sys.X;
    FCamY := Sys.Y;
  end;
end;

procedure TRadarMapRenderer.PanByScreenDelta(ADX, ADY: Integer);
begin
  if FZoom <= 0.01 then
    Exit;
  FCamX := FCamX - (ADX / FZoom);
  FCamY := FCamY - (ADY / FZoom);
end;

procedure TRadarMapRenderer.ZoomByFactor(AFactor: Double);
begin
  FZoom := EnsureRange(FZoom * AFactor, RADAR_MAP_MIN_ZOOM, RADAR_MAP_MAX_ZOOM);
end;

function TRadarMapRenderer.WorldToScreen(AWX, AWY: Double;
  out ASX, ASY: Single): Boolean;
var
  CX, CY: Double;
begin
  CX := (FViewport.Left + FViewport.Right) * 0.5;
  CY := (FViewport.Top + FViewport.Bottom) * 0.5;
  ASX := CX + ((AWX - FCamX) * FZoom);
  ASY := CY + ((AWY - FCamY) * FZoom);
  Result := True;
end;

function TRadarMapRenderer.ScreenToWorld(ASX, ASY: Integer;
  out AWX, AWY: Double): Boolean;
var
  CX, CY: Double;
begin
  if FZoom <= 0.01 then
    Exit(False);
  CX := (FViewport.Left + FViewport.Right) * 0.5;
  CY := (FViewport.Top + FViewport.Bottom) * 0.5;
  AWX := FCamX + ((ASX - CX) / FZoom);
  AWY := FCamY + ((ASY - CY) / FZoom);
  Result := True;
end;

function TRadarMapRenderer.GetPlayerRelayRangeBonusPx(
  AGameState: TGameState): Double;
var
  Player: TFaction;
  I, BonusLvls: Integer;
begin
  Result := 0.0;
  if AGameState = nil then
    Exit;

  Player := AGameState.GetPlayerFaction;
  if Player = nil then
    Exit;

  BonusLvls := Player.Modifiers.RelayRangeBonus;
  for I := 0 to AGameState.Technologies.Count - 1 do
    if Player.HasUnlockedTech(AGameState.Technologies[I].ID) then
      Inc(BonusLvls, AGameState.Technologies[I].RelayRangeBonus);

  Result := Max(0, BonusLvls) * 35.0;
end;

procedure TRadarMapRenderer.RenderBackgroundGrid(ABmp: TBGRABitmap);
var
  Pal: TThemePalette;
  CX, CY, MaxR, RStep, RingR: Single;
begin
  Pal := GameTheme.Palette;

  ABmp.FillRect(FViewport, DarkenColor(Pal.BgPrimary, 0.20), dmSet);

  CX := (FViewport.Left + FViewport.Right) * 0.5;
  CY := (FViewport.Top + FViewport.Bottom) * 0.5;
  MaxR := Sqrt(Sqr(RectWidthI(FViewport) * 0.5) + Sqr(RectHeightI(FViewport) * 0.5));

  RStep := Max(60.0, 110.0 * FZoom);
  RingR := RStep;
  while RingR < MaxR do
  begin
    ABmp.EllipseAntialias(CX, CY, RingR, RingR, WithAlpha(Pal.AccentCyan, 24), 1.0);
    RingR := RingR + RStep;
  end;

  ABmp.DrawHorizLine(FViewport.Left, Round(CY), FViewport.Right - 1,
    WithAlpha(Pal.AccentCyan, 22));
  ABmp.DrawVertLine(Round(CX), FViewport.Top, FViewport.Bottom - 1,
    WithAlpha(Pal.AccentCyan, 22));

  if FShowRadarSweep then
  begin
    ABmp.DrawLineAntialias(
      CX, CY,
      CX + (Cos(FSweepAngle) * MaxR),
      CY + (Sin(FSweepAngle) * MaxR),
      WithAlpha(Pal.AccentCyan, 42),
      1.5
    );
    ABmp.DrawLineAntialias(
      CX, CY,
      CX + (Cos(FSweepAngle - 0.06) * MaxR),
      CY + (Sin(FSweepAngle - 0.06) * MaxR),
      WithAlpha(Pal.AccentCyan, 18),
      1.0
    );
  end;
end;

procedure TRadarMapRenderer.RenderRelayCoverage(ABmp: TBGRABitmap;
  AGameState: TGameState);
var
  Pal: TThemePalette;
  I: Integer;
  Relay: TRelayNode;
  OwnerFac: TFaction;
  SX, SY, RadPx, BonusPx: Single;
  RelayCol: TBGRAPixel;
begin
  if (not FShowRelayCoverage) or (AGameState = nil) then
    Exit;

  Pal := GameTheme.Palette;
  BonusPx := GetPlayerRelayRangeBonusPx(AGameState);

  for I := 0 to AGameState.RelayNodes.Count - 1 do
  begin
    Relay := AGameState.RelayNodes[I];
    if not Relay.IsOperational then
      Continue;

    WorldToScreen(Relay.X, Relay.Y, SX, SY);
    if Relay.IsOwnedBy(AGameState.PlayerFactionID) then
    begin
      RadPx := (Relay.SignalRadius + BonusPx) * FZoom;
      if Relay.IsQuantum then
        RelayCol := Pal.AccentPurple
      else
        RelayCol := GameTheme.GetRelayStatusColor(Relay.Status);
    end
    else
    begin
      RadPx := Relay.SignalRadius * FZoom;
      OwnerFac := AGameState.FindFaction(Relay.OwnerFactionID);
      if OwnerFac <> nil then
        RelayCol := HexToBGRA(OwnerFac.ColorPrimary, Pal.AccentCrimson)
      else
        RelayCol := Pal.AccentCrimson;
    end;

    ABmp.FillEllipseAntialias(SX, SY, RadPx, RadPx, WithAlpha(RelayCol, 14));
    DrawDashedCircle(ABmp, SX, SY, RadPx, WithAlpha(RelayCol, 95), 7.0, 6.0, 1.1);
  end;
end;

procedure TRadarMapRenderer.RenderSubspaceLanes(ABmp: TBGRABitmap;
  AGameState: TGameState; APlotOriginSys: TStarSystem);
var
  Pal: TThemePalette;
  I: Integer;
  Lane: TSubspaceLane;
  SysA, SysB: TStarSystem;
  X1, Y1, X2, Y2: Single;
begin
  if AGameState = nil then
    Exit;

  Pal := GameTheme.Palette;

  for I := 0 to AGameState.SubspaceLanes.Count - 1 do
  begin
    Lane := AGameState.SubspaceLanes[I];
    SysA := AGameState.FindStarSystem(Lane.FromSystemID);
    SysB := AGameState.FindStarSystem(Lane.ToSystemID);
    if (SysA = nil) or (SysB = nil) then
      Continue;

    WorldToScreen(SysA.X, SysA.Y, X1, Y1);
    WorldToScreen(SysB.X, SysB.Y, X2, Y2);

    if (APlotOriginSys <> nil) and
       ((SysA.ID = APlotOriginSys.ID) or (SysB.ID = APlotOriginSys.ID)) then
      ABmp.DrawLineAntialias(X1, Y1, X2, Y2, WithAlpha(Pal.AccentEmerald, 195), 2.0)
    else if Lane.IsDisrupted then
      DrawDashedLine(ABmp, X1, Y1, X2, Y2, WithAlpha(Pal.AccentAmber, 150), 5.0, 5.0, 1.3)
    else
      ABmp.DrawLineAntialias(X1, Y1, X2, Y2, WithAlpha(Pal.BorderActive, 130), 1.2);
  end;
end;

procedure TRadarMapRenderer.RenderFleetVectors(ABmp: TBGRABitmap;
  AGameState: TGameState);
var
  Pal: TThemePalette;
  I: Integer;
  Fleet: TFleet;
  DestSys: TStarSystem;
  X1, Y1, X2, Y2: Single;
  FleetCol: TBGRAPixel;
begin
  if AGameState = nil then
    Exit;

  Pal := GameTheme.Palette;

  for I := 0 to AGameState.Fleets.Count - 1 do
  begin
    Fleet := AGameState.Fleets[I];
    if Fleet.IsDestroyed then
      Continue;

    if Fleet.IsMoving then
      DestSys := AGameState.FindStarSystem(Fleet.TargetSystemID)
    else if Fleet.HasPendingOrder then
      DestSys := AGameState.FindStarSystem(Fleet.PendingTargetSystemID)
    else
      DestSys := nil;

    if DestSys = nil then
      Continue;

    WorldToScreen(Fleet.VisualX, Fleet.VisualY, X1, Y1);
    WorldToScreen(DestSys.X, DestSys.Y, X2, Y2);

    if Fleet.IsOwnedBy(AGameState.PlayerFactionID) then
    begin
      if Fleet.HasPendingOrder then
        FleetCol := Pal.AccentAmber
      else
        FleetCol := Pal.AccentCyan;
    end
    else
      FleetCol := Pal.AccentCrimson;

    DrawVectorArrow(ABmp, X1, Y1, X2, Y2, WithAlpha(FleetCol, 195), True, 7.0);
  end;
end;

procedure TRadarMapRenderer.RenderStarSystems(ABmp: TBGRABitmap;
  AGameState: TGameState; APlotOriginSys: TStarSystem);
var
  Pal: TThemePalette;
  Typo: TThemeTypography;
  I: Integer;
  Sys: TStarSystem;
  OwnerFac: TFaction;
  Relay: TRelayNode;
  SX, SY, PulseR: Single;
  NodeCol, RelayCol, LatCol: TBGRAPixel;
  IsSel, IsHov, IsPlotTarget: Boolean;
  LatStr: string;
begin
  if AGameState = nil then
    Exit;

  Pal := GameTheme.Palette;
  Typo := GameTheme.Typography;

  for I := 0 to AGameState.StarSystems.Count - 1 do
  begin
    Sys := AGameState.StarSystems[I];
    WorldToScreen(Sys.X, Sys.Y, SX, SY);

    if (SX < FViewport.Left - 40) or (SX > FViewport.Right + 40) or
       (SY < FViewport.Top - 40) or (SY > FViewport.Bottom + 40) then
      Continue;

    OwnerFac := AGameState.FindFaction(Sys.OwnerFactionID);
    if OwnerFac <> nil then
      NodeCol := HexToBGRA(OwnerFac.ColorPrimary, Pal.AccentCyan)
    else
      NodeCol := Pal.TextSecondary;

    IsSel := (FSelectedSystemID = Sys.ID) and (FSelectedFleetID = '');
    IsHov := (FHoveredSystemID = Sys.ID);
    IsPlotTarget := (APlotOriginSys <> nil) and APlotOriginSys.IsConnectedTo(Sys.ID);

    if Sys.HasNebula then
      DrawGlowCircle(ABmp, SX, SY, 24.0 * FZoom, Pal.AccentPurple, 45, 3);

    if Sys.IsCoreWorld then
      DrawGlowCircle(ABmp, SX, SY, 20.0, NodeCol, 90, 4)
    else
      DrawGlowCircle(ABmp, SX, SY, 14.0, NodeCol, 65, 3);

    if IsPlotTarget then
    begin
      PulseR := 16.0 + (2.5 * Sin(FAnimationTime * 6.0));
      DrawDashedCircle(ABmp, SX, SY, PulseR, Pal.AccentEmerald, 12.0, 8.0, 1.8);
    end;

    if Sys.IsCoreWorld then
      DrawHexagon(ABmp, SX, SY, 10.0, DarkenColor(NodeCol, 0.35), NodeCol, 2.0)
    else
      ABmp.FillEllipseAntialias(SX, SY, 7.0, 7.0, NodeCol);

    ABmp.FillEllipseAntialias(SX, SY, 3.0, 3.0, LightenColor(NodeCol, 0.55));

    Relay := AGameState.FindRelayAtSystem(Sys.ID);
    if Relay <> nil then
    begin
      RelayCol := GameTheme.GetRelayStatusColor(Relay.Status);
      DrawDiamondMarker(ABmp, SX + 11.0, SY - 9.0, 4.5,
        DarkenColor(RelayCol, 0.35), RelayCol, 1.3);
    end;

    if Sys.CanSurveyAnomaly then
      DrawDiamondMarker(ABmp, SX - 11.0, SY - 9.0, 4.0,
        DarkenColor(Pal.AccentPurple, 0.30), Pal.AccentPurple, 1.2);

    if IsSel then
      DrawReticle(ABmp, SX, SY, 16.0, Pal.AccentCyan, 4.0, 1.6)
    else if IsHov then
      DrawReticle(ABmp, SX, SY, 14.0, WithAlpha(Pal.TextPrimary, 190), 3.0, 1.2);

    ApplyConsoleFont(ABmp, Typo.SizeMicro, IsSel or Sys.IsCoreWorld, False);
    if IsSel then
      DrawTextCenter(ABmp, Round(SX), Round(SY) + 13, UpperCase(Sys.Name), Pal.TextPrimary)
    else
      DrawTextCenter(ABmp, Round(SX), Round(SY) + 13, UpperCase(Sys.Name), Pal.TextSecondary);

    if Sys.IsOwnedBy(AGameState.PlayerFactionID) or IsSel or IsHov then
    begin
      if Sys.ComputedLatency >= LATENCY_UNREACHABLE then
      begin
        LatStr := 'NO LINK';
        LatCol := Pal.AccentCrimson;
      end
      else if Sys.ComputedLatency = 0 then
      begin
        LatStr := 'T-0';
        LatCol := Pal.AccentEmerald;
      end
      else
      begin
        LatStr := Format('T-%d', [Sys.ComputedLatency]);
        LatCol := Pal.AccentAmber;
      end;

      ApplyConsoleFont(ABmp, Max(7, Typo.SizeMicro - 1), True, False);
      DrawTextCenter(ABmp, Round(SX), Round(SY) + 25, LatStr, LatCol);
    end;
  end;
end;

procedure TRadarMapRenderer.RenderFleets(ABmp: TBGRABitmap;
  AGameState: TGameState);
var
  Pal: TThemePalette;
  Typo: TThemeTypography;
  I: Integer;
  Fleet: TFleet;
  DestSys: TStarSystem;
  OwnerFac: TFaction;
  SX, SY, X2, Y2, AngleRad, SizeVal: Single;
  FleetCol: TBGRAPixel;
  IsSel, IsHov: Boolean;
begin
  if AGameState = nil then
    Exit;

  Pal := GameTheme.Palette;
  Typo := GameTheme.Typography;

  for I := 0 to AGameState.Fleets.Count - 1 do
  begin
    Fleet := AGameState.Fleets[I];
    if Fleet.IsDestroyed then
      Continue;

    WorldToScreen(Fleet.VisualX, Fleet.VisualY, SX, SY);
    AngleRad := -Pi * 0.5;

    if Fleet.IsMoving then
    begin
      DestSys := AGameState.FindStarSystem(Fleet.TargetSystemID);
      if DestSys <> nil then
      begin
        WorldToScreen(DestSys.X, DestSys.Y, X2, Y2);
        AngleRad := ArcTan2(Y2 - SY, X2 - SX);
      end;
    end
    else
    begin
      if Fleet.IsOwnedBy(AGameState.PlayerFactionID) then
        SY := SY - 18.0
      else
        SY := SY + 18.0;
    end;

    OwnerFac := AGameState.FindFaction(Fleet.OwnerFactionID);
    if OwnerFac <> nil then
      FleetCol := HexToBGRA(OwnerFac.ColorPrimary, Pal.AccentCyan)
    else
      FleetCol := Pal.AccentCrimson;

    IsSel := (FSelectedFleetID = Fleet.ID);
    IsHov := (FHoveredFleetID = Fleet.ID);
    if IsSel then
      SizeVal := 8.5
    else
      SizeVal := 7.0;

    DrawFleetChevron(ABmp, SX, SY, SizeVal, AngleRad,
      DarkenColor(FleetCol, 0.25), LightenColor(FleetCol, 0.20));

    if IsSel then
      DrawReticle(ABmp, SX, SY, 12.0, Pal.AccentGold, 3.0, 1.4)
    else if IsHov then
      ABmp.EllipseAntialias(SX, SY, 10.0, 10.0, WithAlpha(FleetCol, 190), 1.2);

    ApplyConsoleFont(ABmp, Max(7, Typo.SizeMicro - 1), True, False);
    DrawTextLeft(ABmp, Round(SX) + 10, Round(SY) - 6,
      IntToStr(Fleet.GetTotalShipCount), FleetCol);
  end;
end;

procedure TRadarMapRenderer.RenderOverlayControls(ABmp: TBGRABitmap);
var
  Pal: TThemePalette;
begin
  Pal := GameTheme.Palette;
  FResetBtnRect := MakeRectI(FViewport.Right - 72, FViewport.Top + 8, 64, 22);
  DrawTacticalButton(ABmp, FResetBtnRect, 'CENTER', Pal.TextSecondary,
    FHoveredResetBtn, False, False);
end;

procedure TRadarMapRenderer.Render(ABmp: TBGRABitmap; AGameState: TGameState;
  const ABounds: TRect);
var
  Pal: TThemePalette;
  Lay: TThemeLayout;
  PrevClip: TRect;
  HeaderRight: string;
  PlotOriginSys: TStarSystem;
  PlotFleet: TFleet;
  SysCount: Integer;
begin
  FBounds := ABounds;
  FViewport := MakeRectI(
    ABounds.Left + 6,
    ABounds.Top + RADAR_MAP_HEADER_HEIGHT + 6,
    Max(0, RectWidthI(ABounds) - 12),
    Max(0, RectHeightI(ABounds) - RADAR_MAP_HEADER_HEIGHT - 12)
  );

  if ABmp = nil then
    Exit;

  Pal := GameTheme.Palette;
  Lay := GameTheme.Layout;

  if AGameState <> nil then
    SysCount := AGameState.StarSystems.Count
  else
    SysCount := 0;

  if FIsPlottingMove then
    HeaderRight := 'PLOTTING VECTOR // SELECT ADJACENT SYSTEM'
  else
    HeaderRight := Format('ZOOM %.0f%% // %d SYSTEMS', [FZoom * 100.0, SysCount]);

  DrawTacticalPanel(
    ABmp,
    ABounds,
    'SUBSPACE SECTOR RADAR',
    True,
    HeaderRight,
    RADAR_MAP_HEADER_HEIGHT
  );

  PlotOriginSys := nil;
  if FIsPlottingMove and (AGameState <> nil) and (FSelectedFleetID <> '') then
  begin
    PlotFleet := AGameState.FindFleet(FSelectedFleetID);
    if PlotFleet <> nil then
      PlotOriginSys := AGameState.FindStarSystem(PlotFleet.CurrentSystemID);
  end;

  PrevClip := ABmp.ClipRect;
  ABmp.ClipRect := FViewport;
  try
    RenderBackgroundGrid(ABmp);
    RenderRelayCoverage(ABmp, AGameState);
    RenderSubspaceLanes(ABmp, AGameState, PlotOriginSys);
    RenderFleetVectors(ABmp, AGameState);
    RenderStarSystems(ABmp, AGameState, PlotOriginSys);
    RenderFleets(ABmp, AGameState);
    RenderOverlayControls(ABmp);
    DrawScanlines(ABmp, FViewport, Lay.ScanlineAlpha, 4);
  finally
    ABmp.ClipRect := PrevClip;
  end;

  ABmp.Rectangle(FViewport.Left, FViewport.Top, FViewport.Right, FViewport.Bottom,
    Pal.BorderSubtle, dmDrawWithTransparency);
end;

function TRadarMapRenderer.HitTestFleet(AGameState: TGameState;
  AX, AY: Integer): TFleet;
var
  I: Integer;
  Fleet: TFleet;
  SX, SY, DX, DY, DistSq, BestDistSq: Single;
begin
  Result := nil;
  if AGameState = nil then
    Exit;

  BestDistSq := 18.0 * 18.0;
  for I := 0 to AGameState.Fleets.Count - 1 do
  begin
    Fleet := AGameState.Fleets[I];
    if Fleet.IsDestroyed then
      Continue;

    WorldToScreen(Fleet.VisualX, Fleet.VisualY, SX, SY);
    if not Fleet.IsMoving then
    begin
      if Fleet.IsOwnedBy(AGameState.PlayerFactionID) then
        SY := SY - 18.0
      else
        SY := SY + 18.0;
    end;

    DX := AX - SX;
    DY := AY - SY;
    DistSq := (DX * DX) + (DY * DY);
    if DistSq < BestDistSq then
    begin
      BestDistSq := DistSq;
      Result := Fleet;
    end;
  end;
end;

function TRadarMapRenderer.HitTestSystem(AGameState: TGameState;
  AX, AY: Integer): TStarSystem;
var
  I: Integer;
  Sys: TStarSystem;
  SX, SY, DX, DY, DistSq, BestDistSq: Single;
begin
  Result := nil;
  if AGameState = nil then
    Exit;

  BestDistSq := 22.0 * 22.0;
  for I := 0 to AGameState.StarSystems.Count - 1 do
  begin
    Sys := AGameState.StarSystems[I];
    WorldToScreen(Sys.X, Sys.Y, SX, SY);
    DX := AX - SX;
    DY := AY - SY;
    DistSq := (DX * DX) + (DY * DY);
    if DistSq < BestDistSq then
    begin
      BestDistSq := DistSq;
      Result := Sys;
    end;
  end;
end;

function TRadarMapRenderer.HitTest(AGameState: TGameState;
  AX, AY: Integer): TRadarHitResult;
var
  Fleet: TFleet;
  Sys: TStarSystem;
begin
  Result.Kind := rhkNone;
  Result.TargetID := '';
  Result.WorldX := 0.0;
  Result.WorldY := 0.0;

  if not PtInRectI(FViewport, AX, AY) then
    Exit;

  ScreenToWorld(AX, AY, Result.WorldX, Result.WorldY);

  if PtInRectI(FResetBtnRect, AX, AY) then
  begin
    Result.Kind := rhkResetCamera;
    Exit;
  end;

  Fleet := HitTestFleet(AGameState, AX, AY);
  if Fleet <> nil then
  begin
    Result.Kind := rhkFleet;
    Result.TargetID := Fleet.ID;
    Exit;
  end;

  Sys := HitTestSystem(AGameState, AX, AY);
  if Sys <> nil then
  begin
    Result.Kind := rhkSystem;
    Result.TargetID := Sys.ID;
    Exit;
  end;

  Result.Kind := rhkEmptySpace;
end;

function TRadarMapRenderer.UpdateHover(AGameState: TGameState;
  AX, AY: Integer): Boolean;
var
  PrevSys, PrevFleet: string;
  PrevReset: Boolean;
  Hit: TRadarHitResult;
begin
  PrevSys := FHoveredSystemID;
  PrevFleet := FHoveredFleetID;
  PrevReset := FHoveredResetBtn;

  FHoveredSystemID := '';
  FHoveredFleetID := '';
  FHoveredResetBtn := False;

  Hit := HitTest(AGameState, AX, AY);
  case Hit.Kind of
    rhkResetCamera: FHoveredResetBtn := True;
    rhkFleet:       FHoveredFleetID := Hit.TargetID;
    rhkSystem:      FHoveredSystemID := Hit.TargetID;
  end;

  Result :=
    (PrevSys <> FHoveredSystemID) or
    (PrevFleet <> FHoveredFleetID) or
    (PrevReset <> FHoveredResetBtn);
end;

procedure TRadarMapRenderer.ClearHover;
begin
  FHoveredSystemID := '';
  FHoveredFleetID := '';
  FHoveredResetBtn := False;
end;

end.

