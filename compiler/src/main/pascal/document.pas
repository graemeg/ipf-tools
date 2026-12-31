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

  Port of document.cpp / document.hpp, milestone 4a: top-level
  parsing only. TDocument owns the lexer, the global dictionary,
  the NLS table, the page list and the error list, and implements
  IParseContext (elements.pas) so element classes can parse
  without a circular unit reference. Build (cell encoding) and
  Write (IPF file output) arrive in milestone 4b.

  Only :userdoc, :title, :h1..:h6, :fn and :euserdoc are
  dispatched at the top level; other known tags are reported as
  errors and their attributes skipped.
}

unit document;

interface

uses
  SysUtils, Generics.Collections, Streams, lexer, lexertags, ipfinput,
  elements, gdict, nls, util, ipfheader, outbuffer, cell, fonts, index,
  controls, strings, gnames, extfiles, bitmap, images, xref, errors;

type
  TDocument = class(TObject, IParseContext)
  private
    FLexer: TLexer;
    FDict: TGlobalDictionary;
    FExtFiles: TExternalFiles;
    FNls: TNls;
    FPages: TList<TPage>;
    FErrors: TList<string>;
    // Parallel to FErrors: Ord(TErrCode) for coded errors,
    // -1 for legacy free-form RecordError messages.
    FErrorCodes: TList<Int32>;
    FWarningLevel: Int;
    FHideActive: Boolean;
    FNameits: TDictionary<string, string>;
    FTitle: string;
    FTitleSource: string;
    FTitleLine: Int;
    FTitleCol: Int;
    FHeaderCutOff: Int;
    FHeader: TIpfHeader;
    FExtHeader: TIpfExtHeader;
    FCells: TList<TCell>;
    FResMap: TDictionary<UInt16, Int>;
    FNameMap: TDictionary<string, Int>;
    // -x cross-reference definitions, parallel to the maps above
    // (Document::_resMap / _nameMap hold TocRefs in the C++).
    FResRefs: TDictionary<UInt16, TTocRef>;
    FNameRefs: TDictionary<string, TTocRef>;
    FBuilt: Boolean;
    FFonts: TFontCollection;
    FIndexList: TList<TI1>;
    FIcmdList: TList<TICmd>;
    FI2List: TList<TI2>;
    FIndexById: TDictionary<string, TI1>;
    FSynonyms: TDictionary<string, TSynonym>;
    FCtrlDefs: TList<TCtrlDef>;
    FDocProfs: TList<TDocProf>;
    FControls: TControls;
    FStrings: TStringTable;
    FGNames: TGNames;
    // .im search prefixes, separator-terminated, '' (bare name)
    // first; built from INFWRIGHT_IMBED in Create, mirroring
    // Document's _ipfcimbed_paths.
    FImbedPaths: TList<string>;
    // :artwork search prefixes, same format, from INFWRIGHT_ARTWORK.
    FArtworkPaths: TList<string>;
    // :hpN/:ehpN nesting stack (Hpn::_levelStack in the C++).
    FLevelStack: TList<Int>;
    // Registered :artwork names, sorted (std::map order in the
    // C++ original); FBitmapOffsets maps each to its offset
    // within FBitmapBlob, FBitmapBlob holding the converted
    // images in that order (built by MakeBitmaps in Build).
    FBitmapNames: TList<string>;
    FBitmapOffsets: TDictionary<string, UInt32>;
    FBitmapBlob: string;
    // Generate the full-text-search table (default, as in the C++
    // original; -s turns it off).
    FSearchable: Boolean;
    FBigFts: Boolean;
    // INF-style output (the -i switch): header flag 0x01, no name
    // map, and ids/names are not interned (Document::isInf).
    FIsInf: Boolean;
    // v3 UTF-8 output (the -u switch): header version 3.0 and the
    // identity UTF-8 converter in the NLS table.
    FIsUnicode: Boolean;
    // Total size written by WriteChildWindows (child-pages table).
    FChildPagesSize: UInt32;
    procedure RebuildSearchPaths(AList: TList<string>;
      const AEnvValue: string);
    procedure RebuildImbedPaths(const AEnvValue: string);
    procedure RebuildArtworkPaths(const AEnvValue: string);
    // Converts every registered :artwork file through INFWRIGHT_ARTWORK
    // into FBitmapBlob (Document::makeBitmaps); runs in Build
    // before pages are linearized, so cell encoding can resolve
    // BitmapOffset. Failures record errors, offsets stay 0.
    procedure MakeBitmaps;
    // Appends FBitmapBlob to AOut, returning its start offset
    // (Document::writeBitmaps); 0 when there are no bitmaps.
    function WriteBitmaps(AOut: TOutBuffer): UInt32;
    // Consumes attribute/flag tokens up to and including ttTagEnd
    // for a tag whose opening token has already been consumed.
    // Returns the next token. Attributes are not interpreted.
    function SkipTagAttributes: TToken;
    // Parses a :title tag (opening token already consumed) and
    // returns the first token after the title line.
    function ParseTitle: TToken;
    // Fills a page's TOC flags/title and registers its res/id/name.
    procedure BuildPageTOC(APage: TPage; APageIndex: Int);
    procedure RegisterNameOrId(const AKey: string; APageIndex: Int;
      AElement: TElement);
    procedure ClearXRefs;
    function HasNestedHeading(AElement: TElement): Boolean;
    // Write helpers, mirroring Document::write* in the C++ original.
    function WriteResMap(AOut: TOutBuffer): UInt32;
    function WriteNameMap(AOut: TOutBuffer): UInt32;
    function WriteTOCs(AOut: TOutBuffer; ATocOffsets: TList<UInt32>): UInt32;
    function WriteTOCOffsets(AOut: TOutBuffer;
      ATocOffsets: TList<UInt32>): UInt32;
    function WriteCellOffsets(AOut: TOutBuffer;
      ACellOffsets: TList<UInt32>): UInt32;
    function WriteChildWindows(AOut: TOutBuffer): UInt32;
    procedure WriteSynonyms(AOut: TOutBuffer);
    function WriteIndex(AOut: TOutBuffer): UInt32;
    function WriteICmd(AOut: TOutBuffer): UInt32;
    // Attaches one :i2 to its :i1 by refid= (empty/unknown refids
    // error and attach nothing).
    procedure AttachI2(AItem: TI2);
  public
    constructor Create;
    // Parse IPF source from a string, building the page DOM.
    // Raises Exception when :userdoc. is missing or input ends
    // before :euserdoc.
    procedure ParseString(const ASource: string);
    // Decodes raw input bytes for AFileName into Unicode: strips a
    // leading BOM, sanitises invalid UTF-8 (recording ERR2_BADUTF8
    // with the line of the first bad byte) when the converter is
    // UTF-8, otherwise decodes through the converter.
    function DecodeInput(const AFileName, ABytes: string): string;
    // Linearizes pages, builds local dictionaries and encodes cells.
    procedure Build;
    // Writes the .hlp file image into AOut (header rewritten last).
    // Requires Build first.
    procedure Write(AOut: TOutBuffer);
    // -x summary report (Document::summary): counts followed by the
    // identifier cross-reference listing. Requires Build first.
    function Summary: string;
    // Enables/disables full-text-search table generation.
    procedure SetSearchable(AValue: Boolean);
    // Selects INF-style output (header flag 0x01, no name map);
    // set from the -i switch before parsing.
    procedure SetInfMode(AValue: Boolean);
    // True when compiling an INF-style file.
    function IsInf: Boolean;
    // Selects v3 UTF-8 output (header version 3.0); set from the
    // -u switch before localization is loaded.
    procedure SetUnicodeMode(AValue: Boolean);
    // True when compiling v3 UTF-8 output.
    function IsUnicode: Boolean;
    // Length of S in output (encoded) bytes via the locale
    // converter (IParseContext.EncodedLength).
    function EncodedLength(const S: string): Int;
    function PageCount: Int;
    function PageAt(AIndex: Int): TPage;
    function ErrorCount: Int;
    function ErrorAt(AIndex: Int): string;
    // True when any recorded error is a fatal (ERR_LAST or lower)
    // code; legacy free-form errors do not count as fatal.
    function HasFatalError: Boolean;
    // -w warning level (0..3); coded errors are gated on it.
    procedure SetWarningLevel(AValue: Int);
    function WarningLevel: Int;
    function Dict: TGlobalDictionary;
    function Title: string;
    function NlsTable: TNls;
    function Header: TIpfHeader;
    function ExtHeader: TIpfExtHeader;
    function FontCount: Int;
    // Number of index entries (primaries + secondaries) / :icmds.
    function IndexCount: Int;
    function IcmdCount: Int;
    function SynonymCount: Int;
    function GNameCount: Int;
    function ButtonCount: Int;
    function GroupCount: Int;
    function CoverGroup: UInt16;
    function CellCount: Int;
    function CellAt(AIndex: Int): TCell;
    // IParseContext implementation.
    function NextToken: TToken;
    function SourceFileName: string;
    // Records a coded error at AElement's source position,
    // gated/formatted like Compiler::printError.
    procedure RecordCodedError(ACode: TErrCode; AElement: TElement;
      const AInfo: string);
    procedure RecordCodedErrorAt(ACode: TErrCode; const AFile: string;
      ALine: Int; ACol: Int; const AInfo: string);
    procedure AddXRefByRes(ARes: UInt16; const AFile: string; ALine: Int);
    procedure AddXRefByKey(const AKey: string; const AFile: string;
      ALine: Int);
    procedure RecordError(const AMessage: string);
    procedure AddToDict(const AText: string);
    function NameitLookup(const AKey: string; var AExpansion: string): Boolean;
    function EntityChar(const AKey: string; var AChar: string): Boolean;
    function HeaderCutOff: Int;
    procedure SetHeaderCutOff(AValue: Int);
    procedure DefineNameit(const ACommandText: string);
    function GlobalIndex(const AText: string): UInt16;
    procedure MarkWordPage(AIndex: UInt16; APage: Int);
    function AddExtFile(const AName: string): Boolean;
    function ExtFileIndex(const AName: string): Byte;
    function TocIndexByRes(ARes: UInt16): Int;
    function HpnPeek: Int;
    procedure HpnPush(ALevel: Int);
    function HpnPop: Int;
    procedure AddBitmap(const AName: string);
    function BitmapOffset(const AName: string): UInt32;
    procedure PushImbed(const AFileName: string);
    procedure PushLinkFile(const AFileName: string);
    procedure PushExpansion(const AExpansion: string);
    // Replaces the .im search paths with the ':'/';' separated
    // list in AEnvValue (the INFWRIGHT_IMBED format).
    procedure SetImbedSearchPaths(const AEnvValue: string);
    // Replaces the :artwork search paths with the ':'/';'
    // separated list in AEnvValue (the INFWRIGHT_ARTWORK format).
    procedure SetArtworkSearchPaths(const AEnvValue: string);
    function TocIndexById(const AKey: string): Int;
    function CreateCell: TCell;
    function OLChars: string;
    function OlClose(ALevel: Int): string;
    function UlBullet(ALevel: Int): string;
    function HideActive: Boolean;
    procedure SetHideActive(AValue: Boolean);
    function AddFont(const AFaceName: string; AHeight, AWidth,
      ACodePage: UInt16): Byte;
    procedure AddIndex(AItem: TElement);
    procedure AddICmd(AItem: TElement);
    procedure AddI2(AItem: TElement);
    procedure RegisterIndexId(const AKey: string; AItem: TElement);
    procedure AddSynonym(const AKey: string; AWords: TList<string>);
    function NoteText: string;
    function WarningText: string;
    function CautionText: string;
    function ReferenceText: string;
  end;

