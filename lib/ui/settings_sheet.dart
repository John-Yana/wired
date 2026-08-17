import 'package:flutter/material.dart';

class SettingsResult {
  const SettingsResult({
    required this.timed,
    required this.multiplier,
    required this.sound,
    required this.personalisedAds,
  });
  final bool timed;
  final double multiplier;
  final bool sound;
  final bool personalisedAds;
}

/// Prototype-matching Settings card: campaign clock, clock generosity, sound
/// and the privacy choice required by a mediated ad stack.
class SettingsSheet extends StatefulWidget {
  const SettingsSheet({
    super.key,
    required this.timed,
    required this.multiplier,
    required this.sound,
    required this.personalisedAds,
  });

  final bool timed;
  final double multiplier;
  final bool sound;
  final bool personalisedAds;

  @override
  State<SettingsSheet> createState() => _SettingsSheetState();
}

class _SettingsSheetState extends State<SettingsSheet> {
  late bool timed = widget.timed;
  late double multiplier = widget.multiplier;
  late bool sound = widget.sound;
  late bool personalised = widget.personalisedAds;

  @override
  Widget build(BuildContext context) => Container(
        constraints:
            BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .90),
        padding: EdgeInsets.fromLTRB(
            18, 20, 18, 20 + MediaQuery.viewPaddingOf(context).bottom),
        decoration: const BoxDecoration(
          color: Color(0xFF0B1220),
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('Settings',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
            const SizedBox(height: 4),
            const Text('Tune how the campaign plays.',
                style: TextStyle(color: Color(0xFF7C89A8), fontSize: 12.5)),
            const SizedBox(height: 18),
            _toggle(
              icon: Icons.timer_outlined,
              title: 'Timed Mode',
              subtitle: timed
                  ? 'On — finish before the clock runs out'
                  : 'Off — take as long as you like',
              value: timed,
              onChanged: (v) => setState(() => timed = v),
            ),
            if (timed) ...[
              const Padding(
                padding: EdgeInsets.fromLTRB(8, 12, 8, 9),
                child: Text(
                    'The clock starts on your first move, not when the board opens. Running out never locks the level.',
                    style: TextStyle(
                        color: Color(0xFF91A0BD), fontSize: 12, height: 1.35)),
              ),
              SegmentedButton<double>(
                segments: const [
                  ButtonSegment(value: .75, label: Text('Tight')),
                  ButtonSegment(value: 1, label: Text('Normal')),
                  ButtonSegment(value: 1.5, label: Text('Relaxed')),
                ],
                selected: {multiplier},
                onSelectionChanged: (s) => setState(() => multiplier = s.first),
              ),
              const SizedBox(height: 12),
            ],
            _toggle(
              icon: sound ? Icons.music_note : Icons.music_off,
              title: 'Sound',
              subtitle: sound ? 'On' : 'Off',
              value: sound,
              onChanged: (v) => setState(() => sound = v),
            ),
            _toggle(
              icon: Icons.ads_click,
              title: 'Personalised ads',
              subtitle: personalised
                  ? 'Use activity to improve ad relevance'
                  : 'Use less-personalised ads',
              value: personalised,
              onChanged: (v) => setState(() => personalised = v),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(8, 2, 8, 14),
              child: Text(
                'Your choice is passed to the mediation partners. It can be changed here at any time.',
                style: TextStyle(
                    color: Color(0xFF71809D), fontSize: 10.5, height: 1.35),
              ),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(
                context,
                SettingsResult(
                  timed: timed,
                  multiplier: multiplier,
                  sound: sound,
                  personalisedAds: personalised,
                ),
              ),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(49),
                backgroundColor: const Color(0xFF00E5FF),
                foregroundColor: const Color(0xFF06121F),
              ),
              child: const Text('Done',
                  style: TextStyle(fontWeight: FontWeight.w900)),
            ),
          ]),
        ),
      );

  Widget _toggle({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Material(
          color: const Color(0xFF0A1120),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(15),
            side: const BorderSide(color: Color(0xFF1B2740)),
          ),
          child: SwitchListTile(
            value: value,
            onChanged: onChanged,
            secondary: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: const Color(0xFF11233A),
                borderRadius: BorderRadius.circular(11),
              ),
              child: Icon(icon, color: const Color(0xFF00E5FF), size: 21),
            ),
            title: Text(title,
                style: const TextStyle(fontWeight: FontWeight.w800)),
            subtitle: Text(subtitle,
                style:
                    const TextStyle(color: Color(0xFF7C89A8), fontSize: 11.5)),
          ),
        ),
      );
}
