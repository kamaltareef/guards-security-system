import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guards_security_system/app/shell.dart';
import 'package:guards_security_system/data/mock/mock_backend.dart';
import 'package:guards_security_system/data/mock/mock_network.dart';
import 'package:guards_security_system/features/reports/models.dart';
import 'package:guards_security_system/features/reports/photos.dart';
import 'package:image/image.dart' as img;

import 'app_harness.dart';

// מסך הדיווח מול השרת המדומה, כשומר לדוגמה (`000000026`).

final _png = img.encodePng(img.Image(width: 4, height: 3));

class _FakePhotos implements PhotoSource {
  int galleryCount = 1;
  int? lastLimit;

  @override
  Future<Uint8List?> camera() async => _png;

  @override
  Future<List<Uint8List>> gallery(int limit) async {
    lastLimit = limit;
    return List.filled(galleryCount, _png);
  }
}

typedef _App = ({MockBackend backend, MockNetwork network, _FakePhotos photos});

Future<_App> _open(
  WidgetTester tester, {
  Future<DraftPhoto> Function(Uint8List)? compress,
}) async {
  final photos = _FakePhotos();
  final backend = await pumpApp(
    tester,
    idNumber: '000000026',
    overrides: [
      photoSourceProvider.overrideWithValue(photos),
      compressPhotoProvider.overrideWithValue(
        compress ?? (b) async => DraftPhoto(bytes: b, w: 4, h: 3),
      ),
    ],
  );
  await tester.tap(find.text('דיווח'));
  await tester.pumpAndSettle();
  return (
    backend: backend,
    network: backend.network as MockNetwork,
    photos: photos,
  );
}

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, String type) =>
    _tap(tester, find.byKey(Key('type-$type')));

Future<void> _addFromGallery(WidgetTester tester) async {
  await _tap(tester, find.byKey(const Key('add-photo')));
  await _tap(tester, find.byKey(const Key('photo-from-gallery')));
}

Future<void> _send(WidgetTester tester) =>
    _tap(tester, find.byKey(const Key('report-send')));

String _error(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const Key('report-error'))).data!;

