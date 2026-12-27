unit TestDlHdDdf;

interface

uses
  SysUtils, blaise.testing, document, elements, cell;

type
  TTestDlHdDdf = class(TTestCase)
  private
    function ParseBuilt(const ASource: string): TDocument;
    function CellByte(const ACell: TCell; AIndex: Int): Int;
  published
    procedure TestDlParsesDthdDdhd;
    procedure TestDthdDdhdEncoding;
    procedure TestDdhdWithoutDthdErrors;
    procedure TestDdfEncodesRes;
  end;

implementation

function TTestDlHdDdf.ParseBuilt(const ASource: string): TDocument;
begin
  Result := TDocument.Create();
  Result.ParseString(ASource);
  Result.Build();
end;

function TTestDlHdDdf.CellByte(const ACell: TCell; AIndex: Int): Int;
begin
  Result := OrdAt(ACell.EncodedText, AIndex);
end;

procedure TTestDlHdDdf.TestDlParsesDthdDdhd;
var
  D: TDocument;
  Dl: TDl;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':dl.' + #10 +
    ':dthd. Term' + #10 +
    ':ddhd. Definition' + #10 +
    ':dt. One' + #10 +
    ':dd. First.' + #10 +
    ':edl.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Dl := D.PageAt(0).Head.ChildAt(0) as TDl;
  AssertTrue(Dl.ChildAt(0) is TDtHd);
  AssertTrue(Dl.ChildAt(1) is TDdHd);
  AssertTrue(Dl.ChildAt(2) is TDt);
end;

procedure TTestDlHdDdf.TestDthdDdhdEncoding;
var
  D: TDocument;
  C: TCell;
  I: Int;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':dl tsize=3.' + #10 +
    ':dthd. Term' + #10 +
    ':ddhd. Definition' + #10 +
    ':edl.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  // DtHd: ESC 03 02 01 (Lm indent 1) then END_PARAGRAPH.
  AssertEquals(3, CellByte(C, 1));
  AssertEquals(2, CellByte(C, 2));
  AssertEquals(1, CellByte(C, 3));
  AssertEquals($FA, CellByte(C, 4));
  // DdHd: ESC 03 02 (1 + max(len 6, tsize=3)) = 7; the
  // length counts the leading space and trailing newline.
  AssertEquals($FF, CellByte(C, 7));
  AssertEquals(3, CellByte(C, 8));
  AssertEquals(2, CellByte(C, 9));
  AssertEquals(7, CellByte(C, 10));
end;

procedure TTestDlHdDdf.TestDdhdWithoutDthdErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':dl.' + #10 +
    ':ddhd. Orphan' + #10 +
    ':edl.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
end;

procedure TTestDlHdDdf.TestDdfEncodesRes;
var
  D: TDocument;
  C: TCell;
  N: Int;
  I: Int;
  Found: Boolean;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=42. Heading' + #10 +
    ':p. See :ddf res=42. now.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  N := C.TextCount();
  Found := False;
  for I := 0 to N - 4 do
    if (CellByte(C, I) = $FF) and (CellByte(C, I + 1) = 4) and
       (CellByte(C, I + 2) = $20) and (CellByte(C, I + 3) = 42) then
      Found := True;
  AssertTrue(Found);
end;

end.
