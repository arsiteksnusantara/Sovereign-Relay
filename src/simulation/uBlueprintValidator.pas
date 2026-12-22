unit uBlueprintValidator;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Math, uConstants, uShipBlueprint, uFaction;

type
  TPlacementFailureReason = (
    pfrNone,
    pfrInvalidArgs,
    pfrOutOfBounds,
    pfrOutsideHull,
    pfrOverlap,
    pfrTechLocked
  );

  TPlacementCheckResult = record
    Valid: Boolean;
    Reason: TPlacementFailureReason;
    CollidingModuleIndex: Integer;
    Message: string;
  end;

  TBlueprintOccupancyGrid = array of array of Integer;
  TBlueprintMessageArray = array of string;

  TBlueprintValidationResult = record
    IsValid: Boolean;
    HasWarnings: Boolean;
    UsedSlots: Integer;
    TotalSlots: Integer;
    PowerBalance: Integer;
    ThermalMargin: Integer;
    ThrustToMassRatio: Double;
    Errors: TBlueprintMessageArray;
    Warnings: TBlueprintMessageArray;
    Summary: string;
  end;

  { TBlueprintValidator }

  TBlueprintValidator = class
  private
    class procedure AppendMessage(var AArr: TBlueprintMessageArray;
      const AMsg: string);
    class function IsTechUnlockedForFaction(AFaction: TFaction;
      const ATechID: string): Boolean;
  public
    class function BuildOccupancyGrid(AHull: THullDef;
      ABlueprint: TShipBlueprint; AComponents: TComponentDefList;
      AIgnoreModuleIndex: Integer = -1): TBlueprintOccupancyGrid;

    class function CheckPlacement(AHull: THullDef; ABlueprint: TShipBlueprint;
      AComponents: TComponentDefList; AComponent: TComponentDef;
      ACol, ARow: Integer; ARotated: Boolean = False;
      AIgnoreModuleIndex: Integer = -1;
      AFaction: TFaction = nil): TPlacementCheckResult;

    class function CanPlaceComponent(AHull: THullDef; ABlueprint: TShipBlueprint;
      AComponents: TComponentDefList; AComponent: TComponentDef;
      ACol, ARow: Integer; ARotated: Boolean = False;
      AIgnoreModuleIndex: Integer = -1;
      AFaction: TFaction = nil): Boolean;

    class function FindFirstValidSlot(AHull: THullDef;
      ABlueprint: TShipBlueprint; AComponents: TComponentDefList;
      AComponent: TComponentDef; out ACol, ARow: Integer;
      out ARotated: Boolean; AAllowRotate: Boolean = True;
      AFaction: TFaction = nil): Boolean;

    class function TryPlaceComponent(AHull: THullDef;
      ABlueprint: TShipBlueprint; AComponents: TComponentDefList;
      const AComponentID: string; ACol, ARow: Integer;
      ARotated: Boolean = False;
      AFaction: TFaction = nil): TPlacementCheckResult;

    class function CountUsedSlots(AHull: THullDef; ABlueprint: TShipBlueprint;
      AComponents: TComponentDefList): Integer;

    class function Validate(ABlueprint: TShipBlueprint; AHull: THullDef;
      AComponents: TComponentDefList;
      AFaction: TFaction = nil): TBlueprintValidationResult; overload;

    class function Validate(ABlueprint: TShipBlueprint; AHulls: THullDefList;
      AComponents: TComponentDefList;
      AFaction: TFaction = nil): TBlueprintValidationResult; overload;

    class function ValidateAndApply(ABlueprint: TShipBlueprint;
      AHulls: THullDefList; AComponents: TComponentDefList;
      AFaction: TFaction = nil): Boolean;
  end;

const
  CELL_OUTSIDE_HULL = -2;
  CELL_EMPTY_SLOT   = -1;

implementation

{ TBlueprintValidator }

class procedure TBlueprintValidator.AppendMessage(
  var AArr: TBlueprintMessageArray; const AMsg: string);
var
  Len: Integer;
begin
  if Trim(AMsg) = '' then
    Exit;
  Len := Length(AArr);
  SetLength(AArr, Len + 1);
  AArr[Len] := AMsg;
end;

class function TBlueprintValidator.IsTechUnlockedForFaction(AFaction: TFaction;
  const ATechID: string): Boolean;
begin
  if (AFaction = nil) or (Trim(ATechID) = '') then
    Exit(True);
  Result := AFaction.HasUnlockedTech(ATechID);
end;

class function TBlueprintValidator.BuildOccupancyGrid(AHull: THullDef;
  ABlueprint: TShipBlueprint; AComponents: TComponentDefList;
  AIgnoreModuleIndex: Integer): TBlueprintOccupancyGrid;
