unit uTopBarRenderer;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, Math,
  BGRABitmap, BGRABitmapTypes,
  uConstants, uTheme, uGameState, uFaction, uRenderHelpers;

const
  TOP_BAR_DEFAULT_HEIGHT = 58;

type
  TTopBarTab = (
    tbtSector,
    tbtBlueprint,
    tbtSenate,
    tbtTech
  );

  TTopBarHitKind = (
    tbhkNone,
    tbhkViewSector,
    tbhkViewBlueprint,
    tbhkViewSenate,
    tbhkViewTech,
    tbhkQuickSave,
    tbhkQuickLoad,
    tbhkNewCampaign,
    tbhkToggleMute,
    tbhkExecuteTurn
  );

  TTopBarHitBox = record
    Rect: TRect;
    Kind: TTopBarHitKind;
    Disabled: Boolean;
  end;

  { TTopBarRenderer }

  TTopBarRenderer = class
  private
    FBounds: TRect;
    FHitBoxes: array of TTopBarHitBox;
    FHoveredKind: TTopBarHitKind;
    FActiveTab: TTopBarTab;
    FIsProcessingTurn: Boolean;
    FAudioMuted: Boolean;
    FHasSavedGame: Boolean;

    procedure ClearHitBoxes; inline;
    procedure RegisterHitBox(const ARect: TRect; AKind: TTopBarHitKind;
      ADisabled: Boolean = False);
    procedure RenderBrandBlock(ABmp: TBGRABitmap; AGameState: TGameState);
    function RenderNavTabs(ABmp: TBGRABitmap; AGameState: TGameState;
      AStartX: Integer): Integer;
    procedure RenderResourceStrip(ABmp: TBGRABitmap; APlayer: TFaction;
      AStartX, AMaxRightX: Integer);
    procedure RenderActionControls(ABmp: TBGRABitmap; AGameState: TGameState);
  public
    constructor Create;

    procedure Render(ABmp: TBGRABitmap; AGameState: TGameState;
      const ABounds: TRect);

    function HitTest(AX, AY: Integer): TTopBarHitKind;
    function UpdateHover(AX, AY: Integer): Boolean;
    procedure ClearHover; inline;

    property Bounds: TRect read FBounds;
    property ActiveTab: TTopBarTab read FActiveTab write FActiveTab;
    property HoveredKind: TTopBarHitKind read FHoveredKind;
    property IsProcessingTurn: Boolean read FIsProcessingTurn write FIsProcessingTurn;
    property AudioMuted: Boolean read FAudioMuted write FAudioMuted;
    property HasSavedGame: Boolean read FHasSavedGame write FHasSavedGame;
  end;

implementation

{ TTopBarRenderer }

constructor TTopBarRenderer.Create;
begin
  inherited Create;
  FBounds := MakeRectI(0, 0, 0, 0);
  SetLength(FHitBoxes, 0);
  FHoveredKind := tbhkNone;
  FActiveTab := tbtSector;
  FIsProcessingTurn := False;
  FAudioMuted := False;
  FHasSavedGame := False;
end;

procedure TTopBarRenderer.ClearHitBoxes;
begin
  SetLength(FHitBoxes, 0);
end;

procedure TTopBarRenderer.RegisterHitBox(const ARect: TRect;
  AKind: TTopBarHitKind; ADisabled: Boolean);
var
  Idx: Integer;
begin
  if AKind = tbhkNone then
    Exit;

  Idx := Length(FHitBoxes);
  SetLength(FHitBoxes, Idx + 1);
  FHitBoxes[Idx].Rect := ARect;
  FHitBoxes[Idx].Kind := AKind;
  FHitBoxes[Idx].Disabled := ADisabled;
end;

procedure TTopBarRenderer.RenderBrandBlock(ABmp: TBGRABitmap;
  AGameState: TGameState);
var
  Pal: TThemePalette;
  Typo: TThemeTypography;
  SectorTitle, TurnLabel: string;
