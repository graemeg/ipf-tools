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

unit codepage;

interface

uses
  SysUtils, Generics.Collections, util;

// Port of the converter half of ICULoader/OutFile::wtomb_string.
// The C++ compiler loads pre-compiled ICU converter data (.cnv) at
// runtime; Blaise has no ICU, so the ICU .ucm text tables (the same
// data the .cnv files are built from) are embedded with {$EMBEDSTR}
// (Blaise ADR-0130) and parsed once per converter. Encoding maps a
// Unicode codepoint to 1-2 codepage bytes, decoding maps bytes back.
// Mappings with flag 0 are primary: they win over alternate (|1)
// mappings for both directions, mirroring ICU's UCM semantics.
// Unmappable codepoints encode as the table's <subchar>, as ICU does.

const
  UcmIbm437: string = {$EMBEDSTR 'ucm/ibm437.ucm'};
  UcmIbm850: string = {$EMBEDSTR 'ucm/ibm850.ucm'};
  UcmIbm852: string = {$EMBEDSTR 'ucm/ibm852.ucm'};
  UcmIbm943: string = {$EMBEDSTR 'ucm/ibm943.ucm'};

type
  TCodePage = class
  private
    FName: string;
    FIsDbcs: Boolean;
    FIsUtf8: Boolean;
    FSubBytes: array[0..1] of Byte;
    FSubCount: Int;
    FEncode: TDictionary<UInt32, UInt32>;  // codepoint -> packed bytes
    FDecode: TDictionary<UInt32, UInt32>;  // packed bytes -> codepoint
    FLeadByte: array[0..255] of Boolean;
    procedure ParseUcm(const Text: string);
  public
    constructor Create(const AName: string);
    function IsDBCS: Boolean;
    function IsUtf8: Boolean;
    function Name: string;
    // Unicode (UTF-8 string) -> codepage bytes.
    function Convert(const S: string): string;
    // Codepage bytes -> Unicode (UTF-8 string).
    function Decode(const Bytes: string): string;
    // Cuts already-encoded bytes to at most AMax bytes. In UTF-8
    // mode the cut never splits a sequence; in code-page mode it
    // is a plain byte cut.
    function TruncateEncoded(const AEncoded: string; AMax: Int): string;
  end;

  function CodePageForName(const AName: string): TCodePage;

implementation

function HexVal(C: Byte): Int;
begin
  if (C >= Ord('0')) and (C <= Ord('9')) then
    Result := Ord(C) - Ord('0')
  else if (C >= Ord('A')) and (C <= Ord('F')) then
    Result := Ord(C) - Ord('A') + 10
  else
    Result := Ord(C) - Ord('a') + 10;
end;

function ParseHex(const S: string; Start: Int; Count: Int): Int;
var
  I: Int;
begin
  Result := 0;
  for I := 0 to Count - 1 do
    Result := Result * 16 + HexVal(OrdAt(S, Start + I));
end;

// PackedKey key: single byte B -> B; pair (B1, B2) -> B1 * 256 + B2.
function PackBytes(B1: Byte; B2: Byte): UInt32;
begin
  if B2 = 0 then
    Result := UInt32(B1)
  else
    Result := UInt32(B1) * 256 + UInt32(B2);
end;

constructor TCodePage.Create(const AName: string);
begin
  inherited Create();
  FName := AName;
  FEncode := TDictionary<UInt32, UInt32>.Create();
  FDecode := TDictionary<UInt32, UInt32>.Create();
  FIsUtf8 := StrUpper(AName) = 'UTF-8';
  if FIsUtf8 then
  begin
    FSubCount := 0;
    Exit;
  end;
  if StrUpper(AName) = 'IBM437' then
    ParseUcm(UcmIbm437)
  else if StrUpper(AName) = 'IBM850' then
    ParseUcm(UcmIbm850)
  else if StrUpper(AName) = 'IBM852' then
    ParseUcm(UcmIbm852)
  else if StrUpper(AName) = 'IBM943' then
    ParseUcm(UcmIbm943)
  else
    raise Exception.Create('Unknown ICU converter: ' + AName);
end;

function CodePageForName(const AName: string): TCodePage;
begin
  Result := TCodePage.Create(AName);
end;

function TCodePage.IsDBCS: Boolean;
begin
  Result := FIsDbcs;
end;

function TCodePage.IsUtf8: Boolean;
begin
  Result := FIsUtf8;
end;

function TCodePage.Name: string;
begin
  Result := FName;
end;

procedure TCodePage.ParseUcm(const Text: string);
var
  Start: Int;
  LineEnd: Int;
  Line: string;
  InCharmap: Boolean;
  I: Int;
  Cp: UInt32;
  B1: Byte;
  B2: Byte;
  Flag: Int;
  TokStart: Int;
  TokEnd: Int;
  ByteStart: Int;
  ByteCount: Int;
  HexStart: Int;
  PackedKey: UInt32;
