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

  Command-line front end, mirroring compiler.cpp / main.cpp: option
  parsing, default output naming, and the parse/build/write pipeline.
  The -i (INF) switch is propagated to the document via
  SetInfMode before parsing; -s disables full-text search.
}

unit compiler;

interface

uses
  SysUtils, Generics.Collections, Streams, document, outbuffer, util;

type
  TOutputType = (HLP, INF);

  TCompiler = class
  private
    FInputFile: string;
    FOutputFile: string;
    FWarningLevel: Int;
    FOutputType: TOutputType;
    FLocalization: string;
    FPrintBanner: Boolean;
    FSearch: Boolean;
    FXRef: Boolean;
    // v3 UTF-8 output (the -u switch).
    FUnicode: Boolean;
    FInfoMessage: string;
    // Loads localization from the INFWRIGHT environment directory.
    procedure LoadLocalization(ADoc: TDocument);
    // Writes the -x summary log beside AOutputFile (extension
    // replaced by .log), headed 'Summary for <output>'.
    procedure WriteXRefLog(const AOutputFile: string;
      const ASummary: string);
  public
    constructor Create;
    // Parses argv-style arguments (without the program name).
    // Returns 0 on success, 1 for a usage error, 2 when an info
    // request (-w?, -l?, -c?, -d?) was made.
    function ParseCommandLine(const AArgs: TList<string>): Int;
    // Input name with its last extension replaced by .hlp or .inf.
    static function DefaultOutputFile(const AInput: string;
      AOutputType: TOutputType): string;
    // Whether the INFWRIGHT environment variable is set and non-empty.
    static function InfwrightEnvironmentSet: Boolean;
    // Reads the input file, parses, builds and writes the output.
    // Returns 0 on success, 1 on failure.
    function Compile: Int;
    function InputFile: string;
    function OutputFile: string;
    function WarningLevel: Int;
    function OutputType: TOutputType;
    function Localization: string;
    function Banner: Boolean;
    function Searchable: Boolean;
    function XRef: Boolean;
    function Unicode: Boolean;
    // 'en_US' -> 'en_US.UTF-8'; names already ending in '.UTF-8'
    // are unchanged (the -u locale resolution).
    static function UnicodeLocale(const ALoc: string): string;
    function InfoMessage: string;
    procedure PrintBanner;
    procedure PrintUsage;
    // Loads localization from an explicit directory (the INFWRIGHT
    // directory in practice): when nlsconf.txt is present it
    // selects converter/country/code page and the .nls + entity
    // files via TNls.SetLocalization (CountryDef::nlsConfig);
    // otherwise falls back to <loc>.nls + entity.txt directly.
    procedure LoadLocalizationAt(ADoc: TDocument; const ABase: string);
  end;

implementation

constructor TCompiler.Create;
begin
  inherited Create();
  FInputFile := '';
  FOutputFile := '';
  FWarningLevel := 3;
  FOutputType := HLP;
  FLocalization := 'en_US';
  FPrintBanner := True;
  FSearch := True;
  FXRef := False;
  FUnicode := False;
  FInfoMessage := '';
end;

function TCompiler.InputFile: string;
begin
  Result := FInputFile;
end;

function TCompiler.OutputFile: string;
begin
  Result := FOutputFile;
end;

function TCompiler.WarningLevel: Int;
begin
  Result := FWarningLevel;
end;

function TCompiler.OutputType: TOutputType;
begin
  Result := FOutputType;
end;

function TCompiler.Localization: string;
begin
  Result := FLocalization;
end;

function TCompiler.Banner: Boolean;
begin
  Result := FPrintBanner;
end;

function TCompiler.Searchable: Boolean;
begin
  Result := FSearch;
end;

function TCompiler.XRef: Boolean;
begin
  Result := FXRef;
end;

function TCompiler.Unicode: Boolean;
begin
  Result := FUnicode;
end;

static function TCompiler.UnicodeLocale(const ALoc: string): string;
const
  Suffix = '.UTF-8';
begin
  if (Length(ALoc) >= Length(Suffix)) and
     (Copy(ALoc, Length(ALoc) - Length(Suffix), Length(Suffix)) = Suffix) then
    Result := ALoc
  else
    Result := ALoc + Suffix;
end;

function TCompiler.InfoMessage: string;
begin
  Result := FInfoMessage;
end;

static function TCompiler.DefaultOutputFile(const AInput: string;
  AOutputType: TOutputType): string;
var
  Dot: Int;
  I: Int;
