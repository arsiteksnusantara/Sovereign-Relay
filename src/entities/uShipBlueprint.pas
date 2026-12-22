unit uShipBlueprint;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, Generics.Collections, fpjson, jsonparser, uConstants;

type
  THullGridMask = array of array of Boolean;

  { TComponentDef }

  TComponentDef = class
  private
    FID: string;
    FCode: string;
    FName: string;
    FCategory: string;
    FSubType: string;
    FUnlockTech: string;
    FDescription: string;

    FSlotWidth: Integer;
    FSlotHeight: Integer;

    FCostAlloy: Double;
    FCostCredits: Double;
    FMaintenanceCredits: Double;

    FPowerDelta: Integer;
    FThermalDelta: Integer;
    FMass: Double;
    FThrust: Double;

    FDamage: Double;
    FAccuracy: Double;
    FRange: Integer;
    FCooldown: Integer;
    FShieldMult: Double;
    FArmorMult: Double;
    FHullMult: Double;

    FArmorHP: Double;
    FShieldHP: Double;
    FShieldRegen: Double;
    FPDRating: Double;

    FSensorBonus: Integer;
    FLatencyReduction: Integer;
  public
    constructor Create;
    procedure Reset;

    function IsWeapon: Boolean;
    function IsDefense: Boolean;
    function IsUtility: Boolean;
    function GetEffectiveDPS: Double;
    function GetFootprintSize(ARotated: Boolean; out AW, AH: Integer): Boolean;
    function Clone: TComponentDef;

    property ID: string read FID write FID;
    property Code: string read FCode write FCode;
    property Name: string read FName write FName;
    property Category: string read FCategory write FCategory;
    property SubType: string read FSubType write FSubType;
    property UnlockTech: string read FUnlockTech write FUnlockTech;
    property Description: string read FDescription write FDescription;

    property SlotWidth: Integer read FSlotWidth write FSlotWidth;
    property SlotHeight: Integer read FSlotHeight write FSlotHeight;

    property CostAlloy: Double read FCostAlloy write FCostAlloy;
    property CostCredits: Double read FCostCredits write FCostCredits;
    property MaintenanceCredits: Double read FMaintenanceCredits write FMaintenanceCredits;

    property PowerDelta: Integer read FPowerDelta write FPowerDelta;
    property ThermalDelta: Integer read FThermalDelta write FThermalDelta;
    property Mass: Double read FMass write FMass;
    property Thrust: Double read FThrust write FThrust;

    property Damage: Double read FDamage write FDamage;
    property Accuracy: Double read FAccuracy write FAccuracy;
    property Range: Integer read FRange write FRange;
    property Cooldown: Integer read FCooldown write FCooldown;
    property ShieldMult: Double read FShieldMult write FShieldMult;
    property ArmorMult: Double read FArmorMult write FArmorMult;
    property HullMult: Double read FHullMult write FHullMult;

    property ArmorHP: Double read FArmorHP write FArmorHP;
    property ShieldHP: Double read FShieldHP write FShieldHP;
    property ShieldRegen: Double read FShieldRegen write FShieldRegen;
    property PDRating: Double read FPDRating write FPDRating;

    property SensorBonus: Integer read FSensorBonus write FSensorBonus;
    property LatencyReduction: Integer read FLatencyReduction write FLatencyReduction;
  end;

  TComponentDefList = specialize TObjectList<TComponentDef>;

  { THullDef }

  THullDef = class
  private
    FID: string;
    FCode: string;
    FName: string;
    FRole: string;
    FDescription: string;
    FUnlockTech: string;

    FCostAlloy: Double;
    FCostCredits: Double;
    FMaintenanceCredits: Double;
    FCommandCost: Integer;
    FBuildTurns: Integer;

    FHullHP: Double;
    FBaseMass: Double;
    FBasePower: Integer;
    FBaseThermalCap: Integer;
    FBaseEvasion: Double;
    FSensorRange: Integer;

    FGridCols: Integer;
    FGridRows: Integer;
    FGridMask: THullGridMask;
  public
    constructor Create;
    procedure Reset;

    procedure SetGridSize(ACols, ARows: Integer);
    procedure SetGridCell(ACol, ARow: Integer; AValid: Boolean);
    procedure SetGridRowFromString(ARow: Integer; const ARowPattern: string);
    function IsCellValid(ACol, ARow: Integer): Boolean;
    function FitsInHull(ACol, ARow, AWidth, AHeight: Integer): Boolean;
    function GetTotalValidSlots: Integer;
    function Clone: THullDef;

    property ID: string read FID write FID;
    property Code: string read FCode write FCode;
    property Name: string read FName write FName;
    property Role: string read FRole write FRole;
    property Description: string read FDescription write FDescription;
    property UnlockTech: string read FUnlockTech write FUnlockTech;

    property CostAlloy: Double read FCostAlloy write FCostAlloy;
    property CostCredits: Double read FCostCredits write FCostCredits;
    property MaintenanceCredits: Double read FMaintenanceCredits write FMaintenanceCredits;
    property CommandCost: Integer read FCommandCost write FCommandCost;
    property BuildTurns: Integer read FBuildTurns write FBuildTurns;

    property HullHP: Double read FHullHP write FHullHP;
    property BaseMass: Double read FBaseMass write FBaseMass;
    property BasePower: Integer read FBasePower write FBasePower;
    property BaseThermalCap: Integer read FBaseThermalCap write FBaseThermalCap;
    property BaseEvasion: Double read FBaseEvasion write FBaseEvasion;
    property SensorRange: Integer read FSensorRange write FSensorRange;

    property GridCols: Integer read FGridCols;
    property GridRows: Integer read FGridRows;
  end;

  THullDefList = specialize TObjectList<THullDef>;

  { TBlueprintModule }

  TBlueprintModule = class
  private
    FComponentID: string;
    FCol: Integer;
    FRow: Integer;
    FRotated: Boolean;
  public
    constructor Create; overload;
    constructor Create(const AComponentID: string; ACol, ARow: Integer;
      ARotated: Boolean = False); overload;

    function Clone: TBlueprintModule;

    property ComponentID: string read FComponentID write FComponentID;
    property Col: Integer read FCol write FCol;
    property Row: Integer read FRow write FRow;
    property Rotated: Boolean read FRotated write FRotated;
  end;

  TBlueprintModuleList = specialize TObjectList<TBlueprintModule>;

  { TShipBlueprint }

  TShipBlueprint = class
  private
    FID: string;
    FFactionID: string;
    FName: string;
    FHullID: string;
    FIsActive: Boolean;

    FCostAlloy: Double;
    FCostCredits: Double;
    FMaintenanceCredits: Double;
    FCommandCost: Integer;
    FBuildTurns: Integer;

    FHullHP: Double;
    FArmorHP: Double;
    FShieldHP: Double;
    FShieldRegen: Double;
    FPDRating: Double;

    FPowerOutput: Integer;
    FPowerDraw: Integer;
    FThermalLoad: Integer;
    FThermalCap: Integer;

    FTotalMass: Double;
    FTotalThrust: Double;
    FEvasion: Double;
    FSensorRange: Integer;
    FLatencyReduction: Integer;

    FKineticDPS: Double;
    FBeamDPS: Double;
    FMissileDPS: Double;
    FMaxWeaponRange: Integer;

    FIsValid: Boolean;
    FValidationMessage: string;

    FModules: TBlueprintModuleList;
  public
    constructor Create;
    destructor Destroy; override;

    procedure Reset;
    procedure ClearModules;

    function AddModule(const AComponentID: string; ACol, ARow: Integer;
      ARotated: Boolean = False): TBlueprintModule;
    function RemoveModuleIndex(AIndex: Integer): Boolean;
    function RemoveModuleAt(ACol, ARow: Integer;
      AComponents: TComponentDefList = nil): Boolean;
    function FindModuleAt(ACol, ARow: Integer;
      AComponents: TComponentDefList = nil): TBlueprintModule;

    function ModulesToJSON: string;
    function LoadModulesFromJSON(const AJsonStr: string): Boolean;

    procedure RecalculateStats(AHull: THullDef; AComponents: TComponentDefList);

    function GetPowerBalance: Integer;
    function GetThermalMargin: Integer;
    function IsPowerDeficit: Boolean;
    function IsOverheated: Boolean;
    function GetThrustToMassRatio: Double;
    function GetSpeedRating: Double;
    function GetTotalDPS: Double;
    function GetDominantWeaponType: string;
    function GetCombatRating: Double;

    function Clone: TShipBlueprint;

    property ID: string read FID write FID;
    property FactionID: string read FFactionID write FFactionID;
    property Name: string read FName write FName;
    property HullID: string read FHullID write FHullID;
    property IsActive: Boolean read FIsActive write FIsActive;

    property CostAlloy: Double read FCostAlloy write FCostAlloy;
    property CostCredits: Double read FCostCredits write FCostCredits;
    property MaintenanceCredits: Double read FMaintenanceCredits write FMaintenanceCredits;
    property CommandCost: Integer read FCommandCost write FCommandCost;
    property BuildTurns: Integer read FBuildTurns write FBuildTurns;

    property HullHP: Double read FHullHP write FHullHP;
    property ArmorHP: Double read FArmorHP write FArmorHP;
    property ShieldHP: Double read FShieldHP write FShieldHP;
    property ShieldRegen: Double read FShieldRegen write FShieldRegen;
    property PDRating: Double read FPDRating write FPDRating;

    property PowerOutput: Integer read FPowerOutput write FPowerOutput;
    property PowerDraw: Integer read FPowerDraw write FPowerDraw;
    property ThermalLoad: Integer read FThermalLoad write FThermalLoad;
    property ThermalCap: Integer read FThermalCap write FThermalCap;

    property TotalMass: Double read FTotalMass write FTotalMass;
    property TotalThrust: Double read FTotalThrust write FTotalThrust;
    property Evasion: Double read FEvasion write FEvasion;
    property SensorRange: Integer read FSensorRange write FSensorRange;
    property LatencyReduction: Integer read FLatencyReduction write FLatencyReduction;

    property KineticDPS: Double read FKineticDPS write FKineticDPS;
    property BeamDPS: Double read FBeamDPS write FBeamDPS;
    property MissileDPS: Double read FMissileDPS write FMissileDPS;
    property MaxWeaponRange: Integer read FMaxWeaponRange write FMaxWeaponRange;

    property IsValid: Boolean read FIsValid write FIsValid;
    property ValidationMessage: string read FValidationMessage write FValidationMessage;
    property Modules: TBlueprintModuleList read FModules;
  end;

  TShipBlueprintList = specialize TObjectList<TShipBlueprint>;