begin
  Pal := GameTheme.Palette;
  Typo := GameTheme.Typography;

  ABmp.FillRect(
    FBounds.Left + 8,
    FBounds.Top + 10,
    FBounds.Left + 12,
    FBounds.Bottom - 10,
    Pal.AccentCyan,
    dmSet
  );

  if AGameState <> nil then
  begin
    SectorTitle := UpperCase(AGameState.SectorName);
    TurnLabel := Format('TURN %3.3d  //  %s',
      [AGameState.CurrentTurn, UpperCase(AGameState.Difficulty)]);
  end
  else
  begin
    SectorTitle := 'SOVEREIGN RELAY';
    TurnLabel := 'STANDBY';
  end;

  ApplyConsoleFont(ABmp, Typo.SizeSection, True, True);
  DrawTextTruncated(ABmp, FBounds.Left + 18, FBounds.Top + 9, 180,
    SectorTitle, Pal.AccentCyan);

  ApplyConsoleFont(ABmp, Typo.SizeMicro, True, False);
  DrawTextTruncated(ABmp, FBounds.Left + 18, FBounds.Top + 32, 180,
    TurnLabel, Pal.TextSecondary);
end;

function TTopBarRenderer.RenderNavTabs(ABmp: TBGRABitmap;
  AGameState: TGameState; AStartX: Integer): Integer;
var
  Pal: TThemePalette;
  X, Y, H, BtnW: Integer;
  R: TRect;
  HasActiveVote: Boolean;
  SenateAccent: TBGRAPixel;
  SenateSub: string;
begin
  Pal := GameTheme.Palette;
  X := AStartX;
  Y := FBounds.Top + 11;
  H := Min(36, Max(24, RectHeightI(FBounds) - 22));

  BtnW := 86;
  R := MakeRectI(X, Y, BtnW, H);
  DrawTacticalButton(ABmp, R, 'SECTOR', Pal.AccentCyan,
    FHoveredKind = tbhkViewSector, FActiveTab = tbtSector, False, '[1]');
  RegisterHitBox(R, tbhkViewSector);
  Inc(X, BtnW + 5);

  BtnW := 96;
  R := MakeRectI(X, Y, BtnW, H);
  DrawTacticalButton(ABmp, R, 'BLUEPRINTS', Pal.AccentTeal,
    FHoveredKind = tbhkViewBlueprint, FActiveTab = tbtBlueprint, False, '[2]');
  RegisterHitBox(R, tbhkViewBlueprint);
  Inc(X, BtnW + 5);

  HasActiveVote := (AGameState <> nil) and (AGameState.ActiveResolutionID <> '');
  if HasActiveVote then
  begin
    SenateAccent := Pal.AccentAmber;
    SenateSub := 'VOTE!';
  end
  else
  begin
    SenateAccent := Pal.AccentCyan;
    SenateSub := '[3]';
  end;

  BtnW := 84;
  R := MakeRectI(X, Y, BtnW, H);
  DrawTacticalButton(ABmp, R, 'SENATE', SenateAccent,
    FHoveredKind = tbhkViewSenate, FActiveTab = tbtSenate, False, SenateSub);
  RegisterHitBox(R, tbhkViewSenate);
  Inc(X, BtnW + 5);

  BtnW := 82;
  R := MakeRectI(X, Y, BtnW, H);
  DrawTacticalButton(ABmp, R, 'TECH', Pal.AccentPurple,
    FHoveredKind = tbhkViewTech, FActiveTab = tbtTech, False, '[4]');
  RegisterHitBox(R, tbhkViewTech);
  Inc(X, BtnW + 14);

  Result := X;
end;

procedure TTopBarRenderer.RenderResourceStrip(ABmp: TBGRABitmap;
  APlayer: TFaction; AStartX, AMaxRightX: Integer);
var
  Pal: TThemePalette;
  Typo: TThemeTypography;
  CredCol, NetCredCol, CmdCol: TBGRAPixel;
  Y0: Integer;
