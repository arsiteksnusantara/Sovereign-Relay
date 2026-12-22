unit uMainForm;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, Math, Forms, Controls, Graphics, Dialogs,
  ExtCtrls, LCLType, Menus,
  BGRABitmap, BGRABitmapTypes,UnitAbout,
  uConstants, uTypes, uTheme, uGameState,
  uStarSystem, uRelayNode, uGovernor, uShipBlueprint,
  uFleet, uFaction, uTelemetryReport, uSenateResolution,
  uJsonLoader, uDatabaseManager, uSaveLoadManager, uAudioManager,
  uBlueprintValidator, uTurnProcessor,
  uRenderHelpers, uTelemetryInboxRenderer, uSectorInspectorRenderer,
  uBlueprintRenderer, uSenateRenderer, uTechRenderer;

type
  TConsoleViewMode = (
    cvmSectorMap,
    cvmBlueprint,
    cvmSenate,
    cvmTechTree
  );

  THudButtonKind = (
    hbkNone,
    hbkViewSector,
    hbkViewBlueprint,
    hbkViewSenate,
    hbkViewTech,
    hbkQuickSave,
    hbkQuickLoad,
    hbkNewCampaign,
    hbkToggleMute,
    hbkExecuteTurn,
    hbkResetRadar,
    hbkModalNewGame,
    hbkModalDismiss
  );

  THudHitBox = record
    Rect: TRect;
    Kind: THudButtonKind;
    Disabled: Boolean;
  end;

  { TMainForm }

  TMainForm = class(TForm)
    MainMenu1: TMainMenu;
    MenuItem1: TMenuItem;
    MenuItem2: TMenuItem;
    MenuItem3: TMenuItem;
    mnAbout: TMenuItem;
    mnHelp: TMenuItem;
    mnTerminate: TMenuItem;
    pbCanvas: TPaintBox;
    Separator1: TMenuItem;
    tmrLoop: TTimer;
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure FormResize(Sender: TObject);
    procedure MenuItem3Click( Sender: TObject) ;
    procedure mnAboutClick( Sender: TObject) ;
    procedure mnHelpClick( Sender: TObject) ;
    procedure mnTerminateClick( Sender: TObject) ;
    procedure pbCanvasDblClick(Sender: TObject);
    procedure pbCanvasMouseDown(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Integer);
    procedure pbCanvasMouseMove(Sender: TObject; Shift: TShiftState; X,
      Y: Integer);
    procedure pbCanvasMouseUp(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Integer);
    procedure pbCanvasMouseWheel(Sender: TObject; Shift: TShiftState;
      WheelDelta: Integer; MousePos: TPoint; var Handled: Boolean);
    procedure pbCanvasPaint(Sender: TObject);
    procedure tmrLoopTimer(Sender: TObject);
  private
    FBackBuffer: TBGRABitmap;
    FGameState: TGameState;
    FDB: TDatabaseManager;
    FSaveLoad: TSaveLoadManager;
    FTurnProcessor: TTurnProcessor;

    FTelemetryRenderer: TTelemetryInboxRenderer;
    FInspectorRenderer: TSectorInspectorRenderer;
    FBlueprintRenderer: TBlueprintRenderer;
    FSenateRenderer: TSenateRenderer;
    FTechRenderer: TTechRenderer;

    FViewMode: TConsoleViewMode;
    FActiveBlueprintID: string;
    FConfigDir: string;
    FDataDir: string;
    FAudioDir: string;
    FImagesDir: string;
    FDatabasePath: string;
    FSchemaPath: string;

    { Layout Rectangles }
    FTopHudRect: TRect;
    FContentRect: TRect;
    FLeftPanelRect: TRect;
    FRadarPanelRect: TRect;
    FRadarViewportRect: TRect;
    FRightPanelRect: TRect;
    FExecuteTurnRect: TRect;
    FBottomBarRect: TRect;

    { HUD Hitboxes }
    FHudButtons: array of THudHitBox;
    FHoveredHudKind: THudButtonKind;

    { Radar Camera & Interaction State }
    FRadarCamX: Double;
    FRadarCamY: Double;
    FRadarZoom: Double;
    FRadarSweepAngle: Double;
    FIsPanningRadar: Boolean;
    FPanStartMouse: TPoint;
    FPanStartCamX: Double;
    FPanStartCamY: Double;
    FHoveredSystemID: string;
    FHoveredFleetID: string;

    { Status Toast & End-Game Modal }
    FToastMessage: string;
    FToastSeverity: string;
    FToastTimer: Single;
    FShowEndModal: Boolean;
    FIsProcessingTurn: Boolean;
    FTurnPhaseLabel: string;
    FLastTickMS: QWord;
    FAnimationTime: Single;

    function FormatSignedFloat(AVal: Double): string; inline;
    function FormatSignedInt(AVal: Integer): string; inline;

    procedure ResolveAssetPaths;
    procedure EnsureBackBufferSize;
    procedure ComputeLayoutRects;
    procedure ClearHudButtons;
    procedure RegisterHudButton(const ARect: TRect; AKind: THudButtonKind;
      ADisabled: Boolean = False);
    function HitTestHud(AX, AY: Integer): THudButtonKind;

    function InitializeCampaign(ALoadExisting: Boolean): Boolean;
    procedure StartNewCampaign;
    procedure SaveCurrentCampaign;
    procedure LoadSavedCampaign;
    procedure ExecuteNextTurn;
    procedure HandleTurnPhaseChanged(Sender: TObject; const APhaseName: string);

    procedure ShowToast(const AMsg: string;
      const ASeverity: string = SEVERITY_INFO; ADurationSec: Single = 4.0);
    procedure SwitchView(ANewView: TConsoleViewMode);
    function GetPlayerFaction: TFaction;
    function GetActiveBlueprint: TShipBlueprint;
    procedure EnsureActiveBlueprintSelected;
    procedure CreateNewPlayerBlueprint;
    function CycleDoctrineName(const ACurrent: string): string;

    { Radar Coordinate Transforms & Hit Testing }
    procedure ResetRadarCamera;
    procedure CenterRadarOnSystem(const ASystemID: string);
    function WorldToRadarScreen(AWX, AWY: Double; out ASX, ASY: Single): Boolean;
    function RadarScreenToWorld(ASX, ASY: Integer; out AWX, AWY: Double): Boolean;
    function HitTestRadarFleet(AX, AY: Integer): TFleet;
    function HitTestRadarSystem(AX, AY: Integer): TStarSystem;
    function GetPlayerRelayRangeBonusPx: Double;

    { Rendering Pipeline }
    procedure DrawBrandEmblem(ABmp: TBGRABitmap; ACX, ACY: Single;
      const ACol: TBGRAPixel);
    procedure DrawResourceIcon(ABmp: TBGRABitmap; AIndex, AX, AY: Integer;
      const ACol: TBGRAPixel);
    procedure DrawBracketTab(ABmp: TBGRABitmap; const ARect: TRect;
      const ACaption: string; const AAccent: TBGRAPixel;
      AActive, AHovered: Boolean);
    procedure DrawRadarScaleDecor(ABmp: TBGRABitmap; const AViewport: TRect);

    procedure RenderFrame;
    procedure RenderTopHudBar(ABmp: TBGRABitmap);
    procedure RenderSectorRadar(ABmp: TBGRABitmap);
    procedure RenderExecuteTurnButton(ABmp: TBGRABitmap);
    procedure RenderBottomStatusBar(ABmp: TBGRABitmap);
    procedure RenderEndGameModal(ABmp: TBGRABitmap);

    { Input Handlers per Sub-Panel / View }
    function HandleHudButtonClick(AKind: THudButtonKind): Boolean;
    procedure HandleTelemetryClick(AX, AY: Integer);
    procedure HandleInspectorClick(AX, AY: Integer);
    procedure HandleRadarLeftClick(AX, AY: Integer);
    procedure HandleBlueprintMouseDown(Button: TMouseButton; AX, AY: Integer);
    procedure HandleSenateMouseDown(Button: TMouseButton; AX, AY: Integer);
    procedure HandleTechMouseDown(Button: TMouseButton; AX, AY: Integer);
  public
  end;

var
  MainForm: TMainForm;

implementation

{$R *.lfm}

const
  TOP_HUD_HEIGHT      = 58;
  BOTTOM_BAR_HEIGHT   = 30;
  EXECUTE_BTN_HEIGHT  = 60;
  RADAR_HEADER_H      = 28;
  RADAR_MIN_ZOOM      = 0.55;
  RADAR_MAX_ZOOM      = 2.60;

{ TMainForm }

function TMainForm.FormatSignedFloat(AVal: Double): string;
begin
  if AVal >= 0.0 then
    Result := '+' + Format('%.0f', [AVal])
  else
    Result := Format('%.0f', [AVal]);
end;

function TMainForm.FormatSignedInt(AVal: Integer): string;
begin
  if AVal >= 0 then
    Result := '+' + IntToStr(AVal)
  else
    Result := IntToStr(AVal);
end;

procedure TMainForm.ResolveAssetPaths;
var
  ExeDir, AssetRoot: string;
begin
  ExeDir := ExtractFilePath(ParamStr(0));
  AssetRoot := IncludeTrailingPathDelimiter(ExeDir) + 'asset';
  if not DirectoryExists(AssetRoot) then
    AssetRoot := ExpandFileName(IncludeTrailingPathDelimiter(ExeDir) + '..' +
      DirectorySeparator + 'bin' + DirectorySeparator + 'asset');

  FConfigDir := IncludeTrailingPathDelimiter(AssetRoot) + 'config';
  FDataDir := IncludeTrailingPathDelimiter(AssetRoot) + 'data';
  FAudioDir := IncludeTrailingPathDelimiter(AssetRoot) + 'audio';
  FImagesDir := IncludeTrailingPathDelimiter(AssetRoot) + 'images';

  FDatabasePath := IncludeTrailingPathDelimiter(FDataDir) + 'campaign.db';
  FSchemaPath := IncludeTrailingPathDelimiter(FDataDir) + 'schema.sql';
end;

procedure TMainForm.FormCreate(Sender: TObject);
begin
  Randomize;
  Caption := 'SOVEREIGN RELAY // IMPERIAL COMMAND CONSOLE';
  Color := RGBToColor(11, 17, 25);

  ResolveAssetPaths;

  FBackBuffer := TBGRABitmap.Create(Max(1, ClientWidth), Max(1, ClientHeight));
  FGameState := TGameState.Create;
  FDB := TDatabaseManager.Create;
  FSaveLoad := TSaveLoadManager.Create(FDB);
  FTurnProcessor := TTurnProcessor.Create(FSaveLoad);
  FTurnProcessor.OnPhaseChanged := @HandleTurnPhaseChanged;

  FTelemetryRenderer := TTelemetryInboxRenderer.Create;
  FInspectorRenderer := TSectorInspectorRenderer.Create;
  FInspectorRenderer.ImageBaseDir := FImagesDir;
  FBlueprintRenderer := TBlueprintRenderer.Create;
  FSenateRenderer := TSenateRenderer.Create;
  FTechRenderer := TTechRenderer.Create;

  FViewMode := cvmSectorMap;
  FActiveBlueprintID := '';
  FHoveredHudKind := hbkNone;
  FHoveredSystemID := '';
  FHoveredFleetID := '';

  FRadarCamX := 500.0;
  FRadarCamY := 350.0;
  FRadarZoom := 1.0;
  FRadarSweepAngle := 0.0;
  FIsPanningRadar := False;

  FToastMessage := '';
  FToastSeverity := SEVERITY_INFO;
  FToastTimer := 0.0;
  FShowEndModal := False;
  FIsProcessingTurn := False;
  FTurnPhaseLabel := 'SYSTEMS NOMINAL // AWAITING EXECUTIVE COMMANDS';
  FAnimationTime := 0.0;
  FLastTickMS := GetTickCount64;

  if FileExists(FSchemaPath) then
    FDB.Connect(FDatabasePath, FSchemaPath)
  else
    FDB.Connect(FDatabasePath, '');

  if AudioManager.Initialize(FAudioDir, PtrUInt(Handle), DEFAULT_AUDIO_SAMPLE_RATE) then
    AudioManager.StartAmbience;

  InitializeCampaign(FSaveLoad.HasSavedGame);
  ComputeLayoutRects;
  ResetRadarCamera;

  tmrLoop.Interval := 33;
  tmrLoop.Enabled := True;
end;

procedure TMainForm.FormDestroy(Sender: TObject);
begin
  tmrLoop.Enabled := False;
  AudioManager.Shutdown;

  FreeAndNil(FTechRenderer);
  FreeAndNil(FSenateRenderer);
  FreeAndNil(FBlueprintRenderer);
  FreeAndNil(FInspectorRenderer);
  FreeAndNil(FTelemetryRenderer);

  FreeAndNil(FTurnProcessor);
  FreeAndNil(FSaveLoad);
  if FDB <> nil then
    FDB.Disconnect;
  FreeAndNil(FDB);
  FreeAndNil(FGameState);
  FreeAndNil(FBackBuffer);
end;

procedure TMainForm.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
  CanClose := True;
  if (FSaveLoad <> nil) and (FGameState <> nil) and
     (FGameState.StarSystems.Count > 0) and
     (FGameState.GameStatus = STATUS_GAME_ACTIVE) then
    FSaveLoad.SaveGame(FGameState);
end;

procedure TMainForm.FormResize(Sender: TObject);
begin
  EnsureBackBufferSize;
  ComputeLayoutRects;
  pbCanvas.Invalidate;
