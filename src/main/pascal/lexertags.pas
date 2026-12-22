{
  wipfc — IPF compiler (Object Pascal port of Open Watcom wipfc)
  SPDX-License-Identifier: BSD-3-Clause

  Tag identifiers, ported from tags.hpp (PICK table). Order matches
  the C++ TagId enum, so ordinal values are stable across the port.
}

unit lexertags;

interface

type
  TTagId = (
    utUserDoc, utTitle, utDocProf, utCtrlDef, utPButton, utCtrl,
    utECtrlDef, utH1, utH2, utH3, utH4, utH5, utH6, utFn, utEFN,
    utACViewport, utArtLink, utEArtLink, utArtwork, utCaution,
    utECaution, utCGraphic, utECGraphic, utColor, utDDF, utDL,
    utDTHD, utDDHD, utDT, utDD, utEDL, utFig, utFigCap, utEFig,
    utFont, utHDRef, utHide, utEHide, utHP1, utHP2, utHP3, utHP4,
    utHP5, utHP6, utHP7, utHP8, utHP9, utEHP1, utEHP2, utEHP3,
    utEHP4, utEHP5, utEHP6, utEHP7, utEHP8, utEHP9, utI1, utI2,
    utICmd, utISyn, utLines, utELines, utLink, utELink, utLM,
    utNote, utNT, utENT, utOL, utLI, utLP, utEOL, utP, utParml,
    utPT, utPD, utEParml, utRM, utSL, utESL, utTable, utTRow,
    utTCol, utETable, utUL, utEUL, utWarning, utEWarning, utXMP,
    utEXMP, utEUserDoc, utBadTag);

const
  { Tag texts in TTagId order, excluding utBadTag. }
  KnownTagTexts: array[0..90] of string = (
    ':userdoc', ':title', ':docprof', ':ctrldef', ':pbutton', ':ctrl',
    ':ectrldef', ':h1', ':h2', ':h3', ':h4', ':h5', ':h6', ':fn',
    ':efn', ':acviewport', ':artlink', ':eartlink', ':artwork',
    ':caution', ':ecaution', ':cgraphic', ':ecgraphic', ':color',
    ':ddf', ':dl', ':dthd', ':ddhd', ':dt', ':dd', ':edl', ':fig',
    ':figcap', ':efig', ':font', ':hdref', ':hide', ':ehide', ':hp1',
    ':hp2', ':hp3', ':hp4', ':hp5', ':hp6', ':hp7', ':hp8', ':hp9',
    ':ehp1', ':ehp2', ':ehp3', ':ehp4', ':ehp5', ':ehp6', ':ehp7',
    ':ehp8', ':ehp9', ':i1', ':i2', ':icmd', ':isyn', ':lines',
    ':elines', ':link', ':elink', ':lm', ':note', ':nt', ':ent',
    ':ol', ':li', ':lp', ':eol', ':p', ':parml', ':pt', ':pd',
    ':eparml', ':rm', ':sl', ':esl', ':table', ':row', ':c',
    ':etable', ':ul', ':eul', ':warning', ':ewarning', ':xmp',
    ':exmp', ':euserdoc');

function LookupTagId(const AText: string): TTagId;
function TagIdText(ATag: TTagId): string;

implementation

function LookupTagId(const AText: string): TTagId;
var
  I: Int;
begin
  Result := utBadTag;
  for I := 0 to High(KnownTagTexts) do
    if KnownTagTexts[I] = AText then
    begin
      Result := TTagId(I);
      Exit;
    end;
end;

function TagIdText(ATag: TTagId): string;
begin
  if Ord(ATag) <= High(KnownTagTexts) then
    Result := KnownTagTexts[Ord(ATag)]
  else
    Result := '';
end;

end.
