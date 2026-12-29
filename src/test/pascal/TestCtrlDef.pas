unit TestCtrlDef;

interface

uses
  SysUtils, blaise.testing, Streams, document, elements, outbuffer;

type
  TTestCtrlDef = class(TTestCase)
  private
    function ParseBuilt(const ASource: string): TDocument;
    function ByteAt(const AData: string; AIndex: Int): Int;
    procedure WriteTextFile(const APath: string; const AContent: string);
  published
    procedure TestCtrlDefParsesButtonAndGroup;
    procedure TestControlsWriteLayout;
    procedure TestControlsWriteConvertsButtonText;
    procedure TestPredefinedButtonsAndCoverpage;
    procedure TestDuplicateGroupIdRecordsError;
    procedure TestPredefinedPButtonIdRejected;
    procedure TestCtrlDefImbedIncludesButtonAndGroup;
    procedure TestCtrlDefImbedMissingFileErrors;
    procedure TestCtrlDefAttributeOnOpeningTagErrors;
    procedure TestCtrlDefFlagOnClosingTagErrors;
    procedure TestPButtonResNonNumericIsZero;
    procedure TestPButtonResLeadingDigitsOnly;
    procedure TestPButtonResNegativeWrapsToWord;
    procedure TestCtrlDoubleSpaceInControlsErrors;
    procedure TestCtrlTrailingSpaceInControlsErrors;
    procedure TestCtrlEmptyControlsAddsNoGroup;
    procedure TestCtrlForwardButtonReferenceErrors;
    procedure TestDuplicateCustomPButtonFirstWins;
  end;

implementation

function TTestCtrlDef.ParseBuilt(const ASource: string): TDocument;
begin
  Result := TDocument.Create();
  Result.ParseString(ASource);
  Result.Build();
end;

procedure TTestCtrlDef.WriteTextFile(const APath: string;
  const AContent: string);
var
  FileOut: TFileOutputStream;
begin
  FileOut := TFileOutputStream.Create(APath, fmCreate);
  try
    FileOut.Write(Pointer(AContent), Length(AContent));
    FileOut.Flush();
  finally
    FileOut.Close();
  end;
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
    ':h1 res=1. Heading' + #10 +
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
    ':h1 res=1. Heading' + #10 +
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
    ':h1 res=1. Heading' + #10 +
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
    ':h1 res=1. Heading' + #10 +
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
    ':h1 res=1. Heading' + #10 +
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
    ':h1 res=1. Heading' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
  AssertEquals(0, D.ButtonCount());
end;

procedure TTestCtrlDef.TestCtrlDefImbedIncludesButtonAndGroup;
var
  D: TDocument;