var
  R, C, I, X, Y, W, H: Integer;
  ModItem: TBlueprintModule;
  CompDef: TComponentDef;
begin
  SetLength(Result, 0, 0);
  if (AHull = nil) or (AHull.GridRows <= 0) or (AHull.GridCols <= 0) then
    Exit;

  SetLength(Result, AHull.GridRows, AHull.GridCols);
  for R := 0 to AHull.GridRows - 1 do
    for C := 0 to AHull.GridCols - 1 do
      if AHull.IsCellValid(C, R) then
        Result[R, C] := CELL_EMPTY_SLOT
      else
        Result[R, C] := CELL_OUTSIDE_HULL;

  if (ABlueprint = nil) or (AComponents = nil) then
    Exit;

  for I := 0 to ABlueprint.Modules.Count - 1 do
  begin
    if I = AIgnoreModuleIndex then
      Continue;

    ModItem := ABlueprint.Modules[I];
    CompDef := FindComponentDefByID(AComponents, ModItem.ComponentID);
    if CompDef = nil then
      Continue;

    CompDef.GetFootprintSize(ModItem.Rotated, W, H);
    for Y := ModItem.Row to ModItem.Row + H - 1 do
      for X := ModItem.Col to ModItem.Col + W - 1 do
        if (Y >= 0) and (Y < AHull.GridRows) and
           (X >= 0) and (X < AHull.GridCols) then
          Result[Y, X] := I;
  end;
end;

class function TBlueprintValidator.CheckPlacement(AHull: THullDef;
  ABlueprint: TShipBlueprint; AComponents: TComponentDefList;
  AComponent: TComponentDef; ACol, ARow: Integer; ARotated: Boolean;
  AIgnoreModuleIndex: Integer; AFaction: TFaction): TPlacementCheckResult;
var
  W, H, X, Y: Integer;
  Grid: TBlueprintOccupancyGrid;
begin
  Result.Valid := False;
  Result.Reason := pfrNone;
  Result.CollidingModuleIndex := -1;
  Result.Message := '';

  if (AHull = nil) or (ABlueprint = nil) or (AComponents = nil) or
     (AComponent = nil) then
  begin
    Result.Reason := pfrInvalidArgs;
    Result.Message := 'Invalid hull, blueprint, or component reference.';
    Exit;
  end;

  if not IsTechUnlockedForFaction(AFaction, AComponent.UnlockTech) then
  begin
    Result.Reason := pfrTechLocked;
    Result.Message := Format('Component "%s" requires technology "%s".',
      [AComponent.Name, AComponent.UnlockTech]);
    Exit;
  end;

  AComponent.GetFootprintSize(ARotated, W, H);

  if (ACol < 0) or (ARow < 0) or
     (ACol + W > AHull.GridCols) or (ARow + H > AHull.GridRows) then
  begin
    Result.Reason := pfrOutOfBounds;
    Result.Message := 'Component extends outside the blueprint grid bounds.';
    Exit;
  end;

  if not AHull.FitsInHull(ACol, ARow, W, H) then
  begin
    Result.Reason := pfrOutsideHull;
    Result.Message := 'Component does not fit within valid hull hardpoint slots.';
    Exit;
  end;

  Grid := BuildOccupancyGrid(AHull, ABlueprint, AComponents, AIgnoreModuleIndex);
  for Y := ARow to ARow + H - 1 do
    for X := ACol to ACol + W - 1 do
      if Grid[Y, X] >= 0 then
      begin
        Result.Reason := pfrOverlap;
        Result.CollidingModuleIndex := Grid[Y, X];
        Result.Message := Format('Component overlaps existing module at (%d, %d).',
          [X, Y]);
        Exit;
      end;

  Result.Valid := True;
  Result.Reason := pfrNone;
  Result.Message := 'PLACEMENT VALID';
end;

class function TBlueprintValidator.CanPlaceComponent(AHull: THullDef;
  ABlueprint: TShipBlueprint; AComponents: TComponentDefList;
  AComponent: TComponentDef; ACol, ARow: Integer; ARotated: Boolean;
  AIgnoreModuleIndex: Integer; AFaction: TFaction): Boolean;
begin
  Result := CheckPlacement(
    AHull,
    ABlueprint,
    AComponents,
    AComponent,
    ACol,
    ARow,
    ARotated,
    AIgnoreModuleIndex,
    AFaction
  ).Valid;
end;

class function TBlueprintValidator.FindFirstValidSlot(AHull: THullDef;
  ABlueprint: TShipBlueprint; AComponents: TComponentDefList;
  AComponent: TComponentDef; out ACol, ARow: Integer; out ARotated: Boolean;
  AAllowRotate: Boolean; AFaction: TFaction): Boolean;
var
  R, C, RotPass, MaxPass: Integer;
  TryRot: Boolean;
