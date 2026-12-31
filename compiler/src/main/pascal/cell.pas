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

  Port of cell.hpp / cell.cpp and dataenc.hpp: one cell (part of a page).
  Holds encoded text (bytes and word indexes into the cell's local
  dictionary) and the local dictionary itself: a sorted, deduplicated
  list of global dictionary indexes, capped at the max dict size from
  the header (245). Element linearization (buildText) arrives with the
  document model in milestone 4; EnsureNonEmpty covers the empty-cell
  fallback from Cell::build.
}

unit cell;

interface

uses
  SysUtils, Generics.Collections, outbuffer, codepage;

const
  CellEndParagraph = $FA;
  CellCenter = $FB;
  CellToggleSpacing = $FC;
  CellLineBreak = $FD;
  CellSpace = $FE;
  CellEscape = $FF;

type
  TCell = class;

  // Elements encode themselves into a cell. Implemented by TElement
  // (elements.pas); declared here so TCell needs no DOM dependency.
  IBuildable = interface
    procedure BuildText(ACell: TCell);
  end;

  TCell = class
  private
    FData: string;
    FLocalDict: TList<UInt16>;
    FElements: TList<IBuildable>;
    FMaxDictSize: Int;
    FIndex: Int;
    FConverter: TCodePage;
    // Element boundaries at which the text exceeded the 64000-byte
    // cap during Build (Cell::textFull checks in C++).
    FOverflowCount: Int;
  public
    constructor Create(AMaxDictSize: Int);
    // Installs the output code page (OutFile::wtomb_string in C++);
    // AddText converts Unicode through it. Nil keeps raw bytes.
    procedure SetConverter(AConverter: TCodePage);
    procedure AddByte(B: Byte);
    procedure AddWord(W: UInt16);
    procedure AddDWord(D: UInt32);
    procedure AddText(const S: string);
    // Encoded byte count of S (Length after conversion).
    function EncodedLength(const S: string): Int;
    // S converted to output bytes, truncated to AMax encoded bytes
    // without splitting a multi-byte sequence (raw bytes when no
    // converter is installed).
    function TruncateToEncoded(const S: string; AMax: Int): string;
    // Appends already-encoded bytes verbatim (no conversion).
    procedure AddEncoded(const S: string);
    // Position relative to AStart (default 0): data written since AStart.
    function GetPos(AStart: Int = 0): Int;
    procedure UpdateByte(APos: Int; B: Byte);
    procedure Reserve(ACount: Int);
    function Empty: Boolean;
    function TextFull: Boolean;
    // How many element boundaries during Build found the cell full.
    function OverflowCount: Int;
    function TextCount: Int;
    property EncodedText: string read FData;
    // Sorted insert of a global dictionary index; duplicates ignored.
    procedure AddTextToLD(AIndex: UInt16);
    // Local dictionary position of a global index; raises when absent.
    function LDIndex(AIndex: UInt16): Byte;
    function DictFull: Boolean;
    function DictCount: Int;
    function LocalDictAt(I: Int): UInt16;
    procedure SetIndex(I: Int);
    function Index: Int;
    // Appends a SPACE byte when no text has been encoded yet.
    procedure EnsureNonEmpty;
    // Collects an element to encode when Build runs (Cell::addElement).
    procedure AddElement(AElement: IBuildable);
    // Encodes every collected element, then applies the empty-cell
    // fallback (Cell::build).
    procedure Build;
    // Writes zero byte, dictOffset, dictCount, textCount, encoded text,
    // then local dictionary words. Returns the start position.
    function Write(AOut: TOutBuffer): UInt32;
  end;

implementation

constructor TCell.Create(AMaxDictSize: Int);
begin
  inherited Create();
  FData := '';
  FLocalDict := TList<UInt16>.Create;
  FElements := TList<IBuildable>.Create;
  FMaxDictSize := AMaxDictSize;
  FIndex := 0;
end;

procedure TCell.AddByte(B: Byte);
begin
  FData := FData + Chr(B);
end;

procedure TCell.AddWord(W: UInt16);
begin
  AddByte(Byte(W and $FF));
  AddByte(Byte((W shr 8) and $FF));
end;

procedure TCell.AddDWord(D: UInt32);
begin
  AddByte(Byte(D and $FF));
  AddByte(Byte((D shr 8) and $FF));
  AddByte(Byte((D shr 16) and $FF));
  AddByte(Byte((D shr 24) and $FF));
