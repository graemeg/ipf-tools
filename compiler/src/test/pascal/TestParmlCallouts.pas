unit TestParmlCallouts;

interface

uses
  SysUtils, blaise.testing, document, elements, cell;

type
  TTestParmlCallouts = class(TTestCase)
  private
    function ParseBuilt(const ASource: string): TDocument;
    function CellByte(const ACell: TCell; AIndex: Int): Int;
    function MarginStart(const ACell: TCell; AMargin: Int;
      ANth: Int): Int;
    function HasError(const D: TDocument; const APrefix: string): Boolean;
  published
    procedure TestParmlParsesParamAndDescription;
    procedure TestParmlEncodesWithDefaultBreakAll;
    procedure TestParmlBadBreakValueErrors;
    procedure TestParmlUnknownAttributeErrors;
    procedure TestParmlUnknownFlagErrors;
    procedure TestParmlTsizeNonNumericNoError;
    procedure TestParmlTsizeByteTruncation;
    procedure TestParmlPdWithoutPtErrors;
    procedure TestParmlEndParmlAttributesError;
    procedure TestParmlUnknownTagErrorsNoEndList;
    procedure TestParmlSlChildEndsWithLineBreak;
    procedure TestParmlFitBreaksWhenTermTooLong;
    procedure TestParmlFitStaysWhenTermShort;
    procedure TestParmlCompactFirstNotCompact;
    procedure TestNoteUsesNlsLabel;
    procedure TestNoteTwoSpaceEncodesToggle;
    procedure TestCautionNewlineAfterLabel;
    procedure TestNoteTextAttributeOverridesLabel;
    procedure TestWarningEncodesLabelAndEnd;
    procedure TestWarningParsesPChild;
    procedure TestWarningParsesUlChild;
    procedure TestWarningHeadingChildParseCleanups;
    procedure TestCautionParsesPChild;
    procedure TestEndWarningWithAttributeErrors;
    procedure TestEndCautionWithAttributeErrors;
    procedure TestEndWarningFlagErrors;
    procedure TestLinesEncodesAlignment;
    procedure TestLinesBadAlignValueErrors;
    procedure TestLinesUnknownAttributeErrors;
    procedure TestLinesUnknownFlagErrors;
    procedure TestEndLinesAttributesError;
    procedure TestLinesBlockTagInLinesErrors;
    procedure TestTopLevelParmlEndsWithLineBreak;
    procedure TestParmlPChildKeepsFollowingPtPd;
    procedure TestParmlXmpChildParses;
    procedure TestParmlLiChildReportsNoList;
    procedure TestOrphanPtInHeadingReportsTagContext;
    procedure TestOrphanPdInFootnoteReportsTagContext;
  end;

implementation

function TTestParmlCallouts.ParseBuilt(const ASource: string): TDocument;
begin
  Result := TDocument.Create();
  Result.ParseString(ASource);
  Result.Build();
end;

function TTestParmlCallouts.CellByte(const ACell: TCell; AIndex: Int): Int;
begin
  Result := OrdAt(ACell.EncodedText, AIndex);
end;

// Index of the Nth ESC,3,2,AMargin escape, or -1.
function TTestParmlCallouts.MarginStart(const ACell: TCell;
  AMargin: Int; ANth: Int): Int;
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
       (OrdAt(ACell.EncodedText, I + 3) = AMargin) then
    begin
      Inc(Seen);
      if Seen = ANth then
      begin
        Result := I;
        Exit;
      end;
    end;
end;

function TTestParmlCallouts.HasError(const D: TDocument;
  const APrefix: string): Boolean;
var
  I: Int;
begin
  Result := False;
  for I := 0 to D.ErrorCount() - 1 do
    if Pos(APrefix, D.ErrorAt(I)) >= 0 then
      Result := True;
end;

procedure TTestParmlCallouts.TestParmlParsesParamAndDescription;
var
  D: TDocument;
  Parml: TElement;
  Pt: TElement;
  Pd: TElement;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':parml.' + #10 +
    ':pt. param :pd. desc' + #10 +
    ':eparml.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Parml := D.PageAt(0).Head.ChildAt(0);
  AssertTrue(Parml is TParml);
  AssertEquals(1, Parml.ChildCount());
  Pt := Parml.ChildAt(0);
  AssertTrue(Pt is TPt);
  AssertEquals(2, Pt.ChildCount());
  Pd := Pt.ChildAt(1);
  AssertTrue(Pd is TPd);
  AssertEquals(1, Pd.ChildCount());
