unit uRenderHelpers;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Types, Math, Graphics,
  BGRABitmap, BGRABitmapTypes,
  uConstants, uTheme;

function MakeRectI(ALeft, ATop, AWidth, AHeight: Integer): TRect; inline;
function InflateRectI(const ARect: TRect; ADX, ADY: Integer): TRect; inline;
function PtInRectI(const ARect: TRect; AX, AY: Integer): Boolean; inline;
function RectWidthI(const ARect: TRect): Integer; inline;
function RectHeightI(const ARect: TRect): Integer; inline;

function BlendColor(const AColorA, AColorB: TBGRAPixel; AT: Single): TBGRAPixel;
function DarkenColor(const AColor: TBGRAPixel; AFactor: Single): TBGRAPixel;
function LightenColor(const AColor: TBGRAPixel; AFactor: Single): TBGRAPixel;

procedure ApplyConsoleFont(ABmp: TBGRABitmap; ASize: Integer;
  ABold: Boolean = False; AUseHeaderFont: Boolean = False);

procedure DrawTextLeft(ABmp: TBGRABitmap; AX, AY: Integer;
  const AText: string; const AColor: TBGRAPixel);
procedure DrawTextCenter(ABmp: TBGRABitmap; ACenterX, AY: Integer;
  const AText: string; const AColor: TBGRAPixel);
procedure DrawTextRight(ABmp: TBGRABitmap; ARightX, AY: Integer;
  const AText: string; const AColor: TBGRAPixel);
procedure DrawTextCenterRect(ABmp: TBGRABitmap; const ARect: TRect;
  const AText: string; const AColor: TBGRAPixel);
function TruncateTextToWidth(ABmp: TBGRABitmap; const AText: string;
  AMaxWidth: Integer): string;
procedure DrawTextTruncated(ABmp: TBGRABitmap; AX, AY, AMaxWidth: Integer;
  const AText: string; const AColor: TBGRAPixel);
function DrawTextWrapped(ABmp: TBGRABitmap; const ARect: TRect;
  const AText: string; const AColor: TBGRAPixel;
  ALineSpacing: Integer = 3; AMaxLines: Integer = 0): Integer;

procedure DrawCornerBrackets(ABmp: TBGRABitmap; const ARect: TRect;
  const AColor: TBGRAPixel; ALength: Integer = 10; AThickness: Integer = 1);
procedure DrawHorizontalDivider(ABmp: TBGRABitmap; AX1, AX2, AY: Integer;
  const AColor: TBGRAPixel; AWithEndTicks: Boolean = True);

procedure DrawTacticalPanel(ABmp: TBGRABitmap; const ARect: TRect;
  const ATitle: string = ''; AActive: Boolean = False;
  const AHeaderRightText: string = ''; AHeaderHeight: Integer = 28);
procedure DrawTacticalCard(ABmp: TBGRABitmap; const ARect: TRect;
  const ABgColor, ABorderColor, AAccentStripColor: TBGRAPixel;
  ASelected: Boolean = False; AHovered: Boolean = False);
procedure DrawTacticalButton(ABmp: TBGRABitmap; const ARect: TRect;
  const ACaption: string; const AAccentColor: TBGRAPixel;
  AHovered: Boolean = False; APressed: Boolean = False;
  ADisabled: Boolean = False; const ASubCaption: string = '');
function DrawStatusBadge(ABmp: TBGRABitmap; AX, AY: Integer;
  const AText: string; const ABgColor, ABorderColor,
  ATextColor: TBGRAPixel; AHeight: Integer = 18): Integer;

procedure DrawProgressBar(ABmp: TBGRABitmap; const ARect: TRect;
  ARatio: Double; const AFillColor, ABgColor, ABorderColor: TBGRAPixel;
  ASegments: Integer = 0);
procedure DrawSegmentedMeter(ABmp: TBGRABitmap; const ARect: TRect;
  AValue, AMaxValue: Integer; const AActiveColor, AInactiveColor: TBGRAPixel);

procedure DrawScanlines(ABmp: TBGRABitmap; const ARect: TRect;
  AAlpha: Byte = UI_SCANLINE_ALPHA; AStep: Integer = 3);
procedure DrawDashedLine(ABmp: TBGRABitmap; AX1, AY1, AX2, AY2: Single;
  const AColor: TBGRAPixel; ADashLen: Single = 6.0; AGapLen: Single = 4.0;
  AWidth: Single = 1.0);
procedure DrawDashedCircle(ABmp: TBGRABitmap; ACX, ACY, ARadius: Single;
  const AColor: TBGRAPixel; ADashDeg: Single = 8.0; AGapDeg: Single = 6.0;
  AWidth: Single = 1.2);
