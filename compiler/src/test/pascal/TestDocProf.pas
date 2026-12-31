unit TestDocProf;

interface

uses
  SysUtils, blaise.testing, document, outbuffer;

type
  TTestDocProf = class(TTestCase)
  private
    function ParseBuilt(const ASource: string): TDocument;
    function ByteAt(const AData: string; AIndex: Int): Int;
  published
    procedure TestDocProfSetsHeaderCutOff;
    procedure TestDocProfWritesStrings;
    procedure TestDocProfCtrlAreaNoneSetsCover;
    procedure TestDocProfCtrlAreaBothClearsCover;
  end;

implementation

function TTestDocProf.ParseBuilt(const ASource: string): TDocument;
begin
  Result := TDocument.Create();
  Result.ParseString(ASource);
  Result.Build();
end;

function TTestDocProf.ByteAt(const AData: string; AIndex: Int): Int;
begin
  Result := OrdAt(AData, AIndex);
end;

procedure TTestDocProf.TestDocProfSetsHeaderCutOff;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':docprof toc=2.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertEquals(2, D.HeaderCutOff());
end;

procedure TTestDocProf.TestDocProfWritesStrings;
var
  D: TDocument;
  Buf: TOutBuffer;
  Data: string;
  Off: Int;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':docprof objectname=MyObj dll=MyDll objectinfo=Info.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Buf := TOutBuffer.Create();
  D.Write(Buf);
  Data := Buf.ToString();
  Off := Int(D.ExtHeader().StringsOffset);
  // Each string: length byte (length + 1), then the bytes.
  AssertEquals(6, ByteAt(Data, Off));
  AssertEquals(Ord('M'), ByteAt(Data, Off + 1));
  AssertEquals(Ord('y'), ByteAt(Data, Off + 2));
  AssertEquals(6, ByteAt(Data, Off + 6));
  AssertEquals(Ord('M'), ByteAt(Data, Off + 7));
  AssertEquals(5, ByteAt(Data, Off + 12));
  AssertEquals(Ord('I'), ByteAt(Data, Off + 13));
  AssertEquals(6 + 6 + 5, D.ExtHeader().StringsSize);
end;

procedure TTestDocProf.TestDocProfCtrlAreaNoneSetsCover;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':docprof ctrlarea=none.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertEquals($FFFF, D.CoverGroup());
end;

procedure TTestDocProf.TestDocProfCtrlAreaBothClearsCover;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':docprof ctrlarea=both.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertEquals(0, D.CoverGroup());
end;

end.
