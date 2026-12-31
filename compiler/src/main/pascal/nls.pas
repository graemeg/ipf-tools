{
  infwright — INF/HLP help compiler (Object Pascal port of Open Watcom wipfc)
  SPDX-License-Identifier: Watcom-1.0

  Portions Copyright (c) 2009-2026 The Open Watcom Contributors.  All Rights Reserved.
  Copyright (c) 2026 The infwright contributors.

  This file contains Original Code and/or Modifications of Original Code as
  defined in and that are subject to the Sybase Open Watcom Public License
  version 1.0 (the 'License').  You may not use this file except in compliance
  with the License.  BY USING THIS FILE YOU AGREE TO ALL TERMS AND CONDITIONS OF
  THE LICENSE.  A copy of the License is provided with the Original Code and
  Modifications (see LICENSE-OWPL.txt), and is also available at
  www.sybase.com/developer/opensource.

  The Original Code and all software distributed under the License are
  distributed on an 'AS IS' basis, WITHOUT WARRANTY OF ANY KIND, EITHER EXPRESS
  OR IMPLIED, AND SYBASE AND ALL CONTRIBUTORS HEREBY DISCLAIM ALL SUCH
  WARRANTIES, INCLUDING WITHOUT LIMITATION, ANY WARRANTIES OF MERCHANTABILITY,
  FITNESS FOR A PARTICULAR PURPOSE, QUIET ENJOYMENT OR NON-INFRINGEMENT.  Please
  see the License for the specific language governing rights and limitations
  under the License.

  This file is a translation to Object Pascal (Blaise) of, and was changed
  from, the Open Watcom wipfc C++ sources (bld/wipfc/cpp). Changed 2026.
}

unit nls;

interface

uses
  SysUtils, Generics.Collections, Streams, util, outbuffer, codepage;

type
  TBits32 = array[0..31] of Byte;

  // Port of nls.hpp/cpp. Holds the entity table (&name. -> character)
  // and the NLS text values (Note/Caution/Warning headings etc.).
  // Built-in defaults mirror helper/en_US.nls so a document can be
  // compiled without resource files; LoadEntityFile/LoadNlsFile
  // override them when files are present.
  TNls = class
  private
    FEntities: TDictionary<string, string>;
    FNote: string;
    FCaution: string;
    FWarning: string;
    FReference: string;
    FolChars: string;
    FBytes: UInt32;
    FConverter: TCodePage;
    FCountry: UInt16;
    FCodePage: UInt16;
    FUlBullets: array[0..2] of string;
    FOlClosers: array[0..1] of string;
    FCGFontFace: string;
    FCGFontWidth: UInt16;
    FCGFontHeight: UInt16;
    FDbcsRanges: TList<UInt16>;
    FGrammarChars: string;
    FDoGrammar: Boolean;
    // v3 UTF-8 output (the -u switch): converter is the identity
    // UTF-8 converter and the CountryDef code page is 65001.
    FUnicode: Boolean;
    function LoadTextFile(const APath: string): string;
    procedure AddGrammarItem(AChr1, AChr2: UInt32);
    procedure ProcessGrammar(const AValue: string);
  public
    constructor Create;
    destructor Destroy; override;
    // Port of Nls::setLocalization: resolve ALoc via nlsconf.txt in
    // AConfigDir (first line matching ALoc or 'default', as in
    // CountryDef::nlsConfig), install the ICU converter, then load
    // the locale's .nls and entity files. Raises Exception when
    // nlsconf.txt cannot be read or no line matches.
    // Enables v3 UTF-8 mode: installs the identity UTF-8
    // converter and forces the code page to 65001. The built-in
    // defaults are already Unicode, so a v3 compile with no
    // resource files works.
    procedure SetUnicodeMode(AValue: Boolean);
    function IsUnicode: Boolean;
    procedure SetLocalization(const ALoc, AConfigDir: string);
    // Raises Exception when the key is not in the entity table.
    function EntityChar(const AKey: string): string;
    function TryEntityChar(const AKey: string; var AChar: string): Boolean;
    procedure LoadEntityFile(const APath: string);
    procedure LoadNlsFile(const APath: string);
    function NoteText: string;
    function CautionText: string;
    function WarningText: string;
    function ReferenceText: string;
    function OLChars: string;
    function UlBullet(ALevel: Int): string;
    function OlClose(ALevel: Int): string;
    function Converter: TCodePage;
    function Country: UInt16;
    function CodePage: UInt16;
    function GrammarChars: string;
    function DbcsRangeCount: Int;
    function DbcsRangeAt(AIndex: Int): UInt16;
    function CGraphicFontFace: string;
    function CGraphicFontWidth: UInt16;
    function CGraphicFontHeight: UInt16;
    // Writes CountryDef + TEXT/GRAPHIC grammar defs at the current
    // position; returns its offset. SBCS grammar defs are the
    // fixed 32-byte bit tables; DBCS grammar defs carry the
    // Grammar-section ranges (TEXT only, as in C++).
    function Write(AOut: TOutBuffer): UInt32;
    // Number of bytes written by the last Write call.
    function ByteLength: UInt32;
  end;