procedure DrawGlowCircle(ABmp: TBGRABitmap; ACX, ACY, ARadius: Single;
  const AColor: TBGRAPixel; AMaxAlpha: Byte = 85; ALayers: Integer = 4);
procedure DrawReticle(ABmp: TBGRABitmap; ACX, ACY, ARadius: Single;
  const AColor: TBGRAPixel; AGap: Single = 5.0; AWidth: Single = 1.5);
procedure DrawDiamondMarker(ABmp: TBGRABitmap; ACX, ACY, ASize: Single;
  const AFillColor, ABorderColor: TBGRAPixel; ABorderWidth: Single = 1.2);
procedure DrawHexagon(ABmp: TBGRABitmap; ACX, ACY, ARadius: Single;
  const AFillColor, ABorderColor: TBGRAPixel; ABorderWidth: Single = 1.2);
procedure DrawFleetChevron(ABmp: TBGRABitmap; ACX, ACY, ASize, AAngleRad: Single;
  const AFillColor, ABorderColor: TBGRAPixel);
procedure DrawVectorArrow(ABmp: TBGRABitmap; AX1, AY1, AX2, AY2: Single;
  const AColor: TBGRAPixel; ADashed: Boolean = True; AHeadSize: Single = 7.0);

implementation

function MakeRectI(ALeft, ATop, AWidth, AHeight: Integer): TRect;
begin
  Result.Left := ALeft;
  Result.Top := ATop;
  Result.Right := ALeft + Max(0, AWidth);
  Result.Bottom := ATop + Max(0, AHeight);
end;

function InflateRectI(const ARect: TRect; ADX, ADY: Integer): TRect;
begin
  Result.Left := ARect.Left - ADX;
  Result.Top := ARect.Top - ADY;
  Result.Right := ARect.Right + ADX;
  Result.Bottom := ARect.Bottom + ADY;
end;

function PtInRectI(const ARect: TRect; AX, AY: Integer): Boolean;
begin
  Result :=
    (AX >= ARect.Left) and (AX < ARect.Right) and
    (AY >= ARect.Top) and (AY < ARect.Bottom);
end;

function RectWidthI(const ARect: TRect): Integer;
begin
  Result := Max(0, ARect.Right - ARect.Left);
end;

function RectHeightI(const ARect: TRect): Integer;
begin
  Result := Max(0, ARect.Bottom - ARect.Top);
end;

function BlendColor(const AColorA, AColorB: TBGRAPixel; AT: Single): TBGRAPixel;
var
  T, InvT: Single;
begin
  T := EnsureRange(AT, 0.0, 1.0);
  InvT := 1.0 - T;
  Result.red := Byte(Round((AColorA.red * InvT) + (AColorB.red * T)));
  Result.green := Byte(Round((AColorA.green * InvT) + (AColorB.green * T)));
  Result.blue := Byte(Round((AColorA.blue * InvT) + (AColorB.blue * T)));
  Result.alpha := Byte(Round((AColorA.alpha * InvT) + (AColorB.alpha * T)));
end;

function DarkenColor(const AColor: TBGRAPixel; AFactor: Single): TBGRAPixel;
var
  F: Single;
begin
  F := 1.0 - EnsureRange(AFactor, 0.0, 1.0);
  Result.red := Byte(Round(AColor.red * F));
  Result.green := Byte(Round(AColor.green * F));
  Result.blue := Byte(Round(AColor.blue * F));
  Result.alpha := AColor.alpha;
end;

function LightenColor(const AColor: TBGRAPixel; AFactor: Single): TBGRAPixel;
var
  F: Single;
begin
  F := EnsureRange(AFactor, 0.0, 1.0);
  Result.red := Byte(Round(AColor.red + ((255 - AColor.red) * F)));
  Result.green := Byte(Round(AColor.green + ((255 - AColor.green) * F)));
  Result.blue := Byte(Round(AColor.blue + ((255 - AColor.blue) * F)));
  Result.alpha := AColor.alpha;
end;

procedure ApplyConsoleFont(ABmp: TBGRABitmap; ASize: Integer;
  ABold: Boolean; AUseHeaderFont: Boolean);
var
  Typo: TThemeTypography;
begin
  if ABmp = nil then
    Exit;

  Typo := GameTheme.Typography;
  if AUseHeaderFont and (Typo.FontHeader <> '') then
    ABmp.FontName := Typo.FontHeader
  else if Typo.FontPrimary <> '' then
    ABmp.FontName := Typo.FontPrimary
  else
    ABmp.FontName := 'Consolas';

  ABmp.FontHeight := Max(8, Round(ASize * 1.32));
  if ABold then
    ABmp.FontStyle := [fsBold]
  else
    ABmp.FontStyle := [];
  ABmp.FontQuality := fqFineAntialiasing;
