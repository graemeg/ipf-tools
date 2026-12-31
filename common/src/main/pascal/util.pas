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

unit util;

interface

uses
  SysUtils;

  // Strip one pair of matching surrounding quotes, mirroring killQuotes
  // in util.cpp.
  function KillQuotes(const S: string): string;
  // Value of environment variable AName; if that is unset or empty,
  // the value of ALegacy (the Open Watcom wipfc name), else ''.
  function GetEnvWithLegacy(const AName, ALegacy: string): string;
  // Split "key=value" at the first '='; value has surrounding quotes
  // removed. Returns False when there is no '='.
  function SplitAttribute(const S: string; var AKey, AValue: string): Boolean;
  // Parse a decimal unsigned integer; returns False on empty/non-digit.
  function ParseUInt(const S: string; var AValue: UInt32): Boolean;
  // ASCII upper-case copy.
  function StrUpper(const S: string): string;
  // Right-align S in a field of AWidth with leading spaces.
  function PadLeft(const S: string; AWidth: Int): string;
  // Byte length of the UTF-8 sequence that lead byte B starts;
  // 0 when B cannot start a sequence.
  function Utf8SeqLen(B: Byte): Int;
  // Append code point Cp to S as UTF-8.
  procedure AppendUtf8(var S: string; Cp: UInt32);
  // Removes a leading UTF-8 byte order mark.
  function StripUtf8Bom(const S: string): string;
  // Returns S with each invalid UTF-8 byte replaced by U+FFFD.
  // AFirstBad is the byte offset of the first invalid byte, or -1
  // when S is valid (returned unchanged). Rejects overlongs,
  // surrogates, code points above U+10FFFF and truncated
  // sequences (RFC 3629 second-byte ranges).
  function SanitizeUtf8(const S: string; var AFirstBad: Int): string;

implementation

function GetEnvWithLegacy(const AName, ALegacy: string): string;
begin
  Result := GetEnvironmentVariable(AName);
  if Result = '' then
    Result := GetEnvironmentVariable(ALegacy);
end;