function FindHullDefByID(AList: THullDefList; const AHullID: string): THullDef;
function FindComponentDefByID(AList: TComponentDefList;
  const AComponentID: string): TComponentDef;
function FindBlueprintByID(AList: TShipBlueprintList;
  const ABlueprintID: string): TShipBlueprint;

implementation

function FindHullDefByID(AList: THullDefList; const AHullID: string): THullDef;
var
  I: Integer;
begin
  Result := nil;
  if (AList = nil) or (AHullID = '') then
    Exit;
  for I := 0 to AList.Count - 1 do
    if AList[I].ID = AHullID then
      Exit(AList[I]);
end;

function FindComponentDefByID(AList: TComponentDefList;
  const AComponentID: string): TComponentDef;
var
  I: Integer;
begin
  Result := nil;
  if (AList = nil) or (AComponentID = '') then
    Exit;
  for I := 0 to AList.Count - 1 do
    if AList[I].ID = AComponentID then
      Exit(AList[I]);
end;

function FindBlueprintByID(AList: TShipBlueprintList;
  const ABlueprintID: string): TShipBlueprint;
var
  I: Integer;
begin
  Result := nil;
  if (AList = nil) or (ABlueprintID = '') then
    Exit;
  for I := 0 to AList.Count - 1 do
    if AList[I].ID = ABlueprintID then
      Exit(AList[I]);
