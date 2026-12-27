import 'package:material_ui/material_ui.dart';

import '../logic/road_data.dart';
import '../texts_road_data.dart';

/// What to show about loading right now; null if nothing. [land] is the state's
/// name, [running] true while it is being loaded.
({String text, String semantics, String land, bool running})? roadDataStatus(RoadData data) {
  final news = data.news;
  final told = news?.state;
  if (news != null && told != null) {
    final land = data.nameOf(told);
    final text = switch (news.news) {
      RoadNews.done => RoadDataTexts.done(land),
      RoadNews.updated => RoadDataTexts.updateLoadedBanner,
      RoadNews.interrupted => RoadDataTexts.interrupted(land),
      RoadNews.corrupt => RoadDataTexts.corrupt(land),
      RoadNews.failed => RoadDataTexts.failed(land),
      RoadNews.declined => RoadDataTexts.consentNoBanner,
    };
    return (text: text, semantics: text, land: land, running: false);
  }
  final loading = data.loading;
  if (loading == null) return null;
  final land = data.nameOf(loading);
  return (
    text: RoadDataTexts.loading(land),
    semantics: RoadDataTexts.loadingSemantics(land),
    land: land,
    running: true,
  );
}

/// The line under the route summary while a state is loaded: text, thin
/// bar and a button to stop.
class RoadDataLine extends StatelessWidget {
  const RoadDataLine({super.key});

  @override
  Widget build(BuildContext context) {
    final data = RoadData.instance;
    return ListenableBuilder(
      listenable: data,
      builder: (context, _) {
        final status = roadDataStatus(data);
        if (status == null) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(
            children: [
              const Icon(Icons.download, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Semantics(label: status.semantics, excludeSemantics: true, child: Text(status.text)),
                    if (status.running)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: LinearProgressIndicator(value: data.progress, minHeight: 4),
                      ),
                  ],
                ),
              ),
              if (status.running)
                Semantics(
                  label: RoadDataTexts.cancelSemantics(status.land),
                  button: true,
                  excludeSemantics: true,
                  child: IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: RoadDataTexts.cancel,
                    onPressed: data.cancel,
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