void main() {
  testWidgets('before a type is chosen there is only the type grid', (
    tester,
  ) async {
    await _open(tester);
    expect(find.text('דיווח חדש'), findsOneWidget);
    expect(find.text('השם שלך והשעה נרשמים אוטומטית.'), findsOneWidget);
    expect(find.byKey(const Key('report-send')), findsNothing);
    expect(find.byKey(const Key('add-photo')), findsNothing);
  });

  testWidgets('the fields follow the type', (tester) async {
    await _open(tester);
    await _type(tester, 'close');
    expect(find.text('תמונות'), findsOneWidget);
    expect(find.text('אזעקה נדרכה'), findsOneWidget);
    expect(find.text('הערה (רשות)'), findsOneWidget);

    await _type(tester, 'open');
    expect(find.text('אזעקה נוטרלה'), findsOneWidget);

    // סיור עובר לדף הסיור (FR-43.17): בלי שדות ובלי שליחה.
    await _type(tester, 'patrol');
    expect(find.byKey(const Key('patrol-panel')), findsOneWidget);
    expect(find.byKey(const Key('add-photo')), findsNothing);
    expect(find.byKey(const Key('alarm')), findsNothing);
    expect(find.byKey(const Key('report-send')), findsNothing);

    await _type(tester, 'incident');
    expect(find.text('תמונות (רשות)'), findsOneWidget);
    expect(find.text('הערה'), findsOneWidget);
    expect(find.text('מה קרה ואיפה?'), findsOneWidget);

    await _type(tester, 'problem');
    expect(find.text('מה הבעיה?'), findsOneWidget);
    expect(
      find.text('מה לא תקין ואיפה? (למשל: שער 2 לא נסגר עד הסוף)'),
      findsOneWidget,
    );
  });

  testWidgets('every validation message, and a type change clears it', (
    tester,
  ) async {
    await _open(tester);
    await _type(tester, 'close');
    await _send(tester);
    expect(_error(tester), 'צריך לצרף לפחות תמונה אחת של השערים.');

    await _addFromGallery(tester);
    await _tap(tester, find.byKey(const Key('alarm')));
    await _send(tester);
    expect(_error(tester), 'צריך לבחור איך האזעקה נדרכה.');

    await _type(tester, 'incident');
    expect(_error(tester), '');
    await _send(tester);
    expect(_error(tester), 'צריך לכתוב מה קרה.');

    await _type(tester, 'problem');
    await _send(tester);
    expect(_error(tester), 'צריך לכתוב מה הבעיה.');
  });

  testWidgets('close with alarm: sent, the task is marked, the form resets', (
    tester,
  ) async {
    final app = await _open(tester);
    await _type(tester, 'close');
    await _addFromGallery(tester);
    await _tap(tester, find.byKey(const Key('alarm')));
    await _tap(tester, find.byKey(const Key('alarm-house2')));
    await tester.enterText(find.byKey(const Key('report-note')), ' הכול סגור ');
    await _send(tester);

    expect(
      find.text('הדיווח נשלח, "סגירת שערים" סומן בצ\'ק ליסט'),
      findsOneWidget,
    );
    expect(find.byKey(const Key('report-send')), findsNothing);
    final doc = app.backend.reportsOnServer.values.single;
    expect(doc['type'], 'close');
    expect(doc['alarm'], true);
    expect(doc['alarmMode'], 'house2');
    expect(doc['note'], 'הכול סגור');
    expect(doc['photos'], hasLength(1));
    expect(app.backend.checksOnServer.values.single['itemId'], 'close');
  });

  testWidgets('a second close does not mark the task again', (tester) async {
    final app = await _open(tester);
    await _type(tester, 'close');
    await _addFromGallery(tester);
    await _send(tester);
    expect(
      find.text('הדיווח נשלח, "סגירת שערים" סומן בצ\'ק ליסט'),
      findsOneWidget,
    );

    await _type(tester, 'close');
    await _addFromGallery(tester);
    await _send(tester);
    expect(find.text('הדיווח נשלח'), findsOneWidget);
    expect(app.backend.reportsOnServer, hasLength(2));
    expect(app.backend.checksOnServer, hasLength(1));
  });

  testWidgets('offline with a photo: saved on the phone, sent later', (
    tester,
  ) async {
    final app = await _open(tester);
    app.network.online = false;
    await _type(tester, 'open');
    await _addFromGallery(tester);
    await _send(tester);
    expect(
      find.text('אין קליטה. הדיווח נשמר בטלפון ויישלח כשתחזור'),
      findsOneWidget,
    );
    expect(find.textContaining('· אין קליטה'), findsOneWidget);
    expect(app.backend.reportsOnServer, isEmpty);

    // כשהקליטה חוזרת, המעטפת שולחת את התור לבד.
    app.network.online = true;
    await tester.pumpAndSettle();
    expect(find.textContaining('· אין קליטה'), findsNothing);
    expect(app.backend.reportsOnServer, hasLength(1));
    expect(app.backend.photosOnServer, hasLength(1));
  });

  testWidgets('the queue is retried every minute', (tester) async {
    final app = await _open(tester);
    await _type(tester, 'open');
    await _addFromGallery(tester);
    // יש רשת אבל השרת לא עונה: הכתיבה נתקעת, ואחרי דקה מוותרים.
    app.backend.serverReachable = false;
    await tester.tap(find.byKey(const Key('report-send')));
    await tester.pump();
    expect(find.text('שולח…'), findsOneWidget);
    await tester.pump(const Duration(seconds: 61));
    await tester.pumpAndSettle();
    expect(
      find.text('אין קליטה. הדיווח נשמר בטלפון ויישלח כשתחזור'),
      findsOneWidget,
    );

    // השרת חוזר, ובלי שום אירוע של רשת, הניסיון של כל דקה שולח.
    app.backend.serverReachable = true;
    await tester.pumpAndSettle();
    expect(app.backend.reportsOnServer, isEmpty);
    await tester.pump(const Duration(minutes: 1));
    await tester.pumpAndSettle();
    expect(app.backend.reportsOnServer, hasLength(1));
  });

  testWidgets('signing out with a write that was not sent asks too', (
    tester,
  ) async {
    final app = await _open(tester);
    app.network.online = false;
    await _type(tester, 'problem');
    await tester.enterText(find.byType(TextField).first, 'נורה שרופה');
    await _send(tester);

    await tester.tap(find.byKey(const Key('sign-out')));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'יש פרטים ששמרת ועוד לא נשלחו. יציאה תמחק אותם מהטלפון. '
        'לצאת בכל זאת?',
      ),
      findsOneWidget,
    );
    await _tap(tester, find.byKey(const Key('confirm-ok')));
    app.network.online = true;
    await tester.pumpAndSettle();
    expect(app.backend.reportsOnServer, isEmpty);
  });

  testWidgets('signing out waits for a slow server, and then does not ask', (
    tester,
  ) async {
    final app = await _open(tester);
    app.backend.serverReachable = false;
    await _type(tester, 'problem');
    await tester.enterText(find.byType(TextField).first, 'נורה שרופה');
    final send = find.byKey(const Key('report-send'));
    await tester.ensureVisible(send);
    await tester.pumpAndSettle();
    await tester.tap(send);
    await tester.pump();
    await tester.tap(find.byKey(const Key('sign-out')));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('רגע, שולחים את מה שנשאר…'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    app.backend.serverReachable = true;
    await tester.pumpAndSettle();
    expect(find.text('דיווח חדש'), findsNothing);
    expect(app.backend.reportsOnServer, hasLength(1));
  });

  test('what signing out deletes', () {
    expect(unsentText(reports: 0, other: false), isNull);
    expect(
      unsentText(reports: 2, other: true),
      'יש 2 דיווחים עם תמונות ופרטים נוספים שעוד לא נשלחו. '
      'יציאה תמחק אותם מהטלפון. לצאת בכל זאת?',
    );
  });

  testWidgets('signing out with queued reports asks first, then clears', (
    tester,
  ) async {
    final app = await _open(tester);
    app.network.online = false;
    await _type(tester, 'open');
    await _addFromGallery(tester);
    await _send(tester);

    await _tap(tester, find.byKey(const Key('sign-out')));
    expect(
      find.text(
        'יש דיווח אחד עם תמונות שעוד לא נשלחו. יציאה תמחק אותם מהטלפון. '
        'לצאת בכל זאת?',
      ),
      findsOneWidget,
    );
    await _tap(tester, find.byKey(const Key('confirm-cancel')));
    expect(find.text('דיווח חדש'), findsOneWidget);

    await _tap(tester, find.byKey(const Key('sign-out')));
    await _tap(tester, find.byKey(const Key('confirm-ok')));
    expect(find.text('דיווח חדש'), findsNothing);

    // הדיווח נמחק מהטלפון, ולא יישלח גם כשהקליטה חוזרת.
    app.network.online = true;
    await tester.pumpAndSettle();
    expect(app.backend.reportsOnServer, isEmpty);
  });

  testWidgets('signing out with an empty queue does not ask', (tester) async {
    await _open(tester);
    await _tap(tester, find.byKey(const Key('sign-out')));
    expect(find.byKey(const Key('confirm-ok')), findsNothing);
    expect(find.text('דיווח חדש'), findsNothing);
  });

  testWidgets('offline without photos: queued by the cache, sent later', (
    tester,
  ) async {
    final app = await _open(tester);
    app.network.online = false;
    await _type(tester, 'problem');
    await tester.enterText(find.byKey(const Key('report-note')), 'נורה שרופה');
    await _send(tester);
    expect(
      find.text('אין קליטה. הדיווח נשמר בטלפון ויישלח כשתחזור'),
      findsOneWidget,
    );
    app.network.online = true;
    await tester.pumpAndSettle();
    expect(app.backend.reportsOnServer, hasLength(1));
  });

  testWidgets('switching to patrol drops the photos (bug 1)', (tester) async {
    final app = await _open(tester);
    await _type(tester, 'close');
    await _addFromGallery(tester);
    expect(find.byKey(const Key('remove-photo-0')), findsOneWidget);
    await _type(tester, 'patrol');
    await _type(tester, 'close');
    expect(find.byKey(const Key('remove-photo-0')), findsNothing);
    expect(app.backend.reportsOnServer, isEmpty);
  });

  testWidgets('switching between close and open resets the alarm (bug 6)', (
    tester,
  ) async {
    await _open(tester);
    await _type(tester, 'close');
    await _tap(tester, find.byKey(const Key('alarm')));
    expect(find.byKey(const Key('alarm-full')), findsOneWidget);
    await _type(tester, 'open');
    await _type(tester, 'close');
    expect(find.byKey(const Key('alarm-full')), findsNothing);
  });

  testWidgets('a photo can be removed', (tester) async {
    await _open(tester);
    await _type(tester, 'incident');
    await _addFromGallery(tester);
    await _addFromGallery(tester);
    expect(find.byKey(const Key('remove-photo-1')), findsOneWidget);
    await _tap(tester, find.byKey(const Key('remove-photo-1')));
    expect(find.byKey(const Key('remove-photo-1')), findsNothing);
    expect(find.byKey(const Key('remove-photo-0')), findsOneWidget);
  });

  testWidgets('at most 15 photos', (tester) async {
    final app = await _open(tester);
    await _type(tester, 'incident');
    app.photos.galleryCount = 17;
    await _addFromGallery(tester);
    expect(app.photos.lastLimit, 15);
    expect(find.text('אפשר לצרף עד 15 תמונות'), findsOneWidget);
    expect(find.byKey(const Key('remove-photo-14')), findsOneWidget);
    expect(find.byKey(const Key('remove-photo-15')), findsNothing);
    expect(find.byKey(const Key('add-photo')), findsNothing);
  });

  testWidgets('a photo that fails to load gets a message', (tester) async {
    await _open(
      tester,
      compress: (_) async => throw const PhotoFailure('bad image'),
    );
    await _type(tester, 'incident');
    await _addFromGallery(tester);
    expect(find.text('לא הצלחנו לטעון את התמונה'), findsOneWidget);
    expect(find.byKey(const Key('remove-photo-0')), findsNothing);
  });

  testWidgets('the camera adds a photo', (tester) async {
    await _open(tester);
    await _type(tester, 'close');
    await _tap(tester, find.byKey(const Key('add-photo')));
    await _tap(tester, find.byKey(const Key('photo-from-camera')));
    expect(find.byKey(const Key('remove-photo-0')), findsOneWidget);
  });
}
