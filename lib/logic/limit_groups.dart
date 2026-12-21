import 'own_limit.dart';

/// The limits the driver can pick, in steps of ten from 10 to 130 (10, 20 and
/// 40 are needed for car parks, company sites, children and sharp bends).
const List<int> limitValues = [10, 20, 30, 40, 50, 60, 70, 80, 90, 100, 110, 120, 130];

/// All values that can be picked, with the lifting sign last.
List<int> get allLimitValues => [...limitValues, liftSign];

/// True if [kmh] is a limit that can be picked (10 to 130 in steps of ten).
bool isPickableLimit(int kmh) => limitValues.contains(kmh);
