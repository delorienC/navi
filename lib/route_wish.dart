/// What the driver wants of a route.
enum RouteWish {
  fastest,
  shortest,

  /// Few lights, few turns and bends, big roads.
  easy,

  /// Little fuel; estimated, without hills.
  economical,

  /// Country roads with little town, and only what is seen from the car or
  /// from a halt right at the road; estimated.
  scenic,

  /// Past castles, old towns and views, also with a walk; estimated.
  outing;

  /// The four that always have an answer; the two [nice] ones may have none.
  static const plain = [fastest, shortest, easy, economical];
  static const nice = [scenic, outing];
  bool get isNice => nice.contains(this);
}
