unit TestP;

interface

uses
  SysUtils, blaise.testing, document, elements, cell;

type
  TTestP = class(TTestCase)
  private
    function ParseBuilt(const ASource: string): TDocument;
    function CellByte(const ACell: TCell; AIndex: Int): Int;
    function HasError(const D: TDocument; const APrefix: string): Boolean;
  published
    procedure TestPLeadsWithEndParagraph;
    procedure TestPAttributeErrors;
    procedure TestPFlagErrors;
    procedure TestLpInLiBecomesParagraph;
    procedure TestLpAttributeErrors;
    procedure TestLpInlineContentParses;
  end;

implementation

function TTestP.ParseBuilt(const ASource: string): TDocument;
begin
  Result := TDocument.Create();
  Result.ParseString(ASource);
  Result.Build();
end;

function TTestP.CellByte(const ACell: TCell; AIndex: Int): Int;
begin
  Result := OrdAt(ACell.EncodedText, AIndex);
end;

function TTestP.HasError(const D: TDocument; const APrefix: string): Boolean;
var
  I: Int;
begin
  Result := False;
  for I := 0 to D.ErrorCount() - 1 do
    if Pos(APrefix, D.ErrorAt(I)) >= 0 then
      Result := True;
end;

procedure TTestP.TestPLeadsWithEndParagraph;
var
  D: TDocument;
  C: TCell;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. text' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  AssertEquals($FA, CellByte(C, 0));
end;

procedure TTestP.TestPAttributeErrors;
var
  D: TDocument;
begin
  // P takes no attributes: base parseAttributes reports ERR1_NOATTR.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p foo=bar. text' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(HasError(D, 'Warning 104: '));
end;

procedure TTestP.TestPFlagErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p bogus. text' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(HasError(D, 'Warning 104: '));
end;

procedure TTestP.TestLpInLiBecomesParagraph;
var
  D: TDocument;
  Ol: TElement;
  Li: TElement;
  I: Int;
  FoundP: Boolean;
begin
  // OlLi::parse maps :lp to a P child (the TLp direct-child path
  // in :ol is unreachable, as in the C++).
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':ol.' + #10 +
    ':li. one' + #10 +
    ':lp. more' + #10 +
    ':eol.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Ol := nil;
  for I := 0 to D.PageAt(0).Head.ChildCount() - 1 do
    if D.PageAt(0).Head.ChildAt(I) is TOl then
      Ol := D.PageAt(0).Head.ChildAt(I);
  AssertTrue(Ol <> nil);
  AssertEquals(1, Ol.ChildCount());
  Li := Ol.ChildAt(0);
  AssertTrue(Li is TOlLi);
  FoundP := False;
  for I := 0 to Li.ChildCount() - 1 do
    if Li.ChildAt(I) is TP then
      FoundP := True;
  AssertTrue(FoundP);
end;

procedure TTestP.TestLpAttributeErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':ol.' + #10 +
    ':li. one' + #10 +
    ':lp foo=bar. more' + #10 +
    ':eol.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(HasError(D, 'Warning 104: '));
end;

procedure TTestP.TestLpInlineContentParses;
var
  D: TDocument;
  Ol: TElement;
  Li: TElement;
  I: Int;
  FoundP: Boolean;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':ol.' + #10 +
    ':li. one' + #10 +
    ':lp. more :hp1. bold :ehp1. text' + #10 +
    ':eol.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Ol := nil;
  for I := 0 to D.PageAt(0).Head.ChildCount() - 1 do
    if D.PageAt(0).Head.ChildAt(I) is TOl then
      Ol := D.PageAt(0).Head.ChildAt(I);
  AssertTrue(Ol <> nil);
  AssertEquals(1, Ol.ChildCount());
  Li := Ol.ChildAt(0);
  AssertTrue(Li is TOlLi);
  FoundP := False;
  for I := 0 to Li.ChildCount() - 1 do
    if Li.ChildAt(I) is TP then
      FoundP := True;
  AssertTrue(FoundP);
end;

end.
