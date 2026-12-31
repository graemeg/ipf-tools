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

  Port of gdict.hpp / gdict.cpp and gdword.hpp / gdword.cpp: the global
  dictionary of words interned from the document. Words are kept sorted
  case-insensitively (case-sensitive tie-break, as in
  GlobalDictionaryWord::operator<), indexed by Convert after parsing,
  and written as length-prefixed strings (length byte includes itself,
  truncated to at most 254 text bytes). Each word also carries an
  FTSElement tracking the pages it occurs on.
}

unit gdict;

interface

uses
  SysUtils, Generics.Collections, outbuffer, fts, codepage;

type
  TGDictWord = class
  private
    FFts: TFTSElement;
    FConverter: TCodePage;
    function ConvertText(const S: string): string;
  public
    Text: string;
    Index: UInt16;
    constructor Create(const AText: string);
    procedure SetConverter(AConverter: TCodePage);
    // Negative when Self sorts before Other: case-insensitive first,
    // then case-sensitive, mirroring wstricmp + wcscmp.
    function CompareTo(const Other: TGDictWord): Int;
    function CompareTextTo(const AText: string): Int;
    // Writes length byte (text bytes + 1, truncated to 255 total) then
    // the text. Returns the length byte written.
    function WriteWord(AOut: TOutBuffer): UInt32;
    // FTS forwarding (GlobalDictionaryWord in the C++ original).
    procedure SetPages(ACount: Int);
    procedure OnPage(AI: Int);
    procedure BuildFts;
    function IsBigFts: Boolean;
    function WriteFts(AOut: TOutBuffer; ABig: Boolean): UInt32;
  end;

  TGlobalDictionary = class
  private
    FWords: TList<TGDictWord>;
    FBytes: UInt32;
    FFtsBytes: UInt32;
    FConverter: TCodePage;
    function FindPosition(const AText: string): Int;
  public
    constructor Create;
    procedure SetConverter(AConverter: TCodePage);
    // Inserts AText in sorted order; returns the existing word when an
    // exact duplicate is already present.
    function Insert(const AText: string): TGDictWord;
    // Assigns indexes 0..Count-1 in sorted order and sizes each word's
    // FTS bitstring for APageCount pages. Call after parsing, before
    // local dictionary construction.
    procedure Convert(APageCount: Int);
    function FindIndex(const AText: string): UInt16;
    function FindWord(const AText: string): TGDictWord;
    function WordAt(I: Int): TGDictWord;
    function WordByIndex(AIndex: UInt16): TGDictWord;
    function Size: Int;
    function Length: UInt32;
    // Writes all words in sorted order; returns the start position.
    function Write(AOut: TOutBuffer): UInt32;
    // Compresses every word's FTS entry; returns True when any entry
    // needs a 16-bit size header.
    function BuildFts: Boolean;
    // Writes all FTS entries in dictionary order; returns the start
    // position.
    function WriteFts(AOut: TOutBuffer; ABig: Boolean): UInt32;
    function FtsLength: UInt32;
  end;

implementation

constructor TGDictWord.Create(const AText: string);
begin
  inherited Create();
  Text := AText;
  Index := 0;
  FFts := TFTSElement.Create();
end;

procedure TGDictWord.SetPages(ACount: Int);
begin
  FFts.SetPages(ACount);
end;

procedure TGDictWord.OnPage(AI: Int);
begin
  FFts.OnPage(AI);
end;

procedure TGDictWord.BuildFts;
begin
  FFts.Build();
end;

function TGDictWord.IsBigFts: Boolean;
begin
  Result := FFts.IsBigFts();
end;

function TGDictWord.WriteFts(AOut: TOutBuffer; ABig: Boolean): UInt32;
begin
  Result := FFts.Write(AOut, ABig);
end;

function TGDictWord.CompareTextTo(const AText: string): Int;
begin
  Result := CompareText(Text, AText);
  if Result = 0 then
    Result := CompareStr(Text, AText);
end;

function TGDictWord.CompareTo(const Other: TGDictWord): Int;
begin
  Result := CompareTextTo(Other.Text);
end;

procedure TGDictWord.SetConverter(AConverter: TCodePage);
begin
  FConverter := AConverter;
end;

function TGDictWord.ConvertText(const S: string): string;
begin
  if FConverter <> nil then
    Result := FConverter.Convert(S)
  else
    Result := S;
end;

