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

  Port of element.hpp / tag.hpp and the element classes (hn, fn, p,
  ul, hpn, word, entity, ...). One unit holds the whole DOM, so
  element creation never needs a circular unit reference. Elements
  talk to the document only through IParseContext (dependency
  injection): TDocument implements it in document.pas and passes
  itself in, so elements.pas does not use document.pas.

  Milestone 4a scope: parsing into the DOM and interning words in
  the global dictionary. Cell encoding (buildText/buildLocalDict),
  TOC building and writing arrive in milestone 4b; the virtual
  BuildText hook below is a stub for now. Block tags other than
  :p, :ul/:li are recorded as errors and their attributes skipped;
  their content is then parsed as ordinary inline content.
}

unit elements;

interface

uses
  SysUtils, Generics.Collections, lexer, lexertags, gdict, cell, nls,
  util, outbuffer, index, controls, strings, codepage, errors;

type
  TPage = class;

  // Services elements need from the document, without depending on
  // the TDocument class. Implemented by TDocument (document.pas).
  IParseContext = interface
    function NextToken: TToken;
    // File name of the input currently being lexed ('' for strings);
    // captured on elements for the -x cross-reference listing.
    function SourceFileName: string;
    procedure RecordError(const AMessage: string);
    // Records a coded error (errors.pas) at AElement's position.
    procedure RecordCodedError(ACode: TErrCode; AElement: TElement;
      const AInfo: string);
    // Records a coded error at an explicit source position.
    procedure RecordCodedErrorAt(ACode: TErrCode; const AFile: string;
      ALine: Int; ACol: Int; const AInfo: string);
    // Intern a word in the global dictionary (no-op on duplicates).
    procedure AddToDict(const AText: string);
    // Look up a .nameit expansion by entity key, e.g. '&FOO.'.
    function NameitLookup(const AKey: string; var AExpansion: string): Boolean;
    // Push a .nameit expansion onto the input stack so the lexer
    // re-parses it in place (TableCol::parse in the C++).
    procedure PushExpansion(const AExpansion: string);
    // Resolve an entity key via the NLS table; False when unknown.
    function EntityChar(const AKey: string; var AChar: string): Boolean;
    // True when compiling an INF-style file (the -i switch):
    // heading/footnote ids and names are not interned into the
    // global dictionary and global indexes are not recorded.
    function IsInf: Boolean;
    // True when compiling v3 UTF-8 output (the -u switch).
    function IsUnicode: Boolean;
    // Length of S in output (encoded) bytes via the locale
    // converter, e.g. UTF-8 bytes in v3 mode.
    function EncodedLength(const S: string): Int;
    // Deepest heading level that starts a new page (default 3).
    function HeaderCutOff: Int;
    // Sets the heading cut-off (Hn toc= attribute, Document::
    // setHeaderCutOff in the C++).
    procedure SetHeaderCutOff(AValue: Int);
    // Register a .nameit command (lexer text after the '.nameit'
    // prefix, trailing '.' already stripped by the lexer).
    procedure DefineNameit(const ACommandText: string);
    // Global dictionary index of an interned word (after Build's
    // Convert call); raises when absent.
    function GlobalIndex(const AText: string): UInt16;
    // Records that the word with global index AIndex occurs on page
    // APage, for the full-text-search table.
    procedure MarkWordPage(AIndex: UInt16; APage: Int);
    // Registers an external database name for the db table;
    // False when the 255-entry limit is reached.
    function AddExtFile(const AName: string): Boolean;
    // Table index of a registered external database name.
    function ExtFileIndex(const AName: string): Byte;
    // Page (TOC) index for a res / id / name; -1 when unknown.
    function TocIndexByRes(ARes: UInt16): Int;
    function TocIndexById(const AKey: string): Int;
    // Records a cross-reference to a page definition for the -x
    // summary (Document::addXRef); records an error when the
    // target is not defined.
    procedure AddXRefByRes(ARes: UInt16; const AFile: string; ALine: Int);
    procedure AddXRefByKey(const AKey: string; const AFile: string;
      ALine: Int);
    // Creates and registers a new cell (used by TPage during Build).
    function CreateCell: TCell;
    // Ordered-list item letters (NLS olChars, default a-z).
    function OLChars: string;
    // Ordered-list closer for a nest level (NLS olClose1/2,
    // defaults '.' / ')').
    function OlClose(ALevel: Int): string;
    // Unordered-list bullet for a nest level (NLS ulItemId1..3,
    // cycled by level mod 3).
    function UlBullet(ALevel: Int): string;
    // Whether a :hide is currently open (Hide's static _hide
    // flag in the C++; :hide cannot nest).
    function HideActive: Boolean;
    procedure SetHideActive(AValue: Boolean);
    // Callout labels from the NLS table (defaults end in '&colon.').
    function NoteText: string;
    function WarningText: string;
    function CautionText: string;
    // Registers a font entry (deduplicated); returns its index,
    // recording an error and returning 0 when the 14-font limit is hit.
    function AddFont(const AFaceName: string; AHeight, AWidth,
      ACodePage: UInt16): Byte;
    // NLS reference word used by :hdref expansions.
    function ReferenceText: string;
    // Index registration (milestone 11): items are collected by the
    // document, resolved against the TOC in Build and written in
    // Write. AItem is TI1 / TICmd / TI2 respectively.
    procedure AddIndex(AItem: TElement);
    procedure AddICmd(AItem: TElement);
    procedure AddI2(AItem: TElement);
    procedure RegisterIndexId(const AKey: string; AItem: TElement);
    procedure AddSynonym(const AKey: string; AWords: TList<string>);
    // :hpN/:ehpN level stack (milestone 29, Hpn::_levelStack):
    // peek the enclosing level (0 when empty), push a new one,
    // or pop the top and return the new enclosing level.
    function HpnPeek: Int;
    procedure HpnPush(ALevel: Int);
    function HpnPop: Int;
    // Register an :artwork bitmap name for conversion in Build
    // (milestone 28), mirroring Document::addBitmap.
    procedure AddBitmap(const AName: string);
    // Bitmap image offset for an :artwork name within the image
    // blob written by Write; 0 when unknown or unconverted.
    function BitmapOffset(const AName: string): UInt32;
    // Push an .im imbedded file onto the input stack; records an
    // error (and parses on without it) when the file cannot be
    // opened.
    procedure PushImbed(const AFileName: string);
    // Push an :artwork linkfile onto the input stack, by bare
    // name (no search paths, as in pushFileInput); records an
    // error and parses on when the file cannot be opened.
    procedure PushLinkFile(const AFileName: string);
  end;

  TElement = class(TObject, IBuildable)
  protected
    FContext: IParseContext;
    FParent: TElement;
    FLine: Int;
    FCol: Int;
    FSourceFile: string;
    FChildren: TList<TElement>;
  public
    constructor Create(AContext: IParseContext; AParent: TElement;
      ALine: Int; ACol: Int);
    function Line: Int;
    function Col: Int;
    function SourceFile: string;
    function ChildCount: Int;
    function ChildAt(AIndex: Int): TElement;
    procedure AppendChild(AChild: TElement);
    function Parent: TElement;
    // Parses the element. ATok is the (already consumed) opening
    // token; returns the first token not consumed by this element.
    function Parse(ATok: TToken): TToken; virtual; abstract;
    // Adds this element (and, for containers, its children) to the
    // page's flat element list, mirroring Tag::linearize.
    procedure Linearize(APage: TPage; ARoot: Boolean); virtual;
    // Adds dict words to the page's current cell local dictionary.
    // ANeedNewCell is True when the dictionary is full (the caller
    // rolls over to a fresh cell and retries).
    procedure BuildLocalDict(APage: TPage; var ANeedNewCell: Boolean;
      var AToggleSpacing: Boolean); virtual;
    // Encodes this element into a cell.
    procedure BuildText(ACell: TCell); virtual;
  end;

  TTag = class(TElement)
  protected
    // Consumes attribute/flag tokens up to and including ttTagEnd,
    // returns the next token. Attribute/flag handling is a no-op
    // here; subclasses override for tags that define attributes.
    function ParseAttributes: TToken; virtual;
    // Consumes up to and including ttTagEnd without interpreting
    // anything (for bad/unsupported tags). Returns the next token.
    function SkipAttributes: TToken;
    // Tag::parseCleanup: report ATok (a tag not handled by the
    // caller) and skip only its attributes, leaving ATok on the
    // first token after the tag end. A bad tag reports as
    // undefined, anything else as out of context.
    procedure ParseCleanup(var ATok: TToken);
    // Tag::parseBlock: handles the block tags (plus :li/:lp, which
    // report ERR1_NOLIST) that a container accepts as children.
    // Returns True when ATok was handled; otherwise ATok is left
    // unconsumed for the caller's own switch.
    function ParseBlockChild(var ATok: TToken): Boolean;
    // Handles one inline token, updating ATok to the next token.
    // Returns False when ATok is a block tag the caller must
    // dispatch, or a nested heading / footnote page start.
    // :euserdoc is reported as handled without advancing ATok,
    // so container loops can exit on it.
    function ParseInline(var ATok: TToken): Boolean; virtual;
  public
    function Parse(ATok: TToken): TToken; override;
    procedure Linearize(APage: TPage; ARoot: Boolean); override;
  end;

  TTextWord = class(TTag)
  public
    Text: string;
    constructor Create(AContext: IParseContext; AParent: TElement;
      ALine: Int; ACol: Int; const AText: string);
    function Parse(ATok: TToken): TToken; override;
    procedure BuildLocalDict(APage: TPage; var ANeedNewCell: Boolean;
      var AToggleSpacing: Boolean); override;
    procedure BuildText(ACell: TCell); override;
  end;

  TPunctuation = class(TTag)
  public
    Text: string;
    constructor Create(AContext: IParseContext; AParent: TElement;
      ALine: Int; ACol: Int; const AText: string);
    function Parse(ATok: TToken): TToken; override;
    procedure BuildLocalDict(APage: TPage; var ANeedNewCell: Boolean;
      var AToggleSpacing: Boolean); override;
    procedure BuildText(ACell: TCell); override;
  end;

  TEntity = class(TTag)
  private
    // Resolved expansion text (.nameit) or single entity character
    // when it is a dict word; '' when neither applies.
    FExpansion: string;
    FDictText: string;
  public
    Text: string;
    constructor Create(AContext: IParseContext; AParent: TElement;
      ALine: Int; ACol: Int; const AText: string);
    function Parse(ATok: TToken): TToken; override;
    procedure BuildLocalDict(APage: TPage; var ANeedNewCell: Boolean;
      var AToggleSpacing: Boolean); override;
    procedure BuildText(ACell: TCell); override;
  end;

  THpn = class(TTag)
  private
    FLevel: Int;
    FPreviousLevel: Int;
    procedure AddLevelEscape(ACell: TCell; ALevel: Int; AValue: Int);
    function LevelValue(ALevel: Int): Int;
  public
    constructor Create(AContext: IParseContext; AParent: TElement;
      ALine: Int; ACol: Int; ALevel: Int);
    function Level: Int;
    function Parse(ATok: TToken): TToken; override;
    procedure BuildText(ACell: TCell); override;
  end;

  TEHpn = class(TTag)
  private
    FLevel: Int;
    FPreviousLevel: Int;
    procedure AddLevelEscape(ACell: TCell; ALevel: Int; AValue: Int);
    function LevelValue(ALevel: Int): Int;
  public
    constructor Create(AContext: IParseContext; AParent: TElement;
      ALine: Int; ACol: Int; ALevel: Int);
    function Level: Int;
    function Parse(ATok: TToken): TToken; override;
    procedure BuildText(ACell: TCell); override;
  end;

  TLinkType = (ltTopic, ltFootnote, ltLaunch, ltInform);

  TLink = class(TTag)
  private
    FRefId: string;
    FRes: UInt16;
    FDatabase: string;
    FObject: string;
    FData: string;
    FType: TLinkType;
    // Window geometry (Link::_origin/_size in the C++). Position
    // types: 0 = absolute char, 1 = relative percent, 2 = absolute
    // pixel, 3 = absolute points, 4 = dynamic; dynamic values:
    // left 1, right 2, top 4, bottom 8, center 16.
    FXPosType: Int;
    FXPos: UInt16;
    FYPosType: Int;
    FYPos: UInt16;
    FWidthType: Int;
    FWidth: UInt16;
    FHeightType: Int;
    FHeight: UInt16;
    // Panel group id (Link::_group).
    FGroup: UInt16;
    // Style bits (Link::_style.attrs), as in THn.
    FStyle: UInt16;
    // Hypergraphic hotspot (Link::_hspot).
    FHotX: UInt16;
    FHotY: UInt16;
    FHotCx: UInt16;
    FHotCy: UInt16;
    FDoGroup: Boolean;
    FDoOrigin: Boolean;
    FDoSize: Boolean;
    FDoStyle: Boolean;
    FAutomatic: Boolean;
    FChild: Boolean;
    FDependent: Boolean;
    FSplit: Boolean;
    FViewport: Boolean;
    FNoElink: Boolean;
    FHypergraphic: Boolean;
    function ParseAttributes: TToken; override;
    // Parses a numeric value with a c/%/x/p suffix (same layout
    // as THn.ParseUnitValue).
    function ParseUnitValue(const AValue: string; var ANumber: UInt32;
      var AType: Int): Boolean;
    function HotspotDefined(AHypergraphic: Boolean): Boolean;
    function HotspotSize: Int;
    procedure AddHotspot(ACell: TCell);
    procedure DoTopic(ACell: TCell);
    procedure DoFootnote(ACell: TCell);
    procedure DoLaunch(ACell: TCell);
    procedure DoInform(ACell: TCell);
  public
    function Parse(ATok: TToken): TToken; override;
    procedure BuildText(ACell: TCell); override;
    // Used by :hdref, which builds its link directly.
    procedure SetRefId(const ARefId: string);
    procedure SetRes(ARes: UInt16);
    procedure SetHypergraphic;
  end;

  TEndLink = class(TTag)
  public
    function Parse(ATok: TToken): TToken; override;
    procedure BuildText(ACell: TCell); override;
  end;

  TLm = class(TTag)
  private
    FMargin: Byte;
    function ParseAttributes: TToken; override;
  public
    function Parse(ATok: TToken): TToken; override;
    procedure BuildText(ACell: TCell); override;
  end;

  TRm = class(TTag)
  private
    FMargin: Byte;
    function ParseAttributes: TToken; override;
  public
    function Parse(ATok: TToken): TToken; override;
    procedure BuildText(ACell: TCell); override;
  end;

  // Inline tags with no 4a behaviour of their own (hide, ehide,
  // color, font, hdref, artlink, ...): attributes are skipped.
  TGenericTag = class(TTag)
  public
    function Parse(ATok: TToken): TToken; override;
  end;

  TP = class(TTag)
  public
    function Parse(ATok: TToken): TToken; override;
    procedure BuildText(ACell: TCell); override;
  end;

  // :lp as a direct child of :ol (Lp::buildText: set the left
  // margin, then END_PARAGRAPH). The indent comes from the parent
  // list: parent + 2 for :ul, parent + 3 for :ol, parent for :sl.
  TLp = class(TTag)
  private
    FIndent: Int;
  public
    constructor Create(AContext: IParseContext; AParent: TElement;
      ALine: Int; ACol: Int; AIndent: Int);
    function Parse(ATok: TToken): TToken; override;
    procedure BuildText(ACell: TCell); override;
  end;

  THn = class(TTag)
  private
    FLevel: Int;
    FRes: UInt16;
    FId: string;
    FName: string;
    FGlobal: Boolean;
    FTitle: string;
    // Window geometry (Hn::_origin/_size in the C++). Position
    // types: 0 = absolute char, 1 = relative percent, 2 = absolute
    // pixel, 3 = absolute points, 4 = dynamic; dynamic values:
    // left 1, right 2, top 4, bottom 8, center 16. Parsed and
    // validated, but the C++ never sets the etoc setPos/setSize
    // flags, so these are not serialized.
    FXPosType: Int;
    FXPos: UInt16;
    FYPosType: Int;
    FYPos: UInt16;
    FWidthType: Int;
    FWidth: UInt16;
    FHeightType: Int;
    FHeight: UInt16;
    // Panel group id (Hn::_group).
    FGroup: UInt16;
    // Style bits (Hn::_style.attrs): BORDER $0004, SIZEBORDER
    // $0008, HSCROLL $0010, VSCROLL $0020, TITLEBAR $0100,
    // SYSMENU $0200, MINMAX $0400.
    FStyle: UInt16;
    FTutorial: string;
    FExtended: Boolean;
    // Extended TOC flags word (Hn::_etoc.flags): setPos 1<<0,
    // setSize 1<<1, setView 1<<2, setStyle 1<<3, noSearch 1<<4,
    // noPrint 1<<5, setCtrl 1<<6, setTutor 1<<7, clear 1<<8,
    // setGroup 1<<10, isParent 1<<11.
    FEtcFlags: UInt16;
    FHidden: Boolean;
    // Upper-cased ctrlrefid value; resolved to a control group
    // index in BuildPageTOC (controls are built after parsing).
    FCtrlRefId: string;
    // Child windows opened by split links (Hn::_childTOCs);
    // FIsParent marks the etoc isParent flag (Hn::setIsParent).
    FIsParent: Boolean;
    FChildTOCs: TList<UInt16>;
    function ParseAttributes: TToken; override;
    // Parses a numeric value with a c/%/x/p suffix (same layout
    // as TAcViewport.ParseUnitValue).
    function ParseUnitValue(const AValue: string; var ANumber: UInt32;
      var AType: Int): Boolean;
  public
    constructor Create(AContext: IParseContext; AParent: TElement;
      ALine: Int; ACol: Int; ALevel: Int);
    function Level: Int;
    function Res: UInt16;
    function Id: string;
    function Name: string;
    function IsGlobal: Boolean;
    function TitleText: string;
    // id, falling back to name: the key index tags use when the
    // heading has no res.
    function ParentKey: string;
    function XPosType: Int;
    function XPos: UInt16;
    function YPosType: Int;
    function YPos: UInt16;
    function WidthType: Int;
    function Width: UInt16;
    function HeightType: Int;
    function Height: UInt16;
    function Group: UInt16;
    function Style: UInt16;
    function Extended: Boolean;
    function EtcFlags: UInt16;
    function Hidden: Boolean;
    function Tutorial: string;
    function CtrlRefId: string;
    function IsParent: Boolean;
    procedure SetIsParent;
    procedure AddChild(ATocIndex: UInt16);
    function ChildTOCs: TList<UInt16>;
    function Parse(ATok: TToken): TToken; override;
    procedure Linearize(APage: TPage; ARoot: Boolean); override;
    procedure BuildText(ACell: TCell); override;
  end;

  TFn = class(TTag)
  private
    FId: string;
    function ParseAttributes: TToken; override;
  public
    function Id: string;
    function Parse(ATok: TToken): TToken; override;
    procedure Linearize(APage: TPage; ARoot: Boolean); override;
  end;

  TUl = class(TTag)
  private
    FCompact: Boolean;
    FVeryCompact: Boolean;
    FEndUlSeen: Boolean;
    FNestLevel: Int;
    FIndent: Int;
    function ParseAttributes: TToken; override;
  public
    constructor Create(AContext: IParseContext; AParent: TElement;
      ALine: Int; ACol: Int; ANestLevel: Int; AIndent: Int);
    function Parse(ATok: TToken): TToken; override;
    procedure Linearize(APage: TPage; ARoot: Boolean); override;
  end;

  TUlLi = class(TTag)
  private
    FCompact: Boolean;
    FLevel: Int;
    FIndent: Int;
    FBulletText: string;
    FSingleChar: Boolean;
  public
    constructor Create(AContext: IParseContext; AParent: TElement;
      ALine: Int; ACol: Int; ANestLevel: Int; ACompact: Boolean;
      AIndent: Int);
    function Parse(ATok: TToken): TToken; override;
    procedure BuildLocalDict(APage: TPage; var ANeedNewCell: Boolean;
      var AToggleSpacing: Boolean); override;
    procedure BuildText(ACell: TCell); override;
  end;

  TEndUl = class(TTag)
  public
    function Parse(ATok: TToken): TToken; override;
    procedure BuildText(ACell: TCell); override;
  end;

  TOl = class(TTag)
  private
    FCompact: Boolean;
    FVeryCompact: Boolean;
    FEndOlSeen: Boolean;
    FNestLevel: Int;
    FIndent: Int;
    function ParseAttributes: TToken; override;
  public
    constructor Create(AContext: IParseContext; AParent: TElement;
      ALine: Int; ACol: Int; ANestLevel: Int; AIndent: Int);
    function Parse(ATok: TToken): TToken; override;
    procedure Linearize(APage: TPage; ARoot: Boolean); override;
  end;

  TOlLi = class(TTag)
  private
    FItemNumber: Int;
    FNumberText: string;
    FCloserText: string;
    FLevel: Int;
    FIndent: Int;
    FCompact: Boolean;
  public
    constructor Create(AContext: IParseContext; AParent: TElement;
      ALine: Int; ACol: Int; AItemNumber: Int; ANestLevel: Int;
      ACompact: Boolean; AIndent: Int);
    function NumberText: string;
    function CloserText: string;
    function Parse(ATok: TToken): TToken; override;
    procedure BuildLocalDict(APage: TPage; var ANeedNewCell: Boolean;
      var AToggleSpacing: Boolean); override;
    procedure BuildText(ACell: TCell); override;
  end;

  TEndOl = class(TTag)
  public
    function Parse(ATok: TToken): TToken; override;
    procedure BuildText(ACell: TCell); override;
  end;

  TSl = class(TTag)
  private
    FCompact: Boolean;
    FVeryCompact: Boolean;
    FEndSlSeen: Boolean;
    FNestLevel: Int;
    FIndent: Int;
    function ParseAttributes: TToken; override;
  public
    constructor Create(AContext: IParseContext; AParent: TElement;
      ALine: Int; ACol: Int; ANestLevel: Int; AIndent: Int);
    function Parse(ATok: TToken): TToken; override;
    procedure Linearize(APage: TPage; ARoot: Boolean); override;
  end;

  TSlLi = class(TTag)
  private
    FCompact: Boolean;
    FLevel: Int;
    FIndent: Int;
  public
    constructor Create(AContext: IParseContext; AParent: TElement;
      ALine: Int; ACol: Int; ACompact: Boolean; ANestLevel: Int;
      AIndent: Int);
    function Parse(ATok: TToken): TToken; override;
    procedure BuildText(ACell: TCell); override;
  end;

  TEndSl = class(TTag)
  public
    function Parse(ATok: TToken): TToken; override;
    procedure BuildText(ACell: TCell); override;
  end;

  TXmp = class(TTag)
  public
    function Parse(ATok: TToken): TToken; override;
    procedure BuildText(ACell: TCell); override;
  end;

  TEndXmp = class(TTag)
  public
    function Parse(ATok: TToken): TToken; override;
    procedure BuildText(ACell: TCell); override;
  end;

  THide = class(TTag)
  private
    FKeyPhrase: string;
    function ParseAttributes: TToken; override;
  public
    constructor Create(AContext: IParseContext; AParent: TElement;
      ALine: Int; ACol: Int);
    function Parse(ATok: TToken): TToken; override;
    procedure BuildText(ACell: TCell); override;
  end;

  TEndHide = class(TTag)
  public
    function Parse(ATok: TToken): TToken; override;
    procedure BuildText(ACell: TCell); override;
  end;

  TDl = class(TTag)
  private
    FTabSize: Int;
    FBreakage: Int; // 0 none, 1 fit, 2 all
    FCompact: Boolean;
    FEndDlSeen: Boolean;
    FNestLevel: Int;
    FIndent: Int;
    function ParseAttributes: TToken; override;
  public
    constructor Create(AContext: IParseContext; AParent: TElement;
      ALine: Int; ACol: Int; ANestLevel: Int; AIndent: Int);
    function Parse(ATok: TToken): TToken; override;
    procedure Linearize(APage: TPage; ARoot: Boolean); override;
  end;

  // :dthd / :ddhd header pair at the start of a :dl. DtHd emits
  // Lm(indent) + END_PARAGRAPH and records its text length;
  // DdHd emits Lm(indent + max(length, tsize)).
  TDtHd = class(TTag)
  private
    FIndent: Int;
    FTextLength: Int;
  public
    constructor Create(AContext: IParseContext; AParent: TElement;
      ALine: Int; ACol: Int; AIndent: Int);
    function Parse(ATok: TToken): TToken; override;
    procedure BuildText(ACell: TCell); override;
    function TextLength: Int;
  end;

  TDdHd = class(TTag)
  private
    FIndent: Int;
    FTabSize: Int;
  public
    constructor Create(AContext: IParseContext; AParent: TElement;
      ALine: Int; ACol: Int; AIndent: Int; ATabSize: Int);
    function Parse(ATok: TToken): TToken; override;
    procedure BuildText(ACell: TCell); override;
  end;

  // Inline :ddf res=: ESC 04 20 <word res>.
  TDdf = class(TTag)
  private
    FRes: UInt16;
    function ParseAttributes: TToken; override;
  public
    function Parse(ATok: TToken): TToken; override;
    procedure BuildText(ACell: TCell); override;
  end;

  TDt = class(TTag)
  private
    FIndent: Int;
    FTabSize: Int;
    FBreakage: Int;
    FCompact: Boolean;
    FTextLength: Int;
  public
    constructor Create(AContext: IParseContext; AParent: TElement;
      ALine: Int; ACol: Int; AIndent: Int; ATabSize: Int;
      ABreakage: Int; ACompact: Boolean);
    function Parse(ATok: TToken): TToken; override;
    procedure BuildText(ACell: TCell); override;
  end;

  TDd = class(TTag)
  private
    FIndent: Int;
    FTabSize: Int;
    FDoBreak: Boolean;
  public
    constructor Create(AContext: IParseContext; AParent: TElement;
      ALine: Int; ACol: Int; AIndent: Int; ATabSize: Int;
      ADoBreak: Boolean);
    function Parse(ATok: TToken): TToken; override;
    procedure BuildText(ACell: TCell); override;
  end;

  TEndDl = class(TTag)
  public
    function Parse(ATok: TToken): TToken; override;
    procedure BuildText(ACell: TCell); override;
  end;

  TParml = class(TTag)
  private
    FTabSize: Int;
    FBreakage: Int; // 0 none, 1 fit, 2 all (default, unlike :dl)
    FCompact: Boolean;
    FEndParmlSeen: Boolean;
    FNestLevel: Int;
    FIndent: Int;
    function ParseAttributes: TToken; override;
  public
    constructor Create(AContext: IParseContext; AParent: TElement;
      ALine: Int; ACol: Int; ANestLevel: Int; AIndent: Int);
    function Parse(ATok: TToken): TToken; override;
    procedure Linearize(APage: TPage; ARoot: Boolean); override;
  end;

  TPt = class(TTag)
  private
    FIndent: Int;
    FTabSize: Int;
    FBreakage: Int;
    FCompact: Boolean;
    FTextLength: Int;
  public
    constructor Create(AContext: IParseContext; AParent: TElement;
      ALine: Int; ACol: Int; AIndent: Int; ATabSize: Int;
      ABreakage: Int; ACompact: Boolean);
    function Parse(ATok: TToken): TToken; override;
    procedure BuildText(ACell: TCell); override;
  end;

  TPd = class(TTag)
  private
    FIndent: Int;
    FTabSize: Int;
    FDoBreak: Boolean;
  public
    constructor Create(AContext: IParseContext; AParent: TElement;
      ALine: Int; ACol: Int; AIndent: Int; ATabSize: Int;
      ADoBreak: Boolean);
    function Parse(ATok: TToken): TToken; override;
    procedure BuildText(ACell: TCell); override;
  end;

  TEndParml = class(TTag)
  public
    function Parse(ATok: TToken): TToken; override;
    procedure BuildText(ACell: TCell); override;
  end;

  // Shared base for :note, :warning and :caution: a synthetic
  // :hp2.<label>:ehp2. header followed by inline content.
  TCallout = class(TTag)
  private
    FLabelText: string;
  protected
    function DefaultLabel: string; virtual; abstract;
    function EndTagId: TTagId; virtual; abstract;
    // Literal text in the synthetic :hp2. header buffer between
    // the label and :ehp2. ('' when none).
    function HeaderSeparator: string; virtual;
    // Literal text after the header ('' when none).
    function AfterHeaderSeparator: string; virtual;
    function ParseAttributes: TToken; override;
    // C++ parseBlock + parseListBlock dispatch for a Warning/
    // Caution body token; False when the token is not handled.
    function ParseCalloutBlock(var ATok: TToken): Boolean;
  public
    function Parse(ATok: TToken): TToken; override;
  end;

  TNote = class(TCallout)
  protected
    function DefaultLabel: string; override;
    function EndTagId: TTagId; override;
    function AfterHeaderSeparator: string; override;
  end;

  TWarning = class(TCallout)
  protected
    function DefaultLabel: string; override;
    function EndTagId: TTagId; override;
    function HeaderSeparator: string; override;
  end;

  TEndWarning = class(TTag)
  public
    function Parse(ATok: TToken): TToken; override;
    procedure BuildText(ACell: TCell); override;
  end;

  TCaution = class(TCallout)
  protected
    function DefaultLabel: string; override;
    function EndTagId: TTagId; override;
    function AfterHeaderSeparator: string; override;
  end;

  TEndCaution = class(TTag)
  public
    function Parse(ATok: TToken): TToken; override;
    procedure BuildText(ACell: TCell); override;
  end;

  // :nt (note text): an :hp2 header paragraph, a two-space run
  // and NtLm, then inline/block content until :ent or a heading.
  TNt = class(TTag)
  private
    FLabelText: string;
    function ParseAttributes: TToken; override;
  public
    function Parse(ATok: TToken): TToken; override;
  end;

  // The two-space WhiteSpace after the :nt header paragraph:
  // one SPACE byte (the _col == 1 encoding).
  TNtSpace = class(TTag)
  public
    procedure BuildText(ACell: TCell); override;
  end;

  TNtLm = class(TTag)
  public
    procedure BuildText(ACell: TCell); override;
  end;

  TEndNt = class(TTag)
  public
    function Parse(ATok: TToken): TToken; override;
    procedure BuildText(ACell: TCell); override;
  end;

  TLines = class(TTag)
  private
    FAlignment: Byte;
    function ParseAttributes: TToken; override;
  public
    function Parse(ATok: TToken): TToken; override;
    procedure BuildText(ACell: TCell); override;
  end;

  TEndLines = class(TTag)
  public
    function Parse(ATok: TToken): TToken; override;
    procedure BuildText(ACell: TCell); override;
  end;

  TFont = class(TTag)
  private
    FIndex: Byte;
    function ParseAttributes: TToken; override;
  public
    function Parse(ATok: TToken): TToken; override;
    procedure BuildText(ACell: TCell); override;
  end;

  TColor = class(TTag)
  private
    FForeground: Byte;
    FBackground: Byte;
    FSetForeground: Boolean;
    FSetBackground: Boolean;
    function ParseAttributes: TToken; override;
    function ParseColorName(const AName: string; ALine, ACol: Int): Byte;
  public
    function Parse(ATok: TToken): TToken; override;
    procedure BuildText(ACell: TCell); override;
  end;

  // Index tags: parsed as children of the enclosing heading but
  // never linearized into cells. TOC resolution and writing happen
  // in TDocument.Build / Write (mirroring I1::buildIndex / I1::write).
  TI1 = class(TTag)
  private
    FItem: TIndexItem;
    FSecondaries: TList<TIndexItem>;
    FSynRoots: TList<string>;
    FParentRes: UInt16;
    FParentId: string;
  public
    Text: string;
    constructor Create(AContext: IParseContext; AParent: TElement;
      ALine: Int; ACol: Int);
    procedure SetParent(ARes: UInt16; const AId: string);
    function Parse(ATok: TToken): TToken; override;
    procedure Linearize(APage: TPage; ARoot: Boolean); override;
    procedure BuildIndex;
    procedure AddSecondary(AItem: TIndexItem);
    procedure ClearSecondaries;
    function SecondaryCount: Int;
    function Item: TIndexItem;
    function SynRoots: TList<string>;
    function SecondaryItems: TList<TIndexItem>;
  end;

  TI2 = class(TTag)
  private
    FItem: TIndexItem;
    FRefId: string;
    FParentRes: UInt16;
    FParentId: string;
  public
    Text: string;
    constructor Create(AContext: IParseContext; AParent: TElement;
      ALine: Int; ACol: Int);
    procedure SetParent(ARes: UInt16; const AId: string);
    function Parse(ATok: TToken): TToken; override;
    procedure Linearize(APage: TPage; ARoot: Boolean); override;
    procedure ResolveToc;
    function RefId: string;
    function Item: TIndexItem;
  end;

  TICmd = class(TTag)
  private
    FItem: TIndexItem;
    FParentRes: UInt16;
    FParentId: string;
  public
    Text: string;
    constructor Create(AContext: IParseContext; AParent: TElement;
      ALine: Int; ACol: Int);
    procedure SetParent(ARes: UInt16; const AId: string);
    function Parse(ATok: TToken): TToken; override;
    procedure Linearize(APage: TPage; ARoot: Boolean); override;
    procedure BuildIndex;
    function Item: TIndexItem;
  end;

  TISyn = class(TTag)
  private
    FRoot: string;
    FWords: TList<string>;
  public
    constructor Create(AContext: IParseContext; AParent: TElement;
      ALine: Int; ACol: Int);
    function Parse(ATok: TToken): TToken; override;
    procedure Linearize(APage: TPage; ARoot: Boolean); override;
  end;

  // :hdref desugars to :link reftype=hd <target> + reference word
  // + :elink, exactly as the C++ builds the synthetic input.
  THdref = class(TTag)
  public
    function Parse(ATok: TToken): TToken; override;
  end;

  // :cgraphic / :ecgraphic: monospaced graphic block. Begin
  // emits ESC 02 0B, end emits ESC 02 0C.
  // :acviewport: embedded object viewport. Position/size
  // types mirror ExtTocEntry::Position (0 char, 1 percent,
  // 2 pixel, 3 points, 4 dynamic).
  TAcViewport = class(TTag)
  private
    FObjectId: UInt16;
    FObjectName: string;
    FDll: string;
    FObjectInfo: string;
    FDoOrigin: Boolean;
    FDoSize: Boolean;
    FXPosType: Int;
    FYPosType: Int;
    FXPos: UInt16;
    FYPos: UInt16;
    FWidthType: Int;
    FHeightType: Int;
    FWidth: UInt16;
    FHeight: UInt16;
    function ParseAttributes: TToken; override;
    function ParseUnitValue(const AValue: string; var ANumber: UInt32;
      var AType: Int): Boolean;
  public
    function Parse(ATok: TToken): TToken; override;
    procedure BuildText(ACell: TCell); override;
    function ObjectId: UInt16;
    function ObjectName: string;
    function Dll: string;
    function ObjectInfo: string;
  end;

  TCGraphic = class(TTag)
  public
    function Parse(ATok: TToken): TToken; override;
    procedure BuildText(ACell: TCell); override;
  end;

  TECGraphic = class(TTag)
  public
    function Parse(ATok: TToken): TToken; override;
    procedure BuildText(ACell: TCell); override;
  end;

  // :artwork: a bitmap image (optionally a hypergraphic when
  // followed by :artlink or given linkfile=). Names register via
  // AddBitmap and are converted by TDocument.MakeBitmaps.
  TArtwork = class(TTag)
  private
    FName: string;
    FLinkFile: string;
    FFlags: Byte;
    FHypergraphic: Boolean;
    function ParseAttributes: TToken; override;
  public
    function Parse(ATok: TToken): TToken; override;
    procedure BuildText(ACell: TCell); override;
  end;

  // :artlink / :eartlink: a run of :link children bound to the
  // preceding :artwork.
  TArtlink = class(TTag)
  public
    function Parse(ATok: TToken): TToken; override;
  end;

  TEndArtlink = class(TTag)
  public
    function Parse(ATok: TToken): TToken; override;
  end;

  // A whitespace token inside a LITERAL tag (:fig/:figcap):
  // the C++ WhiteSpace node with Tag::LITERAL handling. A
  // newline token (_spaces = 0) encodes LINE_BREAK; a run of
  // spaces encodes SPACE bytes, toggle-wrapping an odd
  // remainder or an even run not at column 1.
  TWhiteSpace = class(TTag)
  private
    FSpaces: Byte;
    FNewLine: Boolean;
  public
    constructor Create(AContext: IParseContext; AParent: TElement;
      ALine: Int; ACol: Int; const AText: string);
    function Parse(ATok: TToken): TToken; override;
    procedure BuildText(ACell: TCell); override;
  end;

  TFig = class(TTag)
  public
    function Parse(ATok: TToken): TToken; override;
    procedure BuildText(ACell: TCell); override;
  end;

  TEndFig = class(TTag)
  public
    function Parse(ATok: TToken): TToken; override;
    procedure BuildText(ACell: TCell); override;
  end;

  TFigcap = class(TTag)
  public
    function Parse(ATok: TToken): TToken; override;
  end;

  // :ctrldef collects :pbutton/:ctrl definitions before the first
  // heading; Build resolves them into the controls section.
  TCtrlDef = class(TTag)
  public
    function Parse(ATok: TToken): TToken; override;
    procedure Build(AControls: TControls);
  end;

  TPButton = class(TTag)
  private
    FId: string;
    FRes: UInt16;
    FText: string;
  public
    function Parse(ATok: TToken): TToken; override;
    procedure Build(AControls: TControls);
  end;

  TCtrl = class(TTag)
  private
    FCtrlId: string;
    FControls: string;
    FPage: Boolean;
    FCoverpage: Boolean;
  public
    function Parse(ATok: TToken): TToken; override;
    procedure Build(AControls: TControls);
  end;

  // A table: :table / :row. / :c. cells, formatted at compile
  // time into bordered lines of fixed-width columns. Rules bits:
  // 1 = horizontal, 2 = vertical, 3 = both. Frame: 0 none,
  // 1 rules, 2 box (defaults: both / box).
  TTable = class(TTag)
  private
    FColWidths: TList<Byte>;
    FRules: Byte;
    FFrame: Byte;
    function ParseAttributes: TToken; override;
    procedure TbBorder(ABottom: Boolean);
    procedure RowRule;
    function BorderChar(const AName: string): string;
  public
    constructor Create(AContext: IParseContext; AParent: TElement;
      ALine: Int; ACol: Int);
    function Parse(ATok: TToken): TToken; override;
    procedure BuildText(ACell: TCell); override;
    function RowCount: Int;
    function RowAt(AIndex: Int): TTableRow;
  end;

  TEndTable = class(TTag)
  public
    function Parse(ATok: TToken): TToken; override;
    procedure BuildText(ACell: TCell); override;
  end;

  TTableRow = class(TTag)
  private
    FColWidths: TList<Byte>;
    FRules: Byte;
    FFrame: Byte;
    FColumns: TList<TTableCol>;
    function BorderChar(const AName: string): string;
    function SpaceRun(ACount: Int): string;
  public
    constructor Create(AContext: IParseContext; AParent: TElement;
      ALine: Int; ACol: Int; AColWidths: TList<Byte>;
      ARules: Byte; AFrame: Byte);
    function Parse(ATok: TToken): TToken; override;
    procedure Linearize(APage: TPage; ARoot: Boolean); override;
    function ColumnCount: Int;
    function ColumnAt(AIndex: Int): TTableCol;
  end;

  TTableCol = class(TTag)
  private
    FColWidth: Byte;
    FData: TList<TList<TElement>>;
    procedure AppendToCurrent(AEl: TElement);
    procedure StartNewLine(var ASpaces: Int; var ACellLine: Int);
    function SpaceRun(ACount: Int): string;
    function GatherCompound(ATok: TToken; var AText: string;
      var ANextIsPunct: Boolean): TToken;
  public
    constructor Create(AContext: IParseContext; AParent: TElement;
      ALine: Int; ACol: Int; AWidth: Byte);
    function Parse(ATok: TToken): TToken; override;
    function RowCount: Int;
    function RowData(AIndex: Int): TList<TElement>;
  end;

  // The .br command inside tables: a plain line break.
  // The .ce command: a centered line of words/entities/
  // punctuation terminated by a line break.
  TCeCmd = class(TTag)
  public
    function Parse(ATok: TToken): TToken; override;
    procedure BuildText(ACell: TCell); override;
  end;

  TBrCmd = class(TTag)
  public
    function Parse(ATok: TToken): TToken; override;
    procedure BuildText(ACell: TCell); override;
  end;

  // :docprof (document profile): toc cutoff, object name/dll/info
  // strings and the control area. The toc cutoff applies as soon
  // as the tag is parsed; the rest is built with the document.
  TDocProf = class(TTag)
  private
    FHeaderCutOff: Int;
    FObjName: string;
    FDll: string;
    FObjInfo: string;
    FArea: Byte; // 0 none, 1 coverpage, 2 page, 3 both
  public
    constructor Create(AContext: IParseContext; AParent: TElement;
      ALine: Int; ACol: Int);
    function Parse(ATok: TToken): TToken; override;
    procedure Build(AControls: TControls; AStrings: TStringTable);
    function HeaderCutOff: Int;
  end;

  // A compiled page: the head element (THn or TFn), its flat element
  // list, TOC data and the indexes of its cells.
  TPage = class
  private
    FHead: TElement;
    FContext: IParseContext;
    FIndex: Int;
    FTitle: string;
    FTocFlags: Byte;
    // Extended TOC data (from the page's :hN heading): flags word
    // as in THn.EtcFlags, and the resolved control group index
    // (0-based group index + 1) written when the setCtrl flag is set.
    FExtended: Boolean;
    FEtcFlags: UInt16;
    FCtrlRefId: UInt16;
    // Child window TOC indexes (split links), written by
    // WriteChildren into the child-pages table.
    FChildren: TList<UInt16>;
    FElements: TList<TElement>;
    FCells: TList<UInt16>;
    FCurrentCell: TCell;
    FConverter: TCodePage;
    // TOC entry size computed by Write (after title truncation);
    // -1 until then. Page::write caches _toc.hdrsize the same way.
    FComputedTocSize: Int;
    function ConvertText(const S: string): string;
    // TOC entry size without the title: the 3-byte TOC header,
    // the extended flags/control words, and the cell indexes.
    function TocBaseSize: Int;
  public
    constructor Create(AHead: TElement; AContext: IParseContext);
    property Head: TElement read FHead;
    function Index: Int;
    procedure SetIndex(AIndex: Int);
    function Title: string;
    procedure SetTitle(const ATitle: string);
    procedure SetConverter(AConverter: TCodePage);
    function TocFlags: Byte;
    procedure SetTocFlags(AFlags: Byte);
    function Extended: Boolean;
    procedure SetExtended(AExtended: Boolean);
    function EtcFlags: UInt16;
    procedure SetEtcFlags(AFlags: UInt16);
    function CtrlRefId: UInt16;
    procedure SetCtrlRefId(ARefId: UInt16);
    procedure SetChildren(AChildren: TList<UInt16>);
    // Writes the child-pages entry (size byte, parent index word,
    // child index words); returns 0 when there are no children.
    function WriteChildren(AOut: TOutBuffer): UInt32;
    function CellCount: Int;
    function CellIndexAt(AIndex: Int): UInt16;
    function TocSize: Int;
    function CurrentCell: TCell;
    // Adds an element to this page's flat list (Page::addElement).
    procedure AddElement(AElement: TElement);
    // Adds a global dict index to the current cell's local
    // dictionary; True when the dictionary is full.
    function AddTextToLD(AIndex: UInt16): Boolean;
    procedure Linearize;
    procedure BuildLocalDictionary;
    // Writes the TOC entry (flags, cell indexes, title).
    // Returns the start position.
    function Write(AOut: TOutBuffer): UInt32;
  end;