end;

{ TComponentDef }

constructor TComponentDef.Create;
begin
  inherited Create;
  Reset;
end;

procedure TComponentDef.Reset;
begin
  FID := '';
  FCode := '';
  FName := '';
  FCategory := '';
  FSubType := '';
  FUnlockTech := '';
  FDescription := '';

  FSlotWidth := 1;
  FSlotHeight := 1;

  FCostAlloy := 0.0;
  FCostCredits := 0.0;
  FMaintenanceCredits := 0.0;

  FPowerDelta := 0;
  FThermalDelta := 0;
  FMass := 0.0;
  FThrust := 0.0;

  FDamage := 0.0;
  FAccuracy := 0.0;
  FRange := 0;
  FCooldown := 1;
  FShieldMult := 1.0;
  FArmorMult := 1.0;
  FHullMult := 1.0;

  FArmorHP := 0.0;
  FShieldHP := 0.0;
  FShieldRegen := 0.0;
  FPDRating := 0.0;

  FSensorBonus := 0;
  FLatencyReduction := 0;
end;

function TComponentDef.IsWeapon: Boolean;
begin
  Result := SameText(FCategory, 'Weapon');
end;

function TComponentDef.IsDefense: Boolean;
begin
  Result := SameText(FCategory, 'Defense');