begin
  InCharmap := False;
  Start := 0;
  while Start < Length(Text) do
  begin
    LineEnd := Pos(#10, Copy(Text, Start, Length(Text) - Start));
    if LineEnd < 0 then
      LineEnd := Length(Text) - Start
    else
      LineEnd := Start + LineEnd;
    Line := Copy(Text, Start, LineEnd - Start);
    Start := LineEnd + 1;
    if Line = 'CHARMAP' then
    begin
      InCharmap := True;
      Continue;
    end;
    if Line = 'END CHARMAP' then
    begin
      InCharmap := False;
      Continue;
    end;
    // Header: <mb_cur_max> 2 => DBCS.
    if Pos('<mb_cur_max>', Line) >= 0 then
    begin
      TokStart := Pos('2', Line);
      if TokStart >= 0 then
        FIsDbcs := True;
    end;
    // Header: <subchar> \x7F or \xFC\xFC.
    if Pos('<subchar>', Line) >= 0 then
    begin
      FSubCount := 0;
      I := 0;
      while (I + 2 < Length(Line)) and (FSubCount < 2) do
      begin
        if (OrdAt(Line, I) = Ord('\')) and (OrdAt(Line, I + 1) = Ord('x')) then
        begin
          FSubBytes[FSubCount] := Byte(ParseHex(Line, I + 2, 2));
          Inc(FSubCount);
          I := I + 4;
        end
        else
          Inc(I);
      end;
    end;
    if not InCharmap then
      Continue;
    if (Length(Line) < 2) or (OrdAt(Line, 0) <> Ord('<')) then
      Continue;
    TokEnd := Pos('>', Line);
    if TokEnd < 0 then
      Continue;
    // Codepoint token: <UXXXX> (ranges <UXXXX-UYYYY> do not occur in
    // these tables; skip them defensively).
    if Pos('-', Copy(Line, 1, TokEnd - 1)) >= 0 then
      Continue;
    Cp := UInt32(ParseHex(Line, 2, TokEnd - 2));
    // Byte token(s): \xNN[\xNN], then |flag.
    ByteStart := Pos('\x', Line);
    if ByteStart < 0 then
      Continue;
    B1 := Byte(ParseHex(Line, ByteStart + 2, 2));
    B2 := 0;
    ByteCount := 1;
    if (ByteStart + 6 < Length(Line)) and (OrdAt(Line, ByteStart + 4) = Ord('\')) then
    begin
      B2 := Byte(ParseHex(Line, ByteStart + 6, 2));
      ByteCount := 2;
    end;
    Flag := 1;
    HexStart := Pos('|', Line);
    if HexStart >= 0 then
      Flag := OrdAt(Line, HexStart + 1) - Ord('0');
    PackedKey := PackBytes(B1, B2);
    // Primary (|0) entries win; first occurrence wins among equals.
    if not FEncode.ContainsKey(Cp) then
      FEncode.Add(Cp, PackedKey)
    else if Flag = 0 then
      FEncode.Items[ Cp ] := PackedKey;
    if not FDecode.ContainsKey(PackedKey) then
      FDecode.Add(PackedKey, Cp)
    else if Flag = 0 then
      FDecode.Items[ PackedKey ] := Cp;
    if ByteCount = 2 then
      FLeadByte[B1] := True;
  end;
end;

function TCodePage.Convert(const S: string): string;
var
  I: Int;
  Cp: UInt32;
  PackedKey: UInt32;
  B: Byte;
begin
  if FIsUtf8 then
  begin
    Result := S;
    Exit;
  end;
  Result := '';
  I := 0;
  while I < Length(S) do
  begin
    B := OrdAt(S, I);
    if B < $80 then
      Cp := UInt32(B)
    else if (B and $E0) = $C0 then
    begin
      Cp := UInt32(B and $1F) shl 6 or UInt32(OrdAt(S, I + 1) and $3F);
      Inc(I);
    end
    else if (B and $F0) = $E0 then
    begin
      Cp := UInt32(B and $0F) shl 12 or UInt32(OrdAt(S, I + 1) and $3F) shl 6
        or UInt32(OrdAt(S, I + 2) and $3F);
      Inc(I, 2);
    end
    else
    begin
      Cp := UInt32(B and $07) shl 18 or UInt32(OrdAt(S, I + 1) and $3F) shl 12
        or UInt32(OrdAt(S, I + 2) and $3F) shl 6 or UInt32(OrdAt(S, I + 3) and $3F);
      Inc(I, 3);
    end;
    Inc(I);
    if FEncode.TryGetValue(Cp, PackedKey) then
    begin
      if PackedKey > 255 then
      begin
        Result := Result + Chr(Byte(PackedKey div 256));
        Result := Result + Chr(Byte(PackedKey mod 256));
      end
      else
        Result := Result + Chr(Byte(PackedKey));
    end
    else
    begin
      // Unmappable: ICU substitutes with the table's <subchar>.
      Result := Result + Chr(FSubBytes[0]);
      if FSubCount > 1 then
        Result := Result + Chr(FSubBytes[1]);
    end;
  end;
end;

function TCodePage.TruncateEncoded(const AEncoded: string;
  AMax: Int): string;
var
  Cut: Int;
begin
  if Length(AEncoded) <= AMax then
    Exit(AEncoded);
  Cut := AMax;
  if FIsUtf8 then
    while (Cut > 0) and ((OrdAt(AEncoded, Cut) and $C0) = $80) do
      Dec(Cut);
  Result := Copy(AEncoded, 0, Cut);
end;

function TCodePage.Decode(const Bytes: string): string;
var
  I: Int;
  B: Byte;
  Cp: UInt32;
  Found: Boolean;
begin
  if FIsUtf8 then
  begin
    Result := Bytes;
    Exit;
  end;
  Result := '';
  I := 0;
  while I < Length(Bytes) do
  begin
    B := OrdAt(Bytes, I);
    Found := False;
    if FIsDbcs and FLeadByte[B] and (I + 1 < Length(Bytes)) then
    begin
      Found := FDecode.TryGetValue(PackBytes(B, OrdAt(Bytes, I + 1)), Cp);
      if Found then
      begin
        AppendUtf8(Result, Cp);
        Inc(I, 2);
        Continue;
      end;
    end;
    if FDecode.TryGetValue(PackBytes(B, 0), Cp) then
    begin
      AppendUtf8(Result, Cp);
      Found := True;
    end;
    if not Found then
      AppendUtf8(Result, $FFFD);
    Inc(I);
  end;
end;

end.
