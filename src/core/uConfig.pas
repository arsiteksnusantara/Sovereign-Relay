unit uConfig;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, IniFiles, uConstants;

const
  CFG_DEFAULT_FILE          = 'settings.ini';
  CFG_DEFAULT_WIDTH         = 1366;
  CFG_DEFAULT_HEIGHT        = 768;
  CFG_MIN_WIDTH             = 1280;
  CFG_MIN_HEIGHT            = 720;
  CFG_DEFAULT_FPS           = 30;
  CFG_MIN_FPS               = 15;
  CFG_MAX_FPS               = 120;
  CFG_DEFAULT_DB_FILE       = 'campaign.db';
  CFG_DEFAULT_SCHEMA_FILE   = 'schema.sql';

type
  { TGameConfig }

  TGameConfig = class
  private
    FConfigPath: string;
    FLastError: string;
    FIsLoaded: Boolean;

    { Display }
    FWindowWidth: Integer;
    FWindowHeight: Integer;
    FFullscreen: Boolean;
    FTargetFPS: Integer;
    FShowFPS: Boolean;

    { Audio }
    FAudioEnabled: Boolean;
    FAudioMuted: Boolean;
    FMasterVolume: Single;
    FAmbienceVolume: Single;
    FSFXVolume: Single;
    FAudioSampleRate: Integer;

    { Graphics / Console UI }
    FShowScanlines: Boolean;
    FScanlineAlpha: Byte;
    FShowRadarSweep: Boolean;
    FShowRelayCoverage: Boolean;
    FUIScale: Single;

    { Gameplay }
    FDefaultDifficulty: string;
    FAutoSaveInterval: Integer;
    FConfirmEndTurn: Boolean;
    FAutoCenterOnAlert: Boolean;

    { Asset Paths }
    FAssetDir: string;
    FConfigDir: string;
    FDataDir: string;
    FAudioDir: string;
    FDatabaseFile: string;
    FSchemaFile: string;

    function GetInvariantFS: TFormatSettings;
    function ReadFloatInv(AIni: TIniFile; const ASection, AKey: string;
      ADefault: Single): Single;
    procedure WriteFloatInv(AIni: TIniFile; const ASection, AKey: string;
      AValue: Single);

    procedure SetWindowWidth(AValue: Integer);
    procedure SetWindowHeight(AValue: Integer);
    procedure SetTargetFPS(AValue: Integer);
    procedure SetMasterVolume(AValue: Single);
    procedure SetAmbienceVolume(AValue: Single);
    procedure SetSFXVolume(AValue: Single);
    procedure SetAudioSampleRate(AValue: Integer);
    procedure SetUIScale(AValue: Single);
    procedure SetDefaultDifficulty(const AValue: string);
    procedure SetAutoSaveInterval(AValue: Integer);

    function GetFrameIntervalMS: Integer;
    function GetDatabasePath: string;
    function GetSchemaPath: string;
  public
    constructor Create;

    procedure ResetDefaults;
    procedure ResolvePaths(const ABaseDir: string = '');

    function LoadFromFile(const AFileName: string = ''): Boolean;
    function SaveToFile(const AFileName: string = ''): Boolean;
    function LoadOrCreate(const AFileName: string = ''): Boolean;

    property ConfigPath: string read FConfigPath write FConfigPath;
    property LastError: string read FLastError;
    property IsLoaded: Boolean read FIsLoaded;

    property WindowWidth: Integer read FWindowWidth write SetWindowWidth;
    property WindowHeight: Integer read FWindowHeight write SetWindowHeight;
    property Fullscreen: Boolean read FFullscreen write FFullscreen;
    property TargetFPS: Integer read FTargetFPS write SetTargetFPS;
    property FrameIntervalMS: Integer read GetFrameIntervalMS;
    property ShowFPS: Boolean read FShowFPS write FShowFPS;

    property AudioEnabled: Boolean read FAudioEnabled write FAudioEnabled;
    property AudioMuted: Boolean read FAudioMuted write FAudioMuted;
    property MasterVolume: Single read FMasterVolume write SetMasterVolume;
    property AmbienceVolume: Single read FAmbienceVolume write SetAmbienceVolume;
    property SFXVolume: Single read FSFXVolume write SetSFXVolume;
    property AudioSampleRate: Integer read FAudioSampleRate write SetAudioSampleRate;

    property ShowScanlines: Boolean read FShowScanlines write FShowScanlines;
    property ScanlineAlpha: Byte read FScanlineAlpha write FScanlineAlpha;
    property ShowRadarSweep: Boolean read FShowRadarSweep write FShowRadarSweep;
    property ShowRelayCoverage: Boolean read FShowRelayCoverage write FShowRelayCoverage;
    property UIScale: Single read FUIScale write SetUIScale;

    property DefaultDifficulty: string read FDefaultDifficulty write SetDefaultDifficulty;
    property AutoSaveInterval: Integer read FAutoSaveInterval write SetAutoSaveInterval;
    property ConfirmEndTurn: Boolean read FConfirmEndTurn write FConfirmEndTurn;
    property AutoCenterOnAlert: Boolean read FAutoCenterOnAlert write FAutoCenterOnAlert;

    property AssetDir: string read FAssetDir;
    property ConfigDir: string read FConfigDir;
    property DataDir: string read FDataDir;
    property AudioDir: string read FAudioDir;
    property DatabaseFile: string read FDatabaseFile write FDatabaseFile;
    property SchemaFile: string read FSchemaFile write FSchemaFile;
    property DatabasePath: string read GetDatabasePath;
    property SchemaPath: string read GetSchemaPath;
  end;

