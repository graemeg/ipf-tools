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

  Port of gnames.hpp / gnames.cpp: the global name table for
  headings carrying the 'global' flag. Written as two word
  arrays: global-dictionary indices, then TOC page indices,
  ordered by global-dictionary index (the C++ map order).
}

unit gnames;

interface

uses
  SysUtils, Generics.Collections, gdict, outbuffer;

type
  TGNames = class
  private
    FNames: TDictionary<string, Int>;
  public
    constructor Create;
    // Returns False when the name is already registered.
    function Add(const AKey: string; APageIndex: Int): Boolean;
    function Count: Int;
    // Returns 0 when empty, otherwise the offset of the table.
    function Write(AOut: TOutBuffer; ADict: TGlobalDictionary): UInt32;
  end;

implementation

constructor TGNames.Create;
begin
  inherited Create();
  FNames := TDictionary<string, Int>.Create();
end;

function TGNames.Add(const AKey: string; APageIndex: Int): Boolean;
begin
  Result := not FNames.ContainsKey(AKey);
  if Result then
    FNames.Items[AKey] := APageIndex;
end;

function TGNames.Count: Int;
begin
  Result := FNames.Count;
end;

function TGNames.Write(AOut: TOutBuffer; ADict: TGlobalDictionary): UInt32;
var
  Keys: TList<string>;
  I: Int;
  J: Int;
  Temp: string;
begin
  Result := 0;
  if FNames.Count = 0 then
    Exit;
  Keys := TList<string>.Create();
  for I := 0 to FNames.Count - 1 do
    Keys.Add(FNames.Keys().Items[I]);
  for I := 1 to Keys.Count - 1 do
  begin
    Temp := Keys.Items[I];
    J := I - 1;
    while (J >= 0) and (ADict.FindIndex(Keys.Items[J]) >
                        ADict.FindIndex(Temp)) do
    begin
      Keys.Items[J + 1] := Keys.Items[J];
      Dec(J);
    end;
    Keys.Items[J + 1] := Temp;
  end;
  Result := UInt32(AOut.Position());
  for I := 0 to Keys.Count - 1 do
    AOut.PutWord(ADict.FindIndex(Keys.Items[I]));
  for I := 0 to Keys.Count - 1 do
    AOut.PutWord(UInt16(FNames.Items[Keys.Items[I]]));
end;

end.
