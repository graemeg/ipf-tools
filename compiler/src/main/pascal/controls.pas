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

  Port of ctrlbtn.hpp/cpp, ctrlgrp.hpp/cpp and controls.hpp/cpp:
  the :pbutton/:ctrl definitions collected by :ctrldef and written
  as the controls section of the .hlp file.
}

unit controls;

interface

uses
  SysUtils, Generics.Collections, outbuffer, codepage;

type
  // One :pbutton definition. Written as a type word (1), the
  // message number, a length byte and the button text.
  TControlButton = class
  private
    FId: string;
    FRes: UInt16;
    FText: string;
    FIndex: UInt16;
    FConverter: TCodePage;
    function ConvertText(const S: string): string;
  public
    constructor Create(const AId: string; ARes: UInt16;
      const AText: string);
    function Id: string;
    function Index: UInt16;
    procedure SetIndex(AIndex: UInt16);
    procedure SetConverter(AConverter: TCodePage);
    function Write(AOut: TOutBuffer): UInt32;
  end;

  // One :ctrl group: an id plus the indexes of its buttons
  // (predefined buttons are 0..6, custom buttons start at 7).
  TControlGroup = class
  private
    FId: string;
    FIndex: UInt16;
    FButtonIndexes: TList<UInt16>;
  public
    constructor Create(const AId: string);
    function Id: string;
    function Index: UInt16;
    procedure SetIndex(AIndex: UInt16);
    procedure AddButtonIndex(AIndex: UInt16);
    function Write(AOut: TOutBuffer): UInt32;
  end;

  // All buttons and groups, in definition order.
  TControls = class
  private
    FButtons: TList<TControlButton>;
    FGroups: TList<TControlGroup>;
    FBytes: UInt32;
    FCoverGroup: UInt16;
    FConverter: TCodePage;
  public
    constructor Create;
    procedure SetConverter(AConverter: TCodePage);
    procedure AddButton(ABtn: TControlButton);
    procedure AddGroup(AGrp: TControlGroup);
    function GetButtonById(const AId: string): TControlButton;
    function GetGroupById(const AId: string): TControlGroup;
    procedure SetCover(ACover: UInt16);
    function ButtonCount: Int;
    function GroupCount: Int;
    function CoverGroup: UInt16;
    function Length: UInt32;
    function Write(AOut: TOutBuffer): UInt32;
  end;

implementation

constructor TControlButton.Create(const AId: string; ARes: UInt16;
  const AText: string);
begin
  inherited Create();
  FId := AId;
  FRes := ARes;
  FText := AText;
  FIndex := 0;
end;

function TControlButton.Id: string;
begin
  Result := FId;
end;

function TControlButton.Index: UInt16;
begin
  Result := FIndex;
end;

procedure TControlButton.SetIndex(AIndex: UInt16);
begin
  FIndex := AIndex;
end;

procedure TControlButton.SetConverter(AConverter: TCodePage);
begin
  FConverter := AConverter;
end;

function TControlButton.ConvertText(const S: string): string;
begin
  if FConverter <> nil then
    Result := FConverter.Convert(S)
  else
    Result := S;
end;

function TControlButton.Write(AOut: TOutBuffer): UInt32;
var
  Text: string;
begin
  Text := ConvertText(FText);
  if FConverter <> nil then
    Text := FConverter.TruncateEncoded(Text, 255)
  else if Length(Text) > 255 then
    Text := Copy(Text, 0, 255);
  AOut.PutWord(1);
  AOut.PutWord(FRes);
  AOut.PutByte(Byte(Length(Text)));
  AOut.PutString(Text);
  Result := UInt32(5 + Length(Text));
end;

constructor TControlGroup.Create(const AId: string);
begin
  inherited Create();
  FId := AId;
  FIndex := 0;
  FButtonIndexes := TList<UInt16>.Create();
end;

function TControlGroup.Id: string;
begin
  Result := FId;
end;

function TControlGroup.Index: UInt16;
begin
  Result := FIndex;
end;

procedure TControlGroup.SetIndex(AIndex: UInt16);
begin
  FIndex := AIndex;
end;

procedure TControlGroup.AddButtonIndex(AIndex: UInt16);
begin
  FButtonIndexes.Add(AIndex);
end;

function TControlGroup.Write(AOut: TOutBuffer): UInt32;
var
  I: Int;
begin
  AOut.PutWord(UInt16(FButtonIndexes.Count));
  for I := 0 to FButtonIndexes.Count - 1 do
    AOut.PutWord(FButtonIndexes.Items[I]);
  Result := UInt32(2 + 2 * FButtonIndexes.Count);
end;

constructor TControls.Create;
begin
  inherited Create();
  FButtons := TList<TControlButton>.Create();
  FGroups := TList<TControlGroup>.Create();
  FBytes := 8;
  FCoverGroup := 0;
end;

procedure TControls.AddButton(ABtn: TControlButton);
begin
  ABtn.SetIndex(UInt16(FButtons.Count + 7));
  FButtons.Add(ABtn);
end;

procedure TControls.AddGroup(AGrp: TControlGroup);
begin
  FGroups.Add(AGrp);
  AGrp.SetIndex(UInt16(FGroups.Count));
end;

function TControls.GetButtonById(const AId: string): TControlButton;
var
  I: Int;
begin
  for I := 0 to FButtons.Count - 1 do
    if FButtons.Items[I].Id() = AId then
      Exit(FButtons.Items[I]);
  Result := nil;
end;

function TControls.GetGroupById(const AId: string): TControlGroup;
var
  I: Int;
begin
  for I := 0 to FGroups.Count - 1 do
    if FGroups.Items[I].Id() = AId then
      Exit(FGroups.Items[I]);
  Result := nil;
end;

procedure TControls.SetConverter(AConverter: TCodePage);
begin
  FConverter := AConverter;
end;

procedure TControls.SetCover(ACover: UInt16);
begin
  FCoverGroup := ACover;
end;

function TControls.ButtonCount: Int;
begin
  Result := FButtons.Count;
end;

function TControls.GroupCount: Int;
begin
  Result := FGroups.Count;
end;

function TControls.CoverGroup: UInt16;
begin
  Result := FCoverGroup;
end;

function TControls.Length: UInt32;
begin
  Result := FBytes;
end;

function TControls.Write(AOut: TOutBuffer): UInt32;
var
  I: Int;
  Start: Int;
begin
  Start := AOut.Position();
  AOut.PutWord(UInt16(FButtons.Count));
  AOut.PutWord(UInt16(FGroups.Count));
  AOut.PutWord(FCoverGroup);
  AOut.PutWord(0);
  for I := 0 to FButtons.Count - 1 do
  begin
    FButtons.Items[I].SetConverter(FConverter);
    FBytes := FBytes + FButtons.Items[I].Write(AOut);
  end;
  for I := 0 to FGroups.Count - 1 do
    FBytes := FBytes + FGroups.Items[I].Write(AOut);
  Result := UInt32(Start);
end;

end.