begin
  Dot := -1;
  for I := Length(AInput) - 1 downto 0 do
    if OrdAt(AInput, I) = Ord('.') then
    begin
      Dot := I;
      Break;
    end;
  if Dot >= 0 then
    Result := Copy(AInput, 0, Dot)
  else
    Result := AInput;
  if AOutputType = INF then
    Result := Result + '.inf'
  else
    Result := Result + '.hlp';
end;

static function TCompiler.InfwrightEnvironmentSet: Boolean;
begin
  Result := GetEnvWithLegacy('INFWRIGHT', 'WIPFC') <> '';
end;

function TCompiler.ParseCommandLine(const AArgs: TList<string>): Int;
var
  I: Int;
  Arg: string;
  Switch: Byte;
  Number: UInt32;
  InputSeen: Boolean;
  OutputSeen: Boolean;
begin
  Result := 1;
  if AArgs.Count = 0 then
    Exit;
  InputSeen := False;
  OutputSeen := False;
  I := 0;
  while I < AArgs.Count do
  begin
    Arg := AArgs.Items[I];
    if (Length(Arg) >= 2) and
       ((OrdAt(Arg, 0) = Ord('-')) or (OrdAt(Arg, 0) = Ord('/'))) then
    begin
      Switch := Byte(OrdAt(Arg, 1));
      case Switch of
        Ord('C'), Ord('c'), Ord('d'):
          begin
            WriteLn('Country code and code page selection are not supported.');
            WriteLn('Use the ''l'' option to select a localization file instead.');
            if (Length(Arg) >= 3) and (OrdAt(Arg, 2) = Ord('?')) then
            begin
              FInfoMessage := 'Country and code page selection are not supported.';
              Result := 2;
            end;
          end;
        Ord('I'), Ord('i'):
          FOutputType := INF;
        Ord('U'), Ord('u'):
          begin
            if (Length(Arg) >= 3) and (OrdAt(Arg, 2) = Ord('?')) then
            begin
              FInfoMessage := '-u generates v3 output: UTF-8 text, version 3.0,' +
                #10 + 'and PNG/WebP artwork.' +
                #10 + 'Requires a UTF-8 locale (xx_YY.UTF-8 in nlsconf.txt,' +
                #10 + 'or xx_YY.UTF-8.nls with enti0000.txt).';
              Result := 2;
            end
            else
              FUnicode := True;
          end;
        Ord('L'), Ord('l'):
          begin
            if (Length(Arg) >= 3) and (OrdAt(Arg, 2) = Ord('?')) then
            begin
              FInfoMessage := 'xx_YY is the root name of a localization file' +
                #10 + 'with the full name xx_YY.nls. See en_US.nls for an example.';
              Result := 2;
            end
            else if I + 1 >= AArgs.Count then
              Exit(1)
            else
            begin
              Inc(I);
              FLocalization := AArgs.Items[I];
            end;
          end;
        Ord('O'), Ord('o'):
          begin
            if I + 1 >= AArgs.Count then
              Exit(1);
            Inc(I);
            FOutputFile := AArgs.Items[I];
            OutputSeen := True;
          end;
        Ord('Q'), Ord('q'):
          FPrintBanner := False;
        Ord('S'), Ord('s'):
          FSearch := False;
        Ord('W'), Ord('w'):
          begin
            if (Length(Arg) >= 3) and (OrdAt(Arg, 2) = Ord('?')) then
            begin
              FInfoMessage := '-wN where N is one of 1, 2, or 3';
              Result := 2;
            end
            else if ParseUInt(Copy(Arg, 2, Length(Arg) - 2), Number) then
              FWarningLevel := Int(Number)
            else
              FWarningLevel := 3;
          end;
        Ord('X'), Ord('x'):
          FXRef := True;
      else
        Exit(1);
      end;
    end
    else if not InputSeen then
    begin
      FInputFile := Arg;
      InputSeen := True;
    end
    else
      WriteLn('Warning: extra filename ''' + Arg + ''' will be ignored');
    Inc(I);
  end;
  if not InputSeen then
  begin
    WriteLn('Fatal Error: You must specify an input file');
    Exit(1);
  end;
  if not OutputSeen then
    FOutputFile := DefaultOutputFile(FInputFile, FOutputType);
  if Result <> 2 then
    Result := 0;
end;

procedure TCompiler.LoadLocalization(ADoc: TDocument);
begin
  LoadLocalizationAt(ADoc, GetEnvWithLegacy('INFWRIGHT', 'WIPFC'));
end;

procedure TCompiler.WriteXRefLog(const AOutputFile: string;
  const ASummary: string);
var
  LogPath: string;
  Dot: Int;
  I: Int;
  FileOut: TFileOutputStream;
  Content: string;
begin
  Dot := -1;
  for I := Length(AOutputFile) - 1 downto 0 do
    if OrdAt(AOutputFile, I) = Ord('.') then
    begin
      Dot := I;
      Break;
    end;
  if Dot >= 0 then
    LogPath := Copy(AOutputFile, 0, Dot) + '.log'
  else
    LogPath := AOutputFile + '.log';
  Content := 'Summary for ' + AOutputFile + #10#10 + ASummary;
  FileOut := TFileOutputStream.Create(LogPath, fmCreate);
  try
    FileOut.Write(Pointer(Content), Length(Content));
    FileOut.Flush();
  finally
    FileOut.Free();
  end;
end;

procedure TCompiler.LoadLocalizationAt(ADoc: TDocument;
  const ABase: string);
var
  Base: string;
  Loc: string;
  Path: string;
begin
  if ABase = '' then
    Exit;
  Base := ABase;
  if OrdAt(Base, Length(Base) - 1) <> Ord('/') then
    Base := Base + '/';
  Loc := FLocalization;
  if FUnicode then
    Loc := UnicodeLocale(Loc);
  if FileExists(Base + 'nlsconf.txt') then
  begin
    // As in Nls::setLocalization, the config file drives the
    // converter, country, code page and resource file names.
    ADoc.NlsTable().SetLocalization(Loc, Copy(Base, 0,
      Length(Base) - 1));
    Exit;
  end;
  Path := Base + Loc + '.nls';
  if FileExists(Path) then
    ADoc.NlsTable().LoadNlsFile(Path);
  if FUnicode then
    Path := Base + 'enti0000.txt'
  else
    Path := Base + 'entity.txt';
  if FileExists(Path) then
    ADoc.NlsTable().LoadEntityFile(Path);
end;

function TCompiler.Compile: Int;
var
  Doc: TDocument;
  Reader: TStreamReader;
  Buf: TOutBuffer;
  I: Int;
begin
  Result := 1;
  if FInputFile = '' then
    Exit;
  try
    Reader := TStreamReader.Create(TFileInputStream.Create(FInputFile));
    try
      Doc := TDocument.Create();
      Doc.SetSearchable(FSearch);
      Doc.SetInfMode(FOutputType = INF);
      Doc.SetUnicodeMode(FUnicode);
      Doc.SetWarningLevel(FWarningLevel);
      LoadLocalization(Doc);
      // Input files are stored in the locale codepage; decode to
      // Unicode before parsing, as IpfFile does in the C++.
      Doc.ParseString(Doc.DecodeInput(FInputFile, Reader.ReadAll()));
    finally
      Reader.Free();
    end;
    Doc.Build();
    Buf := TOutBuffer.Create();
    Doc.Write(Buf);
    Buf.SaveToFile(FOutputFile);
    if FXRef then
      WriteXRefLog(FOutputFile, Doc.Summary());
    // Errors were gated/formatted at record time (Compiler::
    // printError); print them now and fail on fatal codes.
    for I := 0 to Doc.ErrorCount() - 1 do
      WriteLn(Doc.ErrorAt(I));
    if Doc.HasFatalError() then
      Result := 1
    else
      Result := 0;
  except
    on E: Exception do
      WriteLn('Fatal Error: ' + E.Message);
  end;
end;

procedure TCompiler.PrintBanner;
begin
  WriteLn('infwright INF/HLP Help Compiler');
  WriteLn('Based on Open Watcom wipfc. Portions Copyright (c) 2009-2026 The Open Watcom Contributors.');
  WriteLn('Source code is available under the Sybase Open Watcom Public License.');
  WriteLn('See https://github.com/graemeg/ipf-tools for details.');
end;

procedure TCompiler.PrintUsage;
begin
  PrintBanner();
  WriteLn('Usage:');
  WriteLn('infwright [-switches] [-options] infile [outfile]');
  WriteLn();
  WriteLn('Switches');
  WriteLn('-i  generate outfile.inf instead of outfile.hlp');
  WriteLn('-u  generate v3 output (UTF-8 text, PNG/WebP images)');
  WriteLn('-s  do not generate full text search tables');
  WriteLn('-x  generate and display cross-reference list');
  WriteLn();
  WriteLn('Options');
  WriteLn('-l xx_YY localization code (default: en_US)');
  WriteLn('-o name  set the output file path, name and extension');
  WriteLn('-q       operate quietly');
  WriteLn('-wn      1 digit warning level  (default: 3)');
  WriteLn('-X?      display help on option X');
end;

end.