function GameConfig: TGameConfig;

implementation

var
  GGameConfigInstance: TGameConfig = nil;

function GameConfig: TGameConfig;
begin
  if GGameConfigInstance = nil then
    GGameConfigInstance := TGameConfig.Create;
  Result := GGameConfigInstance;
end;

{ TGameConfig }

constructor TGameConfig.Create;
begin
  inherited Create;
  FIsLoaded := False;
  FLastError := '';
  ResetDefaults;
  ResolvePaths;
end;

function TGameConfig.GetInvariantFS: TFormatSettings;
begin
  Result := DefaultFormatSettings;
  Result.DecimalSeparator := '.';
  Result.ThousandSeparator := ',';
end;

function TGameConfig.ReadFloatInv(AIni: TIniFile;
  const ASection, AKey: string; ADefault: Single): Single;
var
  Raw: string;
  Parsed: Double;
begin
  Raw := Trim(AIni.ReadString(ASection, AKey, ''));
  if Raw = '' then
    Exit(ADefault);
  Raw := StringReplace(Raw, ',', '.', [rfReplaceAll]);
  if TryStrToFloat(Raw, Parsed, GetInvariantFS) then
    Result := Parsed
  else
    Result := ADefault;
end;

procedure TGameConfig.WriteFloatInv(AIni: TIniFile;
  const ASection, AKey: string; AValue: Single);
begin
  AIni.WriteString(ASection, AKey, FloatToStrF(AValue, ffFixed, 4, 2, GetInvariantFS));
end;

procedure TGameConfig.SetWindowWidth(AValue: Integer);
begin
  FWindowWidth := Max(CFG_MIN_WIDTH, AValue);
end;

procedure TGameConfig.SetWindowHeight(AValue: Integer);
begin
  FWindowHeight := Max(CFG_MIN_HEIGHT, AValue);
end;

procedure TGameConfig.SetTargetFPS(AValue: Integer);
begin
  FTargetFPS := EnsureRange(AValue, CFG_MIN_FPS, CFG_MAX_FPS);
end;

procedure TGameConfig.SetMasterVolume(AValue: Single);
begin
  FMasterVolume := EnsureRange(AValue, 0.0, 1.0);
end;

procedure TGameConfig.SetAmbienceVolume(AValue: Single);
begin
  FAmbienceVolume := EnsureRange(AValue, 0.0, 1.0);
end;

procedure TGameConfig.SetSFXVolume(AValue: Single);
begin
  FSFXVolume := EnsureRange(AValue, 0.0, 1.0);
end;

procedure TGameConfig.SetAudioSampleRate(AValue: Integer);
begin
  if AValue < 22050 then
    FAudioSampleRate := DEFAULT_AUDIO_SAMPLE_RATE
  else
    FAudioSampleRate := AValue;
end;

procedure TGameConfig.SetUIScale(AValue: Single);
begin
  FUIScale := EnsureRange(AValue, 0.75, 2.0);
end;

procedure TGameConfig.SetDefaultDifficulty(const AValue: string);
var
  Key: string;
begin
  Key := UpperCase(Trim(AValue));
  if (Key = UpperCase(DIFFICULTY_NORMAL)) or
     (Key = UpperCase(DIFFICULTY_HARD)) or
     (Key = UpperCase(DIFFICULTY_CHANCELLOR)) then
    FDefaultDifficulty := Key
  else
    FDefaultDifficulty := DIFFICULTY_NORMAL;
end;

procedure TGameConfig.SetAutoSaveInterval(AValue: Integer);
begin
  FAutoSaveInterval := EnsureRange(AValue, 0, 50);
end;

function TGameConfig.GetFrameIntervalMS: Integer;
begin
  Result := Max(8, Round(1000.0 / Max(1, FTargetFPS)));
end;

function TGameConfig.GetDatabasePath: string;
begin
  if ExtractFileDrive(FDatabaseFile) <> '' then
    Result := FDatabaseFile
  else
    Result := IncludeTrailingPathDelimiter(FDataDir) + FDatabaseFile;