implementation

constructor TElement.Create(AContext: IParseContext; AParent: TElement;
  ALine: Int; ACol: Int);
begin
  inherited Create();
  FContext := AContext;
  FParent := AParent;
  FLine := ALine;
  FCol := ACol;
  FSourceFile := AContext.SourceFileName();
  FChildren := TList<TElement>.Create();
end;

function TElement.Line: Int;
begin
  Result := FLine;
end;

function TElement.Col: Int;
begin
  Result := FCol;
end;

function TElement.SourceFile: string;
begin
  Result := FSourceFile;
end;

function TElement.ChildCount: Int;
begin
  Result := FChildren.Count;
end;

function TElement.ChildAt(AIndex: Int): TElement;
begin
  Result := FChildren.Items[AIndex];
end;

procedure TElement.AppendChild(AChild: TElement);
begin
  FChildren.Add(AChild);
end;

function TElement.Parent: TElement;
begin
  Result := FParent;
end;

procedure TElement.Linearize(APage: TPage; ARoot: Boolean);
begin
  APage.AddElement(Self);
end;

procedure TElement.BuildLocalDict(APage: TPage; var ANeedNewCell: Boolean;
  var AToggleSpacing: Boolean);
begin
  ANeedNewCell := False;
  AToggleSpacing := False;
end;

procedure TElement.BuildText(ACell: TCell);
begin
  // Leaf elements with no cell encoding (headings, containers
  // handled by their children).
end;

procedure TTag.Linearize(APage: TPage; ARoot: Boolean);
var
  I: Int;
begin
  APage.AddElement(Self);
  for I := 0 to FChildren.Count - 1 do
    FChildren.Items[I].Linearize(APage, False);
end;

function TTag.Parse(ATok: TToken): TToken;
begin
  Result := ParseAttributes();
end;

function TTag.ParseAttributes: TToken;
var
  Tok: TToken;
begin
  // Tag::parseAttributes in the C++: a tag that takes no
  // attributes reports ERR1_NOATTR for attributes/flags and
  // ERR1_TAGSYNTAX for anything else (fatal on error tag/EOF).
  Tok := FContext.NextToken();
  while Tok.Kind <> ttTagEnd do
  begin
    if Tok.Kind = ttAttribute then
      FContext.RecordCodedErrorAt(ERR1_NOATTR, FContext.SourceFileName(),
        Tok.Line, Tok.Col, Tok.Text)
    else if Tok.Kind = ttFlag then
      FContext.RecordCodedErrorAt(ERR1_NOATTR, FContext.SourceFileName(),
        Tok.Line, Tok.Col, Tok.Text)
    else if Tok.Kind = ttErrorTag then
      raise Exception.Create('Syntax error in tag at line ' +
        IntToStr(Tok.Line))
    else if Tok.Kind = ttEnd then
      raise Exception.Create('Unexpected end of input in tag')
    else
      FContext.RecordCodedErrorAt(ERR1_TAGSYNTAX,
        FContext.SourceFileName(), Tok.Line, Tok.Col, Tok.Text);
    Tok := FContext.NextToken();
  end;
  Result := FContext.NextToken();
end;

function TTag.SkipAttributes: TToken;
var
  Tok: TToken;
begin
  Tok := FContext.NextToken();
  while Tok.Kind <> ttTagEnd do
  begin
    if Tok.Kind = ttErrorTag then
      raise Exception.Create('Syntax error in tag at line ' +
        IntToStr(Tok.Line))
    else if Tok.Kind = ttEnd then
      raise Exception.Create('Unexpected end of input in tag')
    else
      Tok := FContext.NextToken();
  end;
  Result := FContext.NextToken();
end;

procedure TTag.ParseCleanup(var ATok: TToken);
begin
  if ATok.TagId = utBadTag then
    FContext.RecordCodedErrorAt(ERR1_TAGNOTDEF, FContext.SourceFileName(),
      ATok.Line, ATok.Col, ATok.Text)
  else
    FContext.RecordCodedErrorAt(ERR1_TAGCONTEXT,
      FContext.SourceFileName(), ATok.Line, ATok.Col, ATok.Text);
  while ATok.Kind <> ttTagEnd do
  begin
    if ATok.Kind = ttErrorTag then
      raise Exception.Create('Syntax error in tag at line ' +
        IntToStr(ATok.Line))
    else if ATok.Kind = ttEnd then
      raise Exception.Create('Unexpected end of input in tag')
    else
      ATok := FContext.NextToken();
  end;
  ATok := FContext.NextToken();
end;

function TTag.ParseBlockChild(var ATok: TToken): Boolean;
var
  Child: TElement;
begin
  Result := False;
  if ATok.Kind <> ttTag then
    Exit;
  case ATok.TagId of
    utP:
      Child := TP.Create(FContext, Self, ATok.Line, ATok.Col);
    utXMP:
      Child := TXmp.Create(FContext, Self, ATok.Line, ATok.Col);
    utEXMP:
      Child := TEndXmp.Create(FContext, Self, ATok.Line, ATok.Col);
    utFig:
      Child := TFig.Create(FContext, Self, ATok.Line, ATok.Col);
    utEFig:
      Child := TEndFig.Create(FContext, Self, ATok.Line, ATok.Col);
    utNT:
      Child := TNt.Create(FContext, Self, ATok.Line, ATok.Col);
    utENT:
      Child := TEndNt.Create(FContext, Self, ATok.Line, ATok.Col);
    utLINES:
      Child := TLines.Create(FContext, Self, ATok.Line, ATok.Col);
    utELINES:
      Child := TEndLines.Create(FContext, Self, ATok.Line, ATok.Col);
    utNOTE:
      Child := TNote.Create(FContext, Self, ATok.Line, ATok.Col);
    utWARNING:
      Child := TWarning.Create(FContext, Self, ATok.Line, ATok.Col);
    utEWARNING:
      Child := TEndWarning.Create(FContext, Self, ATok.Line, ATok.Col);
    utCAUTION:
      Child := TCaution.Create(FContext, Self, ATok.Line, ATok.Col);
    utECAUTION:
      Child := TEndCaution.Create(FContext, Self, ATok.Line, ATok.Col);
    utTABLE:
      Child := TTable.Create(FContext, Self, ATok.Line, ATok.Col);
    utETABLE:
      Child := TEndTable.Create(FContext, Self, ATok.Line, ATok.Col);
    utACVIEWPORT:
      Child := TAcViewport.Create(FContext, Self, ATok.Line, ATok.Col);
    utCGRAPHIC:
      Child := TCGraphic.Create(FContext, Self, ATok.Line, ATok.Col);
    utECGRAPHIC:
      Child := TECGraphic.Create(FContext, Self, ATok.Line, ATok.Col);
    utLI, utLP:
      begin
        // parseBlock: a stray :li/:lp is an error, skipped to
        // after the tag end.
        FContext.RecordCodedErrorAt(ERR1_NOLIST,
          FContext.SourceFileName(), ATok.Line, ATok.Col, ATok.Text);
        ATok := SkipAttributes();
        Result := True;
        Exit;
      end;
  else
    Exit;
  end;
  AppendChild(Child);
  ATok := Child.Parse(ATok);
  Result := True;
end;

function IsPunctByte(B: Int32): Boolean;
begin
  Result := ((B >= Ord('!')) and (B <= Ord('/'))) or
            ((B >= Ord(':')) and (B <= Ord('@'))) or
            ((B >= Ord('[')) and (B <= Ord('`'))) or
            ((B >= Ord('{')) and (B <= Ord('~')));
end;

function IsWordByte(B: Int32): Boolean;
begin
  Result := ((B >= Ord('a')) and (B <= Ord('z'))) or
            ((B >= Ord('A')) and (B <= Ord('Z'))) or
            ((B >= Ord('0')) and (B <= Ord('9')));
end;

// Repeats ACh ACount times (table border fills, as in the C++
// std::wstring( width, ch )).
function CharRun(const ACh: string; ACount: Int): string;
var
  I: Int;
begin
  Result := '';
  for I := 1 to ACount do
    Result := Result + ACh;
end;

// std::wcstoul( S, 0, 10 ) truncated to a byte: skips leading
// whitespace, accepts an optional sign, takes the leading digit
// run (0 when there is none); a negative value wraps modulo 256.
function WcstoulByte(const S: string): Byte;
var
  I: Int;
  Neg: Boolean;
  Low: UInt64;
