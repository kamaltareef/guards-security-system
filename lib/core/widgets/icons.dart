import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// האייקונים מנספח ג במפרט, כמו שהם. `exit` ו-`bolt` לא בשימוש ולא הועברו.
const pinIcons = <String, String>{
  'bell': '<svg viewBox="0 0 16 16" fill="none" stroke="#fff" stroke-width="1.6" stroke-linejoin="round"><path d="M8 2a4 4 0 0 0-4 4v3l-1.5 2h11L12 9V6a4 4 0 0 0-4-4z"/><path d="M6.5 13a1.5 1.5 0 0 0 3 0"/></svg>',
  'flame': '<svg viewBox="0 0 16 16" fill="#fff"><path d="M8 1.5c.5 2.5 3.5 3.8 3.5 7.5a3.5 3.5 0 0 1-7 0c0-2 1.2-3 1.8-4.2.4 1 .9 1.6 1.7 1.9C8.3 5.2 7.8 3.4 8 1.5z"/></svg>',
  'ext': '<svg viewBox="0 0 16 16" fill="none" stroke="#fff" stroke-width="1.6" stroke-linejoin="round"><rect x="5" y="6" width="5.5" height="8.5" rx="1.5"/><path d="M7.7 6V3.5h3.8M6 3.5h3"/></svg>',
  'gate': '<svg viewBox="0 0 16 16" fill="none" stroke="#fff" stroke-width="1.6" stroke-linecap="round"><path d="M2.5 14V3M13.5 14V3M2.5 5h11M2.5 9h11M6 5v9M10 5v9"/></svg>',
  'cam': '<svg viewBox="0 0 16 16" fill="none" stroke="#fff" stroke-width="1.6" stroke-linejoin="round"><rect x="1.5" y="5" width="9" height="6.5" rx="1"/><path d="M10.5 7.5l4-2.2v6.4l-4-2.2"/></svg>',
  'lock': '<svg viewBox="0 0 16 16" fill="none" stroke="#fff" stroke-width="1.6" stroke-linejoin="round"><rect x="3" y="7" width="10" height="7" rx="1.5"/><path d="M5.5 7V5a2.5 2.5 0 0 1 5 0v2"/></svg>',
  'unlock': '<svg viewBox="0 0 16 16" fill="none" stroke="#fff" stroke-width="1.6" stroke-linejoin="round"><rect x="3" y="7" width="10" height="7" rx="1.5"/><path d="M5.5 7V5a2.5 2.5 0 0 1 4.9-.6"/></svg>',
  'walk': '<svg viewBox="0 0 16 16" fill="none" stroke="#fff" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"><circle cx="9" cy="2.8" r="1.3"/><path d="M6 14l2-4.5 2 2V14M8 9.5l.8-3.8L11.5 8M8.8 5.7L6 7v2"/></svg>',
  'alert': '<svg viewBox="0 0 16 16" fill="none" stroke="#fff" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"><path d="M8 2L1.5 13.5h13z"/><path d="M8 6.5v3.2M8 11.6v.1"/></svg>',
  'check': '<svg viewBox="0 0 16 16" fill="none" stroke="#fff" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M3.5 8.5l3 3 6-7"/></svg>',
  'wrench': '<svg viewBox="0 0 16 16" fill="none" stroke="#fff" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"><path d="M10.5 2a3.2 3.2 0 0 0-3 4.3L2.5 11.3a1.4 1.4 0 0 0 2 2l5-5A3.2 3.2 0 0 0 14 5.5l-2 2-2-.5-.5-2 2-2a3.2 3.2 0 0 0-1-.9z"/></svg>',
  'cart': '<svg viewBox="0 0 16 16" fill="none" stroke="#fff" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"><path d="M2 3h2l1.5 7.5h7L14 5H4.5"/><circle cx="6" cy="13" r="1"/><circle cx="12" cy="13" r="1"/></svg>',
  'cannon': '<svg viewBox="0 0 16 16" fill="none" stroke="#fff" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"><path d="M3 14h6M6 14V9M4 10.5l7-5 1.5 2-7 5zM14 3v.1M12.5 1.8v.1M14.6 5.2v.1"/></svg>',
  'magnet': '<svg viewBox="0 0 16 16" fill="none" stroke="#fff" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"><path d="M3.5 2.5v6a4.5 4.5 0 0 0 9 0v-6h-3v6a1.5 1.5 0 0 1-3 0v-6zM3.5 5.5h3M9.5 5.5h3"/></svg>',
  'laser': '<svg viewBox="0 0 16 16" fill="none" stroke="#fff" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"><path d="M5 8h6" stroke-dasharray="1.5 2"/><rect x="1.5" y="5.5" width="3" height="5" rx=".8"/><rect x="11.5" y="5.5" width="3" height="5" rx=".8"/></svg>',
  'task': '<svg viewBox="0 0 16 16" fill="none" stroke="#fff" stroke-width="1.6" stroke-linejoin="round"><rect x="3" y="2.5" width="10" height="11.5" rx="1.5"/><path d="M5.5 6h5M5.5 9h5M5.5 12h3" stroke-linecap="round"/></svg>',
};

