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

end.
