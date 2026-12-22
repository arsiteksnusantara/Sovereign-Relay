unit uAudioManager;

{$mode objfpc}{$H+}

interface

uses
  {$IFDEF WINDOWS}
  Windows,
  {$ENDIF}
  Classes, SysUtils, Math, bass, uConstants;

type
  TSfxType = (
    sfxUIClick,
    sfxDirectiveToggle,
    sfxRadarPing,
    sfxRelayStatic,
    sfxAlertCritical,
    sfxTurnExecute
  );

  { TAudioManager }

  TAudioManager = class
  private
    FInitialized: Boolean;
    FEnabled: Boolean;
    FMuted: Boolean;
    FMasterVolume: Single;
    FAmbienceVolume: Single;
    FSFXVolume: Single;
    FSampleRate: Integer;
    FAudioDir: string;
    FLastError: string;

    FAmbienceStream: HSTREAM;
    FAmbienceBuffer: TMemoryStream;
    FSfxBuffers: array[TSfxType] of TMemoryStream;

    function BuildPath(const AFileName: string): string;
    function LoadFileToMemory(const AFilePath: string;
      out ABuffer: TMemoryStream): Boolean;
    function ComputeEffectiveAmbienceVolume: Single;
    function ComputeEffectiveSFXVolume(AVolumeScale: Single = 1.0): Single;
    procedure ApplyAmbienceVolume;
    procedure FreeAllBuffers;

    procedure SetEnabled(AValue: Boolean);
    procedure SetMuted(AValue: Boolean);
    procedure SetMasterVolume(AValue: Single);
    procedure SetAmbienceVolume(AValue: Single);
    procedure SetSFXVolume(AValue: Single);
  public
    constructor Create;
    destructor Destroy; override;

    function Initialize(const AAudioDir: string; AWindowHandle: PtrUInt = 0;
      ASampleRate: Integer = DEFAULT_AUDIO_SAMPLE_RATE): Boolean;
    procedure Shutdown;

    procedure LoadAllAssets(const AAudioDir: string = '');
    function LoadAmbience(const AFileName: string): Boolean;
    function LoadSFX(ASfx: TSfxType; const AFileName: string): Boolean;

    procedure StartAmbience;
    procedure StopAmbience;
    procedure PauseAmbience;
    procedure ResumeAmbience;
    function IsAmbiencePlaying: Boolean;

    procedure PlaySFX(ASfx: TSfxType; AVolumeScale: Single = 1.0);
    procedure PlayUIClick;
    procedure PlayDirectiveToggle;
    procedure PlayRadarPing;
    procedure PlayRelayStatic;
    procedure PlayAlertCritical;
    procedure PlayTurnExecute;

    procedure SetVolumes(AMaster, AAmbience, ASFX: Single);
    procedure ToggleMute;

    property Initialized: Boolean read FInitialized;
    property Enabled: Boolean read FEnabled write SetEnabled;
    property Muted: Boolean read FMuted write SetMuted;
    property MasterVolume: Single read FMasterVolume write SetMasterVolume;
    property AmbienceVolume: Single read FAmbienceVolume write SetAmbienceVolume;
    property SFXVolume: Single read FSFXVolume write SetSFXVolume;
    property SampleRate: Integer read FSampleRate;
    property AudioDir: string read FAudioDir;
    property LastError: string read FLastError;
  end;

function AudioManager: TAudioManager;

implementation

var
  GAudioManagerInstance: TAudioManager = nil;

function AudioManager: TAudioManager;
begin
  if GAudioManagerInstance = nil then
    GAudioManagerInstance := TAudioManager.Create;
  Result := GAudioManagerInstance;
end;

{ TAudioManager }

constructor TAudioManager.Create;
var
  S: TSfxType;
begin
  inherited Create;
  FInitialized := False;
  FEnabled := True;
  FMuted := False;
  FMasterVolume := DEFAULT_MASTER_VOLUME;
  FAmbienceVolume := DEFAULT_AMBIENCE_VOLUME;
  FSFXVolume := DEFAULT_SFX_VOLUME;
  FSampleRate := DEFAULT_AUDIO_SAMPLE_RATE;
  FAudioDir := '';
  FLastError := '';

  FAmbienceStream := 0;
  FAmbienceBuffer := nil;
  for S := Low(TSfxType) to High(TSfxType) do
    FSfxBuffers[S] := nil;
end;

destructor TAudioManager.Destroy;
begin
  Shutdown;
  inherited Destroy;
end;

function TAudioManager.BuildPath(const AFileName: string): string;
begin
  if (FAudioDir = '') or (ExtractFileDrive(AFileName) <> '') then
    Result := AFileName
  else
    Result := IncludeTrailingPathDelimiter(FAudioDir) + AFileName;
end;

function TAudioManager.LoadFileToMemory(const AFilePath: string;
  out ABuffer: TMemoryStream): Boolean;
var
  FS: TFileStream;
