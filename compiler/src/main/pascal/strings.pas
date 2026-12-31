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

  Port of strings.hpp / strings.cpp: the :docprof string table
  (object name, dll, object info), written as length-prefixed
  strings (length byte includes the +1, as in StringTable::write).
}

unit strings;

interface

uses
  SysUtils, Generics.Collections, outbuffer, codepage;

type
  TStringTable = class
  private
    FTable: TList<string>;
    FBytes: UInt32;
    FConverter: TCodePage;
    function ConvertText(const S: string): string;
  public
    constructor Create;
    procedure SetConverter(AConverter: TCodePage);
    procedure Add(const AString: string);
    function Size: UInt32;
    // Returns 0 when the table is empty, otherwise the offset.
    function Write(AOut: TOutBuffer): UInt32;
  end;

implementation

constructor TStringTable.Create;
begin
  inherited Create();
  FTable := TList<string>.Create();
  FBytes := 0;
end;

procedure TStringTable.Add(const AString: string);
begin
  FTable.Add(AString);
end;

function TStringTable.Size: UInt32;
begin
  Result := FBytes;
end;

procedure TStringTable.SetConverter(AConverter: TCodePage);
begin
  FConverter := AConverter;
end;

function TStringTable.ConvertText(const S: string): string;
begin
  if FConverter <> nil then
    Result := FConverter.Convert(S)
  else
    Result := S;
end;

function TStringTable.Write(AOut: TOutBuffer): UInt32;
var
  I: Int;
  Text: string;
begin
  if FTable.Count = 0 then
    Exit(0);
  Result := UInt32(AOut.Position());
  for I := 0 to FTable.Count - 1 do
  begin
    Text := ConvertText(FTable.Items[I]);
    if FConverter <> nil then
      Text := FConverter.TruncateEncoded(Text, 254)
    else if Length(Text) > 254 then
      Text := Copy(Text, 0, 254);
    AOut.PutByte(Byte(Length(Text) + 1));
    AOut.PutString(Text);
    FBytes := FBytes + UInt32(Length(Text) + 1);
  end;
end;

end.
