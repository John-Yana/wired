import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/level.dart';

/// FIRST-SIGHT EXPLANATIONS.
///
/// A briefing appears the first time a level introduces a mechanic the player
/// has never seen, and never again. Dismissing a briefing also counts as seen;
/// the player can use the permanent reference guide from Settings later.
class Mechanic {
  const Mechanic({
    required this.id,
    required this.icon,
    required this.title,
    required this.lines,
    required this.detect,
  });

  final String id;
  final String icon;
  final String title;
  final List<(String, String)> lines; // (bullet, text)
  final bool Function(Level) detect;
}

final mechanics = <Mechanic>[
  Mechanic(
    id: 'basics',
    icon: '▶',
    title: 'How to play',
    // Basics is an introduction, not a per-level help prompt.
    detect: (l) => l.id == 1,
    lines: const [
      ('1', 'Drag from each ▶ source to the circle of the same colour.'),
      (
        '2',
        'Your wires must cover EVERY square — not as many as possible. '
            'A single dark square means the puzzle is not solved.'
      ),
      ('3', "Wires can't overlap. Drag across one to cut it back."),
    ],
  ),
  Mechanic(
    id: 'blocks',
    icon: '▨',
    title: 'Blocked cells',
    detect: (l) => l.meta.blocks > 0,
    lines: const [
      (
        '▨',
        "Dark grey cells are walls. Wires can't enter them — and they "
            "don't count toward filling the board."
      ),
    ],
  ),
  Mechanic(
    id: 'inverter',
    icon: '◈',
    title: 'Switches flip your signal',
    detect: (l) => l.meta.inverters > 0,
    lines: const [
      (
        '◈',
        'A ◈ switch works like a light switch. Your signal leaves the '
            'source ON (+), and every ◈ you pass through flips it.'
      ),
      (
        '=',
        'Cross an even number of switches and you arrive +. '
            'Cross an odd number and you arrive −.'
      ),
      (
        '!',
        'Each bulb demands a specific sign. It only lights on the right '
            'one.'
      ),
    ],
  ),
  Mechanic(
    id: 'gate',
    icon: '+',
    title: 'Gates check your signal',
    detect: (l) => l.meta.gates > 0,
    lines: const [
      (
        '+',
        'A gate marked + only lets a wire through while it is carrying +. '
            'A − gate is the opposite.'
      ),
      (
        '→',
        'So it is not just HOW MANY switches you cross — it is WHERE you '
            'cross them.'
      ),
    ],
  ),
  Mechanic(
    id: 'splitter',
    icon: '⊟',
    title: 'Junction boxes split a wire',
    detect: (l) => l.meta.splitters > 0,
    lines: const [
      (
        '⊟',
        'One source, two bulbs. Run the trunk from the source into the '
            'junction box, then draw a branch out to each bulb.'
      ),
      (
        '!',
        'Both branches inherit whatever the trunk carried in, so one '
            'switch on the trunk moves BOTH bulbs at once.'
      ),
    ],
  ),
  Mechanic(
    id: 'trigger',
    icon: '◎',
    title: 'Gold triggers rewrite the board',
    detect: (l) => l.meta.triggers > 0,
    lines: const [
      (
        '◎',
        'Crossing a gold trigger changes cells somewhere else on the '
            'board — new switches appear.'
      ),
      (
        '→',
        'So the ORDER matters. Routing one wire can create what another '
            'wire needs.'
      ),
    ],
  ),
  Mechanic(
    id: 'musttool',
    icon: '!',
    title: 'This one needs a tool',
    detect: (l) => l.required != null,
    lines: const [
      (
        '!',
        'This board cannot be solved as it stands. Something is in the '
            'way.'
      ),
      (
        '⚒',
        'Open Helpers and use the right one. A wall needs the Bomb or '
            'the Breaker; a block can be shoved by the Digger; a stuck ◈ '
            'switch needs the Electrician.'
      ),
      (
        '✓',
        "You'll always be given the tool a level needs, so you can never "
            'get stuck.'
      ),
    ],
  ),
];

const _seenKey = 'rewire_seen_mechanics';

Future<List<Mechanic>> pendingFor(Level level) async {
  final prefs = await SharedPreferences.getInstance();
  final seen = prefs.getStringList(_seenKey) ?? const <String>[];
  return mechanics
      .where((m) => !seen.contains(m.id) && m.detect(level))
      .toList();
}

Future<void> markSeen(Iterable<String> ids) async {
  final prefs = await SharedPreferences.getInstance();
  final seen = (prefs.getStringList(_seenKey) ?? <String>[]).toSet()
    ..addAll(ids);
  await prefs.setStringList(_seenKey, seen.toList());
}

