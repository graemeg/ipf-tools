{
  wipfc — IPF compiler (Object Pascal port of Open Watcom wipfc)
  SPDX-License-Identifier: BSD-3-Clause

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
  SysUtils, Generics.Collections, lexer, lexertags, gdict, cell, nls, util;

type
  // Services elements need from the document, without depending on
  // the TDocument class. Implemented by TDocument (document.pas).
  IParseContext = interface
    function NextToken: TToken;
    procedure RecordError(const AMessage: string);
    // Intern a word in the global dictionary (no-op on duplicates).
    procedure AddToDict(const AText: string);
    // Look up a .nameit expansion by entity key, e.g. '&FOO.'.
    function NameitLookup(const AKey: string; var AExpansion: string): Boolean;
    // Resolve an entity key via the NLS table; False when unknown.
    function EntityChar(const AKey: string; var AChar: string): Boolean;
    // Deepest heading level that starts a new page (default 3).
    function HeaderCutOff: Int;
    // Register a .nameit command (lexer text after the '.nameit'
    // prefix, trailing '.' already stripped by the lexer).
    procedure DefineNameit(const ACommandText: string);
  end;

  TElement = class
  protected
    FContext: IParseContext;
    FParent: TElement;
    FLine: Int;
    FCol: Int;
    FChildren: TList<TElement>;
  public
    constructor Create(AContext: IParseContext; AParent: TElement;
      ALine: Int; ACol: Int);
    function ChildCount: Int;
    function ChildAt(AIndex: Int): TElement;
    procedure AppendChild(AChild: TElement);
    function Parent: TElement;
    // Parses the element. ATok is the (already consumed) opening
    // token; returns the first token not consumed by this element.
    function Parse(ATok: TToken): TToken; virtual; abstract;
    // Milestone 4b hook: encode this element into a cell.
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
    // Handles one inline token, updating ATok to the next token.
    // Returns False when ATok is a block tag the caller must
    // dispatch, or a nested heading / footnote page start.
    // :euserdoc is reported as handled without advancing ATok,
    // so container loops can exit on it.
    function ParseInline(var ATok: TToken): Boolean; virtual;
  public
    function Parse(ATok: TToken): TToken; override;
  end;

  TTextWord = class(TTag)
  public
    Text: string;
    constructor Create(AContext: IParseContext; AParent: TElement;
      ALine: Int; ACol: Int; const AText: string);
    function Parse(ATok: TToken): TToken; override;
  end;

  TPunctuation = class(TTag)
  public
    Text: string;
    constructor Create(AContext: IParseContext; AParent: TElement;
      ALine: Int; ACol: Int; const AText: string);
    function Parse(ATok: TToken): TToken; override;
  end;

  TEntity = class(TTag)
  public
    Text: string;
    constructor Create(AContext: IParseContext; AParent: TElement;
      ALine: Int; ACol: Int; const AText: string);
    function Parse(ATok: TToken): TToken; override;
  end;

  THpn = class(TTag)
  private
    FLevel: Int;
  public
    constructor Create(AContext: IParseContext; AParent: TElement;
      ALine: Int; ACol: Int; ALevel: Int);
    function Level: Int;
    function Parse(ATok: TToken): TToken; override;
  end;

  TEHpn = class(TTag)
  private
    FLevel: Int;
  public
    constructor Create(AContext: IParseContext; AParent: TElement;
      ALine: Int; ACol: Int; ALevel: Int);
    function Level: Int;
    function Parse(ATok: TToken): TToken; override;
  end;

  TLink = class(TTag)
  public
    function Parse(ATok: TToken): TToken; override;
  end;

  TEndLink = class(TTag)
  public
    function Parse(ATok: TToken): TToken; override;
  end;

  TLm = class(TTag)
  public
    function Parse(ATok: TToken): TToken; override;
  end;

  TRm = class(TTag)
  public
    function Parse(ATok: TToken): TToken; override;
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
  end;

  THn = class(TTag)
  private
    FLevel: Int;
    FRes: UInt16;
    FId: string;
    FName: string;
    FGlobal: Boolean;
    FTitle: string;
    function ParseAttributes: TToken; override;
  public
    constructor Create(AContext: IParseContext; AParent: TElement;
      ALine: Int; ACol: Int; ALevel: Int);
    function Level: Int;
    function Res: UInt16;
    function Id: string;
    function Name: string;
    function IsGlobal: Boolean;
    function TitleText: string;
    function Parse(ATok: TToken): TToken; override;
  end;

  TFn = class(TTag)
  private
    FId: string;
    function ParseAttributes: TToken; override;
  public
    function Id: string;
    function Parse(ATok: TToken): TToken; override;
  end;

  TUl = class(TTag)
  private
    FCompact: Boolean;
  public
    function Parse(ATok: TToken): TToken; override;
  end;

  TUlLi = class(TTag)
  public
    function Parse(ATok: TToken): TToken; override;
  end;

  // A compiled page: the head element (THn or TFn) plus, in 4b,
  // its cells. Kept here so document.pas needs no forward unit.
  TPage = class
  private
    FHead: TElement;
  public
    constructor Create(AHead: TElement);
    property Head: TElement read FHead;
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
  FChildren := TList<TElement>.Create();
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

procedure TElement.BuildText(ACell: TCell);
begin
  // Milestone 4b: subclasses encode their cell bytes here.
end;

function TTag.Parse(ATok: TToken): TToken;
begin
  Result := ParseAttributes();
end;

function TTag.ParseAttributes: TToken;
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
          FContext.DefineNameit(ATok.Text)
        else if ATok.CmdId = cmdBad then
          FContext.RecordError('Unknown command at line ' +
            IntToStr(ATok.Line));
        // .* comments and .br/.ce/.im have no 4a DOM effect.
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
        else if ATok.TagId = utRM then
        begin
          Child := TRm.Create(FContext, Self, ATok.Line, ATok.Col);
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

constructor TPunctuation.Create(AContext: IParseContext; AParent: TElement;
  ALine: Int; ACol: Int; const AText: string);
begin
  inherited Create(AContext, AParent, ALine, ACol);
  Text := AText;
end;

function TPunctuation.Parse(ATok: TToken): TToken;
begin
  Result := FContext.NextToken();
end;

constructor TEntity.Create(AContext: IParseContext; AParent: TElement;
  ALine: Int; ACol: Int; const AText: string);
begin
  inherited Create(AContext, AParent, ALine, ACol);
  Text := AText;
end;

function TEntity.Parse(ATok: TToken): TToken;
var
  Expansion: string;
  Ch: string;
begin
  if FContext.NameitLookup(Text, Expansion) then
    AddExpandedWords(FContext, Expansion)
  else if not FContext.EntityChar(Text, Ch) then
    FContext.RecordError('Undefined entity ' + Text + ' at line ' +
      IntToStr(ATok.Line))
  else if not IsPunctByte(OrdAt(Ch, 0)) then
    FContext.AddToDict(Ch);
  Result := FContext.NextToken();
end;

constructor THpn.Create(AContext: IParseContext; AParent: TElement;
  ALine: Int; ACol: Int; ALevel: Int);
begin
  inherited Create(AContext, AParent, ALine, ACol);
  FLevel := ALevel;
end;

function THpn.Level: Int;
begin
  Result := FLevel;
end;

function THpn.Parse(ATok: TToken): TToken;
begin
  Result := ParseAttributes();
end;

constructor TEHpn.Create(AContext: IParseContext; AParent: TElement;
  ALine: Int; ACol: Int; ALevel: Int);
begin
  inherited Create(AContext, AParent, ALine, ACol);
  FLevel := ALevel;
end;

function TEHpn.Level: Int;
begin
  Result := FLevel;
end;

function TEHpn.Parse(ATok: TToken): TToken;
begin
  Result := ParseAttributes();
end;

function TLink.Parse(ATok: TToken): TToken;
begin
  Result := ParseAttributes();
end;

function TEndLink.Parse(ATok: TToken): TToken;
begin
  Result := ParseAttributes();
end;

function TLm.Parse(ATok: TToken): TToken;
begin
  Result := ParseAttributes();
end;

function TRm.Parse(ATok: TToken): TToken;
begin
  Result := ParseAttributes();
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

function THn.ParseAttributes: TToken;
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
        FContext.AddToDict(FId);
      end
      else if Key = 'name' then
      begin
        FName := StrUpper(Value);
        FContext.AddToDict(FName);
      end
      else
        // x/y/width/height/group/titlebar/scroll/rules/toc/...
        // are window geometry, deferred to milestone 4b.
        FContext.RecordError('Attribute ' + Key + ' not yet supported at line ' +
          IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttFlag then
    begin
      if Tok.Text = 'global' then
        FGlobal := True
      else
        // viewport/clear/nosearch/noprint/hide: deferred to 4b.
        FContext.RecordError('Flag ' + Tok.Text + ' not yet supported at line ' +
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
          Child := TUl.Create(FContext, Self, Tok.Line, Tok.Col);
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
      // Known but not yet ported block tags (:ol, :dl, :note,
      // :table, ...): skip their attributes and let their content
      // parse as inline content of this heading.
      FContext.RecordError('Tag ' + Tok.Text + ' not yet supported at line ' +
        IntToStr(Tok.Line));
      Tok := SkipAttributes();
    end;
  end;
  Result := Tok;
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
        FContext.AddToDict(FId);
      end
      else
        FContext.RecordError('Attribute ' + Key + ' not yet supported at line ' +
          IntToStr(Tok.Line));
      Tok := FContext.NextToken();
    end
    else if Tok.Kind = ttFlag then
    begin
      FContext.RecordError('Flag ' + Tok.Text + ' not yet supported at line ' +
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
      Tok := SkipAttributes();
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
            Child := TUl.Create(FContext, Self, Tok.Line, Tok.Col);
            AppendChild(Child);
            Tok := Child.Parse(Tok);
          end;
      else
        FContext.RecordError('Tag ' + Tok.Text + ' not yet supported at line ' +
          IntToStr(Tok.Line));
        Tok := SkipAttributes();
      end;
    end
    else
      Break;
  end;
  Result := Tok;
end;

function TUl.Parse(ATok: TToken): TToken;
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
    if Tok.Kind <> ttTag then
      Break;
    case Tok.TagId of
      utLI:
        begin
          Child := TUlLi.Create(FContext, Self, Tok.Line, Tok.Col);
          AppendChild(Child);
          Tok := Child.Parse(Tok);
        end;
      utEUL:
        begin
          // :eul itself is not a child (the tests count :li
          // children only); consume its attributes and return.
          Tok := SkipAttributes();
          Break;
        end;
    else
      FContext.RecordError('Tag ' + Tok.Text + ' not yet supported at line ' +
        IntToStr(Tok.Line));
      Tok := SkipAttributes();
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
    else
      Break;
  end;
  Result := Tok;
end;

constructor TPage.Create(AHead: TElement);
begin
  inherited Create();
  FHead := AHead;
end;

end.
