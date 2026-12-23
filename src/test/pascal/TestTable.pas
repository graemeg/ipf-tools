unit TestTable;

interface

uses
  SysUtils, blaise.testing, document, elements, cell;

type
  TTestTable = class(TTestCase)
  private
    function ParseBuilt(const ASource: string): TDocument;
    function CellByte(const ACell: TCell; AIndex: Int): Int;
    function CountByte(const ACell: TCell; AValue: Int): Int;
  published
    procedure TestTableParsesRowsAndCols;
    procedure TestTableEncodesMonospacedBounds;
    procedure TestTableCellWrapsToTwoLines;
    procedure TestTableNoFrameNoRulesHasNoBorders;
  end;

implementation

function TTestTable.ParseBuilt(const ASource: string): TDocument;
begin
  Result := TDocument.Create();
  Result.ParseString(ASource);
  Result.Build();
end;

function TTestTable.CellByte(const ACell: TCell; AIndex: Int): Int;
begin
  Result := OrdAt(ACell.EncodedText, AIndex);
end;

function TTestTable.CountByte(const ACell: TCell; AValue: Int): Int;
var
  I: Int;
begin
  Result := 0;
  for I := 0 to ACell.TextCount() - 1 do
    if CellByte(ACell, I) = AValue then
      Inc(Result);
end;

procedure TTestTable.TestTableParsesRowsAndCols;
var
  D: TDocument;
  Table: TTable;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1. Heading' + #10 +
    ':table cols="5 5".' + #10 +
    ':row.' + #10 +
    ':c. One' + #10 +
    ':c. Two' + #10 +
    ':row.' + #10 +
    ':c. Three' + #10 +
    ':c. Four' + #10 +
    ':etable.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Table := D.PageAt(0).Head.ChildAt(0) as TTable;
  AssertTrue(Table is TTable);
  AssertEquals(2, Table.RowCount());
  AssertEquals(2, Table.RowAt(0).ColumnCount());
  AssertEquals(2, Table.RowAt(1).ColumnCount());
end;

procedure TTestTable.TestTableEncodesMonospacedBounds;
var
  D: TDocument;
  C: TCell;
  N: Int;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1. Heading' + #10 +
    ':table cols="4 4".' + #10 +
    ':row.' + #10 +
    ':c. Aa' + #10 +
    ':c. Bb' + #10 +
    ':etable.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  N := C.TextCount();
  // Table::buildText: ESC 02 0B (begin monospaced)
  AssertEquals($FF, CellByte(C, 0));
  AssertEquals(2, CellByte(C, 1));
  AssertEquals($0B, CellByte(C, 2));
  // ETable::buildText: ESC 02 0C (end monospaced)
  AssertEquals($FF, CellByte(C, N - 3));
  AssertEquals(2, CellByte(C, N - 2));
  AssertEquals($0C, CellByte(C, N - 1));
end;

procedure TTestTable.TestTableCellWrapsToTwoLines;
var
  D: TDocument;
  C: TCell;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1. Heading' + #10 +
    ':table cols="3 3".' + #10 +
    ':row.' + #10 +
    ':c. ab cd' + #10 +
    ':c. xy' + #10 +
    ':etable.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  // One row, but the first cell wraps to two physical lines.
  // LINE_BREAK ($FD) appears once per physical line plus once
  // for the top and bottom borders: 2 lines + 2 borders = 4.
  AssertEquals(4, CountByte(C, $FD));
end;

procedure TTestTable.TestTableNoFrameNoRulesHasNoBorders;
var
  D: TDocument;
  C: TCell;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1. Heading' + #10 +
    ':table cols="4 4" rules=none frame=none.' + #10 +
    ':row.' + #10 +
    ':c. Aa' + #10 +
    ':c. Bb' + #10 +
    ':etable.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  // No border/rule text, but Table::tbBorder and rowRule still
  // emit a LINE_BREAK each (top, row, bottom).
  AssertEquals(3, CountByte(C, $FD));
end;

end.
