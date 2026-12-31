unit TestTable;

interface

uses
  SysUtils, Generics.Collections, blaise.testing, Streams, document, elements, cell;

type
  TTestTable = class(TTestCase)
  private
    function ParseBuilt(const ASource: string): TDocument;
    // Parses after loading an entity file defining distinct
    // glyphs for the box-drawing entities (see BorderEntities).
    function ParseBuiltWithEntities(const ASource: string): TDocument;
    function CellByte(const ACell: TCell; AIndex: Int): Int;
    function CountByte(const ACell: TCell; AValue: Int): Int;
    // Text of the first TTextWord in ARowData that is not all
    // blanks (whitespace/padding words are stored as TTextWord).
    function FirstWordText(const ARowData: TList<TElement>): string;
    function WordText(const AElement: TElement): string;
  published
    procedure TestTableParsesRowsAndCols;
    procedure TestTableEncodesMonospacedBounds;
    procedure TestTableCellWrapsToTwoLines;
    procedure TestTableNoFrameNoRulesHasNoBorders;
    procedure TestTableCellNameitExpansion;
    procedure TestTableCellNameitInCompound;
    procedure TestTableTopAndBottomBordersUseRuleChars;
    procedure TestTableRowRuleUsesRuleChars;
    procedure TestTableVertOnlyBorderFillsWithSpaces;
    procedure TestTableColsDoubleSpaceAddsZeroWidthColumn;
    procedure TestTableColsNonNumericSegmentIsZeroWidth;
    procedure TestTableBadTagSkipsAttributes;
    procedure TestTableBreakCommand;
    procedure TestTableCellBreakCommand;
    procedure TestTableCellCenterCommand;
    procedure TestTableCellImbed;
    procedure TestTableCellPunctEntityNotCompounded;
  end;

implementation

// Entity file with one distinct ASCII glyph per box entity, so
// border children can be told apart by their Text.
const
  BorderEntities =
    '-&bxh.' + #10 +
    '1&bxul.' + #10 +
    '2&bxur.' + #10 +
    '3&bxll.' + #10 +
    '4&bxlr.' + #10 +
    '5&bxde.' + #10 +
    '6&bxas.' + #10 +
    '7&bxlj.' + #10 +
    '8&bxrj.' + #10 +
    '9&bxcr.' + #10 +
    '|&bxv.' + #10;

procedure WriteTempFile(const APath, AContent: string);
var
  FileOut: TFileOutputStream;
begin
  FileOut := TFileOutputStream.Create(APath, fmCreate);
  try
    FileOut.Write(Pointer(AContent), Length(AContent));
    FileOut.Flush();
  finally
    FileOut.Free();
  end;
end;

function TTestTable.ParseBuilt(const ASource: string): TDocument;
begin
  Result := TDocument.Create();
  Result.ParseString(ASource);
  Result.Build();
end;