end;

procedure TMainForm.MenuItem3Click( Sender: TObject) ;
begin

end;

procedure TMainForm.mnAboutClick( Sender: TObject) ;
var
  WasRunning: Boolean;
begin
  WasRunning := tmrLoop.Enabled;
  tmrLoop.Enabled := False;
  try
    if FormAbout = nil then
      FormAbout := TFormAbout.Create(Self);
    FormAbout.ShowModal;
  finally
    FLastTickMS := GetTickCount64;
    tmrLoop.Enabled := WasRunning;
  end;


end;

procedure TMainForm.mnHelpClick( Sender: TObject) ;
begin

end;

procedure TMainForm.mnTerminateClick( Sender: TObject) ;
begin
  FormDestroy(sender);
  Application.Terminate;
end;

procedure TMainForm.EnsureBackBufferSize;
var
  W, H: Integer;
begin
  W := Max(1, pbCanvas.Width);
  H := Max(1, pbCanvas.Height);
  if (FBackBuffer = nil) or (FBackBuffer.Width <> W) or (FBackBuffer.Height <> H) then
  begin
    FreeAndNil(FBackBuffer);
    FBackBuffer := TBGRABitmap.Create(W, H);
  end;
end;

procedure TMainForm.ComputeLayoutRects;
var
  W, H, Gap, LeftW, RightW, CenterW, BodyH: Integer;
begin
  W := Max(1, pbCanvas.Width);
  H := Max(1, pbCanvas.Height);
  Gap := 8;

  FTopHudRect := MakeRectI(0, 0, W, TOP_HUD_HEIGHT);
  FBottomBarRect := MakeRectI(0, Max(TOP_HUD_HEIGHT, H - BOTTOM_BAR_HEIGHT), W, BOTTOM_BAR_HEIGHT);
  FContentRect := MakeRectI(
    0,
    FTopHudRect.Bottom,
    W,
    Max(0, FBottomBarRect.Top - FTopHudRect.Bottom)
  );

  LeftW := EnsureRange(Round(W * 0.23), 270, 340);
  RightW := EnsureRange(Round(W * 0.25), 295, 375);
  CenterW := Max(280, W - LeftW - RightW - (Gap * 4));
  BodyH := Max(0, RectHeightI(FContentRect) - (Gap * 2));

  FLeftPanelRect := MakeRectI(
    Gap,
    FContentRect.Top + Gap,
    LeftW,
    BodyH
  );

  FRadarPanelRect := MakeRectI(
    FLeftPanelRect.Right + Gap,
    FContentRect.Top + Gap,
    CenterW,
    BodyH
  );

  FRadarViewportRect := MakeRectI(
    FRadarPanelRect.Left + 6,
    FRadarPanelRect.Top + RADAR_HEADER_H + 6,
    Max(0, RectWidthI(FRadarPanelRect) - 12),
    Max(0, RectHeightI(FRadarPanelRect) - RADAR_HEADER_H - 12)
  );

  FRightPanelRect := MakeRectI(
    FRadarPanelRect.Right + Gap,
    FContentRect.Top + Gap,
    RightW,
    Max(120, BodyH - EXECUTE_BTN_HEIGHT - Gap)
  );

  FExecuteTurnRect := MakeRectI(
    FRightPanelRect.Left,
    FRightPanelRect.Bottom + Gap,
    RightW,
    EXECUTE_BTN_HEIGHT
  );
end;

procedure TMainForm.ClearHudButtons;
begin
  SetLength(FHudButtons, 0);
end;

procedure TMainForm.RegisterHudButton(const ARect: TRect;
  AKind: THudButtonKind; ADisabled: Boolean);
var
  Idx: Integer;
begin
  if AKind = hbkNone then
    Exit;
  Idx := Length(FHudButtons);
  SetLength(FHudButtons, Idx + 1);
  FHudButtons[Idx].Rect := ARect;
  FHudButtons[Idx].Kind := AKind;
  FHudButtons[Idx].Disabled := ADisabled;
end;

function TMainForm.HitTestHud(AX, AY: Integer): THudButtonKind;
var
  I: Integer;
begin
  Result := hbkNone;
  for I := High(FHudButtons) downto 0 do
  begin
    if PtInRectI(FHudButtons[I].Rect, AX, AY) then
    begin
      if not FHudButtons[I].Disabled then
        Result := FHudButtons[I].Kind;
      Exit;
    end;
  end;
end;

function TMainForm.InitializeCampaign(ALoadExisting: Boolean): Boolean;
var
  Loader: TJsonLoader;
begin
  Result := False;

  if ALoadExisting and FSaveLoad.HasSavedGame then
  begin
    if FSaveLoad.LoadGame(FGameState, FConfigDir) then
    begin
      FTurnProcessor.InitializeCampaignTurnState(FGameState);
      EnsureActiveBlueprintSelected;
      FSenateRenderer.SyncPendingLeverageFromState(FGameState);
      FShowEndModal := (FGameState.GameStatus <> STATUS_GAME_ACTIVE);
      ShowToast(Format('CAMPAIGN RESUMED // %s (TURN %d)',
        [UpperCase(FGameState.SectorName), FGameState.CurrentTurn]), SEVERITY_SUCCESS);
      Exit(True);
    end;
  end;

  Loader := TJsonLoader.Create;
  try
    if Loader.InitializeNewGameFromConfig(FConfigDir, FGameState) then
    begin
      FTurnProcessor.InitializeCampaignTurnState(FGameState);
      FSaveLoad.SaveTurnSnapshot(FGameState);
      EnsureActiveBlueprintSelected;
      FSenateRenderer.SyncPendingLeverageFromState(FGameState);
      FInspectorRenderer.ClearSelection;
      FTelemetryRenderer.ScrollToTop;
      FShowEndModal := False;
      ShowToast(Format('NEW CAMPAIGN INITIALIZED // %s',
        [UpperCase(FGameState.SectorName)]), SEVERITY_INFO);
      Result := True;
    end
    else
      ShowToast('CONFIG LOAD ERROR: ' + Loader.LastError, SEVERITY_CRITICAL, 8.0);
  finally
    Loader.Free;
  end;
end;

procedure TMainForm.StartNewCampaign;
begin
  FViewMode := cvmSectorMap;
  FInspectorRenderer.ClearSelection;
  FInspectorRenderer.ClearImageCache;
  FActiveBlueprintID := '';
  if InitializeCampaign(False) then
  begin
    ResetRadarCamera;
    AudioManager.PlayTurnExecute;
  end;
end;

procedure TMainForm.SaveCurrentCampaign;
begin
  if FSaveLoad.SaveGame(FGameState) then
  begin
    AudioManager.PlayUIClick;
    ShowToast(Format('CAMPAIGN SAVED // TURN %d', [FGameState.CurrentTurn]),
      SEVERITY_SUCCESS);
  end
  else
    ShowToast('SAVE FAILED: ' + FSaveLoad.LastError, SEVERITY_CRITICAL);
end;

procedure TMainForm.LoadSavedCampaign;
begin
  if not FSaveLoad.HasSavedGame then
  begin
    ShowToast('NO SAVED CAMPAIGN FOUND IN DATABASE', SEVERITY_WARNING);
    Exit;
  end;

  if FSaveLoad.LoadGame(FGameState, FConfigDir) then
  begin
    FTurnProcessor.InitializeCampaignTurnState(FGameState);
    EnsureActiveBlueprintSelected;
    FSenateRenderer.SyncPendingLeverageFromState(FGameState);
    FInspectorRenderer.ClearSelection;
    FInspectorRenderer.ClearImageCache;
    FShowEndModal := (FGameState.GameStatus <> STATUS_GAME_ACTIVE);
    ResetRadarCamera;
    AudioManager.PlayRadarPing;
    ShowToast(Format('CAMPAIGN LOADED // TURN %d', [FGameState.CurrentTurn]),
      SEVERITY_SUCCESS);
  end
  else
    ShowToast('LOAD FAILED: ' + FSaveLoad.LastError, SEVERITY_CRITICAL);
end;

procedure TMainForm.HandleTurnPhaseChanged(Sender: TObject;
  const APhaseName: string);
begin
  FTurnPhaseLabel := UpperCase(APhaseName);
end;

procedure TMainForm.ExecuteNextTurn;
var
  Summary: TTurnSummary;
begin
  if FIsProcessingTurn then
    Exit;

  if FGameState.GameStatus <> STATUS_GAME_ACTIVE then
  begin
    FShowEndModal := True;
    Exit;
  end;

  FIsProcessingTurn := True;
  try
    AudioManager.PlayTurnExecute;
    Summary := FTurnProcessor.ExecuteTurn(FGameState);
    FSenateRenderer.SyncPendingLeverageFromState(FGameState);

    if Summary.GameStatus <> STATUS_GAME_ACTIVE then
    begin
      FShowEndModal := True;
      if Summary.GameStatus = STATUS_GAME_VICTORY then
        ShowToast('STRATEGIC VICTORY ACHIEVED // ' + UpperCase(Summary.VictoryType),
          SEVERITY_SUCCESS, 7.0)
      else
      begin
        AudioManager.PlayAlertCritical;
        ShowToast('CAMPAIGN DEFEAT // ' + UpperCase(Summary.VictoryType),
          SEVERITY_CRITICAL, 7.0);
      end;
    end
    else if Summary.HasCriticalAlert then
    begin
      AudioManager.PlayAlertCritical;
      ShowToast(Format('TURN %d // CRITICAL TELEMETRY RECEIVED (%d DISPATCHES)',
        [Summary.NewTurn, Summary.ArrivingTelemetryCount]), SEVERITY_CRITICAL, 5.0);
    end
    else if Summary.SenateResolutionResolved then
    begin
      ShowToast(Format('TURN %d // SENATE: %s (%s)',
        [Summary.NewTurn, UpperCase(Summary.ResolvedResolutionTitle),
         Summary.ResolvedResolutionOutcome]), SEVERITY_WARNING, 5.0);
    end
    else
    begin
      ShowToast(Format('TURN %d COMPLETE // CR %s  ALY %s  RES %s',
        [Summary.NewTurn,
         FormatSignedFloat(Summary.PlayerNetCredits),
         FormatSignedFloat(Summary.PlayerNetAlloy),
         FormatSignedFloat(Summary.PlayerNetResearch)]), SEVERITY_INFO, 4.0);
    end;
  finally
    FIsProcessingTurn := False;
  end;

  pbCanvas.Invalidate;
end;

procedure TMainForm.ShowToast(const AMsg: string; const ASeverity: string;
  ADurationSec: Single);
begin
  FToastMessage := AMsg;
  FToastSeverity := ASeverity;
  FToastTimer := Max(1.5, ADurationSec);
end;

procedure TMainForm.SwitchView(ANewView: TConsoleViewMode);
begin
  if FViewMode = ANewView then
    Exit;

  FViewMode := ANewView;
  FInspectorRenderer.IsPlottingMove := False;
  FIsPanningRadar := False;

  if FViewMode = cvmBlueprint then
    EnsureActiveBlueprintSelected
  else if FViewMode = cvmSenate then
    FSenateRenderer.SyncPendingLeverageFromState(FGameState);

  AudioManager.PlayUIClick;
  pbCanvas.Invalidate;
end;

function TMainForm.GetPlayerFaction: TFaction;
begin
  Result := FindFactionByID(FGameState.Factions, FGameState.PlayerFactionID);
  if Result = nil then
    Result := FindPlayerFaction(FGameState.Factions);
end;

function TMainForm.GetActiveBlueprint: TShipBlueprint;
begin
  Result := nil;
  if FActiveBlueprintID <> '' then
    Result := FindBlueprintByID(FGameState.Blueprints, FActiveBlueprintID);
  if Result = nil then
  begin
    EnsureActiveBlueprintSelected;
    if FActiveBlueprintID <> '' then
      Result := FindBlueprintByID(FGameState.Blueprints, FActiveBlueprintID);
  end;
end;

procedure TMainForm.EnsureActiveBlueprintSelected;
var
  I: Integer;
  BP: TShipBlueprint;
begin
  if (FActiveBlueprintID <> '') and
     (FindBlueprintByID(FGameState.Blueprints, FActiveBlueprintID) <> nil) then
    Exit;

  FActiveBlueprintID := '';
  for I := 0 to FGameState.Blueprints.Count - 1 do
  begin
    BP := FGameState.Blueprints[I];
    if BP.FactionID = FGameState.PlayerFactionID then
    begin
      FActiveBlueprintID := BP.ID;
      Exit;
    end;
  end;
end;

procedure TMainForm.CreateNewPlayerBlueprint;
var
  Player: TFaction;
  DefaultHull: THullDef;
  BP: TShipBlueprint;
  I, Num: Integer;
