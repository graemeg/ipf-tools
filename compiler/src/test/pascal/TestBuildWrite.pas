unit TestBuildWrite;

interface

uses
  SysUtils, blaise.testing, document, elements, gdict, cell, outbuffer,
  ipfheader;

type
  TTestBuildWrite = class(TTestCase)
  private
    function ParseBuilt(const ASource: string): TDocument;
    function CellByte(const ACell: TCell; AIndex: Int): Int;
  published
    procedure TestBuildCreatesOneCell;
    procedure TestCellEncodesWordsAsLocalIndexes;
    procedure TestParagraphStartsWithEndParagraphByte;
    procedure TestHpnEncodesStyleEscape;
    procedure TestLinkEncodesTocIndex;
    procedure TestLinkUnknownResRecordsError;
    procedure TestEmptyPageCellGetsSpaceByte;
    procedure TestListItemEncodesMargin;
    procedure TestWriteHeaderAndToc;
    procedure TestWriteResAndNameMaps;
    procedure TestWriteSetsNlsHeader;
    procedure TestExternalLinkEncodesDatabase;
    procedure TestWriteSetsDbHeader;
    procedure TestWriteSearchTable;
    procedure TestWriteNoSearchTableWhenDisabled;
    procedure TestWriteDictContainsWords;
    procedure TestBuildNestedHeadingHasChildrenFlag;
    procedure TestWriteConvertsHeaderAndPageTitles;
    procedure TestWriteTruncatesLongPageTitle;
    procedure TestWriteTitleAtTocLimitFits;
    procedure TestWriteTocSizeUsesEncodedTitleLength;
    procedure TestOversizedCellRecordsLargePageError;
  end;

implementation

function TTestBuildWrite.ParseBuilt(const ASource: string): TDocument;
begin
  Result := TDocument.Create();
  Result.ParseString(ASource);
  Result.Build();
end;

function TTestBuildWrite.CellByte(const ACell: TCell; AIndex: Int): Int;
begin
  Result := OrdAt(ACell.EncodedText, AIndex);
end;

procedure TTestBuildWrite.TestBuildCreatesOneCell;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. Hello world.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertEquals(1, D.CellCount());
  AssertEquals(1, D.PageAt(0).CellCount());
  AssertEquals(1, Ord(D.PageAt(0).TocFlags()) and $0F);
  AssertEquals(0, D.PageAt(0).CellIndexAt(0));
end;

procedure TTestBuildWrite.TestCellEncodesWordsAsLocalIndexes;
var
  D: TDocument;
  C: TCell;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. Hello world.' + #10 +
    ':euserdoc.' + #10);
  C := D.CellAt(0);
  // Local dictionary holds the global indexes of 'Hello', 'world',
  // '.' (punctuation is a dict word, as in the C++ Text class).
  // Global order is sorted: '.' (0), 'Hello' (1), 'world' (2).
  AssertEquals(3, C.DictCount());
  AssertEquals(1, Int(C.LDIndex(D.Dict().FindIndex('Hello'))));
  AssertEquals(2, Int(C.LDIndex(D.Dict().FindIndex('world'))));
  AssertEquals(0, Int(C.LDIndex(D.Dict().FindIndex('.'))));
  // Encoded text: END_PARAGRAPH first (Tag::linearize adds the :p
  // before its children), then 'Hello' -> LD 1, 'world' -> LD 2,
  // '.' -> LD 0.
  AssertEquals(7, C.TextCount());
  AssertEquals($FA, CellByte(C, 0));
  AssertEquals(1, CellByte(C, 1));
  AssertEquals(0, CellByte(C, 2));
  AssertEquals(2, CellByte(C, 3));
  AssertEquals(0, CellByte(C, 4));
  AssertEquals(0, CellByte(C, 5));
  AssertEquals(0, CellByte(C, 6));
end;

procedure TTestBuildWrite.TestParagraphStartsWithEndParagraphByte;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. text' + #10 +
    ':euserdoc.' + #10);
  AssertEquals($FA, CellByte(D.CellAt(0), 0));
end;

procedure TTestBuildWrite.TestHpnEncodesStyleEscape;
var
  D: TDocument;
  C: TCell;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. a :hp1. bold :ehp1. text' + #10 +
    ':euserdoc.' + #10);
  C := D.CellAt(0);
  // END_PARAGRAPH first, then 'a' (LD 0), ESC 03 04 01 for :hp1,
  // 'bold' (LD 1), ESC 03 04 00 for :ehp1, 'text' (LD 2).
  AssertEquals(15, C.TextCount());
  AssertEquals($FA, CellByte(C, 0));
  AssertEquals($FF, CellByte(C, 3));
  AssertEquals(3, CellByte(C, 4));
  AssertEquals(4, CellByte(C, 5));
  AssertEquals(1, CellByte(C, 6));
  AssertEquals(1, CellByte(C, 7));
  AssertEquals($FF, CellByte(C, 9));
  AssertEquals(3, CellByte(C, 10));
  AssertEquals(4, CellByte(C, 11));
  AssertEquals(0, CellByte(C, 12));
  AssertEquals(2, CellByte(C, 13));
