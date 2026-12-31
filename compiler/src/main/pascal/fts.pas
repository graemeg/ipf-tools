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

  Port of fts.hpp / fts.cpp: per-word full-text-search bitstrings,
  compressed at build time into the cheapest of PRESENT / ABSENT /
  TRUNC / DBL_TRUNC / RLE (NONE / ALL when the word occurs on no
  page or every page).
}

unit fts;

interface

uses
  SysUtils, Generics.Collections, outbuffer;

type
  TCompression = (cNone, cAll, cRle, cPresent, cAbsent, cTrunc, cDblTrunc);

  TFTSElement = class
  private
    FPageCount: Int;   // number of pages the word occurs on
    FMaxPage: Int;     // total page count (setPages argument)
    FDataSize: Int;    // compressed payload size chosen by Build
    FFirstPage: Int;   // leading zero bytes dropped by DBL_TRUNC
    FComp: TCompression;
    FPgs: TList<Byte>; // page bitstring, high-order bit first
    procedure EncodeRun(ARle: TList<Byte>; AValue: Byte; ACount: Int);
    procedure EncodeLiteral(ARle: TList<Byte>; const AData: TList<Byte>);
    procedure Encode(ARle: TList<Byte>);
    // Fills APages with set (or, when AAbsent, clear) page numbers
    // and returns their byte size.
    function GetPages(APages: TList<UInt16>; AAbsent: Boolean): Int;
  public
    constructor Create;
    // Allocates the bitstring for ACount pages.
    procedure SetPages(ACount: Int);
    // Marks page AI (0-based) as containing the word.
    procedure OnPage(AI: Int);
    // Chooses the compression, truncating the bitstring as needed.
    // Mutates FPgs (trailing zeros dropped; DBL_TRUNC drops the
    // leading zeros too, RLE replaces it with the encoded form).
    procedure Build;
    // True when the entry needs a 16-bit size header.
    function IsBigFts: Boolean;
    // Writes the entry at the current position; returns the size
    // byte/word written (header included).
    function Write(AOut: TOutBuffer; ABig: Boolean): UInt32;
  end;

implementation

constructor TFTSElement.Create;
begin
  inherited Create();
  FPageCount := 0;
  FMaxPage := 0;
  FDataSize := 0;
  FFirstPage := 0;
  FComp := cNone;
  FPgs := TList<Byte>.Create();
end;

procedure TFTSElement.SetPages(ACount: Int);
var
  I: Int;
begin
  FPageCount := 0;
  FMaxPage := ACount;
  FPgs.Clear();
  for I := 0 to (ACount + 7) div 8 - 1 do
    FPgs.Add(0);
end;

procedure TFTSElement.OnPage(AI: Int);
var
  Index: Int;
  Mask: Byte;
begin
  Index := AI div 8;
  Mask := Byte($80 shr (AI mod 8));
  if (FPgs.Items[Index] and Mask) = 0 then
  begin
    Inc(FPageCount);
    FPgs.Items[Index] := FPgs.Items[Index] or Mask;
  end;
end;

function TFTSElement.GetPages(APages: TList<UInt16>;
  AAbsent: Boolean): Int;
var
  I: Int;
  Mask: Byte;
  Index: Int;
begin
  APages.Clear();
  Index := 0;
  for I := 0 to FPgs.Count - 1 do
  begin
    Mask := $80;
    while Mask <> 0 do
    begin
      if (AAbsent and ((FPgs.Items[I] and Mask) = 0) and
           (Index < FMaxPage)) or
         (not AAbsent and ((FPgs.Items[I] and Mask) <> 0)) then
        APages.Add(UInt16(Index));
      Inc(Index);
      Mask := Mask shr 1;
    end;
  end;
  Result := APages.Count * 2;
end;

procedure TFTSElement.EncodeRun(ARle: TList<Byte>; AValue: Byte;
  ACount: Int);
begin
  // The C++ encodeRun stores the count post-decremented in both
  // branches; ported as written.
  Dec(ACount);
  if ACount > $80 then
  begin
    ARle.Add($80);
    ARle.Add(AValue);
    ARle.Add(Byte(ACount));
    ARle.Add(Byte(ACount shr 8));
  end
  else
  begin
    ARle.Add(Byte(ACount));
    ARle.Add(AValue);
  end;
end;

procedure TFTSElement.EncodeLiteral(ARle: TList<Byte>;
  const AData: TList<Byte>);
var
  I: Int;
  J: Int;
  N: Int;
  Remaining: Int;
begin
  I := 0;
  Remaining := AData.Count;
  while Remaining > 0 do
  begin
    if Remaining > $80 then
      N := $80
    else
      N := Remaining;
    if N > 1 then
      ARle.Add(Byte((N - 1) or $80))
    else
      ARle.Add(0);
    for J := 0 to N - 1 do
      ARle.Add(AData.Items[I + J]);
    Inc(I, N);
    Dec(Remaining, N);
  end;
end;

procedure TFTSElement.Encode(ARle: TList<Byte>);
var
  Dif: TList<Byte>;
  Tst: Int;
  It: Int;
  Same: Boolean;
  SameCount: Int;
