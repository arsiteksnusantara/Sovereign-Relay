unit uTheme;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Graphics, fpjson, jsonparser, BGRABitmapTypes, uConstants;

type
  TThemeMeta = record
    ThemeName: string;
    Version: string;
    Description: string;
  end;

  TThemePalette = record
    BgVoid: TBGRAPixel;
    BgBase: TBGRAPixel;
    BgPanel: TBGRAPixel;
    BgPanelHeader: TBGRAPixel;
    BgCard: TBGRAPixel;
    BgCardHover: TBGRAPixel;
    BgInput: TBGRAPixel;

    BorderSubtle: TBGRAPixel;
    BorderDefault: TBGRAPixel;
    BorderActive: TBGRAPixel;
    BorderAmber: TBGRAPixel;
    BorderEmerald: TBGRAPixel;
    BorderCrimson: TBGRAPixel;

    TextPrimary: TBGRAPixel;
    TextSecondary: TBGRAPixel;
    TextMuted: TBGRAPixel;
    TextInverse: TBGRAPixel;

    AccentCyan: TBGRAPixel;
    AccentCyanGlow: TBGRAPixel;
    AccentTeal: TBGRAPixel;
    AccentEmerald: TBGRAPixel;
    AccentAmber: TBGRAPixel;
    AccentGold: TBGRAPixel;
    AccentCrimson: TBGRAPixel;
    AccentPurple: TBGRAPixel;

    StatusCriticalBg: TBGRAPixel;
    StatusCriticalBorder: TBGRAPixel;
    StatusCriticalText: TBGRAPixel;

    StatusWarningBg: TBGRAPixel;
    StatusWarningBorder: TBGRAPixel;
    StatusWarningText: TBGRAPixel;

    StatusSuccessBg: TBGRAPixel;
    StatusSuccessBorder: TBGRAPixel;
    StatusSuccessText: TBGRAPixel;

    StatusInfoBg: TBGRAPixel;
    StatusInfoBorder: TBGRAPixel;
    StatusInfoText: TBGRAPixel;
  end;

  TThemeRadar = record
    BgSpace: TBGRAPixel;
    GridMajor: TBGRAPixel;
    GridMinor: TBGRAPixel;
    Crosshair: TBGRAPixel;
    SubspaceLane: TBGRAPixel;
    SubspaceLaneActive: TBGRAPixel;
    RelayRingActive: TBGRAPixel;
    RelayRingDegraded: TBGRAPixel;
    RelayRingOffline: TBGRAPixel;
    CoreWorld: TBGRAPixel;
    SystemFriendly: TBGRAPixel;
    SystemNeutral: TBGRAPixel;
    SystemContested: TBGRAPixel;
    SystemHostile: TBGRAPixel;
    FleetFriendly: TBGRAPixel;
    FleetHostile: TBGRAPixel;
    VectorFriendly: TBGRAPixel;
    VectorHostile: TBGRAPixel;
    Anomaly: TBGRAPixel;
    LatencyBoundary: TBGRAPixel;
  end;

  TThemeBlueprint = record
    BgGrid: TBGRAPixel;
    GridLineMinor: TBGRAPixel;
    GridLineMajor: TBGRAPixel;
    HullOutline: TBGRAPixel;
    HullFill: TBGRAPixel;
    SlotEmpty: TBGRAPixel;
    SlotOccupied: TBGRAPixel;
    SlotInvalid: TBGRAPixel;
    CategoryWeapon: TBGRAPixel;
    CategoryDefense: TBGRAPixel;
    CategoryUtility: TBGRAPixel;
    ThermalZone: TBGRAPixel;
  end;

  TThemeTypography = record
    FontPrimary: string;
    FontFallback: string;
    FontHeader: string;
    SizeTitle: Integer;
    SizeSection: Integer;
    SizeSubtitle: Integer;
    SizeBody: Integer;
    SizeSmall: Integer;
    SizeMicro: Integer;
  end;

  TThemeLayout = record
    TopBarHeight: Integer;
    LeftPanelWidth: Integer;
    RightPanelWidth: Integer;
    OuterMargin: Integer;
    PanelGap: Integer;
    PanelPadding: Integer;
    CardSpacing: Integer;
    ButtonHeight: Integer;
    ExecuteButtonHeight: Integer;
    BracketLength: Integer;
    BorderThickness: Integer;
    ScanlineAlpha: Byte;
  end;

  { TThemeManager }

  TThemeManager = class
  private
    FMeta: TThemeMeta;
    FPalette: TThemePalette;
    FRadar: TThemeRadar;
    FBlueprint: TThemeBlueprint;
    FTypography: TThemeTypography;
    FLayout: TThemeLayout;
    FLoadedFromFile: Boolean;
    FSourceFile: string;

    function ReadColor(AObj: TJSONObject; const AKey: string;
      const ADefault: TBGRAPixel): TBGRAPixel;
    function ReadStr(AObj: TJSONObject; const AKey, ADefault: string): string;
    function ReadInt(AObj: TJSONObject; const AKey: string;
      ADefault: Integer): Integer;

    procedure ParseMeta(AObj: TJSONObject);
    procedure ParsePalette(AObj: TJSONObject);
    procedure ParseRadar(AObj: TJSONObject);
    procedure ParseBlueprint(AObj: TJSONObject);
    procedure ParseTypography(AObj: TJSONObject);
    procedure ParseLayout(AObj: TJSONObject);
  public
    constructor Create;
    procedure LoadDefaults;
    function LoadFromFile(const AFileName: string): Boolean;

    procedure GetSeverityColors(const ASeverity: string;
      out ABg, ABorder, AText: TBGRAPixel);
    function GetRelayStatusColor(const AStatus: string): TBGRAPixel;

    property Meta: TThemeMeta read FMeta;
    property Palette: TThemePalette read FPalette;
    property Radar: TThemeRadar read FRadar;
    property Blueprint: TThemeBlueprint read FBlueprint;
    property Typography: TThemeTypography read FTypography;
    property Layout: TThemeLayout read FLayout;
    property LoadedFromFile: Boolean read FLoadedFromFile;
    property SourceFile: string read FSourceFile;
  end;