end;

procedure TCell.SetConverter(AConverter: TCodePage);
begin
  FConverter := AConverter;
end;

procedure TCell.AddText(const S: string);
var
  B: Byte;
begin
  if FConverter <> nil then
  begin
    for B in FConverter.Convert(S) do
      AddByte(B);
  end
  else
    for B in S do
      AddByte(B);
end;

function TCell.EncodedLength(const S: string): Int;
begin
  if FConverter <> nil then
    Result := Length(FConverter.Convert(S))
  else
    Result := Length(S);
end;

function TCell.TruncateToEncoded(const S: string; AMax: Int): string;
begin
  if FConverter <> nil then
    Result := FConverter.TruncateEncoded(FConverter.Convert(S), AMax)
  else if Length(S) <= AMax then
    Result := S
  else
    Result := Copy(S, 0, AMax);
end;

procedure TCell.AddEncoded(const S: string);
var
  B: Byte;
begin
  for B in S do
    AddByte(B);
end;

function TCell.GetPos(AStart: Int = 0): Int;
begin
  Result := Length(FData) - AStart;
end;

procedure TCell.UpdateByte(APos: Int; B: Byte);
begin
  FData := Copy(FData, 0, APos) + Chr(B) +
           Copy(FData, APos + 1, Length(FData) - APos - 1);
end;

procedure TCell.Reserve(ACount: Int);
begin
  // Strings grow dynamically; kept for API parity with DataEncode.
end;

function TCell.Empty: Boolean;
begin
  Result := Length(FData) = 0;
end;

function TCell.TextFull: Boolean;
begin
  Result := Length(FData) > 64000;
end;

function TCell.TextCount: Int;
begin
  Result := Length(FData);
end;

procedure TCell.AddTextToLD(AIndex: UInt16);
var
  Lo: Int;
  Hi: Int;
  Mid: Int;
begin
  Lo := 0;
  Hi := FLocalDict.Count - 1;
  while Lo <= Hi do
  begin
    Mid := (Lo + Hi) div 2;
    if FLocalDict.Items[Mid] = AIndex then
      Exit
    else if FLocalDict.Items[Mid] < AIndex then
      Lo := Mid + 1
    else
      Hi := Mid - 1;
  end;
  FLocalDict.Insert(Lo, AIndex);
end;

function TCell.LDIndex(AIndex: UInt16): Byte;
var
  I: Int;
begin
  for I := 0 to FLocalDict.Count - 1 do
    if FLocalDict.Items[I] = AIndex then
      Exit(Byte(I));
  raise Exception.Create('TCell: global index not in local dictionary');
end;

function TCell.DictFull: Boolean;
begin
  Result := FLocalDict.Count = FMaxDictSize;
end;

function TCell.DictCount: Int;
begin
  Result := FLocalDict.Count;
end;

function TCell.LocalDictAt(I: Int): UInt16;
begin
  Result := FLocalDict.Items[I];
end;

procedure TCell.SetIndex(I: Int);
begin
  FIndex := I;
end;

function TCell.Index: Int;
begin
  Result := FIndex;
end;

procedure TCell.EnsureNonEmpty;
begin
  if Empty() then
    AddByte(CellSpace);
end;

procedure TCell.AddElement(AElement: IBuildable);
begin
  FElements.Add(AElement);
end;

function TCell.OverflowCount: Int;
begin
  Result := FOverflowCount;
end;

procedure TCell.Build;
var
  I: Int;
begin
  for I := 0 to FElements.Count - 1 do
  begin
    FElements.Items[I].BuildText(Self);
    // As in the C++ elements' buildText, a cell past the 64000-byte
    // cap reports ERR1_LARGEPAGE at each element boundary.
    if TextFull() then
      Inc(FOverflowCount);
  end;
  EnsureNonEmpty();
end;

function TCell.Write(AOut: TOutBuffer): UInt32;
var
  Start: UInt32;
  I: Int;
begin
  Start := UInt32(AOut.Position());
  AOut.PutByte(0);
  AOut.PutDWord(Start + UInt32(1 + 4 + 1 + 2) + UInt32(Length(FData)));
  AOut.PutByte(Byte(FLocalDict.Count));
  AOut.PutWord(UInt16(Length(FData)));
  AOut.PutString(FData);
  for I := 0 to FLocalDict.Count - 1 do
    AOut.PutWord(FLocalDict.Items[I]);
  Result := Start;
end;

end.