implementation

constructor TNls.Create;
begin
  inherited Create();
  FEntities := TDictionary<string, string>.Create();
  FNote := 'Note&colon.';
  FCaution := 'CAUTION&colon.';
  FWarning := 'Warning&colon.';
  FReference := 'Reference';
  FolChars := 'abcdefghijklmnopqrstuvwxyz';
  // Defaults mirror helper/en_US.nls with the ibm850 converter and
  // CountryDef's constructor values (country 1, code page 850), so
  // a document can be compiled without resource files.
  FConverter := CodePageForName('ibm850');
  FCountry := 1;
  FCodePage := 850;
  FUlBullets[0] := '•';
  FUlBullets[1] := '-';
  FUlBullets[2] := '--';
  FOlClosers[0] := '.';
  FOlClosers[1] := ')';
  FDbcsRanges := TList<UInt16>.Create();
end;

destructor TNls.Destroy;
begin
  FEntities.Free();
  FDbcsRanges.Free();
  FConverter.Free();
  inherited Destroy();
end;

// Reads a resource file and decodes its bytes with the current
// converter (IpfFile::gets converts MBCS/SBCS input to Unicode
// through the ICU converter in C++).
function TNls.LoadTextFile(const APath: string): string;
var
  Reader: TStreamReader;
  Bytes: string;
  Bad: Int;
begin
  Reader := TStreamReader.Create(TFileInputStream.Create(APath));
  try
    Bytes := StripUtf8Bom(Reader.ReadAll());
  finally
    Reader.Free();
  end;
  if FConverter.IsUtf8() then
    Result := SanitizeUtf8(Bytes, Bad) // no error report: resource files are ours
  else
    Result := FConverter.Decode(Bytes);
end;

procedure TNls.SetUnicodeMode(AValue: Boolean);
begin
  FUnicode := AValue;
  if AValue then
  begin
    FConverter.Free();
    FConverter := CodePageForName('UTF-8');
    FCodePage := 65001;
  end;
end;

function TNls.IsUnicode: Boolean;
begin
  Result := FUnicode;
end;

procedure TNls.SetLocalization(const ALoc, AConfigDir: string);
var
  Path: string;
  Content: string;
  Start: Int;
  LineEnd: Int;
  Line: string;
  Fields: array[0..5] of string;
  FieldCount: Int;
  I: Int;
  Token: string;
  Found: Boolean;
  CountryVal: UInt32;
  CodePageVal: UInt32;
  Base: string;