begin
  I := 0;
  Neg := False;
  while (I < Length(S)) and
        ((OrdAt(S, I) = Ord(' ')) or (OrdAt(S, I) = Ord(#9)) or
         (OrdAt(S, I) = Ord(#10)) or (OrdAt(S, I) = Ord(#13))) do
    Inc(I);
  if (I < Length(S)) and
     ((OrdAt(S, I) = Ord('+')) or (OrdAt(S, I) = Ord('-'))) then
  begin
    Neg := OrdAt(S, I) = Ord('-');
    Inc(I);
  end;
  Low := 0;
  while (I < Length(S)) and (OrdAt(S, I) >= Ord('0')) and
        (OrdAt(S, I) <= Ord('9')) do
  begin
    Low := (Low * 10 + UInt64(OrdAt(S, I) - Ord('0'))) mod 256;
    Inc(I);
  end;
  if Neg then
    Low := (256 - Low) mod 256;
  Result := Byte(Low);
end;

// std::wcstoul( S, 0, 10 ) truncated to a word: as WcstoulByte,
// but modulo 65536 (a negative value wraps, e.g. '-1' -> 65535).
function WcstoulWord(const S: string): UInt16;
var
  I: Int;
  Neg: Boolean;
  Low: UInt64;
begin
  I := 0;
  Neg := False;
  while (I < Length(S)) and
        ((OrdAt(S, I) = Ord(' ')) or (OrdAt(S, I) = Ord(#9)) or
         (OrdAt(S, I) = Ord(#10)) or (OrdAt(S, I) = Ord(#13))) do
    Inc(I);
  if (I < Length(S)) and
     ((OrdAt(S, I) = Ord('+')) or (OrdAt(S, I) = Ord('-'))) then
  begin
    Neg := OrdAt(S, I) = Ord('-');
    Inc(I);
  end;
  Low := 0;
  while (I < Length(S)) and (OrdAt(S, I) >= Ord('0')) and
        (OrdAt(S, I) <= Ord('9')) do
  begin
    Low := (Low * 10 + UInt64(OrdAt(S, I) - Ord('0'))) mod 65536;
    Inc(I);
  end;
  if Neg then
    Low := (65536 - Low) mod 65536;
  Result := UInt16(Low);
end;

// Left margin for a list nested inside a list with left margin
// AParentIndent: 4 when the parent indent is 1, otherwise the
// parent indent + 3 -- or + 4 when the parent is a :sl
// (Ul/Ol/Dl/Parml/Sl::parse in the C++).
function NestedIndent(AParentIndent: Int; AFromSl: Boolean): Int;
begin
  if AParentIndent = 1 then
    Result := 4
  else if AFromSl then
    Result := AParentIndent + 4
  else
    Result := AParentIndent + 3;
end;

// std::wcstoul( S + AStart, &end, 10 ) truncated to a word, with
// AEnd set to the index just past the digit run. When no digit is
// consumed AEnd is AStart (wcstoul's endptr rule).
procedure WcstoulAt(const S: string; AStart: Int; var AValue: UInt16;
  var AEnd: Int);
var
  I: Int;
  Neg: Boolean;
  Low: UInt64;
  Digits: Int;
begin
  I := AStart;
  Neg := False;
  Digits := 0;
  while (I < Length(S)) and
        ((OrdAt(S, I) = Ord(' ')) or (OrdAt(S, I) = Ord(#9)) or
         (OrdAt(S, I) = Ord(#10)) or (OrdAt(S, I) = Ord(#13))) do
    Inc(I);
  if (I < Length(S)) and
     ((OrdAt(S, I) = Ord('+')) or (OrdAt(S, I) = Ord('-'))) then
  begin
    Neg := OrdAt(S, I) = Ord('-');
    Inc(I);
  end;
  Low := 0;
  while (I < Length(S)) and (OrdAt(S, I) >= Ord('0')) and
        (OrdAt(S, I) <= Ord('9')) do
  begin
    Low := (Low * 10 + UInt64(OrdAt(S, I) - Ord('0'))) mod 65536;
    Inc(I);
    Inc(Digits);
  end;
  if Digits = 0 then
  begin
    AValue := 0;
    AEnd := AStart;
  end
  else
  begin
    if Neg then
      Low := (65536 - Low) mod 65536;
    AValue := UInt16(Low);
    AEnd := I;
  end;
end;

// std::wcstoul( S, &end, 10 ) followed by a *end unit check, as in
// Hn/Link/AcViewport::parseAttributes: leading whitespace and a sign
// are accepted, the digit run may be empty (endptr then stays at
// S[0]), junk after the unit character is ignored, and the number
// is truncated to a word. AType: 0 = 'c', 1 = '%', 2 = 'x', 3 = 'p'.
function WcstoulUnit(const S: string; var ANumber: UInt32;
  var AType: Int): Boolean;
var
  I: Int;
  Neg: Boolean;
  Low: UInt64;
  Digits: Int;
  UnitByte: Byte;
begin
  Result := False;
  ANumber := 0;
  AType := 0;
  I := 0;
  Neg := False;
  Digits := 0;
  while (I < Length(S)) and
        ((OrdAt(S, I) = Ord(' ')) or (OrdAt(S, I) = Ord(#9)) or
         (OrdAt(S, I) = Ord(#10)) or (OrdAt(S, I) = Ord(#13))) do
    Inc(I);
  if (I < Length(S)) and
     ((OrdAt(S, I) = Ord('+')) or (OrdAt(S, I) = Ord('-'))) then
  begin
    Neg := OrdAt(S, I) = Ord('-');
    Inc(I);
  end;
  Low := 0;
  while (I < Length(S)) and (OrdAt(S, I) >= Ord('0')) and
        (OrdAt(S, I) <= Ord('9')) do
  begin
    Low := (Low * 10 + UInt64(OrdAt(S, I) - Ord('0'))) mod 65536;
    Inc(I);
    Inc(Digits);
  end;
  if Digits = 0 then
  begin
    // wcstoul leaves endptr at the start of the string.
    if Length(S) = 0 then
      Exit;
    UnitByte := OrdAt(S, 0);
  end
  else
  begin
    if Neg then
      Low := (65536 - Low) mod 65536;
    ANumber := UInt32(UInt16(Low));
    if I >= Length(S) then
      Exit;
    UnitByte := OrdAt(S, I);
  end;
  case UnitByte of
    Ord('c'): AType := 0;
    Ord('%'): AType := 1;
    Ord('x'): AType := 2;
    Ord('p'): AType := 3;
  else
    Exit;
  end;
  Result := True;
end;

// Intern each maximal run of word characters in a .nameit
// expansion (e.g. 'Bar' -> one dict word). Nested entities in
// expansions are deferred to milestone 4b.
procedure AddExpandedWords(AContext: IParseContext; const AExpansion: string);
var
  B: Byte;
  Word: string;
begin
  Word := '';
  for B in AExpansion do
  begin
    if IsWordByte(B) then
      Word := Word + Chr(B)
    else if Word <> '' then
    begin
      AContext.AddToDict(Word);
      Word := '';
    end;
  end;
  if Word <> '' then
    AContext.AddToDict(Word);
end;

function TTag.ParseInline(var ATok: TToken): Boolean;
var
  Child: TElement;
begin
  Result := True;
  case ATok.Kind of
    ttWord:
      begin
        Child := TTextWord.Create(FContext, Self, ATok.Line, ATok.Col,
          ATok.Text);
        AppendChild(Child);
        ATok := Child.Parse(ATok);
      end;
    ttPunctuation:
      begin
        Child := TPunctuation.Create(FContext, Self, ATok.Line, ATok.Col,
          ATok.Text);
        AppendChild(Child);
        ATok := Child.Parse(ATok);
      end;
    ttEntity:
      begin
        Child := TEntity.Create(FContext, Self, ATok.Line, ATok.Col,
          ATok.Text);
        AppendChild(Child);
        ATok := Child.Parse(ATok);
      end;
    ttWhitespace:
      // Whitespace is not a DOM node in 4a (the C++ WhiteSpace
      // nodes only affect cell spacing, handled in 4b).
      ATok := FContext.NextToken();
    ttCommand:
      begin
        if ATok.CmdId = cmdNameit then
        begin
          FContext.DefineNameit(ATok.Text);
          ATok := FContext.NextToken();
        end
        else if ATok.CmdId = cmdBreak then
        begin
          Child := TBrCmd.Create(FContext, Self, ATok.Line, ATok.Col);
          AppendChild(Child);
          ATok := Child.Parse(ATok);
        end
        else if ATok.CmdId = cmdCenter then
        begin
          Child := TCeCmd.Create(FContext, Self, ATok.Line, ATok.Col);
          AppendChild(Child);
          ATok := Child.Parse(ATok);
        end
        else if ATok.CmdId = cmdImbed then
        begin
          FContext.PushImbed(ATok.Text);
          ATok := FContext.NextToken();
        end
        else if ATok.CmdId = cmdBad then
        begin
          FContext.RecordError('Unknown command at line ' +
            IntToStr(ATok.Line));
          ATok := FContext.NextToken();
        end
        else
          // .* comments have no DOM effect here.
          ATok := FContext.NextToken();
      end;
    ttTag:
      begin
        if ATok.TagId = utEUserDoc then
          // Leave ATok alone: container loops exit on this.
          Exit(True)
        else if ATok.TagId = utBadTag then
        begin
          FContext.RecordError('Undefined tag ' + ATok.Text +
            ' at line ' + IntToStr(ATok.Line));
          ATok := SkipAttributes();
        end
        else if (ATok.TagId >= utHP1) and (ATok.TagId <= utHP9) then
        begin
          Child := THpn.Create(FContext, Self, ATok.Line, ATok.Col,
            Ord(ATok.TagId) - Ord(utHP1) + 1);
          AppendChild(Child);
          ATok := Child.Parse(ATok);
        end
        else if (ATok.TagId >= utEHP1) and (ATok.TagId <= utEHP9) then
        begin
          Child := TEHpn.Create(FContext, Self, ATok.Line, ATok.Col,
            Ord(ATok.TagId) - Ord(utEHP1) + 1);
          AppendChild(Child);
          ATok := Child.Parse(ATok);
        end
        else if ATok.TagId = utLink then
        begin
          Child := TLink.Create(FContext, Self, ATok.Line, ATok.Col);
          AppendChild(Child);
          ATok := Child.Parse(ATok);
        end
        else if ATok.TagId = utELink then
        begin
          Child := TEndLink.Create(FContext, Self, ATok.Line, ATok.Col);
          AppendChild(Child);
          ATok := Child.Parse(ATok);
        end
        else if ATok.TagId = utLM then
        begin
          Child := TLm.Create(FContext, Self, ATok.Line, ATok.Col);
          AppendChild(Child);
          ATok := Child.Parse(ATok);
        end
        else if ATok.TagId = utFont then
        begin
          Child := TFont.Create(FContext, Self, ATok.Line, ATok.Col);
          AppendChild(Child);
          ATok := Child.Parse(ATok);
        end
        else if ATok.TagId = utColor then
        begin
          Child := TColor.Create(FContext, Self, ATok.Line, ATok.Col);
          AppendChild(Child);
          ATok := Child.Parse(ATok);
        end
        else if ATok.TagId = utRM then
        begin
          Child := TRm.Create(FContext, Self, ATok.Line, ATok.Col);
          AppendChild(Child);
          ATok := Child.Parse(ATok);
        end
        else if ATok.TagId = utDDF then
        begin
          Child := TDdf.Create(FContext, Self, ATok.Line, ATok.Col);
          AppendChild(Child);
          ATok := Child.Parse(ATok);
        end
        else if ATok.TagId = utHDRef then
        begin
          Child := THdref.Create(FContext, Self, ATok.Line, ATok.Col);
          AppendChild(Child);
          ATok := Child.Parse(ATok);
        end
        else
        begin
          // Block tag (or nested heading/footnote): caller decides.
          Child := nil;
          Result := False;
        end;
      end;
    ttErrorTag, ttErrorEntity:
      begin
        FContext.RecordError('Undefined tag or entity at line ' +
          IntToStr(ATok.Line));
        ATok := FContext.NextToken();
      end;
  else
    // ttTagEnd / ttEnd: not inline content.
    Result := False;
  end;
end;

constructor TTextWord.Create(AContext: IParseContext; AParent: TElement;
  ALine: Int; ACol: Int; const AText: string);
begin
  inherited Create(AContext, AParent, ALine, ACol);
  Text := AText;
  FContext.AddToDict(AText);
end;

function TTextWord.Parse(ATok: TToken): TToken;
begin
  Result := FContext.NextToken();
end;

procedure TTextWord.BuildLocalDict(APage: TPage; var ANeedNewCell: Boolean;
  var AToggleSpacing: Boolean);
begin
  ANeedNewCell := APage.AddTextToLD(FContext.GlobalIndex(Text));
  AToggleSpacing := False;
end;

procedure TTextWord.BuildText(ACell: TCell);
begin
  ACell.AddWord(ACell.LDIndex(FContext.GlobalIndex(Text)));
end;

constructor TPunctuation.Create(AContext: IParseContext; AParent: TElement;
  ALine: Int; ACol: Int; const AText: string);
begin
  inherited Create(AContext, AParent, ALine, ACol);
  Text := AText;
  // Punctuation is a dict word in the C++ model (Punctuation
  // extends Text), so intern it like a word.
  FContext.AddToDict(AText);
end;

function TPunctuation.Parse(ATok: TToken): TToken;
begin
  Result := FContext.NextToken();
end;

procedure TPunctuation.BuildLocalDict(APage: TPage; var ANeedNewCell: Boolean;
  var AToggleSpacing: Boolean);
begin
  ANeedNewCell := APage.AddTextToLD(FContext.GlobalIndex(Text));
  AToggleSpacing := False;
end;

procedure TPunctuation.BuildText(ACell: TCell);
begin
  ACell.AddWord(ACell.LDIndex(FContext.GlobalIndex(Text)));
end;

constructor TEntity.Create(AContext: IParseContext; AParent: TElement;
  ALine: Int; ACol: Int; const AText: string);
begin
  inherited Create(AContext, AParent, ALine, ACol);
  Text := AText;
end;

function TEntity.Parse(ATok: TToken): TToken;
var
  Ch: string;
begin
  FExpansion := '';
  FDictText := '';
  if FContext.NameitLookup(Text, FExpansion) then
    AddExpandedWords(FContext, FExpansion)
  else if not FContext.EntityChar(Text, Ch) then
    FContext.RecordError('Undefined entity ' + Text + ' at line ' +
      IntToStr(ATok.Line))
  else if not IsPunctByte(OrdAt(Ch, 0)) then
  begin
    FContext.AddToDict(Ch);
    FDictText := Ch;
  end;
  Result := FContext.NextToken();
end;

// Adds each maximal word-character run of AText to the page's
// current local dictionary; sets ANeedNewCell when one is full.
procedure AddExpansionToLD(AContext: IParseContext; APage: TPage;
  const AText: string; var ANeedNewCell: Boolean);
var
  B: Byte;
  Word: string;
begin
  Word := '';
  for B in AText do
  begin
    if IsWordByte(B) then
      Word := Word + Chr(B)
    else if Word <> '' then
    begin
      if APage.AddTextToLD(AContext.GlobalIndex(Word)) then
        ANeedNewCell := True;
      Word := '';
    end;
  end;
  if Word <> '' then
    if APage.AddTextToLD(AContext.GlobalIndex(Word)) then
      ANeedNewCell := True;
end;

procedure TEntity.BuildLocalDict(APage: TPage; var ANeedNewCell: Boolean;
  var AToggleSpacing: Boolean);
begin
  AToggleSpacing := False;
  if FExpansion <> '' then
  begin
    ANeedNewCell := False;
    AddExpansionToLD(FContext, APage, FExpansion, ANeedNewCell);
  end
  else if FDictText <> '' then
    ANeedNewCell := APage.AddTextToLD(FContext.GlobalIndex(FDictText))
  else
    ANeedNewCell := False;
end;

procedure TEntity.BuildText(ACell: TCell);
var
  B: Byte;
  Word: string;
begin
  if FExpansion <> '' then
  begin
    Word := '';
    for B in FExpansion do
    begin
      if IsWordByte(B) then
        Word := Word + Chr(B)
      else if Word <> '' then
      begin
        ACell.AddWord(ACell.LDIndex(FContext.GlobalIndex(Word)));
        Word := '';
      end;
    end;
    if Word <> '' then
      ACell.AddWord(ACell.LDIndex(FContext.GlobalIndex(Word)));
  end
  else if FDictText <> '' then
    ACell.AddWord(ACell.LDIndex(FContext.GlobalIndex(FDictText)));
end;

constructor THpn.Create(AContext: IParseContext; AParent: TElement;
  ALine: Int; ACol: Int; ALevel: Int);
begin
  inherited Create(AContext, AParent, ALine, ACol);
  FLevel := ALevel;
  FPreviousLevel := FContext.HpnPeek();
  if FPreviousLevel <> 0 then
    FContext.RecordError('Nested :hp' + IntToStr(ALevel) +
      ' at line ' + IntToStr(ALine));
  FContext.HpnPush(ALevel);
end;

function THpn.Level: Int;
begin
  Result := FLevel;
end;

function THpn.Parse(ATok: TToken): TToken;
begin
  Result := ParseAttributes();
end;

procedure THpn.AddLevelEscape(ACell: TCell; ALevel: Int; AValue: Int);
begin
  ACell.AddByte(CellEscape);
  ACell.AddByte(3);
  if (ALevel <> 4) and (ALevel < 8) then
    ACell.AddByte(4)
  else
    ACell.AddByte($0D);
  ACell.AddByte(Byte(AValue));
end;

function THpn.LevelValue(ALevel: Int): Int;
begin
  if ALevel < 4 then
    Result := ALevel
  else if ALevel = 4 then
    Result := 1
  else if ALevel < 8 then
    Result := ALevel - 1
  else
    Result := ALevel - 6;
end;

procedure THpn.BuildText(ACell: TCell);
begin
  // Kill the enclosing level first when nested (Hpn::buildText).
  if FPreviousLevel <> 0 then
    AddLevelEscape(ACell, FPreviousLevel, 0);
  AddLevelEscape(ACell, FLevel, LevelValue(FLevel));
end;

constructor TEHpn.Create(AContext: IParseContext; AParent: TElement;
  ALine: Int; ACol: Int; ALevel: Int);
begin
  inherited Create(AContext, AParent, ALine, ACol);
  FLevel := ALevel;
  if FContext.HpnPeek() <> ALevel then
    FContext.RecordError('Mismatched :ehp' + IntToStr(ALevel) +
      ' at line ' + IntToStr(ALine));
  FContext.HpnPop();
  FPreviousLevel := FContext.HpnPeek();
  if FPreviousLevel <> 0 then
    FContext.RecordError('Unclosed highlight level at line ' +
      IntToStr(ALine));
end;

function TEHpn.Level: Int;
begin
  Result := FLevel;
end;

function TEHpn.Parse(ATok: TToken): TToken;
begin
  Result := ParseAttributes();
end;

procedure TEHpn.AddLevelEscape(ACell: TCell; ALevel: Int; AValue: Int);
begin
  ACell.AddByte(CellEscape);
  ACell.AddByte(3);
  if (ALevel <> 4) and (ALevel < 8) then
    ACell.AddByte(4)
  else
    ACell.AddByte($0D);
  ACell.AddByte(Byte(AValue));
end;

function TEHpn.LevelValue(ALevel: Int): Int;
begin
  if ALevel < 4 then
    Result := ALevel
  else if ALevel = 4 then
    Result := 1
  else if ALevel < 8 then
    Result := ALevel - 1
  else
    Result := ALevel - 6;
end;

procedure TEHpn.BuildText(ACell: TCell);
begin
  // Reset this level, then re-open the enclosing one (EHpn::buildText).
  AddLevelEscape(ACell, FLevel, 0);
  if FPreviousLevel <> 0 then
    AddLevelEscape(ACell, FPreviousLevel, LevelValue(FPreviousLevel));
end;

function TLink.ParseUnitValue(const AValue: string;
  var ANumber: UInt32; var AType: Int): Boolean;
begin
  Result := WcstoulUnit(AValue, ANumber, AType);
end;

function TLink.HotspotDefined(AHypergraphic: Boolean): Boolean;
begin
  Result := AHypergraphic and ((FHotX <> 0) or (FHotY <> 0) or
    (FHotCx <> 0) or (FHotCy <> 0));
end;

function TLink.HotspotSize: Int;
begin
  if HotspotDefined(FHypergraphic) then
    Result := 8
  else
    Result := 0;
end;

procedure TLink.AddHotspot(ACell: TCell);
begin
  ACell.AddWord(FHotX);
  ACell.AddWord(FHotY);
  ACell.AddWord(FHotCx);
  ACell.AddWord(FHotCy);
end;

function TLink.ParseAttributes: TToken;
var
  Tok: TToken;
  Key: string;
  Value: string;
  Number: UInt32;
  ValueType: Int;
  XOrg: Boolean;
  YOrg: Boolean;
  DX: Boolean;
  DY: Boolean;
begin
  XOrg := False;
  YOrg := False;
  DX := False;
  DY := False;
  Tok := FContext.NextToken();
  while Tok.Kind <> ttTagEnd do
  begin
    if Tok.Kind = ttAttribute then
    begin
      SplitAttribute(Tok.Text, Key, Value);
      if Key = 'reftype' then
      begin
        if Value = 'hd' then
          FType := ltTopic
        else if Value = 'fn' then
          FType := ltFootnote
        else if Value = 'launch' then
          FType := ltLaunch
        else if Value = 'inform' then
        begin
          FType := ltInform;
          FNoElink := True;
        end
        else
          FContext.RecordError('Bad reftype value at line ' +
            IntToStr(Tok.Line));
      end
      else if Key = 'refid' then
      begin
        FRefId := StrUpper(Value);
        // Link::parseAttributes interns refid= for HLP files only.
        if not FContext.IsInf() then
          FContext.AddToDict(FRefId);
      end
      else if Key = 'res' then
        // wcstoul(value, 0, 10) truncated to a word, as in the C++.
        FRes := WcstoulWord(Value)
      else if (Key = 'database') or (Key = 'db') then
      begin
        FDatabase := Value;
        if not FContext.AddExtFile(Value) then
          FContext.RecordError('Too many external files at line ' +
            IntToStr(Tok.Line));
      end
      else if Key = 'object' then
        FObject := Value
      else if Key = 'data' then
        FData := Value
      else if Key = 'group' then
      begin
        FDoGroup := True;
        FGroup := WcstoulWord(Value);
      end
      else if Key = 'vpx' then
      begin
        FDoOrigin := True;
        XOrg := True;
        if Value = 'left' then
        begin
          FXPosType := 4;
          FXPos := 1;
        end
        else if Value = 'center' then
        begin
          FXPosType := 4;
          FXPos := 16;
        end
        else if Value = 'right' then
        begin
          FXPosType := 4;
          FXPos := 2;
        end
        else if (Value = 'top') or (Value = 'bottom') then
          FContext.RecordCodedErrorAt(ERR2_VALUE, FContext.SourceFileName(), Tok.Line, Tok.Col, Value)
        else if ParseUnitValue(Value, Number, ValueType) then
        begin
          FXPos := UInt16(Number);
          FXPosType := ValueType;
        end
        else
          FContext.RecordCodedErrorAt(ERR2_VALUE, FContext.SourceFileName(), Tok.Line, Tok.Col, Value);
        if DX and (FXPosType = 4) and (FWidthType <> 1) then
          FContext.RecordCodedError(ERR3_MIXEDUNITS, Self, '');
      end
      else if Key = 'vpy' then
      begin
        FDoOrigin := True;
        YOrg := True;
        if Value = 'top' then
        begin
          FYPosType := 4;
          FYPos := 4;
        end
        else if Value = 'center' then
        begin
          FYPosType := 4;
          FYPos := 16;
        end
        else if Value = 'bottom' then
        begin
          FYPosType := 4;
          FYPos := 8;
        end
        else if (Value = 'left') or (Value = 'right') then
          FContext.RecordCodedErrorAt(ERR2_VALUE, FContext.SourceFileName(), Tok.Line, Tok.Col, Value)
        else if ParseUnitValue(Value, Number, ValueType) then
        begin
          FYPos := UInt16(Number);
          FYPosType := ValueType;
        end
        else
          FContext.RecordCodedErrorAt(ERR2_VALUE, FContext.SourceFileName(), Tok.Line, Tok.Col, Value);
        if DY and (FYPosType = 4) and (FHeightType <> 1) then
          FContext.RecordCodedError(ERR3_MIXEDUNITS, Self, '');
      end
      else if Key = 'vpcx' then
      begin
        FDoSize := True;
        DX := True;
        if (Value = 'left') or (Value = 'center') or (Value = 'right') or
           (Value = 'top') or (Value = 'bottom') then
          FContext.RecordCodedErrorAt(ERR2_VALUE, FContext.SourceFileName(), Tok.Line, Tok.Col, Value)
        else if ParseUnitValue(Value, Number, ValueType) then
        begin
          FWidth := UInt16(Number);
          FWidthType := ValueType;
        end
        else
          FContext.RecordCodedErrorAt(ERR2_VALUE, FContext.SourceFileName(), Tok.Line, Tok.Col, Value);
        if XOrg and (FXPosType = 4) and (FWidthType <> 1) then
          FContext.RecordCodedError(ERR3_MIXEDUNITS, Self, '');
      end
      else if Key = 'vpcy' then
      begin
        FDoSize := True;
        DY := True;
        if (Value = 'left') or (Value = 'center') or (Value = 'right') or
           (Value = 'top') or (Value = 'bottom') then
          FContext.RecordCodedErrorAt(ERR2_VALUE, FContext.SourceFileName(), Tok.Line, Tok.Col, Value)
        else if ParseUnitValue(Value, Number, ValueType) then
        begin
          FHeight := UInt16(Number);
          FHeightType := ValueType;
        end
        else
          FContext.RecordCodedErrorAt(ERR2_VALUE, FContext.SourceFileName(), Tok.Line, Tok.Col, Value);
        if YOrg and (FYPosType = 4) and (FHeightType <> 1) then
          FContext.RecordCodedError(ERR3_MIXEDUNITS, Self, '');
      end
      else if Key = 'x' then
      begin
        FHypergraphic := True;
        FHotX := WcstoulWord(Value);
      end
      else if Key = 'y' then
      begin
        FHypergraphic := True;
        FHotY := WcstoulWord(Value);
      end
      else if Key = 'cx' then
      begin
        FHypergraphic := True;
        FHotCx := WcstoulWord(Value);
      end
      else if Key = 'cy' then
      begin
        FHypergraphic := True;
        FHotCy := WcstoulWord(Value);
      end
      else if Key = 'titlebar' then
      begin
        FDoStyle := True;
        if Value = 'yes' then
          FStyle := FStyle or $0100
        else if Value = 'sysmenu' then
          FStyle := FStyle or $0300
        else if Value = 'minmax' then
          FStyle := FStyle or $0500
        else if Value = 'both' then
          FStyle := FStyle or $0700
        else if Value <> 'none' then
          FContext.RecordError('Bad titlebar value at line ' +
            IntToStr(Tok.Line));
      end
      else if Key = 'scroll' then
      begin
        FDoStyle := True;
        if Value = 'horizontal' then
          FStyle := FStyle or $0010
        else if Value = 'vertical' then
          FStyle := FStyle or $0020
        else if Value = 'both' then
          FStyle := FStyle or $0030
        else if Value <> 'none' then
          FContext.RecordError('Bad scroll value at line ' +
            IntToStr(Tok.Line));
      end
      else if Key = 'rules' then
      begin
        FDoStyle := True;
        if Value = 'border' then
          FStyle := FStyle or $0004
        else if Value = 'sizeborder' then
          FStyle := FStyle or $0008
        else if Value <> 'none' then
          FContext.RecordError('Bad rules value at line ' +
            IntToStr(Tok.Line));
      end
      else
        FContext.RecordError('Attribute ' + Key + ' not defined at line ' +
          IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttFlag then
    begin
      if Tok.Text = 'auto' then
      begin
        if FType = ltFootnote then
          FContext.RecordError('Footnote link cannot be auto at line ' +
            IntToStr(Tok.Line))
        else
        begin
          FAutomatic := True;
          FNoElink := True;
        end;
      end
      else if Tok.Text = 'viewport' then
        FViewport := True
      else if Tok.Text = 'dependent' then
        FDependent := True
      else if Tok.Text = 'split' then
        FSplit := True
      else if Tok.Text = 'child' then
        FChild := True
      else
        FContext.RecordError('Flag ' + Tok.Text + ' not defined at line ' +
          IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttErrorTag then
      raise Exception.Create('Syntax error in tag at line ' +
        IntToStr(Tok.Line))
    else if Tok.Kind = ttEnd then
      raise Exception.Create('Unexpected end of input in tag')
    else
    begin
      FContext.RecordError('Tag syntax error at line ' + IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end;
  end;
  Result := FContext.NextToken();
end;

function TLink.Parse(ATok: TToken): TToken;
begin
  FRefId := '';
  FRes := 0;
  FDatabase := '';
  FObject := '';
  FData := '';
  FType := ltTopic;
  FXPosType := 0;
  FXPos := 0;
  FYPosType := 0;
  FYPos := 0;
  FWidthType := 0;
  FWidth := 0;
  FHeightType := 0;
  FHeight := 0;
  FGroup := 0;
  FStyle := 0;
  FHotX := 0;
  FHotY := 0;
  FHotCx := 0;
  FHotCy := 0;
  FDoGroup := False;
  FDoOrigin := False;
  FDoSize := False;
  FDoStyle := False;
  FAutomatic := False;
  FChild := False;
  FDependent := False;
  FSplit := False;
  FViewport := False;
  FNoElink := False;
  // FHypergraphic is not reset: :artlink sets it before Parse.
  Result := ParseAttributes();
end;

procedure TLink.BuildText(ACell: TCell);
begin
  case FType of
    ltFootnote: DoFootnote(ACell);
    ltLaunch: DoLaunch(ACell);
    ltInform: DoInform(ACell);
  else
    DoTopic(ACell);
  end;
end;

procedure TLink.DoTopic(ACell: TCell);
var
  TocIndex: Int;
  Start: Int;
  I: Int;
  RefId: string;
  Flag1: Byte;
  Flag2: Byte;
  Root: TElement;
begin
  if (FRes = 0) and (FRefId = '') then
  begin
    FContext.RecordCodedError(ERR1_NOREFID, Self, '');
    Exit;
  end;
  if FDatabase <> '' then
  begin
    if FRefId = '' then
    begin
      FContext.RecordCodedError(ERR1_NOREFID, Self, '');
      Exit;
    end;
    // Link::doTopic external branch: ESC, size, type (0x1F text /
    // 0x0F hypergraphic; hypergraphic adds 0x17 partial / 0x16
    // full bitmap), database index, refid length, hotspot,
    // refid. The refid is converted first, then truncated by
    // encoded bytes so the whole escape stays <= 255 bytes
    // (C++ limit: 255 - written bytes - hotspot size).
    RefId := FRefId;
    while (Length(RefId) > 0) and
          (ACell.EncodedLength(RefId) >
           255 - (4 + Ord(FHypergraphic)) - HotspotSize()) do
    begin
      // Drop the last UTF-8 sequence (walk back over continuations).
      I := Length(RefId) - 1;
      while (I > 0) and (OrdAt(RefId, I) and $C0 = $80) do
        Dec(I);
      RefId := Copy(RefId, 0, I);
    end;
    Start := ACell.GetPos();
    ACell.AddByte(CellEscape);
    ACell.AddByte(0); // patched below
    if FHypergraphic then
    begin
      ACell.AddByte($0F);
      if HotspotDefined(True) then
        ACell.AddByte($17)
      else
        ACell.AddByte($16);
    end
    else
      ACell.AddByte($1F);
    ACell.AddByte(FContext.ExtFileIndex(FDatabase));
    ACell.AddByte(Byte(ACell.EncodedLength(RefId)));
    if HotspotDefined(FHypergraphic) then
      AddHotspot(ACell);
    ACell.AddText(RefId);
    ACell.UpdateByte(Start + 1, Byte(ACell.GetPos(Start) - 1));
    Exit;
  end;
  if FRefId <> '' then
    TocIndex := FContext.TocIndexById(FRefId)
  else
    TocIndex := FContext.TocIndexByRes(FRes);
  if TocIndex < 0 then
  begin
    if FRefId <> '' then
      FContext.RecordCodedError(ERR1_NOID, Self, FRefId)
    else
      FContext.RecordCodedError(ERR1_NORES, Self,
        IntToStr(Int(FRes)));
    Exit;
  end;
  // Link::doTopic records the -x cross-reference (internal only).
  if FRefId <> '' then
    FContext.AddXRefByKey(FRefId, SourceFile(), Line())
  else
    FContext.AddXRefByRes(FRes, SourceFile(), Line());
  // Internal topic link: ESC, size, type (0x05 text; hypergraphic
  // 0x01 partial / 0x04 full bitmap), tocIndex, hotspot, then
  // flag bytes and origin/size/style/group components when set.
  Start := ACell.GetPos();
  ACell.AddByte(CellEscape);
  ACell.AddByte(0); // patched below
  if FHypergraphic then
  begin
    if HotspotDefined(True) then
      ACell.AddByte($01)
    else
      ACell.AddByte($04);
  end
  else
    ACell.AddByte(5);
  ACell.AddWord(UInt16(TocIndex));
  if HotspotDefined(FHypergraphic) then
    AddHotspot(ACell);
  if FViewport or FDoStyle or FAutomatic or FSplit or FDoOrigin or
     FDoSize or FDependent or FDoGroup then
  begin
    Flag1 := 0;
    Flag2 := 0;
    if FDoOrigin then
      Flag1 := Flag1 or $01;
    if FDoSize then
      Flag1 := Flag1 or $02;
    if FViewport then
      Flag1 := Flag1 or $04;
    if FDoStyle then
      Flag1 := Flag1 or $08;
    if FAutomatic then
      Flag1 := Flag1 or $40;
    if FSplit then
    begin
      Flag1 := Flag1 or $80;
      // Link::doTopic: the enclosing (root) heading becomes a
      // parent window with this target as a child.
      Root := Self;
      while Root.Parent() <> nil do
        Root := Root.Parent();
      if Root is THn then
      begin
        (Root as THn).SetIsParent();
        (Root as THn).AddChild(UInt16(TocIndex));
      end;
    end;
    if FDependent then
      Flag2 := Flag2 or $02;
    if FDoGroup then
      Flag2 := Flag2 or $04;
    ACell.AddByte(Flag1);
    ACell.AddByte(Flag2);
  end;
  if FDoOrigin then
  begin
    ACell.AddByte(Byte(((FXPosType and $0F) shl 4) or (FYPosType and $0F)));
    ACell.AddWord(FXPos);
    ACell.AddWord(FYPos);
  end;
  if FDoSize then
  begin
    ACell.AddByte(Byte(((FHeightType and $0F) shl 4) or (FWidthType and $0F)));
    ACell.AddWord(FWidth);
    ACell.AddWord(FHeight);
  end;
  if FDoStyle then
    ACell.AddWord(FStyle);
  if FDoGroup then
    ACell.AddWord(FGroup);
  ACell.UpdateByte(Start + 1, Byte(ACell.GetPos(Start) - 1));
end;

procedure TLink.DoFootnote(ACell: TCell);
var
  TocIndex: Int;
  Start: Int;
begin
  if (FRes = 0) and (FRefId = '') then
  begin
    FContext.RecordCodedError(ERR1_NOREFID, Self, '');
    Exit;
  end;
  if FRefId <> '' then
    TocIndex := FContext.TocIndexById(FRefId)
  else
    TocIndex := FContext.TocIndexByRes(FRes);
  if TocIndex < 0 then
  begin
    if FRefId <> '' then
      FContext.RecordCodedError(ERR1_NOID, Self, FRefId)
    else
      FContext.RecordCodedError(ERR1_NORES, Self,
        IntToStr(Int(FRes)));
    Exit;
  end;
  // Link::doFootnote records the -x cross-reference too.
  if FRefId <> '' then
    FContext.AddXRefByKey(FRefId, SourceFile(), Line())
  else
    FContext.AddXRefByRes(FRes, SourceFile(), Line());
  Start := ACell.GetPos();
  ACell.AddByte(CellEscape);
  ACell.AddByte(0); // patched below
  if FHypergraphic then
  begin
    if HotspotDefined(True) then
      ACell.AddByte($02)
    else
      ACell.AddByte($05);
  end
  else
    ACell.AddByte(7);
  ACell.AddWord(UInt16(TocIndex));
  if HotspotDefined(FHypergraphic) then
    AddHotspot(ACell);
  ACell.UpdateByte(Start + 1, Byte(ACell.GetPos(Start) - 1));
end;

procedure TLink.DoLaunch(ACell: TCell);
var
  Start: Int;
  Buffer: string;
  Encoded: string;
begin
  if (FObject = '') or (FData = '') then
  begin
    FContext.RecordError('Launch link requires object and data');
    Exit;
  end;
  Start := ACell.GetPos();
  ACell.AddByte(CellEscape);
  ACell.AddByte(0); // patched below
  if FHypergraphic then
  begin
    ACell.AddByte($0F);
    if HotspotDefined(True) then
      ACell.AddByte($08)
    else
      ACell.AddByte($07);
  end
  else
    ACell.AddByte($10);
  ACell.AddByte(0); // blank byte
  if HotspotDefined(FHypergraphic) then
    AddHotspot(ACell);
  // Convert first, then truncate by encoded bytes so the escape
  // stays within its 255-byte cap without splitting a multi-byte
  // sequence (as in DoTopic).
  Buffer := FObject + ' ' + FData;
  Encoded := ACell.TruncateToEncoded(Buffer, 252 - HotspotSize());
  ACell.AddEncoded(Encoded);
  ACell.UpdateByte(Start + 1, Byte(ACell.GetPos(Start) - 1));
end;

procedure TLink.DoInform(ACell: TCell);
var
  Start: Int;
begin
  if FRes = 0 then
  begin
    FContext.RecordError('Inform link requires res');
    Exit;
  end;
  Start := ACell.GetPos();
  ACell.AddByte(CellEscape);
  ACell.AddByte(0); // patched below
  if FHypergraphic then
  begin
    ACell.AddByte($0F);
    if HotspotDefined(True) then
      ACell.AddByte($10)
    else
      ACell.AddByte($09);
  end
  else
    ACell.AddByte($16);
  ACell.AddWord(FRes);
  if HotspotDefined(FHypergraphic) then
    AddHotspot(ACell);
  ACell.UpdateByte(Start + 1, Byte(ACell.GetPos(Start) - 1));
end;

function TEndLink.Parse(ATok: TToken): TToken;
begin
  Result := ParseAttributes();
end;

procedure TEndLink.BuildText(ACell: TCell);
begin
  ACell.AddByte(CellEscape);
  ACell.AddByte(2);
  ACell.AddByte(8);
end;

function ParseMarginAttribute(AContext: IParseContext; const AText: string;
  ALine: Int; var AMargin: Byte): Boolean;
var
  Key: string;
  Value: string;
  Number: UInt32;
begin
  Result := False;
  if SplitAttribute(AText, Key, Value) and (Key = 'margin') then
  begin
    if ParseUInt(Value, Number) then
    begin
      if Number < 1 then
        Number := 1;
      if Number > 255 then
        Number := 255;
      AMargin := Byte(Number);
      Result := True;
    end
    else
      AContext.RecordError('Bad margin value at line ' + IntToStr(ALine));
  end;
end;

function TLm.ParseAttributes: TToken;
var
  Tok: TToken;
begin
  Tok := FContext.NextToken();
  while Tok.Kind <> ttTagEnd do
  begin
    if Tok.Kind = ttAttribute then
    begin
      if not ParseMarginAttribute(FContext, Tok.Text, Tok.Line, FMargin) then
        FContext.RecordError('Attribute not defined at line ' +
          IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttFlag then
    begin
      FContext.RecordError('Flag ' + Tok.Text + ' not defined at line ' +
        IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttErrorTag then
      raise Exception.Create('Syntax error in tag at line ' +
        IntToStr(Tok.Line))
    else if Tok.Kind = ttEnd then
      raise Exception.Create('Unexpected end of input in tag')
    else
    begin
      FContext.RecordError('Tag syntax error at line ' + IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end;
  end;
  Result := FContext.NextToken();
end;

function TLm.Parse(ATok: TToken): TToken;
begin
  FMargin := 1;
  Result := ParseAttributes();
end;

procedure TLm.BuildText(ACell: TCell);
begin
  ACell.AddByte(CellEscape);
  ACell.AddByte(3);
  ACell.AddByte(2);
  ACell.AddByte(FMargin);
end;

function TRm.ParseAttributes: TToken;
var
  Tok: TToken;
begin
  Tok := FContext.NextToken();
  while Tok.Kind <> ttTagEnd do
  begin
    if Tok.Kind = ttAttribute then
    begin
      if not ParseMarginAttribute(FContext, Tok.Text, Tok.Line, FMargin) then
        FContext.RecordError('Attribute not defined at line ' +
          IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttFlag then
    begin
      FContext.RecordError('Flag ' + Tok.Text + ' not defined at line ' +
        IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttErrorTag then
      raise Exception.Create('Syntax error in tag at line ' +
        IntToStr(Tok.Line))
    else if Tok.Kind = ttEnd then
      raise Exception.Create('Unexpected end of input in tag')
    else
    begin
      FContext.RecordError('Tag syntax error at line ' + IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end;
  end;
  Result := FContext.NextToken();
end;

function TRm.Parse(ATok: TToken): TToken;
begin
  FMargin := 1;
  Result := ParseAttributes();
end;

procedure TRm.BuildText(ACell: TCell);
begin
  ACell.AddByte(CellEscape);
  ACell.AddByte(3);
  ACell.AddByte(3);
  ACell.AddByte(FMargin);
end;

function TGenericTag.Parse(ATok: TToken): TToken;
begin
  Result := ParseAttributes();
end;

function TP.Parse(ATok: TToken): TToken;
var
  Tok: TToken;
begin
  Tok := ParseAttributes();
  while (Tok.Kind <> ttEnd) and
        not ((Tok.Kind = ttTag) and (Tok.TagId = utEUserDoc)) do
  begin
    if not ParseInline(Tok) then
      Break;
  end;
  Result := Tok;
end;

procedure TP.BuildText(ACell: TCell);
begin
  // The :p itself is linearized before its children, so this
  // END_PARAGRAPH byte leads the paragraph's cell text.
  ACell.AddByte(CellEndParagraph);
end;

constructor TLp.Create(AContext: IParseContext; AParent: TElement;
  ALine: Int; ACol: Int; AIndent: Int);
begin
  inherited Create(AContext, AParent, ALine, ACol);
  FIndent := AIndent;
end;

function TLp.Parse(ATok: TToken): TToken;
var
  Tok: TToken;
begin
  Tok := ParseAttributes();
  while (Tok.Kind <> ttEnd) and
        not ((Tok.Kind = ttTag) and (Tok.TagId = utEUserDoc)) do
  begin
    if not ParseInline(Tok) then
      Break;
  end;
  Result := Tok;
end;

procedure TLp.BuildText(ACell: TCell);
begin
  ACell.AddByte(CellEscape);
  ACell.AddByte(3);
  ACell.AddByte(2);
  ACell.AddByte(Byte(FIndent));
  ACell.AddByte(CellEndParagraph);
end;

constructor THn.Create(AContext: IParseContext; AParent: TElement;
  ALine: Int; ACol: Int; ALevel: Int);
begin
  inherited Create(AContext, AParent, ALine, ACol);
  FLevel := ALevel;
  FRes := 0;
  FId := '';
  FName := '';
  FGlobal := False;
  FTitle := '';
  FXPosType := 0;
  FXPos := 0;
  FYPosType := 0;
  FYPos := 0;
  FWidthType := 0;
  FWidth := 0;
  FHeightType := 0;
  FHeight := 0;
  FGroup := 0;
  FStyle := 0;
  FTutorial := '';
  FExtended := False;
  FEtcFlags := 0;
  FHidden := False;
  FCtrlRefId := '';
  FIsParent := False;
  FChildTOCs := TList<UInt16>.Create();
end;

function THn.Level: Int;
begin
  Result := FLevel;
end;

function THn.Res: UInt16;
begin
  Result := FRes;
end;

function THn.Id: string;
begin
  Result := FId;
end;

function THn.Name: string;
begin
  Result := FName;
end;

function THn.IsGlobal: Boolean;
begin
  Result := FGlobal;
end;

function THn.TitleText: string;
begin
  Result := FTitle;
end;

function THn.ParentKey: string;
begin
  if FId <> '' then
    Result := FId
  else
    Result := FName;
end;

function THn.XPosType: Int;
begin
  Result := FXPosType;
end;

function THn.XPos: UInt16;
begin
  Result := FXPos;
end;

function THn.YPosType: Int;
begin
  Result := FYPosType;
end;

function THn.YPos: UInt16;
begin
  Result := FYPos;
end;

function THn.WidthType: Int;
begin
  Result := FWidthType;
end;

function THn.Width: UInt16;
begin
  Result := FWidth;
end;

function THn.HeightType: Int;
begin
  Result := FHeightType;
end;

function THn.Height: UInt16;
begin
  Result := FHeight;
end;

function THn.Group: UInt16;
begin
  Result := FGroup;
end;

function THn.Style: UInt16;
begin
  Result := FStyle;
end;

function THn.Extended: Boolean;
begin
  Result := FExtended;
end;

function THn.EtcFlags: UInt16;
begin
  Result := FEtcFlags;
end;

function THn.Hidden: Boolean;
begin
  Result := FHidden;
end;

function THn.Tutorial: string;
begin
  Result := FTutorial;
end;

function THn.CtrlRefId: string;
begin
  Result := FCtrlRefId;
end;

function THn.IsParent: Boolean;
begin
  Result := FIsParent;
end;

procedure THn.SetIsParent;
begin
  FIsParent := True;
end;

procedure THn.AddChild(ATocIndex: UInt16);
begin
  FChildTOCs.Add(ATocIndex);
end;

function THn.ChildTOCs: TList<UInt16>;
begin
  Result := FChildTOCs;
end;

function THn.ParseUnitValue(const AValue: string;
  var ANumber: UInt32; var AType: Int): Boolean;
begin
  Result := WcstoulUnit(AValue, ANumber, AType);
end;

function THn.ParseAttributes: TToken;
var
  Tok: TToken;
  Key: string;
  Value: string;
  Number: UInt32;
  ValueType: Int;
  XOrg: Boolean;
  YOrg: Boolean;
  DX: Boolean;
  DY: Boolean;
begin
  XOrg := False;
  YOrg := False;
  DX := False;
  DY := False;
  Tok := FContext.NextToken();
  while Tok.Kind <> ttTagEnd do
  begin
    if Tok.Kind = ttAttribute then
    begin
      SplitAttribute(Tok.Text, Key, Value);
      if Key = 'res' then
      begin
        if ParseUInt(Value, Number) and (Number >= 1) and (Number <= 64000) then
          FRes := UInt16(Number)
        else
          FContext.RecordError('Bad res value at line ' + IntToStr(Tok.Line));
      end
      else if Key = 'id' then
      begin
        FId := StrUpper(Value);
        // Hn::parseAttributes only interns ids for HLP files.
        if not FContext.IsInf() then
          FContext.AddToDict(FId);
      end
      else if Key = 'name' then
      begin
        FName := StrUpper(Value);
        if not FContext.IsInf() then
          FContext.AddToDict(FName);
      end
      else if Key = 'tutorial' then
      begin
        FExtended := True;
        FEtcFlags := FEtcFlags or $0080;
        FTutorial := Value;
      end
      else if Key = 'x' then
      begin
        XOrg := True;
        FExtended := True;
        if Value = 'left' then
        begin
          FXPosType := 4;
          FXPos := 1;
        end
        else if Value = 'center' then
        begin
          FXPosType := 4;
          FXPos := 16;
        end
        else if Value = 'right' then
        begin
          FXPosType := 4;
          FXPos := 2;
        end
        else if (Value = 'top') or (Value = 'bottom') then
          FContext.RecordCodedErrorAt(ERR2_VALUE, FContext.SourceFileName(), Tok.Line, Tok.Col, Value)
        else if ParseUnitValue(Value, Number, ValueType) then
        begin
          FXPos := UInt16(Number);
          FXPosType := ValueType;
        end
        else
          FContext.RecordCodedErrorAt(ERR2_VALUE, FContext.SourceFileName(), Tok.Line, Tok.Col, Value);
        if DX and (FXPosType = 4) and (FWidthType <> 1) then
          FContext.RecordCodedError(ERR3_MIXEDUNITS, Self, '');
      end
      else if Key = 'y' then
      begin
        YOrg := True;
        FExtended := True;
        if Value = 'top' then
        begin
          FYPosType := 4;
          FYPos := 4;
        end
        else if Value = 'center' then
        begin
          FYPosType := 4;
          FYPos := 16;
        end
        else if Value = 'bottom' then
        begin
          FYPosType := 4;
          FYPos := 8;
        end
        else if (Value = 'left') or (Value = 'right') then
          FContext.RecordCodedErrorAt(ERR2_VALUE, FContext.SourceFileName(), Tok.Line, Tok.Col, Value)
        else if ParseUnitValue(Value, Number, ValueType) then
        begin
          FYPos := UInt16(Number);
          FYPosType := ValueType;
        end
        else
          FContext.RecordCodedErrorAt(ERR2_VALUE, FContext.SourceFileName(), Tok.Line, Tok.Col, Value);
        if DY and (FYPosType = 4) and (FHeightType <> 1) then
          FContext.RecordCodedError(ERR3_MIXEDUNITS, Self, '');
      end
      else if Key = 'width' then
      begin
        DX := True;
        FExtended := True;
        if (Value = 'left') or (Value = 'center') or (Value = 'right') or
           (Value = 'top') or (Value = 'bottom') then
          FContext.RecordCodedErrorAt(ERR2_VALUE, FContext.SourceFileName(), Tok.Line, Tok.Col, Value)
        else if ParseUnitValue(Value, Number, ValueType) then
        begin
          FWidth := UInt16(Number);
          FWidthType := ValueType;
        end
        else
          FContext.RecordCodedErrorAt(ERR2_VALUE, FContext.SourceFileName(), Tok.Line, Tok.Col, Value);
        if XOrg and (FXPosType = 4) and (FWidthType <> 1) then
          FContext.RecordCodedError(ERR3_MIXEDUNITS, Self, '');
      end
      else if Key = 'height' then
      begin
        DY := True;
        FExtended := True;
        if (Value = 'left') or (Value = 'center') or (Value = 'right') or
           (Value = 'top') or (Value = 'bottom') then
          FContext.RecordCodedErrorAt(ERR2_VALUE, FContext.SourceFileName(), Tok.Line, Tok.Col, Value)
        else if ParseUnitValue(Value, Number, ValueType) then
        begin
          FHeight := UInt16(Number);
          FHeightType := ValueType;
        end
        else
          FContext.RecordCodedErrorAt(ERR2_VALUE, FContext.SourceFileName(), Tok.Line, Tok.Col, Value);
        if YOrg and (FYPosType = 4) and (FHeightType <> 1) then
          FContext.RecordCodedError(ERR3_MIXEDUNITS, Self, '');
      end
      else if Key = 'group' then
      begin
        FExtended := True;
        FGroup := WcstoulWord(Value);
      end
      else if Key = 'titlebar' then
      begin
        FExtended := True;
        if Value = 'yes' then
          FStyle := FStyle or $0100
        else if Value = 'sysmenu' then
          FStyle := FStyle or $0300
        else if Value = 'minmax' then
          FStyle := FStyle or $0500
        else if Value = 'both' then
          FStyle := FStyle or $0700
        else if Value <> 'none' then
          FContext.RecordError('Bad titlebar value at line ' +
            IntToStr(Tok.Line));
      end
      else if Key = 'scroll' then
      begin
        FExtended := True;
        if Value = 'horizontal' then
          FStyle := FStyle or $0010
        else if Value = 'vertical' then
          FStyle := FStyle or $0020
        else if Value = 'both' then
          FStyle := FStyle or $0030
        else if Value <> 'none' then
          FContext.RecordError('Bad scroll value at line ' +
            IntToStr(Tok.Line));
      end
      else if Key = 'rules' then
      begin
        FExtended := True;
        if Value = 'border' then
          FStyle := FStyle or $0004
        else if Value = 'sizeborder' then
          FStyle := FStyle or $0008
        else if Value <> 'none' then
          FContext.RecordError('Bad rules value at line ' +
            IntToStr(Tok.Line));
      end
      else if Key = 'toc' then
      begin
        // The last digit is the critical value (as in :docprof).
        if (Length(Value) > 0) and
           ParseUInt(Copy(Value, Length(Value) - 1, 1), Number) and
           (Number >= 1) and (Number <= 6) then
          FContext.SetHeaderCutOff(Int(Number))
        else
          FContext.RecordError('Bad toc value at line ' + IntToStr(Tok.Line));
      end
      else if Key = 'ctrlarea' then
      begin
        if Value = 'page' then
        begin
          FExtended := True;
          FEtcFlags := FEtcFlags or $0040;
        end
        else
          FEtcFlags := FEtcFlags and not $0040;
      end
      else if Key = 'ctrlrefid' then
      begin
        FExtended := True;
        FCtrlRefId := StrUpper(Value);
      end
      else
        FContext.RecordError('Attribute ' + Key + ' not defined at line ' +
          IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttFlag then
    begin
      if Tok.Text = 'global' then
        FGlobal := True
      else if Tok.Text = 'viewport' then
      begin
        FExtended := True;
        FEtcFlags := FEtcFlags or $0004;
      end
      else if Tok.Text = 'clear' then
      begin
        FExtended := True;
        FEtcFlags := FEtcFlags or $0100;
      end
      else if Tok.Text = 'nosearch' then
      begin
        FExtended := True;
        FEtcFlags := FEtcFlags or $0010;
      end
      else if Tok.Text = 'noprint' then
      begin
        FExtended := True;
        FEtcFlags := FEtcFlags or $0020;
      end
      else if Tok.Text = 'hide' then
        FHidden := True
      else
        FContext.RecordError('Flag ' + Tok.Text + ' not defined at line ' +
          IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttErrorTag then
      raise Exception.Create('Syntax error in tag at line ' +
        IntToStr(Tok.Line))
    else if Tok.Kind = ttEnd then
      raise Exception.Create('Unexpected end of input in tag')
    else
    begin
      FContext.RecordError('Tag syntax error at line ' + IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end;
  end;
  Result := FContext.NextToken();
end;

function THn.Parse(ATok: TToken): TToken;
var
  Tok: TToken;
  Child: TElement;
  Expansion: string;
  Ch: string;
  NewLevel: Int;
begin
  Tok := ParseAttributes();
  // Title: the rest of the line (words, punctuation, entities).
  FTitle := '';
  while (Tok.Kind = ttWord) or (Tok.Kind = ttPunctuation) or
        (Tok.Kind = ttEntity) or (Tok.Kind = ttWhitespace) do
  begin
    if (Tok.Kind = ttWhitespace) and (Pos(#10, Tok.Text) >= 0) then
      Break;
    if Tok.Kind = ttWord then
    begin
      if FTitle <> '' then
        FTitle := FTitle + ' ';
      FTitle := FTitle + Tok.Text;
    end
    else if Tok.Kind = ttPunctuation then
      FTitle := FTitle + Tok.Text
    else if Tok.Kind = ttEntity then
    begin
      if FContext.NameitLookup(Tok.Text, Expansion) then
        FTitle := FTitle + Expansion
      else if FContext.EntityChar(Tok.Text, Ch) then
        FTitle := FTitle + Ch
      else
        FContext.RecordError('Undefined entity ' + Tok.Text +
          ' at line ' + IntToStr(Tok.Line));
    end;
    Tok := FContext.NextToken();
  end;
  // Body: inline content and block tags until the next page
  // heading, a footnote, or :euserdoc.
  while (Tok.Kind <> ttEnd) and
        not ((Tok.Kind = ttTag) and (Tok.TagId = utEUserDoc)) do
  begin
    if ParseInline(Tok) then
      Continue;
    if Tok.Kind <> ttTag then
      Break;
    case Tok.TagId of
      utP:
        begin
          Child := TP.Create(FContext, Self, Tok.Line, Tok.Col);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utUL:
        begin
          Child := TUl.Create(FContext, Self, Tok.Line, Tok.Col, 0, 1);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utOL:
        begin
          Child := TOl.Create(FContext, Self, Tok.Line, Tok.Col, 0, 1);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utSL:
        begin
          Child := TSl.Create(FContext, Self, Tok.Line, Tok.Col, 0, 1);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utDL:
        begin
          Child := TDl.Create(FContext, Self, Tok.Line, Tok.Col, 0, 1);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utXMP:
        begin
          Child := TXmp.Create(FContext, Self, Tok.Line, Tok.Col);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utHide:
        begin
          Child := THide.Create(FContext, Self, Tok.Line, Tok.Col);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utParml:
        begin
          Child := TParml.Create(FContext, Self, Tok.Line, Tok.Col, 0, 1);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utNote:
        begin
          Child := TNote.Create(FContext, Self, Tok.Line, Tok.Col);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utWarning:
        begin
          Child := TWarning.Create(FContext, Self, Tok.Line, Tok.Col);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utCaution:
        begin
          Child := TCaution.Create(FContext, Self, Tok.Line, Tok.Col);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utLines:
        begin
          Child := TLines.Create(FContext, Self, Tok.Line, Tok.Col);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utFig:
        begin
          Child := TFig.Create(FContext, Self, Tok.Line, Tok.Col);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utArtwork:
        begin
          Child := TArtwork.Create(FContext, Self, Tok.Line, Tok.Col);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utArtLink:
        begin
          Child := TArtlink.Create(FContext, Self, Tok.Line, Tok.Col);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utEArtLink:
        begin
          Child := TEndArtlink.Create(FContext, Self, Tok.Line, Tok.Col);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utCGraphic:
        begin
          Child := TCGraphic.Create(FContext, Self, Tok.Line, Tok.Col);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utACViewport:
        begin
          Child := TAcViewport.Create(FContext, Self, Tok.Line, Tok.Col);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utECGraphic:
        begin
          Child := TECGraphic.Create(FContext, Self, Tok.Line, Tok.Col);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utTable:
        begin
          Child := TTable.Create(FContext, Self, Tok.Line, Tok.Col);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utETable:
        begin
          Child := TEndTable.Create(FContext, Self, Tok.Line, Tok.Col);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utNT:
        begin
          Child := TNt.Create(FContext, Self, Tok.Line, Tok.Col);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utI1:
        begin
          Child := TI1.Create(FContext, Self, Tok.Line, Tok.Col);
          TI1(Child).SetParent(FRes, ParentKey());
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utI2:
        begin
          Child := TI2.Create(FContext, Self, Tok.Line, Tok.Col);
          TI2(Child).SetParent(FRes, ParentKey());
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utICmd:
        begin
          Child := TICmd.Create(FContext, Self, Tok.Line, Tok.Col);
          TICmd(Child).SetParent(FRes, ParentKey());
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utISyn:
        begin
          Child := TISyn.Create(FContext, Self, Tok.Line, Tok.Col);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utH1, utH2, utH3, utH4, utH5, utH6:
        begin
          NewLevel := Ord(Tok.TagId) - Ord(utH1) + 1;
          if NewLevel <= FLevel then
            // A heading at or above this level ends this page.
            Break
          else if NewLevel > FLevel + 1 then
          begin
            FContext.RecordError('Heading level skipped at line ' +
              IntToStr(Tok.Line));
            Break;
          end
          else if FContext.HeaderCutOff() >= NewLevel then
            // Separate page: leave Tok for the document loop.
            Break
          else
          begin
            Child := THn.Create(FContext, Self, Tok.Line, Tok.Col, NewLevel);
            AppendChild(Child);
            Tok := Child.Parse(Tok);
          end;
        end;
      utFn:
        // Footnote pages are created by the document loop.
        Break;
    else
      // Hn::parse: parseBlock and parseListBlock both miss, so
      // parseCleanup reports the tag and skips its attributes.
      ParseCleanup(Tok);
    end;
  end;
  Result := Tok;
end;

procedure THn.Linearize(APage: TPage; ARoot: Boolean);
var
  I: Int;
begin
  // A heading deeper than the cut-off is linearized into its
  // parent page's cell instead of starting a new page. A heading
  // with a tutorial is added too, so its begin-hide sequence is
  // encoded (Hn::buildText in the C++).
  if (FContext.HeaderCutOff() < FLevel) or
     ((FEtcFlags and $0080) <> 0) then
    APage.AddElement(Self);
  for I := 0 to FChildren.Count - 1 do
    FChildren.Items[I].Linearize(APage, False);
end;

procedure THn.BuildText(ACell: TCell);
var
  Start: Int;
  Text: string;
begin
  if (FEtcFlags and $0080) = 0 then
    Exit;
  Text := FTutorial;
  if Length(Text) > 253 then
    Text := Copy(Text, 0, 253);
  // ESC, patched size, 0x15 (begin hide), tutorial text.
  Start := Length(ACell.EncodedText);
  ACell.AddByte(CellEscape);
  ACell.AddByte(0);
  ACell.AddByte($15);
  if Text <> '' then
    ACell.AddText(Text);
  ACell.UpdateByte(Start + 1, Byte(ACell.GetPos(Start) - 1));
end;

function TFn.Id: string;
begin
  Result := FId;
end;

function TFn.ParseAttributes: TToken;
var
  Tok: TToken;
  Key: string;
  Value: string;
begin
  Tok := FContext.NextToken();
  while Tok.Kind <> ttTagEnd do
  begin
    if Tok.Kind = ttAttribute then
    begin
      SplitAttribute(Tok.Text, Key, Value);
      if Key = 'id' then
      begin
        FId := StrUpper(Value);
        // Fn::parseAttributes only interns ids for HLP files.
        if not FContext.IsInf() then
          FContext.AddToDict(FId);
      end
      else
        FContext.RecordError('Attribute ' + Key + ' not defined at line ' +
          IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttFlag then
    begin
      FContext.RecordError('Flag ' + Tok.Text + ' not defined at line ' +
        IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttErrorTag then
      raise Exception.Create('Syntax error in tag at line ' +
        IntToStr(Tok.Line))
    else if Tok.Kind = ttEnd then
      raise Exception.Create('Unexpected end of input in tag')
    else
    begin
      FContext.RecordError('Tag syntax error at line ' + IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end;
  end;
  if FId = '' then
    FContext.RecordError('Footnote without id');
  Result := FContext.NextToken();
end;

function TFn.Parse(ATok: TToken): TToken;
var
  Tok: TToken;
  Child: TElement;
begin
  Tok := ParseAttributes();
  while (Tok.Kind <> ttEnd) and
        not ((Tok.Kind = ttTag) and (Tok.TagId = utEUserDoc)) do
  begin
    if (Tok.Kind = ttTag) and (Tok.TagId = utEFN) then
    begin
      // Fn::parse uses Tag::parseAttributes for :efn, which
      // reports attributes/flags instead of skipping them.
      Tok := inherited ParseAttributes();
      Break;
    end
    else if ParseInline(Tok) then
      Continue
    else if Tok.Kind = ttTag then
    begin
      case Tok.TagId of
        utP:
          begin
            Child := TP.Create(FContext, Self, Tok.Line, Tok.Col);
            AppendChild(Child);
            Tok := Child.Parse(Tok);
          end;
        utUL:
          begin
            Child := TUl.Create(FContext, Self, Tok.Line, Tok.Col, 0, 1);
            AppendChild(Child);
            Tok := Child.Parse(Tok);
          end;
        utOL:
          begin
            Child := TOl.Create(FContext, Self, Tok.Line, Tok.Col, 0, 1);
            AppendChild(Child);
            Tok := Child.Parse(Tok);
          end;
        utDL:
          begin
            Child := TDl.Create(FContext, Self, Tok.Line, Tok.Col, 0, 1);
            AppendChild(Child);
            Tok := Child.Parse(Tok);
          end;
        utSL:
          begin
            Child := TSl.Create(FContext, Self, Tok.Line, Tok.Col, 0, 1);
            AppendChild(Child);
            Tok := Child.Parse(Tok);
          end;
        utXMP:
          begin
            Child := TXmp.Create(FContext, Self, Tok.Line, Tok.Col);
            AppendChild(Child);
            Tok := Child.Parse(Tok);
          end;
        utHide:
          begin
            Child := THide.Create(FContext, Self, Tok.Line, Tok.Col);
            AppendChild(Child);
            Tok := Child.Parse(Tok);
          end;
        utParml:
          begin
            Child := TParml.Create(FContext, Self, Tok.Line, Tok.Col, 0, 1);
            AppendChild(Child);
            Tok := Child.Parse(Tok);
          end;
        utNote:
          begin
            Child := TNote.Create(FContext, Self, Tok.Line, Tok.Col);
            AppendChild(Child);
            Tok := Child.Parse(Tok);
          end;
        utWarning:
          begin
            Child := TWarning.Create(FContext, Self, Tok.Line, Tok.Col);
            AppendChild(Child);
            Tok := Child.Parse(Tok);
          end;
        utCaution:
          begin
            Child := TCaution.Create(FContext, Self, Tok.Line, Tok.Col);
            AppendChild(Child);
            Tok := Child.Parse(Tok);
          end;
        utLines:
          begin
            Child := TLines.Create(FContext, Self, Tok.Line, Tok.Col);
            AppendChild(Child);
            Tok := Child.Parse(Tok);
          end;
        utFig:
          begin
            Child := TFig.Create(FContext, Self, Tok.Line, Tok.Col);
            AppendChild(Child);
            Tok := Child.Parse(Tok);
          end;
        utArtwork:
          begin
            Child := TArtwork.Create(FContext, Self, Tok.Line, Tok.Col);
            AppendChild(Child);
            Tok := Child.Parse(Tok);
          end;
        utArtLink:
          begin
            Child := TArtlink.Create(FContext, Self, Tok.Line, Tok.Col);
            AppendChild(Child);
            Tok := Child.Parse(Tok);
          end;
        utEArtLink:
          begin
            Child := TEndArtlink.Create(FContext, Self, Tok.Line, Tok.Col);
            AppendChild(Child);
            Tok := Child.Parse(Tok);
          end;
        utCGraphic:
          begin
            Child := TCGraphic.Create(FContext, Self, Tok.Line, Tok.Col);
            AppendChild(Child);
            Tok := Child.Parse(Tok);
          end;
        utACViewport:
          begin
            Child := TAcViewport.Create(FContext, Self, Tok.Line, Tok.Col);
            AppendChild(Child);
            Tok := Child.Parse(Tok);
          end;
        utECGraphic:
          begin
            Child := TECGraphic.Create(FContext, Self, Tok.Line, Tok.Col);
            AppendChild(Child);
            Tok := Child.Parse(Tok);
          end;
        utTable:
          begin
            Child := TTable.Create(FContext, Self, Tok.Line, Tok.Col);
            AppendChild(Child);
            Tok := Child.Parse(Tok);
          end;
        utETable:
          begin
            Child := TEndTable.Create(FContext, Self, Tok.Line, Tok.Col);
            AppendChild(Child);
            Tok := Child.Parse(Tok);
          end;
        utNT:
          begin
            Child := TNt.Create(FContext, Self, Tok.Line, Tok.Col);
            AppendChild(Child);
            Tok := Child.Parse(Tok);
          end;
      else
        // Fn::parse: parseBlock and parseListBlock both miss, so
        // parseCleanup reports the tag and skips its attributes.
        ParseCleanup(Tok);
      end;
    end
    else
      Break;
  end;
  Result := Tok;
end;

procedure TFn.Linearize(APage: TPage; ARoot: Boolean);
var
  I: Int;
begin
  for I := 0 to FChildren.Count - 1 do
    FChildren.Items[I].Linearize(APage, False);
end;

procedure TUl.Linearize(APage: TPage; ARoot: Boolean);
var
  I: Int;
begin
  for I := 0 to FChildren.Count - 1 do
    FChildren.Items[I].Linearize(APage, False);
  if FEndUlSeen then
  begin
    APage.AddElement(TEndUl.Create(FContext, Self, FLine, FCol));
    // C++ appends a BrCmd after :eul, but only at the top level.
    if FNestLevel = 0 then
      APage.AddElement(TBrCmd.Create(FContext, Self, FLine, FCol));
  end;
end;

function TUl.ParseAttributes: TToken;
var
  Tok: TToken;
begin
  Tok := FContext.NextToken();
  while Tok.Kind <> ttTagEnd do
  begin
    if Tok.Kind = ttFlag then
    begin
      if Tok.Text = 'compact' then
        FCompact := True
      else if Tok.Text = 'verycompact' then
        FVeryCompact := True
      else
        FContext.RecordError('Flag ' + Tok.Text + ' not defined at line ' +
          IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttAttribute then
    begin
      FContext.RecordError('Attribute ' + Tok.Text + ' not defined at line ' +
        IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttErrorTag then
      raise Exception.Create('Syntax error in tag at line ' +
        IntToStr(Tok.Line))
    else if Tok.Kind = ttEnd then
      raise Exception.Create('Unexpected end of input in tag')
    else
    begin
      FContext.RecordError('Tag syntax error at line ' + IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end;
  end;
  Result := FContext.NextToken();
end;

constructor TUl.Create(AContext: IParseContext; AParent: TElement;
  ALine: Int; ACol: Int; ANestLevel: Int; AIndent: Int);
begin
  inherited Create(AContext, AParent, ALine, ACol);
  FNestLevel := ANestLevel;
  FIndent := AIndent;
end;

function TUl.Parse(ATok: TToken): TToken;
var
  Tok: TToken;
  Child: TElement;
  NeedLine: Boolean;
begin
  FCompact := False;
  FVeryCompact := False;
  FEndUlSeen := False;
  NeedLine := True;
  Tok := ParseAttributes();
  while (Tok.Kind <> ttEnd) and
        not ((Tok.Kind = ttTag) and (Tok.TagId = utEUserDoc)) do
  begin
    if ParseInline(Tok) then
      Continue;
    if Tok.Kind <> ttTag then
      Break;
    case Tok.TagId of
      utLI:
        begin
          Child := TUlLi.Create(FContext, Self, Tok.Line, Tok.Col,
            FNestLevel, FVeryCompact or (FCompact and not NeedLine),
            FIndent);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
          NeedLine := False;
        end;
      utOL:
        begin
          // Ul::parse passes nest level 0 for an :ol child.
          Child := TOl.Create(FContext, Self, Tok.Line, Tok.Col,
            0, NestedIndent(FIndent, False));
          AppendChild(Child);
          Tok := Child.Parse(Tok);
          NeedLine := True;
        end;
      utDL:
        begin
          Child := TDl.Create(FContext, Self, Tok.Line, Tok.Col,
            FNestLevel + 1, NestedIndent(FIndent, False));
          AppendChild(Child);
          Tok := Child.Parse(Tok);
          NeedLine := True;
        end;
      utLP:
        begin
          // Ul::parse: a direct :lp uses indent + 2.
          Child := TLp.Create(FContext, Self, Tok.Line, Tok.Col,
            FIndent + 2);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utPARML:
        begin
          Child := TParml.Create(FContext, Self, Tok.Line, Tok.Col,
            FNestLevel + 1, NestedIndent(FIndent, False));
          AppendChild(Child);
          Tok := Child.Parse(Tok);
          NeedLine := True;
        end;
      utSL:
        begin
          // Ul::parse passes nest level 0 for an :sl child.
          Child := TSl.Create(FContext, Self, Tok.Line, Tok.Col,
            0, NestedIndent(FIndent, False));
          AppendChild(Child);
          Tok := Child.Parse(Tok);
          NeedLine := True;
        end;
      utUL:
        begin
          Child := TUl.Create(FContext, Self, Tok.Line, Tok.Col,
            FNestLevel + 1, NestedIndent(FIndent, False));
          AppendChild(Child);
          Tok := Child.Parse(Tok);
          NeedLine := True;
        end;
      utEUL:
        begin
          // Recorded as a flag (not a child, so :li counts stay
          // exact); Linearize emits a TEndUl element at the end.
          FEndUlSeen := True;
          Tok := SkipAttributes();
          Break;
        end;
    else
      // Ul::parse: unhandled tag -> ERR1_NOENDLIST, return the
      // token unconsumed to the parent.
      FContext.RecordCodedErrorAt(ERR1_NOENDLIST,
        FContext.SourceFileName(), Tok.Line, Tok.Col, Tok.Text);
      Break;
    end;
  end;
  Result := Tok;
end;

function TUlLi.Parse(ATok: TToken): TToken;
var
  Tok: TToken;
  Child: TElement;
begin
  Tok := ParseAttributes();
  while (Tok.Kind <> ttEnd) and
        not ((Tok.Kind = ttTag) and (Tok.TagId = utEUserDoc)) do
  begin
    if ParseInline(Tok) then
      Continue;
    if (Tok.Kind = ttTag) and (Tok.TagId = utLI) then
      // Next item: return to TUl, which creates the next TUlLi.
      Break
    else if (Tok.Kind = ttTag) and (Tok.TagId = utEUL) then
      Break
    else if (Tok.Kind = ttTag) and (Tok.TagId = utLP) then
    begin
      Child := TP.Create(FContext, Self, Tok.Line, Tok.Col);
      AppendChild(Child);
      Tok := Child.Parse(Tok);
    end
    else if (Tok.Kind = ttTag) and (Tok.TagId = utOL) then
    begin
      // Nested lists bubble to Ul::parse in the C++, which passes
      // nest level 0 for :ol and :sl children.
      Child := TOl.Create(FContext, Self, Tok.Line, Tok.Col, 0,
        NestedIndent(FIndent, False));
      AppendChild(Child);
      Tok := Child.Parse(Tok);
    end
    else if (Tok.Kind = ttTag) and (Tok.TagId = utUL) then
    begin
      Child := TUl.Create(FContext, Self, Tok.Line, Tok.Col,
        FLevel + 1, NestedIndent(FIndent, False));
      AppendChild(Child);
      Tok := Child.Parse(Tok);
    end
    else if (Tok.Kind = ttTag) and (Tok.TagId = utDL) then
    begin
      Child := TDl.Create(FContext, Self, Tok.Line, Tok.Col, FLevel + 1,
        NestedIndent(FIndent, False));
      AppendChild(Child);
      Tok := Child.Parse(Tok);
    end
    else if (Tok.Kind = ttTag) and (Tok.TagId = utSL) then
    begin
      Child := TSl.Create(FContext, Self, Tok.Line, Tok.Col, 0,
        NestedIndent(FIndent, False));
      AppendChild(Child);
      Tok := Child.Parse(Tok);
    end
    else if (Tok.Kind = ttTag) and (Tok.TagId = utParml) then
    begin
      Child := TParml.Create(FContext, Self, Tok.Line, Tok.Col, FLevel + 1,
        NestedIndent(FIndent, False));
      AppendChild(Child);
      Tok := Child.Parse(Tok);
    end
    else
      Break;
  end;
  Result := Tok;
end;

constructor TUlLi.Create(AContext: IParseContext; AParent: TElement;
  ALine: Int; ACol: Int; ANestLevel: Int; ACompact: Boolean;
  AIndent: Int);
var
  I: Int;
  Leads: Int;
begin
  inherited Create(AContext, AParent, ALine, ACol);
  FCompact := ACompact;
  FLevel := ANestLevel;
  FIndent := AIndent;
  FBulletText := AContext.UlBullet(ANestLevel);
  // Length counts UTF-8 bytes; C++ compares wstring .size(), so a
  // bullet is "single" when it is one codepoint, i.e. exactly one
  // lead byte (byte < $80 or >= $C0).
  Leads := 0;
  for I := 0 to Length(FBulletText) - 1 do
    if (OrdAt(FBulletText, I) < $80) or (OrdAt(FBulletText, I) >= $C0) then
      Inc(Leads);
  FSingleChar := Leads = 1;
  AContext.AddToDict(FBulletText);
end;

procedure TUlLi.BuildLocalDict(APage: TPage; var ANeedNewCell: Boolean;
  var AToggleSpacing: Boolean);
begin
  ANeedNewCell := APage.AddTextToLD(FContext.GlobalIndex(FBulletText));
  AToggleSpacing := False;
end;

procedure TUlLi.BuildText(ACell: TCell);
begin
  // UlLi::parse children, in order: Lm(indent), P or BrCmd when
  // compact, LiteralWhiteSpace + TextWord(bullet) when the bullet
  // is a single character, then Lm(indent + 2).
  ACell.AddByte(CellEscape);
  ACell.AddByte(3);
  ACell.AddByte(2);
  ACell.AddByte(Byte(FIndent));
  if FCompact then
    ACell.AddByte(CellLineBreak)
  else
    ACell.AddByte(CellEndParagraph);
  if FSingleChar then
  begin
    ACell.AddByte(CellToggleSpacing);
    ACell.AddByte(CellSpace);
  end;
  if FSingleChar then
    ACell.AddByte(CellToggleSpacing);
  ACell.AddWord(ACell.LDIndex(FContext.GlobalIndex(FBulletText)));
  ACell.AddByte(CellEscape);
  ACell.AddByte(3);
  ACell.AddByte(2);
  ACell.AddByte(Byte(FIndent + 2));
end;

function TEndUl.Parse(ATok: TToken): TToken;
begin
  Result := SkipAttributes();
end;

procedure TEndUl.BuildText(ACell: TCell);
begin
  // EUl::buildText: restore the left margin to 1.
  ACell.AddByte(CellEscape);
  ACell.AddByte(3);
  ACell.AddByte(2);
  ACell.AddByte(1);
end;

constructor TOl.Create(AContext: IParseContext; AParent: TElement;
  ALine: Int; ACol: Int; ANestLevel: Int; AIndent: Int);
begin
  inherited Create(AContext, AParent, ALine, ACol);
  FNestLevel := ANestLevel;
  FIndent := AIndent;
end;

function TOl.ParseAttributes: TToken;
var
  Tok: TToken;
begin
  Tok := FContext.NextToken();
  while Tok.Kind <> ttTagEnd do
  begin
    if Tok.Kind = ttFlag then
    begin
      if Tok.Text = 'compact' then
        FCompact := True
      else if Tok.Text = 'verycompact' then
        FVeryCompact := True
      else
        FContext.RecordCodedErrorAt(ERR1_ATTRNOTDEF,
          FContext.SourceFileName(), Tok.Line, Tok.Col, Tok.Text);
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttAttribute then
    begin
      FContext.RecordCodedErrorAt(ERR1_ATTRNOTDEF,
        FContext.SourceFileName(), Tok.Line, Tok.Col, Tok.Text);
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttErrorTag then
      raise Exception.Create('Syntax error in tag at line ' +
        IntToStr(Tok.Line))
    else if Tok.Kind = ttEnd then
      raise Exception.Create('Unexpected end of input in tag')
    else
    begin
      FContext.RecordCodedErrorAt(ERR1_TAGSYNTAX,
        FContext.SourceFileName(), Tok.Line, Tok.Col, Tok.Text);
      Tok := FContext.NextToken();
    end;
  end;
  Result := FContext.NextToken();
end;

procedure TOl.Linearize(APage: TPage; ARoot: Boolean);
var
  I: Int;
begin
  for I := 0 to FChildren.Count - 1 do
    FChildren.Items[I].Linearize(APage, False);
  if FEndOlSeen then
  begin
    APage.AddElement(TEndOl.Create(FContext, Self, FLine, FCol));
    if FNestLevel = 0 then
      APage.AddElement(TBrCmd.Create(FContext, Self, FLine, FCol));
  end;
end;

function TOl.Parse(ATok: TToken): TToken;
var
  Tok: TToken;
  Child: TElement;
  ItemCount: Int;
  NeedLine: Boolean;
begin
  FCompact := False;
  FVeryCompact := False;
  FEndOlSeen := False;
  ItemCount := 0;
  NeedLine := True;
  Tok := ParseAttributes();
  while (Tok.Kind <> ttEnd) and
        not ((Tok.Kind = ttTag) and (Tok.TagId = utEUserDoc)) do
  begin
    if ParseInline(Tok) then
      Continue;
    if Tok.Kind <> ttTag then
      Break;
    case Tok.TagId of
      utLI:
        begin
          // _veryCompact || ( _compact && !needLine ): the first
          // item after the list start still gets a paragraph break.
          Child := TOlLi.Create(FContext, Self, Tok.Line, Tok.Col,
            ItemCount, FNestLevel,
            FVeryCompact or (FCompact and not NeedLine), FIndent);
          Inc(ItemCount);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
          NeedLine := False;
        end;
      utDL:
        begin
          Child := TDl.Create(FContext, Self, Tok.Line, Tok.Col,
            FNestLevel + 1, NestedIndent(FIndent, False));
          AppendChild(Child);
          Tok := Child.Parse(Tok);
          NeedLine := True;
        end;
      utOL:
        begin
          Child := TOl.Create(FContext, Self, Tok.Line, Tok.Col,
            FNestLevel + 1, NestedIndent(FIndent, False));
          AppendChild(Child);
          Tok := Child.Parse(Tok);
          NeedLine := True;
        end;
      utLP:
        begin
          // Ol::parse: a direct :lp uses indent + 3.
          Child := TLp.Create(FContext, Self, Tok.Line, Tok.Col,
            FIndent + 3);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
          NeedLine := True;
        end;
      utPARML:
        begin
          Child := TParml.Create(FContext, Self, Tok.Line, Tok.Col,
            FNestLevel + 1, NestedIndent(FIndent, False));
          AppendChild(Child);
          Tok := Child.Parse(Tok);
          NeedLine := True;
        end;
      utSL:
        begin
          // Ol::parse passes nest level 0 for :sl and :ul children.
          Child := TSl.Create(FContext, Self, Tok.Line, Tok.Col,
            0, NestedIndent(FIndent, False));
          AppendChild(Child);
          Tok := Child.Parse(Tok);
          NeedLine := True;
        end;
      utUL:
        begin
          Child := TUl.Create(FContext, Self, Tok.Line, Tok.Col,
            0, NestedIndent(FIndent, False));
          AppendChild(Child);
          Tok := Child.Parse(Tok);
          NeedLine := True;
        end;
      utEOL:
        begin
          // Recorded as a flag (not a child); Linearize emits a
          // TEndOl element at the end. Parse through TEndOl so
          // attributes/flags on :eol are reported.
          FEndOlSeen := True;
          // EOl has no parse() in the C++: base parseAttributes
          // reports attributes/flags on the end tag.
          Tok := inherited ParseAttributes();
          Break;
        end;
    else
      // Ol::parse: unhandled tag -> ERR1_NOENDLIST, return the
      // token unconsumed to the parent.
      FContext.RecordCodedErrorAt(ERR1_NOENDLIST,
        FContext.SourceFileName(), Tok.Line, Tok.Col, Tok.Text);
      Break;
    end;
  end;
  Result := Tok;
end;

constructor TOlLi.Create(AContext: IParseContext; AParent: TElement;
  ALine: Int; ACol: Int; AItemNumber: Int; ANestLevel: Int;
  ACompact: Boolean; AIndent: Int);
var
  Chars: string;
begin
  inherited Create(AContext, AParent, ALine, ACol);
  FItemNumber := AItemNumber;
  FLevel := ANestLevel;
  FIndent := AIndent;
  FCompact := ACompact;
  if ANestLevel mod 2 = 1 then
  begin
    // olChar( itemNumber ): the letter index is the item number
    // (modulo the olChars length), not the nest level.
    Chars := AContext.OLChars();
    if Chars = '' then
      Chars := 'abcdefghijklmnopqrstuvwxyz';
    FNumberText := Chr(OrdAt(Chars, AItemNumber mod Length(Chars)));
  end
  else
    FNumberText := IntToStr(AItemNumber + 1);
  FCloserText := AContext.OlClose(ANestLevel);
  AContext.AddToDict(FNumberText);
  AContext.AddToDict(FCloserText);
end;

function TOlLi.NumberText: string;
begin
  Result := FNumberText;
end;

function TOlLi.CloserText: string;
begin
  Result := FCloserText;
end;

function TOlLi.Parse(ATok: TToken): TToken;
var
  Tok: TToken;
  Child: TElement;
begin
  Tok := ParseAttributes();
  while (Tok.Kind <> ttEnd) and
        not ((Tok.Kind = ttTag) and (Tok.TagId = utEUserDoc)) do
  begin
    if ParseInline(Tok) then
      Continue;
    if (Tok.Kind = ttTag) and (Tok.TagId = utLI) then
      // Next item: return to TOl, which creates the next TOlLi.
      Break
    else if (Tok.Kind = ttTag) and (Tok.TagId = utEOL) then
      Break
    else if (Tok.Kind = ttTag) and (Tok.TagId = utP) then
    begin
      // parseBlock: a :p inside :li is a child of the item.
      Child := TP.Create(FContext, Self, Tok.Line, Tok.Col);
      AppendChild(Child);
      Tok := Child.Parse(Tok);
    end
    else if (Tok.Kind = ttTag) and (Tok.TagId = utLP) then
    begin
      Child := TP.Create(FContext, Self, Tok.Line, Tok.Col);
      AppendChild(Child);
      Tok := Child.Parse(Tok);
    end
    else if (Tok.Kind = ttTag) and (Tok.TagId = utUL) then
    begin
      // OlLi bubbles to Ol::parse in the C++, which passes nest
      // level 0 for :ul and :sl children.
      Child := TUl.Create(FContext, Self, Tok.Line, Tok.Col, 0,
        NestedIndent(FIndent, False));
      AppendChild(Child);
      Tok := Child.Parse(Tok);
    end
    else if (Tok.Kind = ttTag) and (Tok.TagId = utOL) then
    begin
      Child := TOl.Create(FContext, Self, Tok.Line, Tok.Col, FLevel + 1,
        NestedIndent(FIndent, False));
      AppendChild(Child);
      Tok := Child.Parse(Tok);
    end
    else if (Tok.Kind = ttTag) and (Tok.TagId = utDL) then
    begin
      Child := TDl.Create(FContext, Self, Tok.Line, Tok.Col, FLevel + 1,
        NestedIndent(FIndent, False));
      AppendChild(Child);
      Tok := Child.Parse(Tok);
    end
    else if (Tok.Kind = ttTag) and (Tok.TagId = utSL) then
    begin
      Child := TSl.Create(FContext, Self, Tok.Line, Tok.Col, 0,
        NestedIndent(FIndent, False));
      AppendChild(Child);
      Tok := Child.Parse(Tok);
    end
    else if (Tok.Kind = ttTag) and (Tok.TagId = utParml) then
    begin
      Child := TParml.Create(FContext, Self, Tok.Line, Tok.Col, FLevel + 1,
        NestedIndent(FIndent, False));
      AppendChild(Child);
      Tok := Child.Parse(Tok);
    end
    else
      Break;
  end;
  Result := Tok;
end;

procedure TOlLi.BuildLocalDict(APage: TPage; var ANeedNewCell: Boolean;
  var AToggleSpacing: Boolean);
begin
  ANeedNewCell := APage.AddTextToLD(FContext.GlobalIndex(FNumberText));
  if APage.AddTextToLD(FContext.GlobalIndex(FCloserText)) then
    ANeedNewCell := True;
  AToggleSpacing := False;
end;

procedure TOlLi.BuildText(ACell: TCell);
begin
  // OlLi::parse children, in order: Lm(indent), P or BrCmd when
  // compact, then the number/closer, then Lm(indent + 3).
  // Odd nest levels and items < 10 get a LiteralWhiteSpace
  // (TOGGLE, SPACE) before the number; item >= 10 gets a
  // toggle-spaced number word instead. The closer is always a
  // toggle-spaced Punctuation.
  ACell.AddByte(CellEscape);
  ACell.AddByte(3);
  ACell.AddByte(2);
  ACell.AddByte(Byte(FIndent));
  if FCompact then
    ACell.AddByte(CellLineBreak)
  else
    ACell.AddByte(CellEndParagraph);
  if (FLevel mod 2 = 1) or (FItemNumber < 9) then
  begin
    ACell.AddByte(CellToggleSpacing);
    ACell.AddByte(CellSpace);
    ACell.AddWord(ACell.LDIndex(FContext.GlobalIndex(FNumberText)));
  end
  else
  begin
    ACell.AddByte(CellToggleSpacing);
    ACell.AddWord(ACell.LDIndex(FContext.GlobalIndex(FNumberText)));
  end;
  ACell.AddByte(CellToggleSpacing);
  ACell.AddWord(ACell.LDIndex(FContext.GlobalIndex(FCloserText)));
  ACell.AddByte(CellEscape);
  ACell.AddByte(3);
  ACell.AddByte(2);
  ACell.AddByte(Byte(FIndent + 3));
end;

function TEndOl.Parse(ATok: TToken): TToken;
begin
  Result := SkipAttributes();
end;

procedure TEndOl.BuildText(ACell: TCell);
begin
  // EOl::buildText: restore the left margin to 1.
  ACell.AddByte(CellEscape);
  ACell.AddByte(3);
  ACell.AddByte(2);
  ACell.AddByte(1);
end;

function TSl.ParseAttributes: TToken;
var
  Tok: TToken;
begin
  Tok := FContext.NextToken();
  while Tok.Kind <> ttTagEnd do
  begin
    if Tok.Kind = ttFlag then
    begin
      if Tok.Text = 'compact' then
        FCompact := True
      else if Tok.Text = 'verycompact' then
        FVeryCompact := True
      else
        FContext.RecordCodedErrorAt(ERR1_ATTRNOTDEF,
          FContext.SourceFileName(), Tok.Line, Tok.Col, Tok.Text);
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttAttribute then
    begin
      FContext.RecordCodedErrorAt(ERR1_ATTRNOTDEF,
        FContext.SourceFileName(), Tok.Line, Tok.Col, Tok.Text);
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttErrorTag then
      raise Exception.Create('Syntax error in tag at line ' +
        IntToStr(Tok.Line))
    else if Tok.Kind = ttEnd then
      raise Exception.Create('Unexpected end of input in tag')
    else
    begin
      FContext.RecordCodedErrorAt(ERR1_TAGSYNTAX,
        FContext.SourceFileName(), Tok.Line, Tok.Col, Tok.Text);
      Tok := FContext.NextToken();
    end;
  end;
  Result := FContext.NextToken();
end;

procedure TSl.Linearize(APage: TPage; ARoot: Boolean);
var
  I: Int;
begin
  for I := 0 to FChildren.Count - 1 do
    FChildren.Items[I].Linearize(APage, False);
  if FEndSlSeen then
  begin
    APage.AddElement(TEndSl.Create(FContext, Self, FLine, FCol));
    if FNestLevel = 0 then
      APage.AddElement(TBrCmd.Create(FContext, Self, FLine, FCol));
  end;
end;

function TSl.Parse(ATok: TToken): TToken;
var
  Tok: TToken;
  Child: TElement;
  NeedLine: Boolean;
begin
  FCompact := False;
  FVeryCompact := False;
  FEndSlSeen := False;
  NeedLine := True;
  Tok := ParseAttributes();
  while (Tok.Kind <> ttEnd) and
        not ((Tok.Kind = ttTag) and (Tok.TagId = utEUserDoc)) do
  begin
    if ParseInline(Tok) then
      Continue;
    if Tok.Kind <> ttTag then
      Break;
    case Tok.TagId of
      utLI:
        begin
          // _veryCompact || ( _compact && !needLine ): the first
          // item after the list start still gets a paragraph break.
          Child := TSlLi.Create(FContext, Self, Tok.Line, Tok.Col,
            FVeryCompact or (FCompact and not NeedLine), FNestLevel,
            FIndent);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
          NeedLine := False;
        end;
      utLP:
        begin
          // Sl::parse: a direct :lp keeps the sl indent.
          Child := TLp.Create(FContext, Self, Tok.Line, Tok.Col, FIndent);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utUL:
        begin
          Child := TUl.Create(FContext, Self, Tok.Line, Tok.Col,
            FNestLevel + 1, NestedIndent(FIndent, True));
          AppendChild(Child);
          Tok := Child.Parse(Tok);
          NeedLine := True;
        end;
      utOL:
        begin
          Child := TOl.Create(FContext, Self, Tok.Line, Tok.Col,
            FNestLevel + 1, NestedIndent(FIndent, True));
          AppendChild(Child);
          Tok := Child.Parse(Tok);
          NeedLine := True;
        end;
      utSL:
        begin
          Child := TSl.Create(FContext, Self, Tok.Line, Tok.Col,
            FNestLevel + 1, NestedIndent(FIndent, True));
          AppendChild(Child);
          Tok := Child.Parse(Tok);
          NeedLine := True;
        end;
      utDL:
        begin
          Child := TDl.Create(FContext, Self, Tok.Line, Tok.Col,
            FNestLevel + 1, NestedIndent(FIndent, True));
          AppendChild(Child);
          Tok := Child.Parse(Tok);
          NeedLine := True;
        end;
      utPARML:
        begin
          Child := TParml.Create(FContext, Self, Tok.Line, Tok.Col,
            FNestLevel + 1, NestedIndent(FIndent, True));
          AppendChild(Child);
          Tok := Child.Parse(Tok);
          NeedLine := True;
        end;
      utESL:
        begin
          // Recorded as a flag (not a child); Linearize emits a
          // TEndSl element at the end. ESl has no parse() in the
          // C++: base parseAttributes reports attributes/flags.
          FEndSlSeen := True;
          Tok := inherited ParseAttributes();
          Break;
        end;
    else
      // Sl::parse: unhandled tag -> ERR1_NOENDLIST, return the
      // token unconsumed to the parent.
      FContext.RecordCodedErrorAt(ERR1_NOENDLIST,
        FContext.SourceFileName(), Tok.Line, Tok.Col, Tok.Text);
      Break;
    end;
  end;
  Result := Tok;
end;

constructor TSlLi.Create(AContext: IParseContext; AParent: TElement;
  ALine: Int; ACol: Int; ACompact: Boolean; ANestLevel: Int;
  AIndent: Int);
begin
  inherited Create(AContext, AParent, ALine, ACol);
  FCompact := ACompact;
  FLevel := ANestLevel;
  FIndent := AIndent;
end;

constructor TSl.Create(AContext: IParseContext; AParent: TElement;
  ALine: Int; ACol: Int; ANestLevel: Int; AIndent: Int);
begin
  inherited Create(AContext, AParent, ALine, ACol);
  FNestLevel := ANestLevel;
  FIndent := AIndent;
end;

constructor TDl.Create(AContext: IParseContext; AParent: TElement;
  ALine: Int; ACol: Int; ANestLevel: Int; AIndent: Int);
begin
  inherited Create(AContext, AParent, ALine, ACol);
  FNestLevel := ANestLevel;
  FIndent := AIndent;
end;

constructor TParml.Create(AContext: IParseContext; AParent: TElement;
  ALine: Int; ACol: Int; ANestLevel: Int; AIndent: Int);
begin
  inherited Create(AContext, AParent, ALine, ACol);
  FNestLevel := ANestLevel;
  FIndent := AIndent;
end;

function TSlLi.Parse(ATok: TToken): TToken;
var
  Tok: TToken;
  Child: TElement;
begin
  Tok := ParseAttributes();
  while (Tok.Kind <> ttEnd) and
        not ((Tok.Kind = ttTag) and (Tok.TagId = utEUserDoc)) do
  begin
    if ParseInline(Tok) then
      Continue;
    if (Tok.Kind = ttTag) and (Tok.TagId = utLI) then
      // Next item: return to TSl, which creates the next TSlLi.
      Break
    else if (Tok.Kind = ttTag) and (Tok.TagId = utESL) then
      Break
    else if (Tok.Kind = ttTag) and (Tok.TagId = utP) then
    begin
      // parseBlock: a :p inside :li is a child of the item.
      Child := TP.Create(FContext, Self, Tok.Line, Tok.Col);
      AppendChild(Child);
      Tok := Child.Parse(Tok);
    end
    else if (Tok.Kind = ttTag) and (Tok.TagId = utLP) then
    begin
      Child := TP.Create(FContext, Self, Tok.Line, Tok.Col);
      AppendChild(Child);
      Tok := Child.Parse(Tok);
    end
    else if (Tok.Kind = ttTag) and (Tok.TagId = utUL) then
    begin
      Child := TUl.Create(FContext, Self, Tok.Line, Tok.Col, FLevel + 1,
        NestedIndent(FIndent, True));
      AppendChild(Child);
      Tok := Child.Parse(Tok);
    end
    else if (Tok.Kind = ttTag) and (Tok.TagId = utOL) then
    begin
      Child := TOl.Create(FContext, Self, Tok.Line, Tok.Col, FLevel + 1,
        NestedIndent(FIndent, True));
      AppendChild(Child);
      Tok := Child.Parse(Tok);
    end
    else if (Tok.Kind = ttTag) and (Tok.TagId = utDL) then
    begin
      Child := TDl.Create(FContext, Self, Tok.Line, Tok.Col, FLevel + 1,
        NestedIndent(FIndent, True));
      AppendChild(Child);
      Tok := Child.Parse(Tok);
    end
    else if (Tok.Kind = ttTag) and (Tok.TagId = utSL) then
    begin
      Child := TSl.Create(FContext, Self, Tok.Line, Tok.Col, FLevel + 1,
        NestedIndent(FIndent, True));
      AppendChild(Child);
      Tok := Child.Parse(Tok);
    end
    else if (Tok.Kind = ttTag) and (Tok.TagId = utParml) then
    begin
      Child := TParml.Create(FContext, Self, Tok.Line, Tok.Col, FLevel + 1,
        NestedIndent(FIndent, True));
      AppendChild(Child);
      Tok := Child.Parse(Tok);
    end
    else
      Break;
  end;
  Result := Tok;
end;

procedure TSlLi.BuildText(ACell: TCell);
begin
  // SlLi::buildText: margin escape, then a line break when
  // compact, else end-of-paragraph.
  ACell.AddByte(CellEscape);
  ACell.AddByte(3);
  ACell.AddByte(2);
  ACell.AddByte(Byte(FIndent));
  if FCompact then
    ACell.AddByte(CellLineBreak)
  else
    ACell.AddByte(CellEndParagraph);
end;

function TEndSl.Parse(ATok: TToken): TToken;
begin
  Result := SkipAttributes();
end;

procedure TEndSl.BuildText(ACell: TCell);
begin
  // ESl::buildText: restore the left margin to 1.
  ACell.AddByte(CellEscape);
  ACell.AddByte(3);
  ACell.AddByte(2);
  ACell.AddByte(1);
end;

function TXmp.Parse(ATok: TToken): TToken;
var
  Tok: TToken;
  Child: TElement;
begin
  Tok := ParseAttributes();
  // Consume a newline just after the tag end, as in Xmp::parse.
  if (Tok.Kind = ttWhitespace) and (Length(Tok.Text) > 0) and
     (OrdAt(Tok.Text, 0) = Ord(#10)) then
    Tok := FContext.NextToken();
  while (Tok.Kind <> ttEnd) and
        not ((Tok.Kind = ttTag) and (Tok.TagId = utEUserDoc)) do
  begin
    if (Tok.Kind = ttTag) and (Tok.TagId = utEXMP) then
    begin
      Child := TEndXmp.Create(FContext, Self, Tok.Line, Tok.Col);
      AppendChild(Child);
      Tok := Child.Parse(Tok);
      Break;
    end;
    if ParseInline(Tok) then
      Continue
    else if Tok.Kind = ttTag then
      // As in Xmp::parse: a tag parseInline does not handle is
      // a parseCleanup error; the :xmp keeps scanning for :exmp.
      ParseCleanup(Tok)
    else
      Break;
  end;
  Result := Tok;
end;

procedure TXmp.BuildText(ACell: TCell);
begin
  // Xmp::buildText: begin monospaced.
  ACell.AddByte(CellEscape);
  ACell.AddByte(2);
  ACell.AddByte($0B);
end;

function TEndXmp.Parse(ATok: TToken): TToken;
begin
  // EXmp has no parse() in the C++, so Tag::parseAttributes
  // reports attributes/flags on :exmp instead of skipping them.
  Result := ParseAttributes();
end;

procedure TEndXmp.BuildText(ACell: TCell);
begin
  // EXmp::buildText: end monospaced.
  ACell.AddByte(CellEscape);
  ACell.AddByte(2);
  ACell.AddByte($0C);
end;

constructor THide.Create(AContext: IParseContext; AParent: TElement;
  ALine: Int; ACol: Int);
begin
  inherited Create(AContext, AParent, ALine, ACol);
  // Hide's constructor: nesting a :hide is ERR2_NEST.
  if FContext.HideActive() then
    FContext.RecordCodedError(ERR2_NEST, Self, '')
  else
    FContext.SetHideActive(True);
end;

function THide.ParseAttributes: TToken;
var
  Tok: TToken;
  Key: string;
  Value: string;
  I: Int;
begin
  FKeyPhrase := '';
  Tok := FContext.NextToken();
  while Tok.Kind <> ttTagEnd do
  begin
    if Tok.Kind = ttAttribute then
    begin
      SplitAttribute(Tok.Text, Key, Value);
      if Key = 'key' then
      begin
        // The C++ drops all single quotes from the key phrase.
        I := 0;
        while I < Length(Value) do
          if OrdAt(Value, I) = Ord('''') then
            Value := Copy(Value, 0, I) + Copy(Value, I + 1,
              Length(Value) - I - 1)
          else
            Inc(I);
        FKeyPhrase := Value;
      end
      else
        FContext.RecordCodedErrorAt(ERR1_ATTRNOTDEF,
          FContext.SourceFileName(), Tok.Line, Tok.Col, Key);
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttFlag then
    begin
      FContext.RecordCodedErrorAt(ERR1_ATTRNOTDEF,
        FContext.SourceFileName(), Tok.Line, Tok.Col, Tok.Text);
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttErrorTag then
      raise Exception.Create('Syntax error in tag at line ' +
        IntToStr(Tok.Line))
    else if Tok.Kind = ttEnd then
      raise Exception.Create('Unexpected end of input in tag')
    else
    begin
      FContext.RecordCodedErrorAt(ERR1_TAGSYNTAX,
        FContext.SourceFileName(), Tok.Line, Tok.Col, Tok.Text);
      Tok := FContext.NextToken();
    end;
  end;
  Result := FContext.NextToken();
end;

function THide.Parse(ATok: TToken): TToken;
var
  Tok: TToken;
  Child: TElement;
begin
  Tok := ParseAttributes();
  while (Tok.Kind <> ttEnd) and
        not ((Tok.Kind = ttTag) and (Tok.TagId = utEUserDoc)) do
  begin
    if (Tok.Kind = ttTag) and (Tok.TagId = utEHide) then
    begin
      Child := TEndHide.Create(FContext, Self, Tok.Line, Tok.Col);
      AppendChild(Child);
      // EHide has its own parse() in the C++ which is just
      // attribute reporting; parse it here (inherited from
      // TTag, as THide overrides ParseAttributes).
      Tok := inherited ParseAttributes();
      FContext.SetHideActive(False);
      Break;
    end;
    if ParseInline(Tok) then
      Continue
    else
      Break;
  end;
  Result := Tok;
end;

procedure THide.BuildText(ACell: TCell);
var
  Start: Int;
  Phrase: string;
  I: Int;
begin
  // Hide::buildText: ESC, patched size, 0x17, key phrase bytes.
  // A key longer than 253 encoded bytes is truncated silently.
  Phrase := FKeyPhrase;
  while (Length(Phrase) > 0) and (ACell.EncodedLength(Phrase) > 253) do
  begin
    // Drop the last UTF-8 sequence (walk back over continuations).
    I := Length(Phrase) - 1;
    while (I > 0) and (OrdAt(Phrase, I) and $C0 = $80) do
      Dec(I);
    Phrase := Copy(Phrase, 0, I);
  end;
  Start := ACell.GetPos();
  ACell.Reserve(ACell.EncodedLength(Phrase) + 3);
  ACell.AddByte(CellEscape);
  ACell.AddByte(2);
  ACell.AddByte($17);
  ACell.AddText(Phrase);
  ACell.UpdateByte(Start + 1, Byte(ACell.GetPos(Start) - 1));
end;

function TEndHide.Parse(ATok: TToken): TToken;
begin
  Result := SkipAttributes();
end;

procedure TEndHide.BuildText(ACell: TCell);
begin
  // EHide::buildText: end hide.
  ACell.AddByte(CellEscape);
  ACell.AddByte(2);
  ACell.AddByte($18);
end;

function TDl.ParseAttributes: TToken;
var
  Tok: TToken;
  Key: string;
  Value: string;
  Number: UInt32;
begin
  FTabSize := 10;
  FBreakage := 0;
  FCompact := False;
  Tok := FContext.NextToken();
  while Tok.Kind <> ttTagEnd do
  begin
    if Tok.Kind = ttAttribute then
    begin
      SplitAttribute(Tok.Text, Key, Value);
      if Key = 'tsize' then
      begin
        if ParseUInt(Value, Number) then
          FTabSize := Int(Number)
        else
          FContext.RecordError('Bad tsize value at line ' + IntToStr(Tok.Line));
      end
      else if Key = 'break' then
      begin
        if Value = 'none' then
          FBreakage := 0
        else if Value = 'fit' then
          FBreakage := 1
        else if Value = 'all' then
          FBreakage := 2
        else
          FContext.RecordError('Bad break value at line ' + IntToStr(Tok.Line));
      end
      else
        FContext.RecordError('Attribute ' + Key + ' not defined at line ' +
          IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttFlag then
    begin
      if Tok.Text = 'compact' then
        FCompact := True
      else
        FContext.RecordError('Flag ' + Tok.Text + ' not defined at line ' +
          IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttErrorTag then
      raise Exception.Create('Syntax error in tag at line ' +
        IntToStr(Tok.Line))
    else if Tok.Kind = ttEnd then
      raise Exception.Create('Unexpected end of input in tag')
    else
    begin
      FContext.RecordError('Tag syntax error at line ' + IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end;
  end;
  Result := FContext.NextToken();
end;

procedure TDl.Linearize(APage: TPage; ARoot: Boolean);
var
  I: Int;
begin
  for I := 0 to FChildren.Count - 1 do
    FChildren.Items[I].Linearize(APage, False);
  if FEndDlSeen then
  begin
    APage.AddElement(TEndDl.Create(FContext, Self, FLine, FCol));
    if FNestLevel = 0 then
      APage.AddElement(TBrCmd.Create(FContext, Self, FLine, FCol));
  end;
end;

function TDl.Parse(ATok: TToken): TToken;
var
  Tok: TToken;
  Child: TElement;
  First: Boolean;
  NeedDdHd: Boolean;
  DthdLength: Int;
begin
  FEndDlSeen := False;
  Tok := ParseAttributes();
  First := True;
  NeedDdHd := False;
  DthdLength := 0;
  while (Tok.Kind <> ttEnd) and
        not ((Tok.Kind = ttTag) and (Tok.TagId = utEUserDoc)) do
  begin
    if ParseInline(Tok) then
      Continue;
    if Tok.Kind <> ttTag then
      Break;
    if ParseBlockChild(Tok) then
      Continue;
    case Tok.TagId of
      utDTHD:
        begin
          if First then
          begin
            First := False;
            NeedDdHd := True;
            Child := TDtHd.Create(FContext, Self, Tok.Line, Tok.Col, FIndent);
            AppendChild(Child);
            Tok := Child.Parse(Tok);
            DthdLength := TDtHd(Child).TextLength();
          end
          else
          begin
            FContext.RecordError(':dthd not first in :dl at line ' +
              IntToStr(Tok.Line));
            Tok := SkipAttributes();
          end;
        end;
      utDDHD:
        begin
          if NeedDdHd then
          begin
            NeedDdHd := False;
            if DthdLength < FTabSize then
              DthdLength := FTabSize;
            Child := TDdHd.Create(FContext, Self, Tok.Line, Tok.Col, FIndent,
              DthdLength);
            AppendChild(Child);
            Tok := Child.Parse(Tok);
          end
          else
          begin
            FContext.RecordError(':ddhd without preceding :dthd at line ' +
              IntToStr(Tok.Line));
            Tok := SkipAttributes();
          end;
        end;
      utDT:
        begin
          if NeedDdHd then
          begin
            // :dthd without :ddhd: C++ records DLHEADMATCH and
            // drops the :dt entirely (skipping to after TAGEND).
            FContext.RecordError(':dt without preceding :ddhd at line ' +
              IntToStr(Tok.Line));
            NeedDdHd := False;
            Tok := SkipAttributes();
          end
          else
          begin
            Child := TDt.Create(FContext, Self, Tok.Line, Tok.Col, FIndent,
              FTabSize, FBreakage, FCompact and not First);
            AppendChild(Child);
            Tok := Child.Parse(Tok);
            First := False;
          end;
        end;
      utDD:
        begin
          // A :dd with no preceding :dt (or after :dthd/:ddhd).
          FContext.RecordError(':dd without preceding :dt at line ' +
            IntToStr(Tok.Line));
          Tok := SkipAttributes();
        end;
      utEDL:
        begin
          FEndDlSeen := True;
          Tok := SkipAttributes();
          Break;
        end;
      utDL:
        begin
          Child := TDl.Create(FContext, Self, Tok.Line, Tok.Col,
            FNestLevel + 1, NestedIndent(FIndent, False));
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utUL:
        begin
          Child := TUl.Create(FContext, Self, Tok.Line, Tok.Col,
            FNestLevel + 1, NestedIndent(FIndent, False));
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utOL:
        begin
          Child := TOl.Create(FContext, Self, Tok.Line, Tok.Col,
            FNestLevel + 1, NestedIndent(FIndent, False));
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utSL:
        begin
          // Dl::parse passes nest level 0 for an :sl child.
          Child := TSl.Create(FContext, Self, Tok.Line, Tok.Col,
            0, NestedIndent(FIndent, False));
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utParml:
        begin
          Child := TParml.Create(FContext, Self, Tok.Line, Tok.Col,
            FNestLevel + 1, NestedIndent(FIndent, False));
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
    else
      // Dl::parse: unhandled tag -> ERR1_NOENDLIST, return the
      // token unconsumed to the parent.
      FContext.RecordCodedErrorAt(ERR1_NOENDLIST,
        FContext.SourceFileName(), Tok.Line, Tok.Col, Tok.Text);
      Break;
    end;
  end;
  Result := Tok;
end;


constructor TDtHd.Create(AContext: IParseContext; AParent: TElement;
  ALine: Int; ACol: Int; AIndent: Int);
begin
  inherited Create(AContext, AParent, ALine, ACol);
  FIndent := AIndent;
  FTextLength := 0;
end;

function TDtHd.Parse(ATok: TToken): TToken;
var
  Tok: TToken;
begin
  Tok := ParseAttributes();
  while (Tok.Kind <> ttEnd) and
        not ((Tok.Kind = ttTag) and (Tok.TagId = utEUserDoc)) do
  begin
    if Tok.Kind = ttWord then
      Inc(FTextLength, Length(Tok.Text))
    else if Tok.Kind = ttPunctuation then
      Inc(FTextLength)
    else if Tok.Kind = ttWhitespace then
      Inc(FTextLength)
    else if Tok.Kind = ttEntity then
      Inc(FTextLength);
    if ParseInline(Tok) then
      Continue
    else
      Break;
  end;
  Result := Tok;
end;

procedure TDtHd.BuildText(ACell: TCell);
begin
  // Lm(indent) then P.
  ACell.AddByte(CellEscape);
  ACell.AddByte(3);
  ACell.AddByte(2);
  ACell.AddByte(Byte(FIndent));
  ACell.AddByte(CellEndParagraph);
end;

function TDtHd.TextLength: Int;
begin
  Result := FTextLength;
end;

constructor TDdHd.Create(AContext: IParseContext; AParent: TElement;
  ALine: Int; ACol: Int; AIndent: Int; ATabSize: Int);
begin
  inherited Create(AContext, AParent, ALine, ACol);
  FIndent := AIndent;
  FTabSize := ATabSize;
end;

function TDdHd.Parse(ATok: TToken): TToken;
var
  Tok: TToken;
begin
  Tok := ParseAttributes();
  while (Tok.Kind <> ttEnd) and
        not ((Tok.Kind = ttTag) and (Tok.TagId = utEUserDoc)) do
  begin
    if ParseInline(Tok) then
      Continue
    else
      Break;
  end;
  Result := Tok;
end;

procedure TDdHd.BuildText(ACell: TCell);
begin
  // Lm(indent + tabSize).
  ACell.AddByte(CellEscape);
  ACell.AddByte(3);
  ACell.AddByte(2);
  ACell.AddByte(Byte(FIndent + FTabSize));
end;

function TDdf.ParseAttributes: TToken;
var
  Tok: TToken;
  Key: string;
  Value: string;
  Number: UInt32;
begin
  FRes := 0;
  Tok := FContext.NextToken();
  while Tok.Kind <> ttTagEnd do
  begin
    if Tok.Kind = ttAttribute then
    begin
      SplitAttribute(Tok.Text, Key, Value);
      if Key = 'res' then
      begin
        if ParseUInt(Value, Number) then
        begin
          if (Number < 1) or (Number > 64000) then
            FContext.RecordError('Bad res value at line ' + IntToStr(Tok.Line))
          else
            FRes := UInt16(Number);
        end
        else
          FContext.RecordError('Bad res value at line ' + IntToStr(Tok.Line));
      end
      else
        FContext.RecordError('Attribute ' + Key + ' not defined at line ' +
          IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttFlag then
    begin
      FContext.RecordError('Flag ' + Tok.Text + ' not defined at line ' +
        IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttErrorTag then
      raise Exception.Create('Syntax error in tag at line ' +
        IntToStr(Tok.Line))
    else if Tok.Kind = ttEnd then
      raise Exception.Create('Unexpected end of input in tag')
    else
    begin
      FContext.RecordError('Tag syntax error at line ' + IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end;
  end;
  Result := FContext.NextToken();
end;

function TDdf.Parse(ATok: TToken): TToken;
begin
  Result := ParseAttributes();
end;

procedure TDdf.BuildText(ACell: TCell);
begin
  // Ddf::buildText records the -x cross-reference to its res.
  FContext.AddXRefByRes(FRes, SourceFile(), Line());
  // ESC 04 20 <word res>.
  ACell.AddByte(CellEscape);
  ACell.AddByte(4);
  ACell.AddByte($20);
  ACell.AddWord(FRes);
end;

constructor TDt.Create(AContext: IParseContext; AParent: TElement;
  ALine: Int; ACol: Int; AIndent: Int; ATabSize: Int;
  ABreakage: Int; ACompact: Boolean);
begin
  inherited Create(AContext, AParent, ALine, ACol);
  FIndent := AIndent;
  FTabSize := ATabSize;
  FBreakage := ABreakage;
  FCompact := ACompact;
  FTextLength := 0;
end;

function TDt.Parse(ATok: TToken): TToken;
var
  Tok: TToken;
  Child: TElement;
  DoBreak: Boolean;
begin
  Tok := ParseAttributes();
  while (Tok.Kind <> ttEnd) and
        not ((Tok.Kind = ttTag) and (Tok.TagId = utEUserDoc)) do
  begin
    if Tok.Kind = ttWord then
      Inc(FTextLength, Length(Tok.Text))
    else if Tok.Kind = ttPunctuation then
      Inc(FTextLength)
    else if (Tok.Kind = ttWhitespace) and (Length(Tok.Text) > 0) and
            (OrdAt(Tok.Text, 0) <> Ord(#10)) then
      Inc(FTextLength);
    if (Tok.Kind = ttTag) and (Tok.TagId = utDD) then
    begin
      if FBreakage = 2 then
        DoBreak := True
      else if FBreakage = 1 then
        DoBreak := FTextLength >= FTabSize
      else
        DoBreak := False;
      Child := TDd.Create(FContext, Self, Tok.Line, Tok.Col, FIndent,
        FTabSize, DoBreak);
      AppendChild(Child);
      Tok := Child.Parse(Tok);
      Continue;
    end;
    if ParseInline(Tok) then
      Continue
    else
      Break;
  end;
  Result := Tok;
end;

procedure TDt.BuildText(ACell: TCell);
begin
  // Dt inserts Lm(indent) and then P (or BrCmd when compact).
  ACell.AddByte(CellEscape);
  ACell.AddByte(3);
  ACell.AddByte(2);
  ACell.AddByte(Byte(FIndent));
  if FCompact then
    ACell.AddByte(CellLineBreak)
  else
    ACell.AddByte(CellEndParagraph);
end;

constructor TDd.Create(AContext: IParseContext; AParent: TElement;
  ALine: Int; ACol: Int; AIndent: Int; ATabSize: Int;
  ADoBreak: Boolean);
begin
  inherited Create(AContext, AParent, ALine, ACol);
  FIndent := AIndent;
  FTabSize := ATabSize;
  FDoBreak := ADoBreak;
end;

function TDd.Parse(ATok: TToken): TToken;
var
  Tok: TToken;
begin
  Tok := ParseAttributes();
  while (Tok.Kind <> ttEnd) and
        not ((Tok.Kind = ttTag) and (Tok.TagId = utEUserDoc)) do
  begin
    if (Tok.Kind = ttTag) and ((Tok.TagId = utDT) or
       (Tok.TagId = utDD) or (Tok.TagId = utEDL)) then
      Break;
    if ParseInline(Tok) then
      Continue
    else
      Break;
  end;
  Result := Tok;
end;

procedure TDd.BuildText(ACell: TCell);
begin
  // Dd inserts Lm(indent + tabSize), then BrCmd when breaking.
  ACell.AddByte(CellEscape);
  ACell.AddByte(3);
  ACell.AddByte(2);
  ACell.AddByte(Byte(FIndent + FTabSize));
  if FDoBreak then
    ACell.AddByte(CellLineBreak);
end;

function TEndDl.Parse(ATok: TToken): TToken;
begin
  Result := SkipAttributes();
end;

procedure TEndDl.BuildText(ACell: TCell);
begin
  // EDl::buildText: restore the left margin to 1.
  ACell.AddByte(CellEscape);
  ACell.AddByte(3);
  ACell.AddByte(2);
  ACell.AddByte(1);
end;

function TParml.ParseAttributes: TToken;
var
  Tok: TToken;
  Key: string;
  Value: string;
begin
  FTabSize := 10;
  FBreakage := 2;
  FCompact := False;
  Tok := FContext.NextToken();
  while Tok.Kind <> ttTagEnd do
  begin
    if Tok.Kind = ttAttribute then
    begin
      SplitAttribute(Tok.Text, Key, Value);
      if Key = 'tsize' then
        // wcstoul( value, 0, 10 ) truncated to a byte: no digits
        // is 0, trailing junk is ignored, no parse error.
        FTabSize := Int(WcstoulByte(Value))
      else if Key = 'break' then
      begin
        if Value = 'none' then
          FBreakage := 0
        else if Value = 'fit' then
          FBreakage := 1
        else if Value = 'all' then
          FBreakage := 2
        else
          FContext.RecordCodedErrorAt(ERR2_VALUE,
            FContext.SourceFileName(), Tok.Line, Tok.Col, Value);
      end
      else
        FContext.RecordCodedErrorAt(ERR1_ATTRNOTDEF,
          FContext.SourceFileName(), Tok.Line, Tok.Col, Key);
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttFlag then
    begin
      if Tok.Text = 'compact' then
        FCompact := True
      else
        FContext.RecordCodedErrorAt(ERR1_ATTRNOTDEF,
          FContext.SourceFileName(), Tok.Line, Tok.Col, Tok.Text);
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttErrorTag then
      raise Exception.Create('Syntax error in tag at line ' +
        IntToStr(Tok.Line))
    else if Tok.Kind = ttEnd then
      raise Exception.Create('Unexpected end of input in tag')
    else
    begin
      FContext.RecordCodedErrorAt(ERR1_TAGSYNTAX,
        FContext.SourceFileName(), Tok.Line, Tok.Col, Tok.Text);
      Tok := FContext.NextToken();
    end;
  end;
  Result := FContext.NextToken();
end;

procedure TParml.Linearize(APage: TPage; ARoot: Boolean);
var
  I: Int;
begin
  for I := 0 to FChildren.Count - 1 do
    FChildren.Items[I].Linearize(APage, False);
  if FEndParmlSeen then
  begin
    APage.AddElement(TEndParml.Create(FContext, Self, FLine, FCol));
    if FNestLevel = 0 then
      APage.AddElement(TBrCmd.Create(FContext, Self, FLine, FCol));
  end;
end;

function TParml.Parse(ATok: TToken): TToken;
var
  Tok: TToken;
  Child: TElement;
  NotFirst: Boolean;
begin
  FEndParmlSeen := False;
  Tok := ParseAttributes();
  NotFirst := False;
  while (Tok.Kind <> ttEnd) and
        not ((Tok.Kind = ttTag) and (Tok.TagId = utEUserDoc)) do
  begin
    if ParseInline(Tok) then
      Continue;
    if Tok.Kind <> ttTag then
      Break;
    if ParseBlockChild(Tok) then
      Continue;
    case Tok.TagId of
      utPT:
        begin
          Child := TPt.Create(FContext, Self, Tok.Line, Tok.Col, FIndent,
            FTabSize, FBreakage, FCompact and NotFirst);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
          NotFirst := True;
        end;
      utPD:
        begin
          FContext.RecordCodedErrorAt(ERR1_DLDTDDMATCH,
            FContext.SourceFileName(), Tok.Line, Tok.Col, Tok.Text);
          Tok := SkipAttributes();
        end;
      utEParml:
        begin
          // Recorded as a flag (not a child); Linearize emits a
          // TEndParml element at the end. EParml has no parse()
          // in the C++: base parseAttributes reports attributes.
          FEndParmlSeen := True;
          Tok := inherited ParseAttributes();
          Break;
        end;
      utDL:
        begin
          Child := TDl.Create(FContext, Self, Tok.Line, Tok.Col,
            FNestLevel + 1, NestedIndent(FIndent, False));
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utUL:
        begin
          Child := TUl.Create(FContext, Self, Tok.Line, Tok.Col,
            FNestLevel + 1, NestedIndent(FIndent, False));
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utOL:
        begin
          Child := TOl.Create(FContext, Self, Tok.Line, Tok.Col,
            FNestLevel + 1, NestedIndent(FIndent, False));
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utSL:
        begin
          // A :sl in :parml is created with nest level 0 in the C++.
          Child := TSl.Create(FContext, Self, Tok.Line, Tok.Col, 0,
            NestedIndent(FIndent, False));
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
    else
      // Parml::parse: unhandled tag -> ERR1_NOENDLIST, return
      // the token unconsumed to the parent.
      FContext.RecordCodedErrorAt(ERR1_NOENDLIST,
        FContext.SourceFileName(), Tok.Line, Tok.Col, Tok.Text);
      Break;
    end;
  end;
  Result := Tok;
end;

constructor TPt.Create(AContext: IParseContext; AParent: TElement;
  ALine: Int; ACol: Int; AIndent: Int; ATabSize: Int;
  ABreakage: Int; ACompact: Boolean);
begin
  inherited Create(AContext, AParent, ALine, ACol);
  FIndent := AIndent;
  FTabSize := ATabSize;
  FBreakage := ABreakage;
  FCompact := ACompact;
  FTextLength := 0;
end;

function TPt.Parse(ATok: TToken): TToken;
var
  Tok: TToken;
  Child: TElement;
  DoBreak: Boolean;
begin
  Tok := ParseAttributes();
  while (Tok.Kind <> ttEnd) and
        not ((Tok.Kind = ttTag) and (Tok.TagId = utEUserDoc)) do
  begin
    if Tok.Kind = ttWord then
      Inc(FTextLength, Length(Tok.Text))
    else if Tok.Kind = ttPunctuation then
      Inc(FTextLength)
    else if Tok.Kind = ttEntity then
      // An entity that is not a .nameit expansion counts as one.
      Inc(FTextLength)
    else if (Tok.Kind = ttWhitespace) and (Length(Tok.Text) > 0) and
            (OrdAt(Tok.Text, 0) <> Ord(#10)) then
      Inc(FTextLength);
    if (Tok.Kind = ttTag) and (Tok.TagId = utPD) then
    begin
      if FBreakage = 2 then
        DoBreak := True
      else if FBreakage = 1 then
        DoBreak := FTextLength >= FTabSize
      else
        DoBreak := False;
      Child := TPd.Create(FContext, Self, Tok.Line, Tok.Col, FIndent,
        FTabSize, DoBreak);
      AppendChild(Child);
      Tok := Child.Parse(Tok);
      Continue;
    end;
    if ParseInline(Tok) then
      Continue
    else
      Break;
  end;
  Result := Tok;
end;

procedure TPt.BuildText(ACell: TCell);
begin
  // Pt inserts Lm(indent) and then P (or BrCmd when compact).
  ACell.AddByte(CellEscape);
  ACell.AddByte(3);
  ACell.AddByte(2);
  ACell.AddByte(Byte(FIndent));
  if FCompact then
    ACell.AddByte(CellLineBreak)
  else
    ACell.AddByte(CellEndParagraph);
end;

constructor TPd.Create(AContext: IParseContext; AParent: TElement;
  ALine: Int; ACol: Int; AIndent: Int; ATabSize: Int;
  ADoBreak: Boolean);
begin
  inherited Create(AContext, AParent, ALine, ACol);
  FIndent := AIndent;
  FTabSize := ATabSize;
  FDoBreak := ADoBreak;
end;

function TPd.Parse(ATok: TToken): TToken;
var
  Tok: TToken;
begin
  Tok := ParseAttributes();
  while (Tok.Kind <> ttEnd) and
        not ((Tok.Kind = ttTag) and (Tok.TagId = utEUserDoc)) do
  begin
    if (Tok.Kind = ttTag) and ((Tok.TagId = utPT) or
       (Tok.TagId = utPD) or (Tok.TagId = utEParml)) then
      Break;
    if ParseInline(Tok) then
      Continue
    else
      Break;
  end;
  Result := Tok;
end;

procedure TPd.BuildText(ACell: TCell);
begin
  // Pd inserts Lm(indent + tabSize), then BrCmd when breaking.
  ACell.AddByte(CellEscape);
  ACell.AddByte(3);
  ACell.AddByte(2);
  ACell.AddByte(Byte(FIndent + FTabSize));
  if FDoBreak then
    ACell.AddByte(CellLineBreak);
end;

function TEndParml.Parse(ATok: TToken): TToken;
begin
  Result := SkipAttributes();
end;

procedure TEndParml.BuildText(ACell: TCell);
begin
  // EParml::buildText: restore the left margin to 1.
  ACell.AddByte(CellEscape);
  ACell.AddByte(3);
  ACell.AddByte(2);
  ACell.AddByte(1);
end;

// Expands '&name.' entity references in a callout label using the
// NLS table; unknown entities (other than 'colon', which the built-in
// defaults rely on) are left as-is.
function ExpandLabelEntities(const AText: string;
  AContext: IParseContext): string;
var
  Result2: string;
  I: Int;
  Amp: Int;
  Dot: Int;
  Key: string;
  Ch: string;
begin
  Result2 := '';
  I := 0;
  while I < Length(AText) do
  begin
    Amp := Pos('&', Copy(AText, I, Length(AText) - I));
    if Amp < 0 then
    begin
      Result2 := Result2 + Copy(AText, I, Length(AText) - I);
      Break;
    end;
    Amp := I + Amp;
    Dot := Pos('.', Copy(AText, Amp + 1, Length(AText) - Amp - 1));
    if Dot < 0 then
    begin
      Result2 := Result2 + Copy(AText, I, Length(AText) - I);
      Break;
    end;
    Dot := Amp + 1 + Dot;
    Key := Copy(AText, Amp + 1, Dot - Amp - 1);
    Result2 := Result2 + Copy(AText, I, Amp - I);
    if AContext.EntityChar(Key, Ch) then
      Result2 := Result2 + Ch
    else if Key = 'colon' then
      Result2 := Result2 + ':'
    else
      Result2 := Result2 + Copy(AText, Amp, Dot - Amp + 1);
    I := Dot + 1;
  end;
  Result := Result2;
end;

function TCallout.ParseAttributes: TToken;
var
  Tok: TToken;
  Key: string;
  Value: string;
begin
  FLabelText := '';
  Tok := FContext.NextToken();
  while Tok.Kind <> ttTagEnd do
  begin
    if Tok.Kind = ttAttribute then
    begin
      SplitAttribute(Tok.Text, Key, Value);
      if Key = 'text' then
        FLabelText := Value
      else
        FContext.RecordError('Attribute ' + Key + ' not defined at line ' +
          IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttFlag then
    begin
      FContext.RecordError('Flag ' + Tok.Text + ' not defined at line ' +
        IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttErrorTag then
      raise Exception.Create('Syntax error in tag at line ' +
        IntToStr(Tok.Line))
    else if Tok.Kind = ttEnd then
      raise Exception.Create('Unexpected end of input in tag')
    else
    begin
      FContext.RecordError('Tag syntax error at line ' + IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end;
  end;
  Result := FContext.NextToken();
end;

function TCallout.Parse(ATok: TToken): TToken;
var
  Tok: TToken;
  Child: TElement;
  LabelText: string;
begin
  Tok := ParseAttributes();
  if FLabelText = '' then
    LabelText := ExpandLabelEntities(DefaultLabel(), FContext)
  else
    LabelText := FLabelText;
  // Synthetic :hp2.<label>:ehp2. header, as in Note::parse:
  // a leading P child, then the header, with a literal
  // separator inside (Warning) or after (Note/Caution) it.
  AppendChild(TP.Create(FContext, Self, FLine, FCol));
  AppendChild(THpn.Create(FContext, Self, FLine, FCol, 2));
  AppendChild(TTextWord.Create(FContext, Self, FLine, FCol, LabelText));
  if HeaderSeparator() <> '' then
    AppendChild(TWhiteSpace.Create(FContext, Self, Tok.Line, Tok.Col,
      HeaderSeparator()));
  AppendChild(TEHpn.Create(FContext, Self, FLine, FCol, 2));
  if AfterHeaderSeparator() <> '' then
    AppendChild(TWhiteSpace.Create(FContext, Self, Tok.Line, Tok.Col,
      AfterHeaderSeparator()));
  while (Tok.Kind <> ttEnd) and
        not ((Tok.Kind = ttTag) and (Tok.TagId = utEUserDoc)) do
  begin
    if (Tok.Kind = ttTag) and (Tok.TagId = EndTagId()) then
    begin
      if EndTagId() = utEWarning then
        Child := TEndWarning.Create(FContext, Self, Tok.Line, Tok.Col)
      else
        Child := TEndCaution.Create(FContext, Self, Tok.Line, Tok.Col);
      AppendChild(Child);
      Tok := Child.Parse(Tok);
      Break;
    end;
    if ParseInline(Tok) then
      Continue;
    if EndTagId() = utBadTag then
      // Note::parse returns the first unhandled token.
      Break;
    // Warning/Caution: headings, :acviewport and :fn are
    // cleaned up; block and list content becomes children.
    if (Tok.Kind = ttTag) and
       (((Tok.TagId >= utH1) and (Tok.TagId <= utH6)) or
        (Tok.TagId = utACViewport) or (Tok.TagId = utFn)) then
      ParseCleanup(Tok)
    else if not ParseCalloutBlock(Tok) then
      ParseCleanup(Tok);
  end;
  Result := Tok;
end;

function TCallout.ParseCalloutBlock(var ATok: TToken): Boolean;
var
  Child: TElement;
begin
  Result := False;
  if ATok.Kind <> ttTag then
    Exit;
  case ATok.TagId of
    utP:
      Child := TP.Create(FContext, Self, ATok.Line, ATok.Col);
    utUl:
      Child := TUl.Create(FContext, Self, ATok.Line, ATok.Col, 0, 1);
    utOl:
      Child := TOl.Create(FContext, Self, ATok.Line, ATok.Col, 0, 1);
    utSl:
      Child := TSl.Create(FContext, Self, ATok.Line, ATok.Col, 0, 1);
    utDl:
      Child := TDl.Create(FContext, Self, ATok.Line, ATok.Col, 0, 1);
    utParml:
      Child := TParml.Create(FContext, Self, ATok.Line, ATok.Col, 0, 1);
    utNote:
      Child := TNote.Create(FContext, Self, ATok.Line, ATok.Col);
    utWarning:
      Child := TWarning.Create(FContext, Self, ATok.Line, ATok.Col);
    utCaution:
      Child := TCaution.Create(FContext, Self, ATok.Line, ATok.Col);
    utXmp:
      Child := TXmp.Create(FContext, Self, ATok.Line, ATok.Col);
    utLines:
      Child := TLines.Create(FContext, Self, ATok.Line, ATok.Col);
    utFig:
      Child := TFig.Create(FContext, Self, ATok.Line, ATok.Col);
    utArtwork:
      Child := TArtwork.Create(FContext, Self, ATok.Line, ATok.Col);
    utCGraphic:
      Child := TCGraphic.Create(FContext, Self, ATok.Line, ATok.Col);
    utTable:
      Child := TTable.Create(FContext, Self, ATok.Line, ATok.Col);
    utNT:
      Child := TNt.Create(FContext, Self, ATok.Line, ATok.Col);
  else
    Exit;
  end;
  AppendChild(Child);
  ATok := Child.Parse(ATok);
  Result := True;
end;

function TNote.DefaultLabel: string;
begin
  Result := FContext.NoteText();
end;

function TCallout.HeaderSeparator: string;
begin
  Result := '';
end;

function TCallout.AfterHeaderSeparator: string;
begin
  Result := '';
end;

function TNote.EndTagId: TTagId;
begin
  Result := utBadTag;
end;

function TNote.AfterHeaderSeparator: string;
begin
  // Note::parse appends a two-space LITERAL WhiteSpace after
  // the header paragraph.
  Result := '  ';
end;

function TWarning.DefaultLabel: string;
begin
  Result := FContext.WarningText();
end;

function TWarning.EndTagId: TTagId;
begin
  Result := utEWarning;
end;

function TWarning.HeaderSeparator: string;
begin
  // Warning's header buffer is ':hp2.<label>  :ehp2.'.
  Result := '  ';
end;

function TEndWarning.Parse(ATok: TToken): TToken;
begin
  // EWarning has no parse() in the C++, so Tag::parseAttributes
  // reports attributes/flags on :ewarning instead of skipping.
  Result := ParseAttributes();
end;

procedure TEndWarning.BuildText(ACell: TCell);
begin
  // EWarning::buildText: end of paragraph.
  ACell.AddByte(CellEndParagraph);
end;

function TCaution.DefaultLabel: string;
begin
  Result := FContext.CautionText();
end;

function TCaution.EndTagId: TTagId;
begin
  Result := utECaution;
end;

function TCaution.AfterHeaderSeparator: string;
begin
  // Caution's header buffer ends ':ehp2.\n'.
  Result := #10;
end;

function TEndCaution.Parse(ATok: TToken): TToken;
begin
  // ECaution has no parse() in the C++, so Tag::parseAttributes
  // reports attributes/flags on :ecaution instead of skipping.
  Result := ParseAttributes();
end;

procedure TEndCaution.BuildText(ACell: TCell);
begin
  // ECaution::buildText: end of paragraph.
  ACell.AddByte(CellEndParagraph);
end;


function TNt.ParseAttributes: TToken;
var
  Tok: TToken;
  Key: string;
  Value: string;
begin
  FLabelText := '';
  Tok := FContext.NextToken();
  while Tok.Kind <> ttTagEnd do
  begin
    if Tok.Kind = ttAttribute then
    begin
      SplitAttribute(Tok.Text, Key, Value);
      if Key = 'text' then
        FLabelText := Value
      else
        FContext.RecordCodedErrorAt(ERR1_ATTRNOTDEF,
          FContext.SourceFileName(), Tok.Line, Tok.Col, Key);
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttFlag then
    begin
      FContext.RecordCodedErrorAt(ERR1_ATTRNOTDEF,
        FContext.SourceFileName(), Tok.Line, Tok.Col, Tok.Text);
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttErrorTag then
      raise Exception.Create('Syntax error in tag at line ' +
        IntToStr(Tok.Line))
    else if Tok.Kind = ttEnd then
      raise Exception.Create('Unexpected end of input in tag')
    else
    begin
      FContext.RecordCodedErrorAt(ERR1_TAGSYNTAX,
        FContext.SourceFileName(), Tok.Line, Tok.Col, Tok.Text);
      Tok := FContext.NextToken();
    end;
  end;
  Result := FContext.NextToken();
end;

function TNt.Parse(ATok: TToken): TToken;
var
  Tok: TToken;
  Child: TElement;
  Header: TP;
  LabelText: string;
begin
  Tok := ParseAttributes();
  if FLabelText = '' then
    LabelText := ExpandLabelEntities(FContext.NoteText(), FContext)
  else
    LabelText := FLabelText;
  // Header paragraph: :hp2.<label>:ehp2. (as in the pushed buffer).
  Header := TP.Create(FContext, Self, FLine, FCol);
  AppendChild(Header);
  Header.AppendChild(THpn.Create(FContext, Header, FLine, FCol, 2));
  Header.AppendChild(TTextWord.Create(FContext, Header, FLine, FCol, LabelText));
  Header.AppendChild(TEHpn.Create(FContext, Header, FLine, FCol, 2));
  AppendChild(TNtSpace.Create(FContext, Self, FLine, FCol));
  AppendChild(TNtLm.Create(FContext, Self, FLine, FCol));
  while (Tok.Kind <> ttEnd) and
        not ((Tok.Kind = ttTag) and (Tok.TagId = utEUserDoc)) do
  begin
    if ParseInline(Tok) then
      Continue;
    if Tok.Kind <> ttTag then
      Break;
    case Tok.TagId of
      utENT:
        begin
          Child := TEndNt.Create(FContext, Self, Tok.Line, Tok.Col);
          AppendChild(Child);
          // ENt has no parse() in the C++: base parseAttributes
          // reports attributes/flags instead of skipping them.
          Tok := inherited ParseAttributes();
          Break;
        end;
      utH1, utH2, utH3, utH4, utH5, utH6, utFn, utACViewport:
        Break;
      utP:
        begin
          Child := TP.Create(FContext, Self, Tok.Line, Tok.Col);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utUL:
        begin
          Child := TUl.Create(FContext, Self, Tok.Line, Tok.Col, 0, 1);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utOL:
        begin
          Child := TOl.Create(FContext, Self, Tok.Line, Tok.Col, 0, 1);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utSL:
        begin
          Child := TSl.Create(FContext, Self, Tok.Line, Tok.Col, 0, 1);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utDL:
        begin
          Child := TDl.Create(FContext, Self, Tok.Line, Tok.Col, 0, 1);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utXMP:
        begin
          Child := TXmp.Create(FContext, Self, Tok.Line, Tok.Col);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utHide:
        begin
          Child := THide.Create(FContext, Self, Tok.Line, Tok.Col);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utParml:
        begin
          Child := TParml.Create(FContext, Self, Tok.Line, Tok.Col, 0, 1);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utNote:
        begin
          Child := TNote.Create(FContext, Self, Tok.Line, Tok.Col);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utWarning:
        begin
          Child := TWarning.Create(FContext, Self, Tok.Line, Tok.Col);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utCaution:
        begin
          Child := TCaution.Create(FContext, Self, Tok.Line, Tok.Col);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utLines:
        begin
          Child := TLines.Create(FContext, Self, Tok.Line, Tok.Col);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utFig:
        begin
          Child := TFig.Create(FContext, Self, Tok.Line, Tok.Col);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utArtwork:
        begin
          Child := TArtwork.Create(FContext, Self, Tok.Line, Tok.Col);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utArtLink:
        begin
          Child := TArtlink.Create(FContext, Self, Tok.Line, Tok.Col);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utEArtLink:
        begin
          Child := TEndArtlink.Create(FContext, Self, Tok.Line, Tok.Col);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utCGraphic:
        begin
          Child := TCGraphic.Create(FContext, Self, Tok.Line, Tok.Col);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utACViewport:
        begin
          Child := TAcViewport.Create(FContext, Self, Tok.Line, Tok.Col);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utECGraphic:
        begin
          Child := TECGraphic.Create(FContext, Self, Tok.Line, Tok.Col);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utTable:
        begin
          Child := TTable.Create(FContext, Self, Tok.Line, Tok.Col);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      else
        // parseBlock/parseListBlock miss: parseCleanup in the C++.
        ParseCleanup(Tok);
    end;
  end;
  Result := Tok;
end;

procedure TNtSpace.BuildText(ACell: TCell);
begin
  ACell.AddByte(CellSpace);
end;

procedure TNtLm.BuildText(ACell: TCell);
begin
  // NtLm::buildText: ESC 02 1C (set left margin to current position).
  ACell.AddByte(CellEscape);
  ACell.AddByte(2);
  ACell.AddByte($1C);
end;

function TEndNt.Parse(ATok: TToken): TToken;
begin
  Result := SkipAttributes();
end;

procedure TEndNt.BuildText(ACell: TCell);
begin
  // ENt::buildText: ESC 03 02 00, then END_PARAGRAPH.
  ACell.AddByte(CellEscape);
  ACell.AddByte(3);
  ACell.AddByte(2);
  ACell.AddByte(0);
  ACell.AddByte(CellEndParagraph);
end;

function TLines.ParseAttributes: TToken;
var
  Tok: TToken;
  Key: string;
  Value: string;
begin
  FAlignment := $01;
  Tok := FContext.NextToken();
  while Tok.Kind <> ttTagEnd do
  begin
    if Tok.Kind = ttAttribute then
    begin
      SplitAttribute(Tok.Text, Key, Value);
      if Key = 'align' then
      begin
        if Value = 'left' then
          FAlignment := $01
        else if Value = 'right' then
          FAlignment := $02
        else if Value = 'center' then
          FAlignment := $04
        else
          FContext.RecordCodedErrorAt(ERR2_VALUE,
            FContext.SourceFileName(), Tok.Line, Tok.Col, Value);
      end
      else
        FContext.RecordCodedErrorAt(ERR1_ATTRNOTDEF,
          FContext.SourceFileName(), Tok.Line, Tok.Col, Key);
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttFlag then
    begin
      FContext.RecordCodedErrorAt(ERR1_ATTRNOTDEF,
        FContext.SourceFileName(), Tok.Line, Tok.Col, Tok.Text);
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttErrorTag then
      raise Exception.Create('Syntax error in tag at line ' +
        IntToStr(Tok.Line))
    else if Tok.Kind = ttEnd then
      raise Exception.Create('Unexpected end of input in tag')
    else
    begin
      FContext.RecordCodedErrorAt(ERR1_TAGSYNTAX,
        FContext.SourceFileName(), Tok.Line, Tok.Col, Tok.Text);
      Tok := FContext.NextToken();
    end;
  end;
  Result := FContext.NextToken();
end;

function TLines.Parse(ATok: TToken): TToken;
var
  Tok: TToken;
  Child: TElement;
begin
  Tok := ParseAttributes();
  if (Tok.Kind = ttWhitespace) and (Length(Tok.Text) > 0) and
     (OrdAt(Tok.Text, 0) = Ord(#10)) then
    Tok := FContext.NextToken();
  while (Tok.Kind <> ttEnd) and
        not ((Tok.Kind = ttTag) and (Tok.TagId = utEUserDoc)) do
  begin
    if (Tok.Kind = ttTag) and (Tok.TagId = utELines) then
    begin
      Child := TEndLines.Create(FContext, Self, Tok.Line, Tok.Col);
      AppendChild(Child);
      // ELines has no parse() in the C++: base parseAttributes
      // reports attributes/flags instead of skipping them.
      Tok := inherited ParseAttributes();
      Break;
    end;
    if ParseInline(Tok) then
      Continue
    else
      // Not handled inline: parseCleanup in the C++.
      ParseCleanup(Tok);
  end;
  Result := Tok;
end;

procedure TLines.BuildText(ACell: TCell);
begin
  // Lines::buildText: toggle spacing, begin lines sequence, toggle.
  ACell.AddByte(CellToggleSpacing);
  ACell.AddByte(CellEscape);
  ACell.AddByte(3);
  ACell.AddByte($1A);
  ACell.AddByte(FAlignment);
  ACell.AddByte(CellToggleSpacing);
end;

function TEndLines.Parse(ATok: TToken): TToken;
begin
  Result := SkipAttributes();
end;

procedure TEndLines.BuildText(ACell: TCell);
begin
  // ELines::buildText: end lines sequence.
  ACell.AddByte(CellEscape);
  ACell.AddByte(2);
  ACell.AddByte($1B);
end;

function TFont.ParseAttributes: TToken;
var
  Tok: TToken;
  Key: string;
  Value: string;
  FaceName: string;
  Height: UInt16;
  Width: UInt16;
  CodePage: UInt16;
  IsDefault: Boolean;
  EndPos: Int;
begin
  FaceName := '';
  Height := 0;
  Width := 0;
  CodePage := $FFFF;
  IsDefault := False;
  FIndex := 0;
  Tok := FContext.NextToken();
  while Tok.Kind <> ttTagEnd do
  begin
    if Tok.Kind = ttAttribute then
    begin
      SplitAttribute(Tok.Text, Key, Value);
      if Key = 'facename' then
      begin
        if Value = 'default' then
        begin
          IsDefault := True;
          FaceName := '';
          Height := 0;
          Width := 0;
        end
        else
          FaceName := Value;
      end
      else if Key = 'size' then
      begin
        // wcstoul(value), skip one char, wcstoul(rest): trailing
        // junk is ignored, a missing separator yields width 0.
        // Height or width 0 resets to the default font.
        WcstoulAt(Value, 0, Height, EndPos);
        Inc(EndPos);
        WcstoulAt(Value, EndPos, Width, EndPos);
        if (Height = 0) or (Width = 0) then
        begin
          IsDefault := True;
          Height := 0;
          Width := 0;
        end;
      end
      else if Key = 'codepage' then
      begin
        CodePage := WcstoulWord(Value);
        // v3 output is always UTF-8: any other code page is
        // ignored (AddFont forces 65001), with a warning.
        if FContext.IsUnicode() and (CodePage <> 65001) then
          FContext.RecordCodedErrorAt(ERR2_VALUE,
            FContext.SourceFileName(), Tok.Line, Tok.Col,
            'codepage ignored in v3 output');
      end
      else
        FContext.RecordCodedErrorAt(ERR1_ATTRNOTDEF,
          FContext.SourceFileName(), Tok.Line, Tok.Col, Key);
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttFlag then
    begin
      FContext.RecordCodedErrorAt(ERR1_ATTRNOTDEF,
        FContext.SourceFileName(), Tok.Line, Tok.Col, Tok.Text);
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttErrorTag then
      raise Exception.Create('Syntax error in tag at line ' +
        IntToStr(Tok.Line))
    else if Tok.Kind = ttEnd then
      raise Exception.Create('Unexpected end of input in tag')
    else
    begin
      FContext.RecordCodedErrorAt(ERR1_TAGSYNTAX,
        FContext.SourceFileName(), Tok.Line, Tok.Col, Tok.Text);
      Tok := FContext.NextToken();
    end;
  end;
  if not IsDefault then
    FIndex := FContext.AddFont(FaceName, Height, Width, CodePage);
  Result := FContext.NextToken();
end;

function TFont.Parse(ATok: TToken): TToken;
begin
  Result := ParseAttributes();
end;

procedure TFont.BuildText(ACell: TCell);
begin
  // Font::buildText: ESC 03 19 <font index>.
  ACell.AddByte(CellEscape);
  ACell.AddByte(3);
  ACell.AddByte($19);
  ACell.AddByte(FIndex);
end;

function TColor.ParseColorName(const AName: string; ALine, ACol: Int): Byte;
begin
  if AName = 'default' then
    Result := 0
  else if AName = 'blue' then
    Result := 1
  else if AName = 'red' then
    Result := 2
  else if AName = 'pink' then
    Result := 3
  else if AName = 'green' then
    Result := 4
  else if AName = 'cyan' then
    Result := 5
  else if AName = 'yellow' then
    Result := 6
  else if (AName = 'neutral') or (AName = 'brown') then
    Result := 7
  else if AName = 'darkgray' then
    Result := 8
  else if AName = 'darkblue' then
    Result := 9
  else if AName = 'darkred' then
    Result := 10
  else if AName = 'darkpink' then
    Result := 11
  else if AName = 'darkgreen' then
    Result := 12
  else if AName = 'darkcyan' then
    Result := 13
  else if AName = 'black' then
    Result := 14
  else if AName = 'palegray' then
    Result := 15
  else
  begin
    // Bad color name: ERR2_VALUE, falls back to DEFAULT (0).
    FContext.RecordCodedErrorAt(ERR2_VALUE, FContext.SourceFileName(),
      ALine, ACol, AName);
    Result := 0;
  end;
end;

function TColor.ParseAttributes: TToken;
var
  Tok: TToken;
  Key: string;
  Value: string;
begin
  FForeground := 0;
  FBackground := 0;
  FSetForeground := False;
  FSetBackground := False;
  Tok := FContext.NextToken();
  while Tok.Kind <> ttTagEnd do
  begin
    if Tok.Kind = ttAttribute then
    begin
      SplitAttribute(Tok.Text, Key, Value);
      if Key = 'fc' then
      begin
        FForeground := ParseColorName(Value, Tok.Line, Tok.Col);
        FSetForeground := True;
      end
      else if Key = 'bc' then
      begin
        FBackground := ParseColorName(Value, Tok.Line, Tok.Col);
        FSetBackground := True;
      end
      else
        FContext.RecordCodedErrorAt(ERR1_ATTRNOTDEF,
          FContext.SourceFileName(), Tok.Line, Tok.Col, Key);
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttFlag then
    begin
      FContext.RecordCodedErrorAt(ERR1_ATTRNOTDEF,
        FContext.SourceFileName(), Tok.Line, Tok.Col, Tok.Text);
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttErrorTag then
      raise Exception.Create('Syntax error in tag at line ' +
        IntToStr(Tok.Line))
    else if Tok.Kind = ttEnd then
      raise Exception.Create('Unexpected end of input in tag')
    else
    begin
      FContext.RecordCodedErrorAt(ERR1_TAGSYNTAX,
        FContext.SourceFileName(), Tok.Line, Tok.Col, Tok.Text);
      Tok := FContext.NextToken();
    end;
  end;
  Result := FContext.NextToken();
end;

function TColor.Parse(ATok: TToken): TToken;
begin
  Result := ParseAttributes();
end;

procedure TColor.BuildText(ACell: TCell);
begin
  // Color::buildText: ESC 03 13 <fg> and/or ESC 03 14 <bg>.
  if FSetForeground then
  begin
    ACell.AddByte(CellEscape);
    ACell.AddByte(3);
    ACell.AddByte($13);
    ACell.AddByte(FForeground);
  end;
  if FSetBackground then
  begin
    ACell.AddByte(CellEscape);
    ACell.AddByte(3);
    ACell.AddByte($14);
    ACell.AddByte(FBackground);
  end;
end;


// Number of Unicode codepoints in S (C++ wstring length).
function CharCount(const S: string): Int;
var
  C: Int32;
begin
  Result := 0;
  for C in S do
    Inc(Result);
end;

// Reads the single-line text of an index tag (:i1/:i2/:icmd),
// mirroring the parse loops in i1.cpp/i2.cpp/icmd.cpp: words and
// punctuation are kept, entities expanded, and a newline in the
// whitespace ends the line (the token after it is returned).
function ReadIndexLine(AContext: IParseContext; ATok: TToken;
  var AText: string): TToken;
var
  Expansion: string;
  Ch: string;
begin
  AText := '';
  while (ATok.Kind <> ttEnd) and
        not ((ATok.Kind = ttTag) and (ATok.TagId = utEUserDoc)) do
  begin
    if ATok.Kind = ttWord then
      AText := AText + ATok.Text
    else if ATok.Kind = ttPunctuation then
      AText := AText + ATok.Text
    else if ATok.Kind = ttEntity then
    begin
      if AContext.NameitLookup(ATok.Text, Expansion) then
        AText := AText + Expansion
      else if AContext.EntityChar(ATok.Text, Ch) then
        AText := AText + Ch
      else
        AContext.RecordError('Undefined entity ' + ATok.Text +
          ' at line ' + IntToStr(ATok.Line));
    end
    else if ATok.Kind = ttWhitespace then
    begin
      if Pos(#10, ATok.Text) >= 0 then
      begin
        ATok := AContext.NextToken();
        Break;
      end;
      // Whitespace before the first word (after the tag dot) is
      // not part of the text.
      if AText <> '' then
        AText := AText + ATok.Text;
    end
    else
      Break;
    ATok := AContext.NextToken();
  end;
  Result := ATok;
end;

procedure ResolveIndexToc(AContext: IParseContext; ARes: UInt16;
  const AId: string; AItem: TIndexItem; AElement: TElement);
var
  Toc: Int;
begin
  if ARes <> 0 then
    Toc := AContext.TocIndexByRes(ARes)
  else if AId <> '' then
    Toc := AContext.TocIndexById(AId)
  else
    Exit;
  if Toc < 0 then
  begin
    if ARes <> 0 then
      AContext.RecordCodedError(ERR1_NORES, AElement, IntToStr(Int(ARes)))
    else
      AContext.RecordCodedError(ERR1_NOID, AElement, AId);
  end
  else
    AItem.SetToc(UInt16(Toc));
end;

// Records the -x cross-reference from an index element to its
// parent page, mirroring I1/I2/ICmd::buildIndex.
procedure RecordParentXRef(AContext: IParseContext; AElement: TElement;
  ARes: UInt16; const AId: string);
begin
  if ARes <> 0 then
    AContext.AddXRefByRes(ARes, AElement.SourceFile(), AElement.Line())
  else if AId <> '' then
    AContext.AddXRefByKey(AId, AElement.SourceFile(), AElement.Line());
end;

constructor TI1.Create(AContext: IParseContext; AParent: TElement;
  ALine: Int; ACol: Int);
begin
  inherited Create(AContext, AParent, ALine, ACol);
  FItem := TIndexItem.Create(ikPrimary);
  FSecondaries := TList<TIndexItem>.Create();
  FSynRoots := TList<string>.Create();
  FParentRes := 0;
  FParentId := '';
  Text := '';
  AContext.AddIndex(Self);
end;

procedure TI1.SetParent(ARes: UInt16; const AId: string);
begin
  FParentRes := ARes;
  FParentId := AId;
end;

function TI1.Parse(ATok: TToken): TToken;
var
  Tok: TToken;
  Key: string;
  Value: string;
  Start: Int;
  Sep: Int;
begin
  Tok := FContext.NextToken();
  while Tok.Kind <> ttTagEnd do
  begin
    if Tok.Kind = ttAttribute then
    begin
      SplitAttribute(Tok.Text, Key, Value);
      if Key = 'id' then
        FContext.RegisterIndexId(Value, Self)
      else if Key = 'roots' then
      begin
        // Space-separated list of :isyn roots. As in I1::parseAttributes,
        // every segment is pushed, including empties from double or
        // trailing spaces (and a single empty segment for roots='').
        Start := 0;
        Sep := Pos(' ', Value);
        while Start >= 0 do
        begin
          if Sep < 0 then
          begin
            FSynRoots.Add(Copy(Value, Start, Length(Value) - Start));
            Start := -1;
          end
          else
          begin
            FSynRoots.Add(Copy(Value, Start, Sep - Start));
            Start := Sep + 1;
            Sep := Pos(' ', Copy(Value, Start, Length(Value) - Start));
            if Sep >= 0 then
              Sep := Sep + Start;
          end;
        end;
      end
      else if Key = 'sortkey' then
        FItem.SetSortKey(Value)
      else
        FContext.RecordError('Attribute ' + Key + ' not defined at line ' +
          IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttFlag then
    begin
      if Tok.Text = 'global' then
      begin
        // I1/I2::parseAttributes set global only for HLP files;
        // in INF mode the flag is silently ignored.
        if not FContext.IsInf() then
          FItem.SetGlobal();
      end
      else
        FContext.RecordError('Flag ' + Tok.Text + ' not defined at line ' +
          IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttErrorTag then
      raise Exception.Create('Syntax error in tag at line ' +
        IntToStr(Tok.Line))
    else if Tok.Kind = ttEnd then
      raise Exception.Create('Unexpected end of input in tag')
    else
    begin
      FContext.RecordError('Tag syntax error at line ' + IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end;
  end;
  Tok := ReadIndexLine(FContext, FContext.NextToken(), Text);
  if Text = '' then
    FContext.RecordCodedError(ERR2_INOTEXT, Self, '')
  else if FContext.IsUnicode() and
    (FContext.EncodedLength(Text) > 255) then
    // v3: the 255 limit applies to encoded (UTF-8) bytes.
    FContext.RecordCodedError(ERR2_TEXTTOOLONG, Self, '')
  else if (not FContext.IsUnicode()) and (CharCount(Text) > 255) then
    // I1::parse: ERR2_TEXTTOOLONG when text.size() > 255
    // (wstring length, i.e. codepoints, not UTF-8 bytes).
    FContext.RecordCodedError(ERR2_TEXTTOOLONG, Self, '');
  FItem.SetText(Text);
  Result := Tok;
end;

procedure TI1.Linearize(APage: TPage; ARoot: Boolean);
begin
  // Index entries are not cell content.
end;

procedure TI1.BuildIndex;
begin
  ResolveIndexToc(FContext, FParentRes, FParentId, FItem, Self);
  RecordParentXRef(FContext, Self, FParentRes, FParentId);
end;

procedure TI1.AddSecondary(AItem: TIndexItem);
begin
  FSecondaries.Add(AItem);
end;

procedure TI1.ClearSecondaries;
begin
  FSecondaries.Clear();
end;

function TI1.SecondaryCount: Int;
begin
  Result := FSecondaries.Count;
end;

function TI1.Item: TIndexItem;
begin
  Result := FItem;
end;

function TI1.SynRoots: TList<string>;
begin
  Result := FSynRoots;
end;

function TI1.SecondaryItems: TList<TIndexItem>;
begin
  Result := FSecondaries;
end;

constructor TI2.Create(AContext: IParseContext; AParent: TElement;
  ALine: Int; ACol: Int);
begin
  inherited Create(AContext, AParent, ALine, ACol);
  FItem := TIndexItem.Create(ikSecondary);
  FRefId := '';
  FParentRes := 0;
  FParentId := '';
  Text := '';
  AContext.AddI2(Self);
end;

procedure TI2.SetParent(ARes: UInt16; const AId: string);
begin
  FParentRes := ARes;
  FParentId := AId;
end;

function TI2.Parse(ATok: TToken): TToken;
var
  Tok: TToken;
  Key: string;
  Value: string;
begin
  Tok := FContext.NextToken();
  while Tok.Kind <> ttTagEnd do
  begin
    if Tok.Kind = ttAttribute then
    begin
      SplitAttribute(Tok.Text, Key, Value);
      if Key = 'refid' then
        FRefId := Value
      else if Key = 'sortkey' then
        FItem.SetSortKey(Value)
      else
        FContext.RecordError('Attribute ' + Key + ' not defined at line ' +
          IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttFlag then
    begin
      if Tok.Text = 'global' then
      begin
        // I1/I2::parseAttributes set global only for HLP files;
        // in INF mode the flag is silently ignored.
        if not FContext.IsInf() then
          FItem.SetGlobal();
      end
      else
        FContext.RecordError('Flag ' + Tok.Text + ' not defined at line ' +
          IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttErrorTag then
      raise Exception.Create('Syntax error in tag at line ' +
        IntToStr(Tok.Line))
    else if Tok.Kind = ttEnd then
      raise Exception.Create('Unexpected end of input in tag')
    else
    begin
      FContext.RecordError('Tag syntax error at line ' + IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end;
  end;
  // I2::parseAttributes: ERR1_NOREFID when refid= is absent.
  if FRefId = '' then
    FContext.RecordError('Missing :i2 refid at line ' + IntToStr(FLine));
  Tok := ReadIndexLine(FContext, FContext.NextToken(), Text);
  if Text = '' then
    FContext.RecordError('Empty :i2 text at line ' + IntToStr(FLine));
  FItem.SetText(Text);
  Result := Tok;
end;

procedure TI2.Linearize(APage: TPage; ARoot: Boolean);
begin
  // Index entries are not cell content.
end;

procedure TI2.ResolveToc;
begin
  ResolveIndexToc(FContext, FParentRes, FParentId, FItem, Self);
  RecordParentXRef(FContext, Self, FParentRes, FParentId);
end;

function TI2.RefId: string;
begin
  Result := FRefId;
end;

function TI2.Item: TIndexItem;
begin
  Result := FItem;
end;

constructor TICmd.Create(AContext: IParseContext; AParent: TElement;
  ALine: Int; ACol: Int);
begin
  inherited Create(AContext, AParent, ALine, ACol);
  FItem := TIndexItem.Create(ikCmd);
  FParentRes := 0;
  FParentId := '';
  Text := '';
  AContext.AddICmd(Self);
end;

procedure TICmd.SetParent(ARes: UInt16; const AId: string);
begin
  FParentRes := ARes;
  FParentId := AId;
end;

function TICmd.Parse(ATok: TToken): TToken;
var
  Tok: TToken;
begin
  // As in ICmd::parse: :icmd takes no attributes or flags; both
  // report ERR1_ATTRNOTDEF instead of being skipped silently.
  Tok := FContext.NextToken();
  while Tok.Kind <> ttTagEnd do
  begin
    if (Tok.Kind = ttAttribute) or (Tok.Kind = ttFlag) then
    begin
      FContext.RecordError('Attribute or flag not defined for :icmd at ' +
        'line ' + IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttErrorTag then
      raise Exception.Create('Syntax error in tag at line ' +
        IntToStr(Tok.Line))
    else if Tok.Kind = ttEnd then
      raise Exception.Create('Unexpected end of input in tag')
    else
    begin
      FContext.RecordError('Tag syntax error at line ' + IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end;
  end;
  Result := ReadIndexLine(FContext, FContext.NextToken(), Text);
  if Text = '' then
    FContext.RecordError('Empty :icmd text at line ' + IntToStr(FLine));
  FItem.SetText(Text);
end;

procedure TICmd.Linearize(APage: TPage; ARoot: Boolean);
begin
  // Index entries are not cell content.
end;

procedure TICmd.BuildIndex;
begin
  ResolveIndexToc(FContext, FParentRes, FParentId, FItem, Self);
  RecordParentXRef(FContext, Self, FParentRes, FParentId);
end;

function TICmd.Item: TIndexItem;
begin
  Result := FItem;
end;

constructor TISyn.Create(AContext: IParseContext; AParent: TElement;
  ALine: Int; ACol: Int);
begin
  inherited Create(AContext, AParent, ALine, ACol);
  FRoot := '';
  FWords := TList<string>.Create();
end;

function TISyn.Parse(ATok: TToken): TToken;
var
  Tok: TToken;
  Key: string;
  Value: string;
begin
  Tok := FContext.NextToken();
  while Tok.Kind <> ttTagEnd do
  begin
    if Tok.Kind = ttAttribute then
    begin
      SplitAttribute(Tok.Text, Key, Value);
      if Key = 'root' then
        FRoot := Value
      else
        FContext.RecordError('Attribute ' + Key + ' not defined at line ' +
          IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttFlag then
    begin
      FContext.RecordError('Flag ' + Tok.Text + ' not defined at line ' +
        IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttErrorTag then
      raise Exception.Create('Syntax error in tag at line ' +
        IntToStr(Tok.Line))
    else if Tok.Kind = ttEnd then
      raise Exception.Create('Unexpected end of input in tag')
    else
    begin
      FContext.RecordError('Tag syntax error at line ' + IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end;
  end;
  Tok := FContext.NextToken();
  while (Tok.Kind <> ttEnd) and
        not ((Tok.Kind = ttTag) and (Tok.TagId = utEUserDoc)) do
  begin
    if Tok.Kind = ttWord then
    begin
      FWords.Add(Tok.Text);
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttWhitespace then
    begin
      if Pos(#10, Tok.Text) >= 0 then
      begin
        Tok := FContext.NextToken();
        Break;
      end;
      Tok := FContext.NextToken();
    end
    else
      Break;
  end;
  // ISyn::parse calls addSynonym unconditionally, even with an
  // empty root key.
  FContext.AddSynonym(FRoot, FWords);
  Result := Tok;
end;

procedure TISyn.Linearize(APage: TPage; ARoot: Boolean);
begin
  // Synonym definitions are not cell content.
end;


procedure TLink.SetRefId(const ARefId: string);
begin
  FRefId := ARefId;
end;

procedure TLink.SetHypergraphic;
begin
  FHypergraphic := True;
end;

procedure TLink.SetRes(ARes: UInt16);
begin
  FRes := ARes;
end;

function THdref.Parse(ATok: TToken): TToken;
var
  Tok: TToken;
  Key: string;
  Value: string;
  RefId: string;
  Res: UInt16;
  HasRefId: Boolean;
  HasRes: Boolean;
  Link: TLink;
begin
  RefId := '';
  Res := 0;
  HasRefId := False;
  HasRes := False;
  Tok := FContext.NextToken();
  while Tok.Kind <> ttTagEnd do
  begin
    if Tok.Kind = ttAttribute then
    begin
      SplitAttribute(Tok.Text, Key, Value);
      if Key = 'refid' then
      begin
        RefId := StrUpper(Value);
        HasRefId := Value <> '';
      end
      else if Key = 'res' then
      begin
        // Passed through verbatim to the generated :link, whose
        // wcstoul yields 0 for non-numeric input with no error.
        Res := WcstoulWord(Value);
        HasRes := Value <> '';
      end
      else
        FContext.RecordCodedErrorAt(ERR1_ATTRNOTDEF,
          FContext.SourceFileName(), Tok.Line, Tok.Col, Key);
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttFlag then
    begin
      FContext.RecordCodedErrorAt(ERR1_ATTRNOTDEF,
        FContext.SourceFileName(), Tok.Line, Tok.Col, Tok.Text);
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttErrorTag then
      raise Exception.Create('Syntax error in tag at line ' +
        IntToStr(Tok.Line))
    else if Tok.Kind = ttEnd then
      raise Exception.Create('Unexpected end of input in tag')
    else
    begin
      FContext.RecordCodedErrorAt(ERR1_TAGSYNTAX,
        FContext.SourceFileName(), Tok.Line, Tok.Col, Tok.Text);
      Tok := FContext.NextToken();
    end;
  end;
  Result := FContext.NextToken();
  // A :link is emitted whenever res/refid is non-empty (even res=0).
  if not HasRefId and not HasRes then
    Exit;
  Link := TLink.Create(FContext, Self, FLine, FCol);
  Link.SetRefId(RefId);
  Link.SetRes(Res);
  AppendChild(Link);
  AppendChild(TTextWord.Create(FContext, Self, FLine, FCol,
    FContext.ReferenceText()));
  AppendChild(TEndLink.Create(FContext, Self, FLine, FCol));
end;



function TAcViewport.ParseUnitValue(const AValue: string;
  var ANumber: UInt32; var AType: Int): Boolean;
begin
  Result := WcstoulUnit(AValue, ANumber, AType);
end;

function TAcViewport.ParseAttributes: TToken;
var
  Tok: TToken;
  Key: string;
  Value: string;
  Number: UInt32;
  ValueType: Int;
  XOrg: Boolean;
  YOrg: Boolean;
  DX: Boolean;
  DY: Boolean;
begin
  FObjectId := 0;
  FObjectName := '';
  FDll := '';
  FObjectInfo := '';
  FDoOrigin := False;
  FDoSize := False;
  FXPosType := 0;
  FYPosType := 0;
  FXPos := 0;
  FYPos := 0;
  FWidthType := 0;
  FHeightType := 0;
  FWidth := 0;
  FHeight := 0;
  XOrg := False;
  YOrg := False;
  DX := False;
  DY := False;
  Tok := FContext.NextToken();
  while Tok.Kind <> ttTagEnd do
  begin
    if Tok.Kind = ttAttribute then
    begin
      SplitAttribute(Tok.Text, Key, Value);
      if Key = 'dll' then
        FDll := Value
      else if Key = 'objectname' then
        FObjectName := Value
      else if Key = 'objectinfo' then
        FObjectInfo := Value
      else if Key = 'objectid' then
        // wcstoul(value, 0, 10) truncated to a word, as in the C++;
        // no digits is 0 (reported as missing by Parse).
        FObjectId := WcstoulWord(Value)
      else if Key = 'vpx' then
      begin
        FDoOrigin := True;
        XOrg := True;
        if Value = 'left' then
        begin
          FXPosType := 4;
          FXPos := 1;
        end
        else if Value = 'center' then
        begin
          FXPosType := 4;
          FXPos := 16;
        end
        else if Value = 'right' then
        begin
          FXPosType := 4;
          FXPos := 2;
        end
        else if (Value = 'top') or (Value = 'bottom') then
          FContext.RecordCodedErrorAt(ERR2_VALUE, FContext.SourceFileName(), Tok.Line, Tok.Col, Value)
        else if ParseUnitValue(Value, Number, ValueType) then
        begin
          FXPos := UInt16(Number);
          FXPosType := ValueType;
        end
        else
          FContext.RecordCodedErrorAt(ERR2_VALUE, FContext.SourceFileName(), Tok.Line, Tok.Col, Value);
        if DX and (FXPosType = 4) and (FWidthType <> 1) then
          FContext.RecordCodedError(ERR3_MIXEDUNITS, Self, '');
      end
      else if Key = 'vpy' then
      begin
        FDoOrigin := True;
        YOrg := True;
        if Value = 'top' then
        begin
          FYPosType := 4;
          FYPos := 4;
        end
        else if Value = 'center' then
        begin
          FYPosType := 4;
          FYPos := 16;
        end
        else if Value = 'bottom' then
        begin
          FYPosType := 4;
          FYPos := 8;
        end
        else if (Value = 'left') or (Value = 'right') then
          FContext.RecordCodedErrorAt(ERR2_VALUE, FContext.SourceFileName(), Tok.Line, Tok.Col, Value)
        else if ParseUnitValue(Value, Number, ValueType) then
        begin
          FYPos := UInt16(Number);
          FYPosType := ValueType;
        end
        else
          FContext.RecordCodedErrorAt(ERR2_VALUE, FContext.SourceFileName(), Tok.Line, Tok.Col, Value);
        if DY and (FYPosType = 4) and (FHeightType <> 1) then
          FContext.RecordCodedError(ERR3_MIXEDUNITS, Self, '');
      end
      else if Key = 'vpcx' then
      begin
        FDoSize := True;
        DX := True;
        if (Value = 'left') or (Value = 'center') or (Value = 'right') or
           (Value = 'top') or (Value = 'bottom') then
          FContext.RecordCodedErrorAt(ERR2_VALUE, FContext.SourceFileName(), Tok.Line, Tok.Col, Value)
        else if ParseUnitValue(Value, Number, ValueType) then
        begin
          FWidth := UInt16(Number);
          FWidthType := ValueType;
        end
        else
          FContext.RecordCodedErrorAt(ERR2_VALUE, FContext.SourceFileName(), Tok.Line, Tok.Col, Value);
        if XOrg and (FXPosType = 4) and (FWidthType <> 1) then
          FContext.RecordCodedError(ERR3_MIXEDUNITS, Self, '');
      end
      else if Key = 'vpcy' then
      begin
        FDoSize := True;
        DY := True;
        if (Value = 'left') or (Value = 'center') or (Value = 'right') or
           (Value = 'top') or (Value = 'bottom') then
          FContext.RecordCodedErrorAt(ERR2_VALUE, FContext.SourceFileName(), Tok.Line, Tok.Col, Value)
        else if ParseUnitValue(Value, Number, ValueType) then
        begin
          FHeight := UInt16(Number);
          FHeightType := ValueType;
        end
        else
          FContext.RecordCodedErrorAt(ERR2_VALUE, FContext.SourceFileName(), Tok.Line, Tok.Col, Value);
        if YOrg and (FYPosType = 4) and (FHeightType <> 1) then
          FContext.RecordCodedError(ERR3_MIXEDUNITS, Self, '');
      end
      else
        FContext.RecordError('Attribute ' + Key + ' not defined at line ' +
          IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttFlag then
    begin
      FContext.RecordError('Flag ' + Tok.Text + ' not defined at line ' +
        IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttErrorTag then
      raise Exception.Create('Syntax error in tag at line ' +
        IntToStr(Tok.Line))
    else if Tok.Kind = ttEnd then
      raise Exception.Create('Unexpected end of input in tag')
    else
    begin
      FContext.RecordError('Tag syntax error at line ' + IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end;
  end;
  Result := FContext.NextToken();
end;

function TAcViewport.Parse(ATok: TToken): TToken;
begin
  Result := ParseAttributes();
  if FObjectId = 0 then
    FContext.RecordError('objectid not specified at line ' +
      IntToStr(FLine));
  if FObjectName = '' then
    FContext.RecordError('objectname not specified at line ' +
      IntToStr(FLine));
end;

procedure TAcViewport.BuildText(ACell: TCell);
var
  Start: Int;
  DataSize: Int;
  Flag: Int;
  NameEncoded: string;
  DllEncoded: string;
  InfoEncoded: string;
begin
  if (FObjectId = 0) or (FObjectName = '') then
    Exit;
  // Length bytes and DataSize count encoded (output) bytes, not
  // Unicode characters; each string is capped at 254 encoded bytes.
  NameEncoded := ACell.TruncateToEncoded(FObjectName, 254);
  DllEncoded := ACell.TruncateToEncoded(FDll, 254);
  InfoEncoded := ACell.TruncateToEncoded(FObjectInfo, 254);
  DataSize := 3 + Length(NameEncoded) + Length(DllEncoded) +
    Length(InfoEncoded);
  Start := Length(ACell.EncodedText);
  ACell.AddByte(CellEscape);
  ACell.AddByte(2);
  ACell.AddByte($21);
  ACell.AddByte(0);
  ACell.AddByte(Byte(DataSize));
  ACell.AddWord(FObjectId);
  ACell.AddByte(Byte(Length(NameEncoded) + 1));
  if NameEncoded <> '' then
    ACell.AddEncoded(NameEncoded);
  ACell.AddByte(Byte(Length(DllEncoded) + 1));
  if DllEncoded <> '' then
    ACell.AddEncoded(DllEncoded);
  ACell.AddByte(Byte(Length(InfoEncoded) + 1));
  if InfoEncoded <> '' then
    ACell.AddEncoded(InfoEncoded);
  if FDoOrigin or FDoSize then
  begin
    // 0xC0 | (origin ? 1 : 0) | (size ? 2 : 0), as in the C++.
    Flag := $C0;
    if FDoOrigin then
      Flag := Flag or 1;
    if FDoSize then
      Flag := Flag or 2;
    ACell.AddByte(Byte(Flag));
    ACell.AddByte(0);
    if FDoOrigin then
    begin
      ACell.AddByte(Byte(((FXPosType and $0F) shl 4) or (FYPosType and $0F)));
      ACell.AddWord(FXPos);
      ACell.AddWord(FYPos);
    end;
    if FDoSize then
    begin
      ACell.AddByte(Byte(((FHeightType and $0F) shl 4) or
        (FWidthType and $0F)));
      ACell.AddWord(FWidth);
      ACell.AddWord(FHeight);
    end;
  end;
  ACell.UpdateByte(Start + 1, Byte(ACell.GetPos(Start) - 1));
end;

function TAcViewport.ObjectId: UInt16;
begin
  Result := FObjectId;
end;

function TAcViewport.ObjectName: string;
begin
  Result := FObjectName;
end;

function TAcViewport.Dll: string;
begin
  Result := FDll;
end;

function TAcViewport.ObjectInfo: string;
begin
  Result := FObjectInfo;
end;

function TCGraphic.Parse(ATok: TToken): TToken;
var
  Tok: TToken;
begin
  Tok := ParseAttributes();
  // Consume a newline just after the tag end.
  if (Tok.Kind = ttWhitespace) and (Length(Tok.Text) > 0) and
     (OrdAt(Tok.Text, 0) = 10) then
    Tok := FContext.NextToken();
  while (Tok.Kind <> ttEnd) and
        not ((Tok.Kind = ttTag) and (Tok.TagId = utEUserDoc)) do
  begin
    if ParseInline(Tok) then
    begin
      if (Tok.Kind = ttTag) and (Tok.TagId = utECGraphic) then
        Break;
    end
    else if Tok.Kind = ttTag then
      // As in CGraphic::parse: a tag parseInline does not handle
      // is a parseCleanup error; scanning continues for :ecgraphic.
      ParseCleanup(Tok)
    else
      Break;
  end;
  Result := Tok;
end;

procedure TCGraphic.BuildText(ACell: TCell);
begin
  ACell.AddByte(CellEscape);
  ACell.AddByte(2);
  ACell.AddByte($0B);
end;

function TECGraphic.Parse(ATok: TToken): TToken;
begin
  // ECGraphic has no parse() in the C++, so Tag::parseAttributes
  // reports attributes/flags on :ecgraphic instead of skipping.
  Result := ParseAttributes();
end;

procedure TECGraphic.BuildText(ACell: TCell);
begin
  ACell.AddByte(CellEscape);
  ACell.AddByte(2);
  ACell.AddByte($0C);
end;

function TArtwork.ParseAttributes: TToken;
var
  Tok: TToken;
  Key: string;
  Value: string;
begin
  FName := '';
  FLinkFile := '';
  FFlags := 0;
  FHypergraphic := False;
  Tok := FContext.NextToken();
  while Tok.Kind <> ttTagEnd do
  begin
    if Tok.Kind = ttAttribute then
    begin
      SplitAttribute(Tok.Text, Key, Value);
      if Key = 'name' then
        FName := Value
      else if Key = 'align' then
      begin
        // As in the C++: mask the align bits only on a valid
        // value; a bad value errors and leaves them unchanged.
        if Value = 'left' then
        begin
          FFlags := FFlags and $F8;
          FFlags := FFlags or 1;
        end
        else if Value = 'right' then
        begin
          FFlags := FFlags and $F8;
          FFlags := FFlags or 2;
        end
        else if Value = 'center' then
        begin
          FFlags := FFlags and $F8;
          FFlags := FFlags or 4;
        end
        else
          FContext.RecordError('Bad align value at line ' + IntToStr(Tok.Line));
      end
      else if Key = 'linkfile' then
      begin
        FLinkFile := Value;
        FHypergraphic := True;
      end
      else
        FContext.RecordError('Attribute ' + Key + ' not defined at line ' +
          IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttFlag then
    begin
      if Tok.Text = 'fit' then
        FFlags := FFlags or 8
      else if Tok.Text = 'runin' then
        FFlags := FFlags or $10
      else
        FContext.RecordError('Flag ' + Tok.Text + ' not defined at line ' +
          IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttErrorTag then
      raise Exception.Create('Syntax error in tag at line ' +
        IntToStr(Tok.Line))
    else if Tok.Kind = ttEnd then
      raise Exception.Create('Unexpected end of input in tag')
    else
    begin
      FContext.RecordError('Tag syntax error at line ' + IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end;
  end;
  Result := FContext.NextToken();
end;

function TArtwork.Parse(ATok: TToken): TToken;
var
  Tok: TToken;
begin
  Tok := ParseAttributes();
  if FName = '' then
    FContext.RecordError('Bitmap filename missing at line ' +
      IntToStr(FLine))
  else
    FContext.AddBitmap(FName);
  if FLinkFile <> '' then
    FContext.PushLinkFile(FLinkFile);
  while (Tok.Kind <> ttEnd) and
        not ((Tok.Kind = ttTag) and (Tok.TagId = utEUserDoc)) do
  begin
    if Tok.Kind = ttWhitespace then
      Tok := FContext.NextToken()
    else if Tok.Kind = ttCommand then
    begin
      if Tok.CmdId = cmdComment then
        Tok := FContext.NextToken()
      else
        Break;
    end
    else if Tok.Kind = ttTag then
    begin
      if Tok.TagId = utArtLink then
        FHypergraphic := True;
      Break;
    end
    else if (Tok.Kind = ttErrorTag) or (Tok.Kind = ttErrorEntity) then
    begin
      // As in the C++: report the error token and keep
      // scanning for a following :artlink.
      FContext.RecordError('Undefined tag or entity at line ' +
        IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end
    else
      Break;
  end;
  Result := Tok;
end;

procedure TArtwork.BuildText(ACell: TCell);
var
  Start: Int;
begin
  // ESC, patched size, 0x0E (bitmap image) or 0x0F 0x00
  // (define hypergraphic), flags, dword bitmap offset.
  Start := Length(ACell.EncodedText);
  ACell.AddByte(CellEscape);
  ACell.AddByte(0);
  if FHypergraphic then
  begin
    ACell.AddByte($0F);
    ACell.AddByte(0);
  end
  else
    ACell.AddByte($0E);
  ACell.AddByte(FFlags);
  ACell.AddDWord(FContext.BitmapOffset(FName));
  ACell.UpdateByte(Start + 1, Byte(ACell.GetPos(Start) - 1));
end;

function TArtlink.Parse(ATok: TToken): TToken;
var
  Tok: TToken;
  Child: TElement;
begin
  Tok := ParseAttributes();
  while Tok.Kind <> ttEnd do
  begin
    if Tok.Kind = ttTag then
    begin
      if Tok.TagId = utLink then
      begin
        Child := TLink.Create(FContext, Self, Tok.Line, Tok.Col);
        AppendChild(Child);
        TLink(Child).SetHypergraphic();
        Tok := Child.Parse(Tok);
      end
      else if (Tok.TagId = utEArtLink) or (Tok.TagId = utEUserDoc) then
        Break
      else
      begin
        FContext.RecordError('Tag ' + Tok.Text +
          ' not allowed in :artlink at line ' + IntToStr(Tok.Line));
        Tok := SkipAttributes();
      end;
    end
    else if Tok.Kind = ttWhitespace then
      Tok := FContext.NextToken()
    else
    begin
      FContext.RecordError('Unexpected content in :artlink at line ' +
        IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end;
  end;
  Result := Tok;
end;

function TEndArtlink.Parse(ATok: TToken): TToken;
begin
  Result := SkipAttributes();
end;

constructor TWhiteSpace.Create(AContext: IParseContext; AParent: TElement;
  ALine: Int; ACol: Int; const AText: string);
begin
  inherited Create(AContext, AParent, ALine, ACol);
  if (Length(AText) > 0) and (OrdAt(AText, 0) = Ord(#10)) then
  begin
    FSpaces := 0;
    FNewLine := True;
  end
  else
  begin
    FSpaces := Byte(Length(AText));
    FNewLine := False;
  end;
end;

function TWhiteSpace.Parse(ATok: TToken): TToken;
begin
  Result := FContext.NextToken();
end;

procedure TWhiteSpace.BuildText(ACell: TCell);
var
  I: Int;
begin
  // WhiteSpace::buildText with Tag::LITERAL.
  if FSpaces > 0 then
  begin
    if FCol = 1 then
    begin
      for I := 0 to Int(FSpaces) div 2 - 1 do
        ACell.AddByte(CellSpace);
      if (FSpaces mod 2) = 1 then
      begin
        ACell.AddByte(CellToggleSpacing);
        ACell.AddByte(CellSpace);
        ACell.AddByte(CellToggleSpacing);
      end;
    end
    else if FSpaces > 1 then
    begin
      if (FSpaces mod 2) = 1 then
      begin
        for I := 0 to Int(FSpaces) div 2 - 1 do
          ACell.AddByte(CellSpace);
      end
      else
      begin
        for I := 0 to Int(FSpaces) div 2 - 2 do
          ACell.AddByte(CellSpace);
        ACell.AddByte(CellToggleSpacing);
        ACell.AddByte(CellSpace);
        ACell.AddByte(CellToggleSpacing);
      end;
    end;
    // A single space not at column 1 encodes nothing.
  end
  else if FNewLine then
    ACell.AddByte(CellLineBreak);
end;

function TFig.Parse(ATok: TToken): TToken;
var
  Tok: TToken;
  Child: TElement;
begin
  Tok := ParseAttributes();
  if (Tok.Kind = ttWhitespace) and (Length(Tok.Text) > 0) and
     (OrdAt(Tok.Text, 0) = Ord(#10)) then
    Tok := FContext.NextToken();
  while (Tok.Kind <> ttEnd) and
        not ((Tok.Kind = ttTag) and (Tok.TagId = utEUserDoc)) do
  begin
    if (Tok.Kind = ttTag) and (Tok.TagId = utEFig) then
    begin
      Child := TEndFig.Create(FContext, Self, Tok.Line, Tok.Col);
      AppendChild(Child);
      Tok := Child.Parse(Tok);
      Break;
    end
    else if (Tok.Kind = ttTag) and (Tok.TagId = utFigCap) then
    begin
      Child := TFigcap.Create(FContext, Self, Tok.Line, Tok.Col);
      AppendChild(Child);
      Tok := Child.Parse(Tok);
    end
    else if Tok.Kind = ttWhitespace then
    begin
      // :fig is LITERAL: keep the whitespace token as a node.
      Child := TWhiteSpace.Create(FContext, Self, Tok.Line, Tok.Col,
        Tok.Text);
      AppendChild(Child);
      Tok := Child.Parse(Tok);
    end
    else if ParseInline(Tok) then
      Continue
    else if Tok.Kind = ttTag then
      // As in Fig::parse: a tag parseInline does not handle is
      // a parseCleanup error (only its attributes are skipped);
      // the figure keeps parsing.
      ParseCleanup(Tok)
    else
      Break;
  end;
  Result := Tok;
end;

procedure TFig.BuildText(ACell: TCell);
begin
  // Fig::buildText: toggle spacing, begin fig sequence, left align,
  // toggle spacing.
  ACell.AddByte(CellToggleSpacing);
  ACell.AddByte(CellEscape);
  ACell.AddByte(3);
  ACell.AddByte($1A);
  ACell.AddByte(1);
  ACell.AddByte(CellToggleSpacing);
end;

function TEndFig.Parse(ATok: TToken): TToken;
begin
  // EFig has no parse() in the C++, so the default Tag::parse
  // reports attributes/flags on :efig instead of skipping them.
  Result := ParseAttributes();
end;

procedure TEndFig.BuildText(ACell: TCell);
begin
  // EFig::buildText: end fig sequence.
  ACell.AddByte(CellEscape);
  ACell.AddByte(2);
  ACell.AddByte($1B);
end;

function TFigcap.Parse(ATok: TToken): TToken;
var
  Tok: TToken;
  Child: TElement;
begin
  // Figcap::parse is a custom loop, not parseInline: only words,
  // entities, punctuation, LITERAL whitespace and commands are
  // allowed; any other tag is a parseCleanup error, and bad
  // tags/entities report as undefined.
  Tok := ParseAttributes();
  while (Tok.Kind <> ttEnd) and
        not ((Tok.Kind = ttTag) and
             ((Tok.TagId = utEUserDoc) or (Tok.TagId = utEFig))) do
  begin
    case Tok.Kind of
      ttWord:
        begin
          Child := TTextWord.Create(FContext, Self, Tok.Line, Tok.Col,
            Tok.Text);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      ttPunctuation:
        begin
          Child := TPunctuation.Create(FContext, Self, Tok.Line, Tok.Col,
            Tok.Text);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      ttEntity:
        begin
          Child := TEntity.Create(FContext, Self, Tok.Line, Tok.Col,
            Tok.Text);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      ttWhitespace:
        begin
          // :figcap is LITERAL: keep the whitespace token as a node.
          Child := TWhiteSpace.Create(FContext, Self, Tok.Line, Tok.Col,
            Tok.Text);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      ttCommand:
        begin
          if Tok.CmdId = cmdNameit then
          begin
            FContext.DefineNameit(Tok.Text);
            Tok := FContext.NextToken();
          end
          else if Tok.CmdId = cmdBreak then
          begin
            Child := TBrCmd.Create(FContext, Self, Tok.Line, Tok.Col);
            AppendChild(Child);
            Tok := Child.Parse(Tok);
          end
          else if Tok.CmdId = cmdCenter then
          begin
            Child := TCeCmd.Create(FContext, Self, Tok.Line, Tok.Col);
            AppendChild(Child);
            Tok := Child.Parse(Tok);
          end
          else if Tok.CmdId = cmdImbed then
          begin
            FContext.PushImbed(Tok.Text);
            Tok := FContext.NextToken();
          end
          else if Tok.CmdId = cmdBad then
          begin
            FContext.RecordError('Unknown command at line ' +
              IntToStr(Tok.Line));
            Tok := FContext.NextToken();
          end
          else
            // .* comments have no DOM effect here.
            Tok := FContext.NextToken();
        end;
      ttErrorTag, ttErrorEntity:
        begin
          FContext.RecordError('Undefined tag ' + Tok.Text +
            ' at line ' + IntToStr(Tok.Line));
          Tok := FContext.NextToken();
        end;
      ttTag:
        ParseCleanup(Tok);
    else
      Tok := FContext.NextToken();
    end;
  end;
  Result := Tok;
end;


function IsPredefinedButton(const AId: string): Boolean;
begin
  Result := (AId = 'ESC') or (AId = 'SEARCH') or (AId = 'PRINT') or
            (AId = 'INDEX') or (AId = 'CONTENTS') or (AId = 'BACK') or
            (AId = 'FORWARD');
end;

function PredefinedButtonIndex(const AId: string): Int;
begin
  if AId = 'ESC' then
    Result := 0
  else if AId = 'SEARCH' then
    Result := 1
  else if AId = 'PRINT' then
    Result := 2
  else if AId = 'INDEX' then
    Result := 3
  else if AId = 'CONTENTS' then
    Result := 4
  else if AId = 'BACK' then
    Result := 5
  else
    Result := 6;
end;

function TCtrlDef.Parse(ATok: TToken): TToken;
var
  Tok: TToken;
  Child: TElement;
begin
  // As in the C++: consume the :ctrldef tag until TAGEND,
  // reporting attributes/flags on it instead of skipping them.
  Tok := FContext.NextToken();
  while Tok.Kind <> ttTagEnd do
  begin
    if Tok.Kind = ttAttribute then
      FContext.RecordError('Attribute not defined in :ctrldef at line ' +
        IntToStr(Tok.Line))
    else if Tok.Kind = ttFlag then
      FContext.RecordError('Flag not defined in :ctrldef at line ' +
        IntToStr(Tok.Line))
    else if Tok.Kind = ttErrorTag then
      raise Exception.Create('Syntax error in tag at line ' +
        IntToStr(Tok.Line))
    else if Tok.Kind = ttEnd then
      raise Exception.Create('Unexpected end of input in tag')
    else
      FContext.RecordError('Tag syntax error at line ' +
        IntToStr(Tok.Line));
    Tok := FContext.NextToken();
  end;
  Tok := FContext.NextToken();
  while (Tok.Kind <> ttEnd) and
        not ((Tok.Kind = ttTag) and (Tok.TagId = utEUserDoc)) do
  begin
    if Tok.Kind = ttWhitespace then
      Tok := FContext.NextToken()
    else if Tok.Kind = ttCommand then
    begin
      if Tok.CmdId = cmdImbed then
        FContext.PushImbed(Tok.Text)
      else if Tok.CmdId <> cmdComment then
        FContext.RecordError('Command not allowed in :ctrldef at line ' +
          IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end
    else if (Tok.Kind = ttTag) and (Tok.TagId = utECtrlDef) then
    begin
      Tok := FContext.NextToken();
      while Tok.Kind <> ttTagEnd do
      begin
        if Tok.Kind = ttAttribute then
          FContext.RecordError('Attribute not defined in :ectrldef at line ' +
            IntToStr(Tok.Line))
        else if Tok.Kind = ttFlag then
          FContext.RecordError('Flag not defined in :ectrldef at line ' +
            IntToStr(Tok.Line))
        else if Tok.Kind = ttErrorTag then
          raise Exception.Create('Syntax error in tag at line ' +
            IntToStr(Tok.Line))
        else if Tok.Kind = ttEnd then
          raise Exception.Create('Unexpected end of input in tag')
        else
          FContext.RecordError('Tag syntax error at line ' +
            IntToStr(Tok.Line));
        Tok := FContext.NextToken();
      end;
      Exit(FContext.NextToken());
    end
    else if (Tok.Kind = ttTag) and (Tok.TagId = utPButton) then
    begin
      Child := TPButton.Create(FContext, Self, Tok.Line, Tok.Col);
      AppendChild(Child);
      Tok := Child.Parse(Tok);
    end
    else if (Tok.Kind = ttTag) and (Tok.TagId = utCtrl) then
    begin
      Child := TCtrl.Create(FContext, Self, Tok.Line, Tok.Col);
      AppendChild(Child);
      Tok := Child.Parse(Tok);
    end
    else
    begin
      FContext.RecordError('Tag not allowed in :ctrldef at line ' +
        IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end;
  end;
  Result := Tok;
end;

procedure TCtrlDef.Build(AControls: TControls);
var
  I: Int;
begin
  for I := 0 to ChildCount() - 1 do
  begin
    if ChildAt(I) is TPButton then
      TPButton(ChildAt(I)).Build(AControls)
    else if ChildAt(I) is TCtrl then
      TCtrl(ChildAt(I)).Build(AControls);
  end;
end;

function TPButton.Parse(ATok: TToken): TToken;
var
  Tok: TToken;
  Key: string;
  Value: string;
begin
  FId := '';
  FRes := 0;
  FText := '';
  Tok := FContext.NextToken();
  while Tok.Kind <> ttTagEnd do
  begin
    if Tok.Kind = ttAttribute then
    begin
      SplitAttribute(Tok.Text, Key, Value);
      if Key = 'id' then
      begin
        FId := StrUpper(Value);
        if IsPredefinedButton(FId) then
          FContext.RecordError('Duplicate button id ' + FId +
            ' at line ' + IntToStr(Tok.Line));
      end
      else if Key = 'res' then
        // As in the C++: wcstoul(value, 0, 10) truncated to a
        // word; no digits means 0, no error.
        FRes := WcstoulWord(Value)
      else if Key = 'text' then
        FText := Value
      else
        FContext.RecordError('Attribute ' + Key + ' not defined at line ' +
          IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttFlag then
    begin
      FContext.RecordError('Flag ' + Tok.Text + ' not defined at line ' +
        IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttEnd then
      raise Exception.Create('Unexpected end of input in tag')
    else
    begin
      FContext.RecordError('Tag syntax error at line ' + IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end;
  end;
  Result := FContext.NextToken();
end;

procedure TPButton.Build(AControls: TControls);
begin
  if not IsPredefinedButton(FId) then
    AControls.AddButton(TControlButton.Create(FId, FRes, FText));
end;

function TCtrl.Parse(ATok: TToken): TToken;
var
  Tok: TToken;
  Key: string;
  Value: string;
begin
  FCtrlId := '';
  FControls := '';
  FPage := False;
  FCoverpage := False;
  Tok := FContext.NextToken();
  while Tok.Kind <> ttTagEnd do
  begin
    if Tok.Kind = ttAttribute then
    begin
      SplitAttribute(Tok.Text, Key, Value);
      if Key = 'ctrlid' then
        FCtrlId := StrUpper(Value)
      else if Key = 'controls' then
        FControls := StrUpper(Value)
      else
        FContext.RecordError('Attribute ' + Key + ' not defined at line ' +
          IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttFlag then
    begin
      if Tok.Text = 'page' then
        FPage := True
      else if Tok.Text = 'coverpage' then
        FCoverpage := True
      else
        FContext.RecordError('Flag ' + Tok.Text + ' not defined at line ' +
          IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttErrorTag then
      raise Exception.Create('Syntax error in tag at line ' +
        IntToStr(Tok.Line))
    else if Tok.Kind = ttEnd then
      raise Exception.Create('Unexpected end of input in tag')
    else
    begin
      FContext.RecordError('Tag syntax error at line ' + IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end;
  end;
  Result := FContext.NextToken();
end;

procedure TCtrl.Build(AControls: TControls);
var
  Grp: TControlGroup;
  Start: Int;
  Sep: Int;
  Name: string;
  Btn: TControlButton;
  Done: Boolean;
begin
  if AControls.GetGroupById(FCtrlId) <> nil then
  begin
    FContext.RecordError('Duplicate control group id ' + FCtrlId);
    Exit;
  end;
  if FControls = '' then
    Exit;
  Grp := TControlGroup.Create(FCtrlId);
  // As in the C++: split on ' ' and look up every segment,
  // including empty ones from double/trailing spaces (an
  // unknown-button error, but the group is still added).
  Start := 0;
  while True do
  begin
    Sep := Pos(' ', Copy(FControls, Start, Length(FControls) - Start));
    if Sep < 0 then
    begin
      Name := Copy(FControls, Start, Length(FControls) - Start);
      Start := Length(FControls);
      Done := True;
    end
    else
    begin
      Name := Copy(FControls, Start, Sep);
      Start := Start + Sep + 1;
      Done := False;
    end;
    Btn := AControls.GetButtonById(Name);
    if Btn <> nil then
      Grp.AddButtonIndex(Btn.Index())
    else if IsPredefinedButton(Name) then
      Grp.AddButtonIndex(UInt16(PredefinedButtonIndex(Name)))
    else
      FContext.RecordError('Unknown button ' + Name);
    if Done then
      Break;
  end;
  AControls.AddGroup(Grp);
  if FCoverpage then
    AControls.SetCover(UInt16(Grp.Index() + 1));
end;


function TTable.BorderChar(const AName: string): string;
begin
  if not FContext.EntityChar(AName, Result) then
    Result := ' ';
end;

constructor TTable.Create(AContext: IParseContext; AParent: TElement;
  ALine: Int; ACol: Int);
begin
  inherited Create(AContext, AParent, ALine, ACol);
  FColWidths := TList<Byte>.Create();
  FRules := 3;
  FFrame := 2;
end;

function TTable.ParseAttributes: TToken;
var
  Tok: TToken;
  Key: string;
  Value: string;
  Start: Int;
  Sep: Int;
  Part: string;
  Total: Int;
  I: Int;
begin
  Tok := FContext.NextToken();
  while Tok.Kind <> ttTagEnd do
  begin
    if Tok.Kind = ttAttribute then
    begin
      SplitAttribute(Tok.Text, Key, Value);
      if Key = 'cols' then
      begin
        // As in the C++: split on ' ' and wcstoul every segment,
        // including empty ones (double/trailing spaces add a
        // 0-width column, non-numeric segments are 0).
        Start := 0;
        while Start >= 0 do
        begin
          Sep := Pos(' ', Copy(Value, Start, Length(Value) - Start));
          if Sep < 0 then
          begin
            Part := Copy(Value, Start, Length(Value) - Start);
            Start := -1;
          end
          else
          begin
            Part := Copy(Value, Start, Sep);
            Start := Start + Sep + 1;
          end;
          FColWidths.Add(WcstoulByte(Part));
        end;
      end
      else if Key = 'rules' then
      begin
        if Value = 'none' then
          FRules := 0
        else if Value = 'horiz' then
          FRules := 1
        else if Value = 'vert' then
          FRules := 2
        else if Value = 'both' then
          FRules := 3
        else
          FContext.RecordError('Bad rules value at line ' + IntToStr(Tok.Line));
      end
      else if Key = 'frame' then
      begin
        if Value = 'none' then
          FFrame := 0
        else if Value = 'rules' then
          FFrame := 1
        else if Value = 'box' then
          FFrame := 2
        else
          FContext.RecordError('Bad frame value at line ' + IntToStr(Tok.Line));
      end
      else
        FContext.RecordError('Attribute ' + Key + ' not defined at line ' +
          IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttFlag then
    begin
      FContext.RecordError('Flag ' + Tok.Text + ' not defined at line ' +
        IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttErrorTag then
      raise Exception.Create('Syntax error in tag at line ' +
        IntToStr(Tok.Line))
    else if Tok.Kind = ttEnd then
      raise Exception.Create('Unexpected end of input in tag')
    else
    begin
      FContext.RecordError('Tag syntax error at line ' + IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end;
  end;
  if FColWidths.Count = 0 then
    FContext.RecordError('Table without cols at line ' + IntToStr(FLine));
  Total := 0;
  for I := 0 to FColWidths.Count - 1 do
    Total := Total + FColWidths.Items[I];
  if Total > 250 then
    FContext.RecordError('Table too wide at line ' + IntToStr(FLine));
  Result := FContext.NextToken();
end;

procedure TTable.TbBorder(ABottom: Boolean);
var
  Text1: string;
  Text2: string;
  Text3: string;
  Ch: string;
  I: Int;
begin
  if (FFrame <> 0) or ((FRules and 2) <> 0) then
  begin
    Text1 := '';
    Text2 := '';
    Text3 := '';
    Ch := BorderChar('&bxh.');
    if FFrame <> 0 then
    begin
      if FFrame = 2 then
      begin
        if ABottom then
        begin
          Text1 := BorderChar('&bxll.');
          Text3 := BorderChar('&bxlr.');
          if (FRules and 2) <> 0 then
            Text2 := BorderChar('&bxas.')
          else
            Text2 := Ch;
        end
        else
        begin
          Text1 := BorderChar('&bxul.');
          Text3 := BorderChar('&bxur.');
          if (FRules and 2) <> 0 then
            Text2 := BorderChar('&bxde.')
          else
            Text2 := Ch;
        end;
      end
      else
      begin
        Text1 := Ch;
        Text3 := Ch;
        if (FRules and 2) <> 0 then
        begin
          if ABottom then
            Text2 := BorderChar('&bxas.')
          else
            Text2 := BorderChar('&bxde.');
        end
        else
          Text2 := Ch;
      end;
    end
    else
    begin
      Text1 := ' ';
      Text3 := ' ';
      Ch := ' ';
      if (FRules and 2) <> 0 then
        Text2 := BorderChar('&bxv.');
    end;
    AppendChild(TTextWord.Create(FContext, Self, FLine, FCol, Text1));
    for I := 0 to FColWidths.Count - 2 do
    begin
      if FColWidths.Items[I] > 0 then
        AppendChild(TTextWord.Create(FContext, Self, FLine, FCol,
          CharRun(Ch, FColWidths.Items[I])));
      AppendChild(TTextWord.Create(FContext, Self, FLine, FCol, Text2));
    end;
    if FColWidths.Count > 0 then
      if FColWidths.Items[FColWidths.Count - 1] > 0 then
        AppendChild(TTextWord.Create(FContext, Self, FLine, FCol,
          CharRun(Ch, FColWidths.Items[FColWidths.Count - 1])));
    if FFrame <> 0 then
      AppendChild(TTextWord.Create(FContext, Self, FLine, FCol, Text3));
  end;
  AppendChild(TBrCmd.Create(FContext, Self, FLine, FCol));
end;

procedure TTable.RowRule;
var
  Text1: string;
  Text2: string;
  Text3: string;
  Ch: string;
  I: Int;
begin
  if (FRules <> 0) or (FFrame = 2) then
  begin
    Text1 := '';
    Text2 := '';
    Text3 := '';
    Ch := ' ';
    if FFrame = 2 then
    begin
      if (FRules and 1) <> 0 then
      begin
        Text1 := BorderChar('&bxlj.');
        Text3 := BorderChar('&bxrj.');
      end
      else
      begin
        Text1 := BorderChar('&bxv.');
        Text3 := BorderChar('&bxv.');
      end;
    end
    else
    begin
      Text1 := ' ';
      Text3 := ' ';
    end;
    if (FRules and 1) <> 0 then
    begin
      Ch := BorderChar('&bxh.');
      if (FRules and 2) <> 0 then
        Text2 := BorderChar('&bxcr.')
      else
        Text2 := Ch;
    end
    else if (FRules and 2) <> 0 then
      Text2 := BorderChar('&bxv.')
    else
      Text2 := ' ';
    AppendChild(TTextWord.Create(FContext, Self, FLine, FCol, Text1));
    for I := 0 to FColWidths.Count - 2 do
    begin
      if FColWidths.Items[I] > 0 then
        AppendChild(TTextWord.Create(FContext, Self, FLine, FCol,
          CharRun(Ch, FColWidths.Items[I])));
      AppendChild(TTextWord.Create(FContext, Self, FLine, FCol, Text2));
    end;
    if FColWidths.Count > 0 then
      if FColWidths.Items[FColWidths.Count - 1] > 0 then
        AppendChild(TTextWord.Create(FContext, Self, FLine, FCol,
          CharRun(Ch, FColWidths.Items[FColWidths.Count - 1])));
    AppendChild(TTextWord.Create(FContext, Self, FLine, FCol, Text3));
  end;
  AppendChild(TBrCmd.Create(FContext, Self, FLine, FCol));
end;

function TTable.Parse(ATok: TToken): TToken;
var
  Tok: TToken;
  RowCount: Int;
  Child: TElement;
begin
  Tok := ParseAttributes();
  RowCount := 0;
  TbBorder(False);
  while (Tok.Kind <> ttEnd) and
        not ((Tok.Kind = ttTag) and (Tok.TagId = utEUserDoc)) do
  begin
    if (Tok.Kind = ttWhitespace) and (Length(Tok.Text) > 0) and
       (OrdAt(Tok.Text, 0) = Ord(#10)) then
      Tok := FContext.NextToken()
    else if Tok.Kind = ttCommand then
    begin
      if Tok.CmdId = cmdNameit then
      begin
        FContext.DefineNameit(Tok.Text);
        Tok := FContext.NextToken();
      end
      else if Tok.CmdId = cmdComment then
        Tok := FContext.NextToken()
      else if Tok.CmdId = cmdBreak then
      begin
        Child := TBrCmd.Create(FContext, Self, Tok.Line, Tok.Col);
        AppendChild(Child);
        Tok := Child.Parse(Tok);
      end
      else if Tok.CmdId = cmdCenter then
      begin
        Child := TCeCmd.Create(FContext, Self, Tok.Line, Tok.Col);
        AppendChild(Child);
        Tok := Child.Parse(Tok);
      end
      else if Tok.CmdId = cmdImbed then
      begin
        FContext.PushImbed(Tok.Text);
        Tok := FContext.NextToken();
      end
      else
      begin
        FContext.RecordError('Command not allowed in table at line ' +
          IntToStr(Tok.Line));
        Tok := FContext.NextToken();
      end;
    end
    else if Tok.Kind = ttTag then
    begin
      if Tok.TagId = utETable then
        Break
      else if Tok.TagId = utTRow then
      begin
        if RowCount > 0 then
          RowRule();
        Child := TTableRow.Create(FContext, Self, Tok.Line, Tok.Col,
          FColWidths, FRules, FFrame);
        AppendChild(Child);
        Tok := Child.Parse(Tok);
        Inc(RowCount);
      end
      else
      begin
        FContext.RecordError('Tag not allowed in table at line ' +
          IntToStr(Tok.Line));
        Tok := SkipAttributes();
      end;
    end
    else
    begin
      FContext.RecordError('Text not allowed in table at line ' +
        IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end;
  end;
  TbBorder(True);
  Result := Tok;
end;

procedure TTable.BuildText(ACell: TCell);
begin
  // Table::buildText: begin monospaced.
  ACell.AddByte(CellEscape);
  ACell.AddByte(2);
  ACell.AddByte($0B);
end;

function TTable.RowCount: Int;
var
  I: Int;
begin
  Result := 0;
  for I := 0 to ChildCount() - 1 do
    if ChildAt(I) is TTableRow then
      Inc(Result);
end;

function TTable.RowAt(AIndex: Int): TTableRow;
var
  I: Int;
  Seen: Int;
begin
  Seen := -1;
  for I := 0 to ChildCount() - 1 do
    if ChildAt(I) is TTableRow then
    begin
      Inc(Seen);
      if Seen = AIndex then
        Exit(TTableRow(ChildAt(I)));
    end;
  Result := nil;
end;

function TEndTable.Parse(ATok: TToken): TToken;
begin
  Result := SkipAttributes();
end;

procedure TEndTable.BuildText(ACell: TCell);
begin
  // ETable::buildText: end monospaced.
  ACell.AddByte(CellEscape);
  ACell.AddByte(2);
  ACell.AddByte($0C);
end;

function TTableRow.BorderChar(const AName: string): string;
begin
  if not FContext.EntityChar(AName, Result) then
    Result := ' ';
end;

function TTableRow.SpaceRun(ACount: Int): string;
var
  I: Int;
begin
  Result := '';
  for I := 1 to ACount do
    Result := Result + ' ';
end;

constructor TTableRow.Create(AContext: IParseContext; AParent: TElement;
  ALine: Int; ACol: Int; AColWidths: TList<Byte>;
  ARules: Byte; AFrame: Byte);
begin
  inherited Create(AContext, AParent, ALine, ACol);
  FColWidths := AColWidths;
  FRules := ARules;
  FFrame := AFrame;
  FColumns := TList<TTableCol>.Create();
end;

function TTableRow.Parse(ATok: TToken): TToken;
var
  Tok: TToken;
  ColCount: Int;
  RowLines: Int;
  Text1: string;
  Text2: string;
  Line: Int;
  Col: Int;
  Data: TList<TElement>;
  J: Int;
  ColEl: TTableCol;
  Child: TElement;
begin
  Tok := SkipAttributes();
  ColCount := 0;
  RowLines := 0;
  if FFrame = 2 then
    Text1 := BorderChar('&bxv.')
  else
    Text1 := ' ';
  if (FRules and 2) <> 0 then
    Text2 := BorderChar('&bxv.')
  else
    Text2 := ' ';
  while (Tok.Kind <> ttEnd) and
        not ((Tok.Kind = ttTag) and (Tok.TagId = utEUserDoc)) do
  begin
    if (Tok.Kind = ttWhitespace) and (Length(Tok.Text) > 0) and
       (OrdAt(Tok.Text, 0) = Ord(#10)) then
      Tok := FContext.NextToken()
    else if Tok.Kind = ttCommand then
    begin
      if Tok.CmdId = cmdNameit then
      begin
        FContext.DefineNameit(Tok.Text);
        Tok := FContext.NextToken();
      end
      else if Tok.CmdId = cmdComment then
        Tok := FContext.NextToken()
      else if Tok.CmdId = cmdBreak then
      begin
        Child := TBrCmd.Create(FContext, Self, Tok.Line, Tok.Col);
        AppendChild(Child);
        Tok := Child.Parse(Tok);
      end
      else if Tok.CmdId = cmdCenter then
      begin
        Child := TCeCmd.Create(FContext, Self, Tok.Line, Tok.Col);
        AppendChild(Child);
        Tok := Child.Parse(Tok);
      end
      else if Tok.CmdId = cmdImbed then
      begin
        FContext.PushImbed(Tok.Text);
        Tok := FContext.NextToken();
      end
      else
      begin
        FContext.RecordError('Command not allowed in row at line ' +
          IntToStr(Tok.Line));
        Tok := FContext.NextToken();
      end;
    end
    else if Tok.Kind = ttTag then
    begin
      if (Tok.TagId = utETable) or (Tok.TagId = utTRow) then
        Break
      else if Tok.TagId = utTCol then
      begin
        if ColCount < FColWidths.Count then
          ColEl := TTableCol.Create(FContext, Self, Tok.Line, Tok.Col,
            FColWidths.Items[ColCount])
        else
        begin
          FContext.RecordError('Too many cells in row at line ' +
            IntToStr(Tok.Line));
          ColEl := TTableCol.Create(FContext, Self, Tok.Line, Tok.Col, 0);
        end;
        FColumns.Add(ColEl);
        AppendChild(ColEl);
        Inc(ColCount);
        Tok := ColEl.Parse(Tok);
        if ColEl.RowCount() > RowLines then
          RowLines := ColEl.RowCount();
      end
      else
      begin
        FContext.RecordError('Tag not allowed in row at line ' +
          IntToStr(Tok.Line));
        Tok := SkipAttributes();
      end;
    end
    else
    begin
      FContext.RecordError('Text not allowed in row at line ' +
        IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end;
  end;
  if ColCount < FColWidths.Count then
  begin
    FContext.RecordError('Missing cells in row at line ' + IntToStr(FLine));
    while ColCount < FColWidths.Count do
    begin
      ColEl := TTableCol.Create(FContext, Self, Tok.Line, Tok.Col,
        FColWidths.Items[ColCount]);
      FColumns.Add(ColEl);
      AppendChild(ColEl);
      Inc(ColCount);
    end;
  end;
  for Line := 0 to RowLines - 1 do
  begin
    AppendChild(TTextWord.Create(FContext, Self, FLine, FCol, Text1));
    for Col := 0 to FColWidths.Count - 1 do
    begin
      if (Line < FColumns.Items[Col].RowCount()) and
         (FColumns.Items[Col].RowData(Line).Count > 0) then
      begin
        Data := FColumns.Items[Col].RowData(Line);
        for J := 0 to Data.Count - 1 do
          AppendChild(Data.Items[J]);
      end
      else if FColWidths.Items[Col] > 0 then
        AppendChild(TTextWord.Create(FContext, Self, FLine, FCol,
          SpaceRun(FColWidths.Items[Col])));
      if Col < FColWidths.Count - 1 then
        AppendChild(TTextWord.Create(FContext, Self, FLine, FCol, Text2));
    end;
    if FFrame = 2 then
      AppendChild(TTextWord.Create(FContext, Self, FLine, FCol, Text1));
    AppendChild(TBrCmd.Create(FContext, Self, FLine, FCol));
  end;
  Result := Tok;
end;

procedure TTableRow.Linearize(APage: TPage; ARoot: Boolean);
var
  I: Int;
begin
  // TableRow::linearize only linearizes its children.
  for I := 0 to ChildCount() - 1 do
    ChildAt(I).Linearize(APage, False);
end;

function TTableRow.ColumnCount: Int;
begin
  Result := FColumns.Count;
end;

function TTableRow.ColumnAt(AIndex: Int): TTableCol;
begin
  Result := FColumns.Items[AIndex];
end;


function TCeCmd.Parse(ATok: TToken): TToken;
var
  I: Int;
  Start: Int;
  Stop: Int;
  B: Int;
begin
  // ATok.Text holds the rest of the .ce line (trailing newline
  // included). Split it into word, entity and punctuation runs.
  I := 0;
  while I < Length(ATok.Text) do
  begin
    B := OrdAt(ATok.Text, I);
    if (B = Ord(' ')) or (B = Ord(#9)) or (B = Ord(#10)) then
    begin
      Inc(I);
    end
    else if B = Ord('&') then
    begin
      Start := I;
      Inc(I);
      Stop := I;
      while (Stop < Length(ATok.Text)) and (OrdAt(ATok.Text, Stop) <> Ord('.')) do
        Inc(Stop);
      if Stop < Length(ATok.Text) then
        Inc(Stop); // include the terminating '.'
      AppendChild(TEntity.Create(FContext, Self, ATok.Line, ATok.Col,
        Copy(ATok.Text, Start, Stop - Start)));
      I := Stop;
    end
    else if IsWordByte(B) then
    begin
      Start := I;
      while (I < Length(ATok.Text)) and IsWordByte(OrdAt(ATok.Text, I)) do
        Inc(I);
      AppendChild(TTextWord.Create(FContext, Self, ATok.Line, ATok.Col,
        Copy(ATok.Text, Start, I - Start)));
    end
    else
    begin
      AppendChild(TPunctuation.Create(FContext, Self, ATok.Line, ATok.Col,
        Copy(ATok.Text, I, 1)));
      Inc(I);
    end;
  end;
  AppendChild(TBrCmd.Create(FContext, Self, ATok.Line, ATok.Col));
  Result := FContext.NextToken();
end;

procedure TCeCmd.BuildText(ACell: TCell);
begin
  // CeCmd::buildText: Cell::CENTER.
  ACell.AddByte(CellCenter);
end;

function TBrCmd.Parse(ATok: TToken): TToken;
begin
  // BrCmd::parse: just the next token (a .br has no attributes).
  Result := FContext.NextToken();
end;

procedure TBrCmd.BuildText(ACell: TCell);
begin
  ACell.AddByte(CellLineBreak);
end;


constructor TTableCol.Create(AContext: IParseContext; AParent: TElement;
  ALine: Int; ACol: Int; AWidth: Byte);
begin
  inherited Create(AContext, AParent, ALine, ACol);
  FColWidth := AWidth;
  FData := TList<TList<TElement>>.Create();
  FData.Add(TList<TElement>.Create());
end;

procedure TTableCol.AppendToCurrent(AEl: TElement);
begin
  FData.Items[FData.Count - 1].Add(AEl);
end;

procedure TTableCol.StartNewLine(var ASpaces: Int; var ACellLine: Int);
begin
  FData.Add(TList<TElement>.Create());
  Inc(ACellLine);
  ASpaces := FColWidth;
end;

function TTableCol.SpaceRun(ACount: Int): string;
var
  I: Int;
begin
  Result := '';
  for I := 1 to ACount do
    Result := Result + ' ';
end;

function TTableCol.RowCount: Int;
begin
  Result := FData.Count;
end;

function TTableCol.RowData(AIndex: Int): TList<TElement>;
begin
  Result := FData.Items[AIndex];
end;

// Gathers a compound word (word/entity runs) starting from ATok,
// which is the first token after the initial word/entity. Punct
// entities set ANextIsPunct and stop the run, leaving ATok on the
// entity token. Nameit expansions are pushed onto the input
// stack and re-parsed in place.
function TTableCol.GatherCompound(ATok: TToken; var AText: string;
  var ANextIsPunct: Boolean): TToken;
var
  Ch: string;
begin
  ANextIsPunct := False;
  while (ATok.Kind = ttWord) or (ATok.Kind = ttEntity) do
  begin
    if ATok.Kind = ttWord then
    begin
      AText := AText + ATok.Text;
      ATok := FContext.NextToken();
    end
    else if FContext.NameitLookup(ATok.Text, Ch) then
    begin
      // Re-parse the expansion in place, as in TableCol::parse.
      FContext.PushExpansion(Ch);
      ATok := FContext.NextToken();
    end
    else if not FContext.EntityChar(ATok.Text, Ch) then
    begin
      FContext.RecordError('Undefined entity ' + ATok.Text +
        ' at line ' + IntToStr(ATok.Line));
      Break;
    end
    else if IsPunctByte(OrdAt(Ch, 0)) then
    begin
      ANextIsPunct := True;
      Break;
    end
    else
    begin
      AText := AText + Ch;
      ATok := FContext.NextToken();
    end;
  end;
  Result := ATok;
end;

function TTableCol.Parse(ATok: TToken): TToken;
var
  Tok: TToken;
  Done: Boolean;
  InLink: Boolean;
  InLines: Boolean;
  Spaces: Int;
  CellLine: Int;
  CurrentLine: Int;
  Text: string;
  NextIsPunct: Boolean;
  TextSize: Int;
  Ch: string;
  Child: TElement;
begin
  Tok := SkipAttributes();
  Done := False;
  InLink := False;
  InLines := False;
  Spaces := FColWidth;
  CellLine := 0;
  CurrentLine := Tok.Line;
  while not Done and (Tok.Kind <> ttEnd) do
  begin
    if Tok.Kind = ttWord then
    begin
      if InLines and (CurrentLine < Tok.Line) then
      begin
        if Spaces > 0 then
          AppendToCurrent(TTextWord.Create(FContext, Self, Tok.Line,
            Tok.Col, SpaceRun(Spaces)));
        CurrentLine := Tok.Line;
        StartNewLine(Spaces, CellLine);
      end;
      Text := Tok.Text;
      Tok := GatherCompound(FContext.NextToken(), Text, NextIsPunct);
      TextSize := Length(Text);
      if InLines then
      begin
        if TextSize > Spaces then
        begin
          Text := Copy(Text, 0, Spaces);
          TextSize := Spaces;
          FContext.RecordError('Text too wide for table cell at line ' +
            IntToStr(Tok.Line));
        end;
        if TextSize > 0 then
          AppendToCurrent(TTextWord.Create(FContext, Self, Tok.Line,
            Tok.Col, Text));
        Spaces := Spaces - TextSize;
      end
      else
      begin
        if TextSize > FColWidth then
        begin
          Text := Copy(Text, 0, FColWidth);
          TextSize := FColWidth;
          FContext.RecordError('Text too wide for table cell at line ' +
            IntToStr(Tok.Line));
        end;
        if (TextSize < FColWidth) and (NextIsPunct or (Tok.Kind = ttPunctuation)) then
          Inc(TextSize);
        if TextSize > Spaces then
        begin
          if Spaces > 0 then
            AppendToCurrent(TTextWord.Create(FContext, Self, Tok.Line,
              Tok.Col, SpaceRun(Spaces)));
          StartNewLine(Spaces, CellLine);
        end;
        if TextSize > 0 then
          AppendToCurrent(TTextWord.Create(FContext, Self, Tok.Line,
            Tok.Col, Text));
        Spaces := Spaces - TextSize;
        if (TextSize < FColWidth) and (NextIsPunct or (Tok.Kind = ttPunctuation)) then
          Inc(Spaces);
      end;
    end
    else if Tok.Kind = ttEntity then
    begin
      if FContext.NameitLookup(Tok.Text, Ch) then
      begin
        FContext.PushExpansion(Ch);
        Tok := FContext.NextToken();
        Continue;
      end;
      if InLines and (CurrentLine < Tok.Line) then
      begin
        if Spaces > 0 then
          AppendToCurrent(TTextWord.Create(FContext, Self, Tok.Line,
            Tok.Col, SpaceRun(Spaces)));
        CurrentLine := Tok.Line;
        StartNewLine(Spaces, CellLine);
      end;
      if not FContext.EntityChar(Tok.Text, Ch) then
      begin
        FContext.RecordError('Undefined entity ' + Tok.Text +
          ' at line ' + IntToStr(Tok.Line));
        Tok := FContext.NextToken();
        Continue;
      end;
      Text := Ch;
      // A punct entity stands alone; the C++ skips compound
      // gathering when the entity char is punctuation.
      if IsPunctByte(OrdAt(Ch, 0)) then
        Tok := FContext.NextToken()
      else
        Tok := GatherCompound(FContext.NextToken(), Text, NextIsPunct);
      TextSize := Length(Text);
      if InLines then
      begin
        if TextSize > Spaces then
        begin
          Text := Copy(Text, 0, Spaces);
          TextSize := Spaces;
          FContext.RecordError('Text too wide for table cell at line ' +
            IntToStr(Tok.Line));
        end;
        if TextSize > 0 then
          AppendToCurrent(TTextWord.Create(FContext, Self, Tok.Line,
            Tok.Col, Text));
        Spaces := Spaces - TextSize;
      end
      else
      begin
        if TextSize > FColWidth then
        begin
          Text := Copy(Text, 0, FColWidth);
          TextSize := FColWidth;
          FContext.RecordError('Text too wide for table cell at line ' +
            IntToStr(Tok.Line));
        end;
        if (TextSize < FColWidth) and (NextIsPunct or (Tok.Kind = ttPunctuation)) then
          Inc(TextSize);
        if TextSize > Spaces then
        begin
          if Spaces > 0 then
            AppendToCurrent(TTextWord.Create(FContext, Self, Tok.Line,
              Tok.Col, SpaceRun(Spaces)));
          StartNewLine(Spaces, CellLine);
        end;
        if TextSize > 0 then
          AppendToCurrent(TTextWord.Create(FContext, Self, Tok.Line,
            Tok.Col, Text));
        Spaces := Spaces - TextSize;
        if (TextSize < FColWidth) and (NextIsPunct or (Tok.Kind = ttPunctuation)) then
          Inc(Spaces);
      end;
    end
    else if Tok.Kind = ttPunctuation then
    begin
      if InLines then
      begin
        if CurrentLine < Tok.Line then
        begin
          CurrentLine := Tok.Line;
          if Spaces > 0 then
            AppendToCurrent(TTextWord.Create(FContext, Self, Tok.Line,
              Tok.Col, SpaceRun(Spaces)));
          StartNewLine(Spaces, CellLine);
        end;
        if Spaces > 0 then
        begin
          AppendToCurrent(TPunctuation.Create(FContext, Self, Tok.Line,
            Tok.Col, Tok.Text));
          Dec(Spaces);
        end;
      end
      else
      begin
        if Spaces = 0 then
          StartNewLine(Spaces, CellLine);
        AppendToCurrent(TPunctuation.Create(FContext, Self, Tok.Line,
          Tok.Col, Tok.Text));
        Dec(Spaces);
      end;
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttWhitespace then
    begin
      if (Length(Tok.Text) > 0) and (OrdAt(Tok.Text, 0) = Ord(#10)) then
        Tok := FContext.NextToken()
      else if InLines then
      begin
        if CurrentLine < Tok.Line then
        begin
          CurrentLine := Tok.Line;
          if Spaces > 0 then
            AppendToCurrent(TTextWord.Create(FContext, Self, Tok.Line,
              Tok.Col, SpaceRun(Spaces)));
          StartNewLine(Spaces, CellLine);
        end;
        if Spaces > 0 then
        begin
          Text := Tok.Text;
          if Length(Text) > Spaces then
            Text := Copy(Text, 0, Spaces);
          AppendToCurrent(TTextWord.Create(FContext, Self, Tok.Line,
            Tok.Col, Text));
          Spaces := Spaces - Length(Text);
        end;
        Tok := FContext.NextToken();
      end
      else
      begin
        Text := Tok.Text;
        Tok := FContext.NextToken();
        while Tok.Kind = ttWhitespace do
        begin
          if (Length(Tok.Text) = 0) or (OrdAt(Tok.Text, 0) <> Ord(#10)) then
            Text := Text + Tok.Text;
          Tok := FContext.NextToken();
        end;
        if Spaces > 0 then
        begin
          if Length(Text) > Spaces then
            Text := Copy(Text, 0, Spaces);
          AppendToCurrent(TTextWord.Create(FContext, Self, Tok.Line,
            Tok.Col, Text));
          Spaces := Spaces - Length(Text);
        end;
      end;
    end
    else if Tok.Kind = ttCommand then
    begin
      if Tok.CmdId = cmdNameit then
      begin
        FContext.DefineNameit(Tok.Text);
        Tok := FContext.NextToken();
      end
      else if Tok.CmdId = cmdComment then
        Tok := FContext.NextToken()
      else if Tok.CmdId = cmdBreak then
      begin
        Child := TBrCmd.Create(FContext, Self, Tok.Line, Tok.Col);
        AppendChild(Child);
        Tok := Child.Parse(Tok);
      end
      else if Tok.CmdId = cmdCenter then
      begin
        Child := TCeCmd.Create(FContext, Self, Tok.Line, Tok.Col);
        AppendChild(Child);
        Tok := Child.Parse(Tok);
      end
      else if Tok.CmdId = cmdImbed then
      begin
        FContext.PushImbed(Tok.Text);
        Tok := FContext.NextToken();
      end
      else
      begin
        FContext.RecordError('Command not allowed in table cell at line ' +
          IntToStr(Tok.Line));
        Tok := FContext.NextToken();
      end;
    end
    else if Tok.Kind = ttTag then
    begin
      case Tok.TagId of
        utColor:
          begin
            Child := TColor.Create(FContext, Self, Tok.Line, Tok.Col);
            AppendToCurrent(Child);
            Tok := Child.Parse(Tok);
          end;
        utFont:
          begin
            Child := TFont.Create(FContext, Self, Tok.Line, Tok.Col);
            AppendToCurrent(Child);
            Tok := Child.Parse(Tok);
          end;
        utHP1, utHP2, utHP3, utHP4, utHP5, utHP6, utHP7, utHP8, utHP9:
          begin
            Child := THpn.Create(FContext, Self, Tok.Line, Tok.Col,
              Ord(Tok.TagId) - Ord(utHP1) + 1);
            AppendToCurrent(Child);
            Tok := Child.Parse(Tok);
          end;
        utEHP1, utEHP2, utEHP3, utEHP4, utEHP5, utEHP6, utEHP7, utEHP8, utEHP9:
          begin
            Child := TEHpn.Create(FContext, Self, Tok.Line, Tok.Col,
              Ord(Tok.TagId) - Ord(utEHP1) + 1);
            AppendToCurrent(Child);
            Tok := Child.Parse(Tok);
          end;
        utLines:
          begin
            InLines := True;
            while Tok.Kind <> ttTagEnd do
              Tok := FContext.NextToken();
            Tok := FContext.NextToken();
            if (Tok.Kind = ttWhitespace) and (Length(Tok.Text) > 0) and
               (OrdAt(Tok.Text, 0) = Ord(#10)) then
              Tok := FContext.NextToken();
            CurrentLine := Tok.Line;
          end;
        utELines:
          begin
            InLines := False;
            while Tok.Kind <> ttTagEnd do
              Tok := FContext.NextToken();
            Tok := FContext.NextToken();
          end;
        utLink:
          begin
            Child := TLink.Create(FContext, Self, Tok.Line, Tok.Col);
            AppendToCurrent(Child);
            InLink := True;
            Tok := Child.Parse(Tok);
          end;
        utELink:
          begin
            Child := TEndLink.Create(FContext, Self, Tok.Line, Tok.Col);
            AppendToCurrent(Child);
            Tok := Child.Parse(Tok);
            InLink := False;
          end;
        utTRow, utTCol, utETable, utEUserDoc:
          begin
            Done := True;
            if InLink then
            begin
              AppendToCurrent(TEndLink.Create(FContext, Self, Tok.Line,
                Tok.Col));
              InLink := False;
              FContext.RecordError('Unclosed :link in table cell at line ' +
                IntToStr(Tok.Line));
            end;
            if Spaces > 0 then
              AppendToCurrent(TTextWord.Create(FContext, Self, Tok.Line,
                Tok.Col, SpaceRun(Spaces)));
          end;
        else
          begin
            FContext.RecordError('Tag not allowed in table cell at line ' +
              IntToStr(Tok.Line));
            while Tok.Kind <> ttTagEnd do
              Tok := FContext.NextToken();
            Tok := FContext.NextToken();
          end;
      end;
    end
    else if (Tok.Kind = ttErrorTag) or (Tok.Kind = ttErrorEntity) then
    begin
      FContext.RecordError('Undefined tag or entity at line ' +
        IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end
    else
      Tok := FContext.NextToken();
  end;
  Result := Tok;
end;


constructor TDocProf.Create(AContext: IParseContext; AParent: TElement;
  ALine: Int; ACol: Int);
begin
  inherited Create(AContext, AParent, ALine, ACol);
  FHeaderCutOff := 3;
  FObjName := '';
  FDll := '';
  FObjInfo := '';
  // Default ctrlarea is COVERPAGE (1), as in the C++ DocProf.
  // Unobservable via CoverGroup: both COVERPAGE and BOTH map
  // to SetCover(0) in Build.
  FArea := 1;
end;

function TDocProf.Parse(ATok: TToken): TToken;
var
  Tok: TToken;
  Key: string;
  Value: string;
  Number: UInt32;
begin
  Tok := FContext.NextToken();
  while Tok.Kind <> ttTagEnd do
  begin
    if Tok.Kind = ttAttribute then
    begin
      SplitAttribute(Tok.Text, Key, Value);
      if Key = 'toc' then
      begin
        // The last digit is the critical value.
        if (Length(Value) > 0) and ParseUInt(Copy(Value, Length(Value) - 1, 1), Number) then
        begin
          if (Number < 1) or (Number > 6) then
            FContext.RecordError('Bad toc value at line ' + IntToStr(Tok.Line))
          else
            FHeaderCutOff := Int(Number);
        end
        else
          FContext.RecordError('Bad toc value at line ' + IntToStr(Tok.Line));
      end
      else if Key = 'objectname' then
        FObjName := Value
      else if Key = 'dll' then
        FDll := Value
      else if Key = 'objectinfo' then
        FObjInfo := Value
      else if Key = 'ctrlarea' then
      begin
        if Value = 'none' then
          FArea := 0
        else if Value = 'coverpage' then
          FArea := 1
        else if Value = 'page' then
          FArea := 2
        else if Value = 'both' then
          FArea := 3
        else
          FContext.RecordError('Bad ctrlarea value at line ' + IntToStr(Tok.Line));
      end
      else
        FContext.RecordError('Attribute ' + Key + ' not defined at line ' +
          IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttFlag then
    begin
      FContext.RecordError('Flag ' + Tok.Text + ' not defined at line ' +
        IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttErrorTag then
      raise Exception.Create('Syntax error in tag at line ' +
        IntToStr(Tok.Line))
    else if Tok.Kind = ttEnd then
      raise Exception.Create('Unexpected end of input in tag')
    else
    begin
      FContext.RecordError('Tag syntax error at line ' + IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end;
  end;
  Result := FContext.NextToken();
end;

procedure TDocProf.Build(AControls: TControls; AStrings: TStringTable);
begin
  if (FArea = 0) or (FArea = 2) then
    AControls.SetCover($FFFF)
  else
    AControls.SetCover(0);
  if FObjName <> '' then
    AStrings.Add(FObjName);
  if FDll <> '' then
    AStrings.Add(FDll);
  if FObjInfo <> '' then
    AStrings.Add(FObjInfo);
end;

function TDocProf.HeaderCutOff: Int;
begin
  Result := FHeaderCutOff;
end;

constructor TPage.Create(AHead: TElement; AContext: IParseContext);
begin
  inherited Create();
  FHead := AHead;
  FContext := AContext;
  FIndex := 0;
  FTitle := '';
  FTocFlags := 0;
  FExtended := False;
  FEtcFlags := 0;
  FCtrlRefId := 0;
  FChildren := TList<UInt16>.Create();
  FElements := TList<TElement>.Create();
  FCells := TList<UInt16>.Create();
  FCurrentCell := nil;
  FComputedTocSize := -1;
end;

function TPage.Index: Int;
begin
  Result := FIndex;
end;

procedure TPage.SetIndex(AIndex: Int);
begin
  FIndex := AIndex;
end;

function TPage.Title: string;
begin
  Result := FTitle;
end;

procedure TPage.SetTitle(const ATitle: string);
begin
  FTitle := ATitle;
end;

procedure TPage.SetConverter(AConverter: TCodePage);
begin
  FConverter := AConverter;
end;

function TPage.ConvertText(const S: string): string;
begin
  if FConverter <> nil then
    Result := FConverter.Convert(S)
  else
    Result := S;
end;

function TPage.TocFlags: Byte;
begin
  Result := FTocFlags;
end;

procedure TPage.SetTocFlags(AFlags: Byte);
begin
  FTocFlags := AFlags;
end;

function TPage.Extended: Boolean;
begin
  Result := FExtended;
end;

procedure TPage.SetExtended(AExtended: Boolean);
begin
  FExtended := AExtended;
end;

function TPage.EtcFlags: UInt16;
begin
  Result := FEtcFlags;
end;

procedure TPage.SetEtcFlags(AFlags: UInt16);
begin
  FEtcFlags := AFlags;
end;

function TPage.CtrlRefId: UInt16;
begin
  Result := FCtrlRefId;
end;

procedure TPage.SetCtrlRefId(ARefId: UInt16);
begin
  FCtrlRefId := ARefId;
end;

procedure TPage.SetChildren(AChildren: TList<UInt16>);
var
  I: Int;
begin
  FChildren.Clear();
  for I := 0 to AChildren.Count - 1 do
    FChildren.Add(AChildren.Items[I]);
end;

function TPage.WriteChildren(AOut: TOutBuffer): UInt32;
var
  I: Int;
begin
  Result := 0;
  if FChildren.Count = 0 then
    Exit;
  Result := UInt32(1 + 2 + 2 * FChildren.Count);
  AOut.PutByte(Byte(Result));
  AOut.PutWord(UInt16(FIndex));
  for I := 0 to FChildren.Count - 1 do
    AOut.PutWord(FChildren.Items[I]);
end;

function TPage.CellCount: Int;
begin
  Result := FCells.Count;
end;

function TPage.CellIndexAt(AIndex: Int): UInt16;
begin
  Result := FCells.Items[AIndex];
end;

function TPage.TocBaseSize: Int;
begin
  Result := 3 + 2 * FCells.Count;
  if FExtended then
  begin
    Result := Result + 2;
    if (FEtcFlags and $0040) <> 0 then
      Result := Result + 2;
  end;
end;

function TPage.TocSize: Int;
begin
  if FComputedTocSize >= 0 then
    Result := FComputedTocSize
  else
    // Before Write, count the encoded (locale code page) title.
    Result := TocBaseSize() + Length(ConvertText(FTitle));
end;

function TPage.CurrentCell: TCell;
begin
  Result := FCurrentCell;
end;

procedure TPage.AddElement(AElement: TElement);
begin
  FElements.Add(AElement);
end;

function TPage.AddTextToLD(AIndex: UInt16): Boolean;
begin
  if FCurrentCell.DictFull() then
    Result := True
  else
  begin
    FCurrentCell.AddTextToLD(AIndex);
    FContext.MarkWordPage(AIndex, FIndex);
    Result := False;
  end;
end;

procedure TPage.Linearize;
begin
  FHead.Linearize(Self, True);
end;

procedure TPage.BuildLocalDictionary;
var
  I: Int;
  NeedNewCell: Boolean;
  ToggleSpacing: Boolean;
begin
  FCurrentCell := FContext.CreateCell();
  FCells.Add(FCurrentCell.Index());
  for I := 0 to FElements.Count - 1 do
  begin
    FElements.Items[I].BuildLocalDict(Self, NeedNewCell, ToggleSpacing);
    if NeedNewCell then
    begin
      // Auto-spacing cannot cross a cell boundary (and is not
      // modelled in 4b), so just roll over and retry.
      FCurrentCell := FContext.CreateCell();
      FCells.Add(FCurrentCell.Index());
      FElements.Items[I].BuildLocalDict(Self, NeedNewCell, ToggleSpacing);
    end;
    FCurrentCell.AddElement(FElements.Items[I]);
  end;
end;

function TPage.Write(AOut: TOutBuffer): UInt32;
var
  I: Int;
  EncodedTitle: string;
  MaxTitleLen: Int;
begin
  Result := UInt32(AOut.Position());
  // Page::write: a TOC entry is at most 255 bytes (the hdrsize
  // byte). A title that would overflow it is truncated, after
  // conversion to the locale code page, and reported.
  EncodedTitle := ConvertText(FTitle);
  MaxTitleLen := 255 - TocBaseSize();
  if MaxTitleLen < 0 then
    MaxTitleLen := 0;
  if Length(EncodedTitle) > MaxTitleLen then
  begin
    FContext.RecordError('TOC entry title too long; truncated');
    if FConverter <> nil then
      EncodedTitle := FConverter.TruncateEncoded(EncodedTitle, MaxTitleLen)
    else
      EncodedTitle := Copy(EncodedTitle, 0, MaxTitleLen);
  end;
  FComputedTocSize := TocBaseSize() + Length(EncodedTitle);
  AOut.PutByte(Byte(FComputedTocSize));
  AOut.PutByte(FTocFlags);
  AOut.PutByte(Byte(FCells.Count));
  // Extended TOC: flags word, then the control group index when
  // setCtrl is set (Page::write in the C++; setPos/setSize/setStyle/
  // setGroup are never set, so no origin/size/style/group follows).
  if FExtended then
  begin
    AOut.PutWord(FEtcFlags);
    if (FEtcFlags and $0040) <> 0 then
      AOut.PutWord(FCtrlRefId);
  end;
  for I := 0 to FCells.Count - 1 do
    AOut.PutWord(FCells.Items[I]);
  if EncodedTitle <> '' then
    AOut.PutString(EncodedTitle);
end;

end.