begin
  if (APlayer = nil) or (AStartX + 380 > AMaxRightX) then
    Exit;

  Pal := GameTheme.Palette;
  Typo := GameTheme.Typography;
  Y0 := FBounds.Top;

  ABmp.DrawVertLine(AStartX - 6, Y0 + 10, FBounds.Bottom - 10, Pal.BorderSubtle);

  ApplyConsoleFont(ABmp, Typo.SizeMicro, False, False);
  DrawTextLeft(ABmp, AStartX,       Y0 + 10, 'CREDITS',  Pal.TextMuted);
  DrawTextLeft(ABmp, AStartX + 86,  Y0 + 10, 'ALLOY',    Pal.TextMuted);
  DrawTextLeft(ABmp, AStartX + 166, Y0 + 10, 'RESEARCH', Pal.TextMuted);
  DrawTextLeft(ABmp, AStartX + 250, Y0 + 10, 'COMMAND',  Pal.TextMuted);
  DrawTextLeft(ABmp, AStartX + 324, Y0 + 10, 'LEVERAGE', Pal.TextMuted);

  if APlayer.Credits < 0.0 then
    CredCol := Pal.AccentCrimson
  else
    CredCol := Pal.AccentGold;

  if APlayer.NetCreditsPerTurn < 0.0 then
    NetCredCol := Pal.AccentCrimson
  else
    NetCredCol := Pal.TextSecondary;

  if APlayer.IsOverCommandCapacity then
    CmdCol := Pal.AccentCrimson
  else
    CmdCol := Pal.AccentEmerald;

  ApplyConsoleFont(ABmp, Typo.SizeSmall, True, False);
  DrawTextLeft(ABmp, AStartX,       Y0 + 24, Format('%.0f', [APlayer.Credits]),  CredCol);
  DrawTextLeft(ABmp, AStartX + 86,  Y0 + 24, Format('%.0f', [APlayer.Alloy]),    Pal.AccentCyan);
  DrawTextLeft(ABmp, AStartX + 166, Y0 + 24, Format('%.0f', [APlayer.Research]), Pal.AccentPurple);
  DrawTextLeft(ABmp, AStartX + 250, Y0 + 24,
    Format('%d/%d', [APlayer.CommandUsed, APlayer.CommandCapacity]), CmdCol);
  DrawTextLeft(ABmp, AStartX + 324, Y0 + 24, IntToStr(APlayer.Leverage), Pal.AccentAmber);

  ApplyConsoleFont(ABmp, Typo.SizeMicro, False, False);
  DrawTextLeft(ABmp, AStartX,       Y0 + 40, Format('%+.0f/T', [APlayer.NetCreditsPerTurn]),  NetCredCol);
  DrawTextLeft(ABmp, AStartX + 86,  Y0 + 40, Format('%+.0f/T', [APlayer.NetAlloyPerTurn]),    Pal.TextSecondary);
  DrawTextLeft(ABmp, AStartX + 166, Y0 + 40, Format('%+.0f/T', [APlayer.NetResearchPerTurn]), Pal.TextSecondary);
  DrawTextLeft(ABmp, AStartX + 324, Y0 + 40, Format('+%d/T',   [APlayer.NetLeveragePerTurn]), Pal.TextSecondary);
end;

procedure TTopBarRenderer.RenderActionControls(ABmp: TBGRABitmap;
  AGameState: TGameState);
var
  Pal: TThemePalette;
  RightX, Y0, BtnW, NextTurn: Integer;
  R: TRect;
  CanExecute: Boolean;
  MuteCap: string;
  MuteCol: TBGRAPixel;