begin
  if AConfigDir = '' then
    Path := 'nlsconf.txt'
  else
    Path := AConfigDir + '/nlsconf.txt';
  if not FileExists(Path) then
    raise Exception.Create('Cannot open nlsconf.txt: ' + Path);
  Content := LoadTextFile(Path);
  Found := False;
  Start := 0;
  while (Start < Length(Content)) and not Found do
  begin
    LineEnd := Pos(#10, Copy(Content, Start, Length(Content) - Start));
    if LineEnd < 0 then
      LineEnd := Length(Content)
    else
      LineEnd := Start + LineEnd;
    Line := Trim(Copy(Content, Start, LineEnd - Start));
    Start := LineEnd + 1;
    if (Line = '') or (OrdAt(Line, 0) = Ord('#')) then
      Continue;
    // Split on whitespace into: locale, nls file, entity file,
    // ICU converter, country, code page.
    FieldCount := 0;
    I := 0;
    while (I < Length(Line)) and (FieldCount < 6) do
    begin
      while (I < Length(Line)) and
            ((OrdAt(Line, I) = Ord(' ')) or (OrdAt(Line, I) = Ord(#9))) do
        Inc(I);
      if I >= Length(Line) then
        Break;
      Token := '';
      while (I < Length(Line)) and
            (OrdAt(Line, I) <> Ord(' ')) and (OrdAt(Line, I) <> Ord(#9)) do
      begin
        Token := Token + Chr(OrdAt(Line, I));
        Inc(I);
      end;
      Fields[FieldCount] := Token;
      Inc(FieldCount);
    end;
    if FieldCount < 6 then
      Continue;
    // First line matching the locale or 'default' wins, as in
    // CountryDef::nlsConfig. In unicode mode only an exact locale
    // match counts: the default row is never a UTF-8 fallback.
    if (Fields[0] = ALoc) or ((not FUnicode) and (Fields[0] = 'default')) then
    begin
      Found := True;
      if not ParseUInt(Fields[4], CountryVal) then
        CountryVal := 1;
      if not ParseUInt(Fields[5], CodePageVal) then
        CodePageVal := 850;
      FConverter.Free();
      FConverter := CodePageForName(Fields[3]);
      if FUnicode then
      begin
        if not FConverter.IsUtf8() then
          raise Exception.Create('Locale ' + ALoc + ' is not a UTF-8 locale');
        CodePageVal := 65001;
      end;
      FCountry := UInt16(CountryVal);
      FCodePage := UInt16(CodePageVal);
      if AConfigDir = '' then
        Base := ''
      else
        Base := AConfigDir + '/';
      LoadNlsFile(Base + Fields[1]);
      LoadEntityFile(Base + Fields[2]);
    end;
  end;
  if not Found then
    if FUnicode then
      raise Exception.Create('No nlsconf.txt entry for UTF-8 locale: ' + ALoc)
    else
      raise Exception.Create('No nlsconf.txt entry for locale: ' + ALoc);
end;

function TNls.EntityChar(const AKey: string): string;
begin
  if not TryEntityChar(AKey, Result) then
    raise Exception.Create('Unknown entity: ' + AKey);
end;

function TNls.TryEntityChar(const AKey: string; var AChar: string): Boolean;
begin
  Result := FEntities.TryGetValue(AKey, AChar);
end;

procedure TNls.LoadEntityFile(const APath: string);
var
  Content: string;
  Start: Int;
  LineEnd: Int;
  Line: string;
  N: Int;
begin
  Content := LoadTextFile(APath);
  Start := 0;
  while Start < Length(Content) do
  begin
    LineEnd := Pos(#10, Copy(Content, Start, Length(Content) - Start));
    if LineEnd < 0 then
      LineEnd := Length(Content)
    else
      LineEnd := Start + LineEnd;
    Line := Trim(Copy(Content, Start, LineEnd - Start));
    // C++ readEntityFile splits after the first code point
    // (wbuffer->substr(1) / (*wbuffer)[0]), not the first byte.
    if Line <> '' then
    begin
      N := Utf8SeqLen(OrdAt(Line, 0));
      if N = 0 then
        N := 1;
      if Length(Line) > N then
        FEntities.Items[Copy(Line, N, Length(Line) - N)] := Copy(Line, 0, N);
    end;
    Start := LineEnd + 1;
  end;
end;

procedure TNls.LoadNlsFile(const APath: string);
var
  Content: string;
  Start: Int;
  LineEnd: Int;
  Line: string;
  Eq: Int;
  Key: string;
  Value: string;
  TempVal: UInt32;
begin
  Content := LoadTextFile(APath);
  Start := 0;
  while Start < Length(Content) do
  begin
    LineEnd := Pos(#10, Copy(Content, Start, Length(Content) - Start));
    if LineEnd < 0 then
      LineEnd := Length(Content)
    else
      LineEnd := Start + LineEnd;
    // No Trim: C++ takes the line verbatim after EOL removal, so
    // a bullet byte such as CP850 0x07 survives as the value.
    Line := Copy(Content, Start, LineEnd - Start);
    if (Length(Line) > 0) and (OrdAt(Line, Length(Line) - 1) = Ord(#13)) then
      Line := Copy(Line, 0, Length(Line) - 1);
    Start := LineEnd + 1;
    if (Line <> '') and (OrdAt(Line, 0) <> Ord('#')) then
    begin
      if Line = 'Grammar' then
        FDoGrammar := True
      else if Line = 'eGrammar' then
        FDoGrammar := False
      else
      begin
        Eq := Pos('=', Line);
        if Eq >= 0 then
        begin
          Key := Trim(Copy(Line, 0, Eq));
          // C++ takes the value verbatim after '=' (no trim).
          Value := Copy(Line, Eq + 1, Length(Line) - Eq - 1);
          if FDoGrammar then
          begin
            if Key = 'Words' then
              ProcessGrammar(Value);
            // RemoveNL is a FIXME no-op in C++ too.
          end
          else if Key = 'Note' then
            FNote := KillQuotes(Value)
          else if Key = 'Caution' then
            FCaution := KillQuotes(Value)
          else if Key = 'Warning' then
            FWarning := KillQuotes(Value)
          else if Key = 'Reference' then
            FReference := KillQuotes(Value)
          else if Key = 'olChars' then
            FolChars := Value
          else if Key = 'olClose1' then
            FOlClosers[0] := Value
          else if Key = 'olClose2' then
            FOlClosers[1] := Value
          else if Key = 'ulItemId1' then
            FUlBullets[0] := Value
          else if Key = 'ulItemId2' then
            FUlBullets[1] := Value
          else if Key = 'ulItemId3' then
            FUlBullets[2] := Value
          else if Key = 'cgraphicFontFaceName' then
            FCGFontFace := KillQuotes(Value)
          else if Key = 'cgraphicFontWidth' then
          begin
            if ParseUInt(Value, TempVal) then
              FCGFontWidth := UInt16(TempVal)
            else
              FCGFontWidth := 0;
          end
          else if Key = 'cgraphicFontHeight' then
          begin
            if ParseUInt(Value, TempVal) then
              FCGFontHeight := UInt16(TempVal)
            else
              FCGFontHeight := 0;
          end;
        end;
      end;
    end;
  end;
end;

// C++ Nls::addGrammarItem: record the range in the DBCS TEXT
// grammar table and accumulate the grammar character set.
procedure TNls.AddGrammarItem(AChr1, AChr2: UInt32);
var
  C: UInt32;
begin
  for C := AChr1 to AChr2 do
    AppendUtf8(FGrammarChars, C);
  FDbcsRanges.Add(UInt16(AChr1));
  FDbcsRanges.Add(UInt16(AChr2));
end;

// C++ Nls::processGrammar: '+'-separated items, each a single
// character or a 'chr1-chr2' range.
procedure TNls.ProcessGrammar(const AValue: string);
var
  Start: Int;
  PlusPos: Int;
  Item: string;
  C: Int32;
  Count: Int;
  First: UInt32;
  Third: UInt32;
begin
  Start := 0;
  while Start <= Length(AValue) do
  begin
    PlusPos := Pos('+', Copy(AValue, Start, Length(AValue) - Start));
    if PlusPos < 0 then
      PlusPos := Length(AValue)
    else
      PlusPos := Start + PlusPos;
    Item := Copy(AValue, Start, PlusPos - Start);
    // C++ indexes the wstring by code point (wbuffer[start+0] and
    // wbuffer[start+2]), so ranges like the fullwidth digits in
    // jaJAUTF8.nls hold code points, not UTF-8 bytes.
    First := 0;
    Third := 0;
    Count := 0;
    for C in Item do
    begin
      if Count = 0 then
        First := UInt32(C)
      else if Count = 2 then
        Third := UInt32(C);
      Inc(Count);
    end;
    if Count >= 3 then
      AddGrammarItem(First, Third)
    else if Count = 1 then
      AddGrammarItem(First, First);
    Start := PlusPos + 1;
  end;
end;

function TNls.UlBullet(ALevel: Int): string;
begin
  Result := FUlBullets[ALevel mod 3];
end;

function TNls.OlClose(ALevel: Int): string;
begin
  Result := FOlClosers[ALevel mod 2];
end;

function TNls.Converter: TCodePage;
begin
  Result := FConverter;
end;

function TNls.Country: UInt16;
begin
  Result := FCountry;
end;

function TNls.CodePage: UInt16;
begin
  Result := FCodePage;
end;

function TNls.GrammarChars: string;
begin
  Result := FGrammarChars;
end;

function TNls.DbcsRangeCount: Int;
begin
  Result := FDbcsRanges.Count;
end;

function TNls.DbcsRangeAt(AIndex: Int): UInt16;
begin
  Result := FDbcsRanges[AIndex];
end;

function TNls.CGraphicFontFace: string;
begin
  Result := FCGFontFace;
end;

function TNls.CGraphicFontWidth: UInt16;
begin
  Result := FCGFontWidth;
end;

function TNls.CGraphicFontHeight: UInt16;
begin
  Result := FCGFontHeight;
end;

function TNls.NoteText: string;
begin
  Result := FNote;
end;

function TNls.CautionText: string;
begin
  Result := FCaution;
end;

function TNls.WarningText: string;
begin
  Result := FWarning;
end;

function TNls.ReferenceText: string;
begin
  Result := FReference;
end;

function TNls.OLChars: string;
begin
  Result := FolChars;
end;

procedure WriteSbcsGrammarDef(AOut: TOutBuffer; AType: Byte;
  const ABits: TBits32);
var
  I: Int;
begin
  AOut.PutWord(36);
  AOut.PutByte(AType);
  AOut.PutByte(0);
  for I := 0 to 31 do
    AOut.PutByte(ABits[I]);
end;

procedure WriteDbcsGrammarDef(AOut: TOutBuffer; AType: Byte;
  const ARanges: TList<UInt16>);
var
  I: Int;
begin
  // DbcsGrammarDef::write: size word (4 + 2 per range word),
  // type byte, format 1, then the range words.
  AOut.PutWord(UInt16(4 + 2 * ARanges.Count));
  AOut.PutByte(AType);
  AOut.PutByte(1);
  for I := 0 to ARanges.Count - 1 do
    AOut.PutWord(ARanges[I]);
end;

function TNls.Write(AOut: TOutBuffer): UInt32;
var
  I: Int;
  TextBits: TBits32;
  GraphicBits: TBits32;
  EmptyRanges: TList<UInt16>;
begin
  Result := UInt32(AOut.Position());
  // CountryDef, from SetLocalization (defaults: country 1,
  // code page 850, as in CountryDef's constructor).
  AOut.PutWord(12);
  AOut.PutByte(0);   // type CONTROL
  AOut.PutByte(0);   // format
  AOut.PutWord(256); // value
  AOut.PutWord(FCountry);
  AOut.PutWord(FCodePage);
  AOut.PutWord(0);   // reserved
  if FUnicode then
  begin
    // v3 UTF-8: TEXT is ASCII alphanumerics (as the SBCS default)
    // plus every byte of a valid multi-byte UTF-8 sequence:
    // $80-$BF continuation and $C2-$F4 lead bytes. GRAPHIC is
    // control characters $01-$1F only.
    for I := 0 to 31 do
      TextBits[I] := $00;
    TextBits[6] := $FF; TextBits[7] := $C0;   // 0-9
    TextBits[8] := $7F; TextBits[9] := $FF;   // A-Z
    TextBits[10] := $FF; TextBits[11] := $E0;
    TextBits[12] := $7F; TextBits[13] := $FF; // a-z
    TextBits[14] := $FF; TextBits[15] := $E0;
    for I := 16 to 23 do
      TextBits[I] := $FF;                     // $80-$BF continuation
    TextBits[24] := $3F;                      // $C2-$C7 ($C0/$C1 excluded)
    for I := 25 to 29 do
      TextBits[I] := $FF;                     // $C8-$EF
    TextBits[30] := $F8;                      // $F0-$F4
    for I := 0 to 31 do
      GraphicBits[I] := $00;
    GraphicBits[0] := $7F;
    GraphicBits[1] := $FF; GraphicBits[2] := $FF; GraphicBits[3] := $FF;
    WriteSbcsGrammarDef(AOut, 1, TextBits);    // type TEXT
    WriteSbcsGrammarDef(AOut, 2, GraphicBits); // type GRAPHIC
  end
  else if FConverter.IsDBCS() then
  begin
    // DBCS: TEXT grammar carries the Grammar-section ranges,
    // GRAPHIC is empty (C++ never populates _dbcsG).
    WriteDbcsGrammarDef(AOut, 1, FDbcsRanges);
    EmptyRanges := TList<UInt16>.Create();
    try
      WriteDbcsGrammarDef(AOut, 2, EmptyRanges);
    finally
      EmptyRanges.Free();
    end;
  end
  else
  begin
    // Default grammar bit tables, from Nls::SbcsGrammarDef::
    // setDefaultBits: TEXT (defbits[0]) then GRAPHIC (defbits[1]).
    TextBits[0] := $00; TextBits[1] := $00; TextBits[2] := $00;
    TextBits[3] := $00; TextBits[4] := $00; TextBits[5] := $00;
    TextBits[6] := $FF; TextBits[7] := $C0; TextBits[8] := $7F;
    TextBits[9] := $FF; TextBits[10] := $FF; TextBits[11] := $E0;
    TextBits[12] := $7F; TextBits[13] := $FF; TextBits[14] := $FF;
    TextBits[15] := $E0;
    GraphicBits[0] := $7F; GraphicBits[1] := $FF; GraphicBits[2] := $FF;
    GraphicBits[3] := $FF; GraphicBits[16] := $FF; GraphicBits[17] := $FF;
    GraphicBits[18] := $FF; GraphicBits[19] := $FF; GraphicBits[20] := $FF;
    GraphicBits[21] := $FF; GraphicBits[22] := $FF; GraphicBits[23] := $FF;
    GraphicBits[24] := $FF; GraphicBits[25] := $FF; GraphicBits[26] := $FF;
    GraphicBits[27] := $FF; GraphicBits[28] := $FF; GraphicBits[29] := $FF;
    GraphicBits[30] := $FF; GraphicBits[31] := $FF;
    WriteSbcsGrammarDef(AOut, 1, TextBits);    // type TEXT
    WriteSbcsGrammarDef(AOut, 2, GraphicBits); // type GRAPHIC
  end;
  FBytes := UInt32(AOut.Position()) - Result;
end;

function TNls.ByteLength: UInt32;
begin
  Result := FBytes;
end;

end.
