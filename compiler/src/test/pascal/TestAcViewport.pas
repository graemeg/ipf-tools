unit TestAcViewport;

interface

uses
  SysUtils, blaise.testing, document, elements, cell;

type
  TTestAcViewport = class(TTestCase)
  private
    function ParseBuilt(const ASource: string): TDocument;
    function ParseBuiltUnicode(const ASource: string): TDocument;
    function HasError(const D: TDocument; const APrefix: string): Boolean;
    function CellByte(const ACell: TCell; AIndex: Int): Int;
  published
    procedure TestAcViewportParsesAttributes;
    procedure TestAcViewportEncodesObject;
    procedure TestAcViewportEncodesOriginAndSize;
    procedure TestAcViewportMissingIdAndNameErrors;
    procedure TestAcViewportBadUnitErrors;
    procedure TestUnitValueSignAccepted;
    procedure TestUnitValueCodedError;
    procedure TestAcViewportOriginOnlyFlag;
    procedure TestAcViewportSizeOnlyFlag;
    procedure TestAcViewportObjectIdNegativeWraps;
    procedure TestAcViewportMixedUnitsSizeFirst;
    procedure TestAcViewportMixedUnitsOriginFirst;
    procedure TestAcViewportUtf8Lengths;
  end;

implementation

function TTestAcViewport.ParseBuilt(const ASource: string): TDocument;
begin
  Result := TDocument.Create();
  Result.ParseString(ASource);
  Result.Build();
end;

function TTestAcViewport.ParseBuiltUnicode(const ASource: string): TDocument;
begin
  Result := TDocument.Create();
  Result.SetUnicodeMode(True);
  Result.ParseString(ASource);
  Result.Build();
end;

function TTestAcViewport.HasError(const D: TDocument;
  const APrefix: string): Boolean;
var
  I: Int;
begin
  Result := False;
  for I := 0 to D.ErrorCount() - 1 do
    if Pos(APrefix, D.ErrorAt(I)) >= 0 then
      Result := True;
end;

function TTestAcViewport.CellByte(const ACell: TCell; AIndex: Int): Int;
begin
  Result := OrdAt(ACell.EncodedText, AIndex);
end;

procedure TTestAcViewport.TestAcViewportParsesAttributes;
var
  D: TDocument;
  Vp: TAcViewport;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':acviewport objectid=5 objectname=Obj dll="Foo.dll" objectinfo=Info.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Vp := D.PageAt(0).Head.ChildAt(0) as TAcViewport;
  AssertTrue(Vp is TAcViewport);
  AssertEquals('Obj', Vp.ObjectName());
  AssertEquals('Foo.dll', Vp.Dll());
  AssertEquals('Info', Vp.ObjectInfo());
  AssertEquals(5, Vp.ObjectId());
end;

procedure TTestAcViewport.TestAcViewportEncodesObject;
var
  D: TDocument;
  C: TCell;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':acviewport objectid=5 objectname=Obj dll="Foo.dll" objectinfo=Info.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  // ESC, size 23, 0x21, 0, dataSize 17, id 5, then length+1
  // strings Obj / Foo.dll / Info (24 bytes total).
  AssertEquals($FF, CellByte(C, 0));
  AssertEquals(23, CellByte(C, 1));
  AssertEquals($21, CellByte(C, 2));
  AssertEquals(0, CellByte(C, 3));
  AssertEquals(17, CellByte(C, 4));
  AssertEquals(5, CellByte(C, 5));
  AssertEquals(0, CellByte(C, 6));
  AssertEquals(4, CellByte(C, 7));
  AssertEquals(Ord('O'), CellByte(C, 8));
  AssertEquals(8, CellByte(C, 11));
  AssertEquals(Ord('F'), CellByte(C, 12));
  AssertEquals(5, CellByte(C, 19));
  AssertEquals(Ord('I'), CellByte(C, 20));
end;

procedure TTestAcViewport.TestAcViewportEncodesOriginAndSize;
var
  D: TDocument;
  C: TCell;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':acviewport objectid=1 objectname=Obj vpx=left vpy=10c vpcx=50% vpcy=20x.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  // Object part: 5 + 2 + (1+3) + 1 + 1 = 13 bytes, then
  // flag 0xC3, 0, origin 0x40, xpos 1, ypos 10,
  // size 0x21, width 50, height 20.
  AssertEquals($C3, CellByte(C, 13));
  AssertEquals(0, CellByte(C, 14));
  AssertEquals($40, CellByte(C, 15));
  AssertEquals(1, CellByte(C, 16));
  AssertEquals(0, CellByte(C, 17));
  AssertEquals(10, CellByte(C, 18));
  AssertEquals(0, CellByte(C, 19));
  AssertEquals($21, CellByte(C, 20));
  AssertEquals(50, CellByte(C, 21));
  AssertEquals(0, CellByte(C, 22));
  AssertEquals(20, CellByte(C, 23));
  AssertEquals(0, CellByte(C, 24));