function HexToBGRA(const AHex: string; const ADefault: TBGRAPixel;
  AAlpha: Byte = 255): TBGRAPixel;
function WithAlpha(const APixel: TBGRAPixel; AAlpha: Byte): TBGRAPixel;
function BGRAPixelToTColor(const APixel: TBGRAPixel): TColor;
function GameTheme: TThemeManager;

implementation

var
  GThemeInstance: TThemeManager = nil;

function HexToBGRA(const AHex: string; const ADefault: TBGRAPixel;
  AAlpha: Byte): TBGRAPixel;
var
  S: string;
  R, G, B, A: Integer;
begin
  Result := ADefault;
  S := Trim(AHex);
  if S = '' then
    Exit;

  if S[1] = '#' then
    Delete(S, 1, 1);

  if Length(S) = 6 then
  begin
    R := StrToIntDef('$' + Copy(S, 1, 2), -1);
    G := StrToIntDef('$' + Copy(S, 3, 2), -1);
    B := StrToIntDef('$' + Copy(S, 5, 2), -1);
    if (R >= 0) and (G >= 0) and (B >= 0) then
      Result := BGRA(Byte(R), Byte(G), Byte(B), AAlpha);
  end
  else if Length(S) = 8 then
  begin
    R := StrToIntDef('$' + Copy(S, 1, 2), -1);
    G := StrToIntDef('$' + Copy(S, 3, 2), -1);
    B := StrToIntDef('$' + Copy(S, 5, 2), -1);
    A := StrToIntDef('$' + Copy(S, 7, 2), -1);
    if (R >= 0) and (G >= 0) and (B >= 0) and (A >= 0) then
      Result := BGRA(Byte(R), Byte(G), Byte(B), Byte(A));
  end;
end;

function WithAlpha(const APixel: TBGRAPixel; AAlpha: Byte): TBGRAPixel;
begin
  Result := APixel;
  Result.alpha := AAlpha;
end;