begin
  Player := GetPlayerFaction;
  if (Player = nil) or (FGameState.Hulls.Count = 0) then
    Exit;

  DefaultHull := nil;
  for I := 0 to FGameState.Hulls.Count - 1 do
    if (FGameState.Hulls[I].UnlockTech = '') or
       Player.HasUnlockedTech(FGameState.Hulls[I].UnlockTech) then
    begin
      DefaultHull := FGameState.Hulls[I];
      Break;
    end;

  if DefaultHull = nil then
    DefaultHull := FGameState.Hulls[0];

  Num := FGameState.Blueprints.Count + 1;
  BP := TShipBlueprint.Create;
  BP.ID := Format('bp_%s_custom_%d', [LowerCase(Player.Code), Num]);
  BP.FactionID := Player.ID;
  BP.Name := Format('%s MK-%d', [UpperCase(DefaultHull.Code), Num]);
  BP.HullID := DefaultHull.ID;
  BP.IsActive := True;
  TBlueprintValidator.ValidateAndApply(BP, FGameState.Hulls,
    FGameState.Components, Player);

  FGameState.Blueprints.Add(BP);
  FActiveBlueprintID := BP.ID;
  FBlueprintRenderer.ClearSelectedComponent;
  AudioManager.PlayDirectiveToggle;
  ShowToast('NEW BLUEPRINT CREATED: ' + UpperCase(BP.Name), SEVERITY_INFO);
end;

function TMainForm.CycleDoctrineName(const ACurrent: string): string;
const
  DOCTRINES: array[0..3] of string = (
    'DefensiveScreen',
    'AssaultLine',
    'LongRangeBarrage',
    'RelayRaider'
  );
var
  I: Integer;
begin
  for I := 0 to High(DOCTRINES) do
    if SameText(ACurrent, DOCTRINES[I]) then
      Exit(DOCTRINES[(I + 1) mod Length(DOCTRINES)]);
  Result := DOCTRINES[0];
end;

procedure TMainForm.ResetRadarCamera;
var
  B: TRadarBounds;
  WorldW, WorldH, FitZoomX, FitZoomY: Double;
begin
  B := FGameState.RadarBounds;
  WorldW := Max(100.0, B.MaxX - B.MinX);
  WorldH := Max(100.0, B.MaxY - B.MinY);

  FRadarCamX := (B.MinX + B.MaxX) * 0.5;
  FRadarCamY := (B.MinY + B.MaxY) * 0.5;

  if (RectWidthI(FRadarViewportRect) > 40) and (RectHeightI(FRadarViewportRect) > 40) then
  begin
    FitZoomX := (RectWidthI(FRadarViewportRect) - 64) / WorldW;
    FitZoomY := (RectHeightI(FRadarViewportRect) - 64) / WorldH;
    FRadarZoom := EnsureRange(Min(FitZoomX, FitZoomY), RADAR_MIN_ZOOM, RADAR_MAX_ZOOM);
  end
  else
    FRadarZoom := 0.85;
end;

procedure TMainForm.CenterRadarOnSystem(const ASystemID: string);
var
  Sys: TStarSystem;
begin
  Sys := FGameState.FindStarSystem(ASystemID);
  if Sys <> nil then
  begin
    FRadarCamX := Sys.X;
    FRadarCamY := Sys.Y;
  end;
end;

function TMainForm.WorldToRadarScreen(AWX, AWY: Double;
  out ASX, ASY: Single): Boolean;
var
  CX, CY: Double;
begin
  CX := (FRadarViewportRect.Left + FRadarViewportRect.Right) * 0.5;
  CY := (FRadarViewportRect.Top + FRadarViewportRect.Bottom) * 0.5;
  ASX := CX + ((AWX - FRadarCamX) * FRadarZoom);
  ASY := CY + ((AWY - FRadarCamY) * FRadarZoom);
  Result := True;
end;

function TMainForm.RadarScreenToWorld(ASX, ASY: Integer;
  out AWX, AWY: Double): Boolean;
var
  CX, CY: Double;
begin
  if FRadarZoom <= 0.01 then
    Exit(False);
  CX := (FRadarViewportRect.Left + FRadarViewportRect.Right) * 0.5;
  CY := (FRadarViewportRect.Top + FRadarViewportRect.Bottom) * 0.5;
  AWX := FRadarCamX + ((ASX - CX) / FRadarZoom);
  AWY := FRadarCamY + ((ASY - CY) / FRadarZoom);
  Result := True;
end;

function TMainForm.HitTestRadarFleet(AX, AY: Integer): TFleet;
var
  I: Integer;
  Fleet: TFleet;
  SX, SY, DX, DY, DistSq, BestDistSq: Single;
  OffsetY: Single;
begin
  Result := nil;
  BestDistSq := 18.0 * 18.0;

  for I := 0 to FGameState.Fleets.Count - 1 do
  begin
    Fleet := FGameState.Fleets[I];
    if Fleet.IsDestroyed then
      Continue;

    WorldToRadarScreen(Fleet.VisualX, Fleet.VisualY, SX, SY);
    if not Fleet.IsMoving then
    begin
      if Fleet.IsOwnedBy(FGameState.PlayerFactionID) then
        OffsetY := -18.0
      else
        OffsetY := 18.0;
      SY := SY + OffsetY;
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

function TMainForm.HitTestRadarSystem(AX, AY: Integer): TStarSystem;
var
  I: Integer;
  Sys: TStarSystem;
  SX, SY, DX, DY, DistSq, BestDistSq: Single;
begin
  Result := nil;
  BestDistSq := 22.0 * 22.0;

  for I := 0 to FGameState.StarSystems.Count - 1 do
  begin
    Sys := FGameState.StarSystems[I];
    WorldToRadarScreen(Sys.X, Sys.Y, SX, SY);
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

function TMainForm.GetPlayerRelayRangeBonusPx: Double;
var
  Player: TFaction;
  I, BonusLvls: Integer;
begin
  Result := 0.0;
  Player := GetPlayerFaction;
  if Player = nil then
    Exit;

  BonusLvls := Player.Modifiers.RelayRangeBonus;
  for I := 0 to FGameState.Technologies.Count - 1 do
    if Player.HasUnlockedTech(FGameState.Technologies[I].ID) then
      Inc(BonusLvls, FGameState.Technologies[I].RelayRangeBonus);

  Result := Max(0, BonusLvls) * 35.0;
end;

procedure TMainForm.DrawBrandEmblem(ABmp: TBGRABitmap; ACX, ACY: Single;
  const ACol: TBGRAPixel);
begin
  ABmp.EllipseAntialias(ACX, ACY, 13.0, 13.0, WithAlpha(ACol, 110), 1.3);
  ABmp.EllipseAntialias(ACX, ACY, 8.5, 8.5, WithAlpha(ACol, 175), 1.4);
  ABmp.FillEllipseAntialias(ACX, ACY, 3.2, 3.2, ACol);
  ABmp.DrawLineAntialias(ACX - 15.0, ACY, ACX - 10.0, ACY, WithAlpha(ACol, 180), 1.2);
  ABmp.DrawLineAntialias(ACX + 10.0, ACY, ACX + 15.0, ACY, WithAlpha(ACol, 180), 1.2);
end;

procedure TMainForm.DrawResourceIcon(ABmp: TBGRABitmap; AIndex, AX, AY: Integer;
  const ACol: TBGRAPixel);
var
  CX, CY: Single;
begin
  CX := AX + 7.0;
  CY := AY + 7.0;
  case AIndex of
    0: { Credits: stacked coin discs }
      begin
        ABmp.EllipseAntialias(CX, CY - 3.0, 5.5, 2.3, ACol, 1.3);
        ABmp.EllipseAntialias(CX, CY + 0.5, 5.5, 2.3, WithAlpha(ACol, 200), 1.2);
        ABmp.EllipseAntialias(CX, CY + 4.0, 5.5, 2.3, WithAlpha(ACol, 160), 1.2);
      end;
    1: { Alloy: hexagon ingot }
      DrawHexagon(ABmp, CX, CY, 5.8, WithAlpha(ACol, 45), ACol, 1.3);
    2: { Research: triangle flask }
      begin
        ABmp.DrawLineAntialias(CX, CY - 5.5, CX - 5.5, CY + 5.0, ACol, 1.3);
        ABmp.DrawLineAntialias(CX, CY - 5.5, CX + 5.5, CY + 5.0, ACol, 1.3);
        ABmp.DrawLineAntialias(CX - 5.5, CY + 5.0, CX + 5.5, CY + 5.0, ACol, 1.3);
      end;
    3: { Command: crosshair node }
      begin
        ABmp.EllipseAntialias(CX, CY, 5.0, 5.0, ACol, 1.2);
        ABmp.FillEllipseAntialias(CX, CY, 1.8, 1.8, ACol);
      end;
    4: { Leverage: balance scale }
      begin
        ABmp.DrawLineAntialias(CX - 6.0, CY - 2.0, CX + 6.0, CY - 2.0, ACol, 1.3);
        ABmp.DrawLineAntialias(CX, CY - 5.0, CX, CY + 5.0, ACol, 1.3);
        ABmp.DrawLineAntialias(CX - 4.0, CY + 5.0, CX + 4.0, CY + 5.0, ACol, 1.3);
      end;
  end;
end;

procedure TMainForm.DrawBracketTab(ABmp: TBGRABitmap; const ARect: TRect;
  const ACaption: string; const AAccent: TBGRAPixel;
  AActive, AHovered: Boolean);
var
  Pal: TThemePalette;
  BorderCol, TextCol, FillCol: TBGRAPixel;
  Brk: Integer;
begin
  Pal := GameTheme.Palette;
  Brk := 6;

  if AActive then
  begin
    FillCol := WithAlpha(AAccent, 34);
    BorderCol := AAccent;
    TextCol := LightenColor(AAccent, 0.25);
  end
  else if AHovered then
  begin
    FillCol := WithAlpha(AAccent, 18);
    BorderCol := WithAlpha(AAccent, 175);
    TextCol := Pal.TextPrimary;
  end
  else
  begin
    FillCol := BGRA(0, 0, 0, 0);
    BorderCol := Pal.BorderDefault;
    TextCol := Pal.TextSecondary;
  end;

  if FillCol.alpha > 0 then
    ABmp.FillRect(ARect, FillCol, dmDrawWithTransparency);

  { Left bracket [ }
  ABmp.DrawVertLine(ARect.Left, ARect.Top, ARect.Bottom - 1, BorderCol);
  ABmp.DrawHorizLine(ARect.Left, ARect.Top, ARect.Left + Brk, BorderCol);
  ABmp.DrawHorizLine(ARect.Left, ARect.Bottom - 1, ARect.Left + Brk, BorderCol);

  { Right bracket ] }
  ABmp.DrawVertLine(ARect.Right - 1, ARect.Top, ARect.Bottom - 1, BorderCol);
  ABmp.DrawHorizLine(ARect.Right - 1 - Brk, ARect.Top, ARect.Right - 1, BorderCol);
  ABmp.DrawHorizLine(ARect.Right - 1 - Brk, ARect.Bottom - 1, ARect.Right - 1, BorderCol);

  ApplyConsoleFont(ABmp, GameTheme.Typography.SizeSmall, AActive, False);
  DrawTextCenterRect(ABmp, ARect, ACaption, TextCol);
end;

procedure TMainForm.DrawRadarScaleDecor(ABmp: TBGRABitmap; const AViewport: TRect);
var
  Pal: TThemePalette;
  Col: TBGRAPixel;
  CX, CY, I, StepPx, L, R, T, B: Integer;
begin
  Pal := GameTheme.Palette;
  Col := WithAlpha(Pal.AccentCyan, 65);
  L := AViewport.Left + 10;
  R := AViewport.Right - 10;
  T := AViewport.Top + 10;
  B := AViewport.Bottom - 10;
  CX := (AViewport.Left + AViewport.Right) div 2;
  CY := (AViewport.Top + AViewport.Bottom) div 2;

  { Corner L-ruler ticks }
  { Top-Left }
  ABmp.DrawHorizLine(L, T, L + 54, Col);
  ABmp.DrawVertLine(L, T, T + 54, Col);
  for I := 1 to 4 do
  begin
    ABmp.DrawVertLine(L + (I * 12), T, T + 4, Col);
    ABmp.DrawHorizLine(L, T + (I * 12), L + 4, Col);
  end;

  { Top-Right }
  ABmp.DrawHorizLine(R - 54, T, R, Col);
  ABmp.DrawVertLine(R, T, T + 54, Col);
  for I := 1 to 4 do
  begin
    ABmp.DrawVertLine(R - (I * 12), T, T + 4, Col);
    ABmp.DrawHorizLine(R - 4, T + (I * 12), R, Col);
  end;

  { Bottom-Left }
  ABmp.DrawHorizLine(L, B, L + 54, Col);
  ABmp.DrawVertLine(L, B - 54, B, Col);
  for I := 1 to 4 do
  begin
    ABmp.DrawVertLine(L + (I * 12), B - 4, B, Col);
    ABmp.DrawHorizLine(L, B - (I * 12), L + 4, Col);
  end;

  { Bottom-Right }
  ABmp.DrawHorizLine(R - 54, B, R, Col);
  ABmp.DrawVertLine(R, B - 54, B, Col);
  for I := 1 to 4 do
  begin
    ABmp.DrawVertLine(R - (I * 12), B - 4, B, Col);
    ABmp.DrawHorizLine(R - 4, B - (I * 12), R, Col);
  end;

  { Axis tick marks along centerlines }
  StepPx := 28;
  I := StepPx;
  while (CX + I < R - 12) do
  begin
    ABmp.DrawVertLine(CX + I, CY - 3, CY + 3, WithAlpha(Pal.AccentCyan, 42));
    ABmp.DrawVertLine(CX - I, CY - 3, CY + 3, WithAlpha(Pal.AccentCyan, 42));
    Inc(I, StepPx);
  end;

  I := StepPx;
  while (CY + I < B - 12) do
  begin
    ABmp.DrawHorizLine(CX - 3, CY + I, CX + 3, WithAlpha(Pal.AccentCyan, 42));
    ABmp.DrawHorizLine(CX - 3, CY - I, CX + 3, WithAlpha(Pal.AccentCyan, 42));
    Inc(I, StepPx);
  end;
