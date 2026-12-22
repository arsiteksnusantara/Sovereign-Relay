unit bass;

{$mode objfpc}{$H+}

interface

uses
  {$IFDEF MSWINDOWS}
  Windows,
  {$ENDIF}
  SysUtils;

const
  BASSVERSION     = $204;
  BASSVERSIONTEXT = '2.4';

  {$IFDEF MSWINDOWS}
  bassdll = 'bass.dll';
  {$ELSE}
    {$IFDEF DARWIN}
    bassdll = 'libbass.dylib';
    {$ELSE}
    bassdll = 'libbass.so';
    {$ENDIF}
  {$ENDIF}

  { Error codes returned by BASS_ErrorGetCode }
  BASS_OK                 = 0;
  BASS_ERROR_MEM          = 1;
  BASS_ERROR_FILEOPEN     = 2;
  BASS_ERROR_DRIVER       = 3;
  BASS_ERROR_BUFLOST      = 4;
  BASS_ERROR_HANDLE       = 5;
  BASS_ERROR_FORMAT       = 6;
  BASS_ERROR_POSITION     = 7;
  BASS_ERROR_INIT         = 8;
  BASS_ERROR_START        = 9;
  BASS_ERROR_SSL          = 10;
  BASS_ERROR_REINIT       = 11;
  BASS_ERROR_ALREADY      = 14;
  BASS_ERROR_NOTAUDIO     = 17;
  BASS_ERROR_NOCHAN       = 18;
  BASS_ERROR_ILLTYPE      = 19;
  BASS_ERROR_ILLPARAM     = 20;
  BASS_ERROR_NO3D         = 21;
  BASS_ERROR_NOEAX        = 22;
  BASS_ERROR_DEVICE       = 23;
  BASS_ERROR_NOPLAY       = 24;
  BASS_ERROR_FREQ         = 25;
  BASS_ERROR_NOTFILE      = 27;
  BASS_ERROR_NOHW         = 29;
  BASS_ERROR_EMPTY        = 31;
  BASS_ERROR_NONET        = 32;
  BASS_ERROR_CREATE       = 33;
  BASS_ERROR_NOFX         = 34;
  BASS_ERROR_NOTAVAIL     = 37;
  BASS_ERROR_DECODE       = 38;
  BASS_ERROR_DX           = 39;
  BASS_ERROR_TIMEOUT      = 40;
  BASS_ERROR_FILEFORM     = 41;
  BASS_ERROR_SPEAKER      = 42;
  BASS_ERROR_VERSION      = 43;
  BASS_ERROR_CODEC        = 44;
  BASS_ERROR_ENDED        = 45;
  BASS_ERROR_BUSY         = 46;
  BASS_ERROR_UNSTREAMABLE = 47;
  BASS_ERROR_UNKNOWN      = -1;

  { BASS_SetConfig options }
  BASS_CONFIG_BUFFER             = 0;
  BASS_CONFIG_UPDATEPERIOD       = 1;
  BASS_CONFIG_GVOL_SAMPLE        = 4;
  BASS_CONFIG_GVOL_STREAM        = 5;
  BASS_CONFIG_GVOL_MUSIC         = 6;
  BASS_CONFIG_CURVE_VOL          = 7;
  BASS_CONFIG_CURVE_PAN          = 8;
  BASS_CONFIG_FLOATDSP           = 9;
  BASS_CONFIG_3DALGORITHM        = 10;
  BASS_CONFIG_NET_TIMEOUT        = 11;
  BASS_CONFIG_NET_BUFFER         = 12;
  BASS_CONFIG_PAUSE_NOPLAY       = 13;
  BASS_CONFIG_NET_PREBUF         = 15;
  BASS_CONFIG_NET_PASSIVE        = 18;
  BASS_CONFIG_REC_BUFFER         = 19;
  BASS_CONFIG_NET_PLAYLIST       = 21;
  BASS_CONFIG_MUSIC_VIRTUAL      = 22;
  BASS_CONFIG_VERIFY             = 23;
  BASS_CONFIG_UPDATETHREADS      = 24;
  BASS_CONFIG_DEV_BUFFER         = 27;
  BASS_CONFIG_DEV_DEFAULT        = 36;
  BASS_CONFIG_UNICODE            = 42;

  { BASS_Init flags }
  BASS_DEVICE_8BITS      = 1;
  BASS_DEVICE_MONO       = 2;
  BASS_DEVICE_3D         = 4;
  BASS_DEVICE_16BITS     = 8;
  BASS_DEVICE_LATENCY    = $100;
  BASS_DEVICE_CPSPEAKERS = $400;
  BASS_DEVICE_SPEAKERS   = $800;
  BASS_DEVICE_NOSPEAKER  = $1000;
  BASS_DEVICE_FREQ       = $4000;

  { BASS_DEVICEINFO flags }
  BASS_DEVICE_ENABLED    = 1;
  BASS_DEVICE_DEFAULT    = 2;
  BASS_DEVICE_INIT       = 4;

  { Sample / Stream flags }
  BASS_SAMPLE_8BITS      = 1;
  BASS_SAMPLE_FLOAT      = 256;
  BASS_SAMPLE_MONO       = 2;
  BASS_SAMPLE_LOOP       = 4;
  BASS_SAMPLE_3D         = 8;
  BASS_SAMPLE_SOFTWARE   = 16;
  BASS_SAMPLE_MUTEMAX    = 32;
  BASS_SAMPLE_VAM        = 64;
  BASS_SAMPLE_FX         = 128;
  BASS_SAMPLE_OVER_VOL   = $10000;
  BASS_SAMPLE_OVER_POS   = $20000;
  BASS_SAMPLE_OVER_DIST  = $30000;

  BASS_STREAM_PRESCAN    = $20000;
  BASS_STREAM_AUTOFREE   = $40000;
  BASS_STREAM_RESTRATE   = $80000;
  BASS_STREAM_BLOCK      = $100000;
  BASS_STREAM_DECODE     = $200000;
  BASS_STREAM_STATUS     = $800000;

  BASS_UNICODE           = $80000000;
  BASS_ASYNCFILE         = $40000000;

  { BASS_SampleGetChannel flags }
  BASS_SAMCHAN_NEW       = 1;
  BASS_SAMCHAN_STREAM    = 2;

  { BASS_ChannelIsActive return values }
  BASS_ACTIVE_STOPPED    = 0;
  BASS_ACTIVE_PLAYING    = 1;
  BASS_ACTIVE_STALLED    = 2;
  BASS_ACTIVE_PAUSED     = 3;

  { Channel attributes }
  BASS_ATTRIB_FREQ       = 1;
  BASS_ATTRIB_VOL        = 2;
  BASS_ATTRIB_PAN        = 3;
  BASS_ATTRIB_EAXMIX     = 4;
  BASS_ATTRIB_NOBUFFER   = 5;
  BASS_ATTRIB_VBR        = 6;
  BASS_ATTRIB_CPU        = 7;
  BASS_ATTRIB_SRC        = 8;
  BASS_ATTRIB_NET_RESUME = 9;
  BASS_ATTRIB_SCANINFO   = 10;
  BASS_ATTRIB_NORAMP     = 11;
  BASS_ATTRIB_BITRATE    = 12;

  { BASS_ChannelGetLength / GetPosition / SetPosition modes }
  BASS_POS_BYTE          = 0;
  BASS_POS_MUSIC_ORDER   = 1;
  BASS_POS_OGG           = 3;
  BASS_POS_DECODE        = $10000000;
  BASS_POS_DECODETO      = $20000000;

  { Sync types }
  BASS_SYNC_POS          = 0;
  BASS_SYNC_END          = 2;
  BASS_SYNC_META         = 4;
  BASS_SYNC_SLIDE        = 5;
  BASS_SYNC_STALL        = 6;
  BASS_SYNC_DOWNLOAD     = 7;
  BASS_SYNC_FREE         = 8;
  BASS_SYNC_MIXTIME      = $40000000;
  BASS_SYNC_ONETIME      = $80000000;