end;

function TComponentDef.IsUtility: Boolean;
begin
  Result := SameText(FCategory, 'Utility');
end;

function TComponentDef.GetEffectiveDPS: Double;
var
  CD: Integer;
begin
  if not IsWeapon then
    Exit(0.0);
  CD := Max(1, FCooldown);
  Result := (FDamage / CD) * (EnsureRange(FAccuracy, 0.0, 100.0) / 100.0);
end;

function TComponentDef.GetFootprintSize(ARotated: Boolean;
  out AW, AH: Integer): Boolean;
begin
  if ARotated then
  begin
    AW := Max(1, FSlotHeight);
    AH := Max(1, FSlotWidth);
  end
  else
  begin
    AW := Max(1, FSlotWidth);
    AH := Max(1, FSlotHeight);
  end;
  Result := (AW > 0) and (AH > 0);
end;

function TComponentDef.Clone: TComponentDef;
begin
  Result := TComponentDef.Create;
  Result.FID := FID;
  Result.FCode := FCode;
  Result.FName := FName;
  Result.FCategory := FCategory;
  Result.FSubType := FSubType;
  Result.FUnlockTech := FUnlockTech;
  Result.FDescription := FDescription;

  Result.FSlotWidth := FSlotWidth;
  Result.FSlotHeight := FSlotHeight;

  Result.FCostAlloy := FCostAlloy;
  Result.FCostCredits := FCostCredits;
  Result.FMaintenanceCredits := FMaintenanceCredits;

  Result.FPowerDelta := FPowerDelta;
  Result.FThermalDelta := FThermalDelta;
  Result.FMass := FMass;
  Result.FThrust := FThrust;

  Result.FDamage := FDamage;
  Result.FAccuracy := FAccuracy;
  Result.FRange := FRange;
  Result.FCooldown := FCooldown;
  Result.FShieldMult := FShieldMult;
  Result.FArmorMult := FArmorMult;
  Result.FHullMult := FHullMult;

  Result.FArmorHP := FArmorHP;
  Result.FShieldHP := FShieldHP;
  Result.FShieldRegen := FShieldRegen;
  Result.FPDRating := FPDRating;

  Result.FSensorBonus := FSensorBonus;
  Result.FLatencyReduction := FLatencyReduction;
end;

{ THullDef }

constructor THullDef.Create;
begin
  inherited Create;
  Reset;
end;

procedure THullDef.Reset;
begin
  FID := '';
  FCode := '';
  FName := '';
  FRole := '';
  FDescription := '';
  FUnlockTech := '';

  FCostAlloy := 0.0;
  FCostCredits := 0.0;
  FMaintenanceCredits := 0.0;
  FCommandCost := 1;
  FBuildTurns := 2;

  FHullHP := 100.0;
  FBaseMass := 40.0;
  FBasePower := 10;
  FBaseThermalCap := 15;
  FBaseEvasion := 10.0;
  FSensorRange := 2;

  FGridCols := 0;
  FGridRows := 0;
  SetLength(FGridMask, 0, 0);
end;

procedure THullDef.SetGridSize(ACols, ARows: Integer);
var
  C, R: Integer;
