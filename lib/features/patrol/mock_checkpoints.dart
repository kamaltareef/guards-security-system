import '../map/mock_map_data.dart';
import 'models.dart';

// נקודות הביקורת של האתר המדומה: חמשת השערים והמצלמה הדרומית (ליד הצילרים),
// כך שהסיור עובר בכל השוליים של האתר. הקודים מומצאים וקבועים, כדי שאפשר יהיה
// להדפיס אותם ולבדוק סריקה בטלפון.

/// שם הנקודה במפה, והקוד שלה.
const mockCheckpointCodes = <String, String>{
  'שער ראשי': 'NG1:DemoGateMain00000001',
  'שער אושרה': 'NG1:DemoGateOshra0000002',
  'שער 1': 'NG1:DemoGateOne000000003',
  'שער 2': 'NG1:DemoGateTwo000000004',
  'שער 3': 'NG1:DemoGateThree0000005',
  'מצלמה דרומית': 'NG1:DemoCamSouth00000006',
};

/// `checkpoints` כמו שהם בשרת המדומה בהפעלה: מזהה הנקודה, השם וה-hash.
final mockCheckpoints = <({String id, String name, String code})>[
  for (final e in mockCheckpointCodes.entries)
    (
      id: mockMapData.points.firstWhere((p) => p.name == e.key).id,
      name: e.key,
      code: e.value,
    ),
];

/// ברקוד ההתחלה וברקוד הסיום של האתר המדומה (FR-44.13), קבועים להדפסה.
const mockMarkerCodes = <MarkerKind, String>{
  MarkerKind.start: 'NG1:DemoPatrolStart00001',
  MarkerKind.end: 'NG1:DemoPatrolEnd0000002',
};