type
  {$IFNDEF MSWINDOWS}
  DWORD    = LongWord;
  BOOL     = LongBool;
  HWND     = PtrUInt;
  {$ENDIF}
  HMUSIC   = DWORD;
  HSAMPLE  = DWORD;
  HCHANNEL = DWORD;
  HSTREAM  = DWORD;
  HRECORD  = DWORD;
  HSYNC    = DWORD;
  HDSP     = DWORD;
  HFX      = DWORD;
  HPLUGIN  = DWORD;

  BASS_DEVICEINFO = record
    name: PAnsiChar;
    driver: PAnsiChar;
    flags: DWORD;
  end;

  BASS_INFO = record
    flags: DWORD;
    hwsize: DWORD;
    hwfree: DWORD;
    freesam: DWORD;
    free3d: DWORD;
    minrate: DWORD;
    maxrate: DWORD;
    eax: BOOL;
    minbuf: DWORD;
    dsver: DWORD;
    latency: DWORD;
    initflags: DWORD;
    speakers: DWORD;
    freq: DWORD;
  end;

  BASS_SAMPLE = record
    freq: DWORD;
    volume: Single;
    pan: Single;
    flags: DWORD;
    length: DWORD;
    max: DWORD;
    origres: DWORD;
    chans: DWORD;
    mingap: DWORD;
    mode3d: DWORD;
    mindist: Single;
    maxdist: Single;
    iangle: DWORD;
    oangle: DWORD;
    outvol: Single;
    vam: DWORD;
    priority: DWORD;
  end;

  BASS_CHANNELINFO = record
    freq: DWORD;
    chans: DWORD;
    flags: DWORD;
    ctype: DWORD;
    origres: DWORD;
    plugin: HPLUGIN;
    sample: HSAMPLE;
    filename: PAnsiChar;
  end;

  SYNCPROC = procedure(handle: HSYNC; channel, data: DWORD;
    user: Pointer); {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF};