begin
  FGridCols := Max(0, Min(ACols, BP_MAX_GRID_COLS));
  FGridRows := Max(0, Min(ARows, BP_MAX_GRID_ROWS));
  SetLength(FGridMask, FGridRows, FGridCols);
  for R := 0 to FGridRows - 1 do
    for C := 0 to FGridCols - 1 do
      FGridMask[R, C] := False;
end;

procedure THullDef.SetGridCell(ACol, ARow: Integer; AValid: Boolean);
begin
  if (ACol >= 0) and (ACol < FGridCols) and
     (ARow >= 0) and (ARow < FGridRows) then
    FGridMask[ARow, ACol] := AValid;
end;

procedure THullDef.SetGridRowFromString(ARow: Integer; const ARowPattern: string);
var
  C, Len: Integer;
begin
  if (ARow < 0) or (ARow >= FGridRows) then
    Exit;
  Len := Min(Length(ARowPattern), FGridCols);
  for C := 0 to FGridCols - 1 do
  begin
    if C < Len then
      FGridMask[ARow, C] := (ARowPattern[C + 1] = '1')
    else
      FGridMask[ARow, C] := False;
  end;
end;

function THullDef.IsCellValid(ACol, ARow: Integer): Boolean;
begin
  Result :=
    (ACol >= 0) and (ACol < FGridCols) and
    (ARow >= 0) and (ARow < FGridRows) and
    FGridMask[ARow, ACol];
end;

function THullDef.FitsInHull(ACol, ARow, AWidth, AHeight: Integer): Boolean;
var
  X, Y: Integer;
begin
  if (AWidth <= 0) or (AHeight <= 0) then
    Exit(False);

  for Y := ARow to ARow + AHeight - 1 do
    for X := ACol to ACol + AWidth - 1 do
      if not IsCellValid(X, Y) then
        Exit(False);

  Result := True;
end;

function THullDef.GetTotalValidSlots: Integer;
var
  R, C: Integer;
begin
  Result := 0;
  for R := 0 to FGridRows - 1 do
    for C := 0 to FGridCols - 1 do
      if FGridMask[R, C] then
        Inc(Result);
end;

function THullDef.Clone: THullDef;
var
  R, C: Integer;
begin
  Result := THullDef.Create;
  Result.FID := FID;
  Result.FCode := FCode;
  Result.FName := FName;
  Result.FRole := FRole;
  Result.FDescription := FDescription;
  Result.FUnlockTech := FUnlockTech;

  Result.FCostAlloy := FCostAlloy;
  Result.FCostCredits := FCostCredits;
  Result.FMaintenanceCredits := FMaintenanceCredits;
  Result.FCommandCost := FCommandCost;
  Result.FBuildTurns := FBuildTurns;

  Result.FHullHP := FHullHP;
  Result.FBaseMass := FBaseMass;
  Result.FBasePower := FBasePower;
  Result.FBaseThermalCap := FBaseThermalCap;
  Result.FBaseEvasion := FBaseEvasion;
  Result.FSensorRange := FSensorRange;

  Result.SetGridSize(FGridCols, FGridRows);
  for R := 0 to FGridRows - 1 do
    for C := 0 to FGridCols - 1 do
      Result.FGridMask[R, C] := FGridMask[R, C];
end;

{ TBlueprintModule }

constructor TBlueprintModule.Create;
begin
  inherited Create;
  FComponentID := '';
  FCol := 0;
  FRow := 0;
  FRotated := False;
end;

constructor TBlueprintModule.Create(const AComponentID: string;
  ACol, ARow: Integer; ARotated: Boolean);
begin
  inherited Create;
  FComponentID := AComponentID;
  FCol := ACol;
  FRow := ARow;
  FRotated := ARotated;
end;

function TBlueprintModule.Clone: TBlueprintModule;
begin
  Result := TBlueprintModule.Create(FComponentID, FCol, FRow, FRotated);
end;

{ TShipBlueprint }

constructor TShipBlueprint.Create;
begin
  inherited Create;
  FModules := TBlueprintModuleList.Create(True);
  Reset;
end;

destructor TShipBlueprint.Destroy;
begin
  FreeAndNil(FModules);
  inherited Destroy;
end;

