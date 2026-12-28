unit TestDl;

interface

uses
  SysUtils, blaise.testing, document, elements, cell;

type
  TTestDl = class(TTestCase)
  private
    function ParseBuilt(const ASource: string): TDocument;
    function CellByte(const ACell: TCell; AIndex: Int): Int;
  published
    procedure TestDlParsesTermAndDescription;
    procedure TestDlEncodesTermAndDescription;
    procedure TestDlBreakAllUsesLineBreak;
    procedure TestDlTsizeSetsDescriptionMargin;
    procedure TestDlCompactUsesLineBreakForTerm;
    procedure TestDlDdWithoutDtErrors;
    procedure TestParmlInDlParses;
    procedure TestTopLevelDlEndsWithLineBreak;
    procedure TestDtDroppedWhenDdhdMissing;
    procedure TestDlPChildParses;
    procedure TestDlUnknownTagReturnsToParent;
  end;

implementation

function TTestDl.ParseBuilt(const ASource: string): TDocument;
begin
  Result := TDocument.Create();
  Result.ParseString(ASource);
  Result.Build();
end;

function TTestDl.CellByte(const ACell: TCell; AIndex: Int): Int;
begin
  Result := OrdAt(ACell.EncodedText, AIndex);
end;

procedure TTestDl.TestDlParsesTermAndDescription;
var
  D: TDocument;
  Dl: TElement;
  Dt: TElement;
  Dd: TElement;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':dl.' + #10 +
    ':dt. term :dd. description' + #10 +
    ':edl.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertEquals(1, D.PageCount());
  Dl := D.PageAt(0).Head.ChildAt(0);
  AssertTrue(Dl is TDl);
  AssertEquals(1, Dl.ChildCount());
  Dt := Dl.ChildAt(0);
  AssertTrue(Dt is TDt);
  AssertEquals(2, Dt.ChildCount());
  AssertTrue(Dt.ChildAt(0) is TTextWord);
  Dd := Dt.ChildAt(1);
  AssertTrue(Dd is TDd);
  AssertEquals(1, Dd.ChildCount());
  AssertTrue(Dd.ChildAt(0) is TTextWord);
end;

procedure TTestDl.TestDlEncodesTermAndDescription;
var
  D: TDocument;
  C: TCell;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':dl.' + #10 +
    ':dt. term :dd. description' + #10 +
    ':edl.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  // Dt: ESC 03 02 01, END_PARAGRAPH, word. Dd: ESC 03 02 11,
  // word. :edl restores margin 1.
  // :edl restores margin 1, then a trailing BrCmd (top level).
  AssertEquals(18, C.TextCount());
  AssertEquals($FF, CellByte(C, 0));
  AssertEquals(3, CellByte(C, 1));
  AssertEquals(2, CellByte(C, 2));
  AssertEquals(1, CellByte(C, 3));
  AssertEquals($FA, CellByte(C, 4));
  AssertEquals($FF, CellByte(C, 7));
  AssertEquals(3, CellByte(C, 8));
  AssertEquals(2, CellByte(C, 9));
  AssertEquals(11, CellByte(C, 10));
  AssertEquals($FF, CellByte(C, 13));
  AssertEquals(3, CellByte(C, 14));
  AssertEquals(2, CellByte(C, 15));
  AssertEquals(1, CellByte(C, 16));
  AssertEquals(CellLineBreak, CellByte(C, 17));
end;

procedure TTestDl.TestDlBreakAllUsesLineBreak;
var
  D: TDocument;
  C: TCell;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':dl break=all.' + #10 +
    ':dt. term :dd. description' + #10 +
    ':edl.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  // Trailing BrCmd after :edl (top level).
  AssertEquals(19, C.TextCount());
  AssertEquals($FD, CellByte(C, 11));
end;

procedure TTestDl.TestDlTsizeSetsDescriptionMargin;
var
  D: TDocument;
  C: TCell;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':dl tsize=4.' + #10 +
    ':dt. term :dd. description' + #10 +
    ':edl.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  AssertEquals(5, CellByte(C, 10));
end;

procedure TTestDl.TestDlCompactUsesLineBreakForTerm;
var
  D: TDocument;
  C: TCell;
begin
  // The first :dt keeps its paragraph break; later ones are
  // compact. Byte 4 is the first term's break, byte 17 the
  // second term's.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':dl compact.' + #10 +
    ':dt. term :dd. description' + #10 +
    ':dt. term2 :dd. description2' + #10 +
    ':edl.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  AssertEquals($FA, CellByte(C, 4));
  AssertEquals($FD, CellByte(C, 17));
end;

procedure TTestDl.TestParmlInDlParses;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':dl.' + #10 +
    ':parml.' + #10 +
    ':pt. item' + #10 +
    ':eparml.' + #10 +
    ':edl.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
end;

procedure TTestDl.TestDlDdWithoutDtErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':dl.' + #10 +
    ':dd. orphan' + #10 +
    ':edl.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
end;

procedure TTestDl.TestTopLevelDlEndsWithLineBreak;
var
  D: TDocument;
  C: TCell;
begin
  // A nested :dl does not get the trailing break; only the
  // top-level one does, so the cell ends with exactly one.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':dl.' + #10 +
    ':dt. term :dd. description' + #10 +
    ':edl.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  AssertEquals(CellLineBreak, CellByte(C, C.TextCount() - 1));
end;

procedure TTestDl.TestDtDroppedWhenDdhdMissing;
var
  D: TDocument;
  Dl: TElement;
begin
  // :dthd without :ddhd: C++ records DLHEADMATCH and drops the
  // :dt (and the following :dd), keeping only the header.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':dl.' + #10 +
    ':dthd. Header' + #10 +
    ':dt. term :dd. description' + #10 +
    ':edl.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
  Dl := D.PageAt(0).Head.ChildAt(0);
  AssertTrue(Dl is TDl);
  // Only the header survives as a structured child; the dropped
  // :dt's bare word and the stray :dd's word land as inline
  // children of the :dl, as in the C++.
  AssertEquals(3, Dl.ChildCount());
  AssertTrue(Dl.ChildAt(0) is TDtHd);
  AssertTrue(not (Dl.ChildAt(1) is TDt));
end;

procedure TTestDl.TestDlPChildParses;
var
  D: TDocument;
  Dl: TElement;
begin
  // :p inside :dl is a parseBlock child in the C++, not an error.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':dl.' + #10 +
    ':p. Intro.' + #10 +
    ':dt. term :dd. description' + #10 +
    ':edl.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Dl := D.PageAt(0).Head.ChildAt(0);
  AssertTrue(Dl is TDl);
  AssertEquals(2, Dl.ChildCount());
  AssertTrue(Dl.ChildAt(0) is TP);
  AssertTrue(Dl.ChildAt(1) is TDt);
end;

procedure TTestDl.TestDlUnknownTagReturnsToParent;
var
  D: TDocument;
  I: Int;
  HasNoEndList: Boolean;
begin
  // :pt inside :dl: C++ Dl::parse reports ERR1_NOENDLIST and
  // returns the token unconsumed; the heading then reports the
  // orphan :pt as a tag-context error.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':dl.' + #10 +
    ':pt. Orphan term' + #10 +
    ':edl.' + #10 +
    ':euserdoc.' + #10);
  HasNoEndList := False;
  for I := 0 to D.ErrorCount() - 1 do
    if Pos('end the list is missing', D.ErrorAt(I)) >= 0 then
      HasNoEndList := True;
  AssertTrue(HasNoEndList);
  AssertTrue(D.ErrorCount() >= 2);
end;

end.
