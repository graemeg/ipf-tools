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

  Port of header.hpp / header.cpp: the 155-byte IpfHeader and the
  64-byte IpfExtHeader written at the end of every .hlp/.inf file.
}

unit ipfheader;

interface

uses
  SysUtils, outbuffer, codepage;

const
  TitleSize = 48;
  FlagInf = $01;
  FlagHlp = $10;
  DefaultMaxLocalIndex = 245;

type
  TIpfHeader = class
  private
    FId: array[0..2] of Byte;
    FTitle: string;
    FConverter: TCodePage;
    function ConvertText(const S: string): string;
  public
    Flags: Byte;
    HdrSize: UInt16;
    VersionHi: Byte;
    VersionLo: Byte;
    TocCount: UInt16;
    TocOffset: UInt32;
    TocSize: UInt32;
    TocOffsetOffset: UInt32;
    PanelCount: UInt16;
    PanelOffset: UInt32;
    NameCount: UInt16;
    NameOffset: UInt32;
    IndexCount: UInt16;
    IndexOffset: UInt32;
    IndexSize: UInt32;
    IcmdCount: UInt16;
    IcmdOffset: UInt32;
    IcmdSize: UInt32;
    SearchOffset: UInt32;
    SearchSize: UInt32;
    CellCount: UInt16;
    CellOffsetOffset: UInt32;
    DictSize: UInt32;
    DictCount: UInt16;
    DictOffset: UInt32;
    ImageOffset: UInt32;
    MaxLocalIndex: Byte;
    NlsOffset: UInt32;
    NlsSize: UInt32;
    ExtOffset: UInt32;
    constructor Create;
    procedure SetConverter(AConverter: TCodePage);
    function Size: Int;
    function IdByte(I: Int): Byte;
    property Title: string read FTitle write FTitle;
    procedure WriteTo(AOut: TOutBuffer);
  end;

  TIpfExtHeader = class
  public
    FontCount: UInt16;
    FontOffset: UInt32;
    DbCount: UInt16;
    DbOffset: UInt32;
    DbSize: UInt32;
    GNameCount: UInt16;
    GNameOffset: UInt32;
    StringsOffset: UInt32;
    StringsSize: UInt16;
    ChildPagesOffset: UInt32;
    ChildPagesSize: UInt32;
    GIndexCount: UInt32;
    CtrlOffset: UInt32;
    CtrlSize: UInt32;
    constructor Create;
    function Size: Int;
    procedure WriteTo(AOut: TOutBuffer);
  end;

implementation

constructor TIpfHeader.Create;
begin
  inherited Create();
  FId[0] := Ord('H');
  FId[1] := Ord('S');
  FId[2] := Ord('P');
  Flags := FlagHlp;
  HdrSize := UInt16(Size());
  VersionHi := 2;
  VersionLo := 2;
  MaxLocalIndex := DefaultMaxLocalIndex;
  FTitle := '';
end;

function TIpfHeader.Size: Int;
begin
  Result := (3 + 12 + TitleSize + 4) + 8 * 2 + 18 * 4;
end;

function TIpfHeader.IdByte(I: Int): Byte;
begin
  Result := FId[I];
end;

procedure TIpfHeader.SetConverter(AConverter: TCodePage);
begin
  FConverter := AConverter;
end;

function TIpfHeader.ConvertText(const S: string): string;
begin
  if FConverter <> nil then
    Result := FConverter.Convert(S)
  else
    Result := S;
end;

procedure TIpfHeader.WriteTo(AOut: TOutBuffer);
var
  I: Int;
  Encoded: string;
  TitleLen: Int;
begin
  AOut.Seek(0);
  for I := 0 to 2 do
    AOut.PutByte(FId[I]);
  AOut.PutByte(Flags);
  AOut.PutWord(HdrSize);
  AOut.PutByte(VersionHi);
  AOut.PutByte(VersionLo);
  AOut.PutWord(TocCount);
  AOut.PutDWord(TocOffset);
  AOut.PutDWord(TocSize);
  AOut.PutDWord(TocOffsetOffset);
  AOut.PutWord(PanelCount);
  AOut.PutDWord(PanelOffset);
  AOut.PutWord(NameCount);
  AOut.PutDWord(NameOffset);
  AOut.PutWord(IndexCount);
  AOut.PutDWord(IndexOffset);
  AOut.PutDWord(IndexSize);
  AOut.PutWord(IcmdCount);
  AOut.PutDWord(IcmdOffset);
  AOut.PutDWord(IcmdSize);
  AOut.PutDWord(SearchOffset);
  AOut.PutDWord(SearchSize);
  AOut.PutWord(CellCount);
  AOut.PutDWord(CellOffsetOffset);
  AOut.PutDWord(DictSize);
  AOut.PutWord(DictCount);
  AOut.PutDWord(DictOffset);
  AOut.PutDWord(ImageOffset);
  AOut.PutByte(MaxLocalIndex);
  AOut.PutDWord(NlsOffset);
  AOut.PutDWord(NlsSize);
  AOut.PutDWord(ExtOffset);
  AOut.PutZeros(12);
  Encoded := ConvertText(FTitle);
  // setTitle: strncpy(TITLE_SIZE - 1) plus a NUL terminator.
  // TruncateEncoded keeps a UTF-8 sequence intact in UTF-8 mode.
  if FConverter <> nil then
    Encoded := FConverter.TruncateEncoded(Encoded, TitleSize - 1)
  else if Length(Encoded) > TitleSize - 1 then
    Encoded := Copy(Encoded, 0, TitleSize - 1);
  TitleLen := Length(Encoded);
  if TitleLen > 0 then
    AOut.PutString(Encoded);
  AOut.PutZeros(TitleSize - TitleLen);
end;

constructor TIpfExtHeader.Create;
begin
  inherited Create();
end;

function TIpfExtHeader.Size: Int;
begin
  Result := 4 * 2 + 14 * 4;
end;

procedure TIpfExtHeader.WriteTo(AOut: TOutBuffer);
begin
  AOut.PutWord(FontCount);
  AOut.PutDWord(FontOffset);
  AOut.PutWord(DbCount);
  AOut.PutDWord(DbOffset);
  AOut.PutDWord(DbSize);
  AOut.PutWord(GNameCount);
  AOut.PutDWord(GNameOffset);
  AOut.PutDWord(StringsOffset);
  AOut.PutWord(StringsSize);
  AOut.PutDWord(ChildPagesOffset);
  AOut.PutDWord(ChildPagesSize);
  AOut.PutDWord(GIndexCount);
  AOut.PutDWord(CtrlOffset);
  AOut.PutDWord(CtrlSize);
  AOut.PutZeros(4 * 4);
end;

end.