function BASS_SetConfig(option, value: DWORD): BOOL;
  {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF}; external bassdll;
function BASS_GetConfig(option: DWORD): DWORD;
  {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF}; external bassdll;
function BASS_SetConfigPtr(option: DWORD; value: Pointer): BOOL;
  {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF}; external bassdll;
function BASS_GetConfigPtr(option: DWORD): Pointer;
  {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF}; external bassdll;
function BASS_GetVersion: DWORD;
  {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF}; external bassdll;
function BASS_ErrorGetCode: LongInt;
  {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF}; external bassdll;

function BASS_GetDeviceInfo(device: DWORD; var info: BASS_DEVICEINFO): BOOL;
  {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF}; external bassdll;
function BASS_Init(device: LongInt; freq, flags: DWORD; win: HWND;
  clsid: PGUID): BOOL;
  {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF}; external bassdll;
function BASS_SetDevice(device: DWORD): BOOL;
  {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF}; external bassdll;
function BASS_GetDevice: DWORD;
  {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF}; external bassdll;
function BASS_Free: BOOL;
  {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF}; external bassdll;
function BASS_GetInfo(var info: BASS_INFO): BOOL;
  {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF}; external bassdll;
function BASS_Update(length: DWORD): BOOL;
  {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF}; external bassdll;
function BASS_GetCPU: Single;
  {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF}; external bassdll;
function BASS_Start: BOOL;
  {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF}; external bassdll;
function BASS_Stop: BOOL;
  {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF}; external bassdll;
function BASS_Pause: BOOL;
  {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF}; external bassdll;
function BASS_SetVolume(volume: Single): BOOL;
  {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF}; external bassdll;
function BASS_GetVolume: Single;
  {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF}; external bassdll;