end;

procedure DrawTextLeft(ABmp: TBGRABitmap; AX, AY: Integer;
  const AText: string; const AColor: TBGRAPixel);
begin
  if (ABmp = nil) or (AText = '') then
    Exit;
  ABmp.TextOut(AX, AY, AText, AColor, taLeftJustify);
end;

procedure DrawTextCenter(ABmp: TBGRABitmap; ACenterX, AY: Integer;
  const AText: string; const AColor: TBGRAPixel);
begin
  if (ABmp = nil) or (AText = '') then
    Exit;
  ABmp.TextOut(ACenterX, AY, AText, AColor, taCenter);
end;

procedure DrawTextRight(ABmp: TBGRABitmap; ARightX, AY: Integer;
  const AText: string; const AColor: TBGRAPixel);
begin
  if (ABmp = nil) or (AText = '') then
    Exit;
  ABmp.TextOut(ARightX, AY, AText, AColor, taRightJustify);
end;

procedure DrawTextCenterRect(ABmp: TBGRABitmap; const ARect: TRect;
  const AText: string; const AColor: TBGRAPixel);
var
  Sz: TSize;
  CX, TY: Integer;
begin
  if (ABmp = nil) or (AText = '') then
    Exit;
  Sz := ABmp.TextSize(AText);
  CX := (ARect.Left + ARect.Right) div 2;
  TY := ARect.Top + ((RectHeightI(ARect) - Sz.cy) div 2);
  ABmp.TextOut(CX, TY, AText, AColor, taCenter);
end;

function TruncateTextToWidth(ABmp: TBGRABitmap; const AText: string;
  AMaxWidth: Integer): string;
var
  Len: Integer;
  Candidate: string;
begin
  Result := AText;
  if (ABmp = nil) or (AText = '') or (AMaxWidth <= 0) then
    Exit('');

  if ABmp.TextSize(AText).cx <= AMaxWidth then
    Exit(AText);

  if ABmp.TextSize('...').cx > AMaxWidth then
    Exit('');

  Len := Length(AText);
  while Len > 1 do
  begin
    Dec(Len);
    Candidate := TrimRight(Copy(AText, 1, Len)) + '...';
    if ABmp.TextSize(Candidate).cx <= AMaxWidth then
      Exit(Candidate);
  end;

  Result := '...';
end;

procedure DrawTextTruncated(ABmp: TBGRABitmap; AX, AY, AMaxWidth: Integer;
  const AText: string; const AColor: TBGRAPixel);
var
  S: string;
begin
  if (ABmp = nil) or (AText = '') or (AMaxWidth <= 0) then
    Exit;
  S := TruncateTextToWidth(ABmp, AText, AMaxWidth);
  if S <> '' then
    ABmp.TextOut(AX, AY, S, AColor, taLeftJustify);
end;

function DrawTextWrapped(ABmp: TBGRABitmap; const ARect: TRect;
  const AText: string; const AColor: TBGRAPixel;
  ALineSpacing: Integer; AMaxLines: Integer): Integer;
var
  Words: TStringList;
  CurLine, TestLine, WordStr: string;
  MaxW, LineH, CurY, LinesDrawn, I: Integer;
  HasMoreWords: Boolean;
begin
  Result := 0;
  if (ABmp = nil) or (AText = '') then
    Exit;

  MaxW := RectWidthI(ARect);
  if MaxW <= 8 then
    Exit;

  LineH := Max(10, ABmp.TextSize('Ag').cy);
  CurY := ARect.Top;
  LinesDrawn := 0;

  Words := TStringList.Create;
  try
    Words.Delimiter := ' ';
    Words.StrictDelimiter := True;
    Words.DelimitedText := StringReplace(AText, LineEnding, ' ', [rfReplaceAll]);

    CurLine := '';
    for I := 0 to Words.Count - 1 do
    begin
      WordStr := Words[I];
      if WordStr = '' then
        Continue;

      if CurLine = '' then
        TestLine := WordStr
      else
        TestLine := CurLine + ' ' + WordStr;

      if (CurLine <> '') and (ABmp.TextSize(TestLine).cx > MaxW) then
      begin
        if (CurY + LineH > ARect.Bottom) or
           ((AMaxLines > 0) and (LinesDrawn >= AMaxLines)) then
          Break;

        HasMoreWords := (I < Words.Count);
        if (AMaxLines > 0) and (LinesDrawn + 1 = AMaxLines) and HasMoreWords then
          DrawTextTruncated(ABmp, ARect.Left, CurY, MaxW, CurLine + '...', AColor)
        else
          DrawTextTruncated(ABmp, ARect.Left, CurY, MaxW, CurLine, AColor);

        Inc(LinesDrawn);
        Inc(CurY, LineH + ALineSpacing);
        CurLine := WordStr;
      end
      else
        CurLine := TestLine;
    end;

    if (CurLine <> '') and
       (CurY + LineH <= ARect.Bottom) and
       ((AMaxLines <= 0) or (LinesDrawn < AMaxLines)) then
    begin
      DrawTextTruncated(ABmp, ARect.Left, CurY, MaxW, CurLine, AColor);
      Inc(LinesDrawn);
      Inc(CurY, LineH + ALineSpacing);
    end;

    if LinesDrawn > 0 then
      Result := (CurY - ARect.Top) - ALineSpacing;
  finally
    Words.Free;
  end;
