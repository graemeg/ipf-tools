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

  Port of extfiles.hpp / extfiles.cpp: the database table of
  external help files referenced by :link database=... . Names
  are deduplicated and kept sorted (std::map order); Convert
  assigns each entry its index, and Write emits length-prefixed
  names (length byte includes itself, at most 254 text bytes).
}

unit extfiles;

interface

uses
  SysUtils, Generics.Collections, outbuffer, codepage;

type
  TExternalFiles = class
  private
    FNames: TList<string>;
    FBytes: UInt32;
    FConverter: TCodePage;
    function FindPosition(const AName: string): Int;
    function ConvertText(const S: string): string;
  public
    constructor Create;
    procedure SetConverter(AConverter: TCodePage);
    // Adds AName in sorted order; True when registered (including
    // duplicates), False when the 255-entry limit is reached.
    function AddFile(const AName: string): Boolean;
    // Assigns indexes 0..Size-1 in sorted order (call after parsing,
    // before links are encoded).
    procedure Convert;
    // Index assigned by Convert; raises when AName was not added.
    function IndexOf(const AName: string): Byte;
    function Size: Int;
    function ByteLength: UInt32;
    // Writes all names in sorted order; returns the start position
    // (0 when the table is empty, mirroring the C++ original).
    function Write(AOut: TOutBuffer): UInt32;
  end;

implementation

constructor TExternalFiles.Create;
begin
  inherited Create();
  FNames := TList<string>.Create();
  FBytes := 0;
end;

function TExternalFiles.FindPosition(const AName: string): Int;
var
  Lo: Int;
  Hi: Int;
  Mid: Int;
begin
  Lo := 0;
  Hi := FNames.Count - 1;
  while Lo <= Hi do
  begin
    Mid := (Lo + Hi) div 2;
    if FNames.Items[Mid] = AName then
      Exit(Mid)
    else if FNames.Items[Mid] < AName then
      Lo := Mid + 1
    else
      Hi := Mid - 1;
  end;
  Result := Lo;
end;

function TExternalFiles.AddFile(const AName: string): Boolean;
var
  Pos: Int;
begin
  Pos := FindPosition(AName);
  if (Pos < FNames.Count) and (FNames.Items[Pos] = AName) then
    Result := True
  else if FNames.Count >= 255 then
    Result := False
  else
  begin
    FNames.Insert(Pos, AName);
    Result := True;
  end;
end;

procedure TExternalFiles.Convert;
begin
  // Indexes are simply the sorted positions; nothing to precompute.
end;

function TExternalFiles.IndexOf(const AName: string): Byte;
var
  Pos: Int;
begin
  Pos := FindPosition(AName);
  if (Pos >= FNames.Count) or (FNames.Items[Pos] <> AName) then
    raise Exception.Create('TExternalFiles: unknown file ' + AName);
  Result := Byte(Pos);
end;

function TExternalFiles.Size: Int;
begin
  Result := FNames.Count;
end;

function TExternalFiles.ByteLength: UInt32;
begin
  Result := FBytes;
end;

procedure TExternalFiles.SetConverter(AConverter: TCodePage);
begin
  FConverter := AConverter;
end;

function TExternalFiles.ConvertText(const S: string): string;
begin
  if FConverter <> nil then
    Result := FConverter.Convert(S)
  else
    Result := S;
end;

function TExternalFiles.Write(AOut: TOutBuffer): UInt32;
var
  I: Int;
  Name: string;
begin
  if FNames.Count = 0 then
    Exit(0);
  Result := UInt32(AOut.Position());
  for I := 0 to FNames.Count - 1 do
  begin
    Name := ConvertText(FNames.Items[I]);
    if FConverter <> nil then
      Name := FConverter.TruncateEncoded(Name, 254)
    else if Length(Name) > 254 then
      Name := Copy(Name, 0, 254);
    AOut.PutByte(Byte(Length(Name) + 1));
    AOut.PutString(Name);
    Inc(FBytes, Length(Name) + 1);
  end;
end;

end.
