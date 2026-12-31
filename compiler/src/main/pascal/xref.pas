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

  Cross-reference entries for the -x summary log, porting
  xref.cpp / tocref.cpp: a TocRef records where a page identifier
  (res number or name/id) is defined plus the set of (file, line)
  references to it, kept sorted and deduplicated like the C++
  std::set<XRef>.
}

unit xref;

interface

uses
  SysUtils, Generics.Collections;

type
  TXRef = class
  private
    FFileName: string;
    FLine: Int;
  public
    constructor Create(const AFileName: string; ALine: Int);
    function FileName: string;
    function Line: Int;
    // std::set ordering: by file name, then by line number.
    function CompareTo(AOther: TXRef): Int;
  end;

  TTocRef = class
  private
    FFileName: string;
    FLine: Int;
    FTocIndex: Int;
    FXRefs: TList<TXRef>;
    // Position of ARef in the sorted FXRefs list (Count when absent).
    function FindPosition(ARef: TXRef): Int;
  public
    constructor Create(const AFileName: string; ALine: Int; ATocIndex: Int);
    destructor Destroy; override;
    function FileName: string;
    function Line: Int;
    function TocIndex: Int;
    procedure AddXRef(ARef: TXRef);
    // ' defined at <file>, line <n>\n' followed by one
    // '    ^--Referenced by <file>, line <n>\n' per reference
    // (TocRef::write / XRef::write).
    function Render: string;
  end;

implementation

constructor TXRef.Create(const AFileName: string; ALine: Int);
begin
  inherited Create();
  FFileName := AFileName;
  FLine := ALine;
end;

function TXRef.FileName: string;
begin
  Result := FFileName;
end;

function TXRef.Line: Int;
begin
  Result := FLine;
end;

function TXRef.CompareTo(AOther: TXRef): Int;
begin
  if FFileName < AOther.FileName() then
    Result := -1
  else if FFileName > AOther.FileName() then
    Result := 1
  else if FLine < AOther.Line() then
    Result := -1
  else if FLine > AOther.Line() then
    Result := 1
  else
    Result := 0;
end;

constructor TTocRef.Create(const AFileName: string; ALine: Int;
  ATocIndex: Int);
begin
  inherited Create();
  FFileName := AFileName;
  FLine := ALine;
  FTocIndex := ATocIndex;
  FXRefs := TList<TXRef>.Create();
end;

destructor TTocRef.Destroy;
var
  I: Int;
begin
  for I := 0 to FXRefs.Count - 1 do
    FXRefs.Items[I].Free();
  FXRefs.Free();
  inherited Destroy();
end;

function TTocRef.FileName: string;
begin
  Result := FFileName;
end;

function TTocRef.Line: Int;
begin
  Result := FLine;
end;

function TTocRef.TocIndex: Int;
begin
  Result := FTocIndex;
end;

function TTocRef.FindPosition(ARef: TXRef): Int;
var
  I: Int;
begin
  Result := FXRefs.Count;
  for I := 0 to FXRefs.Count - 1 do
  begin
    if ARef.CompareTo(FXRefs.Items[I]) <= 0 then
    begin
      Result := I;
      Exit;
    end;
  end;
end;

procedure TTocRef.AddXRef(ARef: TXRef);
var
  Pos: Int;
begin
  Pos := FindPosition(ARef);
  if (Pos < FXRefs.Count) and
     (ARef.CompareTo(FXRefs.Items[Pos]) = 0) then
    ARef.Free() // duplicate (file, line): std::set keeps one
  else
    FXRefs.Insert(Pos, ARef);
end;

function TTocRef.Render: string;
var
  I: Int;
begin
  Result := ' defined at ' + FFileName + ', line ' + IntToStr(FLine) + #10;
  for I := 0 to FXRefs.Count - 1 do
    Result := Result + '    ^--Referenced by ' + FXRefs.Items[I].FileName() +
      ', line ' + IntToStr(FXRefs.Items[I].Line()) + #10;
end;

end.
