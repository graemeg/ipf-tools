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

  Error codes and message table, porting err.hpp / errors.cpp /
  errors.hpp. Ordinals match the C++ enum exactly (ERR_NO_ERR = 0,
  then every PICK in err.hpp order, ending with ERR_LAST_ERR), so
  levelCode / printError gating behave identically.
}

unit errors;

interface

type
  TErrCode = (
    ERR_NO_ERR,
    // Fatal errors
    ERR_PATH_MAX,
    ERR_OPEN,
    ERR_OPENIMG,
    ERR_READ,
    ERR_WRITE,
    ERR_EOF,
    ERR_T_CONV,
    ERR_SYNTAX,
    ERR_COUNTRY,
    ERR_LANG,
    ERR_DOCBODY,
    ERR_DOCLARGE,
    ERR_DOCSMALL,
    ERR_LARGETOC,
    ERR_LARGEINDEX,
    ERR_INVISIBLETOC,
    ERR_NLSCONF,
    ERR_BADTOKEN,
    ERR_LAST,
    // Class 1 errors
    ERR1_CMDNOTDEF,
    ERR1_TAGNOTDEF,
    ERR1_ATTRNOTDEF,
    ERR1_NOATTR,
    ERR1_TAGCONTEXT,
    ERR1_TAGSYNTAX,
    ERR1_HEADTEXT,
    ERR1_TAILTEXT,
    ERR1_HEADNEST,
    ERR1_NOREFID,
    ERR1_NORES,
    ERR1_NODDFRES,
    ERR1_NOID,
    ERR1_NOFNID,
    ERR1_NOLIST,
    ERR1_NOENDLIST,
    ERR1_DLHEADMATCH,
    ERR1_DLDTDDMATCH,
    ERR1_EXTFILESLARGE,
    ERR1_NOFILENAME,
    ERR1_BADFMT,
    ERR1_HIDERES,
    ERR1_NOCOLS,
    ERR1_TABLEWIDTH,
    ERR1_TABLETEXT,
    ERR1_TABLECELLTAG,
    ERR1_TABLECELLTEXTWIDTH,
    ERR1_TABLECELLCOUNTHIGH,
    ERR1_TABLECELLCOUNTLOW,
    ERR1_TABLEELINK,
    ERR1_LARGEPAGE,
    ERR1_LAST,
    // Class 2 errors
    ERR2_VALUE,
    ERR2_SYMBOL,
    ERR2_NEST,
    ERR2_FNIDX,
    ERR2_FONTS,
    ERR2_TEXTTOOLONG,
    ERR2_SUBNOTGLOBAL,
    ERR2_INOTEXT,
    ERR2_BADUTF8,
    ERR2_LAST,
    // Class 3 errors
    ERR3_DUPID,
    ERR3_DUPRES,
    ERR3_DUPSYMBOL,
    ERR3_DUPSYN,
    ERR3_NOSYN,
    ERR3_NOBUTTON,
    ERR3_MIXEDUNITS,
    ERR3_FNNOAUTO,
    ERR3_FNNOSPLIT,
    ERR3_MISSINGRES,
    ERR3_LAST,
    ERR_LAST_ERR
  );

  // Message text for ACode (ErrText[] in errors.cpp).
  function ErrText(ACode: TErrCode): string;
  // Display number: fatal codes keep their ordinal; class 1/2/3
  // codes become 1xx/2xx/3xx (Compiler::levelCode).
  function LevelCode(ACode: TErrCode): Int32;
  // True when Compiler::printError would print ACode at the given
  // -w warning level (0..3; default 3 shows everything).
  function ErrorVisible(ACode: TErrCode; AWarningLevel: Int): Boolean;
  // Formatted '<file:line:col> Warning|Fatal Error NN: text[ info]'
  // line, or '' when gated out by AWarningLevel.
  function FormatError(ACode: TErrCode; const AFile: string;
    ALine: Int; ACol: Int; AWarningLevel: Int;
    const AInfo: string): string;