end;

procedure TTestBuildWrite.TestLinkEncodesTocIndex;
var
  D: TDocument;
  C: TCell;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=10. Target' + #10 +
    ':p. See :link res=10. here :elink.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  // Sorted global order: 'here' (0), 'See' (1). Encoded:
  // END_PARAGRAPH, 'See' LD 1, ESC 04 05 word(0), 'here' LD 0,
  // ESC 02 08.
  AssertEquals(13, C.TextCount());
  AssertEquals($FA, CellByte(C, 0));
  AssertEquals(1, CellByte(C, 1));
  AssertEquals($FF, CellByte(C, 3));
  AssertEquals(4, CellByte(C, 4));
  AssertEquals(5, CellByte(C, 5));
  AssertEquals(0, CellByte(C, 6));
  AssertEquals(0, CellByte(C, 7));
  AssertEquals(0, CellByte(C, 8));
  AssertEquals($FF, CellByte(C, 10));
  AssertEquals(2, CellByte(C, 11));
  AssertEquals(8, CellByte(C, 12));
end;

procedure TTestBuildWrite.TestLinkUnknownResRecordsError;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. See :link res=99. here :elink.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
end;

procedure TTestBuildWrite.TestEmptyPageCellGetsSpaceByte;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(1, D.CellCount());
  AssertEquals(1, D.CellAt(0).TextCount());
  AssertEquals($FE, CellByte(D.CellAt(0), 0));
end;

procedure TTestBuildWrite.TestListItemEncodesMargin;
var
  D: TDocument;
  C: TCell;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':ul.' + #10 +
    ':li. one' + #10 +
    ':li. two' + #10 +
    ':eul.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  // First :li emits ESC 03 02 01 (set left margin 1), then 'one'.
  AssertEquals($FF, CellByte(C, 0));
  AssertEquals(3, CellByte(C, 1));
  AssertEquals(2, CellByte(C, 2));
  AssertEquals(1, CellByte(C, 3));
  // :eul emits the same margin escape again at the end, followed
  // by the trailing BrCmd (top level).
  AssertEquals($FF, CellByte(C, C.TextCount() - 5));
  AssertEquals(3, CellByte(C, C.TextCount() - 4));
  AssertEquals(2, CellByte(C, C.TextCount() - 3));
  AssertEquals(1, CellByte(C, C.TextCount() - 2));
  AssertEquals(CellLineBreak, CellByte(C, C.TextCount() - 1));
end;

procedure TTestBuildWrite.TestWriteHeaderAndToc;
var
  D: TDocument;
  Buf: TOutBuffer;
  Data: string;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':title.My Title' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. Hello' + #10 +
    ':euserdoc.' + #10);
  Buf := TOutBuffer.Create();
  D.Write(Buf);
  Data := Buf.ToString();
  AssertEquals(Ord('H'), OrdAt(Data, 0));
  AssertEquals(Ord('S'), OrdAt(Data, 1));
  AssertEquals(Ord('P'), OrdAt(Data, 2));
  AssertEquals(155, D.Header().Size());
  AssertEquals(1, Int(D.Header().TocCount));
  AssertEquals(159, Int(D.Header().TocOffset));
  AssertEquals(171, Int(D.Header().TocOffsetOffset));
  AssertEquals(1, Int(D.Header().CellCount));
  AssertTrue(D.Header().CellOffsetOffset <> 0);
  AssertTrue(D.Header().ExtOffset <> 0);
  // TOC entry at offset 159: hdrsize (3 + 2*cellCount + title len),
  // flags (nestLevel 1), cellCount 1.
  AssertEquals(12, OrdAt(Data, 159));
  AssertEquals(1, OrdAt(Data, 160));
  AssertEquals(1, OrdAt(Data, 161));
  // Title text follows the cell-index word.
  AssertEquals(Ord('H'), OrdAt(Data, 164));
  AssertEquals(Ord('e'), OrdAt(Data, 165));
end;

procedure TTestBuildWrite.TestWriteSetsNlsHeader;
var
  D: TDocument;
  Buf: TOutBuffer;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':euserdoc.' + #10);
  Buf := TOutBuffer.Create();
  D.Write(Buf);
  AssertEquals(84, Int(D.Header().NlsSize));
  AssertTrue(D.Header().NlsOffset <> 0);