end;

procedure TMainForm.RenderTopHudBar(ABmp: TBGRABitmap);
var
  Pal: TThemePalette;
  Typo: TThemeTypography;
  Player: TFaction;
  X, RightX, TabY, TabH, ResStep, I: Integer;
  R: TRect;
  CredCol, NetCredCol, CmdCol, SenateCol: TBGRAPixel;
  HasActiveVote: Boolean;
  ResLabels: array[0..4] of string;
  ResValues: array[0..4] of string;
  ResDeltas: array[0..4] of string;
  ResColors: array[0..4] of TBGRAPixel;
  ResDeltaCols: array[0..4] of TBGRAPixel;
begin
  Pal := GameTheme.Palette;
  Typo := GameTheme.Typography;
  Player := GetPlayerFaction;

  ABmp.FillRect(FTopHudRect, Pal.BgPanelHeader, dmSet);
  ABmp.DrawHorizLine(FTopHudRect.Left, FTopHudRect.Bottom - 1,
    FTopHudRect.Right - 1, Pal.BorderActive);

  { 1. Left Brand Emblem + Title + Turn }
  DrawBrandEmblem(ABmp, 26.0, FTopHudRect.Top + 29.0, Pal.AccentCyan);

  ApplyConsoleFont(ABmp, Typo.SizeSection, True, True);
  DrawTextLeft(ABmp, 48, 10, 'SOVEREIGN', Pal.TextPrimary);
  DrawTextLeft(ABmp, 48, 28, 'RELAY', Pal.AccentCyan);

  ABmp.DrawVertLine(158, 12, FTopHudRect.Bottom - 12, Pal.BorderDefault);

  ApplyConsoleFont(ABmp, Typo.SizeMicro, False, False);
  DrawTextCenter(ABmp, 186, 13, 'TURN', Pal.TextMuted);
  ApplyConsoleFont(ABmp, Typo.SizeSection + 1, True, False);
  DrawTextCenter(ABmp, 186, 28, Format('%d', [FGameState.CurrentTurn]), Pal.TextPrimary);

  ABmp.DrawVertLine(214, 12, FTopHudRect.Bottom - 12, Pal.BorderDefault);

  { 2. Right Navigation Tabs (Bracket Style) }
  TabY := 14;
  TabH := 30;
  RightX := FTopHudRect.Right - 14;

  R := MakeRectI(RightX - 72, TabY, 72, TabH);
  DrawBracketTab(ABmp, R, 'TECH', Pal.AccentPurple,
    FViewMode = cvmTechTree, FHoveredHudKind = hbkViewTech);
  RegisterHudButton(R, hbkViewTech);
  Dec(RightX, 80);

  HasActiveVote := FGameState.ActiveResolutionID <> '';
  if HasActiveVote then
    SenateCol := Pal.AccentAmber
  else
    SenateCol := Pal.AccentCyan;
  R := MakeRectI(RightX - 84, TabY, 84, TabH);
  DrawBracketTab(ABmp, R, 'SENATE', SenateCol,
    FViewMode = cvmSenate, FHoveredHudKind = hbkViewSenate);
  RegisterHudButton(R, hbkViewSenate);
  Dec(RightX, 92);

  R := MakeRectI(RightX - 102, TabY, 102, TabH);
  DrawBracketTab(ABmp, R, 'BLUEPRINT', Pal.AccentTeal,
    FViewMode = cvmBlueprint, FHoveredHudKind = hbkViewBlueprint);
  RegisterHudButton(R, hbkViewBlueprint);
  Dec(RightX, 110);

  R := MakeRectI(RightX - 112, TabY, 112, TabH);
  DrawBracketTab(ABmp, R, 'SECTOR MAP', Pal.AccentCyan,
    FViewMode = cvmSectorMap, FHoveredHudKind = hbkViewSector);
  RegisterHudButton(R, hbkViewSector);
  Dec(RightX, 124);

  { 3. Center Resource Strip }
  if (Player <> nil) and (RightX - 228 >= 420) then
  begin
    if Player.Credits < 0 then
      CredCol := Pal.AccentCrimson
    else
      CredCol := Pal.AccentGold;

    if Player.NetCreditsPerTurn < 0 then
      NetCredCol := Pal.AccentCrimson
    else
      NetCredCol := Pal.AccentEmerald;

    if Player.IsOverCommandCapacity then
      CmdCol := Pal.AccentCrimson
    else
      CmdCol := Pal.AccentCyan;

    ResLabels[0] := 'CREDITS:';
    ResValues[0] := Format('%.0f', [Player.Credits]);
    ResDeltas[0] := Format('(%s)', [FormatSignedFloat(Player.NetCreditsPerTurn)]);
    ResColors[0] := CredCol;
    ResDeltaCols[0] := NetCredCol;

    ResLabels[1] := 'ALLOY:';
    ResValues[1] := Format('%.0f', [Player.Alloy]);
    ResDeltas[1] := Format('(%s)', [FormatSignedFloat(Player.NetAlloyPerTurn)]);
    ResColors[1] := Pal.AccentCyan;
    ResDeltaCols[1] := Pal.AccentEmerald;

    ResLabels[2] := 'RESEARCH:';
    ResValues[2] := Format('%.0f', [Player.Research]);
    ResDeltas[2] := Format('(%s)', [FormatSignedFloat(Player.NetResearchPerTurn)]);
    ResColors[2] := Pal.AccentPurple;
    ResDeltaCols[2] := Pal.AccentEmerald;

    ResLabels[3] := 'COMMAND:';
    ResValues[3] := Format('%d/%d', [Player.CommandUsed, Player.CommandCapacity]);
    ResDeltas[3] := '';
    ResColors[3] := CmdCol;
    ResDeltaCols[3] := Pal.TextSecondary;

    ResLabels[4] := 'LEVERAGE:';
    ResValues[4] := IntToStr(Player.Leverage);
    ResDeltas[4] := Format('(%s)', [FormatSignedInt(Player.NetLeveragePerTurn)]);
    ResColors[4] := Pal.AccentAmber;
    ResDeltaCols[4] := Pal.AccentEmerald;

    ResStep := Min(138, (RightX - 234) div 5);
    X := 230;

    for I := 0 to 4 do
    begin
      DrawResourceIcon(ABmp, I, X, 22, ResColors[I]);

      ApplyConsoleFont(ABmp, Typo.SizeMicro, False, False);
      DrawTextLeft(ABmp, X + 20, 12, ResLabels[I], Pal.TextMuted);

      ApplyConsoleFont(ABmp, Typo.SizeSmall, True, False);
      DrawTextLeft(ABmp, X + 20, 28, ResValues[I], Pal.TextPrimary);

      if ResDeltas[I] <> '' then
      begin
        ApplyConsoleFont(ABmp, Typo.SizeMicro, True, False);
        DrawTextLeft(
          ABmp,
          X + 24 + ABmp.TextSize(ResValues[I]).cx + 4,
          30,
          ResDeltas[I],
          ResDeltaCols[I]
        );
      end;

      Inc(X, ResStep);
    end;
  end;
end;

procedure TMainForm.RenderSectorRadar(ABmp: TBGRABitmap);
var
  Pal: TThemePalette;
  Typo: TThemeTypography;
  Lay: TThemeLayout;
  PrevClip, ToastRect, ResetBtnRect: TRect;
  CX, CY, MaxR, RStep, RingR: Single;
  I, RIdx: Integer;
  Lane: TSubspaceLane;
  SysA, SysB, Sys, PlotOriginSys: TStarSystem;
  Relay: TRelayNode;
  Fleet: TFleet;
  OwnerFac: TFaction;
  X1, Y1, X2, Y2, SX, SY, RadPx, BonusPx, AngleRad, SizeVal: Single;
  NodeCol, RelayCol, FleetCol, NameCol, LatCol, ToastBg, ToastBorder, ToastText: TBGRAPixel;
  IsSel, IsHov, IsPlotTarget: Boolean;
  HeaderRight, LatStr: string;
  PulseR: Single;
