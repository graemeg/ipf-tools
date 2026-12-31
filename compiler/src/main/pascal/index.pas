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

  Port of index.hpp / index.cpp and synonym.hpp / synonym.cpp: one
  index entry (:i1 primary, :i2 secondary, :icmd command) and one
  :isyn synonym group, in their on-disk forms.
}

unit index;

interface

uses
  SysUtils, Generics.Collections, outbuffer, util, codepage;

type
  TIndexKind = (ikCmd, ikPrimary, ikSecondary);

  // One index entry. Header layout (IndexItem::write):
  //   byte  hdrsize      length of the variable data that follows
  //   byte  flags        bit 0 primary, bit 1 secondary,
  //                      bit 6 global, bit 7 sort key
  //   byte  synonymCount number of dword offsets following the text
  //   word  tocPanelIndex
  // then, when the sort-key bit is set, a length byte + sort key,
  // then the entry text (not NUL-terminated), then the synonym
  // offsets. Total variable data is capped at 255 bytes.
  TIndexItem = class
  private
    FKind: TIndexKind;
    FText: string;
    FSortKey: string;
    FHasSortKey: Boolean;
    FGlobal: Boolean;
    FToc: UInt16;
    FSynonyms: TList<UInt32>;
    FConverter: TCodePage;
    function ConvertText(const S: string): string;
  public
    constructor Create(AKind: TIndexKind);
    procedure SetConverter(AConverter: TCodePage);
    function Kind: TIndexKind;
    function Text: string;
    procedure SetText(const AText: string);
    procedure SetSortKey(const AKey: string);
    procedure SetGlobal;
    function IsGlobal: Boolean;
    procedure SetToc(AToc: UInt16);
    procedure AddSynonym(AOffset: UInt32);
    procedure ClearSynonyms;
    function SynonymCount: Int;
    // Sort key when present, otherwise the text (IndexItem::operator<).
    function EffectiveKey: string;
    function Write(AOut: TOutBuffer): UInt32;
  end;

  // One :isyn group: written as a word size (1 + total word bytes),
  // then for each synonym a length byte + bytes, then a zero byte.
  // The offset recorded here is what :i1 roots= entries point at.
  TSynonym = class
  private
    FWords: TList<string>;
    FOffset: UInt32;
    FConverter: TCodePage;
    function ConvertText(const S: string): string;
  public
    constructor Create;
    procedure SetConverter(AConverter: TCodePage);
    procedure Add(const AWord: string);
    function Location: UInt32;
    procedure Write(AOut: TOutBuffer);
  end;

// Case-insensitive ASCII comparison used for index ordering.
function CompareIndexKeys(const ALeft, ARight: string): Int;

implementation

function CompareIndexKeys(const ALeft, ARight: string): Int;
var
  I: Int;
  C1: Int32;
  C2: Int32;
begin
  I := 0;
  while (I < Length(ALeft)) and (I < Length(ARight)) do
  begin
    C1 := OrdAt(StrUpper(Copy(ALeft, I, 1)), 0);
    C2 := OrdAt(StrUpper(Copy(ARight, I, 1)), 0);
    if C1 <> C2 then
      Exit(C1 - C2);
    Inc(I);
  end;
  Result := Length(ALeft) - Length(ARight);
end;

constructor TIndexItem.Create(AKind: TIndexKind);
begin
  inherited Create();
  FKind := AKind;
  FText := '';
  FSortKey := '';
  FHasSortKey := False;
  FGlobal := False;
  FToc := 0;
  FSynonyms := TList<UInt32>.Create();
end;

function TIndexItem.Kind: TIndexKind;
begin
  Result := FKind;
end;

function TIndexItem.Text: string;
begin
  Result := FText;
end;

procedure TIndexItem.SetText(const AText: string);
begin
  FText := AText;
end;

procedure TIndexItem.SetSortKey(const AKey: string);
begin
  FSortKey := AKey;
  FHasSortKey := True;
end;

procedure TIndexItem.SetGlobal;
begin
  FGlobal := True;
end;