end;

procedure DrawCornerBrackets(ABmp: TBGRABitmap; const ARect: TRect;
  const AColor: TBGRAPixel; ALength: Integer; AThickness: Integer);
var
  L, T, R, B, Len, K: Integer;
begin
  if ABmp = nil then
    Exit;

  L := ARect.Left;
  T := ARect.Top;
  R := ARect.Right - 1;
  B := ARect.Bottom - 1;
  if (R <= L) or (B <= T) then
    Exit;

  Len := Min(ALength, Min((R - L) div 2, (B - T) div 2));
  if Len < 2 then
    Exit;

  for K := 0 to Max(1, AThickness) - 1 do
  begin
    { Top-Left }
    ABmp.DrawHorizLine(L + K, T + K, L + Len, AColor);
    ABmp.DrawVertLine(L + K, T + K, T + Len, AColor);

    { Top-Right }
    ABmp.DrawHorizLine(R - Len, T + K, R - K, AColor);
    ABmp.DrawVertLine(R - K, T + K, T + Len, AColor);

    { Bottom-Left }
    ABmp.DrawHorizLine(L + K, B - K, L + Len, AColor);
    ABmp.DrawVertLine(L + K, B - Len, B - K, AColor);

    { Bottom-Right }
    ABmp.DrawHorizLine(R - Len, B - K, R - K, AColor);
    ABmp.DrawVertLine(R - K, B - Len, B - K, AColor);
  end;
end;

procedure DrawHorizontalDivider(ABmp: TBGRABitmap; AX1, AX2, AY: Integer;
  const AColor: TBGRAPixel; AWithEndTicks: Boolean);
begin
  if (ABmp = nil) or (AX2 <= AX1) then
    Exit;

  ABmp.DrawHorizLine(AX1, AY, AX2, AColor);
  if AWithEndTicks then
  begin
    ABmp.DrawVertLine(AX1, AY - 2, AY + 2, AColor);
    ABmp.DrawVertLine(AX2, AY - 2, AY + 2, AColor);
  end;
end;

procedure DrawTacticalPanel(ABmp: TBGRABitmap; const ARect: TRect;
  const ATitle: string; AActive: Boolean; const AHeaderRightText: string;
  AHeaderHeight: Integer);
var
  Pal: TThemePalette;
  Lay: TThemeLayout;
  BorderCol, BracketCol: TBGRAPixel;
  HeaderRect: TRect;
  TextY: Integer;
