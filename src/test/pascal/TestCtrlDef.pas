unit TestCtrlDef;

interface

uses
  SysUtils, blaise.testing, document, elements, outbuffer;

type
  TTestCtrlDef = class(TTestCase)
  private
    function ParseBuilt(const ASource: string): TDocument;
    function ByteAt(const AData: string; AIndex: Int): Int;
  published
    procedure TestCtrlDefParsesButtonAndGroup;
    procedure TestControlsWriteLayout;
    procedure TestControlsWriteConvertsButtonText;
    procedure TestPredefinedButtonsAndCoverpage;
    procedure TestDuplicateGroupIdRecordsError;
    procedure TestPredefinedPButtonIdRejected;
  end;

implementation

function TTestCtrlDef.ParseBuilt(const ASource: string): TDocument;
begin
  Result := TDocument.Create();
  Result.ParseString(ASource);
  Result.Build();
end;

function TTestCtrlDef.ByteAt(const AData: string; AIndex: Int): Int;
begin
  Result := OrdAt(AData, AIndex);
end;

procedure TTestCtrlDef.TestCtrlDefParsesButtonAndGroup;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':ctrldef.' + #10 +
    ':pbutton id=HELP res=100 text=Help.' + #10 +
    ':ctrl ctrlid=MAIN controls="ESC HELP".' + #10 +
    ':ectrldef.' + #10 +
    ':h1. Heading' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertEquals(1, D.ButtonCount());
  AssertEquals(1, D.GroupCount());
end;

procedure TTestCtrlDef.TestControlsWriteLayout;
var
  D: TDocument;
  Buf: TOutBuffer;
  Data: string;
  Off: Int;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':ctrldef.' + #10 +
    ':pbutton id=HELP res=100 text=Help.' + #10 +
    ':ctrl ctrlid=MAIN controls="ESC HELP".' + #10 +
    ':ectrldef.' + #10 +
    ':h1. Heading' + #10 +
    ':euserdoc.' + #10);
  Buf := TOutBuffer.Create();
  D.Write(Buf);
  Data := Buf.ToString();
  Off := Int(D.ExtHeader().CtrlOffset);
  // header: button count, group count, cover group, reserved
  AssertEquals(1, ByteAt(Data, Off));
  AssertEquals(0, ByteAt(Data, Off + 1));
  AssertEquals(1, ByteAt(Data, Off + 2));
  AssertEquals(0, ByteAt(Data, Off + 3));
  AssertEquals(0, ByteAt(Data, Off + 4));
  AssertEquals(0, ByteAt(Data, Off + 5));
  AssertEquals(0, ByteAt(Data, Off + 6));
  AssertEquals(0, ByteAt(Data, Off + 7));
  // button: type 1, res 100, text length 4, 'Help'
  AssertEquals(1, ByteAt(Data, Off + 8));
  AssertEquals(0, ByteAt(Data, Off + 9));
  AssertEquals(100, ByteAt(Data, Off + 10));
  AssertEquals(0, ByteAt(Data, Off + 11));
  AssertEquals(4, ByteAt(Data, Off + 12));
  AssertEquals(Ord('H'), ByteAt(Data, Off + 13));
  AssertEquals(Ord('e'), ByteAt(Data, Off + 14));
  AssertEquals(Ord('l'), ByteAt(Data, Off + 15));
  AssertEquals(Ord('p'), ByteAt(Data, Off + 16));
  // group: count 1, button indexes ESC=0, HELP=7
  AssertEquals(2, ByteAt(Data, Off + 17));
  AssertEquals(0, ByteAt(Data, Off + 18));
  AssertEquals(0, ByteAt(Data, Off + 19));
  AssertEquals(0, ByteAt(Data, Off + 20));
  AssertEquals(7, ByteAt(Data, Off + 21));
  AssertEquals(0, ByteAt(Data, Off + 22));
  AssertEquals(23, D.ExtHeader().CtrlSize);
end;

procedure TTestCtrlDef.TestControlsWriteConvertsButtonText;
var
  D: TDocument;
  Buf: TOutBuffer;
  Data: string;
  Off: Int;
begin
  // Default locale converter is ibm850: 'café' -> c a f $82.
  D := ParseBuilt(':userdoc.' + #10 +
    ':ctrldef.' + #10 +
    ':pbutton id=HELP res=100 text=café.' + #10 +
    ':ctrl ctrlid=MAIN controls="ESC HELP".' + #10 +
    ':ectrldef.' + #10 +
    ':h1. Heading' + #10 +
    ':euserdoc.' + #10);
  Buf := TOutBuffer.Create();
  D.Write(Buf);
  Data := Buf.ToString();
  Off := Int(D.ExtHeader().CtrlOffset);
  AssertEquals(4, ByteAt(Data, Off + 12));
  AssertEquals(Ord('c'), ByteAt(Data, Off + 13));
  AssertEquals($82, ByteAt(Data, Off + 16));
end;

procedure TTestCtrlDef.TestPredefinedButtonsAndCoverpage;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':ctrldef.' + #10 +
    ':ctrl ctrlid=COVER controls="ESC BACK" coverpage.' + #10 +
    ':ectrldef.' + #10 +
    ':h1. Heading' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertEquals(0, D.ButtonCount());
  AssertEquals(1, D.GroupCount());
  // First group has index 1; coverpage stores index + 1.
  AssertEquals(2, D.CoverGroup());
end;

procedure TTestCtrlDef.TestDuplicateGroupIdRecordsError;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':ctrldef.' + #10 +
    ':ctrl ctrlid=MAIN controls=ESC.' + #10 +
    ':ctrl ctrlid=MAIN controls="BACK".' + #10 +
    ':ectrldef.' + #10 +
    ':h1. Heading' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
  AssertEquals(1, D.GroupCount());
end;

procedure TTestCtrlDef.TestPredefinedPButtonIdRejected;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':ctrldef.' + #10 +
    ':pbutton id=ESC res=1 text=Escape.' + #10 +
    ':ectrldef.' + #10 +
    ':h1. Heading' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
  AssertEquals(0, D.ButtonCount());
end;

end.
