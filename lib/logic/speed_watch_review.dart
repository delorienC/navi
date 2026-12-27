part of 'speed_watch.dart';

/// What the check page after a drive reads and changes.
extension SpeedWatchReview on SpeedWatch {
  /// The stretches saved on the device, oldest first.
  List<OwnTrail> get savedTrails => _saved;

  /// The stretch of the limit in force, null if none.
  OpenTrail? get openStretch => own.active ? _trail : null;

  void swapTrails(List<OwnTrail> out, List<OwnTrail> into) => _swapSaved(out, into);

  void replaceGates(List<TownGate> gates) {
    _setGates(gates);
    _onChange();
  }
}