implementation

function ErrText(ACode: TErrCode): string;
begin
  case ACode of
    ERR_NO_ERR: Result := 'Not an error';
    ERR_PATH_MAX: Result := 'The length of the file path is too long';
    ERR_OPEN: Result := 'Cannot open file';
    ERR_OPENIMG: Result := 'Cannot open image file';
    ERR_READ: Result := 'Cannot read from file';
    ERR_WRITE: Result := 'Cannot write to file';
    ERR_EOF: Result := 'Unexpected end of file';
    ERR_T_CONV: Result := 'Text conversion error';
    ERR_SYNTAX: Result := 'Syntax error';
    ERR_COUNTRY: Result := 'Invalid country code or codepage';
    ERR_LANG: Result := 'Invalid language code';
    ERR_DOCBODY: Result := 'Missing :userdoc or :euserdoc';
    ERR_DOCLARGE: Result := 'Too many unique words--the document is too big';
    ERR_DOCSMALL: Result := 'The document has no words';
    ERR_LARGETOC: Result := 'The document has too many pages';
    ERR_LARGEINDEX: Result :=
      'The document has too many index or icmd entries';
    ERR_INVISIBLETOC: Result :=
      'The document has no visible table of contents entries';
    ERR_NLSCONF: Result := 'Cannot open nls configuration file';
    ERR_BADTOKEN: Result := 'Internal error--unrecognized token';
    ERR_LAST: Result := 'Last fatal error code';
    ERR1_CMDNOTDEF: Result := 'This command is not defined';
    ERR1_TAGNOTDEF: Result := 'This tag is not defined';
    ERR1_ATTRNOTDEF: Result := 'This attribute is not defined for this tag';
    ERR1_NOATTR: Result :=
      'Attributes are not allowed for this tag--probably missing ' +
      '''.'' to end the tag';
    ERR1_TAGCONTEXT: Result :=
      'The tag, word, or command is not allowed in this context';
    ERR1_TAGSYNTAX: Result := 'Syntax error in tag';
    ERR1_HEADTEXT: Result := 'Ignoring text before the :h1. tag';
    ERR1_TAILTEXT: Result := 'Ignoring text after the :euserdoc. tag';
    ERR1_HEADNEST: Result := 'Heading levels are not in consecutive order';
    ERR1_NOREFID: Result := 'The required refid attribute is missing';
    ERR1_NORES: Result :=
      'Unable to find the resource identifier for this reference';
    ERR1_NODDFRES: Result := 'The required resource identifier is missing';
    ERR1_NOID: Result := 'Unable to find the id or name for this reference';
    ERR1_NOFNID: Result := 'The required id for this footnote is missing';
    ERR1_NOLIST: Result := 'Ignoring an :li. that is not part of a list';
    ERR1_NOENDLIST: Result := 'The required end the list is missing';
    ERR1_DLHEADMATCH: Result := 'A ''ddhd'' tag must be preceded by a ''dthd'' tag';
    ERR1_DLDTDDMATCH: Result := 'A ''dd'' tag must be preceded by a ''dt'' tag';
    ERR1_EXTFILESLARGE: Result := 'Too many external files have been linked to';
    ERR1_NOFILENAME: Result := 'The required graphics file name is not present';
    ERR1_BADFMT: Result := 'infwright does not support this graphics file format';
    ERR1_HIDERES: Result := 'Cannot hide a header with the ''res'' attribute set';
    ERR1_NOCOLS: Result := 'No valid ''cols'' have been specified';
    ERR1_TABLEWIDTH: Result := 'The total width of the table is >250 characters';
    ERR1_TABLETEXT: Result := 'Ignoring text before :c. tag';
    ERR1_TABLECELLTAG: Result := 'Ignoring invalid tag in table cell';
    ERR1_TABLECELLTEXTWIDTH: Result :=
      'Text in this table column is too long, truncating';
    ERR1_TABLECELLCOUNTHIGH: Result :=
      'Ignoring extra table columns in this row';
    ERR1_TABLECELLCOUNTLOW: Result :=
      'Not enough columns have been specified for this row';
    ERR1_TABLEELINK: Result :=
      'The required :elink. tag is missing, but has been appended ' +
      'to this column';
    ERR1_LARGEPAGE: Result :=
      'This page has too many elements (words, punctuation, etc.)';
    ERR1_LAST: Result := 'Last level 1 error code';
    ERR2_VALUE: Result := 'Invalid or missing attribute value';
    ERR2_SYMBOL: Result :=
      'Invalid symbol (entity reference or .nameit expansion)';
    ERR2_NEST: Result := 'Invalid tag nesting';
    ERR2_FNIDX: Result := 'Footnote cannot be indexed';
    ERR2_FONTS: Result := 'Too many (> 14) fonts have been used';
    ERR2_TEXTTOOLONG: Result := 'Title or index text is too long';
    ERR2_SUBNOTGLOBAL: Result :=
      'Subindexes of a global index must be global, too';
    ERR2_INOTEXT: Result := 'An index entry requires text';
    ERR2_BADUTF8: Result := 'Invalid UTF-8 sequence replaced with U+FFFD';
    ERR2_LAST: Result := 'Last level 2 error code';
    ERR3_DUPID: Result := 'This id or name is already in use';
    ERR3_DUPRES: Result := 'This res number is already in use';
    ERR3_DUPSYMBOL: Result := 'Redefinition of .nameit symbol';
    ERR3_DUPSYN: Result := 'This synonym set is already defined';
    ERR3_NOSYN: Result := 'This synonym set is not defined';
    ERR3_NOBUTTON: Result :=
      'Control group references an undefined button';
    ERR3_MIXEDUNITS: Result := 'Cannot mix dynamic and absolute units';
    ERR3_FNNOAUTO: Result := 'Footnotes cannot be opened automatically';
    ERR3_FNNOSPLIT: Result := 'Footnote cannot be opened from a split window';
    ERR3_MISSINGRES: Result := 'Missing res number in a .HLP file';
    ERR3_LAST: Result := 'Last level 3 error code';
  else
    Result := 'Last error code';
  end;
end;

function LevelCode(ACode: TErrCode): Int32;
begin
  if ACode > ERR2_LAST then
    Result := Ord(ACode) - Ord(ERR2_LAST) + 300
  else if ACode > ERR1_LAST then
    Result := Ord(ACode) - Ord(ERR1_LAST) + 200
  else if ACode > ERR_LAST then
    Result := Ord(ACode) - Ord(ERR_LAST) + 100
  else
    Result := Ord(ACode);
end;

function ErrorVisible(ACode: TErrCode; AWarningLevel: Int): Boolean;
begin
  Result := (ACode <= ERR_LAST) or (AWarningLevel > 2) or
    ((ACode <= ERR1_LAST) and (AWarningLevel > 0)) or
    ((ACode <= ERR2_LAST) and (AWarningLevel > 1));
end;

function PadZero2(AValue: Int32): string;
begin
  if AValue < 10 then
    Result := '0' + IntToStr(AValue)
  else
    Result := IntToStr(AValue);
end;

function FormatError(ACode: TErrCode; const AFile: string;
  ALine: Int; ACol: Int; AWarningLevel: Int;
  const AInfo: string): string;
var
  Kind: string;
begin
  if not ErrorVisible(ACode, AWarningLevel) then
  begin
    Result := '';
    Exit;
  end;
  if ACode > ERR_LAST then
    Kind := 'Warning'
  else
    Kind := 'Fatal Error';
  Result := '<' + AFile + ':' + IntToStr(ALine) + ':' + IntToStr(ACol) +
    '> ' + Kind + ' ' + PadZero2(LevelCode(ACode)) + ': ' +
    ErrText(ACode);
  if AInfo <> '' then
    Result := Result + ' ' + AInfo;
end;

end.
