import '../services/road_class.dart';

/// The limits the driver can pick, grouped by where they apply, in the order
/// town, country road, motorway (layout by Susi): 30 for the 30 zone, then 50
/// to 130 in steps of ten. The lifting sign comes once after the groups.
const List<({RoadClass roadClass, List<int> values})> limitGroups = [
  (roadClass: RoadClass.urban, values: [30, 50]),
  (roadClass: RoadClass.rural, values: [60, 70, 80, 90, 100]),
  (roadClass: RoadClass.motorway, values: [110, 120, 130]),
];

/// All values that can be picked, without lifting.
List<int> get allLimitValues => [for (final g in limitGroups) ...g.values];