end;

function TGameConfig.GetSchemaPath: string;
begin
  if ExtractFileDrive(FSchemaFile) <> '' then
    Result := FSchemaFile
  else
    Result := IncludeTrailingPathDelimiter(FDataDir) + FSchemaFile;
end;

procedure TGameConfig.ResetDefaults;
begin
  FWindowWidth := CFG_DEFAULT_WIDTH;
  FWindowHeight := CFG_DEFAULT_HEIGHT;
  FFullscreen := False;
  FTargetFPS := CFG_DEFAULT_FPS;
  FShowFPS := False;

  FAudioEnabled := True;
  FAudioMuted := False;
  FMasterVolume := DEFAULT_MASTER_VOLUME;
  FAmbienceVolume := DEFAULT_AMBIENCE_VOLUME;
  FSFXVolume := DEFAULT_SFX_VOLUME;
  FAudioSampleRate := DEFAULT_AUDIO_SAMPLE_RATE;

  FShowScanlines := True;
  FScanlineAlpha := UI_SCANLINE_ALPHA;
  FShowRadarSweep := True;
  FShowRelayCoverage := True;
  FUIScale := 1.0;

  FDefaultDifficulty := DIFFICULTY_NORMAL;
  FAutoSaveInterval := DEFAULT_AUTOSAVE_INTERVAL;
  FConfirmEndTurn := False;
  FAutoCenterOnAlert := True;

  FDatabaseFile := CFG_DEFAULT_DB_FILE;
  FSchemaFile := CFG_DEFAULT_SCHEMA_FILE;
end;

procedure TGameConfig.ResolvePaths(const ABaseDir: string);
var
  BaseDir: string;
begin
  if Trim(ABaseDir) <> '' then
    BaseDir := IncludeTrailingPathDelimiter(ABaseDir)
  else
    BaseDir := ExtractFilePath(ParamStr(0));

  FAssetDir := BaseDir + 'asset';
  if not DirectoryExists(FAssetDir) then
    FAssetDir := ExpandFileName(BaseDir + '..' + DirectorySeparator + 'bin' +
      DirectorySeparator + 'asset');

  FConfigDir := IncludeTrailingPathDelimiter(FAssetDir) + 'config';
  FDataDir := IncludeTrailingPathDelimiter(FAssetDir) + 'data';
  FAudioDir := IncludeTrailingPathDelimiter(FAssetDir) + 'audio';

  if FConfigPath = '' then
    FConfigPath := IncludeTrailingPathDelimiter(FConfigDir) + CFG_DEFAULT_FILE;
end;

function TGameConfig.LoadFromFile(const AFileName: string): Boolean;
var
  TargetPath: string;
  Ini: TIniFile;
begin
  Result := False;
  FLastError := '';

  if Trim(AFileName) <> '' then
    TargetPath := AFileName
  else
    TargetPath := FConfigPath;

  if (TargetPath = '') or (not FileExists(TargetPath)) then
  begin
    FLastError := 'Configuration file not found: ' + TargetPath;
    Exit;
  end;

  FConfigPath := TargetPath;
  Ini := nil;
  try
    try
      Ini := TIniFile.Create(TargetPath);

      SetWindowWidth(Ini.ReadInteger('Display', 'WindowWidth', CFG_DEFAULT_WIDTH));
      SetWindowHeight(Ini.ReadInteger('Display', 'WindowHeight', CFG_DEFAULT_HEIGHT));
      FFullscreen := Ini.ReadBool('Display', 'Fullscreen', False);
      SetTargetFPS(Ini.ReadInteger('Display', 'TargetFPS', CFG_DEFAULT_FPS));
      FShowFPS := Ini.ReadBool('Display', 'ShowFPS', False);

      FAudioEnabled := Ini.ReadBool('Audio', 'Enabled', True);
      FAudioMuted := Ini.ReadBool('Audio', 'Muted', False);
      SetMasterVolume(ReadFloatInv(Ini, 'Audio', 'MasterVolume', DEFAULT_MASTER_VOLUME));
      SetAmbienceVolume(ReadFloatInv(Ini, 'Audio', 'AmbienceVolume', DEFAULT_AMBIENCE_VOLUME));
      SetSFXVolume(ReadFloatInv(Ini, 'Audio', 'SFXVolume', DEFAULT_SFX_VOLUME));
      SetAudioSampleRate(Ini.ReadInteger('Audio', 'SampleRate', DEFAULT_AUDIO_SAMPLE_RATE));

      FShowScanlines := Ini.ReadBool('Graphics', 'ShowScanlines', True);
      FScanlineAlpha := Byte(EnsureRange(
        Ini.ReadInteger('Graphics', 'ScanlineAlpha', UI_SCANLINE_ALPHA), 0, 128));
      FShowRadarSweep := Ini.ReadBool('Graphics', 'ShowRadarSweep', True);
      FShowRelayCoverage := Ini.ReadBool('Graphics', 'ShowRelayCoverage', True);
      SetUIScale(ReadFloatInv(Ini, 'Graphics', 'UIScale', 1.0));

      SetDefaultDifficulty(Ini.ReadString('Gameplay', 'DefaultDifficulty', DIFFICULTY_NORMAL));
      SetAutoSaveInterval(Ini.ReadInteger('Gameplay', 'AutoSaveInterval', DEFAULT_AUTOSAVE_INTERVAL));
      FConfirmEndTurn := Ini.ReadBool('Gameplay', 'ConfirmEndTurn', False);
      FAutoCenterOnAlert := Ini.ReadBool('Gameplay', 'AutoCenterOnAlert', True);

      FDatabaseFile := Ini.ReadString('Paths', 'DatabaseFile', CFG_DEFAULT_DB_FILE);
      FSchemaFile := Ini.ReadString('Paths', 'SchemaFile', CFG_DEFAULT_SCHEMA_FILE);

      FIsLoaded := True;
      Result := True;
    except
      on E: Exception do
      begin
        FLastError := 'Failed loading config: ' + E.Message;
        Result := False;
      end;
    end;
  finally
    Ini.Free;
  end;
