unit TestLexer;

interface

uses
  SysUtils, blaise.testing, lexer, lexertags, ipfinput;

type
  TTestLexer = class(TTestCase)
  published
    procedure TestWord;
    procedure TestWordStopsAtPunctuation;
    procedure TestWhitespaceRunsAndNewline;
    procedure TestPunctuation;
    procedure TestTagAndTagEnd;
    procedure TestUnknownTagIsBadTag;
    procedure TestTagFlag;
    procedure TestTagAttributeUnquoted;
    procedure TestTagAttributeQuoted;
    procedure TestCommandBreak;
    procedure TestCommandCenterStripsPrefix;
    procedure TestCommandComment;
    procedure TestCommandImbed;
    procedure TestDotNotAtColumnOneIsPunctuation;
    procedure TestEntity;
    procedure TestMalformedEntity;
    procedure TestErrorTagInsideTag;
    procedure TestEndOfInput;
    procedure TestLineAndColumnTracking;
    procedure TestAllKnownTagsResolve;
  private
    procedure TTestLexer.NextTokens(const S: string; const Expected: array of TTokenType;
      const Texts: array of string);
  end;

implementation

function LexOne(const S: string): TToken;
var
  L: TLexer;
begin
  L := TLexer.Create(TStringInput.Create(S));
  Result := L.NextToken();
end;

procedure TTestLexer.NextTokens(const S: string; const Expected: array of TTokenType;
  const Texts: array of string);
var
  L: TLexer;
  I: Int;
  Tok: TToken;
begin
  L := TLexer.Create(TStringInput.Create(S));
  for I := 0 to High(Expected) do
  begin
    Tok := L.NextToken();
    AssertEquals('token ' + IntToStr(I) + ' type', Ord(Expected[I]), Ord(Tok.Kind));
    if Length(Texts) > I then
      AssertEquals('token ' + IntToStr(I) + ' text', Texts[I], Tok.Text);
  end;
end;

procedure TTestLexer.TestWord;
begin
  AssertEquals(Ord(ttWord), Ord(LexOne('Hello').Kind));
  AssertEquals('Hello', LexOne('Hello').Text);
end;

procedure TTestLexer.TestWordStopsAtPunctuation;
begin
  NextTokens('abc,def', [ttWord, ttPunctuation, ttWord], ['abc', ',', 'def']);
end;

procedure TTestLexer.TestWhitespaceRunsAndNewline;
begin
  NextTokens('a  b', [ttWord, ttWhitespace, ttWord], ['a', '  ', 'b']);
  NextTokens('a' + Chr(10) + 'b', [ttWord, ttWhitespace, ttWord],
    ['a', Chr(10), 'b']);
end;

procedure TTestLexer.TestPunctuation;
begin
  AssertEquals(Ord(ttPunctuation), Ord(LexOne('!').Kind));
  AssertEquals('!', LexOne('!').Text);
end;

procedure TTestLexer.TestTagAndTagEnd;
var
  L: TLexer;
  Tok: TToken;
begin
  L := TLexer.Create(TStringInput.Create(':userdoc.'));
  Tok := L.NextToken();
  AssertEquals(Ord(ttTag), Ord(Tok.Kind));
  AssertEquals(':userdoc', Tok.Text);
  AssertEquals(Ord(utUserDoc), Ord(Tok.TagId));
  AssertTrue(L.IsInTag());
  Tok := L.NextToken();
  AssertEquals(Ord(ttTagEnd), Ord(Tok.Kind));
  AssertFalse(L.IsInTag());
end;

procedure TTestLexer.TestUnknownTagIsBadTag;
begin
  AssertEquals(Ord(utBadTag), Ord(LexOne(':nosuchtag').TagId));
end;

procedure TTestLexer.TestTagFlag;
var
  L: TLexer;
  Tok: TToken;
begin
  L := TLexer.Create(TStringInput.Create(':h1 global.'));
  AssertEquals(Ord(ttTag), Ord(L.NextToken().Kind));
  Tok := L.NextToken();
  AssertEquals(Ord(ttFlag), Ord(Tok.Kind));
  AssertEquals('global', Tok.Text);
end;

procedure TTestLexer.TestTagAttributeUnquoted;
var
  L: TLexer;
  Tok: TToken;