begin
  Pal := GameTheme.Palette;
  Typo := GameTheme.Typography;
  Lay := GameTheme.Layout;

  if FInspectorRenderer.IsPlottingMove then
    HeaderRight := 'PLOTTING VECTOR // SELECT ADJACENT SYSTEM'
  else
    HeaderRight := Format('SECTOR MAP // ZOOM %.0f%%', [FRadarZoom * 100.0]);

  DrawTacticalPanel(
    ABmp,
    FRadarPanelRect,
    'TACTICAL RADAR',
    True,
    HeaderRight,
    RADAR_HEADER_H
  );

  PrevClip := ABmp.ClipRect;
  ABmp.ClipRect := FRadarViewportRect;
  try
    { Deep Space Radar Background }
    ABmp.FillRect(FRadarViewportRect, DarkenColor(Pal.BgPanel, 0.35), dmSet);

    CX := (FRadarViewportRect.Left + FRadarViewportRect.Right) * 0.5;
    CY := (FRadarViewportRect.Top + FRadarViewportRect.Bottom) * 0.5;
    MaxR := Sqrt(Sqr(RectWidthI(FRadarViewportRect) * 0.5) +
                 Sqr(RectHeightI(FRadarViewportRect) * 0.5));

    { Concentric Polar Rings & Axes }
    RStep := Max(60.0, 110.0 * FRadarZoom);
    RingR := RStep;
    while RingR < MaxR do
    begin
      ABmp.EllipseAntialias(CX, CY, RingR, RingR, WithAlpha(Pal.AccentCyan, 24), 1.0);
      RingR := RingR + RStep;
    end;

    ABmp.DrawHorizLine(FRadarViewportRect.Left, Round(CY),
      FRadarViewportRect.Right - 1, WithAlpha(Pal.AccentCyan, 22));
    ABmp.DrawVertLine(Round(CX), FRadarViewportRect.Top,
      FRadarViewportRect.Bottom - 1, WithAlpha(Pal.AccentCyan, 22));

    { Corner Scale Rulers & Axis Ticks }
    DrawRadarScaleDecor(ABmp, FRadarViewportRect);

    { Rotating Radar Sweep Beam }
    ABmp.DrawLineAntialias(
      CX,
      CY,
      CX + (Cos(FRadarSweepAngle) * MaxR),
      CY + (Sin(FRadarSweepAngle) * MaxR),
      WithAlpha(Pal.AccentCyan, 42),
      1.5
    );
    ABmp.DrawLineAntialias(
      CX,
      CY,
      CX + (Cos(FRadarSweepAngle - 0.06) * MaxR),
      CY + (Sin(FRadarSweepAngle - 0.06) * MaxR),
      WithAlpha(Pal.AccentCyan, 18),
      1.0
    );

    { 1. Relay Signal Coverage Circles (Subtle translucent fill + crisp dashed ring) }
    BonusPx := GetPlayerRelayRangeBonusPx;
    for I := 0 to FGameState.RelayNodes.Count - 1 do
    begin
      Relay := FGameState.RelayNodes[I];
      if not Relay.IsOperational then
        Continue;

      WorldToRadarScreen(Relay.X, Relay.Y, SX, SY);
      if Relay.IsOwnedBy(FGameState.PlayerFactionID) then
      begin
        RadPx := (Relay.SignalRadius + BonusPx) * FRadarZoom;
        if Relay.IsQuantum then
          RelayCol := Pal.AccentPurple
        else
          RelayCol := GameTheme.GetRelayStatusColor(Relay.Status);
      end
      else
      begin
        RadPx := Relay.SignalRadius * FRadarZoom;
        OwnerFac := FindFactionByID(FGameState.Factions, Relay.OwnerFactionID);
        if OwnerFac <> nil then
          RelayCol := HexToBGRA(OwnerFac.ColorPrimary, Pal.AccentCrimson)
        else
          RelayCol := Pal.AccentCrimson;
      end;

      ABmp.FillEllipseAntialias(SX, SY, RadPx, RadPx, WithAlpha(RelayCol, 8));
      DrawDashedCircle(ABmp, SX, SY, RadPx, WithAlpha(RelayCol, 115), 6.0, 5.0, 1.2);
    end;

    { 2. Subspace Lanes (Dashed tactical links) }
    PlotOriginSys := nil;
    if FInspectorRenderer.IsPlottingMove and (FInspectorRenderer.SelectedFleetID <> '') then
    begin
      Fleet := FindFleetByID(FGameState.Fleets, FInspectorRenderer.SelectedFleetID);
      if Fleet <> nil then
        PlotOriginSys := FGameState.FindStarSystem(Fleet.CurrentSystemID);
    end;

    for I := 0 to FGameState.SubspaceLanes.Count - 1 do
    begin
      Lane := FGameState.SubspaceLanes[I];
      SysA := FGameState.FindStarSystem(Lane.FromSystemID);
      SysB := FGameState.FindStarSystem(Lane.ToSystemID);
      if (SysA = nil) or (SysB = nil) then
        Continue;

      WorldToRadarScreen(SysA.X, SysA.Y, X1, Y1);
      WorldToRadarScreen(SysB.X, SysB.Y, X2, Y2);

      if (PlotOriginSys <> nil) and
         ((SysA.ID = PlotOriginSys.ID) or (SysB.ID = PlotOriginSys.ID)) then
      begin
        ABmp.DrawLineAntialias(X1, Y1, X2, Y2, WithAlpha(Pal.AccentEmerald, 210), 2.0);
      end
      else if Lane.IsDisrupted then
      begin
        DrawDashedLine(ABmp, X1, Y1, X2, Y2, WithAlpha(Pal.AccentAmber, 165), 4.0, 4.0, 1.3);
      end
      else
      begin
        DrawDashedLine(ABmp, X1, Y1, X2, Y2, WithAlpha(Pal.AccentCyan, 105), 5.0, 5.0, 1.1);
      end;
    end;

    { 3. Fleet Transit Vectors }
    for I := 0 to FGameState.Fleets.Count - 1 do
    begin
      Fleet := FGameState.Fleets[I];
      if Fleet.IsDestroyed then
        Continue;

      if Fleet.IsMoving then
        SysB := FGameState.FindStarSystem(Fleet.TargetSystemID)
      else if Fleet.HasPendingOrder then
        SysB := FGameState.FindStarSystem(Fleet.PendingTargetSystemID)
      else
        SysB := nil;

      if SysB = nil then
        Continue;

      WorldToRadarScreen(Fleet.VisualX, Fleet.VisualY, X1, Y1);
      WorldToRadarScreen(SysB.X, SysB.Y, X2, Y2);

      if Fleet.IsOwnedBy(FGameState.PlayerFactionID) then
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

    { 4. Star System Nodes }
    for I := 0 to FGameState.StarSystems.Count - 1 do
    begin
      Sys := FGameState.StarSystems[I];
      WorldToRadarScreen(Sys.X, Sys.Y, SX, SY);

      if (SX < FRadarViewportRect.Left - 40) or (SX > FRadarViewportRect.Right + 40) or
         (SY < FRadarViewportRect.Top - 40) or (SY > FRadarViewportRect.Bottom + 40) then
        Continue;

      OwnerFac := FindFactionByID(FGameState.Factions, Sys.OwnerFactionID);
      if OwnerFac <> nil then
        NodeCol := HexToBGRA(OwnerFac.ColorPrimary, Pal.AccentCyan)
      else
        NodeCol := Pal.TextSecondary;

      IsSel := (FInspectorRenderer.SelectedSystemID = Sys.ID) and
               (FInspectorRenderer.SelectedFleetID = '');
      IsHov := (FHoveredSystemID = Sys.ID);
      IsPlotTarget := (PlotOriginSys <> nil) and PlotOriginSys.IsConnectedTo(Sys.ID);

      { Nebula haze }
      if Sys.HasNebula then
        DrawGlowCircle(ABmp, SX, SY, 24.0 * FRadarZoom, Pal.AccentPurple, 40, 3);

      { System glow }
      if Sys.IsCoreWorld then
      begin
        DrawGlowCircle(ABmp, SX, SY, 22.0, NodeCol, 85, 4);
        ABmp.EllipseAntialias(SX, SY, 14.5, 14.5, WithAlpha(NodeCol, 140), 1.4);
      end
      else
        DrawGlowCircle(ABmp, SX, SY, 14.0, NodeCol, 60, 3);

      { Highlight valid fleet move destination }
      if IsPlotTarget then
      begin
        PulseR := 16.0 + (2.5 * Sin(FAnimationTime * 6.0));
        DrawDashedCircle(ABmp, SX, SY, PulseR, Pal.AccentEmerald, 12.0, 8.0, 1.8);
      end;

      { Core body shape }
      if Sys.IsCoreWorld then
        ABmp.EllipseAntialias(SX, SY, 9.5, 9.5, NodeCol, 2.0)
      else
        ABmp.FillEllipseAntialias(SX, SY, 6.5, 6.5, NodeCol);

      ABmp.FillEllipseAntialias(SX, SY, 3.2, 3.2, LightenColor(NodeCol, 0.55));

      { Relay diamond emblem if relay installed }
      for RIdx := 0 to FGameState.RelayNodes.Count - 1 do
      begin
        Relay := FGameState.RelayNodes[RIdx];
        if Relay.SystemID = Sys.ID then
        begin
          DrawDiamondMarker(ABmp, SX + 11.0, SY - 9.0, 4.5,
            DarkenColor(GameTheme.GetRelayStatusColor(Relay.Status), 0.35),
            GameTheme.GetRelayStatusColor(Relay.Status), 1.3);
          Break;
        end;
      end;

      { Anomaly purple ping marker }
      if Sys.CanSurveyAnomaly then
        DrawDiamondMarker(ABmp, SX - 11.0, SY - 9.0, 4.0,
          DarkenColor(Pal.AccentPurple, 0.30), Pal.AccentPurple, 1.2);

      { Selection / Hover reticle }
      if IsSel then
        DrawReticle(ABmp, SX, SY, 18.0, Pal.AccentCyan, 4.0, 1.6)
      else if IsHov then
        DrawReticle(ABmp, SX, SY, 15.0, WithAlpha(Pal.TextPrimary, 190), 3.0, 1.2);

      { System Name + Latency Tag }
      ApplyConsoleFont(ABmp, Typo.SizeMicro, IsSel or Sys.IsCoreWorld, False);
      if IsSel then
        NameCol := Pal.TextPrimary
      else
        NameCol := Pal.TextSecondary;
      DrawTextCenter(ABmp, Round(SX), Round(SY) + 14, UpperCase(Sys.Name), NameCol);

      if Sys.IsOwnedBy(FGameState.PlayerFactionID) or IsSel or IsHov then
      begin
        if Sys.ComputedLatency >= LATENCY_UNREACHABLE then
        begin
          LatStr := '[NO LINK]';
          LatCol := Pal.AccentCrimson;
        end
        else if Sys.ComputedLatency = 0 then
        begin
          LatStr := '[T-0 SYNC]';
          LatCol := Pal.AccentEmerald;
        end
        else
        begin
          LatStr := Format('[T-%d LATENCY]', [Sys.ComputedLatency]);
          LatCol := Pal.AccentAmber;
        end;

        ApplyConsoleFont(ABmp, Max(7, Typo.SizeMicro - 1), True, False);
        DrawTextCenter(ABmp, Round(SX), Round(SY) + 26, LatStr, LatCol);
      end;
    end;

    { 5. Fleet Markers }
    for I := 0 to FGameState.Fleets.Count - 1 do
    begin
      Fleet := FGameState.Fleets[I];
      if Fleet.IsDestroyed then
        Continue;

      WorldToRadarScreen(Fleet.VisualX, Fleet.VisualY, SX, SY);
      AngleRad := -Pi * 0.5;

      if Fleet.IsMoving then
      begin
        SysB := FGameState.FindStarSystem(Fleet.TargetSystemID);
        if SysB <> nil then
        begin
          WorldToRadarScreen(SysB.X, SysB.Y, X2, Y2);
          AngleRad := ArcTan2(Y2 - SY, X2 - SX);
        end;
      end
      else
      begin
        if Fleet.IsOwnedBy(FGameState.PlayerFactionID) then
          SY := SY - 18.0
        else
          SY := SY + 18.0;
      end;

      OwnerFac := FindFactionByID(FGameState.Factions, Fleet.OwnerFactionID);
      if OwnerFac <> nil then
        FleetCol := HexToBGRA(OwnerFac.ColorPrimary, Pal.AccentCyan)
      else
        FleetCol := Pal.AccentCrimson;

      IsSel := (FInspectorRenderer.SelectedFleetID = Fleet.ID);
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
        Format('%d', [Fleet.GetTotalShipCount]), FleetCol);
    end;

    { Reset Camera Mini Button (Top-Right inside Radar) }
    ResetBtnRect := MakeRectI(FRadarViewportRect.Right - 84,
      FRadarViewportRect.Top + 18, 66, 22);
    DrawTacticalButton(ABmp, ResetBtnRect, 'CENTER', Pal.TextSecondary,
      FHoveredHudKind = hbkResetRadar, False, False);
    RegisterHudButton(ResetBtnRect, hbkResetRadar);

    { Micro-telemetry footer inside Radar (Bottom-Right) }
    ApplyConsoleFont(ABmp, Max(7, Typo.SizeMicro - 1), False, False);
    DrawTextRight(ABmp, FRadarViewportRect.Right - 18, FRadarViewportRect.Bottom - 36,
      'LATENCY BOUNDARY', Pal.TextMuted);
    DrawTextRight(ABmp, FRadarViewportRect.Right - 18, FRadarViewportRect.Bottom - 24,
      Format('// COMM RANGE: %.1f LY', [3.2 + (BonusPx / 100.0)]), Pal.TextSecondary);

    { Toast Notification Overlay }
    if (FToastTimer > 0.0) and (FToastMessage <> '') then
    begin
      GameTheme.GetSeverityColors(FToastSeverity, ToastBg, ToastBorder, ToastText);
      ToastRect := MakeRectI(
        FRadarViewportRect.Left + 16,
        FRadarViewportRect.Bottom - 44,
        Max(120, RectWidthI(FRadarViewportRect) - 210),
        28
      );
      ABmp.FillRect(ToastRect, WithAlpha(ToastBg, 232), dmDrawWithTransparency);
      ABmp.Rectangle(ToastRect.Left, ToastRect.Top, ToastRect.Right, ToastRect.Bottom,
        ToastBorder, dmDrawWithTransparency);
      ApplyConsoleFont(ABmp, Typo.SizeSmall, True, False);
      DrawTextCenterRect(
        ABmp,
        ToastRect,
        TruncateTextToWidth(ABmp, FToastMessage, RectWidthI(ToastRect) - 16),
        ToastText
      );
    end;

    DrawScanlines(ABmp, FRadarViewportRect, Lay.ScanlineAlpha, 4);
  finally
    ABmp.ClipRect := PrevClip;
  end;

  ABmp.Rectangle(FRadarViewportRect.Left, FRadarViewportRect.Top,
    FRadarViewportRect.Right, FRadarViewportRect.Bottom,
    Pal.BorderSubtle, dmDrawWithTransparency);
end;

procedure TMainForm.RenderExecuteTurnButton(ABmp: TBGRABitmap);
var
  Pal: TThemePalette;
  Typo: TThemeTypography;
  IsDisabled, IsHovered: Boolean;
  BgCol, BorderCol, TitleCol, SubCol: TBGRAPixel;
  MidX: Integer;
begin
  Pal := GameTheme.Palette;
  Typo := GameTheme.Typography;

  IsDisabled := FIsProcessingTurn or (FGameState.GameStatus <> STATUS_GAME_ACTIVE);
  IsHovered := (FHoveredHudKind = hbkExecuteTurn) and (not IsDisabled);

  if IsDisabled then
  begin
    BgCol := Pal.BgInput;
    BorderCol := Pal.BorderSubtle;
    TitleCol := Pal.TextMuted;
    SubCol := Pal.TextMuted;
  end
  else if IsHovered then
  begin
    BgCol := BlendColor(Pal.BgCard, Pal.AccentAmber, 0.28);
    BorderCol := LightenColor(Pal.AccentAmber, 0.20);
    TitleCol := LightenColor(Pal.AccentAmber, 0.30);
    SubCol := Pal.TextPrimary;
  end
  else
  begin
    BgCol := BlendColor(Pal.BgCard, Pal.AccentAmber, 0.16);
    BorderCol := Pal.AccentAmber;
    TitleCol := Pal.AccentAmber;
    SubCol := Pal.TextSecondary;
  end;

  ABmp.FillRect(FExecuteTurnRect, BgCol, dmDrawWithTransparency);
  ABmp.Rectangle(FExecuteTurnRect.Left, FExecuteTurnRect.Top,
    FExecuteTurnRect.Right, FExecuteTurnRect.Bottom, BorderCol, dmDrawWithTransparency);
  DrawCornerBrackets(ABmp, FExecuteTurnRect, BorderCol, 8, 2);

  MidX := (FExecuteTurnRect.Left + FExecuteTurnRect.Right) div 2;

  ApplyConsoleFont(ABmp, Typo.SizeSection + 1, True, True);
  DrawTextCenter(
    ABmp,
    MidX,
    FExecuteTurnRect.Top + 12,
    Format('[ EXECUTE TURN %d ]', [FGameState.CurrentTurn]),
    TitleCol
  );

  ApplyConsoleFont(ABmp, Typo.SizeMicro, False, False);
  DrawTextCenter(
    ABmp,
    MidX,
    FExecuteTurnRect.Top + 36,
    'TRANSMIT DIRECTIVES // SYNC RELAY NETWORK',
    SubCol
  );

  RegisterHudButton(FExecuteTurnRect, hbkExecuteTurn, IsDisabled);
end;

procedure TMainForm.RenderBottomStatusBar(ABmp: TBGRABitmap);
var
  Pal: TThemePalette;
  Typo: TThemeTypography;
  HintStr, MuteCap: string;
  TextY, RightX, BtnY, BtnH: Integer;
  R: TRect;
  MuteCol: TBGRAPixel;
