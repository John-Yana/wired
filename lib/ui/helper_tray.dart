import 'package:flutter/material.dart';

import '../game/board_state.dart';
import '../game/helpers.dart';

/// The tool tray.
///
/// Rows for tools that cannot act here are DIMMED but still tappable, and
/// they explain why. A disabled button swallows the tap silently, which is
/// what made the digger look broken: the player tapped it, nothing happened,
/// and a previously-armed tool then answered for the wrong target.
class HelperTray extends StatelessWidget {
  const HelperTray({
    super.key,
    required this.inventory,
    required this.state,
    required this.armed,
    required this.onArm,
    required this.onWatchAd,
  });

  final Inventory inventory;
  final BoardState state;
  final Helper? armed;
  final void Function(Helper?) onArm;
  final VoidCallback onWatchAd;

  @override
  Widget build(BuildContext context) {
    final need = state.requiredTool;

    return Container(
      // Cap the sheet and let it scroll. In landscape, or with a large system
      // font, the fixed Column overflowed by ~89px and pushed the "Watch
      // video" button off the bottom of the screen - the player could see it
      // half-cut and could not press it.
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.85,
      ),
      padding: EdgeInsets.fromLTRB(
          18, 18, 18, 60 + MediaQuery.of(context).viewPadding.bottom),
      decoration: const BoxDecoration(
        color: Color(0xFF0B1220),
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Helpers',
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: Colors.white)),
            const SizedBox(height: 4),
            Text(
              need == null
                  ? 'Pick one, then tap the square you want it used on.'
                  : 'This board needs the ${HelperInfo.byId(need)!.label}.',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12.5, color: Color(0xFF7C89A8)),
            ),
            const SizedBox(height: 12),
            for (final h in Helper.values) _row(context, h),
            const SizedBox(height: 6),
            const _Note(
                'Tools refill as you play — one of each back after every level '
                'you finish.'),
            const SizedBox(height: 10),
            FilledButton(
              onPressed: onWatchAd,
              style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF00E5FF),
                  foregroundColor: const Color(0xFF06121F),
                  minimumSize: const Size.fromHeight(46)),
              child: const Text('Watch video · +2 of any tool',
                  style: TextStyle(fontWeight: FontWeight.w800)),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Close',
                  style: TextStyle(color: Color(0xFF7C89A8), fontSize: 12.5)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(BuildContext context, Helper h) {
    final n = inventory.count(h);
    final usable = HelperEngine.usableHere(h, state);
    final off = n <= 0 || !usable;
    final selected = armed == h;

    final why = n <= 0
        ? 'None left — finish a level to get more'
        : (!usable ? 'Nothing for it to do here — needs ${h.target}' : h.blurb);

    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Opacity(
        opacity: off ? 0.45 : 1,
        child: Material(
          color: selected ? const Color(0xFF1A1008) : const Color(0xFF0A1120),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(
                color: selected
                    ? const Color(0xFFFF8A4C)
                    : const Color(0xFF1B2740),
                width: 1.5),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            // deliberately still tappable when `off` so it can explain itself
            onTap: () {
              if (off) {
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(SnackBar(content: Text(why)));
                onArm(null); // clear any stale armed tool
                return;
              }
              onArm(selected ? null : h);
              Navigator.of(context).pop();
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              child: Row(children: [
                _Icon(h),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(h.label,
                          style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: Colors.white)),
                      Text(why,
                          style: const TextStyle(
                              fontSize: 11.5, color: Color(0xFF7C89A8))),
                    ],
                  ),
                ),
                Text('$n',
                    style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFFFFD166))),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _Icon extends StatelessWidget {
  const _Icon(this.h);
  final Helper h;

  @override
  Widget build(BuildContext context) {
    final icon = switch (h) {
      Helper.bomb => Icons.bolt,
      Helper.hammer => Icons.handyman,
      Helper.sparks => Icons.electrical_services,
      Helper.fitter => Icons.agriculture,
    };
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
          color: const Color(0xFF111A2C),
          borderRadius: BorderRadius.circular(10)),
      child: Icon(icon, size: 20, color: const Color(0xFFFF8A4C)),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 20,
            height: 20,
            alignment: Alignment.center,
            decoration: BoxDecoration(
                color: const Color(0xFF11233A),
                borderRadius: BorderRadius.circular(6)),
            child: const Text('!',
                style: TextStyle(
                    fontSize: 11,
                    color: Color(0xFF00E5FF),
                    fontWeight: FontWeight.w800)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text,
                style: const TextStyle(fontSize: 12, color: Color(0xFF9FB0CC))),
          ),
        ],
      );
}
