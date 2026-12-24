/// What the driver wants of a route.
enum RouteWish {
  fastest,
  shortest,

  /// Few lights, few turns and bends, big roads.
  easy,

  /// Little fuel; estimated, without hills.
  economical,

  /// Views and nice places that fit the time of day; estimated.
  scenic;

  /// The four that always have an answer; the scenic one may have none.
  static const plain = [fastest, shortest, easy, economical];
}
