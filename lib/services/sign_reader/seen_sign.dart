/// The signs besides the limits that the camera can tell apart, in the order of the
/// answers of the net (after "none of them"). [photoClass] is the number of the kind in
/// the German Traffic Sign Benchmarks, from which it was learned.
enum SeenSign {
  noOvertaking(9),
  noOvertakingTrucks(10),
  priority(11),
  priorityRoad(12),
  giveWay(13),
  stop(14),
  noEntry(17),
  danger(18),
  curveLeft(19),
  curveRight(20),
  doubleCurve(21),
  unevenRoad(22),
  skid(23),
  narrowRight(24),
  roadworks(25),
  trafficLight(26),
  pedestrians(27),
  children(28),
  ice(30),
  wildlife(31),
  allEnd(32),
  limitEnd(6),
  roundabout(40),
  noOvertakingEnd(41),
  noOvertakingTrucksEnd(42);

  const SeenSign(this.photoClass);
  final int photoClass;
}