function BGRAPixelToTColor(const APixel: TBGRAPixel): TColor;
begin
  Result := RGBToColor(APixel.red, APixel.green, APixel.blue);
end;

function GameTheme: TThemeManager;
begin
  if GThemeInstance = nil then
    GThemeInstance := TThemeManager.Create;
  Result := GThemeInstance;
end;

{ TThemeManager }

constructor TThemeManager.Create;
begin
  inherited Create;
  FLoadedFromFile := False;
  FSourceFile := '';
  LoadDefaults;
end;

procedure TThemeManager.LoadDefaults;
begin
  FMeta.ThemeName := 'Sovereign Tactical Dark';
  FMeta.Version := '1.0.0';
  FMeta.Description := 'Hard Sci-Fi Military Command Console Palette';

  with FPalette do
  begin
    BgVoid := BGRA(7, 12, 18, 255);
    BgBase := BGRA(10, 17, 24, 255);
    BgPanel := BGRA(14, 23, 33, 255);
    BgPanelHeader := BGRA(18, 30, 43, 255);
    BgCard := BGRA(19, 32, 46, 255);
    BgCardHover := BGRA(24, 41, 59, 255);
    BgInput := BGRA(9, 16, 23, 255);

    { Border lembut — slate-blue muted agar tidak menyilaukan }
    BorderSubtle  := BGRA(24, 38, 52, 255);
    BorderDefault := BGRA(34, 52, 70, 255);
    BorderActive  := BGRA(52, 92, 118, 255);
    BorderAmber   := BGRA(148, 96, 32, 255);
    BorderEmerald := BGRA(38, 118, 86, 255);
    BorderCrimson := BGRA(138, 48, 56, 255);

    TextPrimary     := BGRA(242, 248, 255, 255);  { Putih es terang }
    TextSecondary   := BGRA(206, 222, 238, 255);  { Biru-abu terang, jauh lebih terbaca }
    TextMuted       := BGRA(164, 185, 206, 255);  { Tidak lagi tenggelam/terlalu gelap }
    TextInverse     := BGRA(7, 12, 18, 255);

    AccentCyan := BGRA(56, 189, 248, 255);
    AccentCyanGlow := BGRA(0, 229, 255, 255);
    AccentTeal := BGRA(45, 212, 191, 255);
    AccentEmerald := BGRA(34, 197, 94, 255);
    AccentAmber := BGRA(245, 158, 11, 255);
    AccentGold := BGRA(234, 179, 8, 255);
    AccentCrimson := BGRA(239, 68, 68, 255);
    AccentPurple := BGRA(168, 85, 247, 255);

    StatusCriticalBg     := BGRA(38, 17, 22, 255);
    StatusCriticalBorder := BGRA(138, 48, 56, 255);
    StatusCriticalText   := BGRA(248, 113, 113, 255);

    StatusWarningBg      := BGRA(38, 28, 17, 255);
    StatusWarningBorder  := BGRA(148, 102, 36, 255);
    StatusWarningText    := BGRA(251, 191, 36, 255);

    StatusSuccessBg      := BGRA(15, 36, 29, 255);
    StatusSuccessBorder  := BGRA(38, 118, 86, 255);
    StatusSuccessText    := BGRA(52, 211, 153, 255);

    StatusInfoBg         := BGRA(14, 32, 46, 255);
    StatusInfoBorder     := BGRA(46, 98, 128, 255);
    StatusInfoText       := BGRA(125, 211, 252, 255);
  end;

  with FRadar do
  begin
    BgSpace := BGRA(6, 11, 16, 255);
    GridMajor := BGRA(23, 39, 56, 255);
    GridMinor := BGRA(15, 27, 38, 255);
    Crosshair := BGRA(37, 61, 84, 255);
    SubspaceLane := BGRA(36, 59, 82, 255);
    SubspaceLaneActive := BGRA(56, 189, 248, 255);
    RelayRingActive := BGRA(56, 189, 248, 255);
    RelayRingDegraded := BGRA(245, 158, 11, 255);
    RelayRingOffline := BGRA(239, 68, 68, 255);
    CoreWorld := BGRA(56, 189, 248, 255);
    SystemFriendly := BGRA(34, 197, 94, 255);
    SystemNeutral := BGRA(148, 163, 184, 255);
    SystemContested := BGRA(245, 158, 11, 255);
    SystemHostile := BGRA(239, 68, 68, 255);
    FleetFriendly := BGRA(56, 189, 248, 255);
    FleetHostile := BGRA(239, 68, 68, 255);
    VectorFriendly := BGRA(125, 211, 252, 255);
    VectorHostile := BGRA(248, 113, 113, 255);
    Anomaly := BGRA(168, 85, 247, 255);
    LatencyBoundary := BGRA(51, 65, 85, 255);
  end;

  with FBlueprint do
  begin
    BgGrid := BGRA(8, 18, 30, 255);
    GridLineMinor := BGRA(16, 35, 56, 255);
    GridLineMajor := BGRA(25, 53, 84, 255);
    HullOutline := BGRA(56, 189, 248, 255);
    HullFill := BGRA(13, 30, 48, 255);
    SlotEmpty := BGRA(18, 38, 60, 255);
    SlotOccupied := BGRA(27, 59, 92, 255);
    SlotInvalid := BGRA(69, 21, 27, 255);
    CategoryWeapon := BGRA(239, 68, 68, 255);
    CategoryDefense := BGRA(56, 189, 248, 255);
    CategoryUtility := BGRA(245, 158, 11, 255);
    ThermalZone := BGRA(249, 115, 22, 255);
  end;

  with FTypography do
  begin
    FontPrimary := 'Consolas';
    FontFallback := 'Courier New';
    FontHeader := 'Segoe UI';
    SizeTitle := 16;
    SizeSection := 13;
    SizeSubtitle := 11;
    SizeBody := 11;
    SizeSmall := 10;
    SizeMicro := 9;
  end;

  with FLayout do
  begin
    TopBarHeight := UI_TOP_BAR_HEIGHT;
    LeftPanelWidth := UI_LEFT_PANEL_WIDTH;
    RightPanelWidth := UI_RIGHT_PANEL_WIDTH;
    OuterMargin := UI_OUTER_MARGIN;
    PanelGap := UI_PANEL_GAP;
    PanelPadding := UI_PANEL_PADDING;
    CardSpacing := UI_CARD_SPACING;
    ButtonHeight := UI_BUTTON_HEIGHT;
    ExecuteButtonHeight := UI_EXECUTE_BUTTON_HEIGHT;
    BracketLength := UI_BRACKET_LENGTH;
    BorderThickness := UI_BORDER_THICKNESS;
    ScanlineAlpha := UI_SCANLINE_ALPHA;
  end;
