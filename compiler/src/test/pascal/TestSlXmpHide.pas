unit TestSlXmpHide;

interface

uses
  SysUtils, blaise.testing, document, elements, cell;

type
  TTestSlXmpHide = class(TTestCase)
  private
    function ParseBuilt(const ASource: string): TDocument;
    function CellByte(const ACell: TCell; AIndex: Int): Int;
    function LmStart(const ACell: TCell; ANth: Int): Int;
    function HasError(const D: TDocument; const APrefix: string): Boolean;
    function RepeatChar(const ACh: string; ACount: Int): string;
  published
    procedure TestSimpleListParsesItems;
    procedure TestSimpleListEncoding;
    procedure TestSimpleListCompactUsesLineBreak;
    procedure TestSlVeryCompactAllItemsBreak;
    procedure TestSlLpDirectChildParses;
    procedure TestSlParmlDirectChildParses;
    procedure TestSlUnknownAttributeErrors;
    procedure TestSlUnknownFlagErrors;
    procedure TestSlEndSlAttributesError;
    procedure TestSlUnknownTagInSlErrorsNoEndList;
    procedure TestParmlInSlLiParses;
    procedure TestXmpEncodesMonospaced;
    procedure TestEndXmpWithAttributeErrors;
    procedure TestXmpBlockTagCleanedUp;
    procedure TestHideEncodesKeyPhrase;
    procedure TestHideKeyPhraseConvertedToCodePage;
    procedure TestHideNestedErrors;
    procedure TestHideUnknownAttributeErrors;
    procedure TestHideUnknownFlagErrors;
    procedure TestEndHideAttributesError;
    procedure TestHideLongKeyTruncated;
    procedure TestTopLevelSlEndsWithLineBreak;
  end;

implementation

function TTestSlXmpHide.ParseBuilt(const ASource: string): TDocument;
begin
  Result := TDocument.Create();
  Result.ParseString(ASource);
  Result.Build();
end;

function TTestSlXmpHide.CellByte(const ACell: TCell; AIndex: Int): Int;
begin
  Result := OrdAt(ACell.EncodedText, AIndex);
end;

// Index of the Nth ESC,3,2,1 (Lm 1) escape, or -1.
function TTestSlXmpHide.LmStart(const ACell: TCell; ANth: Int): Int;
var
  I: Int;
  Seen: Int;
begin
  Seen := 0;
  Result := -1;
  for I := 0 to Length(ACell.EncodedText) - 4 do
    if (OrdAt(ACell.EncodedText, I) = $FF) and
       (OrdAt(ACell.EncodedText, I + 1) = 3) and
       (OrdAt(ACell.EncodedText, I + 2) = 2) and
       (OrdAt(ACell.EncodedText, I + 3) = 1) then
    begin
      Inc(Seen);
      if Seen = ANth then
      begin
        Result := I;
        Exit;
      end;
    end;
end;

function TTestSlXmpHide.HasError(const D: TDocument;
  const APrefix: string): Boolean;
var
  I: Int;
begin
  Result := False;
  for I := 0 to D.ErrorCount() - 1 do
    if Pos(APrefix, D.ErrorAt(I)) >= 0 then
      Result := True;
end;

function TTestSlXmpHide.RepeatChar(const ACh: string; ACount: Int): string;
var
  I: Int;
begin
  Result := '';
  for I := 1 to ACount do
    Result := Result + ACh;
end;

procedure TTestSlXmpHide.TestSimpleListParsesItems;
var
  D: TDocument;
  Sl: TElement;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':sl.' + #10 +
    ':li. one' + #10 +
    ':li. two' + #10 +
    ':esl.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertEquals(1, D.PageCount());
  Sl := D.PageAt(0).Head.ChildAt(0);
  AssertTrue(Sl is TSl);
  AssertEquals(2, Sl.ChildCount());
  AssertTrue(Sl.ChildAt(0) is TSlLi);
  AssertTrue(Sl.ChildAt(1) is TSlLi);
end;