/// אייקון קו בצבע הטקסט (`currentColor` ב-Web). [paths] הוא התוכן של ה-`svg`.
class LineIcon extends StatelessWidget {
  const LineIcon(
    this.paths, {
    super.key,
    required this.size,
    required this.color,
    this.viewBox = 24,
    this.strokeWidth = 1.8,
  });

  final String paths;
  final double size;
  final Color color;
  final int viewBox;
  final double strokeWidth;

  @override
  Widget build(BuildContext context) {
    return SvgPicture.string(
      '<svg viewBox="0 0 $viewBox $viewBox" fill="none" stroke="#000" '
      'stroke-width="$strokeWidth" stroke-linecap="round" stroke-linejoin="round">'
      '$paths</svg>',
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
    );
  }
}

/// אייקונים של המעטפת, מנספח ג.
abstract final class ShellIcons {
  static const map =
      '<path d="M3 6l6-2 6 2 6-2v14l-6 2-6-2-6 2z"/><path d="M9 4v14M15 6v14"/>';
  static const report =
      '<rect x="4" y="3" width="16" height="18" rx="2"/><path d="M12 8v8M8 12h8"/>';
  static const log =
      '<path d="M8 6h12M8 12h12M8 18h12"/><circle cx="4" cy="6" r="1"/><circle cx="4" cy="12" r="1"/><circle cx="4" cy="18" r="1"/>';
  static const checklist =
      '<rect x="5" y="4" width="14" height="17" rx="2"/><path d="M9 4V3h6v1M9 12.5l2 2 4-4"/>';
  static const records =
      '<path d="M12 3l9 5-9 5-9-5z"/><path d="M3 13l9 5 9-5"/>';
  static const users =
      '<circle cx="9" cy="8" r="3.5"/><path d="M2.5 20c.5-3.5 3.2-5.5 6.5-5.5s6 2 6.5 5.5M16 4.6a3.5 3.5 0 0 1 0 6.8M18 14.8c2 .7 3.2 2.5 3.5 5.2"/>';
  static const sun =
      '<circle cx="12" cy="12" r="4"/><path d="M12 2.5v2M12 19.5v2M4.6 4.6l1.4 1.4M18 18l1.4 1.4M2.5 12h2M19.5 12h2M4.6 19.4L6 18M18 6l1.4-1.4"/>';
  static const moon =
      '<path d="M20 14.5A8 8 0 0 1 9.5 4a8 8 0 1 0 10.5 10.5z"/>';
  static const camera =
      '<path d="M4 8h3l2-3h6l2 3h3v11H4z"/><circle cx="12" cy="13" r="3.5"/>';

  /// הבחירה מהגלריה. לא במקור: שם הדפדפן מציג חלון בחירה משלו.
  static const gallery =
      '<rect x="3" y="4" width="18" height="16" rx="2"/><circle cx="9" cy="10" r="2"/><path d="M21 16l-5-5-9 9"/>';

  /// תמונה נעולה בטופס התיקון (FR-48.6). לא במקור.
  static const lock =
      '<rect x="5" y="11" width="14" height="10" rx="2"/><path d="M8 11V8a4 4 0 0 1 8 0v3"/>';

  /// הפנס בכותרת, בדף הסיור (S-31) ובמסך הסריקה (S-21). לא במקור.
  static const torch =
      '<path d="M7 3h10v4l-3 4v9a1 1 0 0 1-1 1h-2a1 1 0 0 1-1-1v-9L7 7z"/><path d="M7 7h10M12 13v2"/>';

  /// סימן QR בכפתור "סריקת נקודה" (S-20). לא במקור.
  static const qr =
      '<rect x="3" y="3" width="7" height="7" rx="1"/><rect x="14" y="3" width="7" height="7" rx="1"/><rect x="3" y="14" width="7" height="7" rx="1"/>'
      '<path d="M6.5 6.5v.01M17.5 6.5v.01M6.5 17.5v.01M14 14h3v3M21 14v.01M14 17.5V21M17.5 21H21v-3.5"/>';
}
