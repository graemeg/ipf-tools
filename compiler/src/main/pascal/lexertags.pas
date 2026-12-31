{
  infwright — INF/HLP help compiler (Object Pascal port of Open Watcom wipfc)
  SPDX-License-Identifier: Watcom-1.0

  Portions Copyright (c) 2009-2026 The Open Watcom Contributors.  All Rights Reserved.
  Copyright (c) 2026 The infwright contributors.

  This file contains Original Code and/or Modifications of Original Code as
  defined in and that are subject to the Sybase Open Watcom Public License
  version 1.0 (the 'License').  You may not use this file except in compliance
  with the License.  BY USING THIS FILE YOU AGREE TO ALL TERMS AND CONDITIONS OF
  THE LICENSE.  A copy of the License is provided with the Original Code and
  Modifications (see LICENSE-OWPL.txt), and is also available at
  www.sybase.com/developer/opensource.

  The Original Code and all software distributed under the License are
  distributed on an 'AS IS' basis, WITHOUT WARRANTY OF ANY KIND, EITHER EXPRESS
  OR IMPLIED, AND SYBASE AND ALL CONTRIBUTORS HEREBY DISCLAIM ALL SUCH
  WARRANTIES, INCLUDING WITHOUT LIMITATION, ANY WARRANTIES OF MERCHANTABILITY,
  FITNESS FOR A PARTICULAR PURPOSE, QUIET ENJOYMENT OR NON-INFRINGEMENT.  Please
  see the License for the specific language governing rights and limitations
  under the License.

  This file is a translation to Object Pascal (Blaise) of, and was changed
  from, the Open Watcom wipfc C++ sources (bld/wipfc/cpp). Changed 2026.

  Tag identifiers, ported from tags.hpp (PICK table). Order matches
  the C++ TagId enum, so ordinal values are stable across the port.
  Display names carry the tag text (e.g. ':userdoc'), so
  TTagId.NameOf maps an id to its text. utBadTag has no display name:
  its name is the identifier itself.
}

unit lexertags;

interface

type
  TTagId = enum
    utUserDoc = (':userdoc'),
    utTitle = (':title'),
    utDocProf = (':docprof'),
    utCtrlDef = (':ctrldef'),
    utPButton = (':pbutton'),
    utCtrl = (':ctrl'),
    utECtrlDef = (':ectrldef'),
    utH1 = (':h1'),
    utH2 = (':h2'),
    utH3 = (':h3'),
    utH4 = (':h4'),
    utH5 = (':h5'),
    utH6 = (':h6'),
    utFn = (':fn'),
    utEFN = (':efn'),
    utACViewport = (':acviewport'),
    utArtLink = (':artlink'),
    utEArtLink = (':eartlink'),
    utArtwork = (':artwork'),
    utCaution = (':caution'),
    utECaution = (':ecaution'),
    utCGraphic = (':cgraphic'),
    utECGraphic = (':ecgraphic'),
    utColor = (':color'),
    utDDF = (':ddf'),
    utDL = (':dl'),
    utDTHD = (':dthd'),
    utDDHD = (':ddhd'),
    utDT = (':dt'),
    utDD = (':dd'),
    utEDL = (':edl'),
    utFig = (':fig'),
    utFigCap = (':figcap'),
    utEFig = (':efig'),
    utFont = (':font'),
    utHDRef = (':hdref'),
    utHide = (':hide'),
    utEHide = (':ehide'),
    utHP1 = (':hp1'),
    utHP2 = (':hp2'),
    utHP3 = (':hp3'),
    utHP4 = (':hp4'),
    utHP5 = (':hp5'),
    utHP6 = (':hp6'),
    utHP7 = (':hp7'),
    utHP8 = (':hp8'),
    utHP9 = (':hp9'),
    utEHP1 = (':ehp1'),
    utEHP2 = (':ehp2'),
    utEHP3 = (':ehp3'),
    utEHP4 = (':ehp4'),
    utEHP5 = (':ehp5'),
    utEHP6 = (':ehp6'),
    utEHP7 = (':ehp7'),
    utEHP8 = (':ehp8'),
    utEHP9 = (':ehp9'),
    utI1 = (':i1'),
    utI2 = (':i2'),
    utICmd = (':icmd'),
    utISyn = (':isyn'),
    utLines = (':lines'),
    utELines = (':elines'),
    utLink = (':link'),
    utELink = (':elink'),
    utLM = (':lm'),
    utNote = (':note'),
    utNT = (':nt'),
    utENT = (':ent'),
    utOL = (':ol'),
    utLI = (':li'),
    utLP = (':lp'),
    utEOL = (':eol'),
    utP = (':p'),
    utParml = (':parml'),
    utPT = (':pt'),
    utPD = (':pd'),
    utEParml = (':eparml'),
    utRM = (':rm'),
    utSL = (':sl'),
    utESL = (':esl'),
    utTable = (':table'),
    utTRow = (':row'),
    utTCol = (':c'),
    utETable = (':etable'),
    utUL = (':ul'),
    utEUL = (':eul'),
    utWarning = (':warning'),
    utEWarning = (':ewarning'),
    utXMP = (':xmp'),
    utEXMP = (':exmp'),
    utEUserDoc = (':euserdoc'),
    utBadTag
  end;

// Case-sensitive lookup, as in the C++ _tagIdMap.find: TryFromName
// ignores ASCII case, so scan display names exactly instead.
function LookupTagId(const AText: string): TTagId;

implementation

function LookupTagId(const AText: string): TTagId;
var
  I: Int;
  Id: TTagId;
begin
  Result := utBadTag;
  for I := 0 to Ord(utBadTag) - 1 do
  begin
    Id := TTagId(I);
    if TTagId.NameOf(Id) = AText then
      Exit(Id);
  end;
end;

end.