function KillQuotes(const S: string): string;
begin
  Result := S;
  if (Length(Result) >= 2) and
     ((OrdAt(Result, 0) = Ord('"')) or (OrdAt(Result, 0) = Ord(''''))) and
     (OrdAt(Result, Length(Result) - 1) = OrdAt(Result, 0)) then
    Result := Copy(Result, 1, Length(Result) - 2);
end;

function SplitAttribute(const S: string; var AKey, AValue: string): Boolean;
var
  Eq: Int;
begin
  Eq := Pos('=', S);
  Result := Eq >= 0;
  if Result then
  begin
    AKey := Copy(S, 0, Eq);
    AValue := KillQuotes(Copy(S, Eq + 1, Length(S) - Eq - 1));
  end
  else
  begin
    AKey := S;
    AValue := '';
  end;
end;

function ParseUInt(const S: string; var AValue: UInt32): Boolean;
var
  I: Int;
begin
  Result := Length(S) > 0;
  AValue := 0;
  for I := 0 to Length(S) - 1 do
  begin
    if not ((OrdAt(S, I) >= Ord('0')) and (OrdAt(S, I) <= Ord('9'))) then
      Exit(False);
    AValue := AValue * 10 + UInt32(OrdAt(S, I) - Ord('0'));
  end;
end;

function StrUpper(const S: string): string;
var
  I: Int;
  Ch: Byte;
begin
  Result := S;
  for I := 0 to Length(Result) - 1 do
  begin
    Ch := Byte(OrdAt(Result, I));
    if (Ch >= Ord('a')) and (Ch <= Ord('z')) then
      Result[I] := Byte(Ch - 32);
  end;
end;

function PadLeft(const S: string; AWidth: Int): string;
var
  I: Int;
begin
  Result := S;
  for I := Length(Result) to AWidth - 1 do
    Result := ' ' + Result;
end;

function Utf8SeqLen(B: Byte): Int;
begin
  if B < $80 then
    Result := 1
  else if (B >= $C2) and (B <= $DF) then
    Result := 2
  else if (B >= $E0) and (B <= $EF) then
    Result := 3
  else if (B >= $F0) and (B <= $F4) then
    Result := 4
  else
    Result := 0;
end;

procedure AppendUtf8(var S: string; Cp: UInt32);
begin
  if Cp < $80 then
    S := S + Chr(Byte(Cp))
  else if Cp < $800 then
  begin
    S := S + Chr(Byte($C0 or (Cp shr 6)));
    S := S + Chr(Byte($80 or (Cp and $3F)));
  end
  else if Cp < $10000 then
  begin
    S := S + Chr(Byte($E0 or (Cp shr 12)));
    S := S + Chr(Byte($80 or ((Cp shr 6) and $3F)));
    S := S + Chr(Byte($80 or (Cp and $3F)));
  end
  else
  begin
    S := S + Chr(Byte($F0 or (Cp shr 18)));
    S := S + Chr(Byte($80 or ((Cp shr 12) and $3F)));
    S := S + Chr(Byte($80 or ((Cp shr 6) and $3F)));
    S := S + Chr(Byte($80 or (Cp and $3F)));
  end;
end;

function StripUtf8Bom(const S: string): string;
begin
  if (Length(S) >= 3) and (OrdAt(S, 0) = $EF) and
     (OrdAt(S, 1) = $BB) and (OrdAt(S, 2) = $BF) then
    Result := Copy(S, 3, Length(S) - 3)
  else
    Result := S;
end;

// First pass validates without building anything: valid input (the
// common case) is returned unchanged. The second pass rebuilds only
// when a bad byte was found.
function SanitizeUtf8(const S: string; var AFirstBad: Int): string;
var
  I: Int;
  J: Int;
  N: Int;
  B: Byte;
  B1: Byte;
  Ok: Boolean;
begin
  AFirstBad := -1;
  I := 0;
  while I < Length(S) do
  begin
    B := OrdAt(S, I);
    N := Utf8SeqLen(B);
    Ok := (N > 0) and (I + N <= Length(S));
    if Ok and (N > 1) then
    begin
      B1 := OrdAt(S, I + 1);
      if B = $E0 then
        Ok := (B1 >= $A0) and (B1 <= $BF)
      else if B = $ED then
        Ok := (B1 >= $80) and (B1 <= $9F)
      else if B = $F0 then
        Ok := (B1 >= $90) and (B1 <= $BF)
      else if B = $F4 then
        Ok := (B1 >= $80) and (B1 <= $8F)
      else
        Ok := (B1 and $C0) = $80;
      for J := 2 to N - 1 do
        if (OrdAt(S, I + J) and $C0) <> $80 then
          Ok := False;
    end;
    if Ok then
      Inc(I, N)
    else
    begin
      if AFirstBad < 0 then
        AFirstBad := I;
      Inc(I);
    end;
  end;
  if AFirstBad < 0 then
  begin
    Result := S;
    Exit;
  end;
  Result := '';
  I := 0;
  while I < Length(S) do
  begin
    B := OrdAt(S, I);
    N := Utf8SeqLen(B);
    Ok := (N > 0) and (I + N <= Length(S));
    if Ok and (N > 1) then
    begin
      B1 := OrdAt(S, I + 1);
      if B = $E0 then
        Ok := (B1 >= $A0) and (B1 <= $BF)
      else if B = $ED then
        Ok := (B1 >= $80) and (B1 <= $9F)
      else if B = $F0 then
        Ok := (B1 >= $90) and (B1 <= $BF)
      else if B = $F4 then
        Ok := (B1 >= $80) and (B1 <= $8F)
      else
        Ok := (B1 and $C0) = $80;
      for J := 2 to N - 1 do
        if (OrdAt(S, I + J) and $C0) <> $80 then
          Ok := False;
    end;
    if Ok then
    begin
      Result := Result + Copy(S, I, N);
      Inc(I, N);
    end
    else
    begin
      Result := Result + Chr(Byte($EF)) + Chr(Byte($BF)) + Chr(Byte($BD));
      Inc(I);
    end;
  end;
end;

end.
