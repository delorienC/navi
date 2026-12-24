/// What the driver wants of a route.
enum RouteWish {
  fastest,
  shortest,

  /// Few lights, few turns and bends, big roads.
  easy,

  /// Little fuel; estimated, without hills.
  economical,
}