begin
  Pal := GameTheme.Palette;
  RightX := FBounds.Right - 10;
  Y0 := FBounds.Top;

  if AGameState <> nil then
  begin
    NextTurn := AGameState.CurrentTurn + 1;
    CanExecute := (not FIsProcessingTurn) and AGameState.IsGameActive;
  end
  else
  begin
    NextTurn := 1;
    CanExecute := False;
  end;

  BtnW := 132;
  R := MakeRectI(RightX - BtnW, Y0 + 9, BtnW, 40);
  DrawTacticalButton(
    ABmp,
    R,
    'EXECUTE TURN',
    Pal.AccentEmerald,
    FHoveredKind = tbhkExecuteTurn,
    FIsProcessingTurn,
    not CanExecute,
    Format('NEXT: T-%d', [NextTurn])
  );
  RegisterHitBox(R, tbhkExecuteTurn, not CanExecute);
  Dec(RightX, BtnW + 8);

  if FAudioMuted then
  begin
    MuteCap := 'MUTE';
    MuteCol := Pal.AccentCrimson;
  end
  else
  begin
    MuteCap := 'SFX';
    MuteCol := Pal.TextSecondary;
  end;
  R := MakeRectI(RightX - 46, Y0 + 13, 46, 32);
  DrawTacticalButton(ABmp, R, MuteCap, MuteCol,
    FHoveredKind = tbhkToggleMute, FAudioMuted, False);
  RegisterHitBox(R, tbhkToggleMute);
  Dec(RightX, 50);

  R := MakeRectI(RightX - 48, Y0 + 13, 48, 32);
  DrawTacticalButton(ABmp, R, 'NEW', Pal.AccentAmber,
    FHoveredKind = tbhkNewCampaign, False, False);
  RegisterHitBox(R, tbhkNewCampaign);
  Dec(RightX, 52);

  R := MakeRectI(RightX - 48, Y0 + 13, 48, 32);
  DrawTacticalButton(ABmp, R, 'LOAD', Pal.TextSecondary,
    FHoveredKind = tbhkQuickLoad, False, not FHasSavedGame);
  RegisterHitBox(R, tbhkQuickLoad, not FHasSavedGame);
  Dec(RightX, 52);

  R := MakeRectI(RightX - 48, Y0 + 13, 48, 32);
  DrawTacticalButton(ABmp, R, 'SAVE', Pal.AccentCyan,
    FHoveredKind = tbhkQuickSave, False, False);
  RegisterHitBox(R, tbhkQuickSave);
end;

procedure TTopBarRenderer.Render(ABmp: TBGRABitmap; AGameState: TGameState;
  const ABounds: TRect);
var
  Pal: TThemePalette;
  Player: TFaction;
  AfterTabsX: Integer;
begin
  FBounds := ABounds;
  ClearHitBoxes;

  if ABmp = nil then
    Exit;

  Pal := GameTheme.Palette;

  ABmp.FillRect(FBounds, Pal.BgPanelHeader, dmSet);
  ABmp.DrawHorizLine(FBounds.Left, FBounds.Bottom - 1,
    FBounds.Right - 1, Pal.BorderActive);

  RenderBrandBlock(ABmp, AGameState);
  AfterTabsX := RenderNavTabs(ABmp, AGameState, FBounds.Left + 206);

  Player := nil;
  if AGameState <> nil then
    Player := AGameState.GetPlayerFaction;

  RenderResourceStrip(ABmp, Player, AfterTabsX, FBounds.Right - 360);
  RenderActionControls(ABmp, AGameState);
end;

function TTopBarRenderer.HitTest(AX, AY: Integer): TTopBarHitKind;
var
  I: Integer;
begin
  Result := tbhkNone;
  if not PtInRectI(FBounds, AX, AY) then
    Exit;

  for I := High(FHitBoxes) downto 0 do
  begin
    if PtInRectI(FHitBoxes[I].Rect, AX, AY) then
    begin
      if not FHitBoxes[I].Disabled then
        Result := FHitBoxes[I].Kind;
      Exit;
    end;
  end;
end;

function TTopBarRenderer.UpdateHover(AX, AY: Integer): Boolean;
var
  NewKind: TTopBarHitKind;
begin
  NewKind := HitTest(AX, AY);
  Result := NewKind <> FHoveredKind;
  FHoveredKind := NewKind;
end;

procedure TTopBarRenderer.ClearHover;
begin
  FHoveredKind := tbhkNone;
end;

end.