begin
  Dif := TList<Byte>.Create();
  Tst := 0;
  It := 1;
  Same := (FPgs.Items[1] = FPgs.Items[0]) and
          (FPgs.Items[2] = FPgs.Items[0]);
  SameCount := 1;
  while It < FPgs.Count do
  begin
    if Same then
    begin
      if FPgs.Items[It] <> FPgs.Items[Tst] then
      begin
        EncodeRun(ARle, FPgs.Items[Tst], SameCount);
        Tst := It;
        Same := False;
      end
      else
        Inc(SameCount);
    end
    else if (FPgs.Items[It] = FPgs.Items[Tst]) and
            (It + 1 < FPgs.Count) and
            (FPgs.Items[It + 1] = FPgs.Items[Tst]) then
    begin
      EncodeLiteral(ARle, Dif);
      Dif.Clear();
      Same := True;
      SameCount := 2;
    end
    else
    begin
      Dif.Add(FPgs.Items[Tst]);
      Tst := It;
    end;
    Inc(It);
  end;
  if Same then
    EncodeRun(ARle, FPgs.Items[Tst], SameCount)
  else
  begin
    Dif.Add(FPgs.Items[Tst]);
    EncodeLiteral(ARle, Dif);
  end;
end;

procedure TFTSElement.Build;
var
  Score: array[0..4] of Int;
  Lnz: Int;
  Fnz: Int;
  Index: Int;
  Rle: TList<Byte>;
begin
  if FPageCount = 0 then
    FComp := cNone
  else if FPageCount = FMaxPage then
    FComp := cAll
  else
  begin
    Score[0] := FPageCount * 2;
    Score[1] := (FMaxPage - FPageCount) * 2;
    // Drop trailing zero bytes.
    Lnz := FPgs.Count - 1;
    while (Lnz > 0) and (FPgs.Items[Lnz] = 0) do
      Dec(Lnz);
    while FPgs.Count > Lnz + 1 do
      FPgs.Delete(Lnz + 1);
    Score[2] := FPgs.Count;
    // Count leading zero bytes.
    Fnz := 0;
    FFirstPage := 0;
    while (Fnz < FPgs.Count) and (FPgs.Items[Fnz] = 0) do
    begin
      Inc(Fnz);
      Inc(FFirstPage);
    end;
    Score[3] := (Score[2] - FFirstPage) + 2;
    if FPgs.Count > 3 then
    begin
      Rle := TList<Byte>.Create();
      Encode(Rle);
      Score[4] := Rle.Count + 1;
    end
    else
      Score[4] := High(Int); // never wins (C++ uses size_t -1)
    Index := 0;
    FDataSize := Score[0];
    for Index := 1 to 4 do
      if Score[Index] < FDataSize then
      begin
        FDataSize := Score[Index];
        // Remember which score won.
        case Index of
          1: FComp := cAbsent;
          2: FComp := cTrunc;
          3: FComp := cDblTrunc;
          4: FComp := cRle;
        end;
      end;
    if FComp = cNone then
      FComp := cPresent;
    if FComp = cDblTrunc then
      while Fnz > 0 do
      begin
        FPgs.Delete(0);
        Dec(Fnz);
      end
    else if FComp = cRle then
    begin
      FPgs.Clear();
      for Index := 0 to Rle.Count - 1 do
        FPgs.Add(Rle.Items[Index]);
    end;
  end;
end;

function TFTSElement.IsBigFts: Boolean;
begin
  Result := (FDataSize + 2 > 255);
end;

function TFTSElement.Write(AOut: TOutBuffer; ABig: Boolean): UInt32;
var
  Pg: TList<UInt16>;
  I: Int;
  Size: Int;
begin
  Pg := TList<UInt16>.Create();
  case FComp of
    cPresent: Size := GetPages(Pg, False);
    cAbsent: Size := GetPages(Pg, True);
    cRle: Size := FPgs.Count + 1;
    cDblTrunc: Size := FPgs.Count + 2;
    cTrunc: Size := FPgs.Count;
    else Size := 0;
  end;
  if ABig then
  begin
    Size := Size + 3;
    AOut.PutWord(UInt16(Size));
  end
  else
  begin
    Size := Size + 2;
    AOut.PutByte(Byte(Size));
  end;
  AOut.PutByte(Byte(Ord(FComp)));
  case FComp of
    cPresent, cAbsent:
      for I := 0 to Pg.Count - 1 do
        AOut.PutWord(Pg.Items[I]);
    cRle:
      begin
        AOut.PutByte(1);
        for I := 0 to FPgs.Count - 1 do
          AOut.PutByte(FPgs.Items[I]);
      end;
    cDblTrunc:
      begin
        AOut.PutWord(UInt16(FFirstPage));
        for I := 0 to FPgs.Count - 1 do
          AOut.PutByte(FPgs.Items[I]);
      end;
    cTrunc:
      for I := 0 to FPgs.Count - 1 do
        AOut.PutByte(FPgs.Items[I]);
  end;
  Result := UInt32(Size);
end;

end.