implementation

constructor TDocument.Create;
begin
  inherited Create();
  FDict := TGlobalDictionary.Create();
  FExtFiles := TExternalFiles.Create();
  FNls := TNls.Create();
  FPages := TList<TPage>.Create();
  FErrors := TList<string>.Create();
  FErrorCodes := TList<Int32>.Create();
  FWarningLevel := 3;
  FNameits := TDictionary<string, string>.Create();
  FTitle := '';
  FHeaderCutOff := 3;
  FSearchable := True;
  FBigFts := False;
  FIsInf := False;
  FHeader := TIpfHeader.Create();
  FExtHeader := TIpfExtHeader.Create();
  FCells := TList<TCell>.Create();
  FResMap := TDictionary<UInt16, Int>.Create();
  FNameMap := TDictionary<string, Int>.Create();
  FResRefs := TDictionary<UInt16, TTocRef>.Create();
  FNameRefs := TDictionary<string, TTocRef>.Create();
  FBuilt := False;
  FFonts := TFontCollection.Create();
  FIndexList := TList<TI1>.Create();
  FIcmdList := TList<TICmd>.Create();
  FI2List := TList<TI2>.Create();
  FIndexById := TDictionary<string, TI1>.Create();
  FSynonyms := TDictionary<string, TSynonym>.Create();
  FCtrlDefs := TList<TCtrlDef>.Create();
  FDocProfs := TList<TDocProf>.Create();
  FControls := TControls.Create();
  FStrings := TStringTable.Create();
  FGNames := TGNames.Create();
  FImbedPaths := TList<string>.Create();
  RebuildImbedPaths(GetEnvWithLegacy('INFWRIGHT_IMBED', 'IPFCIMBED'));
  FArtworkPaths := TList<string>.Create();
  RebuildArtworkPaths(GetEnvWithLegacy('INFWRIGHT_ARTWORK', 'IPFCARTWORK'));
  FLevelStack := TList<Int>.Create();
  FBitmapNames := TList<string>.Create();
  FBitmapOffsets := TDictionary<string, UInt32>.Create();
  FBitmapBlob := '';
end;

procedure TDocument.RebuildImbedPaths(const AEnvValue: string);
begin
  RebuildSearchPaths(FImbedPaths, AEnvValue);
end;

procedure TDocument.RebuildArtworkPaths(const AEnvValue: string);
begin
  RebuildSearchPaths(FArtworkPaths, AEnvValue);
end;

procedure TDocument.RebuildSearchPaths(AList: TList<string>;
  const AEnvValue: string);
var
  Start: Int;
  Sep: Int;
  Piece: string;
begin
  AList.Clear();
  AList.Add('');
  Start := 0;
  while Start <= Length(AEnvValue) do
  begin
    Sep := Start;
    while (Sep < Length(AEnvValue)) and
          (OrdAt(AEnvValue, Sep) <> Ord(':')) and
          (OrdAt(AEnvValue, Sep) <> Ord(';')) do
      Inc(Sep);
    Piece := Copy(AEnvValue, Start, Sep - Start);
    if Piece <> '' then
    begin
      if OrdAt(Piece, Length(Piece) - 1) <> OrdAt(DirectorySeparator, 0) then
        Piece := Piece + DirectorySeparator;
      AList.Add(Piece);
    end;
    if Sep >= Length(AEnvValue) then
      Break;
    Start := Sep + 1;
  end;
end;

procedure TDocument.SetImbedSearchPaths(const AEnvValue: string);
begin
  RebuildImbedPaths(AEnvValue);
end;

procedure TDocument.SetArtworkSearchPaths(const AEnvValue: string);
begin
  RebuildArtworkPaths(AEnvValue);
end;

function TDocument.SkipTagAttributes: TToken;
var
  Tok: TToken;
begin
  Tok := NextToken();
  while Tok.Kind <> ttTagEnd do
  begin
    if Tok.Kind = ttErrorTag then
      raise Exception.Create('Syntax error in tag at line ' +
        IntToStr(Tok.Line))
    else if Tok.Kind = ttEnd then
      raise Exception.Create('Unexpected end of input in tag')
    else
      Tok := NextToken();
  end;
  Result := NextToken();
end;

function TDocument.ParseTitle: TToken;
var
  Tok: TToken;
  Expansion: string;
  Ch: string;