end;

function TThemeManager.ReadColor(AObj: TJSONObject; const AKey: string;
  const ADefault: TBGRAPixel): TBGRAPixel;
var
  Data: TJSONData;
begin
  Result := ADefault;
  if AObj = nil then
    Exit;
  Data := AObj.Find(AKey);
  if (Data <> nil) and (Data.JSONType = jtString) then
    Result := HexToBGRA(Data.AsString, ADefault);
end;

function TThemeManager.ReadStr(AObj: TJSONObject;
  const AKey, ADefault: string): string;
var
  Data: TJSONData;
begin
  Result := ADefault;
  if AObj = nil then
    Exit;
  Data := AObj.Find(AKey);
  if (Data <> nil) and (Data.JSONType = jtString) then
    Result := Data.AsString;
end;

function TThemeManager.ReadInt(AObj: TJSONObject; const AKey: string;
  ADefault: Integer): Integer;
var
  Data: TJSONData;
begin
  Result := ADefault;
  if AObj = nil then
    Exit;
  Data := AObj.Find(AKey);
  if (Data <> nil) and (Data.JSONType in [jtNumber]) then
    Result := Data.AsInteger;
end;

procedure TThemeManager.ParseMeta(AObj: TJSONObject);
begin
  if AObj = nil then
    Exit;
  FMeta.ThemeName := ReadStr(AObj, 'theme_name', FMeta.ThemeName);
  FMeta.Version := ReadStr(AObj, 'version', FMeta.Version);
  FMeta.Description := ReadStr(AObj, 'description', FMeta.Description);
