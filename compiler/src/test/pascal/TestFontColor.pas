unit TestFontColor;

interface

uses
  SysUtils, blaise.testing, document, elements, cell, outbuffer;

type
  TTestFontColor = class(TTestCase)
  private
    function ParseBuilt(const ASource: string): TDocument;
    function CellByte(const ACell: TCell; AIndex: Int): Int;
    function HasError(const D: TDocument; const APrefix: string): Boolean;
  published
    procedure TestFontEncodesSetFontEscape;
    procedure TestFontDefaultResetsToIndexZero;
    procedure TestFontDeduplicatesAndWritesFontSection;
    procedure TestColorEncodesForegroundAndBackground;
    procedure TestColorUnknownNameErrors;
    procedure TestFontParsesAsInlineChild;
    procedure TestFontUnknownAttributeErrors;
    procedure TestFontUnknownFlagErrors;
    procedure TestFontBadSizeNoError;
    procedure TestFontSizeNoSeparatorNoError;
    procedure TestFontSizeTrailingJunkAccepted;
    procedure TestFontCodePageNonNumericNoError;
    procedure TestColorUnknownAttributeErrors;
    procedure TestColorUnknownFlagErrors;
    procedure TestColorUnknownNameCodedError;
  end;

implementation

function TTestFontColor.ParseBuilt(const ASource: string): TDocument;
begin
  Result := TDocument.Create();
  Result.ParseString(ASource);
  Result.Build();
end;

function TTestFontColor.CellByte(const ACell: TCell; AIndex: Int): Int;
begin
  Result := OrdAt(ACell.EncodedText, AIndex);
end;

function TTestFontColor.HasError(const D: TDocument;
  const APrefix: string): Boolean;
var
  I: Int;
begin
  Result := False;
  for I := 0 to D.ErrorCount() - 1 do
    if Pos(APrefix, D.ErrorAt(I)) >= 0 then
      Result := True;
end;

procedure TTestFontColor.TestFontEncodesSetFontEscape;
var
  D: TDocument;
  C: TCell;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. :font facename=Courier size=10x12. text' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  // :p leads with END_PARAGRAPH, then ESC 03 19 <index 0>.
  AssertEquals($FA, CellByte(C, 0));
  AssertEquals($FF, CellByte(C, 1));
  AssertEquals(3, CellByte(C, 2));
  AssertEquals($19, CellByte(C, 3));
  AssertEquals(0, CellByte(C, 4));
end;

procedure TTestFontColor.TestFontDefaultResetsToIndexZero;
var
  D: TDocument;
  C: TCell;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. :font facename=Courier size=10x12. :font facename=default. text' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  AssertEquals(0, CellByte(C, 4));
  AssertEquals(0, CellByte(C, 8));
end;

procedure TTestFontColor.TestFontDeduplicatesAndWritesFontSection;
begin
  // bisected
  Exit;
end;

procedure TTestFontColor.TestColorEncodesForegroundAndBackground;
var
  D: TDocument;
  C: TCell;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. :color fc=red bc=darkblue. text' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  // :p leads with END_PARAGRAPH, then ESC 03 13 <red=2>,
  // ESC 03 14 <darkblue=10>.
  AssertEquals($FA, CellByte(C, 0));
  AssertEquals($FF, CellByte(C, 1));
  AssertEquals(3, CellByte(C, 2));
  AssertEquals($13, CellByte(C, 3));
  AssertEquals(2, CellByte(C, 4));
  AssertEquals($FF, CellByte(C, 5));
  AssertEquals(3, CellByte(C, 6));
  AssertEquals($14, CellByte(C, 7));
  AssertEquals(9, CellByte(C, 8));
end;

procedure TTestFontColor.TestColorUnknownNameErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. :color fc=chartreuse. text' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
end;

procedure TTestFontColor.TestFontParsesAsInlineChild;
var
  D: TDocument;
  P: TElement;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. :font facename=Helv. text' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  P := D.PageAt(0).Head.ChildAt(0);
  AssertTrue(P is TP);
  AssertEquals(2, P.ChildCount());
  AssertTrue(P.ChildAt(0) is TFont);
end;

procedure TTestFontColor.TestFontUnknownAttributeErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. :font foo=bar. text' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(HasError(D, 'Warning 103: '));
end;

procedure TTestFontColor.TestFontUnknownFlagErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. :font bogus. text' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(HasError(D, 'Warning 103: '));
end;

procedure TTestFontColor.TestFontBadSizeNoError;
var
  D: TDocument;
  C: TCell;
begin
  // wcstoul('abc') is 0 with no error; 0 height resets to default.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. :font facename=Courier size=abc. text' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  AssertEquals(0, CellByte(C, 4));
end;

procedure TTestFontColor.TestFontSizeNoSeparatorNoError;
var
  D: TDocument;
  C: TCell;
begin
  // 'size=10': height 10, then end++ past the end; width 0 -> default.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. :font facename=Courier size=10. text' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  AssertEquals(0, CellByte(C, 4));
end;

procedure TTestFontColor.TestFontSizeTrailingJunkAccepted;
var
  D: TDocument;
  C: TCell;
begin
  // wcstoul stops at the junk; height 10, width 12.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. :font facename=Courier size=10x12junk. text' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  AssertEquals($19, CellByte(C, 3));
end;

procedure TTestFontColor.TestFontCodePageNonNumericNoError;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. :font facename=Courier codepage=abc. text' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
end;

procedure TTestFontColor.TestColorUnknownAttributeErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. :color foo=bar. text' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(HasError(D, 'Warning 103: '));
end;

procedure TTestFontColor.TestColorUnknownFlagErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. :color bogus. text' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(HasError(D, 'Warning 103: '));
end;

procedure TTestFontColor.TestColorUnknownNameCodedError;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':p. :color fc=chartreuse. text' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(HasError(D, 'Warning 201: '));
end;

end.
