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

  Port of lexer.cpp / lexer.hpp. The state machine is a direct
  translation; classification uses ASCII ranges, which matches the
  C++ isw* behaviour for SBCS input.
}

unit lexer;

interface

uses
  SysUtils, Generics.Collections, lexertags, ipfinput;

type
  TTokenType = (
    ttEnd, ttWhitespace, ttWord, ttEntity, ttPunctuation, ttCommand,
    ttTag, ttTagEnd, ttFlag, ttAttribute, ttErrorTag, ttErrorEntity);

  TCmdId = (cmdComment, cmdBreak, cmdCenter, cmdImbed, cmdNameit,
    cmdBad);

  TToken = record
    Kind: TTokenType;
    Text: string;
    Line: Int;
    Col: Int;
    TagId: TTagId;
    CmdId: TCmdId;
  end;

  TLexer = class
  private
    FInput: TIpfInput;
    // Saved parent inputs, bottom-first; FInput is the current
    // (top) input. Pushed by .im (PushImbed) and popped when the
    // current input reaches EOF, mirroring Compiler::_inFiles.
    FInputStack: TList<TIpfInput>;
    FBuffer: string;
    FCharNum: Int;
    FLineNum: Int;
    FTagCode: TTagId;
    FCmdCode: TCmdId;
    FInTag: Boolean;
    procedure GetTagId;
    procedure GetCmdId;
    procedure DropLastChar;
    // Lexes one token from the current input only; returns ttEnd
    // when that input is exhausted (without popping the stack).
    function NextTokenFromCurrent: TToken;
  public
    constructor Create(AInput: TIpfInput);
    // Push a new current input (e.g. an .im file); the previous
    // input is resumed when the new one reaches EOF.
    procedure PushInput(AInput: TIpfInput);
    function NextToken: TToken;
    function IsInTag: Boolean;
    // File name of the current (top-of-stack) input; '' for strings.
    function CurrentFileName: string;
  end;

implementation

function IsAlpha(B: Int32): Boolean;
begin
  Result := ((B >= Ord('a')) and (B <= Ord('z'))) or
            ((B >= Ord('A')) and (B <= Ord('Z')));
end;

function IsDigit(B: Int32): Boolean;
begin
  Result := (B >= Ord('0')) and (B <= Ord('9'));
end;

function IsAlnum(B: Int32): Boolean;
begin
  Result := IsAlpha(B) or IsDigit(B);
end;

function IsSpace(B: Int32): Boolean;
begin
  Result := (B = Ord(' ')) or (B = 9) or (B = 10) or (B = 12) or
            (B = 13) or (B = 11);
end;

function HasPrefix(const S, Prefix: string): Boolean;
begin
  Result := (Length(S) >= Length(Prefix)) and
            (Copy(S, 0, Length(Prefix)) = Prefix);
end;

function IsPunct(B: Int32): Boolean;
begin
  Result := ((B >= Ord('!')) and (B <= Ord('/'))) or
            ((B >= Ord(':')) and (B <= Ord('@'))) or
            ((B >= Ord('[')) and (B <= Ord('`'))) or
            ((B >= Ord('{')) and (B <= Ord('~')));
end;

constructor TLexer.Create(AInput: TIpfInput);
begin
  inherited Create();
  FInput := AInput;
  FInputStack := TList<TIpfInput>.Create();
  FBuffer := '';
  FCharNum := 0;
  FLineNum := 0;
  FTagCode := utBadTag;
  FCmdCode := cmdBad;
  FInTag := False;
end;

procedure TLexer.DropLastChar;
begin
  if Length(FBuffer) > 0 then
    FBuffer := Copy(FBuffer, 0, Length(FBuffer) - 1);
end;

procedure TLexer.GetTagId;
begin
  FTagCode := LookupTagId(FBuffer);
end;

procedure TLexer.GetCmdId;
var
  Cut: Int;
begin
  if HasPrefix(FBuffer, '.*') then
  begin
    FCmdCode := cmdComment;
    FBuffer := Copy(FBuffer, 2, Length(FBuffer) - 2);
  end
  else if HasPrefix(FBuffer, '.br') then
    FCmdCode := cmdBreak
  else if HasPrefix(FBuffer, '.ce') then
  begin
    FCmdCode := cmdCenter;
    FBuffer := Copy(FBuffer, 3, Length(FBuffer) - 3);
    Cut := 0;
    while (Cut < Length(FBuffer)) and (OrdAt(FBuffer, Cut) = Ord(' ')) do
      Inc(Cut);
    if Cut > 0 then
      FBuffer := Copy(FBuffer, Cut, Length(FBuffer) - Cut);
  end
  else if HasPrefix(FBuffer, '.im') then
  begin
    FCmdCode := cmdImbed;
    FBuffer := Copy(FBuffer, 3, Length(FBuffer) - 3);
    if Length(FBuffer) > 0 then
      FBuffer := Copy(FBuffer, 0, Length(FBuffer) - 1);
    Cut := 0;
    while (Cut < Length(FBuffer)) and (OrdAt(FBuffer, Cut) = Ord(' ')) do
      Inc(Cut);
    if Cut > 0 then
      FBuffer := Copy(FBuffer, Cut, Length(FBuffer) - Cut);
  end
  else if HasPrefix(FBuffer, '.nameit') then
  begin
    FCmdCode := cmdNameit;
    FBuffer := Copy(FBuffer, 7, Length(FBuffer) - 7);
    if Length(FBuffer) > 0 then
      FBuffer := Copy(FBuffer, 0, Length(FBuffer) - 1);
    Cut := 0;
    while (Cut < Length(FBuffer)) and (OrdAt(FBuffer, Cut) = Ord(' ')) do
      Inc(Cut);
    if Cut > 0 then
      FBuffer := Copy(FBuffer, Cut, Length(FBuffer) - Cut);
  end
  else
    FCmdCode := cmdBad;