end;

procedure TTestParmlCallouts.TestParmlEncodesWithDefaultBreakAll;
var
  D: TDocument;
  C: TCell;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':parml.' + #10 +
    ':pt. param :pd. desc' + #10 +
    ':eparml.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  // Pt: ESC 03 02 01, END_PARAGRAPH, word. Pd: ESC 03 02 11,
  // LINE_BREAK (break=all default), word. :eparml restores margin,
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
  AssertEquals(11, CellByte(C, 10));
  AssertEquals($FD, CellByte(C, 11));
  AssertEquals($FF, CellByte(C, 14));
  AssertEquals(3, CellByte(C, 15));
  AssertEquals(2, CellByte(C, 16));
  AssertEquals(1, CellByte(C, 17));
end;

procedure TTestParmlCallouts.TestNoteUsesNlsLabel;
var
  D: TDocument;
  Note: TElement;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':note. text' + #10 +
    ':p. after' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Note := D.PageAt(0).Head.ChildAt(0);
  AssertTrue(Note is TNote);
  // P (leading $FA), hp2 header, two-space literal after :ehp2.,
  // then the body word.
  AssertEquals(6, Note.ChildCount());
  AssertTrue(Note.ChildAt(0) is TP);
  AssertTrue(Note.ChildAt(1) is THpn);
  AssertEquals('Note:', (Note.ChildAt(2) as TTextWord).Text);
  AssertTrue(Note.ChildAt(3) is TEHpn);
  AssertTrue(Note.ChildAt(4) is TWhiteSpace);
  AssertTrue(Note.ChildAt(5) is TTextWord);
end;

procedure TTestParmlCallouts.TestNoteTwoSpaceEncodesToggle;
var
  D: TDocument;
  C: TCell;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':note. text' + #10 +
    ':p. after' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  // $FA from P, hp2 escape, word, ehp2 escape, then the two-space
  // literal (toggle-spaced, column > 1): $FC $FE $FC.
  AssertEquals($FA, CellByte(C, 0));
  AssertEquals($FF, CellByte(C, 1));
  AssertEquals($FC, CellByte(C, 11));
  AssertEquals($FE, CellByte(C, 12));
  AssertEquals($FC, CellByte(C, 13));
end;

procedure TTestParmlCallouts.TestCautionNewlineAfterLabel;
var
  D: TDocument;
  C: TCell;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':caution. careful :ecaution.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  // Caution's buffer ends ':ehp2.\n': a line break follows the
  // ehp2 escape.
  AssertEquals($FA, CellByte(C, 0));
  AssertEquals($FF, CellByte(C, 1));
  AssertEquals($FD, CellByte(C, 11));
end;

procedure TTestParmlCallouts.TestNoteTextAttributeOverridesLabel;
var
  D: TDocument;
  Note: TElement;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':note text=Remark. hello' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Note := D.PageAt(0).Head.ChildAt(0);
  AssertTrue(Note is TNote);
  AssertEquals('Remark', (Note.ChildAt(2) as TTextWord).Text);
end;

procedure TTestParmlCallouts.TestWarningEncodesLabelAndEnd;
var
  D: TDocument;
  C: TCell;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':warning. careful :ewarning.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  // $FA from P, hp2 escape, word 'Warning:', two-space literal
  // ($FC $FE $FC), ehp2 escape, word 'careful', END_PARAGRAPH
  // from :ewarning.
  AssertEquals(17, C.TextCount());
  AssertEquals($FA, CellByte(C, 0));
  AssertEquals($FF, CellByte(C, 1));
  AssertEquals(3, CellByte(C, 2));
  AssertEquals(4, CellByte(C, 3));
  AssertEquals(2, CellByte(C, 4));
  AssertEquals($FC, CellByte(C, 7));
  AssertEquals($FE, CellByte(C, 8));
  AssertEquals($FC, CellByte(C, 9));
  AssertEquals($FF, CellByte(C, 10));
  AssertEquals(3, CellByte(C, 11));
  AssertEquals(4, CellByte(C, 12));
  AssertEquals(0, CellByte(C, 13));
  AssertEquals($FA, CellByte(C, 16));
