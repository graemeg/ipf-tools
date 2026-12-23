unit TestArtwork;

interface

uses
  SysUtils, blaise.testing, document, elements, cell;

type
  TTestArtwork = class(TTestCase)
  private
    function ParseBuilt(const ASource: string): TDocument;
    function CellByte(const ACell: TCell; AIndex: Int): Int;
  published
    procedure TestCGraphicEncodesMonospaced;
    procedure TestArtworkEncodesBitmapImage;
    procedure TestArtworkAlignAndFitFlags;
    procedure TestArtworkWithArtlinkIsHypergraphic;
    procedure TestArtlinkLinkEncodesHypergraphic;
  end;

implementation

function TTestArtwork.ParseBuilt(const ASource: string): TDocument;
begin
  Result := TDocument.Create();
  Result.ParseString(ASource);
  Result.Build();
end;

function TTestArtwork.CellByte(const ACell: TCell; AIndex: Int): Int;
begin
  Result := OrdAt(ACell.EncodedText, AIndex);
end;

procedure TTestArtwork.TestCGraphicEncodesMonospaced;
var
  D: TDocument;
  C: TCell;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1. Heading' + #10 +
    ':cgraphic.' + #10 +
    'text' + #10 +
    ':ecgraphic.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  AssertEquals($FF, CellByte(C, 0));
  AssertEquals(2, CellByte(C, 1));
  AssertEquals($0B, CellByte(C, 2));
  AssertEquals($FF, CellByte(C, C.TextCount() - 3));
  AssertEquals(2, CellByte(C, C.TextCount() - 2));
  AssertEquals($0C, CellByte(C, C.TextCount() - 1));
end;

procedure TTestArtwork.TestArtworkEncodesBitmapImage;
var
  D: TDocument;
  C: TCell;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1. Heading' + #10 +
    ':artwork name="pic.bmp".' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  // ESC, size 7, 0x0E, flags 0, dword bitmap offset 0.
  AssertEquals($FF, CellByte(C, 0));
  AssertEquals(7, CellByte(C, 1));
  AssertEquals($0E, CellByte(C, 2));
  AssertEquals(0, CellByte(C, 3));
  AssertEquals(0, CellByte(C, 4));
  AssertEquals(0, CellByte(C, 5));
  AssertEquals(0, CellByte(C, 6));
  AssertEquals(0, CellByte(C, 7));
end;

procedure TTestArtwork.TestArtworkAlignAndFitFlags;
var
  D: TDocument;
  C: TCell;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1. Heading' + #10 +
    ':artwork name="pic.bmp" align=center fit.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  // CENTER (4) | FIT (8) = 12.
  AssertEquals(12, CellByte(C, 3));
end;

procedure TTestArtwork.TestArtworkWithArtlinkIsHypergraphic;
var
  D: TDocument;
  C: TCell;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 id=target. Target' + #10 +
    ':h1. Heading' + #10 +
    ':artwork name="pic.bmp".' + #10 +
    ':artlink.' + #10 +
    ':link refid=target.' + #10 +
    ':eartlink.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(1);
  // ESC, size 8, 0x0F, 0x00 (define hypergraphic), flags 0, dword 0.
  AssertEquals($FF, CellByte(C, 0));
  AssertEquals(8, CellByte(C, 1));
  AssertEquals($0F, CellByte(C, 2));
  AssertEquals(0, CellByte(C, 3));
  AssertEquals(0, CellByte(C, 4));
end;

procedure TTestArtwork.TestArtlinkLinkEncodesHypergraphic;
var
  D: TDocument;
  C: TCell;
  N: Int;
  I: Int;
  Found: Boolean;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 id=target. Target' + #10 +
    ':h1. Heading' + #10 +
    ':artwork name="pic.bmp".' + #10 +
    ':artlink.' + #10 +
    ':link refid=target.' + #10 +
    ':eartlink.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(1);
  N := C.TextCount();
  // ESC, size 4, 0x04 (full bitmap), tocIndex word 0.
  Found := False;
  for I := 0 to N - 4 do
    if (CellByte(C, I) = $FF) and (CellByte(C, I + 1) = 4) and
       (CellByte(C, I + 2) = 4) and (CellByte(C, I + 3) = 0) then
      Found := True;
  AssertTrue(Found);
end;

end.
