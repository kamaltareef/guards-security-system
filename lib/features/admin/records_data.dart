import 'dart:async';

import '../../data/repositories.dart';
import '../map/models.dart';
import '../map/sub_chips.dart';

// הלשונית "שכבות" (`RecordsView.tsx` בסעיף 5.9): סינון, קיבוץ ושמירה. בלי Flutter.

/// הסינון של הלשונית. `layers` ריק = כל השכבות.
class RecordsFilter {
  const RecordsFilter({
    this.areaId,
    this.layers = const {},
    this.hiddenSubs = const {},
  });

  /// `null` = כל האתר.
  final String? areaId;
  final Set<String> layers;
  final Set<String> hiddenSubs;

  RecordsFilter withArea(String? id) =>
      RecordsFilter(areaId: id, layers: layers, hiddenSubs: hiddenSubs);

  /// לחיצה על שכבה: בוחרת או מבטלת, ובשני הכיוונים השכבה מוצגת שלמה.
  RecordsFilter toggleLayer(Layer l) => RecordsFilter(
    areaId: areaId,
    layers: layers.contains(l.id)
        ? ({...layers}..remove(l.id))
        : {...layers, l.id},
    hiddenSubs: showWhole(hiddenSubs, l),
  );

  /// "כל השכבות": מנקה את הבחירה ואת כל ההסתרות.
  RecordsFilter allLayers() => RecordsFilter(areaId: areaId);

  RecordsFilter toggleSubs(List<SubLayer> subs) => RecordsFilter(
    areaId: areaId,
    layers: layers,
    hiddenSubs: toggleHidden(hiddenSubs, subs),
  );
}

/// הנקודות במערך שנבחר (או בכל האתר).
List<MapPoint> visiblePoints(MapData data, RecordsFilter f) => f.areaId == null
    ? data.points
    : data.points.where((p) => p.areaId == f.areaId).toList();

/// השכבות שמוצגות ברשימה.
List<Layer> shownLayers(MapData data, RecordsFilter f) => f.layers.isEmpty
    ? data.layers
    : data.layers.where((l) => f.layers.contains(l.id)).toList();

/// המספר על הצ'יפ של שכבה: לפי המערך, בלי קשר להסתרות (פער 34).
int layerCount(List<MapPoint> visible, Layer l) =>
    visible.where((p) => p.layerId == l.id).length;

/// כותרת של קבוצה ברשימה: תת-שכבה, או "ללא תת-שכבה" (`sub == null`).
typedef RecordsGroup = ({SubLayer? sub, List<MapPoint> points});

/// מה שמוצג בשכבה אחת.
typedef LayerRecords = ({
  /// המספר בכותרת: מה שמוצג אחרי ההסתרות.
  int count,
  List<RecordsGroup> groups,

  /// ההודעה כשאין מה להציג, או `null`.
  String? empty,
});

const noSubTitle = 'ללא תת-שכבה';

LayerRecords layerRecords(Layer l, List<MapPoint> visible, RecordsFilter f) {
  final all = visible.where((p) => p.layerId == l.id).toList();
  final shown =
      all
          .where((p) => p.subId == null || !f.hiddenSubs.contains(p.subId))
          .toList()
        ..sort((a, b) => compareNames(a.name, b.name));
  final groups = <RecordsGroup>[];
  for (final s in l.subs) {
    final list = shown.where((p) => p.subId == s.id).toList();
    if (list.isNotEmpty) groups.add((sub: s, points: list));
  }
  final noSub = shown.where((p) => l.sub(p.subId) == null).toList();
  if (noSub.isNotEmpty) groups.add((sub: null, points: noSub));
  String? empty;
  if (shown.isEmpty) {
    // תקלה 7: במקור "אין עדיין רשומות" גם כשכל תתי-השכבה מוסתרים.
    empty = all.isNotEmpty
        ? 'כל תתי-השכבה מוסתרים.'
        : 'אין עדיין רשומות${f.areaId == null ? '' : ' במערך הזה'}.';
  }
  return (count: shown.length, groups: groups, empty: empty);
}

/// `{מערך} · {תיאור}`.
String recordSubtitle(MapData data, MapPoint p) {
  final area = data.area(p.areaId)?.name ?? '';
  return p.desc.isEmpty ? area : '$area · ${p.desc}';
}

// ---- שמירה ומחיקה ----

enum WriteResult { sent, queued }

/// `commitWrite`: בלי קליטה Firestore לא נכשל, אלא שומר ושולח אחר כך, ולכן לא
/// מחכים לו (`queued`). עם קליטה מחכים לאישור, ואחרי [timeout] מוותרים (כמו
/// בשמירת הרשימה, תקלה 5). הכתיבה עצמה ממשיכה, ולכן מזהה הנקודה נשאר אותו
/// מזהה בניסיון הבא, ולא נוצרת נקודה כפולה.
Future<WriteResult> commitWrite(
  Future<void> write,
  NetworkStatus network, {
  Duration timeout = const Duration(minutes: 1),
}) async {
  if (!network.online) {
    write.ignore();
    return WriteResult.queued;
  }
  await write.timeout(timeout);
  return WriteResult.sent;
}

String saveMessage(WriteResult r, String name) => r == WriteResult.queued
    ? 'אין קליטה. יישמר כשתחזור'
    : '"${name.trim()}" נשמר';

String deleteMessage(WriteResult r, String name) =>
    r == WriteResult.queued ? 'אין קליטה. יימחק כשתחזור' : '"$name" נמחק';
