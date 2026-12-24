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
    ':h1. Heading' + #10 +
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
    ':h1. Heading' + #10 +
    ':dl.' + #10 +
    ':dt. term :dd. description' + #10 +
    ':edl.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  // Dt: ESC 03 02 01, END_PARAGRAPH, word. Dd: ESC 03 02 11,
  // word. :edl restores margin 1.
  AssertEquals(17, C.TextCount());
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
end;

procedure TTestDl.TestDlBreakAllUsesLineBreak;
var
  D: TDocument;
  C: TCell;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1. Heading' + #10 +
    ':dl break=all.' + #10 +
    ':dt. term :dd. description' + #10 +
    ':edl.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  AssertEquals(18, C.TextCount());
  AssertEquals($FD, CellByte(C, 11));
end;

procedure TTestDl.TestDlTsizeSetsDescriptionMargin;
var
  D: TDocument;
  C: TCell;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1. Heading' + #10 +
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
    ':h1. Heading' + #10 +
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
    ':h1. Heading' + #10 +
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
    ':h1. Heading' + #10 +
    ':dl.' + #10 +
    ':dd. orphan' + #10 +
    ':edl.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
end;

end.