begin
  Result := False;
  ACol := -1;
  ARow := -1;
  ARotated := False;

  if (AHull = nil) or (ABlueprint = nil) or (AComponents = nil) or
     (AComponent = nil) then
    Exit;

  if AAllowRotate and (AComponent.SlotWidth <> AComponent.SlotHeight) then
    MaxPass := 1
  else
    MaxPass := 0;

  for RotPass := 0 to MaxPass do
  begin
    TryRot := (RotPass = 1);
    for R := 0 to AHull.GridRows - 1 do
      for C := 0 to AHull.GridCols - 1 do
        if CanPlaceComponent(AHull, ABlueprint, AComponents, AComponent,
           C, R, TryRot, -1, AFaction) then
        begin
          ACol := C;
          ARow := R;
          ARotated := TryRot;
          Exit(True);
        end;
  end;
end;

class function TBlueprintValidator.TryPlaceComponent(AHull: THullDef;
  ABlueprint: TShipBlueprint; AComponents: TComponentDefList;
  const AComponentID: string; ACol, ARow: Integer; ARotated: Boolean;
  AFaction: TFaction): TPlacementCheckResult;
var
  CompDef: TComponentDef;
begin
  CompDef := FindComponentDefByID(AComponents, AComponentID);
  Result := CheckPlacement(
    AHull,
    ABlueprint,
    AComponents,
    CompDef,
    ACol,
    ARow,
    ARotated,
    -1,
    AFaction
  );

  if Result.Valid then
  begin
    ABlueprint.AddModule(AComponentID, ACol, ARow, ARotated);
    ABlueprint.RecalculateStats(AHull, AComponents);
  end;
end;

class function TBlueprintValidator.CountUsedSlots(AHull: THullDef;
  ABlueprint: TShipBlueprint; AComponents: TComponentDefList): Integer;
var
  Grid: TBlueprintOccupancyGrid;
  R, C: Integer;
begin
  Result := 0;
  if (AHull = nil) or (ABlueprint = nil) or (AComponents = nil) then
    Exit;

  Grid := BuildOccupancyGrid(AHull, ABlueprint, AComponents, -1);
  for R := 0 to AHull.GridRows - 1 do
    for C := 0 to AHull.GridCols - 1 do
      if Grid[R, C] >= 0 then
        Inc(Result);
end;

class function TBlueprintValidator.Validate(ABlueprint: TShipBlueprint;
  AHull: THullDef; AComponents: TComponentDefList;
  AFaction: TFaction): TBlueprintValidationResult;
var
  Grid: TBlueprintOccupancyGrid;
  I, R, C, X, Y, W, H: Integer;
  ModItem: TBlueprintModule;
  CompDef: TComponentDef;
  HasOverlap: Boolean;