begin
  Pal := GameTheme.Palette;
  Typo := GameTheme.Typography;

  ABmp.FillRect(FBottomBarRect, Pal.BgPanelHeader, dmSet);
  ABmp.DrawHorizLine(FBottomBarRect.Left, FBottomBarRect.Top,
    FBottomBarRect.Right - 1, Pal.BorderDefault);

  ApplyConsoleFont(ABmp, Typo.SizeMicro, False, False);
  TextY := FBottomBarRect.Top + ((RectHeightI(FBottomBarRect) - ABmp.TextSize('A').cy) div 2);

  DrawTextTruncated(
    ABmp,
    12,
    TextY,
    Max(160, RectWidthI(FBottomBarRect) - 660),
    'STATUS // ' + FTurnPhaseLabel,
    Pal.AccentCyan
  );

  { Utility Controls on the Right of Bottom Bar }
  BtnY := FBottomBarRect.Top + 4;
  BtnH := BOTTOM_BAR_HEIGHT - 8;
  RightX := FBottomBarRect.Right - 10;

  if AudioManager.Muted then
  begin
    MuteCap := 'MUTE';
    MuteCol := Pal.AccentCrimson;
  end
  else
  begin
    MuteCap := 'SFX';
    MuteCol := Pal.TextSecondary;
  end;
  R := MakeRectI(RightX - 44, BtnY, 44, BtnH);
  DrawTacticalButton(ABmp, R, MuteCap, MuteCol,
    FHoveredHudKind = hbkToggleMute, AudioManager.Muted, False);
  RegisterHudButton(R, hbkToggleMute);
  Dec(RightX, 48);

  R := MakeRectI(RightX - 44, BtnY, 44, BtnH);
  DrawTacticalButton(ABmp, R, 'NEW', Pal.AccentAmber,
    FHoveredHudKind = hbkNewCampaign, False, False);
  RegisterHudButton(R, hbkNewCampaign);
  Dec(RightX, 48);

  R := MakeRectI(RightX - 46, BtnY, 46, BtnH);
  DrawTacticalButton(ABmp, R, 'LOAD', Pal.TextSecondary,
    FHoveredHudKind = hbkQuickLoad, False, not FSaveLoad.HasSavedGame);
  RegisterHudButton(R, hbkQuickLoad, not FSaveLoad.HasSavedGame);
  Dec(RightX, 50);

  R := MakeRectI(RightX - 46, BtnY, 46, BtnH);
  DrawTacticalButton(ABmp, R, 'SAVE', Pal.AccentCyan,
    FHoveredHudKind = hbkQuickSave, False, False);
  RegisterHudButton(R, hbkQuickSave);
  Dec(RightX, 58);

  case FViewMode of
    cvmSectorMap:
      HintStr := 'LMB: SELECT // RMB DRAG: PAN // WHEEL: ZOOM // SPACE: EXECUTE';
    cvmBlueprint:
      HintStr := 'LMB: PLACE // RMB: REMOVE // R: ROTATE // ESC: BACK';
    cvmSenate:
      HintStr := 'SELECT RESOLUTION // COMMIT LEVERAGE & VOTE // ESC: BACK';
    cvmTechTree:
      HintStr := 'CLICK NODE TO INSPECT // WHEEL: SCROLL // ESC: BACK';
  else
    HintStr := '';
  end;

  DrawTextRight(ABmp, RightX, TextY, HintStr, Pal.TextMuted);
end;

procedure TMainForm.RenderEndGameModal(ABmp: TBGRABitmap);
var
  Pal: TThemePalette;
  Typo: TThemeTypography;
  ModalW, ModalH, MX, MY: Integer;
  ModalRect, BtnLeft, BtnRight: TRect;
  IsVictory: Boolean;
  AccentCol: TBGRAPixel;
  TitleStr, SubStr, BodyStr: string;
begin
  if not FShowEndModal then
    Exit;

  Pal := GameTheme.Palette;
  Typo := GameTheme.Typography;

  ABmp.FillRect(0, 0, ABmp.Width, ABmp.Height, BGRA(4, 8, 14, 195), dmDrawWithTransparency);

  ModalW := 520;
  ModalH := 260;
  MX := (ABmp.Width - ModalW) div 2;
  MY := (ABmp.Height - ModalH) div 2;
  ModalRect := MakeRectI(MX, MY, ModalW, ModalH);

  IsVictory := (FGameState.GameStatus = STATUS_GAME_VICTORY);
  if IsVictory then
  begin
    AccentCol := Pal.AccentEmerald;
    TitleStr := 'STRATEGIC VICTORY';
    SubStr := 'OBJECTIVE ACHIEVED // ' + UpperCase(FGameState.VictoryType);
    BodyStr := Format(
      'IMPERIAL COMMAND HAS SECURED ENDURING SUPREMACY ACROSS %s ON TURN %d. ALL RIVAL CHALLENGES HAVE BEEN NEUTRALIZED.',
      [UpperCase(FGameState.SectorName), FGameState.CurrentTurn]
    );
  end
  else
  begin
    AccentCol := Pal.AccentCrimson;
    TitleStr := 'IMPERIAL COMMAND TERMINATED';
    SubStr := 'CAMPAIGN DEFEAT // ' + UpperCase(FGameState.VictoryType);
    BodyStr := Format(
      'CENTRAL AUTHORITY COLLAPSED ON TURN %d. SUBSPACE RELAY CONTINUITY ACROSS %s HAS BEEN SEVERED.',
      [FGameState.CurrentTurn, UpperCase(FGameState.SectorName)]
    );
  end;

  DrawTacticalCard(ABmp, ModalRect, Pal.BgPanel, AccentCol, AccentCol, True, False);

  ApplyConsoleFont(ABmp, Typo.SizeTitle, True, True);
  DrawTextCenter(ABmp, MX + (ModalW div 2), MY + 28, TitleStr, AccentCol);

  ApplyConsoleFont(ABmp, Typo.SizeSmall, True, False);
  DrawTextCenter(ABmp, MX + (ModalW div 2), MY + 62, SubStr, Pal.TextPrimary);

  DrawHorizontalDivider(ABmp, MX + 28, MX + ModalW - 28, MY + 88, Pal.BorderDefault, True);

  ApplyConsoleFont(ABmp, Typo.SizeBody, False, False);
  DrawTextWrapped(
    ABmp,
    MakeRectI(MX + 32, MY + 104, ModalW - 64, 72),
    BodyStr,
    Pal.TextSecondary,
    4,
    4
  );

  BtnLeft := MakeRectI(MX + 36, MY + ModalH - 64, 210, 40);
  DrawTacticalButton(ABmp, BtnLeft, 'START NEW CAMPAIGN', Pal.AccentCyan,
    FHoveredHudKind = hbkModalNewGame, False, False);
  RegisterHudButton(BtnLeft, hbkModalNewGame);

  BtnRight := MakeRectI(MX + ModalW - 246, MY + ModalH - 64, 210, 40);
  DrawTacticalButton(ABmp, BtnRight, 'INSPECT FINAL SECTOR', Pal.TextSecondary,
    FHoveredHudKind = hbkModalDismiss, False, False);
  RegisterHudButton(BtnRight, hbkModalDismiss);
end;

procedure TMainForm.RenderFrame;
begin
  EnsureBackBufferSize;
  ComputeLayoutRects;
  ClearHudButtons;

  FBackBuffer.FillRect(0, 0, FBackBuffer.Width, FBackBuffer.Height,
    DarkenColor(GameTheme.Palette.BgPanel, 0.25), dmSet);

  RenderTopHudBar(FBackBuffer);

  case FViewMode of
    cvmSectorMap:
      begin
        FTelemetryRenderer.Render(FBackBuffer, FGameState, FLeftPanelRect);
        RenderSectorRadar(FBackBuffer);
        FInspectorRenderer.Render(FBackBuffer, FGameState, FRightPanelRect);
        RenderExecuteTurnButton(FBackBuffer);
      end;
    cvmBlueprint:
      FBlueprintRenderer.Render(FBackBuffer, FGameState,
        GetActiveBlueprint, FContentRect);
    cvmSenate:
      FSenateRenderer.Render(FBackBuffer, FGameState, FContentRect);
    cvmTechTree:
      FTechRenderer.Render(FBackBuffer, FGameState, FContentRect);
  end;

  RenderBottomStatusBar(FBackBuffer);
  RenderEndGameModal(FBackBuffer);
end;

procedure TMainForm.pbCanvasPaint(Sender: TObject);
begin
  RenderFrame;
  if FBackBuffer <> nil then
    FBackBuffer.Draw(pbCanvas.Canvas, 0, 0, True);
end;

procedure TMainForm.tmrLoopTimer(Sender: TObject);
var
  NowMS: QWord;
  DT: Single;
begin
  NowMS := GetTickCount64;
  if NowMS >= FLastTickMS then
    DT := Min(0.1, (NowMS - FLastTickMS) / 1000.0)
  else
    DT := 0.033;
  FLastTickMS := NowMS;

  FAnimationTime := FAnimationTime + DT;
  if FAnimationTime > 10000.0 then
    FAnimationTime := FAnimationTime - 10000.0;

  FRadarSweepAngle := FRadarSweepAngle + (DT * 0.65);
  if FRadarSweepAngle > (Pi * 2.0) then
    FRadarSweepAngle := FRadarSweepAngle - (Pi * 2.0);

  if FToastTimer > 0.0 then
  begin
    FToastTimer := Max(0.0, FToastTimer - DT);
    if FToastTimer <= 0.0 then
      FToastMessage := '';
  end;

  FTelemetryRenderer.Update(DT);
  FInspectorRenderer.Update(DT);
  FBlueprintRenderer.Update(DT);
  FSenateRenderer.Update(DT);
  FTechRenderer.Update(DT);

  pbCanvas.Invalidate;
end;

function TMainForm.HandleHudButtonClick(AKind: THudButtonKind): Boolean;
begin
  Result := True;
  case AKind of
    hbkViewSector:    SwitchView(cvmSectorMap);
    hbkViewBlueprint: SwitchView(cvmBlueprint);
    hbkViewSenate:    SwitchView(cvmSenate);
    hbkViewTech:      SwitchView(cvmTechTree);
    hbkQuickSave:     SaveCurrentCampaign;
    hbkQuickLoad:     LoadSavedCampaign;
    hbkNewCampaign:   StartNewCampaign;
    hbkToggleMute:
      begin
        AudioManager.ToggleMute;
        if AudioManager.Muted then
          ShowToast('AUDIO MUTED', SEVERITY_INFO, 2.0)
        else
          ShowToast('AUDIO UNMUTED', SEVERITY_INFO, 2.0);
      end;
    hbkExecuteTurn:   ExecuteNextTurn;
    hbkResetRadar:
      begin
        ResetRadarCamera;
        AudioManager.PlayRadarPing;
      end;
    hbkModalNewGame:  StartNewCampaign;
    hbkModalDismiss:
      begin
        FShowEndModal := False;
        AudioManager.PlayUIClick;
      end;
  else
    Result := False;
  end;
end;

procedure TMainForm.HandleTelemetryClick(AX, AY: Integer);
var
  Hit: TTelemetryHitResult;
  Rep: TTelemetryReport;
  Count: Integer;
begin
  Hit := FTelemetryRenderer.HitTest(AX, AY);
  case Hit.Kind of
    thkFilterTab:
      begin
        FTelemetryRenderer.SetFilterMode(Hit.FilterMode);
        AudioManager.PlayUIClick;
      end;
    thkMarkAllRead:
      begin
        Count := FTelemetryRenderer.MarkAllVisibleRead(FGameState);
        AudioManager.PlayUIClick;
        ShowToast(Format('%d TELEMETRY DISPATCHES MARKED READ', [Count]), SEVERITY_INFO, 2.5);
      end;
    thkArchiveRead:
      begin
        Count := FTelemetryRenderer.ArchiveAllRead(FGameState);
        AudioManager.PlayUIClick;
        ShowToast(Format('%d READ DISPATCHES ARCHIVED', [Count]), SEVERITY_INFO, 2.5);
      end;
    thkReportArchive:
      begin
        if FTelemetryRenderer.ArchiveReportByID(FGameState, Hit.ReportID) then
          AudioManager.PlayUIClick;
      end;
    thkReportLocate:
      begin
        Rep := FindTelemetryReportByID(FGameState.TelemetryReports, Hit.ReportID);
        if Rep <> nil then
          Rep.MarkAsRead;
        FTelemetryRenderer.SelectedReportID := Hit.ReportID;
        if Hit.SystemID <> '' then
        begin
          FInspectorRenderer.SelectSystem(Hit.SystemID);
          CenterRadarOnSystem(Hit.SystemID);
          AudioManager.PlayRadarPing;
        end;
      end;
    thkReportCard:
      begin
        Rep := FindTelemetryReportByID(FGameState.TelemetryReports, Hit.ReportID);
        if Rep <> nil then
          Rep.MarkAsRead;
        FTelemetryRenderer.SelectedReportID := Hit.ReportID;
        AudioManager.PlayUIClick;
      end;
  end;
end;

procedure TMainForm.HandleInspectorClick(AX, AY: Integer);
var
  Hit: TSectorInspectorHitResult;
  Fleet: TFleet;
  Relay: TRelayNode;
  Gov: TGovernor;