function TGDictWord.WriteWord(AOut: TOutBuffer): UInt32;
var
  Encoded: string;
  TextLen: Int;
begin
  Encoded := ConvertText(Text);
  if FConverter <> nil then
    Encoded := FConverter.TruncateEncoded(Encoded, 254)
  else if Length(Encoded) > 254 then
    Encoded := Copy(Encoded, 0, 254);
  TextLen := Length(Encoded);
  Result := UInt32(TextLen + 1);
  AOut.PutByte(Byte(Result));
  if TextLen > 0 then
    AOut.PutString(Copy(Encoded, 0, TextLen));
end;

constructor TGlobalDictionary.Create;
begin
  inherited Create();
  FWords := TList<TGDictWord>.Create;
  FBytes := 0;
end;

function TGlobalDictionary.FindPosition(const AText: string): Int;
var
  Lo: Int;
  Hi: Int;
  Mid: Int;
  Cmp: Int;
begin
  Lo := 0;
  Hi := FWords.Count - 1;
  Result := FWords.Count;
  while Lo <= Hi do
  begin
    Mid := (Lo + Hi) div 2;
    Cmp := FWords.Items[Mid].CompareTextTo(AText);
    if Cmp = 0 then
      Exit(Mid)
    else if Cmp < 0 then
      Lo := Mid + 1
    else
    begin
      Hi := Mid - 1;
      Result := Mid;
    end;
  end;
end;

function TGlobalDictionary.Insert(const AText: string): TGDictWord;
var
  Pos: Int;
  Probe: TGDictWord;
begin
  Pos := FindPosition(AText);
  if (Pos < FWords.Count) and (FWords.Items[Pos].Text = AText) then
    Exit(FWords.Items[Pos]);
  Probe := TGDictWord.Create(AText);
  FWords.Insert(Pos, Probe);
  Result := Probe;
end;

procedure TGlobalDictionary.Convert(APageCount: Int);
var
  I: Int;
begin
  for I := 0 to FWords.Count - 1 do
  begin
    FWords.Items[I].Index := UInt16(I);
    FWords.Items[I].SetPages(APageCount);
  end;
end;

function TGlobalDictionary.FindWord(const AText: string): TGDictWord;
var
  Pos: Int;
begin
  Pos := FindPosition(AText);
  if (Pos < FWords.Count) and (FWords.Items[Pos].Text = AText) then
    Result := FWords.Items[Pos]
  else
    Result := nil;
end;

function TGlobalDictionary.FindIndex(const AText: string): UInt16;
var
  W: TGDictWord;
begin
  W := FindWord(AText);
  if W = nil then
    raise Exception.Create('TGlobalDictionary: word not found: ' + AText);
  Result := W.Index;
end;

function TGlobalDictionary.WordAt(I: Int): TGDictWord;
begin
  Result := FWords.Items[I];
end;

function TGlobalDictionary.WordByIndex(AIndex: UInt16): TGDictWord;
begin
  Result := FWords.Items[AIndex];
end;

function TGlobalDictionary.Size: Int;
begin
  Result := FWords.Count;
end;

function TGlobalDictionary.Length: UInt32;
begin
  Result := FBytes;
end;

procedure TGlobalDictionary.SetConverter(AConverter: TCodePage);
begin
  FConverter := AConverter;
end;

function TGlobalDictionary.Write(AOut: TOutBuffer): UInt32;
var
  I: Int;
begin
  Result := UInt32(AOut.Position());
  for I := 0 to FWords.Count - 1 do
  begin
    FWords.Items[I].SetConverter(FConverter);
    FBytes := FBytes + FWords.Items[I].WriteWord(AOut);
  end;
end;

function TGlobalDictionary.BuildFts: Boolean;
var
  I: Int;
begin
  Result := False;
  for I := 0 to FWords.Count - 1 do
  begin
    FWords.Items[I].BuildFts();
    if FWords.Items[I].IsBigFts() then
      Result := True;
  end;
end;

function TGlobalDictionary.WriteFts(AOut: TOutBuffer;
  ABig: Boolean): UInt32;
var
  I: Int;
begin
  Result := UInt32(AOut.Position());
  for I := 0 to FWords.Count - 1 do
    FFtsBytes := FFtsBytes + FWords.Items[I].WriteFts(AOut, ABig);
end;

function TGlobalDictionary.FtsLength: UInt32;
begin
  Result := FFtsBytes;
end;

end.
