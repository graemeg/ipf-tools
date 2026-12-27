unit TestHdrefFig;

interface

uses
  SysUtils, blaise.testing, document, elements, cell, outbuffer;

type
  TTestHdrefFig = class(TTestCase)
  private
    function ParseBuilt(const ASource: string): TDocument;
    function CellByte(const ACell: TCell; AIndex: Int): Int;
    function FirstWordText(const AParent: TElement): string;
    function HasError(const D: TDocument; const APrefix: string): Boolean;
  published
    procedure TestHdrefExpandsToLink;
    procedure TestHdrefEncodesLink;
    procedure TestHdrefUnknownAttributeErrors;
    procedure TestHdrefUnknownFlagErrors;
    procedure TestHdrefBadResNoParseError;
    procedure TestHdrefResZeroCreatesLink;
    procedure TestHdrefEmptyAttributesNoLink;
    procedure TestFigEncodesBeginEnd;
    procedure TestFigcapParsesInlineText;
  end;

implementation

function TTestHdrefFig.ParseBuilt(const ASource: string): TDocument;
begin
  Result := TDocument.Create();
  Result.ParseString(ASource);
  Result.Build();
end;

function TTestHdrefFig.CellByte(const ACell: TCell; AIndex: Int): Int;
begin
  Result := OrdAt(ACell.EncodedText, AIndex);
end;

function TTestHdrefFig.HasError(const D: TDocument;
  const APrefix: string): Boolean;
var
  I: Int;
begin
  Result := False;
  for I := 0 to D.ErrorCount() - 1 do
    if Pos(APrefix, D.ErrorAt(I)) >= 0 then
      Result := True;
end;

function TTestHdrefFig.FirstWordText(const AParent: TElement): string;
var
  I: Int;
begin
  Result := '';
  for I := 0 to AParent.ChildCount() - 1 do
    if AParent.ChildAt(I) is TTextWord then
    begin
      Result := (AParent.ChildAt(I) as TTextWord).Text;
      Break;
    end;
end;

procedure TTestHdrefFig.TestHdrefExpandsToLink;
var
  D: TDocument;
  P: TElement;
  Hdref: TElement;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1 id=TARGET. Target' + #10 +
    ':h1 res=2. Source' + #10 +
    ':p. See :hdref refid=TARGET. more' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  P := D.PageAt(1).Head.ChildAt(0);
  AssertTrue(P is TP);
  Hdref := P.ChildAt(1);
  AssertTrue(Hdref is THdref);
  AssertEquals(3, Hdref.ChildCount());
  AssertTrue(Hdref.ChildAt(0) is TLink);
  AssertTrue(Hdref.ChildAt(1) is TTextWord);
  AssertEquals('Reference', (Hdref.ChildAt(1) as TTextWord).Text);
  AssertTrue(Hdref.ChildAt(2) is TEndLink);
end;

procedure TTestHdrefFig.TestHdrefUnknownAttributeErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. :hdref foo=bar. text' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(HasError(D, 'Warning 103: '));
end;

procedure TTestHdrefFig.TestHdrefUnknownFlagErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. :hdref bogus. text' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(HasError(D, 'Warning 103: '));
end;

procedure TTestHdrefFig.TestHdrefBadResNoParseError;
var
  D: TDocument;
begin
  // res is passed through verbatim to the generated :link, whose
  // wcstoul yields 0 with no error.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1 id=TARGET. Target' + #10 +
    ':p. :hdref res=abc refid=TARGET. text' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
end;

procedure TTestHdrefFig.TestHdrefResZeroCreatesLink;
var
  D: TDocument;
  P: TElement;
  Hdref: TElement;
begin
  // C++ emits a :link whenever res/refid is non-empty, even res=0;
  // the link then reports ERR1_NOREFID (110) at build time.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. :hdref res=0. text' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(HasError(D, 'Warning 110: '));
  P := D.PageAt(0).Head.ChildAt(0);
  Hdref := P.ChildAt(0);
  AssertTrue(Hdref is THdref);
  AssertEquals(3, Hdref.ChildCount());
end;

procedure TTestHdrefFig.TestHdrefEmptyAttributesNoLink;
var
  D: TDocument;
  P: TElement;
  Hdref: TElement;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. :hdref res=. text' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  P := D.PageAt(0).Head.ChildAt(0);
  Hdref := P.ChildAt(0);
  AssertTrue(Hdref is THdref);
  AssertEquals(0, Hdref.ChildCount());
end;

procedure TTestHdrefFig.TestHdrefEncodesLink;
var
  D: TDocument;
  C: TCell;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1 id=TARGET. Target' + #10 +
    ':h1 res=2. Source' + #10 +
    ':p. See :hdref refid=TARGET. more' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(1);
  // FA (end paragraph), 2-byte LD word 'See', then the link escape
  // ESC 04 05 <toc word> pointing at page 0.
  AssertEquals($FA, CellByte(C, 0));
  AssertEquals($FF, CellByte(C, 3));
  AssertEquals(4, CellByte(C, 4));
  AssertEquals(5, CellByte(C, 5));
  AssertEquals(0, CellByte(C, 6));
  AssertEquals(0, CellByte(C, 7));
end;

procedure TTestHdrefFig.TestFigEncodesBeginEnd;
var
  D: TDocument;
  C: TCell;
  N: Int;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':fig.' + #10 +
    'Diagram' + #10 +
    ':efig.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  N := C.TextCount();
  // TOGGLE, ESC 03 1A 01, TOGGLE ... ESC 02 1B (Fig/EFig::buildText).
  AssertEquals($FC, CellByte(C, 0));
  AssertEquals($FF, CellByte(C, 1));
  AssertEquals(3, CellByte(C, 2));
  AssertEquals($1A, CellByte(C, 3));
  AssertEquals(1, CellByte(C, 4));
  AssertEquals($FC, CellByte(C, 5));
  AssertEquals($FF, CellByte(C, N - 3));
  AssertEquals(2, CellByte(C, N - 2));
  AssertEquals($1B, CellByte(C, N - 1));
end;

procedure TTestHdrefFig.TestFigcapParsesInlineText;
var
  D: TDocument;
  Fig: TElement;
  Cap: TElement;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':fig.' + #10 +
    ':figcap. Caption here' + #10 +
    ':efig.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Fig := D.PageAt(0).Head.ChildAt(0);
  AssertTrue(Fig is TFig);
  Cap := Fig.ChildAt(0);
  AssertTrue(Cap is TFigcap);
  // The LITERAL space after :figcap. is a TWhiteSpace child; the
  // first word child is 'Caption'.
  AssertEquals('Caption', FirstWordText(Cap));
end;

end.