procedure TTestSlXmpHide.TestSimpleListEncoding;
var
  D: TDocument;
  C: TCell;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':sl.' + #10 +
    ':li. one' + #10 +
    ':li. two' + #10 +
    ':esl.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  // Item: ESC 03 02 01, END_PARAGRAPH, word. :esl restores margin 1,
  // then a trailing BrCmd (top level).
  AssertEquals(19, C.TextCount());
  AssertEquals($FF, CellByte(C, 0));
  AssertEquals(3, CellByte(C, 1));
  AssertEquals(2, CellByte(C, 2));
  AssertEquals(1, CellByte(C, 3));
  AssertEquals($FA, CellByte(C, 4));
  AssertEquals($FF, CellByte(C, 7));
  AssertEquals(3, CellByte(C, 8));
  AssertEquals(2, CellByte(C, 9));
  AssertEquals(1, CellByte(C, 10));
  AssertEquals($FA, CellByte(C, 11));
  AssertEquals($FF, CellByte(C, 14));
  AssertEquals(3, CellByte(C, 15));
  AssertEquals(2, CellByte(C, 16));
  AssertEquals(1, CellByte(C, 17));
end;

procedure TTestSlXmpHide.TestSimpleListCompactUsesLineBreak;
var
  D: TDocument;
  C: TCell;
begin
  // Under compact the first item still gets a paragraph break
  // (needLine); only later items use a line break.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':sl compact.' + #10 +
    ':li. one' + #10 +
    ':li. two' + #10 +
    ':esl.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  AssertEquals(CellEndParagraph, CellByte(C, 4));
  AssertEquals(CellLineBreak, CellByte(C, LmStart(C, 2) + 4));
end;

procedure TTestSlXmpHide.TestSlVeryCompactAllItemsBreak;
var
  D: TDocument;
  C: TCell;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':sl verycompact.' + #10 +
    ':li. one' + #10 +
    ':li. two' + #10 +
    ':esl.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  AssertEquals(CellLineBreak, CellByte(C, 4));
  AssertEquals(CellLineBreak, CellByte(C, LmStart(C, 2) + 4));
end;

procedure TTestSlXmpHide.TestSlLpDirectChildParses;
var
  D: TDocument;
  Sl: TElement;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':sl.' + #10 +
    ':lp. intro' + #10 +
    ':li. one' + #10 +
    ':esl.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Sl := D.PageAt(0).Head.ChildAt(0);
  AssertTrue(Sl is TSl);
  AssertEquals(2, Sl.ChildCount());
  AssertTrue(Sl.ChildAt(0) is TLp);
  AssertTrue(Sl.ChildAt(1) is TSlLi);
end;

procedure TTestSlXmpHide.TestSlParmlDirectChildParses;
var
  D: TDocument;
  Sl: TElement;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':sl.' + #10 +
    ':parml.' + #10 +
    ':pt. term :pd. desc' + #10 +
    ':eparml.' + #10 +
    ':li. one' + #10 +
    ':esl.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Sl := D.PageAt(0).Head.ChildAt(0);
  AssertTrue(Sl is TSl);
  AssertEquals(2, Sl.ChildCount());
  AssertTrue(Sl.ChildAt(0) is TParml);
  AssertTrue(Sl.ChildAt(1) is TSlLi);
end;

procedure TTestSlXmpHide.TestSlUnknownAttributeErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':sl foo=bar.' + #10 +
    ':li. one' + #10 +
    ':esl.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(HasError(D, 'Warning 103: '));
end;

procedure TTestSlXmpHide.TestSlUnknownFlagErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':sl bogus.' + #10 +
    ':li. one' + #10 +
    ':esl.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(HasError(D, 'Warning 103: '));
end;

procedure TTestSlXmpHide.TestSlEndSlAttributesError;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':sl.' + #10 +
    ':li. one' + #10 +
    ':esl foo=bar.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(HasError(D, 'Warning 104: '));
end;

procedure TTestSlXmpHide.TestSlUnknownTagInSlErrorsNoEndList;
var
  D: TDocument;
begin
  // A known block tag Sl::parse does not handle is
  // ERR1_NOENDLIST (116) and the token is returned unconsumed.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':sl.' + #10 +
    ':p. stray' + #10 +
    ':li. one' + #10 +
    ':esl.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(HasError(D, 'Warning 116: '));
end;