end;

procedure TThemeManager.ParsePalette(AObj: TJSONObject);
begin
  if AObj = nil then
    Exit;
  with FPalette do
  begin
    BgVoid := ReadColor(AObj, 'bg_void', BgVoid);
    BgBase := ReadColor(AObj, 'bg_base', BgBase);
    BgPanel := ReadColor(AObj, 'bg_panel', BgPanel);
    BgPanelHeader := ReadColor(AObj, 'bg_panel_header', BgPanelHeader);
    BgCard := ReadColor(AObj, 'bg_card', BgCard);
    BgCardHover := ReadColor(AObj, 'bg_card_hover', BgCardHover);
    BgInput := ReadColor(AObj, 'bg_input', BgInput);

    BorderSubtle := ReadColor(AObj, 'border_subtle', BorderSubtle);
    BorderDefault := ReadColor(AObj, 'border_default', BorderDefault);
    BorderActive := ReadColor(AObj, 'border_active', BorderActive);
    BorderAmber := ReadColor(AObj, 'border_amber', BorderAmber);
    BorderEmerald := ReadColor(AObj, 'border_emerald', BorderEmerald);
    BorderCrimson := ReadColor(AObj, 'border_crimson', BorderCrimson);

    TextPrimary := ReadColor(AObj, 'text_primary', TextPrimary);
    TextSecondary := ReadColor(AObj, 'text_secondary', TextSecondary);
    TextMuted := ReadColor(AObj, 'text_muted', TextMuted);
    TextInverse := ReadColor(AObj, 'text_inverse', TextInverse);

    AccentCyan := ReadColor(AObj, 'accent_cyan', AccentCyan);
    AccentCyanGlow := ReadColor(AObj, 'accent_cyan_glow', AccentCyanGlow);
    AccentTeal := ReadColor(AObj, 'accent_teal', AccentTeal);
    AccentEmerald := ReadColor(AObj, 'accent_emerald', AccentEmerald);
    AccentAmber := ReadColor(AObj, 'accent_amber', AccentAmber);
    AccentGold := ReadColor(AObj, 'accent_gold', AccentGold);
    AccentCrimson := ReadColor(AObj, 'accent_crimson', AccentCrimson);
    AccentPurple := ReadColor(AObj, 'accent_purple', AccentPurple);

    StatusCriticalBg := ReadColor(AObj, 'status_critical_bg', StatusCriticalBg);
    StatusCriticalBorder := ReadColor(AObj, 'status_critical_border', StatusCriticalBorder);
    StatusCriticalText := ReadColor(AObj, 'status_critical_text', StatusCriticalText);

    StatusWarningBg := ReadColor(AObj, 'status_warning_bg', StatusWarningBg);
    StatusWarningBorder := ReadColor(AObj, 'status_warning_border', StatusWarningBorder);
    StatusWarningText := ReadColor(AObj, 'status_warning_text', StatusWarningText);

    StatusSuccessBg := ReadColor(AObj, 'status_success_bg', StatusSuccessBg);
    StatusSuccessBorder := ReadColor(AObj, 'status_success_border', StatusSuccessBorder);
    StatusSuccessText := ReadColor(AObj, 'status_success_text', StatusSuccessText);

    StatusInfoBg := ReadColor(AObj, 'status_info_bg', StatusInfoBg);
    StatusInfoBorder := ReadColor(AObj, 'status_info_border', StatusInfoBorder);
    StatusInfoText := ReadColor(AObj, 'status_info_text', StatusInfoText);
  end;
end;