begin
  Hit := FInspectorRenderer.HitTest(AX, AY);
  case Hit.Kind of
    sihkDirective:
      begin
        if FTurnProcessor.Governance.IssueDirective(
           FGameState, FGameState.PlayerFactionID, Hit.SecondaryID, Hit.TargetID) then
        begin
          FTurnProcessor.Economy.RecalculateAllFactions(FGameState);
          AudioManager.PlayDirectiveToggle;
          ShowToast('EXECUTIVE DIRECTIVE TRANSMITTED', SEVERITY_SUCCESS);
        end
        else
          ShowToast(FTurnProcessor.Governance.LastError, SEVERITY_WARNING);
      end;
    sihkCancelDirective:
      begin
        if FTurnProcessor.Governance.CancelPendingDirective(
           FGameState, FGameState.PlayerFactionID, Hit.TargetID) then
        begin
          AudioManager.PlayUIClick;
          ShowToast('PENDING DIRECTIVE TRANSMISSION ABORTED', SEVERITY_INFO);
        end;
      end;
    sihkDeployRelay:
      begin
        Relay := FTurnProcessor.Economy.BuildRelayNode(
          FGameState, FGameState.PlayerFactionID, Hit.TargetID);
        if Relay <> nil then
        begin
          FTurnProcessor.RecalculateSubspaceLatency(FGameState);
          AudioManager.PlayRelayStatic;
          ShowToast('SUBSPACE RELAY DEPLOYED: ' + UpperCase(Relay.Name), SEVERITY_SUCCESS);
        end
        else
          ShowToast(FTurnProcessor.Economy.LastError, SEVERITY_WARNING);
      end;
    sihkRepairRelay:
      begin
        if FTurnProcessor.Economy.RepairRelayNode(
           FGameState, FGameState.PlayerFactionID, Hit.TargetID) then
        begin
          FTurnProcessor.RecalculateSubspaceLatency(FGameState);
          AudioManager.PlayRelayStatic;
          ShowToast('SUBSPACE RELAY INTEGRITY RESTORED', SEVERITY_SUCCESS);
        end
        else
          ShowToast(FTurnProcessor.Economy.LastError, SEVERITY_WARNING);
      end;
    sihkSpoofRelay:
      begin
        if FTurnProcessor.ExecuteCovertSignalSpoof(
           FGameState, FGameState.PlayerFactionID, Hit.TargetID) then
        begin
          AudioManager.PlayRelayStatic;
          ShowToast('COVERT SIGNAL SPOOF EXECUTED', SEVERITY_SUCCESS);
        end
        else
          ShowToast(FTurnProcessor.LastError, SEVERITY_WARNING);
      end;
    sihkRecruitGovernor:
      begin
        Gov := FTurnProcessor.Governance.RecruitGovernor(
          FGameState, FGameState.PlayerFactionID, Hit.TargetID);
        if Gov <> nil then
        begin
          FTurnProcessor.Economy.RecalculateAllFactions(FGameState);
          AudioManager.PlayDirectiveToggle;
          ShowToast('GOVERNOR APPOINTED: ' + UpperCase(Gov.Name), SEVERITY_SUCCESS);
        end
        else
          ShowToast(FTurnProcessor.Governance.LastError, SEVERITY_WARNING);
      end;
    sihkAuditGovernor:
      begin
        if FTurnProcessor.Governance.AuditGovernor(
           FGameState, FGameState.PlayerFactionID, Hit.TargetID) then
        begin
          FTurnProcessor.Economy.RecalculateAllFactions(FGameState);
          AudioManager.PlayDirectiveToggle;
          ShowToast('IMPERIAL AUDIT DISPATCHED', SEVERITY_SUCCESS);
        end
        else
          ShowToast(FTurnProcessor.Governance.LastError, SEVERITY_WARNING);
      end;
    sihkCommendGovernor:
      begin
        if FTurnProcessor.Governance.CommendGovernor(
           FGameState, FGameState.PlayerFactionID, Hit.TargetID) then
        begin
          FTurnProcessor.Economy.RecalculateAllFactions(FGameState);
          AudioManager.PlayDirectiveToggle;
          ShowToast('EXECUTIVE COMMENDATION DISPATCHED', SEVERITY_SUCCESS);
        end
        else
          ShowToast(FTurnProcessor.Governance.LastError, SEVERITY_WARNING);
      end;
    sihkPurgeGovernor:
      begin
        if FTurnProcessor.Governance.PurgeGovernor(
           FGameState, FGameState.PlayerFactionID, Hit.TargetID) then
        begin
          FTurnProcessor.Economy.RecalculateAllFactions(FGameState);
          AudioManager.PlayAlertCritical;
          ShowToast('SECTOR GOVERNOR REMOVED FROM POST', SEVERITY_WARNING);
        end
        else
          ShowToast(FTurnProcessor.Governance.LastError, SEVERITY_WARNING);
      end;
    sihkProxyFunding:
      begin
        if FTurnProcessor.ExecuteCovertProxyFunding(
           FGameState, FGameState.PlayerFactionID, Hit.TargetID) then
        begin
          AudioManager.PlayDirectiveToggle;
          ShowToast('PROXY DISSIDENTS FUNDED IN RIVAL SECTOR', SEVERITY_SUCCESS);
        end
        else
          ShowToast(FTurnProcessor.LastError, SEVERITY_WARNING);
      end;
    sihkSelectFleet:
      begin
        FInspectorRenderer.SelectFleet(Hit.TargetID);
        AudioManager.PlayUIClick;
      end;
    sihkQueueShip:
      begin
        if FTurnProcessor.Economy.QueueShipConstruction(
           FGameState, FGameState.PlayerFactionID, Hit.SecondaryID, Hit.TargetID) then
        begin
          AudioManager.PlayDirectiveToggle;
          ShowToast('VESSEL ADDED TO ORBITAL SHIPYARD QUEUE', SEVERITY_SUCCESS);
        end
        else
          ShowToast(FTurnProcessor.Economy.LastError, SEVERITY_WARNING);
      end;
    sihkCancelShipOrder:
      begin
        if FTurnProcessor.Economy.CancelShipConstruction(FGameState, Hit.OrderID) then
        begin
          AudioManager.PlayUIClick;
          ShowToast('SHIPYARD ORDER CANCELLED (75% REFUNDED)', SEVERITY_INFO);
        end;
      end;
    sihkOpenBlueprintDesigner:
      SwitchView(cvmBlueprint);
    sihkPlotFleetMove:
      begin
        FInspectorRenderer.IsPlottingMove := not FInspectorRenderer.IsPlottingMove;
        AudioManager.PlayRadarPing;
        if FInspectorRenderer.IsPlottingMove then
          ShowToast('SELECT AN ADJACENT STAR SYSTEM ON THE RADAR', SEVERITY_INFO, 5.0);
      end;
    sihkCancelFleetOrder:
      begin
        Fleet := FindFleetByID(FGameState.Fleets, Hit.TargetID);
        if Fleet <> nil then
        begin
          Fleet.CancelOrders;
          FInspectorRenderer.IsPlottingMove := False;
          AudioManager.PlayUIClick;
          ShowToast('FLEET ORDERS CLEARED', SEVERITY_INFO);
        end;
      end;
    sihkCycleFleetDoctrine:
      begin
        Fleet := FindFleetByID(FGameState.Fleets, Hit.TargetID);
        if Fleet <> nil then
        begin
          Fleet.Doctrine := CycleDoctrineName(Fleet.Doctrine);
          AudioManager.PlayDirectiveToggle;
          ShowToast('FLEET DOCTRINE: ' + UpperCase(Fleet.Doctrine), SEVERITY_INFO);
        end;
      end;
    sihkSelectParentSystem:
      begin
        FInspectorRenderer.SelectSystem(Hit.TargetID);
        AudioManager.PlayUIClick;
      end;
  end;
end;

procedure TMainForm.HandleRadarLeftClick(AX, AY: Integer);
var
  HitSys: TStarSystem;
  HitFleet: TFleet;
begin
  if FInspectorRenderer.IsPlottingMove and (FInspectorRenderer.SelectedFleetID <> '') then
  begin
    HitSys := HitTestRadarSystem(AX, AY);
    if HitSys <> nil then
    begin
      if FTurnProcessor.IssueFleetMoveOrder(
         FGameState, FGameState.PlayerFactionID,
         FInspectorRenderer.SelectedFleetID, HitSys.ID) then
      begin
        FInspectorRenderer.IsPlottingMove := False;
        AudioManager.PlayDirectiveToggle;
        ShowToast('FLEET MOVE ORDER TRANSMITTED -> ' + UpperCase(HitSys.Name), SEVERITY_SUCCESS);
      end
      else
        ShowToast(FTurnProcessor.LastError, SEVERITY_WARNING);
    end
    else
    begin
      FInspectorRenderer.IsPlottingMove := False;
      ShowToast('MOVE VECTOR PLOTTING CANCELLED', SEVERITY_INFO, 2.0);
    end;
    Exit;
  end;

  HitFleet := HitTestRadarFleet(AX, AY);
  if HitFleet <> nil then
  begin
    FInspectorRenderer.SelectFleet(HitFleet.ID);
    AudioManager.PlayRadarPing;
    Exit;
  end;

  HitSys := HitTestRadarSystem(AX, AY);
  if HitSys <> nil then
  begin
    FInspectorRenderer.SelectSystem(HitSys.ID);
    AudioManager.PlayRadarPing;
  end
  else
  begin
    FInspectorRenderer.ClearSelection;
    AudioManager.PlayUIClick;
  end;
end;

procedure TMainForm.HandleBlueprintMouseDown(Button: TMouseButton;
  AX, AY: Integer);
var
  BP: TShipBlueprint;
  Hull: THullDef;
  Player: TFaction;
  Hit: TBlueprintHitResult;
  Check: TPlacementCheckResult;
begin
  BP := GetActiveBlueprint;
  Player := GetPlayerFaction;
  Hull := nil;
  if BP <> nil then
    Hull := FindHullDefByID(FGameState.Hulls, BP.HullID);

  Hit := FBlueprintRenderer.HitTest(AX, AY, BP, FGameState.Components);

  if Button = mbRight then
  begin
    if (Hit.Kind = bhkGridCell) and (BP <> nil) then
    begin
      if BP.RemoveModuleAt(Hit.GridCol, Hit.GridRow, FGameState.Components) then
      begin
        TBlueprintValidator.ValidateAndApply(BP, FGameState.Hulls,
          FGameState.Components, Player);
        AudioManager.PlayUIClick;
      end
      else if FBlueprintRenderer.SelectedComponentID <> '' then
      begin
        FBlueprintRenderer.ClearSelectedComponent;
        AudioManager.PlayUIClick;
      end;
    end
    else if FBlueprintRenderer.SelectedComponentID <> '' then
    begin
      FBlueprintRenderer.ClearSelectedComponent;
      AudioManager.PlayUIClick;
    end;
    Exit;
  end;

  case Hit.Kind of
    bhkBtnClose:
      SwitchView(cvmSectorMap);
    bhkBlueprintTab:
      begin
        FActiveBlueprintID := Hit.TargetID;
        AudioManager.PlayUIClick;
      end;
    bhkBtnNewBlueprint:
      CreateNewPlayerBlueprint;
    bhkHullOption:
      begin
        if (BP <> nil) and (BP.HullID <> Hit.TargetID) then
        begin
          BP.HullID := Hit.TargetID;
          BP.ClearModules;
          TBlueprintValidator.ValidateAndApply(BP, FGameState.Hulls,
            FGameState.Components, Player);
          AudioManager.PlayDirectiveToggle;
          ShowToast('HULL CHASSIS CHANGED // GRID CLEARED', SEVERITY_INFO);
        end;
      end;
    bhkCategoryTab:
      begin
        FBlueprintRenderer.SetCategoryFilter(Hit.CategoryFilter);
        AudioManager.PlayUIClick;
      end;
    bhkComponentItem:
      begin
        if FBlueprintRenderer.SelectedComponentID = Hit.TargetID then
          FBlueprintRenderer.ClearSelectedComponent
        else
          FBlueprintRenderer.SelectComponent(Hit.TargetID);
        AudioManager.PlayUIClick;
      end;
    bhkBtnRotate:
      begin
        FBlueprintRenderer.ToggleRotation;
        AudioManager.PlayUIClick;
      end;
    bhkBtnClearGrid:
      begin
        if BP <> nil then
        begin
          BP.ClearModules;
          TBlueprintValidator.ValidateAndApply(BP, FGameState.Hulls,
            FGameState.Components, Player);
          AudioManager.PlayUIClick;
          ShowToast('SCHEMATIC HARDPOINTS CLEARED', SEVERITY_INFO);
        end;
      end;
    bhkBtnSaveBlueprint:
      begin
        if (BP <> nil) and TBlueprintValidator.ValidateAndApply(
           BP, FGameState.Hulls, FGameState.Components, Player) then
        begin
          FTurnProcessor.Economy.RecalculateAllFactions(FGameState);
          FSaveLoad.SaveGame(FGameState);
          AudioManager.PlayDirectiveToggle;
          ShowToast('BLUEPRINT SPECIFICATION SAVED: ' + UpperCase(BP.Name), SEVERITY_SUCCESS);
        end
        else
          ShowToast('BLUEPRINT INVALID // RESOLVE ERRORS BEFORE SAVING', SEVERITY_WARNING);
      end;
    bhkGridCell:
      begin
        if (BP <> nil) and (Hull <> nil) and
           (FBlueprintRenderer.SelectedComponentID <> '') then
        begin
          Check := TBlueprintValidator.TryPlaceComponent(
            Hull,
            BP,
            FGameState.Components,
            FBlueprintRenderer.SelectedComponentID,
            Hit.GridCol,
            Hit.GridRow,
            FBlueprintRenderer.PlacementRotated,
            Player
          );
          if Check.Valid then
          begin
            TBlueprintValidator.ValidateAndApply(BP, FGameState.Hulls,
              FGameState.Components, Player);
            AudioManager.PlayDirectiveToggle;
          end
          else
            ShowToast(UpperCase(Check.Message), SEVERITY_WARNING, 2.5);
        end;
      end;
  end;