procedure TTestSlXmpHide.TestParmlInSlLiParses;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':sl.' + #10 +
    ':li. outer' + #10 +
    ':parml.' + #10 +
    ':pt. item' + #10 +
    ':eparml.' + #10 +
    ':esl.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
end;

procedure TTestSlXmpHide.TestXmpEncodesMonospaced;
var
  D: TDocument;
  C: TCell;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':xmp. code :exmp.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  AssertEquals(8, C.TextCount());
  AssertEquals($FF, CellByte(C, 0));
  AssertEquals(2, CellByte(C, 1));
  AssertEquals($0B, CellByte(C, 2));
  AssertEquals($FF, CellByte(C, 5));
  AssertEquals(2, CellByte(C, 6));
  AssertEquals($0C, CellByte(C, 7));
end;

procedure TTestSlXmpHide.TestEndXmpWithAttributeErrors;
var
  D: TDocument;
begin
  // EXmp has no parse() in the C++, so Tag::parseAttributes
  // reports attributes instead of skipping them.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':xmp. code :exmp foo=bar.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
end;

procedure TTestSlXmpHide.TestXmpBlockTagCleanedUp;
var
  D: TDocument;
  C: TCell;
begin
  // A block tag inside :xmp is a parseCleanup error, but the
  // :xmp keeps scanning for :exmp and still ends monospaced.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':xmp. before :p. after :exmp.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
  C := D.CellAt(0);
  AssertEquals($0C, CellByte(C, C.TextCount() - 1));
end;

procedure TTestSlXmpHide.TestHideEncodesKeyPhrase;
var
  D: TDocument;
  C: TCell;
  I: Int;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':hide key=secret. text :ehide.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  // FF, size (6+2), 0x17, 'secret', word 'text', FF 02 18.
  AssertEquals(14, C.TextCount());
  AssertEquals($FF, CellByte(C, 0));
  AssertEquals(8, CellByte(C, 1));
  AssertEquals($17, CellByte(C, 2));
  for I := 0 to 5 do
    AssertEquals(Ord('secret'[I]), CellByte(C, 3 + I));
  AssertEquals($FF, CellByte(C, 11));
  AssertEquals(2, CellByte(C, 12));
  AssertEquals($18, CellByte(C, 13));
end;

procedure TTestSlXmpHide.TestHideKeyPhraseConvertedToCodePage;
var
  D: TDocument;
  C: TCell;
begin
  // Default locale converter is ibm850: 'café' encodes as c a f $82.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':hide key=café. x :ehide.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  AssertEquals($FF, CellByte(C, 0));
  AssertEquals(6, CellByte(C, 1));  // size: 4 key bytes + 2
  AssertEquals($17, CellByte(C, 2));
  AssertEquals(Ord('c'), CellByte(C, 3));
  AssertEquals(Ord('a'), CellByte(C, 4));
  AssertEquals(Ord('f'), CellByte(C, 5));
  AssertEquals($82, CellByte(C, 6));
end;

procedure TTestSlXmpHide.TestHideNestedErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':hide key=a. :hide key=b. x :ehide. :ehide.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(HasError(D, 'Warning 203: '));
end;

procedure TTestSlXmpHide.TestHideUnknownAttributeErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':hide foo=bar. x :ehide.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(HasError(D, 'Warning 103: '));
end;

procedure TTestSlXmpHide.TestHideUnknownFlagErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':hide bogus. x :ehide.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(HasError(D, 'Warning 103: '));
end;

procedure TTestSlXmpHide.TestEndHideAttributesError;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':hide key=a. x :ehide foo=bar.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(HasError(D, 'Warning 104: '));
end;

procedure TTestSlXmpHide.TestHideLongKeyTruncated;
var
  D: TDocument;
  C: TCell;
begin
  // Keys longer than 253 encoded bytes are truncated silently.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':hide key=' + RepeatChar('a', 300) + '. x :ehide.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  AssertEquals(255, CellByte(C, 1));
  AssertEquals(261, C.TextCount());
end;

procedure TTestSlXmpHide.TestTopLevelSlEndsWithLineBreak;
var
  D: TDocument;
  C: TCell;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':sl.' + #10 +
    ':li. one' + #10 +
    ':esl.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  AssertEquals(CellLineBreak, CellByte(C, C.TextCount() - 1));
end;

end.