begin
  Result := False;
  ABuffer := nil;

  if not FileExists(AFilePath) then
    Exit;

  FS := nil;
  try
    try
      FS := TFileStream.Create(AFilePath, fmOpenRead or fmShareDenyNone);
      if FS.Size <= 44 then
        Exit(False);

      ABuffer := TMemoryStream.Create;
      ABuffer.CopyFrom(FS, FS.Size);
      ABuffer.Position := 0;
      Result := True;
    except
      on E: Exception do
      begin
        FLastError := Format('Failed loading audio "%s": %s', [AFilePath, E.Message]);
        FreeAndNil(ABuffer);
        Result := False;
      end;
    end;
  finally
    FreeAndNil(FS);
  end;
end;

function TAudioManager.ComputeEffectiveAmbienceVolume: Single;
begin
  if (not FEnabled) or FMuted then
    Exit(0.0);
  Result := EnsureRange(FMasterVolume * FAmbienceVolume, 0.0, 1.0);
end;

function TAudioManager.ComputeEffectiveSFXVolume(AVolumeScale: Single): Single;
begin
  if (not FEnabled) or FMuted then
    Exit(0.0);
  Result := EnsureRange(FMasterVolume * FSFXVolume * AVolumeScale, 0.0, 1.0);
end;

procedure TAudioManager.ApplyAmbienceVolume;
begin
  if FInitialized and (FAmbienceStream <> 0) then
    BASS_ChannelSetAttribute(FAmbienceStream, BASS_ATTRIB_VOL,
      ComputeEffectiveAmbienceVolume);
end;

procedure TAudioManager.FreeAllBuffers;
var
  S: TSfxType;
begin
  FreeAndNil(FAmbienceBuffer);
  for S := Low(TSfxType) to High(TSfxType) do
    FreeAndNil(FSfxBuffers[S]);
end;

procedure TAudioManager.SetEnabled(AValue: Boolean);
begin
  if FEnabled = AValue then
    Exit;
  FEnabled := AValue;

  if not FEnabled then
    PauseAmbience
  else
  begin
    ApplyAmbienceVolume;
    ResumeAmbience;
  end;
end;

procedure TAudioManager.SetMuted(AValue: Boolean);
begin
  if FMuted = AValue then
    Exit;
  FMuted := AValue;
  ApplyAmbienceVolume;
end;

procedure TAudioManager.SetMasterVolume(AValue: Single);
begin
  FMasterVolume := EnsureRange(AValue, 0.0, 1.0);
  ApplyAmbienceVolume;
end;

procedure TAudioManager.SetAmbienceVolume(AValue: Single);
begin
  FAmbienceVolume := EnsureRange(AValue, 0.0, 1.0);
  ApplyAmbienceVolume;
end;

procedure TAudioManager.SetSFXVolume(AValue: Single);
begin
  FSFXVolume := EnsureRange(AValue, 0.0, 1.0);
end;

function TAudioManager.Initialize(const AAudioDir: string;
  AWindowHandle: PtrUInt; ASampleRate: Integer): Boolean;
var
  InitOK: Boolean;
begin
  Result := False;
  FLastError := '';

  if FInitialized then
    Shutdown;

  FAudioDir := AAudioDir;
  if ASampleRate > 0 then
    FSampleRate := ASampleRate
  else
    FSampleRate := DEFAULT_AUDIO_SAMPLE_RATE;

  try
    {$IFDEF WINDOWS}
    InitOK := BASS_Init(-1, DWORD(FSampleRate), 0, HWND(AWindowHandle), nil);
    {$ELSE}
    InitOK := BASS_Init(-1, DWORD(FSampleRate), 0, Pointer(AWindowHandle), nil);
    {$ENDIF}

    if not InitOK then
    begin
      FLastError := Format('BASS_Init failed (Error Code: %d).',
        [BASS_ErrorGetCode()]);
      Exit(False);
    end;

    FInitialized := True;
    LoadAllAssets(FAudioDir);
    Result := True;
  except
    on E: Exception do
    begin
      FLastError := 'Audio initialization exception: ' + E.Message;
      FInitialized := False;
      Result := False;
    end;
  end;
end;

procedure TAudioManager.Shutdown;
begin
  if FInitialized then
  begin
    if FAmbienceStream <> 0 then
    begin
      BASS_ChannelStop(FAmbienceStream);
      BASS_StreamFree(FAmbienceStream);
      FAmbienceStream := 0;
    end;
    BASS_Free();
    FInitialized := False;
  end;

  FreeAllBuffers;
end;

procedure TAudioManager.LoadAllAssets(const AAudioDir: string);
begin
  if AAudioDir <> '' then
    FAudioDir := AAudioDir;

  if not FInitialized then
    Exit;

  LoadAmbience(AUDIO_AMBIENCE_CONSOLE);
  LoadSFX(sfxUIClick, AUDIO_SFX_UI_CLICK);
  LoadSFX(sfxDirectiveToggle, AUDIO_SFX_DIRECTIVE);
  LoadSFX(sfxRadarPing, AUDIO_SFX_RADAR_PING);
  LoadSFX(sfxRelayStatic, AUDIO_SFX_RELAY_STATIC);
  LoadSFX(sfxAlertCritical, AUDIO_SFX_ALERT_CRITICAL);
  LoadSFX(sfxTurnExecute, AUDIO_SFX_TURN_EXECUTE);