end;

procedure TMainForm.HandleSenateMouseDown(Button: TMouseButton;
  AX, AY: Integer);
var
  Hit: TSenateHitResult;
  Player: TFaction;
  Res: TSenateResolution;
  ExistingLev, MaxLev, I: Integer;
begin
  if Button <> mbLeft then
    Exit;

  Player := GetPlayerFaction;
  Hit := FSenateRenderer.HitTest(AX, AY);

  case Hit.Kind of
    shkBtnClose:
      SwitchView(cvmSectorMap);
    shkDocketFilterTab:
      begin
        FSenateRenderer.SetDocketFilter(Hit.DocketFilter);
        AudioManager.PlayUIClick;
      end;
    shkResolutionCard:
      begin
        FSenateRenderer.SelectResolution(Hit.TargetID);
        AudioManager.PlayUIClick;
      end;
    shkFactionCard:
      begin
        FSenateRenderer.SelectedFactionID := Hit.TargetID;
        AudioManager.PlayUIClick;
      end;
    shkLeverageDec, shkLeverageInc, shkLeverageReset:
      begin
        if Player <> nil then
        begin
          ExistingLev := 0;
          Res := FindResolutionByID(FGameState.Resolutions, FGameState.ActiveResolutionID);
          if Res <> nil then
            for I := 0 to Res.Votes.Count - 1 do
              if Res.Votes[I].FactionID = Player.ID then
              begin
                ExistingLev := Res.Votes[I].LeverageCommitted;
                Break;
              end;
          MaxLev := Player.Leverage + ExistingLev;

          if Hit.Kind = shkLeverageDec then
            FSenateRenderer.AdjustPendingLeverage(-LEVERAGE_PER_SENATE_VOTE, MaxLev)
          else if Hit.Kind = shkLeverageInc then
            FSenateRenderer.AdjustPendingLeverage(LEVERAGE_PER_SENATE_VOTE, MaxLev)
          else
            FSenateRenderer.ResetPendingLeverage;

          AudioManager.PlayUIClick;
        end;
      end;
    shkVoteFor, shkVoteAgainst, shkVoteAbstain:
      begin
        if Hit.Kind = shkVoteFor then
        begin
          if FTurnProcessor.CastSenateVote(FGameState, FGameState.PlayerFactionID,
             Hit.TargetID, VOTE_CHOICE_FOR, FSenateRenderer.PendingLeverage) then
          begin
            AudioManager.PlayDirectiveToggle;
            ShowToast('BALLOT RECORDED: FOR', SEVERITY_SUCCESS);
          end
          else
            ShowToast(FTurnProcessor.LastError, SEVERITY_WARNING);
        end
        else if Hit.Kind = shkVoteAgainst then
        begin
          if FTurnProcessor.CastSenateVote(FGameState, FGameState.PlayerFactionID,
             Hit.TargetID, VOTE_CHOICE_AGAINST, FSenateRenderer.PendingLeverage) then
          begin
            AudioManager.PlayDirectiveToggle;
            ShowToast('BALLOT RECORDED: AGAINST', SEVERITY_SUCCESS);
          end
          else
            ShowToast(FTurnProcessor.LastError, SEVERITY_WARNING);
        end
        else
        begin
          if FTurnProcessor.CastSenateVote(FGameState, FGameState.PlayerFactionID,
             Hit.TargetID, VOTE_CHOICE_ABSTAIN, 0) then
          begin
            FSenateRenderer.ResetPendingLeverage;
            AudioManager.PlayUIClick;
            ShowToast('BALLOT RECORDED: ABSTAIN', SEVERITY_INFO);
          end
          else
            ShowToast(FTurnProcessor.LastError, SEVERITY_WARNING);
        end;
      end;
  end;
end;

procedure TMainForm.HandleTechMouseDown(Button: TMouseButton; AX, AY: Integer);
var
  Hit: TTechHitResult;
  Player: TFaction;
begin
  if Button <> mbLeft then
    Exit;

  Player := GetPlayerFaction;
  Hit := FTechRenderer.HitTest(AX, AY);

  case Hit.Kind of
    tkhBtnClose:
      SwitchView(cvmSectorMap);
    tkhBranchTab:
      begin
        FTechRenderer.SetBranchFilter(Hit.BranchID);
        AudioManager.PlayUIClick;
      end;
    tkhTechNode, tkhPrereqLink:
      begin
        FTechRenderer.SelectTech(Hit.TargetID);
        AudioManager.PlayUIClick;
      end;
    tkhBtnStartResearch:
      begin
        if FTurnProcessor.Economy.StartResearch(FGameState, Player, Hit.TargetID) then
        begin
          AudioManager.PlayDirectiveToggle;
          ShowToast('RESEARCH PROJECT ASSIGNED', SEVERITY_SUCCESS);
        end
        else
          ShowToast(FTurnProcessor.Economy.LastError, SEVERITY_WARNING);
      end;
  end;
end;

procedure TMainForm.pbCanvasMouseDown(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Integer);
var
  HudKind: THudButtonKind;
begin
  if FShowEndModal then
  begin
    if Button = mbLeft then
    begin
      HudKind := HitTestHud(X, Y);
      if (HudKind = hbkModalNewGame) or (HudKind = hbkModalDismiss) then
        HandleHudButtonClick(HudKind);
    end;
    pbCanvas.Invalidate;
    Exit;
  end;

  if Button = mbLeft then
  begin
    HudKind := HitTestHud(X, Y);
    if HudKind <> hbkNone then
    begin
      HandleHudButtonClick(HudKind);
      pbCanvas.Invalidate;
      Exit;
    end;
  end;

  case FViewMode of
    cvmSectorMap:
      begin
        if PtInRectI(FLeftPanelRect, X, Y) then
        begin
          if Button = mbLeft then
            HandleTelemetryClick(X, Y);
        end
        else if PtInRectI(FRightPanelRect, X, Y) then
        begin
          if Button = mbLeft then
            HandleInspectorClick(X, Y);
        end
        else if PtInRectI(FRadarViewportRect, X, Y) then
        begin
          if (Button = mbRight) or (Button = mbMiddle) then
          begin
            if FInspectorRenderer.IsPlottingMove and (Button = mbRight) then
            begin
              FInspectorRenderer.IsPlottingMove := False;
              ShowToast('MOVE VECTOR PLOTTING CANCELLED', SEVERITY_INFO, 2.0);
            end
            else
            begin
              FIsPanningRadar := True;
              FPanStartMouse := Point(X, Y);
              FPanStartCamX := FRadarCamX;
              FPanStartCamY := FRadarCamY;
            end;
          end
          else if Button = mbLeft then
            HandleRadarLeftClick(X, Y);
        end;
      end;
    cvmBlueprint:
      HandleBlueprintMouseDown(Button, X, Y);
    cvmSenate:
      HandleSenateMouseDown(Button, X, Y);
    cvmTechTree:
      HandleTechMouseDown(Button, X, Y);
  end;

  pbCanvas.Invalidate;
end;

procedure TMainForm.pbCanvasMouseMove(Sender: TObject; Shift: TShiftState;
  X, Y: Integer);
var
  Sys: TStarSystem;
  Fleet: TFleet;
begin
  FHoveredHudKind := HitTestHud(X, Y);

  if FShowEndModal then
    Exit;

  if FIsPanningRadar and (FRadarZoom > 0.01) then
  begin
    FRadarCamX := FPanStartCamX - ((X - FPanStartMouse.X) / FRadarZoom);
    FRadarCamY := FPanStartCamY - ((Y - FPanStartMouse.Y) / FRadarZoom);
    pbCanvas.Invalidate;
    Exit;
  end;

  case FViewMode of
    cvmSectorMap:
      begin
        FTelemetryRenderer.UpdateHover(X, Y);
        FInspectorRenderer.UpdateHover(X, Y);

        if PtInRectI(FRadarViewportRect, X, Y) then
        begin
          Fleet := HitTestRadarFleet(X, Y);
          if Fleet <> nil then
          begin
            FHoveredFleetID := Fleet.ID;
            FHoveredSystemID := '';
          end
          else
          begin
            FHoveredFleetID := '';
            Sys := HitTestRadarSystem(X, Y);
            if Sys <> nil then
              FHoveredSystemID := Sys.ID
            else
              FHoveredSystemID := '';
          end;
        end
        else
        begin
          FHoveredFleetID := '';
          FHoveredSystemID := '';
        end;
      end;
    cvmBlueprint:
      FBlueprintRenderer.UpdateHover(X, Y, GetActiveBlueprint, FGameState.Components);
    cvmSenate:
      FSenateRenderer.UpdateHover(X, Y);
    cvmTechTree:
      FTechRenderer.UpdateHover(X, Y);
  end;
end;

procedure TMainForm.pbCanvasMouseUp(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Integer);
begin
  if (Button = mbRight) or (Button = mbMiddle) then
    FIsPanningRadar := False;
end;

procedure TMainForm.pbCanvasDblClick(Sender: TObject);
var
  Pt: TPoint;
  Sys: TStarSystem;
begin
  if (FViewMode <> cvmSectorMap) or FShowEndModal then
    Exit;

  Pt := pbCanvas.ScreenToClient(Mouse.CursorPos);
  if PtInRectI(FRadarViewportRect, Pt.X, Pt.Y) then
  begin
    Sys := HitTestRadarSystem(Pt.X, Pt.Y);
    if Sys <> nil then
    begin
      FInspectorRenderer.SelectSystem(Sys.ID);
      CenterRadarOnSystem(Sys.ID);
      AudioManager.PlayRadarPing;
      pbCanvas.Invalidate;
    end;
  end;
end;

procedure TMainForm.pbCanvasMouseWheel(Sender: TObject; Shift: TShiftState;
  WheelDelta: Integer; MousePos: TPoint; var Handled: Boolean);
var
  ScrollDelta: Integer;
  ZoomFactor: Double;
begin
  Handled := True;
  if FShowEndModal then
    Exit;

  if WheelDelta > 0 then
    ScrollDelta := -42
  else
    ScrollDelta := 42;

  case FViewMode of
    cvmSectorMap:
      begin
        if PtInRectI(FLeftPanelRect, MousePos.X, MousePos.Y) then
          FTelemetryRenderer.ScrollBy(ScrollDelta)
        else if PtInRectI(FRightPanelRect, MousePos.X, MousePos.Y) then
          FInspectorRenderer.ScrollBy(ScrollDelta)
        else if PtInRectI(FRadarViewportRect, MousePos.X, MousePos.Y) then
        begin
          if WheelDelta > 0 then
            ZoomFactor := 1.12
          else
            ZoomFactor := 0.89;
          FRadarZoom := EnsureRange(FRadarZoom * ZoomFactor, RADAR_MIN_ZOOM, RADAR_MAX_ZOOM);
        end;
      end;
    cvmBlueprint:
      FBlueprintRenderer.ScrollPaletteBy(ScrollDelta);
    cvmSenate:
      FSenateRenderer.ScrollDocketBy(ScrollDelta);
    cvmTechTree:
      begin
        if ssShift in Shift then
          FTechRenderer.ScrollBy(ScrollDelta * 2, 0)
        else
          FTechRenderer.ScrollBy(0, ScrollDelta);
      end;
  end;

  pbCanvas.Invalidate;
end;

procedure TMainForm.FormKeyDown(Sender: TObject; var Key: Word;
  Shift: TShiftState);
begin
  case Key of
    VK_ESCAPE:
      begin
        if FShowEndModal then
          FShowEndModal := False
        else if FInspectorRenderer.IsPlottingMove then
        begin
          FInspectorRenderer.IsPlottingMove := False;
          ShowToast('MOVE VECTOR PLOTTING CANCELLED', SEVERITY_INFO, 2.0);
        end
        else if FViewMode <> cvmSectorMap then
          SwitchView(cvmSectorMap)
        else
          FInspectorRenderer.ClearSelection;
        Key := 0;
      end;
    VK_1:
      begin
        SwitchView(cvmSectorMap);
        Key := 0;
      end;
    VK_2:
      begin
        SwitchView(cvmBlueprint);
        Key := 0;
      end;
    VK_3:
      begin
        SwitchView(cvmSenate);
        Key := 0;
      end;
    VK_4:
      begin
        SwitchView(cvmTechTree);
        Key := 0;
      end;
    VK_R:
      begin
        if FViewMode = cvmBlueprint then
        begin
          FBlueprintRenderer.ToggleRotation;
          AudioManager.PlayUIClick;
          Key := 0;
        end;
      end;
    VK_M:
      begin
        AudioManager.ToggleMute;
        if AudioManager.Muted then
          ShowToast('AUDIO MUTED', SEVERITY_INFO, 2.0)
        else
          ShowToast('AUDIO UNMUTED', SEVERITY_INFO, 2.0);
        Key := 0;
      end;
    VK_HOME:
      begin
        if FViewMode = cvmSectorMap then
        begin
          ResetRadarCamera;
          AudioManager.PlayRadarPing;
          Key := 0;
        end;
      end;
    VK_SPACE, VK_RETURN:
      begin
        if (FViewMode = cvmSectorMap) and (not FShowEndModal) then
        begin
          ExecuteNextTurn;
          Key := 0;
        end;
      end;
    VK_F5:
      begin
        SaveCurrentCampaign;
        Key := 0;
      end;
    VK_F9:
      begin
        LoadSavedCampaign;
        Key := 0;
      end;
  end;

  pbCanvas.Invalidate;
end;

end.
