/// What to do after listening failed.
enum ListenReaction { retry, giveUp }

/// Decides where speech is recognised: on the phone (works without network)
/// or, only if the phone has no language pack, through the network. Short
/// disturbances never change it, and a network error goes back to the phone,
/// so a dead spot does not lock the microphone out.
class ListenChoice {
  bool onDevice = true;

  /// [error] is the error name of the speech_to_text package.
  ListenReaction failed(String error) {
    if (error == 'error_permission') return ListenReaction.giveUp;
    if (error == 'error_language_unavailable' || error == 'error_language_not_supported') {
      onDevice = false;
    } else if (error.contains('network') || error.contains('server')) {
      onDevice = true;
    }
    return ListenReaction.retry;
  }
}
