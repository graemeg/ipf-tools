unit TestGNames;

interface

uses
  SysUtils, blaise.testing, document, outbuffer;

type
  TTestGNames = class(TTestCase)
  private
    function ParseBuilt(const ASource: string): TDocument;
    function WordAt(const AData: string; AIndex: Int): Int;
  published
    procedure TestGlobalHeadingRegistersGName;
    procedure TestNonGlobalHeadingHasNoGName;
    procedure TestGNamesWriteLayout;
  end;

implementation

function TTestGNames.ParseBuilt(const ASource: string): TDocument;
begin
  Result := TDocument.Create();
  Result.ParseString(ASource);
  Result.Build();
end;

function TTestGNames.WordAt(const AData: string; AIndex: Int): Int;
begin
  Result := OrdAt(AData, AIndex) or (OrdAt(AData, AIndex + 1) shl 8);
end;

procedure TTestGNames.TestGlobalHeadingRegistersGName;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1 id=MAIN global. Heading' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertEquals(1, D.GNameCount());
end;

procedure TTestGNames.TestNonGlobalHeadingHasNoGName;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1 id=MAIN. Heading' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertEquals(0, D.GNameCount());
end;

procedure TTestGNames.TestGNamesWriteLayout;
var
  D: TDocument;
  Buf: TOutBuffer;
  Data: string;
  Off: Int;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':h1 res=1 id=MAIN global. Heading' + #10 +
    ':h1 res=2 id=SECOND global. Two' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Buf := TOutBuffer.Create();
  D.Write(Buf);
  Data := Buf.ToString();
  Off := Int(D.ExtHeader().GNameOffset);
  AssertTrue(Off > 0);
  AssertEquals(2, D.ExtHeader().GNameCount);
  // First array: global-dict indices of the names, sorted by index.
  AssertEquals(Int(D.Dict().FindIndex('MAIN')), WordAt(Data, Off));
  AssertEquals(Int(D.Dict().FindIndex('SECOND')), WordAt(Data, Off + 2));
  // Second array: TOC page indices in the same order.
  AssertEquals(0, WordAt(Data, Off + 4));
  AssertEquals(1, WordAt(Data, Off + 6));
end;

end.
