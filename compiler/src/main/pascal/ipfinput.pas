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

  Input abstraction for the lexer, mirroring the C++ IpfData interface
  (get / unget / currentLine / currentCol). Bytes are returned as Int32
  values 0..255, or -1 at end of input. Line and column are 1-based and
  describe the next byte to be read.
}

unit ipfinput;

interface

uses
  SysUtils, Streams, codepage;

type
  TIpfInput = class
  protected
    // Source file path for file-backed inputs ('' for strings);
    // recorded on elements for the -x cross-reference listing.
    FFileName: string;
  public
    { Next byte, or -1 at end of input. }
    function Get: Int32; virtual; abstract;
    { Push back the byte most recently returned by Get. Only one byte
      of pushback is supported, matching the C++ lexer. }
    procedure Unget(AByte: Int32); virtual; abstract;
    function CurrentLine: Int; virtual; abstract;
    function CurrentCol: Int; virtual; abstract;
    function FileName: string;
  end;

  { TIpfInput over an in-memory string. AData is already Unicode
    (UTF-8); use CreateDecoded for raw codepage bytes read from a
    file, mirroring IpfFile's MBCS->Unicode read in the C++. }
  TStringInput = class(TIpfInput)
  private
    FData: string;
    FPos: Int;
    FLine: Int;
    FCol: Int;
    FLastLine: Int;
    FLastCol: Int;
  public
    constructor Create(const AData: string);
    // Decodes AData from AConverter's codepage into Unicode first;
    // a nil converter leaves the bytes untouched.
    constructor CreateDecoded(const AData: string;
      AConverter: TCodePage);
    function Get: Int32; override;
    procedure Unget(AByte: Int32); override;
    function CurrentLine: Int; override;
    function CurrentCol: Int; override;
  end;

  { TIpfInput over a file, read fully into memory at creation.
    Raises when the file cannot be opened. }
  TFileInput = class(TStringInput)
  public
    constructor Create(const APath: string);
    constructor CreateDecoded(const APath: string;
      AConverter: TCodePage);
    // Takes already-decoded text (TDocument.DecodeInput has done
    // the BOM/UTF-8 handling) and records the source file name.
    constructor CreateFromText(const APath, AText: string);
  end;

implementation

function TIpfInput.FileName: string;
begin
  Result := FFileName;
end;

constructor TFileInput.Create(const APath: string);
var
  Reader: TStreamReader;
begin
  Reader := TStreamReader.Create(TFileInputStream.Create(APath));
  try
    inherited Create(Reader.ReadAll());
    FFileName := APath;
  finally
    Reader.Free();
  end;
end;

constructor TFileInput.CreateDecoded(const APath: string;
  AConverter: TCodePage);
var
  Reader: TStreamReader;
begin
  Reader := TStreamReader.Create(TFileInputStream.Create(APath));
  try
    inherited CreateDecoded(Reader.ReadAll(), AConverter);
    FFileName := APath;
  finally
    Reader.Free();
  end;
end;

constructor TFileInput.CreateFromText(const APath, AText: string);
begin
  inherited Create(AText);
  FFileName := APath;
end;

constructor TStringInput.CreateDecoded(const AData: string;
  AConverter: TCodePage);
begin
  inherited Create();
  if AConverter <> nil then
    FData := AConverter.Decode(AData)
  else
    FData := AData;
  FPos := 0;
  FLine := 1;
  FCol := 1;
  FLastLine := 1;
  FLastCol := 1;
end;

constructor TStringInput.Create(const AData: string);
begin
  inherited Create();
  FData := AData;
  FPos := 0;
  FLine := 1;
  FCol := 1;
  FLastLine := 1;
  FLastCol := 1;
end;

function TStringInput.Get: Int32;
var
  B: Int;
begin
  if FPos >= Length(FData) then
  begin
    Result := -1;
    Exit;
  end;
  FLastLine := FLine;
  FLastCol := FCol;
  B := OrdAt(FData, FPos);
  Inc(FPos);
  if B = 10 then
  begin
    Inc(FLine);
    FCol := 1;
  end
  else
    Inc(FCol);
  Result := B;
end;

procedure TStringInput.Unget(AByte: Int32);
begin
  Dec(FPos);
  FLine := FLastLine;
  FCol := FLastCol;
end;

function TStringInput.CurrentLine: Int;
begin
  Result := FLine;
end;

function TStringInput.CurrentCol: Int;
begin
  Result := FCol;
end;

end.