end;

procedure TTestParmlCallouts.TestWarningParsesPChild;
var
  D: TDocument;
  Warning: TElement;
begin
  // Warning::parse takes block content as children, not as
  // siblings of the warning.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':warning. careful :p. body :ewarning.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Warning := D.PageAt(0).Head.ChildAt(0);
  AssertTrue(Warning is TWarning);
  AssertEquals(8, Warning.ChildCount());
  AssertTrue(Warning.ChildAt(6) is TP);
  AssertEquals('body',
    ((Warning.ChildAt(6) as TP).ChildAt(0) as TTextWord).Text);
  AssertTrue(Warning.ChildAt(7) is TEndWarning);
end;

procedure TTestParmlCallouts.TestWarningParsesUlChild;
var
  D: TDocument;
  Warning: TElement;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':warning. careful :ul. :li. one :eul. :ewarning.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Warning := D.PageAt(0).Head.ChildAt(0);
  AssertTrue(Warning is TWarning);
  AssertEquals(8, Warning.ChildCount());
  AssertTrue(Warning.ChildAt(6) is TUl);
  AssertTrue(Warning.ChildAt(7) is TEndWarning);
end;

procedure TTestParmlCallouts.TestWarningHeadingChildParseCleanups;
var
  D: TDocument;
  Warning: TElement;
begin
  // H1..H6 inside a warning go through parseCleanup
  // (ERR1_TAGCONTEXT); the following word stays inline.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':warning. careful :h1 res=2. Inside :ewarning.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(1, D.ErrorCount());
  Warning := D.PageAt(0).Head.ChildAt(0);
  AssertTrue(Warning is TWarning);
  AssertEquals('Inside', (Warning.ChildAt(6) as TTextWord).Text);
end;

procedure TTestParmlCallouts.TestCautionParsesPChild;
var
  D: TDocument;
  Caution: TElement;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':caution. careful :p. body :ecaution.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Caution := D.PageAt(0).Head.ChildAt(0);
  AssertTrue(Caution is TCaution);
  AssertEquals(8, Caution.ChildCount());
  AssertTrue(Caution.ChildAt(6) is TP);
  AssertTrue(Caution.ChildAt(7) is TEndCaution);
end;

procedure TTestParmlCallouts.TestEndWarningWithAttributeErrors;
var
  D: TDocument;
begin
  // EWarning has no parse() in the C++, so Tag::parseAttributes
  // reports attributes instead of skipping them.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':warning. careful :ewarning foo=bar.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
end;

procedure TTestParmlCallouts.TestEndCautionWithAttributeErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':caution. careful :ecaution foo=bar.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
end;

procedure TTestParmlCallouts.TestEndWarningFlagErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':warning. careful :ewarning global.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
end;

procedure TTestParmlCallouts.TestLinesEncodesAlignment;
var
  D: TDocument;
  C: TCell;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':lines align=center. row :elines.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  // TOGGLE_SPACING, ESC 03 1A 04 (center), TOGGLE_SPACING,
  // word, ESC 02 1B.
  AssertEquals(11, C.TextCount());
  AssertEquals($FC, CellByte(C, 0));
  AssertEquals($FF, CellByte(C, 1));
  AssertEquals(3, CellByte(C, 2));
  AssertEquals($1A, CellByte(C, 3));
  AssertEquals(4, CellByte(C, 4));
  AssertEquals($FC, CellByte(C, 5));
  AssertEquals($FF, CellByte(C, 8));
  AssertEquals(2, CellByte(C, 9));
  AssertEquals($1B, CellByte(C, 10));
end;

procedure TTestParmlCallouts.TestLinesBadAlignValueErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':lines align=justify. row :elines.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(HasError(D, 'Warning 201: '));
end;

procedure TTestParmlCallouts.TestLinesUnknownAttributeErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':lines foo=bar. row :elines.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(HasError(D, 'Warning 103: '));
end;