begin
  if ABmp = nil then
    Exit;

  Pal := GameTheme.Palette;
  Lay := GameTheme.Layout;

  if AActive then
  begin
    BorderCol := Pal.BorderActive;
    BracketCol := Pal.AccentCyan;
  end
  else
  begin
    BorderCol := Pal.BorderDefault;
    BracketCol := WithAlpha(Pal.AccentCyan, 165);
  end;

  ABmp.FillRect(ARect, Pal.BgPanel, dmSet);
  ABmp.Rectangle(ARect.Left, ARect.Top, ARect.Right, ARect.Bottom,
    BorderCol, dmDrawWithTransparency);

  if (ATitle <> '') or (AHeaderRightText <> '') then
  begin
    HeaderRect := MakeRectI(
      ARect.Left + 1,
      ARect.Top + 1,
      RectWidthI(ARect) - 2,
      Min(AHeaderHeight, Max(0, RectHeightI(ARect) - 2))
    );
    ABmp.FillRect(HeaderRect, Pal.BgPanelHeader, dmSet);
    ABmp.DrawHorizLine(
      HeaderRect.Left,
      HeaderRect.Bottom,
      HeaderRect.Right - 1,
      Pal.BorderSubtle
    );

    { Leading accent marker bar }
    ABmp.FillRect(
      HeaderRect.Left + 6,
      HeaderRect.Top + 6,
      HeaderRect.Left + 9,
      HeaderRect.Bottom - 6,
      Pal.AccentCyan,
      dmSet
    );

    ApplyConsoleFont(ABmp, GameTheme.Typography.SizeSubtitle, True, False);
    TextY := HeaderRect.Top + ((RectHeightI(HeaderRect) - ABmp.TextSize('A').cy) div 2);

    if ATitle <> '' then
      DrawTextTruncated(
        ABmp,
        HeaderRect.Left + 15,
        TextY,
        RectWidthI(HeaderRect) - 110,
        ATitle,
        Pal.TextPrimary
      );

    if AHeaderRightText <> '' then
    begin
      ApplyConsoleFont(ABmp, GameTheme.Typography.SizeSmall, False, False);
      TextY := HeaderRect.Top + ((RectHeightI(HeaderRect) - ABmp.TextSize('A').cy) div 2);
      DrawTextRight(
        ABmp,
        HeaderRect.Right - 10,
        TextY,
        AHeaderRightText,
        Pal.AccentCyan
      );
    end;
  end;

  DrawCornerBrackets(ABmp, ARect, BracketCol, Lay.BracketLength, Lay.BorderThickness);
end;

procedure DrawTacticalCard(ABmp: TBGRABitmap; const ARect: TRect;
  const ABgColor, ABorderColor, AAccentStripColor: TBGRAPixel;
  ASelected: Boolean; AHovered: Boolean);
var
  FillCol, EdgeCol: TBGRAPixel;
begin
  if ABmp = nil then
    Exit;

  FillCol := ABgColor;
  EdgeCol := ABorderColor;

  if AHovered then
    FillCol := LightenColor(FillCol, 0.08);
  if ASelected then
  begin
    FillCol := BlendColor(FillCol, AAccentStripColor, 0.14);
    EdgeCol := AAccentStripColor;
  end;

  ABmp.FillRect(ARect, FillCol, dmDrawWithTransparency);
  ABmp.Rectangle(ARect.Left, ARect.Top, ARect.Right, ARect.Bottom,
    EdgeCol, dmDrawWithTransparency);

  { Left vertical status strip }
  if AAccentStripColor.alpha > 0 then
    ABmp.FillRect(
      ARect.Left + 1,
      ARect.Top + 1,
      ARect.Left + 4,
      ARect.Bottom - 1,
      AAccentStripColor,
      dmDrawWithTransparency
    );

  if ASelected then
    DrawCornerBrackets(ABmp, ARect, AAccentStripColor, 6, 1);
end;

procedure DrawTacticalButton(ABmp: TBGRABitmap; const ARect: TRect;
  const ACaption: string; const AAccentColor: TBGRAPixel;
  AHovered: Boolean; APressed: Boolean; ADisabled: Boolean;
  const ASubCaption: string);
var
  Pal: TThemePalette;
  BgCol, BorderCol, TextCol, SubCol: TBGRAPixel;
  CapH, SubH, TotalH, StartY, CX: Integer;
begin
  if ABmp = nil then
    Exit;

  Pal := GameTheme.Palette;

  if ADisabled then
  begin
    BgCol := DarkenColor(Pal.BgCard, 0.25);
    BorderCol := Pal.BorderSubtle;
    TextCol := Pal.TextMuted;
    SubCol := Pal.TextMuted;
  end
  else if APressed then
  begin
    BgCol := BlendColor(Pal.BgCard, AAccentColor, 0.30);
    BorderCol := LightenColor(AAccentColor, 0.20);
    TextCol := Pal.TextPrimary;
    SubCol := LightenColor(AAccentColor, 0.25);
  end
  else if AHovered then
  begin
    BgCol := BlendColor(Pal.BgCardHover, AAccentColor, 0.18);
    BorderCol := AAccentColor;
    TextCol := Pal.TextPrimary;
    SubCol := AAccentColor;
  end
  else
  begin
    BgCol := BlendColor(Pal.BgCard, AAccentColor, 0.08);
    BorderCol := WithAlpha(AAccentColor, 190);
    TextCol := Pal.TextPrimary;
    SubCol := Pal.TextSecondary;
  end;

  ABmp.FillRect(ARect, BgCol, dmDrawWithTransparency);
  ABmp.Rectangle(ARect.Left, ARect.Top, ARect.Right, ARect.Bottom,
    BorderCol, dmDrawWithTransparency);

  if not ADisabled then
    DrawCornerBrackets(ABmp, ARect, BorderCol, 6, 1);

  CX := (ARect.Left + ARect.Right) div 2;

  if ASubCaption = '' then
  begin
    ApplyConsoleFont(ABmp, GameTheme.Typography.SizeBody, True, False);
    DrawTextCenterRect(ABmp, ARect, ACaption, TextCol);
  end
  else
  begin
    ApplyConsoleFont(ABmp, GameTheme.Typography.SizeBody, True, False);
    CapH := ABmp.TextSize(ACaption).cy;
    ApplyConsoleFont(ABmp, GameTheme.Typography.SizeMicro, False, False);
    SubH := ABmp.TextSize(ASubCaption).cy;

    TotalH := CapH + SubH + 2;
    StartY := ARect.Top + ((RectHeightI(ARect) - TotalH) div 2);

    ApplyConsoleFont(ABmp, GameTheme.Typography.SizeBody, True, False);
    DrawTextCenter(ABmp, CX, StartY, ACaption, TextCol);

    ApplyConsoleFont(ABmp, GameTheme.Typography.SizeMicro, False, False);
    DrawTextCenter(ABmp, CX, StartY + CapH + 2, ASubCaption, SubCol);
  end;