begin
  Result.IsValid := False;
  Result.HasWarnings := False;
  Result.UsedSlots := 0;
  Result.TotalSlots := 0;
  Result.PowerBalance := 0;
  Result.ThermalMargin := 0;
  Result.ThrustToMassRatio := 0.0;
  SetLength(Result.Errors, 0);
  SetLength(Result.Warnings, 0);
  Result.Summary := '';

  if ABlueprint = nil then
  begin
    AppendMessage(Result.Errors, 'Blueprint object is nil.');
    Result.Summary := Result.Errors[0];
    Exit;
  end;

  if Trim(ABlueprint.Name) = '' then
    AppendMessage(Result.Errors, 'Blueprint designation name is required.');

  if AHull = nil then
  begin
    AppendMessage(Result.Errors, Format('Unknown hull frame "%s".',
      [ABlueprint.HullID]));
    Result.Summary := Result.Errors[0];
    Exit;
  end;

  if AComponents = nil then
  begin
    AppendMessage(Result.Errors, 'Component catalog is unavailable.');
    Result.Summary := Result.Errors[0];
    Exit;
  end;

  if not IsTechUnlockedForFaction(AFaction, AHull.UnlockTech) then
    AppendMessage(Result.Errors, Format('Hull "%s" is locked by technology "%s".',
      [AHull.Name, AHull.UnlockTech]));

  ABlueprint.RecalculateStats(AHull, AComponents);

  Result.TotalSlots := AHull.GetTotalValidSlots;
  Result.PowerBalance := ABlueprint.GetPowerBalance;
  Result.ThermalMargin := ABlueprint.GetThermalMargin;
  Result.ThrustToMassRatio := ABlueprint.GetThrustToMassRatio;

  SetLength(Grid, AHull.GridRows, AHull.GridCols);
  for R := 0 to AHull.GridRows - 1 do
    for C := 0 to AHull.GridCols - 1 do
      if AHull.IsCellValid(C, R) then
        Grid[R, C] := CELL_EMPTY_SLOT
      else
        Grid[R, C] := CELL_OUTSIDE_HULL;

  for I := 0 to ABlueprint.Modules.Count - 1 do
  begin
    ModItem := ABlueprint.Modules[I];
    CompDef := FindComponentDefByID(AComponents, ModItem.ComponentID);
    if CompDef = nil then
    begin
      AppendMessage(Result.Errors, Format('Module #%d references unknown component "%s".',
        [I + 1, ModItem.ComponentID]));
      Continue;
    end;

    if not IsTechUnlockedForFaction(AFaction, CompDef.UnlockTech) then
      AppendMessage(Result.Errors, Format('Component "%s" is locked by technology "%s".',
        [CompDef.Name, CompDef.UnlockTech]));

    CompDef.GetFootprintSize(ModItem.Rotated, W, H);

    if (ModItem.Col < 0) or (ModItem.Row < 0) or
       (ModItem.Col + W > AHull.GridCols) or (ModItem.Row + H > AHull.GridRows) then
    begin
      AppendMessage(Result.Errors, Format('Component "%s" at (%d, %d) is out of grid bounds.',
        [CompDef.Name, ModItem.Col, ModItem.Row]));
      Continue;
    end;

    if not AHull.FitsInHull(ModItem.Col, ModItem.Row, W, H) then
    begin
      AppendMessage(Result.Errors, Format('Component "%s" at (%d, %d) extends outside hull frame.',
        [CompDef.Name, ModItem.Col, ModItem.Row]));
      Continue;
    end;

    HasOverlap := False;
    for Y := ModItem.Row to ModItem.Row + H - 1 do
      for X := ModItem.Col to ModItem.Col + W - 1 do
      begin
        if Grid[Y, X] >= 0 then
          HasOverlap := True
        else
        begin
          Grid[Y, X] := I;
          Inc(Result.UsedSlots);
        end;
      end;

    if HasOverlap then
      AppendMessage(Result.Errors, Format('Component "%s" at (%d, %d) overlaps another module.',
        [CompDef.Name, ModItem.Col, ModItem.Row]));
  end;

  if ABlueprint.IsPowerDeficit then
    AppendMessage(Result.Errors, Format('POWER DEFICIT (%d / %d): Install additional reactor capacity.',
      [ABlueprint.PowerOutput, ABlueprint.PowerDraw]));

  if ABlueprint.TotalThrust <= 0.0 then
    AppendMessage(Result.Errors, 'NO PROPULSION: Install at least one thruster module.');

  if (ABlueprint.TotalThrust > 0.0) and
     (Result.ThrustToMassRatio < BP_MIN_THRUST_MASS_RATIO) then
    AppendMessage(Result.Warnings, Format('LOW THRUST/MASS (%.2f): Subspace transit speed reduced.',
      [Result.ThrustToMassRatio]));

  if ABlueprint.IsOverheated then
    AppendMessage(Result.Warnings, Format('THERMAL OVERLOAD (%d / %d): Weapon output throttled by %.0f%%.',
      [ABlueprint.ThermalLoad, ABlueprint.ThermalCap, BP_OVERHEAT_DMG_PENALTY * 100.0]));

  if ABlueprint.GetTotalDPS <= 0.0 then
    AppendMessage(Result.Warnings, 'UNARMED HULL: No weapon systems installed.');

  Result.IsValid := Length(Result.Errors) = 0;
  Result.HasWarnings := Length(Result.Warnings) > 0;

  if not Result.IsValid then
    Result.Summary := Result.Errors[0]
  else if Result.HasWarnings then
    Result.Summary := 'COMMISSION READY // ' + Result.Warnings[0]
  else
    Result.Summary := 'SPECIFICATION NOMINAL // READY FOR COMMISSION';
end;

class function TBlueprintValidator.Validate(ABlueprint: TShipBlueprint;
  AHulls: THullDefList; AComponents: TComponentDefList;
  AFaction: TFaction): TBlueprintValidationResult;
var
  HullDef: THullDef;
begin
  HullDef := nil;
  if (ABlueprint <> nil) and (AHulls <> nil) then
    HullDef := FindHullDefByID(AHulls, ABlueprint.HullID);

  Result := Validate(ABlueprint, HullDef, AComponents, AFaction);
end;

class function TBlueprintValidator.ValidateAndApply(ABlueprint: TShipBlueprint;
  AHulls: THullDefList; AComponents: TComponentDefList;
  AFaction: TFaction): Boolean;
var
  Res: TBlueprintValidationResult;
begin
  Result := False;
  if ABlueprint = nil then
    Exit;

  Res := Validate(ABlueprint, AHulls, AComponents, AFaction);
  ABlueprint.IsValid := Res.IsValid;
  ABlueprint.ValidationMessage := Res.Summary;
  Result := Res.IsValid;
end;

end.