procedure TThemeManager.ParseRadar(AObj: TJSONObject);
begin
  if AObj = nil then
    Exit;
  with FRadar do
  begin
    BgSpace := ReadColor(AObj, 'bg_space', BgSpace);
    GridMajor := ReadColor(AObj, 'grid_major', GridMajor);
    GridMinor := ReadColor(AObj, 'grid_minor', GridMinor);
    Crosshair := ReadColor(AObj, 'crosshair', Crosshair);
    SubspaceLane := ReadColor(AObj, 'subspace_lane', SubspaceLane);
    SubspaceLaneActive := ReadColor(AObj, 'subspace_lane_active', SubspaceLaneActive);
    RelayRingActive := ReadColor(AObj, 'relay_ring_active', RelayRingActive);
    RelayRingDegraded := ReadColor(AObj, 'relay_ring_degraded', RelayRingDegraded);
    RelayRingOffline := ReadColor(AObj, 'relay_ring_offline', RelayRingOffline);
    CoreWorld := ReadColor(AObj, 'core_world', CoreWorld);
    SystemFriendly := ReadColor(AObj, 'system_friendly', SystemFriendly);
    SystemNeutral := ReadColor(AObj, 'system_neutral', SystemNeutral);
    SystemContested := ReadColor(AObj, 'system_contested', SystemContested);
    SystemHostile := ReadColor(AObj, 'system_hostile', SystemHostile);
    FleetFriendly := ReadColor(AObj, 'fleet_friendly', FleetFriendly);
    FleetHostile := ReadColor(AObj, 'fleet_hostile', FleetHostile);
    VectorFriendly := ReadColor(AObj, 'vector_friendly', VectorFriendly);
    VectorHostile := ReadColor(AObj, 'vector_hostile', VectorHostile);
    Anomaly := ReadColor(AObj, 'anomaly', Anomaly);
    LatencyBoundary := ReadColor(AObj, 'latency_boundary', LatencyBoundary);
  end;
end;

procedure TThemeManager.ParseBlueprint(AObj: TJSONObject);
begin
  if AObj = nil then
    Exit;
  with FBlueprint do
  begin
    BgGrid := ReadColor(AObj, 'bg_grid', BgGrid);
    GridLineMinor := ReadColor(AObj, 'grid_line_minor', GridLineMinor);
    GridLineMajor := ReadColor(AObj, 'grid_line_major', GridLineMajor);
    HullOutline := ReadColor(AObj, 'hull_outline', HullOutline);
    HullFill := ReadColor(AObj, 'hull_fill', HullFill);
    SlotEmpty := ReadColor(AObj, 'slot_empty', SlotEmpty);
    SlotOccupied := ReadColor(AObj, 'slot_occupied', SlotOccupied);
    SlotInvalid := ReadColor(AObj, 'slot_invalid', SlotInvalid);
    CategoryWeapon := ReadColor(AObj, 'category_weapon', CategoryWeapon);
    CategoryDefense := ReadColor(AObj, 'category_defense', CategoryDefense);
    CategoryUtility := ReadColor(AObj, 'category_utility', CategoryUtility);
    ThermalZone := ReadColor(AObj, 'thermal_zone', ThermalZone);
  end;
end;

procedure TThemeManager.ParseTypography(AObj: TJSONObject);
begin
  if AObj = nil then
    Exit;
  with FTypography do
  begin
    FontPrimary := ReadStr(AObj, 'font_primary', FontPrimary);
    FontFallback := ReadStr(AObj, 'font_fallback', FontFallback);
    FontHeader := ReadStr(AObj, 'font_header', FontHeader);
    SizeTitle := ReadInt(AObj, 'size_title', SizeTitle);
    SizeSection := ReadInt(AObj, 'size_section', SizeSection);
    SizeSubtitle := ReadInt(AObj, 'size_subtitle', SizeSubtitle);
    SizeBody := ReadInt(AObj, 'size_body', SizeBody);
    SizeSmall := ReadInt(AObj, 'size_small', SizeSmall);
    SizeMicro := ReadInt(AObj, 'size_micro', SizeMicro);
  end;
end;

procedure TThemeManager.ParseLayout(AObj: TJSONObject);
var
  AlphaVal: Integer;