begin
  // Title::parse: attributes/flags before the tag end are errors
  // (ERR1_ATTRNOTDEF); other tokens are ERR1_TAGSYNTAX.
  FTitle := '';
  Tok := NextToken();
  while Tok.Kind <> ttTagEnd do
  begin
    if (Tok.Kind = ttAttribute) or (Tok.Kind = ttFlag) then
      RecordCodedErrorAt(ERR1_ATTRNOTDEF, FLexer.CurrentFileName(),
        Tok.Line, Tok.Col, Tok.Text)
    else if Tok.Kind = ttEnd then
      raise Exception.Create('Unexpected end of input in tag')
    else
      RecordCodedErrorAt(ERR1_TAGSYNTAX, FLexer.CurrentFileName(),
        Tok.Line, Tok.Col, Tok.Text);
    Tok := NextToken();
  end;
  FTitleSource := FLexer.CurrentFileName();
  FTitleLine := Tok.Line;
  FTitleCol := Tok.Col;
  // The title text is the rest of the tag's line, collected
  // verbatim (whitespace, words, punctuation, entities).
  Tok := NextToken();
  while (Tok.Kind <> ttEnd) and (Tok.Kind <> ttTag) do
  begin
    if (Tok.Kind = ttWhitespace) and (Pos(#10, Tok.Text) >= 0) then
      Break
    else if (Tok.Kind = ttWord) or (Tok.Kind = ttWhitespace) or
            (Tok.Kind = ttPunctuation) then
      FTitle := FTitle + Tok.Text
    else if Tok.Kind = ttEntity then
    begin
      if NameitLookup(Tok.Text, Expansion) then
        FTitle := FTitle + Expansion
      else if EntityChar(Tok.Text, Ch) then
        FTitle := FTitle + Ch
      else
        RecordCodedErrorAt(ERR2_SYMBOL, FLexer.CurrentFileName(),
          Tok.Line, Tok.Col, Tok.Text);
    end
    else
      Break;
    Tok := NextToken();
  end;
  Result := Tok;
end;

procedure TDocument.ParseString(const ASource: string);
var
  Tok: TToken;
  Head: TElement;
  CtrlDef: TCtrlDef;
  DocProf: TDocProf;
begin
  FLexer := TLexer.Create(TStringInput.Create(ASource));
  FPages.Clear();
  // Errors are not cleared: DecodeInput (run before ParseString by
  // TCompiler.Compile) records ERR2_BADUTF8 there. A fresh
  // TDocument starts with an empty error list.
  FNameits.Clear();
  FTitle := '';
  FTitleSource := '';
  FTitleLine := 0;
  FTitleCol := 0;
  FCells.Clear();
  FResMap.Clear();
  FNameMap.Clear();
  FBuilt := False;
  FIndexList.Clear();
  FIcmdList.Clear();
  FI2List.Clear();
  FIndexById.Clear();
  FSynonyms.Clear();
  FCtrlDefs.Clear();
  FDocProfs.Clear();
  FControls := TControls.Create();
  FStrings := TStringTable.Create();
  FGNames := TGNames.Create();

  // Before :userdoc only comments, .nameit commands and
  // whitespace are allowed.
  Tok := NextToken();
  while (Tok.Kind <> ttEnd) and
        not ((Tok.Kind = ttTag) and (Tok.TagId = utUserDoc)) do
  begin
    if Tok.Kind = ttCommand then
    begin
      if Tok.CmdId = cmdNameit then
        DefineNameit(Tok.Text)
      else if Tok.CmdId <> cmdComment then
        RecordCodedErrorAt(ERR1_CMDNOTDEF, FLexer.CurrentFileName(),
          Tok.Line, Tok.Col, Tok.Text);
    end
    else if Tok.Kind <> ttWhitespace then
      RecordCodedErrorAt(ERR1_HEADTEXT, FLexer.CurrentFileName(),
        Tok.Line, Tok.Col, Tok.Text);
    Tok := NextToken();
  end;
  if Tok.Kind = ttEnd then
    raise Exception.Create('Missing :userdoc. tag');

  Tok := SkipTagAttributes();
  while (Tok.Kind <> ttEnd) and
        not ((Tok.Kind = ttTag) and (Tok.TagId = utEUserDoc)) do
  begin
    if Tok.Kind = ttWhitespace then
      Tok := NextToken()
    else if Tok.Kind = ttCommand then
    begin
      if Tok.CmdId = cmdNameit then
        DefineNameit(Tok.Text)
      else if Tok.CmdId = cmdImbed then
        PushImbed(Tok.Text)
      else if Tok.CmdId <> cmdComment then
        RecordCodedErrorAt(ERR1_CMDNOTDEF, FLexer.CurrentFileName(),
          Tok.Line, Tok.Col, Tok.Text);
      Tok := NextToken();
    end
    else if Tok.Kind = ttTag then
    begin
      case Tok.TagId of
        utTitle:
          Tok := ParseTitle();
        utCtrlDef:
          begin
            CtrlDef := TCtrlDef.Create(Self, nil, Tok.Line, Tok.Col);
            FCtrlDefs.Add(CtrlDef);
            Tok := CtrlDef.Parse(Tok);
          end;
        utDocProf:
          begin
            DocProf := TDocProf.Create(Self, nil, Tok.Line, Tok.Col);
            Tok := DocProf.Parse(Tok);
            FDocProfs.Add(DocProf);
            FHeaderCutOff := DocProf.HeaderCutOff();
          end;
        utH1, utH2, utH3, utH4, utH5, utH6:
          begin
            Head := THn.Create(Self, nil, Tok.Line, Tok.Col,
              Ord(Tok.TagId) - Ord(utH1) + 1);
            FPages.Add(TPage.Create(Head, Self));
            Tok := Head.Parse(Tok);
          end;
        utFn:
          begin
            Head := TFn.Create(Self, nil, Tok.Line, Tok.Col);
            FPages.Add(TPage.Create(Head, Self));
            Tok := Head.Parse(Tok);
          end;
        utBadTag:
          begin
            RecordCodedErrorAt(ERR1_TAGNOTDEF, FLexer.CurrentFileName(),
              Tok.Line, Tok.Col, Tok.Text);
            Tok := SkipTagAttributes();
          end;
      else
        RecordCodedErrorAt(ERR1_TAGNOTDEF, FLexer.CurrentFileName(),
          Tok.Line, Tok.Col, Tok.Text);
        Tok := SkipTagAttributes();
      end;
    end
    else
    begin
      RecordCodedErrorAt(ERR1_TAGCONTEXT, FLexer.CurrentFileName(),
        Tok.Line, Tok.Col, Tok.Text);
      Tok := NextToken();
    end;
  end;
  if Tok.Kind = ttEnd then
    raise Exception.Create('Unexpected end of input: missing :euserdoc.');
  // Consume the :euserdoc attributes; nothing after it is parsed.
  SkipTagAttributes();
end;

function TDocument.PageCount: Int;
begin
  Result := FPages.Count;
end;

function TDocument.PageAt(AIndex: Int): TPage;
begin
  Result := FPages.Items[AIndex];
end;

function TDocument.ErrorCount: Int;
begin
  Result := FErrors.Count;
end;

function TDocument.ErrorAt(AIndex: Int): string;
begin
  Result := FErrors.Items[AIndex];
end;

function TDocument.Dict: TGlobalDictionary;
begin
  Result := FDict;
end;

function TDocument.Title: string;
begin
  Result := FTitle;
end;

function TDocument.NlsTable: TNls;
begin
  Result := FNls;
end;

function TDocument.NextToken: TToken;
begin
  Result := FLexer.NextToken();
end;

function TDocument.SourceFileName: string;
begin
  Result := FLexer.CurrentFileName();
end;

procedure TDocument.AddXRefByRes(ARes: UInt16; const AFile: string;
  ALine: Int);
var
  Ref: TTocRef;
begin
  if FResRefs.TryGetValue(ARes, Ref) then
    Ref.AddXRef(TXRef.Create(AFile, ALine))
  else
    RecordCodedErrorAt(ERR1_NORES, AFile, ALine, 0,
      IntToStr(Int(ARes)));
end;

procedure TDocument.AddXRefByKey(const AKey: string; const AFile: string;
  ALine: Int);
var
  Ref: TTocRef;
begin
  if FNameRefs.TryGetValue(AKey, Ref) then
    Ref.AddXRef(TXRef.Create(AFile, ALine))
  else
    RecordCodedErrorAt(ERR1_NOID, AFile, ALine, 0, AKey);
end;

procedure TDocument.RecordError(const AMessage: string);
begin
  FErrors.Add(AMessage);
  FErrorCodes.Add(-1);
end;

procedure TDocument.RecordCodedErrorAt(ACode: TErrCode;
  const AFile: string; ALine: Int; ACol: Int; const AInfo: string);
var
  Formatted: string;
begin
  Formatted := FormatError(ACode, AFile, ALine, ACol, FWarningLevel, AInfo);
  if Formatted <> '' then
  begin
    FErrors.Add(Formatted);
    FErrorCodes.Add(Ord(ACode));
  end;
end;

procedure TDocument.RecordCodedError(ACode: TErrCode; AElement: TElement;
  const AInfo: string);
begin
  if AElement = nil then
    RecordCodedErrorAt(ACode, '', 0, 0, AInfo)
  else
    RecordCodedErrorAt(ACode, AElement.SourceFile(), AElement.Line(),
      AElement.Col(), AInfo);
end;

procedure TDocument.SetWarningLevel(AValue: Int);
begin
  FWarningLevel := AValue;
end;

function TDocument.WarningLevel: Int;
begin
  Result := FWarningLevel;
end;

function TDocument.HasFatalError: Boolean;
var
  I: Int;
begin
  Result := False;
  for I := 0 to FErrorCodes.Count - 1 do
    if (FErrorCodes.Items[I] >= 0) and
       (FErrorCodes.Items[I] <= Ord(ERR_LAST)) then
    begin
      Result := True;
      Exit;
    end;
end;

procedure TDocument.AddToDict(const AText: string);
begin
  if AText <> '' then
    FDict.Insert(AText);
end;

function TDocument.NameitLookup(const AKey: string;
  var AExpansion: string): Boolean;
var
  UpperKey: string;
begin
  if FNameits.TryGetValue(AKey, AExpansion) then
    Result := True
  else if (Length(AKey) >= 2) and (OrdAt(AKey, 0) = Ord('&')) and
          (OrdAt(AKey, Length(AKey) - 1) = Ord('.')) then
  begin
    UpperKey := '&' + StrUpper(Copy(AKey, 1, Length(AKey) - 2)) + '.';
    Result := FNameits.TryGetValue(UpperKey, AExpansion);
  end
  else
    Result := False;
end;

function TDocument.EntityChar(const AKey: string;
  var AChar: string): Boolean;
begin
  Result := FNls.TryEntityChar(AKey, AChar);
end;

function TDocument.HeaderCutOff: Int;
begin
  Result := FHeaderCutOff;
end;

procedure TDocument.SetHeaderCutOff(AValue: Int);
begin
  FHeaderCutOff := AValue;
end;

procedure TDocument.DefineNameit(const ACommandText: string);
var
  I: Int;
  Start: Int;
  InQuote: Boolean;
  Piece: string;
  Key: string;
  Value: string;
  Symbol: string;
  Text: string;
begin
  Symbol := '';
  Text := '';
  InQuote := False;
  I := 0;
  Start := 0;
  while I < Length(ACommandText) do
  begin
    if (OrdAt(ACommandText, I) = Ord('"')) or (OrdAt(ACommandText, I) = Ord('''')) then
      InQuote := not InQuote
    else if (not InQuote) and (OrdAt(ACommandText, I) = Ord(' ')) then
    begin
      Piece := Copy(ACommandText, Start, I - Start);
      if SplitAttribute(Piece, Key, Value) then
      begin
        if CompareText(Key, 'symbol') = 0 then
          Symbol := Value
        else if CompareText(Key, 'text') = 0 then
          Text := Value;
      end;
      Start := I + 1;
    end;
    Inc(I);
  end;
  Piece := Copy(ACommandText, Start, Length(ACommandText) - Start);
  if SplitAttribute(Piece, Key, Value) then
  begin
    if CompareText(Key, 'symbol') = 0 then
      Symbol := Value
    else if CompareText(Key, 'text') = 0 then
      Text := Value;
  end;
  if Symbol <> '' then
  begin
    FNameits.Items['&' + Symbol + '.'] := Text;
    if Symbol <> StrUpper(Symbol) then
      FNameits.Items['&' + StrUpper(Symbol) + '.'] := Text;
  end;
end;

function TDocument.Header: TIpfHeader;
begin
  Result := FHeader;
end;

function TDocument.ExtHeader: TIpfExtHeader;
begin
  Result := FExtHeader;
end;

function TDocument.CellCount: Int;
begin
  Result := FCells.Count;
end;

function TDocument.CellAt(AIndex: Int): TCell;
begin
  Result := FCells.Items[AIndex];
end;

function TDocument.GlobalIndex(const AText: string): UInt16;
begin
  Result := FDict.FindIndex(AText);
end;

procedure TDocument.MarkWordPage(AIndex: UInt16; APage: Int);
begin
  FDict.WordByIndex(AIndex).OnPage(APage);
end;

function TDocument.AddExtFile(const AName: string): Boolean;
begin
  Result := FExtFiles.AddFile(AName);
end;

function TDocument.ExtFileIndex(const AName: string): Byte;
begin
  Result := FExtFiles.IndexOf(AName);
end;

procedure TDocument.SetSearchable(AValue: Boolean);
begin
  FSearchable := AValue;
end;

procedure TDocument.SetInfMode(AValue: Boolean);
begin
  FIsInf := AValue;
  if AValue then
    FHeader.Flags := FlagInf
  else
    FHeader.Flags := FlagHlp;
end;

function TDocument.IsInf: Boolean;
begin
  Result := FIsInf;
end;

procedure TDocument.SetUnicodeMode(AValue: Boolean);
begin
  FIsUnicode := AValue;
  FNls.SetUnicodeMode(AValue);
  if AValue then
  begin
    FHeader.VersionHi := 3;
    FHeader.VersionLo := 0;
  end
  else
  begin
    FHeader.VersionHi := 2;
    FHeader.VersionLo := 2;
  end;
end;

function TDocument.IsUnicode: Boolean;
begin
  Result := FIsUnicode;
end;

function TDocument.EncodedLength(const S: string): Int;
begin
  if FNls.Converter() <> nil then
    Result := Length(FNls.Converter().Convert(S))
  else
    Result := Length(S);
end;

function TDocument.HpnPeek: Int;
begin
  if FLevelStack.Count = 0 then
    Result := 0
  else
    Result := FLevelStack.Items[FLevelStack.Count - 1];
end;

procedure TDocument.HpnPush(ALevel: Int);
begin
  FLevelStack.Add(ALevel);
end;

function TDocument.HpnPop: Int;
begin
  if FLevelStack.Count > 0 then
    FLevelStack.Delete(FLevelStack.Count - 1);
  Result := HpnPeek();
end;

procedure TDocument.AddBitmap(const AName: string);
var
  I: Int;
begin
  for I := 0 to FBitmapNames.Count - 1 do
    if FBitmapNames.Items[I] = AName then
      Exit;
  I := 0;
  while (I < FBitmapNames.Count) and
        (CompareText(FBitmapNames.Items[I], AName) < 0) do
    Inc(I);
  FBitmapNames.Insert(I, AName);
  FBitmapOffsets.Items[AName] := 0;
end;

function TDocument.BitmapOffset(const AName: string): UInt32;
begin
  if not FBitmapOffsets.TryGetValue(AName, Result) then
    Result := 0;
end;

procedure TDocument.MakeBitmaps;
var
  Buf: TOutBuffer;
  I: Int;
  J: Int;
  LastError: string;
  Refused: Boolean;
  Found: Boolean;
  Data: string;
  Reader: TStreamReader;
  Format: TImageFormat;
  SizeOk: Boolean;
  W: UInt32;
  H: UInt32;
  StartPos: Int;
begin
  FBitmapBlob := '';
  for I := 0 to FBitmapNames.Count - 1 do
    FBitmapOffsets.Items[FBitmapNames.Items[I]] := 0;
  if FBitmapNames.Count = 0 then
    Exit;
  Buf := TOutBuffer.Create();
  for I := 0 to FBitmapNames.Count - 1 do
  begin
    Found := False;
    LastError := '';
    Refused := False;
    for J := 0 to FArtworkPaths.Count - 1 do
    begin
      Refused := False;
      try
        Reader := TStreamReader.Create(TFileInputStream.Create(
          FArtworkPaths.Items[J] + FBitmapNames.Items[I]));
        try
          Data := Reader.ReadAll();
        finally
          Reader.Free();
        end;
        Format := DetectImageFormat(Data);
        if (Format = ifPng) or (Format = ifWebP) then
        begin
          if not FIsUnicode then
          begin
            Refused := True;
            raise Exception.Create(
              'PNG/WebP images need v3 output (-u)');
          end;
          if Format = ifPng then
            SizeOk := ReadPngSize(Data, W, H)
          else
            SizeOk := ReadWebPSize(Data, W, H);
          if not SizeOk then
            raise Exception.Create('Bad or truncated image header');
          if (W > 65535) or (H > 65535) then
            raise Exception.Create('Image larger than 65535 pixels');
          StartPos := Buf.Position();
          WriteImageRecord(Buf, Format, UInt16(W), UInt16(H), Data);
        end
        else
        begin
          // CreateFromData parses (and validates) before Write emits
          // anything, so a failing BMP leaves no offset behind.
          StartPos := Buf.Position();
          TBitmap.CreateFromData(Data).Write(Buf);
        end;
        FBitmapOffsets.Items[FBitmapNames.Items[I]] := UInt32(StartPos);
        Found := True;
        Break;
      except
        on E: Exception do
          LastError := E.Message;
      end;
    end;
    if not Found then
    begin
      if Refused then
        RecordCodedErrorAt(ERR1_BADFMT, FBitmapNames.Items[I], 0, 0,
          LastError)
      else
        RecordCodedErrorAt(ERR_OPENIMG, FBitmapNames.Items[I], 0, 0,
          LastError);
    end;
  end;
  FBitmapBlob := Buf.ToString();
end;

function TDocument.WriteBitmaps(AOut: TOutBuffer): UInt32;
begin
  Result := 0;
  if FBitmapBlob = '' then
    Exit;
  Result := UInt32(AOut.Position());
  AOut.PutString(FBitmapBlob);
end;

function TDocument.DecodeInput(const AFileName, ABytes: string): string;
var
  Stripped: string;
  FirstBad: Int;
  I: Int;
  Line: Int;
begin
  Stripped := StripUtf8Bom(ABytes);
  if FNls.Converter().IsUtf8() then
  begin
    Result := SanitizeUtf8(Stripped, FirstBad);
    if FirstBad >= 0 then
    begin
      Line := 1;
      for I := 0 to FirstBad - 1 do
        if OrdAt(Stripped, I) = Ord(#10) then
          Inc(Line);
      RecordCodedErrorAt(ERR2_BADUTF8, AFileName, Line, 0, '');
    end;
  end
  else
    Result := FNls.Converter().Decode(Stripped);
end;

procedure TDocument.PushImbed(const AFileName: string);
var
  I: Int;
  Path: string;
  Reader: TStreamReader;
  LastError: string;
begin
  // The C++ original searches IPFCIMBED paths and throws a fatal
  // error when no path yields the file; this port records a
  // recoverable error instead, so parsing of the main file resumes.
  LastError := '';
  for I := 0 to FImbedPaths.Count - 1 do
  begin
    Path := FImbedPaths.Items[I] + AFileName;
    try
      Reader := TStreamReader.Create(TFileInputStream.Create(Path));
      try
        FLexer.PushInput(TFileInput.CreateFromText(Path,
          DecodeInput(Path, Reader.ReadAll())));
      finally
        Reader.Free();
      end;
      Exit;
    except
      on E: Exception do
        LastError := E.Message;
    end;
  end;
  RecordCodedErrorAt(ERR_OPEN, AFileName, 0, 0, LastError);
end;

procedure TDocument.PushExpansion(const AExpansion: string);
begin
  FLexer.PushInput(TStringInput.Create(AExpansion));
end;

procedure TDocument.PushLinkFile(const AFileName: string);
var
  Reader: TStreamReader;
begin
  try
    Reader := TStreamReader.Create(TFileInputStream.Create(AFileName));
    try
      FLexer.PushInput(TFileInput.CreateFromText(AFileName,
        DecodeInput(AFileName, Reader.ReadAll())));
    finally
      Reader.Free();
    end;
  except
    on E: Exception do
      RecordCodedErrorAt(ERR_OPEN, AFileName, 0, 0, E.Message);
  end;
end;

function TDocument.TocIndexByRes(ARes: UInt16): Int;
begin
  if not FResMap.TryGetValue(ARes, Result) then
    Result := -1;
end;

function TDocument.TocIndexById(const AKey: string): Int;
begin
  if not FNameMap.TryGetValue(AKey, Result) then
    Result := -1;
end;

function TDocument.CreateCell: TCell;
begin
  Result := TCell.Create(FHeader.MaxLocalIndex);
  Result.SetConverter(FNls.Converter());
  Result.SetIndex(FCells.Count);
  FCells.Add(Result);
end;

function TDocument.OLChars: string;
begin
  Result := FNls.OLChars();
end;

function TDocument.OlClose(ALevel: Int): string;
begin
  Result := FNls.OlClose(ALevel);
end;

function TDocument.UlBullet(ALevel: Int): string;
begin
  Result := FNls.UlBullet(ALevel);
end;

function TDocument.HideActive: Boolean;
begin
  Result := FHideActive;
end;

procedure TDocument.SetHideActive(AValue: Boolean);
begin
  FHideActive := AValue;
end;

function TDocument.NoteText: string;
begin
  Result := FNls.NoteText();
end;

function TDocument.WarningText: string;
begin
  Result := FNls.WarningText();
end;

function TDocument.CautionText: string;
begin
  Result := FNls.CautionText();
end;

function TDocument.ReferenceText: string;
begin
  Result := FNls.ReferenceText();
end;

function TDocument.FontCount: Int;
begin
  Result := FFonts.Count();
end;

function TDocument.IndexCount: Int;
var
  I: Int;
begin
  Result := 0;
  for I := 0 to FIndexList.Count - 1 do
    Result := Result + 1 + FIndexList.Items[I].SecondaryCount();
end;

function TDocument.IcmdCount: Int;
begin
  Result := FIcmdList.Count;
end;

function TDocument.SynonymCount: Int;
begin
  Result := FSynonyms.Count;
end;

function TDocument.GNameCount: Int;
begin
  Result := FGNames.Count();
end;

function TDocument.ButtonCount: Int;
begin
  Result := FControls.ButtonCount();
end;

function TDocument.GroupCount: Int;
begin
  Result := FControls.GroupCount();
end;

function TDocument.CoverGroup: UInt16;
begin
  Result := FControls.CoverGroup();
end;

procedure TDocument.AddIndex(AItem: TElement);
begin
  FIndexList.Add(TI1(AItem));
end;

procedure TDocument.AddICmd(AItem: TElement);
begin
  FIcmdList.Add(TICmd(AItem));
end;

procedure TDocument.AddI2(AItem: TElement);
begin
  FI2List.Add(TI2(AItem));
end;

procedure TDocument.RegisterIndexId(const AKey: string; AItem: TElement);
begin
  if FIndexById.ContainsKey(AKey) then
    RecordCodedError(ERR3_DUPID, AItem, AKey)
  else
    FIndexById.Items[AKey] := TI1(AItem);
end;

procedure TDocument.AddSynonym(const AKey: string; AWords: TList<string>);
var
  I: Int;
  Syn: TSynonym;
begin
  if FSynonyms.ContainsKey(AKey) then
  begin
    RecordCodedErrorAt(ERR3_DUPSYN, '', 0, 0, AKey);
    Exit;
  end;
  Syn := TSynonym.Create();
  for I := 0 to AWords.Count - 1 do
    Syn.Add(AWords.Items[I]);
  FSynonyms.Items[AKey] := Syn;
end;

procedure TDocument.AttachI2(AItem: TI2);
var
  Target: TI1;
begin
  AItem.ResolveToc();
  // As in I2::buildIndex, refid= is mandatory: an empty or unknown
  // refid errors and the entry is never attached (no fallback to
  // the preceding :i1).
  if AItem.RefId() = '' then
    RecordCodedError(ERR1_NOREFID, AItem, '')
  else if FIndexById.TryGetValue(AItem.RefId(), Target) then
    Target.AddSecondary(AItem.Item())
  else
    RecordCodedError(ERR1_NOID, AItem, AItem.RefId());
end;

function TDocument.AddFont(const AFaceName: string; AHeight, AWidth,
  ACodePage: UInt16): Byte;
begin
  // v3 output is always UTF-8: force 65001 so dedup uses the
  // effective code page (a codepage=850 and a codepage=437
  // declaration of the same font collapse into one entry).
  if FIsUnicode then
    ACodePage := 65001;
  if not FFonts.Add(AFaceName, AHeight, AWidth, ACodePage, Result) then
  begin
    RecordCodedErrorAt(ERR2_FONTS, '', 0, 0, AFaceName);
    Result := 0;
  end;
end;

function TDocument.HasNestedHeading(AElement: TElement): Boolean;
var
  I: Int;
begin
  Result := False;
  for I := 0 to AElement.ChildCount() - 1 do
  begin
    if AElement.ChildAt(I) is THn then
      Exit(True)
    else if HasNestedHeading(AElement.ChildAt(I)) then
      Exit(True);
  end;
end;

procedure TDocument.ClearXRefs;
var
  I: Int;
begin
  for I := 0 to FResRefs.Keys().Count - 1 do
    FResRefs.Items[FResRefs.Keys().Items[I]].Free();
  FResRefs.Clear();
  for I := 0 to FNameRefs.Keys().Count - 1 do
    FNameRefs.Items[FNameRefs.Keys().Items[I]].Free();
  FNameRefs.Clear();
end;

procedure TDocument.RegisterNameOrId(const AKey: string; APageIndex: Int;
  AElement: TElement);
begin
  if AKey = '' then
    Exit;
  if FNameMap.ContainsKey(AKey) then
    RecordCodedError(ERR3_DUPID, AElement, AKey)
  else
  begin
    FNameMap.Items[AKey] := APageIndex;
    if AElement <> nil then
      FNameRefs.Items[AKey] := TTocRef.Create(AElement.SourceFile(),
        AElement.Line(), APageIndex);
  end;
end;

procedure TDocument.BuildPageTOC(APage: TPage; APageIndex: Int);
var
  Hn: THn;
  Fn: TFn;
  Flags: Byte;
  Grp: TControlGroup;
begin
  if APage.Head is THn then
  begin
    Hn := APage.Head as THn;
    Flags := Byte(Hn.Level());
    if HasNestedHeading(APage.Head) then
      Flags := Flags or $80;
    if Hn.Extended() then
      Flags := Flags or $20;
    if Hn.Hidden() then
      Flags := Flags or $40;
    APage.SetTocFlags(Flags);
    APage.SetExtended(Hn.Extended());
    APage.SetEtcFlags(Hn.EtcFlags());
    if Hn.CtrlRefId() <> '' then
    begin
      Grp := FControls.GetGroupById(Hn.CtrlRefId());
      if Grp = nil then
        RecordCodedError(ERR3_NOBUTTON, Hn, Hn.CtrlRefId())
      else
        // TControls.AddGroup assigns 1-based indexes (unlike the
        // C++ ControlGroup, whose index() is 0-based and is
        // incremented by getGroupIndexById).
        APage.SetCtrlRefId(Grp.Index());
    end;
    APage.SetTitle(Hn.TitleText());
    if Hn.Res() = 0 then
    begin
      // Hn::buildTOC calls addRes unconditionally for HLP files;
      // addRes throws ERR3_MISSINGRES for key 0. INF files only
      // register when res is set.
      if not FIsInf then
        RecordCodedError(ERR3_MISSINGRES, Hn, '');
    end
    else if FResMap.ContainsKey(Hn.Res()) then
      RecordCodedError(ERR3_DUPRES, Hn, IntToStr(Int(Hn.Res())))
    else
    begin
      FResMap.Items[Hn.Res()] := APageIndex;
      FResRefs.Items[Hn.Res()] := TTocRef.Create(Hn.SourceFile(),
        Hn.Line(), APageIndex);
    end;
    RegisterNameOrId(Hn.Id(), APageIndex, Hn);
    RegisterNameOrId(Hn.Name(), APageIndex, Hn);
    // Hn::buildTOC registers global ids/names only for HLP files.
    if Hn.IsGlobal() and not FIsInf then
    begin
      if (Hn.Id() <> '') and not FGNames.Add(Hn.Id(), APageIndex) then
        RecordCodedError(ERR3_DUPID, Hn, Hn.Id());
      if (Hn.Name() <> '') and not FGNames.Add(Hn.Name(), APageIndex) then
        RecordCodedError(ERR3_DUPID, Hn, Hn.Name());
    end;
  end
  else if APage.Head is TFn then
  begin
    Fn := APage.Head as TFn;
    APage.SetTocFlags(0);
    APage.SetTitle('');
    RegisterNameOrId(Fn.Id(), APageIndex, Fn);
  end;
end;

procedure TDocument.Build;
var
  I: Int;
  J: Int;
  K: Int;
  Hn: THn;
begin
  FCells.Clear();
  FResMap.Clear();
  FNameMap.Clear();
  ClearXRefs();
  FGNames := TGNames.Create();
  FHeader.Title := FTitle;
  // Title::build: the encoded title must fit TITLE_SIZE - 1 bytes.
  if FNls.Converter() <> nil then
  begin
    if Length(FNls.Converter().Convert(FTitle)) > 47 then
      RecordCodedErrorAt(ERR2_TEXTTOOLONG, FTitleSource, FTitleLine,
        FTitleCol, '');
  end
  else if Length(FTitle) > 47 then
    RecordCodedErrorAt(ERR2_TEXTTOOLONG, FTitleSource, FTitleLine,
      FTitleCol, '');
  FControls := TControls.Create();
  FStrings := TStringTable.Create();
  for I := 0 to FDocProfs.Count - 1 do
    FDocProfs.Items[I].Build(FControls, FStrings);
  for I := 0 to FCtrlDefs.Count - 1 do
    FCtrlDefs.Items[I].Build(FControls);
  for I := 0 to FPages.Count - 1 do
  begin
    FPages.Items[I].SetIndex(I);
    BuildPageTOC(FPages.Items[I], I);
  end;
  for I := 0 to FIndexList.Count - 1 do
    FIndexList.Items[I].BuildIndex();
  for I := 0 to FIndexList.Count - 1 do
    FIndexList.Items[I].ClearSecondaries();
  for I := 0 to FIcmdList.Count - 1 do
    FIcmdList.Items[I].BuildIndex();
  for I := 0 to FI2List.Count - 1 do
    AttachI2(FI2List.Items[I]);
  FDict.Convert(FPages.Count);
  FExtFiles.Convert();
  MakeBitmaps();
  for I := 0 to FPages.Count - 1 do
    FPages.Items[I].Linearize();
  for I := 0 to FPages.Count - 1 do
    FPages.Items[I].BuildLocalDictionary();
  for J := 0 to FCells.Count - 1 do
  begin
    FCells.Items[J].Build();
    // ERR1_LARGEPAGE per overflow boundary recorded by the cell.
    for K := 1 to FCells.Items[J].OverflowCount() do
      RecordCodedErrorAt(ERR1_LARGEPAGE, '', 0, 0,
        'cell ' + IntToStr(FCells.Items[J].Index()));
  end;
  // Split links encoded during cell build may have marked their
  // enclosing heading as a parent; reflect that in the page TOC
  // (extended bit + isParent etoc flag + child list).
  for I := 0 to FPages.Count - 1 do
    if FPages.Items[I].Head is THn then
    begin
      Hn := FPages.Items[I].Head as THn;
      if Hn.IsParent() then
      begin
        FPages.Items[I].SetExtended(True);
        FPages.Items[I].SetEtcFlags(FPages.Items[I].EtcFlags() or $0800);
        FPages.Items[I].SetTocFlags(FPages.Items[I].TocFlags() or $20);
        FPages.Items[I].SetChildren(Hn.ChildTOCs());
      end;
    end;
  if FSearchable then
    FBigFts := FDict.BuildFts();
  FBuilt := True;
end;

function TDocument.WriteResMap(AOut: TOutBuffer): UInt32;
var
  Keys: TList<UInt16>;
  I: Int;
  J: Int;
  Temp: UInt16;
begin
  Result := 0;
  if FResMap.Count = 0 then
    Exit;
  Keys := TList<UInt16>.Create();
  for I := 0 to FResMap.Count - 1 do
    Keys.Add(FResMap.Keys().Items[I]);
  // Insertion sort ascending (res maps are small).
  for I := 1 to Keys.Count - 1 do
  begin
    Temp := Keys.Items[I];
    J := I - 1;
    while (J >= 0) and (Keys.Items[J] > Temp) do
    begin
      Keys.Items[J + 1] := Keys.Items[J];
      Dec(J);
    end;
    Keys.Items[J + 1] := Temp;
  end;
  Result := UInt32(AOut.Position());
  for I := 0 to Keys.Count - 1 do
    AOut.PutWord(Keys.Items[I]);
  for I := 0 to Keys.Count - 1 do
    AOut.PutWord(UInt16(FResMap.Items[Keys.Items[I]]));
end;

function TDocument.WriteNameMap(AOut: TOutBuffer): UInt32;
var
  Keys: TList<string>;
  I: Int;
  J: Int;
  Temp: string;
begin
  Result := 0;
  // Document::writeNameMap skips the name map entirely for INF.
  if FIsInf or (FNameMap.Count = 0) then
    Exit;
  Keys := TList<string>.Create();
  for I := 0 to FNameMap.Count - 1 do
    Keys.Add(FNameMap.Keys().Items[I]);
  // Sort by global dictionary index, as the C++ map does.
  for I := 1 to Keys.Count - 1 do
  begin
    Temp := Keys.Items[I];
    J := I - 1;
    while (J >= 0) and (FDict.FindIndex(Keys.Items[J]) >
                        FDict.FindIndex(Temp)) do
    begin
      Keys.Items[J + 1] := Keys.Items[J];
      Dec(J);
    end;
    Keys.Items[J + 1] := Temp;
  end;
  Result := UInt32(AOut.Position());
  for I := 0 to Keys.Count - 1 do
    AOut.PutWord(FDict.FindIndex(Keys.Items[I]));
  for I := 0 to Keys.Count - 1 do
    AOut.PutWord(UInt16(FNameMap.Items[Keys.Items[I]]));
end;

function TDocument.WriteTOCs(AOut: TOutBuffer;
  ATocOffsets: TList<UInt32>): UInt32;
var
  I: Int;
begin
  Result := UInt32(AOut.Position());
  FHeader.TocSize := 0;
  for I := 0 to FPages.Count - 1 do
  begin
    ATocOffsets.Add(FPages.Items[I].Write(AOut));
    FHeader.TocSize := FHeader.TocSize + UInt32(FPages.Items[I].TocSize());
  end;
end;

function TDocument.WriteTOCOffsets(AOut: TOutBuffer;
  ATocOffsets: TList<UInt32>): UInt32;
var
  I: Int;
begin
  Result := 0;
  if ATocOffsets.Count = 0 then
    Exit;
  Result := UInt32(AOut.Position());
  for I := 0 to ATocOffsets.Count - 1 do
    AOut.PutDWord(ATocOffsets.Items[I]);
end;

function TDocument.WriteCellOffsets(AOut: TOutBuffer;
  ACellOffsets: TList<UInt32>): UInt32;
var
  I: Int;
begin
  Result := 0;
  if ACellOffsets.Count = 0 then
    Exit;
  Result := UInt32(AOut.Position());
  for I := 0 to ACellOffsets.Count - 1 do
    AOut.PutDWord(ACellOffsets.Items[I]);
end;


function TDocument.WriteChildWindows(AOut: TOutBuffer): UInt32;
var
  I: Int;
begin
  Result := UInt32(AOut.Position());
  FChildPagesSize := 0;
  for I := 0 to FPages.Count - 1 do
    FChildPagesSize := FChildPagesSize + FPages.Items[I].WriteChildren(AOut);
  if FChildPagesSize = 0 then
    Result := 0;
end;

procedure TDocument.WriteSynonyms(AOut: TOutBuffer);
var
  Keys: TList<string>;
  I: Int;
  J: Int;
  Temp: string;
begin
  Keys := TList<string>.Create();
  for I := 0 to FSynonyms.Count - 1 do
    Keys.Add(FSynonyms.Keys().Items[I]);
  for I := 1 to Keys.Count - 1 do
  begin
    Temp := Keys.Items[I];
    J := I - 1;
    while (J >= 0) and (CompareIndexKeys(Keys.Items[J], Temp) > 0) do
    begin
      Keys.Items[J + 1] := Keys.Items[J];
      Dec(J);
    end;
    Keys.Items[J + 1] := Temp;
  end;
  for I := 0 to Keys.Count - 1 do
  begin
    FSynonyms.Items[Keys.Items[I]].SetConverter(FNls.Converter());
    FSynonyms.Items[Keys.Items[I]].Write(AOut);
  end;
end;

function TDocument.WriteIndex(AOut: TOutBuffer): UInt32;
var
  I: Int;
  J: Int;
  Temp: TI1;
  K: Int;
  Roots: TList<string>;
  Syn: TSynonym;
  Secondaries: TList<TIndexItem>;
  TempItem: TIndexItem;
begin
  Result := 0;
  // As in Document::writeIndex, reset the counts before the
  // empty check so a stale value is never left behind.
  FHeader.IndexCount := 0;
  FHeader.IndexSize := 0;
  FExtHeader.GIndexCount := 0;
  if FIndexList.Count = 0 then
    Exit;
  // Sort primaries by effective key (IndexItem::operator<).
  for I := 1 to FIndexList.Count - 1 do
  begin
    Temp := FIndexList.Items[I];
    J := I - 1;
    while (J >= 0) and (CompareIndexKeys(FIndexList.Items[J].Item().EffectiveKey(),
          Temp.Item().EffectiveKey()) > 0) do
    begin
      FIndexList.Items[J + 1] := FIndexList.Items[J];
      Dec(J);
    end;
    FIndexList.Items[J + 1] := Temp;
  end;
  Result := UInt32(AOut.Position());
  for I := 0 to FIndexList.Count - 1 do
  begin
    Roots := FIndexList.Items[I].SynRoots();
    FIndexList.Items[I].Item().ClearSynonyms();
    for K := 0 to Roots.Count - 1 do
    begin
      if FSynonyms.TryGetValue(Roots.Items[K], Syn) then
        FIndexList.Items[I].Item().AddSynonym(Syn.Location())
      else
        RecordCodedErrorAt(ERR3_NOSYN, '', 0, 0, Roots.Items[K]);
    end;
    FIndexList.Items[I].Item().SetConverter(FNls.Converter());
    FHeader.IndexSize := FHeader.IndexSize +
      FIndexList.Items[I].Item().Write(AOut);
    if FIndexList.Items[I].Item().IsGlobal() then
      Inc(FExtHeader.GIndexCount);
    Secondaries := FIndexList.Items[I].SecondaryItems();
    for J := 1 to Secondaries.Count - 1 do
    begin
      TempItem := Secondaries.Items[J];
      K := J - 1;
      while (K >= 0) and (CompareIndexKeys(Secondaries.Items[K].EffectiveKey(),
            TempItem.EffectiveKey()) > 0) do
      begin
        Secondaries.Items[K + 1] := Secondaries.Items[K];
        Dec(K);
      end;
      Secondaries.Items[K + 1] := TempItem;
    end;
    for J := 0 to Secondaries.Count - 1 do
    begin
      Secondaries.Items[J].SetConverter(FNls.Converter());
      FHeader.IndexSize := FHeader.IndexSize +
        Secondaries.Items[J].Write(AOut);
    end;
    FHeader.IndexCount := FHeader.IndexCount +
      UInt16(1 + Secondaries.Count);
  end;
end;

function TDocument.WriteICmd(AOut: TOutBuffer): UInt32;
var
  I: Int;
  J: Int;
  Temp: TICmd;
begin
  Result := 0;
  // As in Document::writeICmd, reset the counts before the
  // empty check so a stale value is never left behind.
  FHeader.IcmdCount := 0;
  FHeader.IcmdSize := 0;
  if FIcmdList.Count = 0 then
    Exit;
  for I := 1 to FIcmdList.Count - 1 do
  begin
    Temp := FIcmdList.Items[I];
    J := I - 1;
    while (J >= 0) and (CompareIndexKeys(FIcmdList.Items[J].Item().EffectiveKey(),
          Temp.Item().EffectiveKey()) > 0) do
    begin
      FIcmdList.Items[J + 1] := FIcmdList.Items[J];
      Dec(J);
    end;
    FIcmdList.Items[J + 1] := Temp;
  end;
  Result := UInt32(AOut.Position());
  for I := 0 to FIcmdList.Count - 1 do
  begin
    FIcmdList.Items[I].Item().SetConverter(FNls.Converter());
    FHeader.IcmdSize := FHeader.IcmdSize +
      FIcmdList.Items[I].Item().Write(AOut);
  end;
  FHeader.IcmdCount := UInt16(FIcmdList.Count);
end;

procedure TDocument.Write(AOut: TOutBuffer);
var
  TocOffsets: TList<UInt32>;
  CellOffsets: TList<UInt32>;
  I: Int;
  ExtStart: Int;
begin
  if not FBuilt then
    raise Exception.Create('TDocument.Write called before Build');
  // Install the locale converter on every string-writing table
  // before any of them are serialized.
  FHeader.SetConverter(FNls.Converter());
  FStrings.SetConverter(FNls.Converter());
  FExtFiles.SetConverter(FNls.Converter());
  FFonts.SetConverter(FNls.Converter());
  FControls.SetConverter(FNls.Converter());
  FDict.SetConverter(FNls.Converter());
  for I := 0 to FPages.Count - 1 do
    FPages.Items[I].SetConverter(FNls.Converter());
  TocOffsets := TList<UInt32>.Create();
  CellOffsets := TList<UInt32>.Create();
  FHeader.WriteTo(AOut);
  FHeader.PanelCount := UInt16(FResMap.Count);
  FHeader.PanelOffset := WriteResMap(AOut);
  // Document::write: INF files carry no name map.
  if FIsInf then
    FHeader.NameCount := 0
  else
    FHeader.NameCount := UInt16(FNameMap.Count);
  FHeader.NameOffset := WriteNameMap(AOut);
  FExtHeader.GNameOffset := FGNames.Write(AOut, FDict);
  FExtHeader.GNameCount := UInt16(FGNames.Count());
  FHeader.ImageOffset := WriteBitmaps(AOut);
  FHeader.TocCount := UInt16(FPages.Count);
  FHeader.TocOffset := WriteTOCs(AOut, TocOffsets);
  FHeader.TocOffsetOffset := WriteTOCOffsets(AOut, TocOffsets);
  WriteSynonyms(AOut);
  FHeader.IndexOffset := WriteIndex(AOut);
  FHeader.IcmdOffset := WriteICmd(AOut);
  FHeader.NlsOffset := FNls.Write(AOut);
  FHeader.NlsSize := FNls.ByteLength();
  FExtHeader.StringsOffset := FStrings.Write(AOut);
  FExtHeader.StringsSize := UInt16(FStrings.Size());
  FExtHeader.DbOffset := FExtFiles.Write(AOut);
  FExtHeader.DbCount := UInt16(FExtFiles.Size());
  FExtHeader.DbSize := FExtFiles.ByteLength();
  FExtHeader.FontOffset := FFonts.Write(AOut);
  FExtHeader.FontCount := UInt16(FFonts.Count());
  FExtHeader.CtrlOffset := FControls.Write(AOut);
  FExtHeader.CtrlSize := FControls.Length();
  FHeader.DictOffset := FDict.Write(AOut);
  FHeader.DictSize := FDict.Length();
  FHeader.DictCount := UInt16(FDict.Size());
  for I := 0 to FCells.Count - 1 do
    CellOffsets.Add(FCells.Items[I].Write(AOut));
  FHeader.CellCount := UInt16(FCells.Count);
  FHeader.CellOffsetOffset := WriteCellOffsets(AOut, CellOffsets);
  // Document::write order: child-pages table before the FTS table.
  FExtHeader.ChildPagesOffset := WriteChildWindows(AOut);
  FExtHeader.ChildPagesSize := FChildPagesSize;
  if FSearchable then
  begin
    FHeader.SearchOffset := FDict.WriteFts(AOut, FBigFts);
    if FBigFts then
      FHeader.SearchOffset := FHeader.SearchOffset or $80000000;
    FHeader.SearchSize := FDict.FtsLength();
  end;
  ExtStart := AOut.Position();
  FExtHeader.WriteTo(AOut);
  FHeader.ExtOffset := UInt32(ExtStart);
  // Rewrite the header now that every offset is known.
  FHeader.WriteTo(AOut);
  AOut.Seek(AOut.Size());
end;

// Insertion sorts for Summary's key lists (TList.Sort needs a
// comparison closure; these lists are small).
procedure SortUInt16Keys(AKeys: TList<UInt16>);
var
  I: Int;
  J: Int;
  Cur: UInt16;
begin
  for I := 1 to AKeys.Count - 1 do
  begin
    Cur := AKeys.Items[I];
    J := I - 1;
    while (J >= 0) and (AKeys.Items[J] > Cur) do
    begin
      AKeys.Items[J + 1] := AKeys.Items[J];
      Dec(J);
    end;
    AKeys.Items[J + 1] := Cur;
  end;
end;

procedure SortStringKeys(AKeys: TList<string>);
var
  I: Int;
  J: Int;
  Cur: string;
begin
  for I := 1 to AKeys.Count - 1 do
  begin
    Cur := AKeys.Items[I];
    J := I - 1;
    while (J >= 0) and (AKeys.Items[J] > Cur) do
    begin
      AKeys.Items[J + 1] := AKeys.Items[J];
      Dec(J);
    end;
    AKeys.Items[J + 1] := Cur;
  end;
end;

function TDocument.Summary: string;
var
  ResKeys: TList<UInt16>;
  NameKeys: TList<string>;
  I: Int;
begin
  if not FBuilt then
    raise Exception.Create('TDocument.Summary called before Build');
  Result := 'Number of pages:          ' + IntToStr(FPages.Count) + #10 +
    'Pages defined by name:    ' + IntToStr(FNameMap.Count) + #10 +
    'Pages defined by number:  ' + IntToStr(FResMap.Count) + #10 +
    'Words in dictionary:      ' + IntToStr(FDict.Size()) + #10 +
    'Number of index entries:  ' + IntToStr(IndexCount()) + #10 +
    'Global index entries:     ' + IntToStr(FGNames.Count()) + #10 +
    'Number of fonts used:     ' + IntToStr(FFonts.Count()) + #10 +
    'Number of External files: ' + IntToStr(FExtFiles.Size()) + #10 +
    #10 + 'Identifier Cross-reference' + #10;
  // Res section in ascending order (C++ std::map<word, ...>).
  ResKeys := FResRefs.Keys();
  try
    SortUInt16Keys(ResKeys);
    for I := 0 to ResKeys.Count - 1 do
      Result := Result + PadLeft(IntToStr(Int(ResKeys.Items[I])), 5) +
        ':' + FResRefs.Items[ResKeys.Items[I]].Render();
  finally
    ResKeys.Free();
  end;
  // Name section sorted by key (C++ orders by dictionary-word
  // pointer, which is unspecified; sorted keys are deterministic).
  NameKeys := FNameRefs.Keys();
  try
    SortStringKeys(NameKeys);
    for I := 0 to NameKeys.Count - 1 do
      Result := Result + NameKeys.Items[I] + ':' + #10 + '      ' +
        FNameRefs.Items[NameKeys.Items[I]].Render();
  finally
    NameKeys.Free();
  end;
end;

end.