procedure TShipBlueprint.Reset;
begin
  FID := '';
  FFactionID := '';
  FName := '';
  FHullID := '';
  FIsActive := True;

  FCostAlloy := 0.0;
  FCostCredits := 0.0;
  FMaintenanceCredits := 0.0;
  FCommandCost := 1;
  FBuildTurns := 2;

  FHullHP := 100.0;
  FArmorHP := 0.0;
  FShieldHP := 0.0;
  FShieldRegen := 0.0;
  FPDRating := 0.0;

  FPowerOutput := 0;
  FPowerDraw := 0;
  FThermalLoad := 0;
  FThermalCap := 0;

  FTotalMass := 0.0;
  FTotalThrust := 0.0;
  FEvasion := 0.0;
  FSensorRange := 2;
  FLatencyReduction := 0;

  FKineticDPS := 0.0;
  FBeamDPS := 0.0;
  FMissileDPS := 0.0;
  FMaxWeaponRange := 0;

  FIsValid := True;
  FValidationMessage := '';

  FModules.Clear;
end;

procedure TShipBlueprint.ClearModules;
begin
  FModules.Clear;
end;

function TShipBlueprint.AddModule(const AComponentID: string;
  ACol, ARow: Integer; ARotated: Boolean): TBlueprintModule;
begin
  Result := TBlueprintModule.Create(AComponentID, ACol, ARow, ARotated);
  FModules.Add(Result);
end;

function TShipBlueprint.RemoveModuleIndex(AIndex: Integer): Boolean;
begin
  Result := False;
  if (AIndex < 0) or (AIndex >= FModules.Count) then
    Exit;
  FModules.Delete(AIndex);
  Result := True;
end;

function TShipBlueprint.FindModuleAt(ACol, ARow: Integer;
  AComponents: TComponentDefList): TBlueprintModule;
var
  I, W, H: Integer;
  ModItem: TBlueprintModule;
  CompDef: TComponentDef;
begin
  Result := nil;
  for I := 0 to FModules.Count - 1 do
  begin
    ModItem := FModules[I];
    W := 1;
    H := 1;
    CompDef := FindComponentDefByID(AComponents, ModItem.ComponentID);
    if CompDef <> nil then
      CompDef.GetFootprintSize(ModItem.Rotated, W, H);

    if (ACol >= ModItem.Col) and (ACol < ModItem.Col + W) and
       (ARow >= ModItem.Row) and (ARow < ModItem.Row + H) then
      Exit(ModItem);
  end;
end;

function TShipBlueprint.RemoveModuleAt(ACol, ARow: Integer;
  AComponents: TComponentDefList): Boolean;
var
  ModItem: TBlueprintModule;
  Idx: Integer;
begin
  Result := False;
  ModItem := FindModuleAt(ACol, ARow, AComponents);
  if ModItem = nil then
    Exit;
  Idx := FModules.IndexOf(ModItem);
  if Idx >= 0 then
  begin
    FModules.Delete(Idx);
    Result := True;
  end;
end;

function TShipBlueprint.ModulesToJSON: string;
var
  Arr: TJSONArray;
  Obj: TJSONObject;
  I: Integer;
  ModItem: TBlueprintModule;
begin
  Arr := TJSONArray.Create;
  try
    for I := 0 to FModules.Count - 1 do
    begin
      ModItem := FModules[I];
      Obj := TJSONObject.Create;
      Obj.Add('component_id', ModItem.ComponentID);
      Obj.Add('col', ModItem.Col);
      Obj.Add('row', ModItem.Row);
      if ModItem.Rotated then
        Obj.Add('rotated', True);
      Arr.Add(Obj);
    end;
    Result := Arr.AsJSON;
  finally
    Arr.Free;
  end;
end;

function TShipBlueprint.LoadModulesFromJSON(const AJsonStr: string): Boolean;
var
  RootData: TJSONData;
  Arr: TJSONArray;
  Obj: TJSONObject;
  I: Integer;
  CompID: string;
  ColVal, RowVal: Integer;
  RotVal: Boolean;
