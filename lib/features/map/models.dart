import 'package:flutter/painting.dart';

import 'map_coords.dart';

// המודלים של המפה, בשמות השדות של המפרט (חלק 4): maps/site, areas, layers, points.

class SiteMap {
  const SiteMap({
    required this.name,
    required this.image,
    required this.width,
    required this.height,
    required this.focus,
  });

  final String name;

  /// נתיב המסמך של התמונה (`mapImages/site`). בינתיים קובץ בתוך האפליקציה.
  final String image;
  final int width;
  final int height;

  /// `{x1,y1,x2,y2}`: אזור האתר בתמונה, אליו מתמקדים ב"כל האתר".
  final ({int x1, int y1, int x2, int y2}) focus;
}

class Area {
  const Area({
    required this.id,
    required this.name,
    required this.order,
    this.poly,
  });

  final String id;
  final String name;
  final int order;

  /// `null` בשטח החיצוני.
  final List<XY>? poly;
}

class SubLayer {
  const SubLayer({
    required this.id,
    required this.name,
    this.group,
    this.color,
    this.icon,
    this.fill,
  });

  final String id;
  final String name;
  final String? group;
  final String? color;
  final String? icon;
  final String? fill;
}

class Layer {
  const Layer({
    required this.id,
    required this.name,
    required this.color,
    required this.icon,
    required this.order,
    this.subs = const [],
  });

  final String id;
  final String name;
  final String color;
  final String icon;
  final int order;
  final List<SubLayer> subs;

  SubLayer? sub(String? id) {
    for (final s in subs) {
      if (s.id == id) return s;
    }
    return null;
  }
}

class MapPoint {
  const MapPoint({
    required this.id,
    required this.areaId,
    required this.layerId,
    this.subId,
    required this.x,
    required this.y,
    required this.name,
    this.desc = '',
    this.details = const [],
    this.status,
  });

  final String id;
  final String areaId;
  final String layerId;
  final String? subId;
  final int x;
  final int y;
  final String name;
  final String desc;

  /// `{k,v}[]`.
  final List<({String k, String v})> details;

  /// `demo` / `partial`, רק מהסקריפטים.
  final String? status;

  XY get xy => XY(x, y);
}

class MapData {
  const MapData({
    required this.site,
    required this.areas,
    required this.layers,
    required this.points,
  });

  final SiteMap site;

  /// ממוינים לפי `order`.
  final List<Area> areas;
  final List<Layer> layers;
  final List<MapPoint> points;

  Area? area(String? id) {
    for (final a in areas) {
      if (a.id == id) return a;
    }
    return null;
  }

  Layer layer(String id) => layers.firstWhere((l) => l.id == id);
}

Color hexColor(String hex) =>
    Color(int.parse(hex.substring(1), radix: 16) | 0xFF000000);

/// `markerOf`: הסימון לפי תת-השכבה, ואם אין, לפי השכבה.
({Color color, String icon, Color? fill, String? subName}) markerOf(
  Layer layer,
  String? subId,
) {
  final sub = layer.sub(subId);
  return (
    color: hexColor(sub?.color ?? layer.color),
    icon: sub?.icon ?? layer.icon,
    fill: sub?.fill == null ? null : hexColor(sub!.fill!),
    subName: sub?.name,
  );
}

/// סדר נקודות: לפי סדר השכבות, ואז לפי שם.
List<MapPoint> sortPoints(MapData data, Iterable<MapPoint> points) {
  final order = {for (final l in data.layers) l.id: l.order};
  return points.toList()..sort((a, b) {
    final byLayer = (order[a.layerId] ?? 0).compareTo(order[b.layerId] ?? 0);
    return byLayer != 0 ? byLayer : a.name.compareTo(b.name);
  });
}