end;

function DrawStatusBadge(ABmp: TBGRABitmap; AX, AY: Integer;
  const AText: string; const ABgColor, ABorderColor, ATextColor: TBGRAPixel;
  AHeight: Integer): Integer;
var
  Sz: TSize;
  BadgeW: Integer;
  R: TRect;
begin
  Result := 0;
  if (ABmp = nil) or (AText = '') then
    Exit;

  ApplyConsoleFont(ABmp, GameTheme.Typography.SizeMicro, True, False);
  Sz := ABmp.TextSize(AText);
  BadgeW := Sz.cx + 12;
  R := MakeRectI(AX, AY, BadgeW, Max(14, AHeight));

  ABmp.FillRect(R, ABgColor, dmDrawWithTransparency);
  ABmp.Rectangle(R.Left, R.Top, R.Right, R.Bottom, ABorderColor, dmDrawWithTransparency);
  DrawTextCenterRect(ABmp, R, AText, ATextColor);

  Result := BadgeW;
end;

procedure DrawProgressBar(ABmp: TBGRABitmap; const ARect: TRect;
  ARatio: Double; const AFillColor, ABgColor, ABorderColor: TBGRAPixel;
  ASegments: Integer);
var
  InnerW, FillW, I, SegX: Integer;
  Clamped: Double;
begin
  if ABmp = nil then
    Exit;

  Clamped := EnsureRange(ARatio, 0.0, 1.0);
  ABmp.FillRect(ARect, ABgColor, dmDrawWithTransparency);

  InnerW := Max(0, RectWidthI(ARect) - 2);
  FillW := Round(InnerW * Clamped);
  if FillW > 0 then
    ABmp.FillRect(
      ARect.Left + 1,
      ARect.Top + 1,
      ARect.Left + 1 + FillW,
      ARect.Bottom - 1,
      AFillColor,
      dmDrawWithTransparency
    );

  if (ASegments > 1) and (InnerW > ASegments * 2) then
  begin
    for I := 1 to ASegments - 1 do
    begin
      SegX := ARect.Left + 1 + Round((InnerW * I) / ASegments);
      ABmp.DrawVertLine(SegX, ARect.Top + 1, ARect.Bottom - 2, ABgColor);
    end;
  end;

  ABmp.Rectangle(ARect.Left, ARect.Top, ARect.Right, ARect.Bottom,
    ABorderColor, dmDrawWithTransparency);
end;

procedure DrawSegmentedMeter(ABmp: TBGRABitmap; const ARect: TRect;
  AValue, AMaxValue: Integer; const AActiveColor, AInactiveColor: TBGRAPixel);
var
  Count, I, Gap, TotalW, CellW, X: Integer;
  CellRect: TRect;
  Col: TBGRAPixel;
begin
  if (ABmp = nil) or (AMaxValue <= 0) then
    Exit;

  Count := Max(1, AMaxValue);
  Gap := 2;
  TotalW := RectWidthI(ARect) - ((Count - 1) * Gap);
  if TotalW < Count then
    Exit;

  CellW := TotalW div Count;
  X := ARect.Left;
  for I := 1 to Count do
  begin
    CellRect := MakeRectI(X, ARect.Top, CellW, RectHeightI(ARect));
    if I <= AValue then
      Col := AActiveColor
    else
      Col := AInactiveColor;
    ABmp.FillRect(CellRect, Col, dmDrawWithTransparency);
    Inc(X, CellW + Gap);
  end;
end;

