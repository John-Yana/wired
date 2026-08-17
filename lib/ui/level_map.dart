import 'package:flutter/material.dart';

import '../data/level.dart';
import '../data/progress.dart';

class LevelMap extends StatefulWidget {
  const LevelMap({
    super.key,
    required this.levels,
    required this.currentIndex,
    required this.maxUnlocked,
  });

  final List<Level> levels;
  final int currentIndex;
  final int maxUnlocked;

  @override
  State<LevelMap> createState() => _LevelMapState();
}

class _LevelMapState extends State<LevelMap> {
  Map<int, int>? stars;

  @override
  void initState() {
    super.initState();
    Progress.allStars(widget.levels).then((v) {
      if (mounted) setState(() => stars = v);
    });
  }

  @override
  Widget build(BuildContext context) {
    final grouped = <int, List<(int, Level)>>{};
    for (var i = 0; i < widget.levels.length; i++) {
      grouped
          .putIfAbsent(widget.levels[i].chapter, () => [])
          .add((i, widget.levels[i]));
    }
    final total = stars?.values.fold<int>(0, (a, b) => a + b) ?? 0;

    return Container(
      height: MediaQuery.sizeOf(context).height * .91,
      padding: EdgeInsets.fromLTRB(
          16, 18, 16, 16 + MediaQuery.viewPaddingOf(context).bottom),
      decoration: const BoxDecoration(
        color: Color(0xFF0B1220),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(children: [
        Row(children: [
          const Expanded(
            child: Text('Levels',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
          ),
          _pill('★ $total', const Color(0xFFFFD166)),
          const SizedBox(width: 8),
          IconButton(
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.close),
          ),
        ]),
        const SizedBox(height: 5),
        Expanded(
          child: stars == null
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  children: [
                    for (final entry in grouped.entries) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(3, 14, 3, 8),
                        child: Row(children: [
                          Text('CHAPTER ${entry.key}',
                              style: const TextStyle(
                                color: Color(0xFF7C89A8),
                                fontSize: 10.5,
                                letterSpacing: 2,
                                fontWeight: FontWeight.w900,
                              )),
                          const Expanded(child: Divider(indent: 12)),
                        ]),
                      ),
                      GridView.count(
                        crossAxisCount: 5,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        mainAxisSpacing: 8,
                        crossAxisSpacing: 8,
                        children: [
                          for (final item in entry.value)
                            _tile(item.$1, item.$2),
                        ],
                      ),
                    ],
                  ],
                ),
        ),
      ]),
    );
  }

  Widget _tile(int index, Level level) {
    final score = stars![level.id] ?? 0;
    final unlocked = index <= widget.maxUnlocked || score > 0;
    final current = index == widget.currentIndex;
    return Material(
      color: score > 0
          ? const Color(0xFF0C332C)
          : current
              ? const Color(0xFF102D3A)
              : const Color(0xFF0A1120),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: current
              ? const Color(0xFF00E5FF)
              : score > 0
                  ? const Color(0xFF36D6A0)
                  : const Color(0xFF1B2740),
          width: current ? 2 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: unlocked ? () => Navigator.pop(context, index) : null,
        child: Opacity(
          opacity: unlocked ? 1 : .32,
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text('${index + 1}',
                style:
                    const TextStyle(fontSize: 14, fontWeight: FontWeight.w900)),
            const SizedBox(height: 3),
            Text(score == 0 ? '· · ·' : '${'★' * score}${'☆' * (3 - score)}',
                style: TextStyle(
                  color: score == 0
                      ? const Color(0xFF46536E)
                      : const Color(0xFFFFD166),
                  fontSize: 9,
                  letterSpacing: -1,
                )),
          ]),
        ),
      ),
    );
  }

  Widget _pill(String text, Color colour) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          color: const Color(0xFF0A1120),
          borderRadius: BorderRadius.circular(30),
          border:
              const Border.fromBorderSide(BorderSide(color: Color(0xFF1B2740))),
        ),
        child: Text(text,
            style: TextStyle(
                color: colour, fontWeight: FontWeight.w900, fontSize: 12)),
      );
}
