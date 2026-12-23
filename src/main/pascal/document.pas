{
  wipfc — IPF compiler (Object Pascal port of Open Watcom wipfc)
  SPDX-License-Identifier: BSD-3-Clause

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
  SysUtils, Generics.Collections, lexer, lexertags, ipfinput,
  elements, gdict, nls, util;

type
  TDocument = class(TObject, IParseContext)
  private
    FLexer: TLexer;
    FDict: TGlobalDictionary;
    FNls: TNls;
    FPages: TList<TPage>;
    FErrors: TList<string>;
    FNameits: TDictionary<string, string>;
    FTitle: string;
    FHeaderCutOff: Int;
    // Consumes attribute/flag tokens up to and including ttTagEnd
    // for a tag whose opening token has already been consumed.
    // Returns the next token. Attributes are not interpreted.
    function SkipTagAttributes: TToken;
    // Parses a :title tag (opening token already consumed) and
    // returns the first token after the title line.
    function ParseTitle: TToken;
  public
    constructor Create;
    // Parse IPF source from a string, building the page DOM.
    // Raises Exception when :userdoc. is missing or input ends
    // before :euserdoc.
    procedure ParseString(const ASource: string);
    function PageCount: Int;
    function PageAt(AIndex: Int): TPage;
    function ErrorCount: Int;
    function ErrorAt(AIndex: Int): string;
    function Dict: TGlobalDictionary;
    function Title: string;
    function NlsTable: TNls;
    // IParseContext implementation.
    function NextToken: TToken;
    procedure RecordError(const AMessage: string);
    procedure AddToDict(const AText: string);
    function NameitLookup(const AKey: string; var AExpansion: string): Boolean;
    function EntityChar(const AKey: string; var AChar: string): Boolean;
    function HeaderCutOff: Int;
    procedure DefineNameit(const ACommandText: string);
  end;

implementation

constructor TDocument.Create;
begin
  inherited Create();
  FDict := TGlobalDictionary.Create();
  FNls := TNls.Create();
  FPages := TList<TPage>.Create();
  FErrors := TList<string>.Create();
  FNameits := TDictionary<string, string>.Create();
  FTitle := '';
  FHeaderCutOff := 3;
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
  // Both spellings are accepted: ':title. text' (TagEnd, then word
  // tokens) and ':title text' (no dot, so the lexer stays in tag
  // mode and the words arrive as ttFlag/ttAttribute tokens).
  Tok := NextToken();
  FTitle := '';
  while (Tok.Kind <> ttEnd) and (Tok.Kind <> ttTag) do
  begin
    if (Tok.Kind = ttWhitespace) and (Pos(#10, Tok.Text) >= 0) then
      Break
    else if (Tok.Kind = ttWord) or (Tok.Kind = ttFlag) or
            (Tok.Kind = ttAttribute) then
    begin
      if FTitle <> '' then
        FTitle := FTitle + ' ';
      FTitle := FTitle + Tok.Text;
    end
    else if Tok.Kind = ttPunctuation then
      FTitle := FTitle + Tok.Text
    else if Tok.Kind = ttEntity then
    begin
      if NameitLookup(Tok.Text, Expansion) then
        FTitle := FTitle + Expansion
      else if EntityChar(Tok.Text, Ch) then
        FTitle := FTitle + Ch
      else
        RecordError('Undefined entity ' + Tok.Text + ' at line ' +
          IntToStr(Tok.Line));
    end;
    // ttTagEnd (the '.' form) and plain whitespace are skipped.
    Tok := NextToken();
  end;
  Result := Tok;
end;

procedure TDocument.ParseString(const ASource: string);
var
  Tok: TToken;
  Head: TElement;
begin
  FLexer := TLexer.Create(TStringInput.Create(ASource));
  FPages.Clear();
  FErrors.Clear();
  FNameits.Clear();
  FTitle := '';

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
        RecordError('Command not allowed before :userdoc at line ' +
          IntToStr(Tok.Line));
    end
    else if Tok.Kind <> ttWhitespace then
      RecordError('Text before :userdoc at line ' + IntToStr(Tok.Line));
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
      else if Tok.CmdId <> cmdComment then
        RecordError('Unknown command at line ' + IntToStr(Tok.Line));
      Tok := NextToken();
    end
    else if Tok.Kind = ttTag then
    begin
      case Tok.TagId of
        utTitle:
          Tok := ParseTitle();
        utH1, utH2, utH3, utH4, utH5, utH6:
          begin
            Head := THn.Create(Self, nil, Tok.Line, Tok.Col,
              Ord(Tok.TagId) - Ord(utH1) + 1);
            FPages.Add(TPage.Create(Head));
            Tok := Head.Parse(Tok);
          end;
        utFn:
          begin
            Head := TFn.Create(Self, nil, Tok.Line, Tok.Col);
            FPages.Add(TPage.Create(Head));
            Tok := Head.Parse(Tok);
          end;
        utBadTag:
          begin
            RecordError('Undefined tag ' + Tok.Text + ' at line ' +
              IntToStr(Tok.Line));
            Tok := SkipTagAttributes();
          end;
      else
        RecordError('Tag ' + Tok.Text + ' not yet supported at line ' +
          IntToStr(Tok.Line));
        Tok := SkipTagAttributes();
      end;
    end
    else
    begin
      RecordError('Text outside a page at line ' + IntToStr(Tok.Line));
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

procedure TDocument.RecordError(const AMessage: string);
begin
  FErrors.Add(AMessage);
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

end.