begin
  // As in the C++ CtrlDef::parse, .im inside :ctrldef pushes the
  // file onto the input stack, so its :pbutton/:ctrl are parsed
  // as children of the :ctrldef.
  WriteTextFile('infwright-test-ctrldef.ipf',
    ':pbutton id=HELP res=100 text=Help.' + #10 +
    ':ctrl ctrlid=MAIN controls="ESC HELP".' + #10);
  D := ParseBuilt(':userdoc.' + #10 +
    ':ctrldef.' + #10 +
    '.im infwright-test-ctrldef.ipf' + #10 +
    ':ectrldef.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertEquals(1, D.ButtonCount());
  AssertEquals(1, D.GroupCount());
end;

procedure TTestCtrlDef.TestCtrlDefImbedMissingFileErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':ctrldef.' + #10 +
    '.im infwright-test-no-such-ctrldef.ipf' + #10 +
    ':ectrldef.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
  AssertEquals(1, D.PageCount());
end;

procedure TTestCtrlDef.TestCtrlDefAttributeOnOpeningTagErrors;
var
  D: TDocument;
begin
  // The C++ consumes the :ctrldef tag until TAGEND and reports
  // ERR1_ATTRNOTDEF for attributes/flags on it.
  D := ParseBuilt(':userdoc.' + #10 +
    ':ctrldef foo=bar.' + #10 +
    ':ectrldef.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
end;

procedure TTestCtrlDef.TestCtrlDefFlagOnClosingTagErrors;
var
  D: TDocument;
begin
  D := ParseBuilt(':userdoc.' + #10 +
    ':ctrldef.' + #10 +
    ':ectrldef foo.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
end;

procedure TTestCtrlDef.TestPButtonResNonNumericIsZero;
var
  D: TDocument;
  Buf: TOutBuffer;
  Data: string;
  Off: Int;
begin
  // The C++ uses wcstoul(value, 0, 10): no digits means 0, no error.
  D := ParseBuilt(':userdoc.' + #10 +
    ':ctrldef.' + #10 +
    ':pbutton id=HELP res=abc text=Help.' + #10 +
    ':ectrldef.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Buf := TOutBuffer.Create();
  D.Write(Buf);
  Data := Buf.ToString();
  Off := Int(D.ExtHeader().CtrlOffset);
  AssertEquals(0, ByteAt(Data, Off + 10));
  AssertEquals(0, ByteAt(Data, Off + 11));
end;

procedure TTestCtrlDef.TestPButtonResLeadingDigitsOnly;
var
  D: TDocument;
  Buf: TOutBuffer;
  Data: string;
  Off: Int;
begin
  // wcstoul takes the leading digit run and stops at 'a'.
  D := ParseBuilt(':userdoc.' + #10 +
    ':ctrldef.' + #10 +
    ':pbutton id=HELP res=12abc text=Help.' + #10 +
    ':ectrldef.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Buf := TOutBuffer.Create();
  D.Write(Buf);
  Data := Buf.ToString();
  Off := Int(D.ExtHeader().CtrlOffset);
  AssertEquals(12, ByteAt(Data, Off + 10));
  AssertEquals(0, ByteAt(Data, Off + 11));
end;

procedure TTestCtrlDef.TestPButtonResNegativeWrapsToWord;
var
  D: TDocument;
  Buf: TOutBuffer;
  Data: string;
  Off: Int;
begin
  // wcstoul('-1') is ULONG_MAX, truncated to a word: 65535.
  D := ParseBuilt(':userdoc.' + #10 +
    ':ctrldef.' + #10 +
    ':pbutton id=HELP res=-1 text=Help.' + #10 +
    ':ectrldef.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  Buf := TOutBuffer.Create();
  D.Write(Buf);
  Data := Buf.ToString();
  Off := Int(D.ExtHeader().CtrlOffset);
  AssertEquals(255, ByteAt(Data, Off + 10));
  AssertEquals(255, ByteAt(Data, Off + 11));
end;

procedure TTestCtrlDef.TestCtrlDoubleSpaceInControlsErrors;
var
  D: TDocument;
  Buf: TOutBuffer;
  Data: string;
  Off: Int;
begin
  // The C++ splits on ' ' and looks up every segment, including
  // the empty one between double spaces: ERR3_NOBUTTON, but the
  // group is still added with the two real buttons.
  D := ParseBuilt(':userdoc.' + #10 +
    ':ctrldef.' + #10 +
    ':pbutton id=HELP res=100 text=Help.' + #10 +
    ':ctrl ctrlid=MAIN controls="ESC  HELP".' + #10 +
    ':ectrldef.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
  AssertEquals(1, D.GroupCount());
  Buf := TOutBuffer.Create();
  D.Write(Buf);
  Data := Buf.ToString();
  Off := Int(D.ExtHeader().CtrlOffset);
  // group: count 2, button indexes ESC=0, HELP=7
  AssertEquals(2, ByteAt(Data, Off + 17));
  AssertEquals(0, ByteAt(Data, Off + 18));
  AssertEquals(0, ByteAt(Data, Off + 19));
  AssertEquals(0, ByteAt(Data, Off + 20));
  AssertEquals(7, ByteAt(Data, Off + 21));
  AssertEquals(0, ByteAt(Data, Off + 22));
end;

procedure TTestCtrlDef.TestCtrlTrailingSpaceInControlsErrors;
var
  D: TDocument;
begin
  // A trailing space yields a final empty segment in the C++.
  D := ParseBuilt(':userdoc.' + #10 +
    ':ctrldef.' + #10 +
    ':ctrl ctrlid=MAIN controls="ESC ".' + #10 +
    ':ectrldef.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
  AssertEquals(1, D.GroupCount());
end;

procedure TTestCtrlDef.TestCtrlEmptyControlsAddsNoGroup;
var
  D: TDocument;
begin
  // The C++ only adds the group when controls is non-empty.
  D := ParseBuilt(':userdoc.' + #10 +
    ':ctrldef.' + #10 +
    ':ctrl ctrlid=MAIN controls="" coverpage.' + #10 +
    ':ectrldef.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertEquals(0, D.GroupCount());
  AssertEquals(0, D.CoverGroup());
end;

procedure TTestCtrlDef.TestCtrlForwardButtonReferenceErrors;
var
  D: TDocument;
begin
  // Build walks children in order, so a :ctrl before its
  // :pbutton cannot resolve the button (as in the C++).
  D := ParseBuilt(':userdoc.' + #10 +
    ':ctrldef.' + #10 +
    ':ctrl ctrlid=MAIN controls=HELP.' + #10 +
    ':pbutton id=HELP res=100 text=Help.' + #10 +
    ':ectrldef.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':euserdoc.' + #10);
  AssertTrue(D.ErrorCount() >= 1);
  AssertEquals(1, D.ButtonCount());
  AssertEquals(1, D.GroupCount());
end;

procedure TTestCtrlDef.TestDuplicateCustomPButtonFirstWins;
var
  D: TDocument;
  Buf: TOutBuffer;
  Data: string;
  Off: Int;
begin
  // The C++ has no duplicate check for custom buttons and
  // getButtonById returns the first match.
  D := ParseBuilt(':userdoc.' + #10 +
    ':ctrldef.' + #10 +
    ':pbutton id=HELP res=100 text=First.' + #10 +
    ':pbutton id=HELP res=200 text=Second.' + #10 +
    ':ctrl ctrlid=MAIN controls=HELP.' + #10 +
    ':ectrldef.' + #10 +
    ':h1 res=1. Heading' + #10 +
    ':euserdoc.' + #10);
  AssertEquals(0, D.ErrorCount());
  AssertEquals(2, D.ButtonCount());
  Buf := TOutBuffer.Create();
  D.Write(Buf);
  Data := Buf.ToString();
  Off := Int(D.ExtHeader().CtrlOffset);
  AssertEquals(100, ByteAt(Data, Off + 10));
  AssertEquals(0, ByteAt(Data, Off + 11));
  AssertEquals(5, ByteAt(Data, Off + 12));
  AssertEquals(Ord('F'), ByteAt(Data, Off + 13));
end;

end.