procedure DrawScanlines(ABmp: TBGRABitmap; const ARect: TRect;
  AAlpha: Byte; AStep: Integer);
var
  Y, StepVal: Integer;
  LineCol: TBGRAPixel;
begin
  if (ABmp = nil) or (AAlpha = 0) then
    Exit;

  StepVal := Max(2, AStep);
  LineCol := BGRA(0, 0, 0, AAlpha);
  Y := ARect.Top;
  while Y < ARect.Bottom do
  begin
    ABmp.DrawHorizLine(ARect.Left, Y, ARect.Right - 1, LineCol);
    Inc(Y, StepVal);
  end;
end;

procedure DrawDashedLine(ABmp: TBGRABitmap; AX1, AY1, AX2, AY2: Single;
  const AColor: TBGRAPixel; ADashLen, AGapLen, AWidth: Single);
var
  DX, DY, Dist, Pos, SegEnd, UX, UY: Single;
  StepDash, StepGap: Single;
begin
  if ABmp = nil then
    Exit;

  DX := AX2 - AX1;
  DY := AY2 - AY1;
  Dist := Sqrt((DX * DX) + (DY * DY));
  if Dist <= 0.5 then
    Exit;

  UX := DX / Dist;
  UY := DY / Dist;
  StepDash := Max(2.0, ADashLen);
  StepGap := Max(1.0, AGapLen);

  Pos := 0.0;
  while Pos < Dist do
  begin
    SegEnd := Min(Dist, Pos + StepDash);
    ABmp.DrawLineAntialias(
      AX1 + (UX * Pos),
      AY1 + (UY * Pos),
      AX1 + (UX * SegEnd),
      AY1 + (UY * SegEnd),
      AColor,
      AWidth
    );
    Pos := SegEnd + StepGap;
  end;
end;

procedure DrawDashedCircle(ABmp: TBGRABitmap; ACX, ACY, ARadius: Single;
  const AColor: TBGRAPixel; ADashDeg, AGapDeg, AWidth: Single);
var
  Deg, EndDeg, StepDeg, A1, A2: Single;
  X1, Y1, X2, Y2: Single;
begin
  if (ABmp = nil) or (ARadius <= 1.0) then
    Exit;

  StepDeg := Max(2.0, ADashDeg) + Max(1.0, AGapDeg);
  Deg := 0.0;
  while Deg < 360.0 do
  begin
    EndDeg := Min(360.0, Deg + Max(2.0, ADashDeg));
    A1 := DegToRad(Deg);
    A2 := DegToRad(EndDeg);
    X1 := ACX + (Cos(A1) * ARadius);
    Y1 := ACY + (Sin(A1) * ARadius);
    X2 := ACX + (Cos(A2) * ARadius);
    Y2 := ACY + (Sin(A2) * ARadius);
    ABmp.DrawLineAntialias(X1, Y1, X2, Y2, AColor, AWidth);
    Deg := Deg + StepDeg;
  end;
end;

procedure DrawGlowCircle(ABmp: TBGRABitmap; ACX, ACY, ARadius: Single;
  const AColor: TBGRAPixel; AMaxAlpha: Byte; ALayers: Integer);
var
  I, Layers: Integer;
  T, LayerR: Single;
  AlphaVal: Byte;
begin
  if (ABmp = nil) or (ARadius <= 0.5) or (AMaxAlpha = 0) then
    Exit;

  Layers := Max(1, ALayers);
  for I := Layers downto 1 do
  begin
    T := I / Layers;
    LayerR := ARadius * (0.45 + (T * 0.55));
    AlphaVal := Byte(Round(AMaxAlpha * (1.0 - (T * 0.72)) / Layers * 1.8));
    ABmp.FillEllipseAntialias(ACX, ACY, LayerR, LayerR, WithAlpha(AColor, AlphaVal));
  end;
end;

procedure DrawReticle(ABmp: TBGRABitmap; ACX, ACY, ARadius: Single;
  const AColor: TBGRAPixel; AGap: Single; AWidth: Single);
var
  InnerR, OuterR: Single;
begin
  if (ABmp = nil) or (ARadius <= 2.0) then
    Exit;

  InnerR := Max(2.0, ARadius - AGap);
  OuterR := ARadius + 4.0;

  ABmp.EllipseAntialias(ACX, ACY, ARadius, ARadius, WithAlpha(AColor, 180), AWidth);

  { Four cardinal crosshair ticks }
  ABmp.DrawLineAntialias(ACX - OuterR, ACY, ACX - InnerR, ACY, AColor, AWidth);
  ABmp.DrawLineAntialias(ACX + InnerR, ACY, ACX + OuterR, ACY, AColor, AWidth);
  ABmp.DrawLineAntialias(ACX, ACY - OuterR, ACX, ACY - InnerR, AColor, AWidth);
  ABmp.DrawLineAntialias(ACX, ACY + InnerR, ACX, ACY + OuterR, AColor, AWidth);