/// Show each pending briefing in turn, then remember them even when the
/// player dismisses the sheet without selecting the checkbox.
Future<void> showBriefings(BuildContext context, List<Mechanic> queue) async {
  for (final m in queue) {
    if (!context.mounted) return;
    final neverAgain = await showModalBottomSheet<bool>(
      context: context,
      isDismissible: true,
      enableDrag: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _Sheet(m: m),
    );
    // A briefing is first-sight guidance. Once it has been shown and closed,
    // do not interrupt later levels with the same explanation.
    await markSeen([m.id]);
    if (neverAgain != true) return;
  }
}

class _Sheet extends StatefulWidget {
  const _Sheet({required this.m});
  final Mechanic m;

  @override
  State<_Sheet> createState() => _SheetState();
}

class _SheetState extends State<_Sheet> {
  bool neverAgain = false;

  @override
  Widget build(BuildContext context) {
    final m = widget.m;
    return Container(
        padding: EdgeInsets.fromLTRB(
            20, 22, 20, 60 + MediaQuery.of(context).viewPadding.bottom),
        decoration: const BoxDecoration(
          color: Color(0xFF0B1220),
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        // A short phone in landscape, or a large system font, must not clip
        // the "Got it" button - that would trap the player behind a briefing.
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(m.icon,
                  textAlign: TextAlign.center,
                  style:
                      const TextStyle(fontSize: 34, color: Color(0xFF00E5FF))),
              const SizedBox(height: 6),
              Text(m.title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                      color: Colors.white)),
              const SizedBox(height: 16),
              for (final (bullet, text) in m.lines)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 26,
                        height: 26,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                            color: const Color(0xFF11233A),
                            borderRadius: BorderRadius.circular(8)),
                        child: Text(bullet,
                            style: const TextStyle(
                                color: Color(0xFF00E5FF),
                                fontWeight: FontWeight.w800,
                                fontSize: 13)),
                      ),
                      const SizedBox(width: 11),
                      Expanded(
                        child: Text(text,
                            style: const TextStyle(
                                color: Color(0xFFC7D3E8),
                                fontSize: 13.5,
                                height: 1.4)),
                      ),
                    ],
                  ),
                ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: neverAgain,
                onChanged: (value) =>
                    setState(() => neverAgain = value ?? false),
                activeColor: const Color(0xFF00E5FF),
                checkColor: const Color(0xFF06121F),
                title: const Text('Never show this explanation again',
                    style: TextStyle(
                        color: Color(0xFFC7D3E8),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700)),
              ),
              const SizedBox(height: 4),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(neverAgain),
                style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF00E5FF),
                    foregroundColor: const Color(0xFF06121F),
                    minimumSize: const Size.fromHeight(48)),
                child: const Text('Got it',
                    style:
                        TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
              ),
            ],
          ),
        ),
      );
  }
}

/// Permanent reference available from Settings.
Future<void> showMechanicReference(BuildContext context) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _MechanicReferenceSheet(),
  );
}

class _MechanicReferenceSheet extends StatelessWidget {
  const _MechanicReferenceSheet();

  @override
  Widget build(BuildContext context) => Container(
        constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * .88),
        padding: EdgeInsets.fromLTRB(
            18, 20, 18, 20 + MediaQuery.viewPaddingOf(context).bottom),
        decoration: const BoxDecoration(
          color: Color(0xFF0B1220),
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('How the elements work',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
              const SizedBox(height: 5),
              const Text('You can open this guide any time from Settings.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Color(0xFF8B9AB8), fontSize: 12.5)),
              const SizedBox(height: 16),
              for (final m in mechanics.skip(1)) _referenceCard(m),
              FilledButton(
                onPressed: () => Navigator.pop(context),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  backgroundColor: const Color(0xFF00E5FF),
                  foregroundColor: const Color(0xFF06121F),
                ),
                child: const Text('Close',
                    style: TextStyle(fontWeight: FontWeight.w900)),
              ),
            ],
          ),
        ),
      );

  Widget _referenceCard(Mechanic m) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: const Color(0xFF0A1120),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFF1B2740)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${m.icon}  ${m.title}',
                  style: const TextStyle(
                      color: Color(0xFF00E5FF),
                      fontSize: 14,
                      fontWeight: FontWeight.w900)),
              const SizedBox(height: 6),
              for (final line in m.lines)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text('${line.$1  } ${line.$2}',
                      style: const TextStyle(
                          color: Color(0xFFC7D3E8),
                          fontSize: 12.5,
                          height: 1.35)),
                ),
            ],
          ),
        ),
      );
}
