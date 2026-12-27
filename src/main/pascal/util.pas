unit util;

interface

uses
  SysUtils;

  // Strip one pair of matching surrounding quotes, mirroring killQuotes
  // in util.cpp.
  function KillQuotes(const S: string): string;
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

implementation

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

end.