function TIndexItem.IsGlobal: Boolean;
begin
  Result := FGlobal;
end;

procedure TIndexItem.SetToc(AToc: UInt16);
begin
  FToc := AToc;
end;

procedure TIndexItem.AddSynonym(AOffset: UInt32);
begin
  FSynonyms.Add(AOffset);
end;

procedure TIndexItem.ClearSynonyms;
begin
  FSynonyms.Clear();
end;

function TIndexItem.SynonymCount: Int;
begin
  Result := FSynonyms.Count;
end;

function TIndexItem.EffectiveKey: string;
begin
  if FHasSortKey then
    Result := FSortKey
  else
    Result := FText;
end;

procedure TIndexItem.SetConverter(AConverter: TCodePage);
begin
  FConverter := AConverter;
end;

function TIndexItem.ConvertText(const S: string): string;
begin
  if FConverter <> nil then
    Result := FConverter.Convert(S)
  else
    Result := S;
end;

function TIndexItem.Write(AOut: TOutBuffer): UInt32;
var
  SortKey: string;
  Text: string;
  Length1: Int;
  Length2: Int;
  I: Int;
  Flags: Byte;
begin
  SortKey := ConvertText(FSortKey);
  Text := ConvertText(FText);
  Length1 := 0;
  if FHasSortKey then
  begin
    Length1 := Length(SortKey) + 1;
    if Length1 > 255 then
    begin
      Length1 := 255;
      if FConverter <> nil then
        SortKey := FConverter.TruncateEncoded(SortKey, 254)
      else
        SortKey := Copy(SortKey, 0, 254);
    end;
  end;
  if Length1 + Length(Text) > 255 then
    if FConverter <> nil then
      Text := FConverter.TruncateEncoded(Text, 255 - Length1)
    else
      Text := Copy(Text, 0, 255 - Length1);
  Flags := 0;
  if FKind = ikPrimary then
    Flags := Flags or 1
  else if FKind = ikSecondary then
    Flags := Flags or 2;
  if FGlobal then
    Flags := Flags or $40;
  if FHasSortKey then
    Flags := Flags or $80;
  AOut.PutByte(Byte(Length1 + Length(Text)));
  AOut.PutByte(Flags);
  AOut.PutByte(Byte(FSynonyms.Count));
  AOut.PutWord(FToc);
  if FHasSortKey then
  begin
    AOut.PutByte(Byte(Length(SortKey)));
    AOut.PutString(SortKey);
  end;
  AOut.PutString(Text);
  for I := 0 to FSynonyms.Count - 1 do
    AOut.PutDWord(FSynonyms.Items[I]);
  Result := UInt32(5 + Length1 + Length(Text) +
    4 * FSynonyms.Count);
end;

constructor TSynonym.Create;
begin
  inherited Create();
  FWords := TList<string>.Create();
end;

procedure TSynonym.Add(const AWord: string);
begin
  FWords.Add(AWord);
end;

function TSynonym.Location: UInt32;
begin
  Result := FOffset;
end;

procedure TSynonym.SetConverter(AConverter: TCodePage);
begin
  FConverter := AConverter;
end;

function TSynonym.ConvertText(const S: string): string;
begin
  if FConverter <> nil then
    Result := FConverter.Convert(S)
  else
    Result := S;
end;

procedure TSynonym.Write(AOut: TOutBuffer);
var
  I: Int;
  Size: Int;
  Word: string;
begin
  FOffset := UInt32(AOut.Position());
  Size := 1;
  for I := 0 to FWords.Count - 1 do
    Size := Size + Length(ConvertText(FWords.Items[I]));
  AOut.PutWord(UInt16(Size));
  for I := 0 to FWords.Count - 1 do
  begin
    Word := ConvertText(FWords.Items[I]);
    if FConverter <> nil then
      Word := FConverter.TruncateEncoded(Word, 255)
    else if Length(Word) > 255 then
      Word := Copy(Word, 0, 255);
    AOut.PutByte(Byte(Length(Word)));
    AOut.PutString(Word);
  end;
  AOut.PutByte(0);
end;

end.