begin
  Result := False;
  FModules.Clear;

  if Trim(AJsonStr) = '' then
    Exit(True);

  RootData := nil;
  try
    try
      RootData := GetJSON(AJsonStr);
      if (RootData = nil) or (RootData.JSONType <> jtArray) then
        Exit(False);

      Arr := TJSONArray(RootData);
      for I := 0 to Arr.Count - 1 do
      begin
        if Arr.Items[I].JSONType <> jtObject then
          Continue;
        Obj := TJSONObject(Arr.Items[I]);
        CompID := Obj.Get('component_id', '');
        ColVal := Obj.Get('col', 0);
        RowVal := Obj.Get('row', 0);
        RotVal := Obj.Get('rotated', False);
        if CompID <> '' then
          AddModule(CompID, ColVal, RowVal, RotVal);
      end;
      Result := True;
    except
      Result := False;
    end;
  finally
    FreeAndNil(RootData);
  end;
end;

procedure TShipBlueprint.RecalculateStats(AHull: THullDef;
  AComponents: TComponentDefList);
var
  I: Integer;
  ModItem: TBlueprintModule;
  CompDef: TComponentDef;
  Ratio: Double;
begin
  if AHull = nil then
    Exit;

  FCostAlloy := AHull.CostAlloy;
  FCostCredits := AHull.CostCredits;
  FMaintenanceCredits := AHull.MaintenanceCredits;
  FCommandCost := AHull.CommandCost;
  FBuildTurns := AHull.BuildTurns;

  FHullHP := AHull.HullHP;
  FArmorHP := 0.0;
  FShieldHP := 0.0;
  FShieldRegen := 0.0;
  FPDRating := 0.0;

  FPowerOutput := AHull.BasePower;
  FPowerDraw := 0;
  FThermalLoad := 0;
  FThermalCap := AHull.BaseThermalCap;

  FTotalMass := AHull.BaseMass;
  FTotalThrust := 0.0;
  FSensorRange := AHull.SensorRange;
  FLatencyReduction := 0;

  FKineticDPS := 0.0;
  FBeamDPS := 0.0;
  FMissileDPS := 0.0;
  FMaxWeaponRange := 0;

  for I := 0 to FModules.Count - 1 do
  begin
    ModItem := FModules[I];
    CompDef := FindComponentDefByID(AComponents, ModItem.ComponentID);
    if CompDef = nil then
      Continue;

    FCostAlloy := FCostAlloy + CompDef.CostAlloy;
    FCostCredits := FCostCredits + CompDef.CostCredits;
    FMaintenanceCredits := FMaintenanceCredits + CompDef.MaintenanceCredits;

    if CompDef.PowerDelta >= 0 then
      Inc(FPowerOutput, CompDef.PowerDelta)
    else
      Inc(FPowerDraw, Abs(CompDef.PowerDelta));

    if CompDef.ThermalDelta >= 0 then
      Inc(FThermalLoad, CompDef.ThermalDelta)
    else
      Inc(FThermalCap, Abs(CompDef.ThermalDelta));

    FTotalMass := FTotalMass + CompDef.Mass;
    FTotalThrust := FTotalThrust + CompDef.Thrust;

    FArmorHP := FArmorHP + CompDef.ArmorHP;
    FShieldHP := FShieldHP + CompDef.ShieldHP;
    FShieldRegen := FShieldRegen + CompDef.ShieldRegen;
    FPDRating := FPDRating + CompDef.PDRating;

    Inc(FSensorRange, CompDef.SensorBonus);
    Inc(FLatencyReduction, CompDef.LatencyReduction);

    if CompDef.IsWeapon then
    begin
      if CompDef.Range > FMaxWeaponRange then
        FMaxWeaponRange := CompDef.Range;

      if SameText(CompDef.SubType, 'Kinetic') then
        FKineticDPS := FKineticDPS + CompDef.GetEffectiveDPS
      else if SameText(CompDef.SubType, 'Beam') then
        FBeamDPS := FBeamDPS + CompDef.GetEffectiveDPS
      else if SameText(CompDef.SubType, 'Missile') then
        FMissileDPS := FMissileDPS + CompDef.GetEffectiveDPS;
    end;
  end;

  Ratio := GetThrustToMassRatio;
  FEvasion := EnsureRange(AHull.BaseEvasion * (0.50 + Min(Ratio, 1.50) * 0.50), 0.0, 65.0);
