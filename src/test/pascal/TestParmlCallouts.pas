unit TestParmlCallouts;

interface

uses
  SysUtils, blaise.testing, document, elements, cell;

type
  TTestParmlCallouts = class(TTestCase)
  private
    function ParseBuilt(const ASource: string): TDocument;
    function CellByte(const ACell: TCell; AIndex: Int): Int;
  published
    procedure TestParmlParsesParamAndDescription;
    procedure TestParmlEncodesWithDefaultBreakAll;
    procedure TestNoteUsesNlsLabel;
    procedure TestNoteTextAttributeOverridesLabel;
    procedure TestWarningEncodesLabelAndEnd;
    procedure TestEndWarningWithAttributeErrors;
    procedure TestEndCautionWithAttributeErrors;
    procedure TestEndWarningFlagErrors;
    procedure TestLinesEncodesAlignment;
    procedure TestTopLevelParmlEndsWithLineBreak;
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

procedure TTestParmlCallouts.TestParmlParsesParamAndDescription;
var
  D: TDocument;
  Parml: TElement;
  Pt: TElement;
  Pd: TElement;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1. Heading' + #10 +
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
    ':h1. Heading' + #10 +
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
    ':h1. Heading' + #10 +
    ':note. text' + #10 +
    ':p. after' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Note := D.PageAt(0).Head.ChildAt(0);
  AssertTrue(Note is TNote);
  AssertEquals(4, Note.ChildCount());
  AssertTrue(Note.ChildAt(0) is THpn);
  AssertEquals('Note:', (Note.ChildAt(1) as TTextWord).Text);
  AssertTrue(Note.ChildAt(2) is TEHpn);
  AssertTrue(Note.ChildAt(3) is TTextWord);
end;

procedure TTestParmlCallouts.TestNoteTextAttributeOverridesLabel;
var
  D: TDocument;
  Note: TElement;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1. Heading' + #10 +
    ':note text=Remark. hello' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Note := D.PageAt(0).Head.ChildAt(0);
  AssertTrue(Note is TNote);
  AssertEquals('Remark', (Note.ChildAt(1) as TTextWord).Text);
end;

procedure TTestParmlCallouts.TestWarningEncodesLabelAndEnd;
var
  D: TDocument;
  C: TCell;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1. Heading' + #10 +
    ':warning. careful :ewarning.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  // hp2 escape, word 'Warning:', ehp2 escape, word 'careful',
  // END_PARAGRAPH from :ewarning.
  AssertEquals(13, C.TextCount());
  AssertEquals($FF, CellByte(C, 0));
  AssertEquals(3, CellByte(C, 1));
  AssertEquals(4, CellByte(C, 2));
  AssertEquals(2, CellByte(C, 3));
  AssertEquals($FF, CellByte(C, 6));
  AssertEquals(3, CellByte(C, 7));
  AssertEquals(4, CellByte(C, 8));
  AssertEquals(0, CellByte(C, 9));
  AssertEquals($FA, CellByte(C, 12));
end;

procedure TTestParmlCallouts.TestEndWarningWithAttributeErrors;
var
  D: TDocument;
begin
  // EWarning has no parse() in the C++, so Tag::parseAttributes
  // reports attributes instead of skipping them.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1. Heading' + #10 +
    ':warning. careful :ewarning foo=bar.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
end;

procedure TTestParmlCallouts.TestEndCautionWithAttributeErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1. Heading' + #10 +
    ':caution. careful :ecaution foo=bar.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
end;

procedure TTestParmlCallouts.TestEndWarningFlagErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1. Heading' + #10 +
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
    ':h1. Heading' + #10 +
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

procedure TTestParmlCallouts.TestTopLevelParmlEndsWithLineBreak;
var
  D: TDocument;
  C: TCell;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1. Heading' + #10 +
    ':parml break=none.' + #10 +
    ':pt. param :pd. desc' + #10 +
    ':eparml.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  AssertEquals(CellLineBreak, CellByte(C, C.TextCount() - 1));
end;

end.