function BASS_SampleLoad(mem: BOOL; f: Pointer; offset: QWORD;
  length, max, flags: DWORD): HSAMPLE;
  {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF}; external bassdll;
function BASS_SampleCreate(length, freq, chans, max, flags: DWORD): HSAMPLE;
  {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF}; external bassdll;
function BASS_SampleFree(handle: HSAMPLE): BOOL;
  {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF}; external bassdll;
function BASS_SampleGetInfo(handle: HSAMPLE; var info: BASS_SAMPLE): BOOL;
  {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF}; external bassdll;
function BASS_SampleSetInfo(handle: HSAMPLE; var info: BASS_SAMPLE): BOOL;
  {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF}; external bassdll;
function BASS_SampleGetChannel(handle: HSAMPLE; onlynew: BOOL): HCHANNEL;
  {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF}; external bassdll; overload;
function BASS_SampleGetChannel(handle: HSAMPLE; flags: DWORD): HCHANNEL;
  {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF}; external bassdll; overload;
function BASS_SampleStop(handle: HSAMPLE): BOOL;
  {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF}; external bassdll;

function BASS_StreamCreateFile(mem: BOOL; f: Pointer; offset, length: QWORD;
  flags: DWORD): HSTREAM;
  {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF}; external bassdll;
function BASS_StreamFree(handle: HSTREAM): BOOL;
  {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF}; external bassdll;

function BASS_ChannelBytes2Seconds(handle: DWORD; pos: QWORD): Double;
  {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF}; external bassdll;
function BASS_ChannelSeconds2Bytes(handle: DWORD; pos: Double): QWORD;
  {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF}; external bassdll;
function BASS_ChannelGetDevice(handle: DWORD): DWORD;
  {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF}; external bassdll;
function BASS_ChannelSetDevice(handle, device: DWORD): BOOL;
  {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF}; external bassdll;
function BASS_ChannelIsActive(handle: DWORD): DWORD;
  {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF}; external bassdll;
function BASS_ChannelGetInfo(handle: DWORD; var info: BASS_CHANNELINFO): BOOL;
  {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF}; external bassdll;
function BASS_ChannelFlags(handle, flags, mask: DWORD): DWORD;
  {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF}; external bassdll;
function BASS_ChannelUpdate(handle, length: DWORD): BOOL;
  {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF}; external bassdll;
function BASS_ChannelPlay(handle: DWORD; restart: BOOL): BOOL;
  {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF}; external bassdll;
function BASS_ChannelStop(handle: DWORD): BOOL;
  {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF}; external bassdll;
function BASS_ChannelPause(handle: DWORD): BOOL;
  {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF}; external bassdll;
function BASS_ChannelSetAttribute(handle, attrib: DWORD; value: Single): BOOL;
  {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF}; external bassdll;
function BASS_ChannelGetAttribute(handle, attrib: DWORD;
  var value: Single): BOOL;
  {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF}; external bassdll;
function BASS_ChannelSlideAttribute(handle, attrib: DWORD; value: Single;
  time: DWORD): BOOL;
  {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF}; external bassdll;
function BASS_ChannelIsSliding(handle, attrib: DWORD): BOOL;
  {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF}; external bassdll;
function BASS_ChannelSetPosition(handle: DWORD; pos: QWORD; mode: DWORD): BOOL;
  {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF}; external bassdll;
function BASS_ChannelGetPosition(handle, mode: DWORD): QWORD;
  {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF}; external bassdll;
function BASS_ChannelGetLength(handle, mode: DWORD): QWORD;
  {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF}; external bassdll;
function BASS_ChannelSetSync(handle, stype: DWORD; param: QWORD;
  proc: SYNCPROC; user: Pointer): HSYNC;
  {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF}; external bassdll;
function BASS_ChannelRemoveSync(handle: DWORD; sync: HSYNC): BOOL;
  {$IFDEF MSWINDOWS}stdcall{$ELSE}cdecl{$ENDIF}; external bassdll;

implementation

end.