end;

procedure TTestBuildWrite.TestWriteSearchTable;
var
  D: TDocument;
  Buf: TOutBuffer;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Alpha' + #10 +
    ':p. common word' + #10 +
    ':h1 res=2. Beta' + #10 +
    ':p. common other' + #10 +
    ':euserdoc.' + #10);
  Buf := TOutBuffer.Create();
  D.Write(Buf);
  AssertTrue(D.Header().SearchOffset <> 0);
  AssertTrue(D.Header().SearchSize > 0);
  // Search table is written after the cells, before the ext header.
  AssertTrue(D.Header().SearchOffset < D.Header().ExtOffset);
  AssertTrue(D.Header().SearchOffset + D.Header().SearchSize <=
    D.Header().ExtOffset);
end;

procedure TTestBuildWrite.TestWriteNoSearchTableWhenDisabled;
var
  D: TDocument;
  Buf: TOutBuffer;
begin
  D := TDocument.Create();
  D.SetSearchable(False);
  D.ParseString(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':euserdoc.' + #10);
  D.Build();
  Buf := TOutBuffer.Create();
  D.Write(Buf);
  AssertEquals(0, Int(D.Header().SearchOffset));
  AssertEquals(0, Int(D.Header().SearchSize));
end;

procedure TTestBuildWrite.TestExternalLinkEncodesDatabase;
var
  D: TDocument;
  C: TCell;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. See :link database="other.hlp" refid=TARGET. here :elink.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  // Paragraph: END_PARAGRAPH, 'See', ESC size 1F db=0 len=6 'TARGET',
  // 'here', ESC 02 08.
  AssertTrue(CellByte(C, 3) = $FF);
  AssertEquals(10, CellByte(C, 4)); // size = total (11) - 1
  AssertEquals($1F, CellByte(C, 5));
  AssertEquals(0, CellByte(C, 6)); // first database in sorted order
  AssertEquals(6, CellByte(C, 7));
  AssertEquals(Ord('T'), CellByte(C, 8));
end;

procedure TTestBuildWrite.TestWriteSetsDbHeader;
var
  D: TDocument;
  Buf: TOutBuffer;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. See :link database="other.hlp" refid=TARGET. here :elink.' + #10 +
    ':p. Again :link database="other.hlp" refid=OTHER. :elink.' + #10 +
    ':euserdoc.' + #10);
  Buf := TOutBuffer.Create();
  D.Write(Buf);
  // Duplicate database names are registered once.
  AssertTrue(D.ExtHeader().DbOffset <> 0);
  AssertEquals(1, Int(D.ExtHeader().DbCount));
  AssertEquals(10, Int(D.ExtHeader().DbSize));
end;

procedure TTestBuildWrite.TestWriteResAndNameMaps;
var
  D: TDocument;
  Buf: TOutBuffer;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=10 id=start. Heading' + #10 +
    ':euserdoc.' + #10);
  Buf := TOutBuffer.Create();
  D.Write(Buf);
  AssertEquals(1, Int(D.Header().PanelCount));
  AssertEquals(155, Int(D.Header().PanelOffset));
  AssertEquals(1, Int(D.Header().NameCount));
  AssertEquals(159, Int(D.Header().NameOffset));
end;

procedure TTestBuildWrite.TestWriteDictContainsWords;
var
  D: TDocument;
  Buf: TOutBuffer;
  Data: string;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. Hello world.' + #10 +
    ':euserdoc.' + #10);
  Buf := TOutBuffer.Create();
  D.Write(Buf);
  AssertTrue(D.Header().DictOffset <> 0);
  AssertEquals(D.Dict().Size(), Int(D.Header().DictCount));
  Data := Buf.ToString();
  AssertTrue(Pos('Hello', Data) >= 0);
  AssertTrue(Pos('world', Data) >= 0);
end;

procedure TTestBuildWrite.TestBuildNestedHeadingHasChildrenFlag;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Top' + #10 +
    ':h2 res=2. Mid' + #10 +
    ':h3 res=3. Deep' + #10 +
    ':h4 res=4. Sub' + #10 +
    ':euserdoc.' + #10);
  // :h4 nests under :h3 (cut-off is 3), so the :h3 page TOC has
  // the hasChildren bit set, and the nested heading encodes into
  // the parent page's cell.
  AssertEquals(0, D.ErrorCount());
  AssertEquals(3, D.PageCount());
  AssertEquals(128, Ord(D.PageAt(2).TocFlags()) and $80);
  AssertEquals(0, Ord(D.PageAt(0).TocFlags()) and $80);
end;

procedure TTestBuildWrite.TestWriteConvertsHeaderAndPageTitles;
var
  D: TDocument;
  Buf: TOutBuffer;
  Data: string;
  I: Int;
  Found82: Int;
begin
  // Default locale converter is ibm850: 'é' -> $82 in both the
  // :title header title and the :h1 page title (TOC entry).
  D := ParseBuilt(':userdoc.' + #10 +
    ':title.Café' + #10 +
    ':h1 res=1. Café' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Buf := TOutBuffer.Create();
  try
    D.Write(Buf);
    Data := Buf.ToString();
    Found82 := 0;
    for I := 0 to Length(Data) - 1 do
      if OrdAt(Data, I) = $82 then
        Inc(Found82);
    AssertTrue('header and page titles both converted', Found82 >= 2);
  finally
    Buf.Free();
  end;
end;

procedure TTestBuildWrite.TestWriteTruncatesLongPageTitle;
var
  D: TDocument;
  Buf: TOutBuffer;
  Data: string;
  Title: string;
  I: Int;
  TocOff: Int;
begin
  // Page::write caps a TOC entry at 255 bytes: with one cell the
  // fixed part is 5 bytes, so a 300-character title is cut to
  // 250 bytes and reports an error.
  Title := '';
  for I := 1 to 300 do
    Title := Title + 'a';
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. ' + Title + #10 +
    ':p. Hello' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Buf := TOutBuffer.Create();
  try
    D.Write(Buf);
    Data := Buf.ToString();
    AssertEquals(1, D.ErrorCount());
    TocOff := Int(D.Header().TocOffset);
    AssertEquals(255, OrdAt(Data, TocOff));
    AssertEquals(255, Int(D.Header().TocSize));
    for I := 0 to 249 do
      AssertEquals(Ord('a'), OrdAt(Data, TocOff + 5 + I));
    // The byte right after the truncated title is the first
    // TOC-offset table entry, not more title text.
    AssertTrue(OrdAt(Data, TocOff + 255) <> Ord('a'));
  finally
    Buf.Free();
  end;
end;

procedure TTestBuildWrite.TestWriteTitleAtTocLimitFits;
var
  D: TDocument;
  Buf: TOutBuffer;
  Data: string;
  Title: string;
  I: Int;
begin
  // A title that fills the entry to exactly 255 bytes (5 fixed +
  // 250 title) is written whole, with no error.
  Title := '';
  for I := 1 to 250 do
    Title := Title + 'a';
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. ' + Title + #10 +
    ':p. Hello' + #10 +
    ':euserdoc.' + #10);
  Buf := TOutBuffer.Create();
  try
    D.Write(Buf);
    Data := Buf.ToString();
    AssertEquals(0, D.ErrorCount());
    AssertEquals(255, OrdAt(Data, Int(D.Header().TocOffset)));
    AssertEquals(255, Int(D.Header().TocSize));
  finally
    Buf.Free();
  end;
end;

procedure TTestBuildWrite.TestWriteTocSizeUsesEncodedTitleLength;
var
  D: TDocument;
  Buf: TOutBuffer;
  Data: string;
  Title: string;
  I: Int;
begin
  // 'é' is two UTF-8 bytes in the Unicode title but one ibm850
  // byte in the TOC entry: 200 of them fit (5 + 200 = 205) and
  // the hdrsize byte must count encoded bytes, not Unicode bytes.
  Title := '';
  for I := 1 to 200 do
    Title := Title + 'é';
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. ' + Title + #10 +
    ':p. Hello' + #10 +
    ':euserdoc.' + #10);
  Buf := TOutBuffer.Create();
  try
    D.Write(Buf);
    Data := Buf.ToString();
    AssertEquals(0, D.ErrorCount());
    AssertEquals(205, OrdAt(Data, Int(D.Header().TocOffset)));
    AssertEquals(205, Int(D.Header().TocSize));
    AssertEquals($82, OrdAt(Data, Int(D.Header().TocOffset) + 5));
  finally
    Buf.Free();
  end;
end;

procedure TTestBuildWrite.TestOversizedCellRecordsLargePageError;
var
  D: TDocument;
  Source: string;
  I: Int;
begin
  // Each .br adds one byte; 65000 breaks push the cell past the
  // 64000-byte textFull() cap (Cell::textFull / ERR1_LARGEPAGE).
  Source := ':userdoc.' + #10 + ':h1 res=1. Heading' + #10 + ':p. Start' + #10;
  for I := 1 to 65000 do
    Source := Source + '.br' + #10;
  Source := Source + ':euserdoc.' + #10;
  D := ParseBuilt(Source);
  AssertTrue(D.ErrorCount() >= 1);
end;

end.
