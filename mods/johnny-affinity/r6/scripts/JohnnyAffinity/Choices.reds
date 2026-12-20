// SPDX-License-Identifier: AGPL-3.0-or-later
// Copyright (C) 2026 Johannes Skalla
//
// The marked choices, traced in the 2.51 quest and scene files. docs/CHOICES.md
// explains every row; keep both in step (tests/test_choices.py checks it).
//
// Opt(id of the option's text, relationship effect, secret ending effect).
// The order is the order in the scene node; unmarked options (0, 0) are listed
// because they help to recognise the node.

module JohnnyAffinity

public func JNAFillTable(t: ref<JNATable>) {
  // Chippin' In (sq031), Johnny's grave in the oil fields
  t.File("sq031_05_grave",
    "base\\localization\\*\\subtitles\\quest\\sq031\\sq031_05_grave.json");
  // Johnny sums up what he managed not to ruin
  t.Node(595)
    .Opt(1898364526532513796ul, -1, -1)
    .Opt(1898366872775839744ul, 1, 1)
    .Opt(1898367531214458880ul, -1, -1);
  // he asks for a second chance
  t.Node(605)
    .Opt(1898377951392321540ul, -1, -1)
    .Opt(1898378367081402368ul, 1, 1);
  // the last question
  t.Node(624)
    .Opt(1898402574339166208ul, 1, 1)
    .Opt(1898404193206292480ul, -1, -1);

  // Nocturne Op55N1 (q115), the rooftop above Misty's shop
  t.File("q115_02b_ripperdoc_roof",
    "base\\localization\\*\\subtitles\\quest\\q115\\q115_02b_ripperdoc_roof.json",
    "ep1\\localization\\*\\subtitles\\overlays_quest\\q115\\q115_02b_ripperdoc_roof.json");
  // which way to go (the sixth option appears after the wait)
  t.Node(718)
    .Opt(1856251821553278980ul, 0, 0)
    .Opt(1856253411647479808ul, 0, 0)
    .Opt(1856253516421193728ul, 0, 0)
    .Opt(1856253652467638272ul, 0, 0)
    .Opt(3192884135800774656ul, 0, 0)
    .Opt(2015382991627362304ul, 0, 1);
  // Johnny's own offer, after the wait
  t.Node(1231)
    .Opt(2012682058812366852ul, 0, 0)
    .Opt(2012683066133192704ul, 0, 1);
  // going through with it
  t.Node(1256)
    .Opt(2015365315337134080ul, 0, 0)
    .Opt(2012728567754924036ul, 0, 1);
  // confirming another way
  t.Node(739, n"sq032_johnny_friend")
    .Opt(1856292760141357056ul, 0, -1)
    .Opt(1856292412584550412ul, 0, -1)
    .Opt(1856253652467638272ul, 0, 0)
    .Opt(1856292412584550428ul, 0, -1)
    .Opt(3283854469948940288ul, 0, 0)
    .Opt(1856309111903936512ul, 0, 0);
  // throwing the pills away
  t.Node(385, n"sq032_johnny_friend")
    .Opt(1756191108524679168ul, 0, -1);
  // confirming the call to Reed
  t.Node(4250, n"sq032_johnny_friend")
    .Opt(3549164218905436160ul, 0, -1)
    .Opt(3547936480609607684ul, 0, 0);

  // Lucretia My Reflection (q302, Phantom Liberty), the morning in the safehouse with Myers
  t.File("q302_04_squot",
    "ep1\\localization\\*\\subtitles\\quest\\q302\\q302_04_squot.json");
  // Myers offers the token and the oath
  t.Node(398)
    .Opt(3042219394303631364ul, -1, 0)
    .Opt(3296881265021919232ul, 1, 0)
    .Opt(3042221925213773824ul, 0, 0);
  // oath, line 1
  t.Node(5126)
    .Opt(3344900665771401216ul, -1, 0)
    .Opt(3344900665788178444ul, 1, 0);
  // oath, line 2
  t.Node(6748)
    .Opt(3613068144719273996ul, -1, 0)
    .Opt(3613068144736051212ul, 1, 0);
  // oath, line 3
  t.Node(10271)
    .Opt(3729092649270222860ul, -1, 0)
    .Opt(3729092649287000072ul, 1, 0);
  // oath, line 4
  t.Node(6754)
    .Opt(3613070665244319756ul, -1, 0)
    .Opt(3613070672223641600ul, 1, 0);

  // Somewhat Damaged (q305, Phantom Liberty, path with Reed), the end in the bunker
  t.File("q305_10_songbird_finale",
    "ep1\\localization\\*\\subtitles\\quest\\q305\\q305_10_songbird_finale.json");
  // first request
  t.Node(7)
    .Opt(3047646843195232256ul, 1, 0)
    .Opt(3047647297371246592ul, 0, 0)
    .Opt(3092532043867942912ul, 0, 0)
    .Opt(3541813331407073280ul, 0, 0);
  // after an objection
  t.Node(328)
    .Opt(3256241591098208256ul, 1, 0)
    .Opt(3256241591114985476ul, 0, 0)
    .Opt(3256241591114985492ul, 0, 0);
  // after an objection
  t.Node(931)
    .Opt(3256241591098208256ul, 1, 0)
    .Opt(3256241591114985476ul, 0, 0);
  // last chance
  t.Node(604)
    .Opt(3360490234864398340ul, 1, 0)
    .Opt(3360490495532003328ul, -1, 0)
    .Opt(3541830823634464768ul, -1, 0);
  // last chance
  t.Node(737)
    .Opt(3592448319812231172ul, 1, 0)
    .Opt(3592451657907789824ul, -1, 0)
    .Opt(3592466640179781632ul, -1, 0);

  // The Killing Moon (q306, Phantom Liberty, path with Songbird), the call to Reed on the monorail
  t.File("q306_09_monorail",
    "ep1\\localization\\*\\subtitles\\quest\\q306\\q306_09_monorail.json");
  // Reed's deal on the phone
  t.Node(2010)
    .Opt(3730243413033672716ul, -1, 0)
    .Opt(3730243426941984776ul, -1, 0)
    .Opt(3730244892213698560ul, 0, 0)
    .Opt(3730243441018069000ul, 0, 0)
    .Opt(3730243454842494984ul, 0, 0);

  // The Killing Moon (q306, Phantom Liberty, path with Songbird), Reed at the launch pad
  t.File("q306_10_finale",
    "ep1\\localization\\*\\subtitles\\quest\\q306\\q306_10_finale.json");
  t.Node(284)
    .Opt(3072295559170076676ul, 0, 0)
    .Opt(3072297029676281856ul, 0, 0)
    .Opt(3277137562274459648ul, -1, 0);
  t.Node(2347)
    .Opt(3334353666702393360ul, 0, 0)
    .Opt(3334353666702393344ul, 1, 0);
  t.Node(2349)
    .Opt(3334353666769502224ul, 0, 0)
    .Opt(3334353666769502208ul, 0, 0)
    .Opt(3334353666786279436ul, 0, 0)
    .Opt(3334354433354055680ul, 1, 0);
  t.Node(2387)
    .Opt(3334364740168269840ul, 0, 0)
    .Opt(3334364740302487584ul, -1, 0)
    .Opt(3334364740185047040ul, -1, 0)
    .Opt(3334364740168269824ul, 1, 0);
  t.Node(2389)
    .Opt(3334364740302487568ul, 0, 0)
    .Opt(3334364740302487584ul, -1, 0)
    .Opt(3334364740185047040ul, -1, 0)
    .Opt(3334364740302487552ul, 1, 0);
  t.Node(3724)
    .Opt(3334364740302487584ul, -1, 0)
    .Opt(3507314744397045760ul, -1, 0)
    .Opt(3334364740302487552ul, 1, 0);
  t.Node(2438)
    .Opt(3334389974946627584ul, 0, 0)
    .Opt(3334390150587301888ul, 0, 0)
    .Opt(3334390317134725120ul, 0, 0)
    .Opt(3334386975062966272ul, 0, 0)
    .Opt(3334386975062966288ul, 0, 0)
    .Opt(3334386975079743512ul, 1, 0);
  t.Node(2448)
    .Opt(3334386981790629896ul, 0, 0)
    .Opt(3334386981790629912ul, 0, 0)
    .Opt(3334386981773852672ul, 1, 0);
  t.Node(2462)
    .Opt(3334386994876858368ul, 0, 0)
    .Opt(3334386994893635584ul, 0, 0)
    .Opt(3334535571284508672ul, 1, 0);
  t.Node(2502)
    .Opt(3334412790735650816ul, 0, 0)
    .Opt(3334412790752428072ul, 0, 0)
    .Opt(3334416647867940864ul, 1, 0);
  t.Node(2510)
    .Opt(3334412797798858768ul, 0, 0)
    .Opt(3334412797798858752ul, 0, 0)
    .Opt(3334428109592150016ul, 1, 0);
  t.Node(3663)
    .Opt(3489689138809446400ul, 0, 0)
    .Opt(3483953492715282436ul, -1, 0)
    .Opt(3483954687739600896ul, -1, 0)
    .Opt(3489704519741644800ul, 0, 0)
    .Opt(3489704658086567936ul, 0, 0)
    .Opt(3734630111351988224ul, 1, 0);
  // not marked: V has already given in here, but the answers read like node 3663
  t.Node(3370)
    .Opt(3482809081834938372ul, 0, 0)
    .Opt(3484290704841547776ul, 0, 0)
    .Opt(3484296345140240384ul, 0, 0);
  // not marked: as above
  t.Node(5451)
    .Opt(3785416710557589516ul, 0, 0)
    .Opt(3785416739246628872ul, 0, 0)
    .Opt(3785416767717564424ul, 0, 0)
    .Opt(3785416795886510088ul, 0, 0)
    .Opt(3785416824558772232ul, 0, 0);
}