end;

function TAudioManager.LoadAmbience(const AFileName: string): Boolean;
var
  FullPath: string;
  NewBuf: TMemoryStream;
  NewStream: HSTREAM;
begin
  Result := False;
  if not FInitialized then
    Exit;

  FullPath := BuildPath(AFileName);
  if not LoadFileToMemory(FullPath, NewBuf) then
    Exit;

  NewStream := BASS_StreamCreateFile(True, NewBuf.Memory, 0,
    QWORD(NewBuf.Size), BASS_SAMPLE_LOOP);
  if NewStream = 0 then
  begin
    FLastError := Format('Failed to create ambience stream "%s" (BASS Error: %d).',
      [FullPath, BASS_ErrorGetCode()]);
    NewBuf.Free;
    Exit(False);
  end;

  if FAmbienceStream <> 0 then
  begin
    BASS_ChannelStop(FAmbienceStream);
    BASS_StreamFree(FAmbienceStream);
    FAmbienceStream := 0;
  end;
  FreeAndNil(FAmbienceBuffer);

  FAmbienceBuffer := NewBuf;
  FAmbienceStream := NewStream;
  ApplyAmbienceVolume;
  Result := True;
end;

function TAudioManager.LoadSFX(ASfx: TSfxType; const AFileName: string): Boolean;
var
  FullPath: string;
  NewBuf: TMemoryStream;
begin
  Result := False;
  if not FInitialized then
    Exit;

  FullPath := BuildPath(AFileName);
  if not LoadFileToMemory(FullPath, NewBuf) then
    Exit;

  FreeAndNil(FSfxBuffers[ASfx]);
  FSfxBuffers[ASfx] := NewBuf;
  Result := True;
end;

procedure TAudioManager.StartAmbience;
begin
  if (not FInitialized) or (not FEnabled) or (FAmbienceStream = 0) then
    Exit;

  ApplyAmbienceVolume;
  BASS_ChannelPlay(FAmbienceStream, True);
end;

procedure TAudioManager.StopAmbience;
begin
  if (not FInitialized) or (FAmbienceStream = 0) then
    Exit;

  BASS_ChannelStop(FAmbienceStream);
end;

procedure TAudioManager.PauseAmbience;
begin
  if (not FInitialized) or (FAmbienceStream = 0) then
    Exit;

  BASS_ChannelPause(FAmbienceStream);
end;

procedure TAudioManager.ResumeAmbience;
begin
  if (not FInitialized) or (not FEnabled) or (FAmbienceStream = 0) then
    Exit;

  ApplyAmbienceVolume;
  BASS_ChannelPlay(FAmbienceStream, False);
end;

function TAudioManager.IsAmbiencePlaying: Boolean;
begin
  Result := FInitialized and (FAmbienceStream <> 0) and
    (BASS_ChannelIsActive(FAmbienceStream) = BASS_ACTIVE_PLAYING);
end;

procedure TAudioManager.PlaySFX(ASfx: TSfxType; AVolumeScale: Single);
var
  Buf: TMemoryStream;
  Chan: HSTREAM;
  Vol: Single;
begin
  if (not FInitialized) or (not FEnabled) or FMuted then
    Exit;

  Buf := FSfxBuffers[ASfx];
  if (Buf = nil) or (Buf.Size <= 44) then
    Exit;

  Vol := ComputeEffectiveSFXVolume(AVolumeScale);
  if Vol <= 0.0 then
    Exit;

  Chan := BASS_StreamCreateFile(True, Buf.Memory, 0,
    QWORD(Buf.Size), BASS_STREAM_AUTOFREE);
  if Chan = 0 then
    Exit;

  BASS_ChannelSetAttribute(Chan, BASS_ATTRIB_VOL, Vol);
  BASS_ChannelPlay(Chan, True);
end;

procedure TAudioManager.PlayUIClick;
begin
  PlaySFX(sfxUIClick);
end;

procedure TAudioManager.PlayDirectiveToggle;
begin
  PlaySFX(sfxDirectiveToggle);
end;

procedure TAudioManager.PlayRadarPing;
begin
  PlaySFX(sfxRadarPing);
end;

procedure TAudioManager.PlayRelayStatic;
begin
  PlaySFX(sfxRelayStatic);
end;

procedure TAudioManager.PlayAlertCritical;
begin
  PlaySFX(sfxAlertCritical);
end;

procedure TAudioManager.PlayTurnExecute;
begin
  PlaySFX(sfxTurnExecute);
end;

procedure TAudioManager.SetVolumes(AMaster, AAmbience, ASFX: Single);
begin
  FMasterVolume := EnsureRange(AMaster, 0.0, 1.0);
  FAmbienceVolume := EnsureRange(AAmbience, 0.0, 1.0);
  FSFXVolume := EnsureRange(ASFX, 0.0, 1.0);
  ApplyAmbienceVolume;
end;

procedure TAudioManager.ToggleMute;
begin
  SetMuted(not FMuted);
end;

finalization
  FreeAndNil(GAudioManagerInstance);

end.