end;

function TLexer.IsInTag(): Boolean;
begin
  Result := FInTag;
end;

function TLexer.CurrentFileName: string;
begin
  if FInput = nil then
    Result := ''
  else
    Result := FInput.FileName();
end;

procedure TLexer.PushInput(AInput: TIpfInput);
begin
  if FInput <> nil then
    FInputStack.Add(FInput);
  FInput := AInput;
end;

function TLexer.NextToken(): TToken;
begin
  Result := NextTokenFromCurrent();
  while (Result.Kind = ttEnd) and (FInputStack.Count > 0) do
  begin
    FInput := FInputStack.Items[FInputStack.Count - 1];
    FInputStack.Delete(FInputStack.Count - 1);
    // An input ending mid-tag is already malformed; do not carry
    // the in-tag state into the parent input.
    FInTag := False;
    Result := NextTokenFromCurrent();
  end;
end;

function TLexer.NextTokenFromCurrent(): TToken;
var
  Kind: TTokenType;
  Ch: Int32;
  Ch2: Int32;
  QuoteChar: Int32;
  InQuote: Boolean;
  Done: Boolean;
begin
  Kind := ttEnd;
  FBuffer := '';
  FTagCode := utBadTag;
  FCmdCode := cmdBad;
  if FInput <> nil then
  begin
    QuoteChar := 0;
    InQuote := False;
    FCharNum := FInput.CurrentCol();
    FLineNum := FInput.CurrentLine();
    Done := False;
    while not Done do
    begin
      Ch := FInput.Get();
      if Ch < 0 then
        Break;
      FBuffer := FBuffer + Chr(Ch);
      if FInTag then
      begin
        if Kind = ttEnd then
        begin
          if Ch = Ord('.') then
          begin
            Kind := ttTagEnd;
            FInTag := False;
            Done := True;
          end
          else if IsSpace(Ch) then
            DropLastChar()
          else if IsAlpha(Ch) then
          begin
            Kind := ttFlag;
            InQuote := False;
          end;
        end
        else
        begin
          if (not InQuote) and (Ch = Ord('.')) then
          begin
            FInput.Unget(Ch);
            DropLastChar();
            Done := True;
          end
          else if (not InQuote) and (Ch = Ord(':')) then
          begin
            Kind := ttErrorTag;
            Done := True;
          end
          else if Kind = ttFlag then
          begin
            if Ch = Ord('=') then
              Kind := ttAttribute
            else if IsSpace(Ch) then
            begin
              DropLastChar();
              Done := True;
            end;
          end
          else if Kind = ttAttribute then
          begin
            if (Ch = Ord('''')) or (Ch = Ord('"')) then
            begin
              if not InQuote then
              begin
                InQuote := True;
                QuoteChar := Ch;
              end
              else if Ch = QuoteChar then
                InQuote := False;
            end
            else if (not InQuote) and IsSpace(Ch) then
            begin
              DropLastChar();
              Done := True;
            end;
          end
          else if IsSpace(Ch) then
          begin
            DropLastChar();
            Done := True;
          end;
        end;
      end
      else
      begin
        if Kind = ttEnd then
        begin
          if IsSpace(Ch) then
          begin
            Kind := ttWhitespace;
            if Ch = 10 then
              Done := True;
          end
          else if Ch = Ord(':') then
          begin
            Ch2 := FInput.Get();
            if Ch2 >= 0 then FInput.Unget(Ch2);
            if IsAlpha(Ch2) then
            begin
              Kind := ttTag;
              FInTag := True;
            end
            else
            begin
              Kind := ttPunctuation;
              Done := True;
            end;
          end
          else if Ch = Ord('&') then
          begin
            Ch2 := FInput.Get();
            if Ch2 >= 0 then FInput.Unget(Ch2);
            if IsAlnum(Ch2) then
              Kind := ttEntity
            else
              Kind := ttWord;
          end
          else if Ch = Ord('.') then
          begin
            if FCharNum = 1 then
              Kind := ttCommand
            else
            begin
              Kind := ttPunctuation;
              Done := True;
            end;
          end
          else if IsPunct(Ch) then
          begin
            Kind := ttPunctuation;
            Done := True;
          end
          else
            Kind := ttWord;
        end
        else
        begin
          if Kind = ttCommand then
          begin
            if Ch = 10 then
              Done := True;
          end
          else if (Ch = Ord(':')) or (Ch = Ord('&')) then
          begin
            FInput.Unget(Ch);
            DropLastChar();
            if Kind = ttEntity then
              Kind := ttErrorEntity;
            Done := True;
          end
          else if Kind = ttEntity then
          begin
            if Ch = Ord('.') then
              Done := True
            else if not IsAlnum(Ch) then
            begin
              FInput.Unget(Ch);
              DropLastChar();
              Kind := ttErrorEntity;
              Done := True;
            end;
          end
          else if (Kind = ttWhitespace) and ((not IsSpace(Ch)) or (Ch = 10)) then
          begin
            FInput.Unget(Ch);
            DropLastChar();
            Done := True;
          end
          else if (Kind = ttWord) and (IsSpace(Ch) or IsPunct(Ch)) then
          begin
            FInput.Unget(Ch);
            DropLastChar();
            Done := True;
          end;
        end;
      end;
    end;
    if Kind = ttTag then
      GetTagId()
    else if Kind = ttCommand then
      GetCmdId();
  end;
  Result.Kind := Kind;
  Result.Text := FBuffer;
  Result.Line := FLineNum;
  Result.Col := FCharNum;
  Result.TagId := FTagCode;
  Result.CmdId := FCmdCode;
end;

end.