begin
  L := TLexer.Create(TStringInput.Create(':h1 id=foo.'));
  AssertEquals(Ord(ttTag), Ord(L.NextToken().Kind));
  Tok := L.NextToken();
  AssertEquals(Ord(ttAttribute), Ord(Tok.Kind));
  AssertEquals('id=foo', Tok.Text);
end;

procedure TTestLexer.TestTagAttributeQuoted;
var
  L: TLexer;
  Tok: TToken;
begin
  L := TLexer.Create(TStringInput.Create(':h1 id="foo bar".'));
  AssertEquals(Ord(ttTag), Ord(L.NextToken().Kind));
  Tok := L.NextToken();
  AssertEquals(Ord(ttAttribute), Ord(Tok.Kind));
  AssertEquals('id="foo bar"', Tok.Text);
  AssertEquals(Ord(ttTagEnd), Ord(L.NextToken().Kind));
end;

procedure TTestLexer.TestCommandBreak;
var
  Tok: TToken;
begin
  Tok := LexOne('.br' + Chr(10));
  AssertEquals(Ord(ttCommand), Ord(Tok.Kind));
  AssertEquals(Ord(cmdBreak), Ord(Tok.CmdId));
end;

procedure TTestLexer.TestCommandCenterStripsPrefix;
var
  Tok: TToken;
begin
  Tok := LexOne('.ce  Hello' + Chr(10));
  AssertEquals(Ord(ttCommand), Ord(Tok.Kind));
  AssertEquals(Ord(cmdCenter), Ord(Tok.CmdId));
  AssertEquals('Hello' + Chr(10), Tok.Text);
end;

procedure TTestLexer.TestCommandComment;
var
  Tok: TToken;
begin
  Tok := LexOne('.* a comment' + Chr(10));
  AssertEquals(Ord(ttCommand), Ord(Tok.Kind));
  AssertEquals(Ord(cmdComment), Ord(Tok.CmdId));
  AssertEquals(' a comment' + Chr(10), Tok.Text);
end;

procedure TTestLexer.TestCommandImbed;
var
  Tok: TToken;
begin
  Tok := LexOne('.im  pic.bmp' + Chr(10));
  AssertEquals(Ord(cmdImbed), Ord(Tok.CmdId));
  AssertEquals('pic.bmp', Tok.Text);
end;

procedure TTestLexer.TestDotNotAtColumnOneIsPunctuation;
begin
  NextTokens('a .', [ttWord, ttWhitespace, ttPunctuation], ['a', ' ', '.']);
end;

procedure TTestLexer.TestEntity;
var
  Tok: TToken;
begin
  Tok := LexOne('&copy.');
  AssertEquals(Ord(ttEntity), Ord(Tok.Kind));
  AssertEquals('&copy.', Tok.Text);
end;

procedure TTestLexer.TestMalformedEntity;
begin
  AssertEquals(Ord(ttErrorEntity), Ord(LexOne('&copy!').Kind));
end;

procedure TTestLexer.TestErrorTagInsideTag;
var
  L: TLexer;
begin
  L := TLexer.Create(TStringInput.Create(':h1 foo:bar.'));
  AssertEquals(Ord(ttTag), Ord(L.NextToken().Kind));
  AssertEquals(Ord(ttErrorTag), Ord(L.NextToken().Kind));
end;

procedure TTestLexer.TestEndOfInput;
begin
  AssertEquals(Ord(ttEnd), Ord(LexOne('').Kind));
end;

procedure TTestLexer.TestLineAndColumnTracking;
var
  L: TLexer;
  Tok: TToken;
begin
  L := TLexer.Create(TStringInput.Create('ab' + Chr(10) + 'cd'));
  Tok := L.NextToken();
  AssertEquals(1, Tok.Line);
  AssertEquals(1, Tok.Col);
  Tok := L.NextToken(); // newline whitespace
  Tok := L.NextToken(); // 'cd'
  AssertEquals(2, Tok.Line);
  AssertEquals(1, Tok.Col);
end;

procedure TTestLexer.TestAllKnownTagsResolve;
var
  Id: TTagId;
begin
  for Id := Low(TTagId) to Pred(High(TTagId)) do
    AssertEquals(Ord(Id), Ord(LookupTagId(TTagId.NameOf(Id))));
  AssertEquals(Ord(utBadTag), Ord(LookupTagId(':nosuchtag')));
  AssertEquals(Ord(utBadTag), Ord(LookupTagId(':H1'))); // case-sensitive
end;

end.