begin
  if AObj = nil then
    Exit;
  with FLayout do
  begin
    TopBarHeight := ReadInt(AObj, 'top_bar_height', TopBarHeight);
    LeftPanelWidth := ReadInt(AObj, 'left_panel_width', LeftPanelWidth);
    RightPanelWidth := ReadInt(AObj, 'right_panel_width', RightPanelWidth);
    OuterMargin := ReadInt(AObj, 'outer_margin', OuterMargin);
    PanelGap := ReadInt(AObj, 'panel_gap', PanelGap);
    PanelPadding := ReadInt(AObj, 'panel_padding', PanelPadding);
    CardSpacing := ReadInt(AObj, 'card_spacing', CardSpacing);
    ButtonHeight := ReadInt(AObj, 'button_height', ButtonHeight);
    ExecuteButtonHeight := ReadInt(AObj, 'execute_button_height', ExecuteButtonHeight);
    BracketLength := ReadInt(AObj, 'bracket_length', BracketLength);
    BorderThickness := ReadInt(AObj, 'border_thickness', BorderThickness);
    AlphaVal := ReadInt(AObj, 'scanline_alpha', ScanlineAlpha);
    if AlphaVal < 0 then
      AlphaVal := 0
    else if AlphaVal > 255 then
      AlphaVal := 255;
    ScanlineAlpha := Byte(AlphaVal);
  end;
end;

function TThemeManager.LoadFromFile(const AFileName: string): Boolean;
var
  Stream: TFileStream;
  RootData: TJSONData;
  RootObj: TJSONObject;
begin
  Result := False;
  LoadDefaults;

  if not FileExists(AFileName) then
    Exit;

  RootData := nil;
  Stream := nil;
  try
    try
      Stream := TFileStream.Create(AFileName, fmOpenRead or fmShareDenyNone);
      RootData := GetJSON(Stream);
      if (RootData <> nil) and (RootData.JSONType = jtObject) then
      begin
        RootObj := TJSONObject(RootData);
        ParseMeta(RootObj.Find('meta') as TJSONObject);
        ParsePalette(RootObj.Find('palette') as TJSONObject);
        ParseRadar(RootObj.Find('radar') as TJSONObject);
        ParseBlueprint(RootObj.Find('blueprint') as TJSONObject);
        ParseTypography(RootObj.Find('typography') as TJSONObject);
        ParseLayout(RootObj.Find('layout') as TJSONObject);
        FLoadedFromFile := True;
        FSourceFile := AFileName;
        Result := True;
      end;
    except
      LoadDefaults;
      FLoadedFromFile := False;
      Result := False;
    end;
  finally
    FreeAndNil(RootData);
    FreeAndNil(Stream);
  end;
end;

procedure TThemeManager.GetSeverityColors(const ASeverity: string;
  out ABg, ABorder, AText: TBGRAPixel);
var
  Key: string;
begin
  Key := UpperCase(Trim(ASeverity));
  if Key = SEVERITY_CRITICAL then
  begin
    ABg := FPalette.StatusCriticalBg;
    ABorder := FPalette.StatusCriticalBorder;
    AText := FPalette.StatusCriticalText;
  end
  else if Key = SEVERITY_WARNING then
  begin
    ABg := FPalette.StatusWarningBg;
    ABorder := FPalette.StatusWarningBorder;
    AText := FPalette.StatusWarningText;
  end
  else if Key = SEVERITY_SUCCESS then
  begin
    ABg := FPalette.StatusSuccessBg;
    ABorder := FPalette.StatusSuccessBorder;
    AText := FPalette.StatusSuccessText;
  end
  else
  begin
    ABg := FPalette.StatusInfoBg;
    ABorder := FPalette.StatusInfoBorder;
    AText := FPalette.StatusInfoText;
  end;
end;

function TThemeManager.GetRelayStatusColor(const AStatus: string): TBGRAPixel;
var
  Key: string;
begin
  Key := UpperCase(Trim(AStatus));
  if Key = STATUS_RELAY_ACTIVE then
    Result := FRadar.RelayRingActive
  else if Key = STATUS_RELAY_DEGRADED then
    Result := FRadar.RelayRingDegraded
  else
    Result := FRadar.RelayRingOffline;
end;

finalization
  FreeAndNil(GThemeInstance);

end.