end;

function TGameConfig.SaveToFile(const AFileName: string): Boolean;
var
  TargetPath, DirPath: string;
  Ini: TIniFile;
begin
  Result := False;
  FLastError := '';

  if Trim(AFileName) <> '' then
    TargetPath := AFileName
  else
    TargetPath := FConfigPath;

  if TargetPath = '' then
  begin
    FLastError := 'Configuration file path is empty.';
    Exit;
  end;

  FConfigPath := TargetPath;
  DirPath := ExtractFileDir(TargetPath);
  if (DirPath <> '') and (not DirectoryExists(DirPath)) then
    ForceDirectories(DirPath);

  Ini := nil;
  try
    try
      Ini := TIniFile.Create(TargetPath);
      Ini.CacheUpdates := True;

      Ini.WriteInteger('Display', 'WindowWidth', FWindowWidth);
      Ini.WriteInteger('Display', 'WindowHeight', FWindowHeight);
      Ini.WriteBool('Display', 'Fullscreen', FFullscreen);
      Ini.WriteInteger('Display', 'TargetFPS', FTargetFPS);
      Ini.WriteBool('Display', 'ShowFPS', FShowFPS);

      Ini.WriteBool('Audio', 'Enabled', FAudioEnabled);
      Ini.WriteBool('Audio', 'Muted', FAudioMuted);
      WriteFloatInv(Ini, 'Audio', 'MasterVolume', FMasterVolume);
      WriteFloatInv(Ini, 'Audio', 'AmbienceVolume', FAmbienceVolume);
      WriteFloatInv(Ini, 'Audio', 'SFXVolume', FSFXVolume);
      Ini.WriteInteger('Audio', 'SampleRate', FAudioSampleRate);

      Ini.WriteBool('Graphics', 'ShowScanlines', FShowScanlines);
      Ini.WriteInteger('Graphics', 'ScanlineAlpha', FScanlineAlpha);
      Ini.WriteBool('Graphics', 'ShowRadarSweep', FShowRadarSweep);
      Ini.WriteBool('Graphics', 'ShowRelayCoverage', FShowRelayCoverage);
      WriteFloatInv(Ini, 'Graphics', 'UIScale', FUIScale);

      Ini.WriteString('Gameplay', 'DefaultDifficulty', FDefaultDifficulty);
      Ini.WriteInteger('Gameplay', 'AutoSaveInterval', FAutoSaveInterval);
      Ini.WriteBool('Gameplay', 'ConfirmEndTurn', FConfirmEndTurn);
      Ini.WriteBool('Gameplay', 'AutoCenterOnAlert', FAutoCenterOnAlert);

      Ini.WriteString('Paths', 'DatabaseFile', FDatabaseFile);
      Ini.WriteString('Paths', 'SchemaFile', FSchemaFile);

      Ini.UpdateFile;
      Result := True;
    except
      on E: Exception do
      begin
        FLastError := 'Failed saving config: ' + E.Message;
        Result := False;
      end;
    end;
  finally
    Ini.Free;
  end;
end;

function TGameConfig.LoadOrCreate(const AFileName: string): Boolean;
var
  TargetPath: string;
begin
  if Trim(AFileName) <> '' then
    TargetPath := AFileName
  else
    TargetPath := FConfigPath;

  if FileExists(TargetPath) then
    Result := LoadFromFile(TargetPath)
  else
  begin
    ResetDefaults;
    Result := SaveToFile(TargetPath);
    FIsLoaded := Result;
  end;
end;

finalization
  FreeAndNil(GGameConfigInstance);

end.

