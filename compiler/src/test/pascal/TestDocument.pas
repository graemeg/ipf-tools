unit TestDocument;

interface

uses
  SysUtils, blaise.testing, document, elements, gdict;

type
  TTestDocument = class(TTestCase)
  private
    function ParseDoc(const ASource: string): TDocument;
    function HasError(const D: TDocument; const APrefix: string): Boolean;
    function RepeatChar(const ACh: string; ACount: Int): string;
  published
    procedure TestMinimalDocument;
    procedure TestTitleAttributeErrors;
    procedure TestTitleFlagErrors;
    procedure TestTitlePreservesSpacing;
    procedure TestTitleTooLongErrors;
    procedure TestHnAttributes;
    procedure TestInlineFormatting;
    procedure TestUnorderedList;
    procedure TestFootnotePage;
    procedure TestNameitExpansion;
    procedure TestUnknownTagRecordsError;
    procedure TestMissingUserdocRaises;
    procedure TestNestedHeadingCreatesPages;
    procedure TestTitleHeader;
  end;

implementation

function TTestDocument.ParseDoc(const ASource: string): TDocument;
begin
  Result := TDocument.Create();
  Result.ParseString(ASource);
end;

function TTestDocument.HasError(const D: TDocument;
  const APrefix: string): Boolean;
var
  I: Int;
begin
  Result := False;
  for I := 0 to D.ErrorCount() - 1 do
    if Pos(APrefix, D.ErrorAt(I)) >= 0 then
      Result := True;
end;

function TTestDocument.RepeatChar(const ACh: string; ACount: Int): string;
var
  I: Int;
begin
  Result := '';
  for I := 1 to ACount do
    Result := Result + ACh;
end;

procedure TTestDocument.TestMinimalDocument;
var
  D: TDocument;
  Hn: THn;
begin
  D := ParseDoc(':userdoc.' + #10 +
    ':title.My Title' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. Hello world.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(1, D.PageCount());
  AssertEquals(0, D.ErrorCount());
  Hn := D.PageAt(0).Head as THn;
  AssertEquals(1, Hn.Level());
  AssertEquals('Heading', Hn.TitleText());
  AssertTrue(D.Dict().FindWord('Hello') <> nil);
  AssertTrue(D.Dict().FindWord('world') <> nil);
end;

procedure TTestDocument.TestTitleAttributeErrors;
var
  D: TDocument;
begin
  // Title::parse reports attributes/flags before the tag end.
  D := ParseDoc(':userdoc.' + #10 +
    ':title foo=bar. My Title' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(HasError(D, 'Warning 103: '));
end;

procedure TTestDocument.TestTitleFlagErrors;
var
  D: TDocument;
begin
  D := ParseDoc(':userdoc.' + #10 +
    ':title bogus. My Title' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(HasError(D, 'Warning 103: '));
end;

procedure TTestDocument.TestTitlePreservesSpacing;
var
  D: TDocument;
begin
  // Title text is collected verbatim on the tag's line.
  D := ParseDoc(':userdoc.' + #10 +
    ':title. My  Title' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(' My  Title', D.Title());
end;

procedure TTestDocument.TestTitleTooLongErrors;
var
  D: TDocument;
begin
  // TITLE_SIZE is 48: an encoded title over 47 bytes is
  // ERR2_TEXTTOOLONG (206), reported at Build.
  D := ParseDoc(':userdoc.' + #10 +
    ':title.' + RepeatChar('a', 48) + #10 +
    ':h1 res=1. Heading' + #10 +
    ':euserdoc.' + #10);
  D.Build();
  AssertTrue(HasError(D, 'Warning 206: '));
end;

procedure TTestDocument.TestHnAttributes;
var
  D: TDocument;
  Hn: THn;
begin
  D := ParseDoc(':userdoc.' + #10 +
    ':h1 res=10 id=start global. Heading' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(1, D.PageCount());
  Hn := D.PageAt(0).Head as THn;
  AssertEquals(10, Int(Hn.Res()));
  AssertEquals('START', Hn.Id());
  AssertTrue(Hn.IsGlobal());
  AssertTrue(D.Dict().FindWord('START') <> nil);
end;

procedure TTestDocument.TestInlineFormatting;
var
  D: TDocument;
  Hn: THn;
  P: TP;
begin
  D := ParseDoc(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. a :hp1. bold :ehp1. text' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Hn := D.PageAt(0).Head as THn;
  AssertTrue(Hn.ChildAt(0) is TP);
  P := Hn.ChildAt(0) as TP;
  AssertEquals(5, P.ChildCount());
  AssertTrue(P.ChildAt(0) is TTextWord);
  AssertTrue(P.ChildAt(1) is THpn);
  AssertEquals(1, (P.ChildAt(1) as THpn).Level());
  AssertTrue(P.ChildAt(2) is TTextWord);
  AssertTrue(P.ChildAt(3) is TEHpn);
  AssertTrue(P.ChildAt(4) is TTextWord);
end;

procedure TTestDocument.TestUnorderedList;
var
  D: TDocument;
  Hn: THn;
  Ul: TUl;
begin
  D := ParseDoc(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':ul.' + #10 +
    ':li. one' + #10 +
    ':li. two' + #10 +
    ':eul.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Hn := D.PageAt(0).Head as THn;
  AssertTrue(Hn.ChildAt(0) is TUl);
  Ul := Hn.ChildAt(0) as TUl;
  AssertEquals(2, Ul.ChildCount());
  AssertTrue(Ul.ChildAt(0) is TUlLi);
  AssertTrue(Ul.ChildAt(1) is TUlLi);
end;

procedure TTestDocument.TestFootnotePage;
var
  D: TDocument;
  Fn: TFn;
begin
  D := ParseDoc(':userdoc.' + #10 +
    ':fn id=note. Some footnote' + #10 +
    ':efn.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(1, D.PageCount());
  Fn := D.PageAt(0).Head as TFn;
  AssertEquals('NOTE', Fn.Id());
  AssertTrue(D.Dict().FindWord('NOTE') <> nil);
end;

procedure TTestDocument.TestNameitExpansion;
var
  D: TDocument;
begin
  D := ParseDoc('.nameit symbol=FOO text=Bar.' + #10 +
    ':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. &FOO. more' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertTrue(D.Dict().FindWord('Bar') <> nil);
end;

procedure TTestDocument.TestUnknownTagRecordsError;
var
  D: TDocument;
begin
  D := ParseDoc(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':bogus. text' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
  AssertEquals(1, D.PageCount());
end;

procedure TTestDocument.TestMissingUserdocRaises;
var
  D: TDocument;
  Raised: Boolean;
begin
  D := TDocument.Create();
  Raised := False;
  try
    D.ParseString(':h1 res=2. Heading' + #10 + ':euserdoc.' + #10);
  except
    on E: Exception do
      Raised := True;
  end;
  AssertTrue(Raised);
end;

procedure TTestDocument.TestNestedHeadingCreatesPages;
var
  D: TDocument;
begin
  D := ParseDoc(':userdoc.' + #10 +
    ':h1 res=1. Top' + #10 +
    ':h2 res=2. Sub' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(2, D.PageCount());
  AssertEquals(1, (D.PageAt(0).Head as THn).Level());
  AssertEquals(2, (D.PageAt(1).Head as THn).Level());
end;

procedure TTestDocument.TestTitleHeader;
var
  D: TDocument;
begin
  D := ParseDoc(':userdoc.' + #10 +
    ':title.Doc Title' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':euserdoc.' + #10);
  AssertEquals('Doc Title', D.Title());
end;

end.