end;

procedure TTestAcViewport.TestAcViewportMissingIdAndNameErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':acviewport dll="Foo.dll".' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 2);
end;

procedure TTestAcViewport.TestAcViewportBadUnitErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':acviewport objectid=1 objectname=Obj vpx=10z.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
end;

procedure TTestAcViewport.TestUnitValueSignAccepted;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':acviewport objectid=1 objectname=Obj vpx=-1c.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
end;

procedure TTestAcViewport.TestUnitValueCodedError;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':acviewport objectid=1 objectname=Obj vpx=5z.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(HasError(D, 'Warning 201: '));
end;

procedure TTestAcViewport.TestAcViewportOriginOnlyFlag;
var
  D: TDocument;
  C: TCell;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':acviewport objectid=1 objectname=Obj vpx=left vpy=10c.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  // Object part is 13 bytes; origin-only flag is 0xC1, not 0xC3.
  AssertEquals($C1, CellByte(C, 13));
  AssertEquals(0, CellByte(C, 14));
  AssertEquals($40, CellByte(C, 15));
end;

procedure TTestAcViewport.TestAcViewportSizeOnlyFlag;
var
  D: TDocument;
  C: TCell;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':acviewport objectid=1 objectname=Obj vpcx=50% vpcy=20x.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  AssertEquals($C2, CellByte(C, 13));
  AssertEquals($21, CellByte(C, 15));
  AssertEquals(50, CellByte(C, 16));
  AssertEquals(20, CellByte(C, 18));
end;

procedure TTestAcViewport.TestAcViewportObjectIdNegativeWraps;
var
  D: TDocument;
  Vp: TAcViewport;
begin
  // C++ uses wcstoul(value, 0, 10) truncated to a word, so
  // objectid=-1 is 65535 with no error.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':acviewport objectid=-1 objectname=Obj.' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Vp := D.PageAt(0).Head.ChildAt(0) as TAcViewport;
  AssertEquals(65535, Vp.ObjectId());
end;

procedure TTestAcViewport.TestAcViewportMixedUnitsSizeFirst;
var
  D: TDocument;
begin
  // Dynamic origin after a non-percent size: ERR3_MIXEDUNITS.
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':acviewport objectid=1 objectname=Obj vpcx=50c vpx=left.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
end;

procedure TTestAcViewport.TestAcViewportMixedUnitsOriginFirst;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':acviewport objectid=1 objectname=Obj vpx=left vpcx=50c.' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
end;

procedure TTestAcViewport.TestAcViewportUtf8Lengths;
var
  D: TDocument;
  C: TCell;
begin
  // v3: 'Ünïcode' is 7 code points but 9 UTF-8 bytes, so the
  // length byte is 10 and DataSize counts encoded bytes:
  // 3 + 9 + 0 + 0 = 12. The escape is 19 bytes (size 18).
  D := ParseBuiltUnicode(':userdoc.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':acviewport objectid=5 objectname="Ünïcode".' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  C := D.CellAt(0);
  AssertEquals($FF, CellByte(C, 0));
  AssertEquals(18, CellByte(C, 1));
  AssertEquals($21, CellByte(C, 2));
  AssertEquals(0, CellByte(C, 3));
  AssertEquals(12, CellByte(C, 4));
  AssertEquals(5, CellByte(C, 5));
  AssertEquals(0, CellByte(C, 6));
  AssertEquals(10, CellByte(C, 7));
  AssertEquals($C3, CellByte(C, 8));
  AssertEquals($9C, CellByte(C, 9));
  AssertEquals(Ord('n'), CellByte(C, 10));
  AssertEquals($C3, CellByte(C, 11));
  AssertEquals($AF, CellByte(C, 12));
  AssertEquals(Ord('c'), CellByte(C, 13));
  AssertEquals(Ord('o'), CellByte(C, 14));
  AssertEquals(Ord('d'), CellByte(C, 15));
  AssertEquals(Ord('e'), CellByte(C, 16));
  AssertEquals(1, CellByte(C, 17));
  AssertEquals(1, CellByte(C, 18));
end;

end.