function TTestTable.ParseBuiltWithEntities(const ASource: string): TDocument;
begin
  WriteTempFile('infwright-test-entities.txt', BorderEntities +
    '[&lsqb.' + #10);
  Result := TDocument.Create();
  Result.NlsTable().LoadEntityFile('infwright-test-entities.txt');
  Result.ParseString(ASource);
  Result.Build();
  DeleteFile('infwright-test-entities.txt');
end;

function TTestTable.WordText(const AElement: TElement): string;
begin
  AssertTrue(AElement is TTextWord);
  Result := (AElement as TTextWord).Text;
end;

function TTestTable.CellByte(const ACell: TCell; AIndex: Int): Int;
begin
  Result := OrdAt(ACell.EncodedText, AIndex);
end;

function TTestTable.FirstWordText(const ARowData: TList<TElement>): string;
var
  I: Int;
  T: string;
begin
  Result := '';
  for I := 0 to ARowData.Count - 1 do
    if ARowData.Items[I] is TTextWord then
    begin
      T := (ARowData.Items[I] as TTextWord).Text;
      if Trim(T) <> '' then
        Exit(T);
    end;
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
    ':h1 res=1. Heading' + #10 +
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
    ':h1 res=1. Heading' + #10 +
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
    ':h1 res=1. Heading' + #10 +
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

procedure TTestTable.TestTableCellNameitExpansion;
var
  D: TDocument;
  Table: TTable;
  Col: TTableCol;
  RowData: TList<TElement>;
begin
  D := ParseBuilt('.nameit symbol=WORD text=Hello.' + #10 +
    ':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':table cols="10 10".' + #10 +
    ':row.' + #10 +
    ':c. &WORD.' + #10 +
    ':c. Plain' + #10 +
    ':etable.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Table := D.PageAt(0).Head.ChildAt(0) as TTable;
  Col := Table.RowAt(0).ColumnAt(0);
  RowData := Col.RowData(0);
  // RowData also holds whitespace, punctuation and padding words;
  // the first non-blank word is the expansion.
  AssertEquals('Hello', FirstWordText(RowData));
end;

procedure TTestTable.TestTableCellNameitInCompound;
var
  D: TDocument;
  Table: TTable;
  Col: TTableCol;
  RowData: TList<TElement>;
begin
  D := ParseBuilt('.nameit symbol=WORD text=Hello.' + #10 +
    ':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':table cols="12 12".' + #10 +
    ':row.' + #10 +
    ':c. pre&WORD.' + #10 +
    ':c. Plain' + #10 +
    ':etable.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Table := D.PageAt(0).Head.ChildAt(0) as TTable;
  Col := Table.RowAt(0).ColumnAt(0);
  RowData := Col.RowData(0);
  AssertEquals('preHello', FirstWordText(RowData));
end;

procedure TTestTable.TestTableNoFrameNoRulesHasNoBorders;
var
  D: TDocument;
  C: TCell;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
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

procedure TTestTable.TestTableTopAndBottomBordersUseRuleChars;
var
  D: TDocument;
  Table: TTable;
begin
  D := ParseBuiltWithEntities(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':table cols="3 2".' + #10 +
    ':row.' + #10 +
    ':c. Aa' + #10 +
    ':c. Bb' + #10 +
    ':etable.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Table := D.PageAt(0).Head.ChildAt(0) as TTable;
  // Top border: corner, &bxh. fill per column, &bxde. separator,
  // fill, corner.
  AssertEquals('1', WordText(Table.ChildAt(0)));
  AssertEquals('---', WordText(Table.ChildAt(1)));
  AssertEquals('5', WordText(Table.ChildAt(2)));
  AssertEquals('--', WordText(Table.ChildAt(3)));
  AssertEquals('2', WordText(Table.ChildAt(4)));
  // Bottom border follows the row: &bxll., fill, &bxas., fill,
  // &bxlr.
  AssertEquals('3', WordText(Table.ChildAt(7)));
  AssertEquals('---', WordText(Table.ChildAt(8)));
  AssertEquals('6', WordText(Table.ChildAt(9)));
  AssertEquals('--', WordText(Table.ChildAt(10)));
  AssertEquals('4', WordText(Table.ChildAt(11)));
end;

procedure TTestTable.TestTableRowRuleUsesRuleChars;
var
  D: TDocument;
  Table: TTable;
begin
  D := ParseBuiltWithEntities(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':table cols="3 2".' + #10 +
    ':row.' + #10 +
    ':c. Aa' + #10 +
    ':c. Bb' + #10 +
    ':row.' + #10 +
    ':c. Cc' + #10 +
    ':c. Dd' + #10 +
    ':etable.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Table := D.PageAt(0).Head.ChildAt(0) as TTable;
  // Row rule between the two rows: &bxlj., &bxh. fill, &bxcr.,
  // fill, &bxrj.
  AssertEquals('7', WordText(Table.ChildAt(7)));
  AssertEquals('---', WordText(Table.ChildAt(8)));
  AssertEquals('9', WordText(Table.ChildAt(9)));
  AssertEquals('--', WordText(Table.ChildAt(10)));
  AssertEquals('8', WordText(Table.ChildAt(11)));
end;

procedure TTestTable.TestTableVertOnlyBorderFillsWithSpaces;
var
  D: TDocument;
  Table: TTable;
begin
  D := ParseBuiltWithEntities(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':table cols="2 2" rules=vert frame=none.' + #10 +
    ':row.' + #10 +
    ':c. Aa' + #10 +
    ':c. Bb' + #10 +
    ':etable.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Table := D.PageAt(0).Head.ChildAt(0) as TTable;
  // No frame: blank edges, space-filled columns, &bxv. separator,
  // and no right edge.
  AssertEquals(' ', WordText(Table.ChildAt(0)));
  AssertEquals('  ', WordText(Table.ChildAt(1)));
  AssertEquals('|', WordText(Table.ChildAt(2)));
  AssertEquals('  ', WordText(Table.ChildAt(3)));
  AssertTrue(Table.ChildAt(4) is TBrCmd);
end;

procedure TTestTable.TestTableColsDoubleSpaceAddsZeroWidthColumn;
var
  D: TDocument;
  Table: TTable;
begin
  // C++ splits cols on ' ' and wcstoul's every segment, so a
  // double space adds a 0-width column (and the short row then
  // reports a missing cell).
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':table cols="3  2".' + #10 +
    ':row.' + #10 +
    ':c. Aa' + #10 +
    ':c. Bb' + #10 +
    ':etable.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
  Table := D.PageAt(0).Head.ChildAt(0) as TTable;
  AssertEquals(3, Table.RowAt(0).ColumnCount());
end;

procedure TTestTable.TestTableColsNonNumericSegmentIsZeroWidth;
var
  D: TDocument;
  Table: TTable;
begin
  // wcstoul('abc') is 0 (no cols error in the C++), but the
  // 0-width column then rejects its cell text as too wide.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':table cols="3 abc 2".' + #10 +
    ':row.' + #10 +
    ':c. Aa' + #10 +
    ':c. Bb' + #10 +
    ':c. Cc' + #10 +
    ':etable.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
  Table := D.PageAt(0).Head.ChildAt(0) as TTable;
  AssertEquals(3, Table.RowAt(0).ColumnCount());
end;

procedure TTestTable.TestTableBadTagSkipsAttributes;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':table cols="4 4".' + #10 +
    ':bogus attr=1 other=2.' + #10 +
    ':row.' + #10 +
    ':c. Aa' + #10 +
    ':c. Bb' + #10 +
    ':etable.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(1, D.ErrorCount());
end;

procedure TTestTable.TestTableBreakCommand;
var
  D: TDocument;
  Table: TTable;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':table cols="4 4".' + #10 +
    '.br' + #10 +
    ':row.' + #10 +
    ':c. Aa' + #10 +
    ':c. Bb' + #10 +
    ':etable.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Table := D.PageAt(0).Head.ChildAt(0) as TTable;
  // The .br becomes a BrCmd child of the table, after the top
  // border and before the first row.
  AssertTrue(Table.ChildAt(6) is TBrCmd);
end;

procedure TTestTable.TestTableCellBreakCommand;
var
  D: TDocument;
  Table: TTable;
  Col: TTableCol;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':table cols="4 4".' + #10 +
    ':row.' + #10 +
    ':c. Aa' + #10 +
    '.br' + #10 +
    ':c. Bb' + #10 +
    ':etable.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Table := D.PageAt(0).Head.ChildAt(0) as TTable;
  Col := Table.RowAt(0).ColumnAt(0);
  AssertTrue(Col.ChildCount() >= 1);
  AssertTrue(Col.ChildAt(0) is TBrCmd);
end;

procedure TTestTable.TestTableCellCenterCommand;
var
  D: TDocument;
  Table: TTable;
  Col: TTableCol;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':table cols="8 4".' + #10 +
    ':row.' + #10 +
    ':c.' + #10 +
    '.ce centered' + #10 +
    ':c. Bb' + #10 +
    ':etable.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Table := D.PageAt(0).Head.ChildAt(0) as TTable;
  Col := Table.RowAt(0).ColumnAt(0);
  AssertTrue(Col.ChildCount() >= 1);
  AssertTrue(Col.ChildAt(0) is TCeCmd);
end;

procedure TTestTable.TestTableCellImbed;
var
  D: TDocument;
  Table: TTable;
  Col: TTableCol;
begin
  WriteTempFile('infwright-test-imbed.ipf', 'Imbedded');
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':table cols="10 4".' + #10 +
    ':row.' + #10 +
    ':c.' + #10 +
    '.im infwright-test-imbed.ipf' + #10 +
    ':c. Bb' + #10 +
    ':etable.' + #10 +
    ':euserdoc.' + #10);
  DeleteFile('infwright-test-imbed.ipf');
  AssertEquals(0, D.ErrorCount());
  Table := D.PageAt(0).Head.ChildAt(0) as TTable;
  Col := Table.RowAt(0).ColumnAt(0);
  AssertEquals('Imbedded', FirstWordText(Col.RowData(0)));
end;

procedure TTestTable.TestTableCellPunctEntityNotCompounded;
var
  D: TDocument;
  Table: TTable;
  Col: TTableCol;
begin
  D := ParseBuiltWithEntities(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':table cols="10 4".' + #10 +
    ':row.' + #10 +
    ':c. &lsqb.foo' + #10 +
    ':c. Bb' + #10 +
    ':etable.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Table := D.PageAt(0).Head.ChildAt(0) as TTable;
  Col := Table.RowAt(0).ColumnAt(0);
  // The punct entity stands alone; 'foo' is a separate word.
  AssertEquals('[', FirstWordText(Col.RowData(0)));
end;

end.