procedure TTestParmlCallouts.TestLinesUnknownFlagErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':lines bogus. row :elines.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(HasError(D, 'Warning 103: '));
end;

procedure TTestParmlCallouts.TestEndLinesAttributesError;
var
  D: TDocument;
begin
  // ELines has no parse() in the C++: base parseAttributes
  // reports attributes/flags instead of silently skipping them.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':lines. row :elines foo=bar.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(HasError(D, 'Warning 104: '));
end;

procedure TTestParmlCallouts.TestLinesBlockTagInLinesErrors;
var
  D: TDocument;
begin
  // A block tag inside :lines is parseCleanup'd in the C++
  // (ERR1_TAGCONTEXT) and scanning continues to :elines.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':lines. row :p. para :elines.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(HasError(D, 'Warning 105: '));
end;

procedure TTestParmlCallouts.TestTopLevelParmlEndsWithLineBreak;
var
  D: TDocument;
  C: TCell;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':parml break=none.' + #10 +
    ':pt. param :pd. desc' + #10 +
    ':eparml.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  AssertEquals(CellLineBreak, CellByte(C, C.TextCount() - 1));
end;

procedure TTestParmlCallouts.TestParmlBadBreakValueErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':parml break=sideways.' + #10 +
    ':pt. param :pd. desc' + #10 +
    ':eparml.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(HasError(D, 'Warning 201: '));
end;

procedure TTestParmlCallouts.TestParmlUnknownAttributeErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':parml foo=bar.' + #10 +
    ':pt. param :pd. desc' + #10 +
    ':eparml.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(HasError(D, 'Warning 103: '));
end;

procedure TTestParmlCallouts.TestParmlUnknownFlagErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':parml bogus.' + #10 +
    ':pt. param :pd. desc' + #10 +
    ':eparml.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(HasError(D, 'Warning 103: '));
end;

procedure TTestParmlCallouts.TestParmlTsizeNonNumericNoError;
var
  D: TDocument;
  C: TCell;
begin
  // wcstoul('abc') is 0 with no error in the C++.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':parml tsize=abc break=none.' + #10 +
    ':pt. param :pd. desc' + #10 +
    ':eparml.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  // Pd margin is indent (1) + tsize (0).
  AssertTrue(MarginStart(C, 1, 2) >= 0);
end;

procedure TTestParmlCallouts.TestParmlTsizeByteTruncation;
var
  D: TDocument;
  C: TCell;
begin
  // tsize is truncated to a byte: 300 -> 44, so Pd margin is 45.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':parml tsize=300 break=none.' + #10 +
    ':pt. param :pd. desc' + #10 +
    ':eparml.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  AssertTrue(MarginStart(C, 45, 1) >= 0);
end;

procedure TTestParmlCallouts.TestParmlPdWithoutPtErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':parml.' + #10 +
    ':pd. stray' + #10 +
    ':pt. param :pd. desc' + #10 +
    ':eparml.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(HasError(D, 'Warning 118: '));
end;

procedure TTestParmlCallouts.TestParmlEndParmlAttributesError;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':parml.' + #10 +
    ':pt. param :pd. desc' + #10 +
    ':eparml foo=bar.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(HasError(D, 'Warning 104: '));
end;

procedure TTestParmlCallouts.TestParmlUnknownTagErrorsNoEndList;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':parml.' + #10 +
    ':li. stray' + #10 +
    ':pt. param :pd. desc' + #10 +
    ':eparml.' + #10 +
    ':euserdoc.' + #10);
  // parseBlock: a stray :li reports ERR1_NOLIST, not NOENDLIST.
  AssertTrue(HasError(D, 'not part of a list'));
  AssertTrue(not HasError(D, 'Warning 116: '));
end;

procedure TTestParmlCallouts.TestParmlSlChildEndsWithLineBreak;
var
  D: TDocument;
  C: TCell;
  I: Int;
  Breaks: Int;
begin
  // A :sl inside :parml is created with nest level 0, so it
  // gets its own trailing BrCmd before :eparml's.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':parml.' + #10 +
    ':sl.' + #10 +
    ':li. one' + #10 +
    ':esl.' + #10 +
    ':eparml.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  Breaks := 0;
  for I := 0 to C.TextCount() - 1 do
    if CellByte(C, I) = CellLineBreak then
      Inc(Breaks);
  AssertEquals(2, Breaks);