end;

procedure DrawDiamondMarker(ABmp: TBGRABitmap; ACX, ACY, ASize: Single;
  const AFillColor, ABorderColor: TBGRAPixel; ABorderWidth: Single);
var
  Pts: array[0..3] of TPointF;
begin
  if (ABmp = nil) or (ASize <= 1.0) then
    Exit;

  Pts[0] := PointF(ACX, ACY - ASize);
  Pts[1] := PointF(ACX + ASize, ACY);
  Pts[2] := PointF(ACX, ACY + ASize);
  Pts[3] := PointF(ACX - ASize, ACY);

  if AFillColor.alpha > 0 then
    ABmp.FillPolyAntialias(Pts, AFillColor);
  if ABorderColor.alpha > 0 then
    ABmp.DrawPolygonAntialias(Pts, ABorderColor, ABorderWidth);
end;

procedure DrawHexagon(ABmp: TBGRABitmap; ACX, ACY, ARadius: Single;
  const AFillColor, ABorderColor: TBGRAPixel; ABorderWidth: Single);
var
  Pts: array[0..5] of TPointF;
  I: Integer;
  Ang: Single;
begin
  if (ABmp = nil) or (ARadius <= 1.0) then
    Exit;

  for I := 0 to 5 do
  begin
    Ang := DegToRad((I * 60.0) - 30.0);
    Pts[I] := PointF(ACX + (Cos(Ang) * ARadius), ACY + (Sin(Ang) * ARadius));
  end;

  if AFillColor.alpha > 0 then
    ABmp.FillPolyAntialias(Pts, AFillColor);
  if ABorderColor.alpha > 0 then
    ABmp.DrawPolygonAntialias(Pts, ABorderColor, ABorderWidth);
end;

procedure DrawFleetChevron(ABmp: TBGRABitmap; ACX, ACY, ASize, AAngleRad: Single;
  const AFillColor, ABorderColor: TBGRAPixel);
var
  Pts: array[0..3] of TPointF;
  CosA, SinA: Single;

  function RotPt(LX, LY: Single): TPointF;
  begin
    Result := PointF(
      ACX + (LX * CosA) - (LY * SinA),
      ACY + (LX * SinA) + (LY * CosA)
    );
  end;

begin
  if (ABmp = nil) or (ASize <= 1.0) then
    Exit;

  CosA := Cos(AAngleRad);
  SinA := Sin(AAngleRad);

  Pts[0] := RotPt(ASize * 1.15, 0.0);
  Pts[1] := RotPt(-ASize * 0.85, -ASize * 0.75);
  Pts[2] := RotPt(-ASize * 0.35, 0.0);
  Pts[3] := RotPt(-ASize * 0.85, ASize * 0.75);

  if AFillColor.alpha > 0 then
    ABmp.FillPolyAntialias(Pts, AFillColor);
  if ABorderColor.alpha > 0 then
    ABmp.DrawPolygonAntialias(Pts, ABorderColor, 1.2);
end;

procedure DrawVectorArrow(ABmp: TBGRABitmap; AX1, AY1, AX2, AY2: Single;
  const AColor: TBGRAPixel; ADashed: Boolean; AHeadSize: Single);
var
  Ang, LeftAng, RightAng: Single;
  HeadPts: array[0..2] of TPointF;
begin
  if ABmp = nil then
    Exit;

  if (Abs(AX2 - AX1) < 1.0) and (Abs(AY2 - AY1) < 1.0) then
    Exit;

  if ADashed then
    DrawDashedLine(ABmp, AX1, AY1, AX2, AY2, AColor, 6.0, 4.0, 1.4)
  else
    ABmp.DrawLineAntialias(AX1, AY1, AX2, AY2, AColor, 1.4);

  Ang := ArcTan2(AY2 - AY1, AX2 - AX1);
  LeftAng := Ang + DegToRad(150.0);
  RightAng := Ang - DegToRad(150.0);

  HeadPts[0] := PointF(AX2, AY2);
  HeadPts[1] := PointF(AX2 + (Cos(LeftAng) * AHeadSize), AY2 + (Sin(LeftAng) * AHeadSize));
  HeadPts[2] := PointF(AX2 + (Cos(RightAng) * AHeadSize), AY2 + (Sin(RightAng) * AHeadSize));

  ABmp.FillPolyAntialias(HeadPts, AColor);
end;

end.