end;

function TShipBlueprint.GetPowerBalance: Integer;
begin
  Result := FPowerOutput - FPowerDraw;
end;

function TShipBlueprint.GetThermalMargin: Integer;
begin
  Result := FThermalCap - FThermalLoad;
end;

function TShipBlueprint.IsPowerDeficit: Boolean;
begin
  Result := FPowerOutput < FPowerDraw;
end;

function TShipBlueprint.IsOverheated: Boolean;
begin
  Result := FThermalLoad > FThermalCap;
end;

function TShipBlueprint.GetThrustToMassRatio: Double;
begin
  if FTotalMass <= 0.0 then
    Exit(0.0);
  Result := FTotalThrust / FTotalMass;
end;

function TShipBlueprint.GetSpeedRating: Double;
var
  Ratio: Double;
begin
  Ratio := GetThrustToMassRatio;
  if Ratio < BP_MIN_THRUST_MASS_RATIO then
    Result := 0.5
  else
    Result := EnsureRange(BP_BASE_SPEED_FACTOR * (0.60 + Ratio * 0.80), 0.5, 3.0);
end;

function TShipBlueprint.GetTotalDPS: Double;
begin
  Result := FKineticDPS + FBeamDPS + FMissileDPS;
  if IsOverheated then
    Result := Result * (1.0 - BP_OVERHEAT_DMG_PENALTY);
end;

function TShipBlueprint.GetDominantWeaponType: string;
begin
  if (FKineticDPS <= 0.0) and (FBeamDPS <= 0.0) and (FMissileDPS <= 0.0) then
    Exit('None');

  if (FKineticDPS >= FBeamDPS) and (FKineticDPS >= FMissileDPS) then
    Result := 'Kinetic'
  else if (FBeamDPS >= FKineticDPS) and (FBeamDPS >= FMissileDPS) then
    Result := 'Beam'
  else
    Result := 'Missile';
end;

function TShipBlueprint.GetCombatRating: Double;
var
  Survivability, Offense: Double;
begin
  Survivability := FHullHP + (FArmorHP * 1.15) + (FShieldHP * 1.25) + (FPDRating * 2.0);
  Offense := GetTotalDPS * 12.0;
  Result := (Survivability * 0.45) + (Offense * 0.55);
  if IsPowerDeficit then
    Result := Result * 0.25;
end;

function TShipBlueprint.Clone: TShipBlueprint;
var
  I: Integer;
begin
  Result := TShipBlueprint.Create;
  Result.FID := FID;
  Result.FFactionID := FFactionID;
  Result.FName := FName;
  Result.FHullID := FHullID;
  Result.FIsActive := FIsActive;

  Result.FCostAlloy := FCostAlloy;
  Result.FCostCredits := FCostCredits;
  Result.FMaintenanceCredits := FMaintenanceCredits;
  Result.FCommandCost := FCommandCost;
  Result.FBuildTurns := FBuildTurns;

  Result.FHullHP := FHullHP;
  Result.FArmorHP := FArmorHP;
  Result.FShieldHP := FShieldHP;
  Result.FShieldRegen := FShieldRegen;
  Result.FPDRating := FPDRating;

  Result.FPowerOutput := FPowerOutput;
  Result.FPowerDraw := FPowerDraw;
  Result.FThermalLoad := FThermalLoad;
  Result.FThermalCap := FThermalCap;

  Result.FTotalMass := FTotalMass;
  Result.FTotalThrust := FTotalThrust;
  Result.FEvasion := FEvasion;
  Result.FSensorRange := FSensorRange;
  Result.FLatencyReduction := FLatencyReduction;

  Result.FKineticDPS := FKineticDPS;
  Result.FBeamDPS := FBeamDPS;
  Result.FMissileDPS := FMissileDPS;
  Result.FMaxWeaponRange := FMaxWeaponRange;

  Result.FIsValid := FIsValid;
  Result.FValidationMessage := FValidationMessage;

  for I := 0 to FModules.Count - 1 do
    Result.FModules.Add(FModules[I].Clone);
end;

end.
