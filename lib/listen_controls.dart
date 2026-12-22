import 'package:material_ui/material_ui.dart';

import 'theme.dart';
import 'tts_service.dart';

class ListenControls extends StatefulWidget {
  const ListenControls(this.audio, {super.key});
  final String audio;
  @override
  State<ListenControls> createState() => _ListenControlsState();
}

class _ListenControlsState extends State<ListenControls> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && tts.available) tts.speak(widget.audio);
    });
  }

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.center,
    spacing: Spacing.sm,
    runSpacing: Spacing.sm,
    children: [
      FilledButton.tonalIcon(
        onPressed: () => tts.speak(widget.audio),
        icon: const Icon(Icons.volume_up_rounded),
        label: const Text('Послушать ещё раз'),
      ),
      TextButton.icon(
        onPressed: () => tts.speak(widget.audio, slow: true),
        icon: const Icon(Icons.slow_motion_video_rounded),
        label: const Text('Медленно'),
      ),
    ],
  );
}