end;

procedure TTestParmlCallouts.TestParmlFitBreaksWhenTermTooLong;
var
  D: TDocument;
  C: TCell;
begin
  // break=fit: term 'longterm' (8 >= tsize 5) breaks to a new line.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':parml tsize=5 break=fit.' + #10 +
    ':pt. longterm :pd. desc' + #10 +
    ':eparml.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  AssertEquals(CellLineBreak, CellByte(C, MarginStart(C, 6, 1) + 4));
end;

procedure TTestParmlCallouts.TestParmlFitStaysWhenTermShort;
var
  D: TDocument;
  C: TCell;
begin
  // break=fit: term 'ab' (2 < tsize 5) stays on the same line.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':parml tsize=5 break=fit.' + #10 +
    ':pt. ab :pd. desc' + #10 +
    ':eparml.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  // Pd margin escape is followed by the description word, not $FD.
  AssertTrue(CellByte(C, MarginStart(C, 6, 1) + 4) <> CellLineBreak);
end;

procedure TTestParmlCallouts.TestParmlCompactFirstNotCompact;
var
  D: TDocument;
  C: TCell;
begin
  // compact applies only after the first :pt (notFirst).
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':parml compact.' + #10 +
    ':pt. one :pd. desc' + #10 +
    ':pt. two :pd. desc' + #10 +
    ':eparml.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  AssertEquals(CellEndParagraph, CellByte(C, MarginStart(C, 1, 1) + 4));
  AssertEquals(CellLineBreak, CellByte(C, MarginStart(C, 1, 2) + 4));
end;

procedure TTestParmlCallouts.TestParmlPChildKeepsFollowingPtPd;
var
  D: TDocument;
  Parml: TElement;
  Pt: TElement;
  I: Int;
begin
  // A :p inside :parml is a parseBlock child in the C++; it must not
  // break out of :parml and orphan the following :pt/:pd/:eparml.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':parml.' + #10 +
    ':p. Intro paragraph.' + #10 +
    ':pt. Term :pd. Data' + #10 +
    ':eparml.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Parml := D.PageAt(0).Head.ChildAt(0);
  AssertTrue(Parml is TParml);
  AssertEquals(2, Parml.ChildCount());
  AssertTrue(Parml.ChildAt(0) is TP);
  Pt := Parml.ChildAt(1);
  AssertTrue(Pt is TPt);
  AssertEquals(2, Pt.ChildCount());
  AssertTrue(Pt.ChildAt(1) is TPd);
end;

procedure TTestParmlCallouts.TestParmlXmpChildParses;
var
  D: TDocument;
  Parml: TElement;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':parml.' + #10 +
    ':xmp. code here :exmp.' + #10 +
    ':pt. Term :pd. Data' + #10 +
    ':eparml.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Parml := D.PageAt(0).Head.ChildAt(0);
  AssertTrue(Parml is TParml);
  AssertEquals(2, Parml.ChildCount());
  AssertTrue(Parml.ChildAt(0) is TXmp);
  AssertTrue(Parml.ChildAt(1) is TPt);
end;

procedure TTestParmlCallouts.TestParmlLiChildReportsNoList;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':parml.' + #10 +
    ':li. stray' + #10 +
    ':pt. Term :pd. Data' + #10 +
    ':eparml.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(HasError(D, 'not part of a list'));
  AssertTrue(not HasError(D, 'not yet supported'));
end;

procedure TTestParmlCallouts.TestOrphanPtInHeadingReportsTagContext;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':pt. Orphan term' + #10 +
    ':pd. Orphan data' + #10 +
    ':eparml.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(HasError(D, 'not allowed in this context'));
  AssertTrue(not HasError(D, 'not yet supported'));
end;

procedure TTestParmlCallouts.TestOrphanPdInFootnoteReportsTagContext;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':fn id=note1. Footnote' + #10 +
    ':pd. Orphan data' + #10 +
    ':efn.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(HasError(D, 'not allowed in this context'));
  AssertTrue(not HasError(D, 'not yet supported'));
end;

end.
