import 'package:flutter/material.dart';

abstract final class BlackDiamond {
  static const name = '黑鑽級';
  static const charcoal = Color(0xFF191C23);
  static const champagne = Color(0xFFFFDF9F);
  static const edge = Color(0xFFC8A365);
  static const text = Color(0xFFFFF9EB);
  static const surface = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF353A46), charcoal, Color(0xFF232730)],
    stops: [0, .55, 1],
  );
}

// Each gift tier uses the same palette in the overview, filters and family cards.
class GiftPalette {
  final Color surface, tint, ink, edge, accent, onAccent;
  final IconData icon;
  const GiftPalette(
    this.surface,
    this.tint,
    this.ink,
    this.edge,
    this.accent,
    this.onAccent,
    this.icon,
  );

  static const silver = GiftPalette(
    Color(0xFFDDE3EC),
    Color(0xFFF2F4F8),
    Color(0xFF374356),
    Color(0xFF9EABBE),
    Color(0xFF4B596F),
    Colors.white,
    Icons.shield_outlined,
  );
  static const gold = GiftPalette(
    Color(0xFFFFE3A1),
    Color(0xFFFFF6E1),
    Color(0xFF734400),
    Color(0xFFD6A035),
    Color(0xFF895100),
    Colors.white,
    Icons.workspace_premium_outlined,
  );
  static const platinum = GiftPalette(
    Color(0xFFBAE9F6),
    Color(0xFFE6F7FC),
    Color(0xFF0B506F),
    Color(0xFF66B4CC),
    Color(0xFF086189),
    Colors.white,
    Icons.auto_awesome_outlined,
  );
  static const diamond = GiftPalette(
    BlackDiamond.charcoal,
    Color(0xFFFFF8E9),
    BlackDiamond.champagne,
    BlackDiamond.edge,
    BlackDiamond.charcoal,
    BlackDiamond.champagne,
    Icons.diamond_outlined,
  );
  static const byName = {
    '銀級': silver,
    '金級': gold,
    '白金級': platinum,
    BlackDiamond.name: diamond,
  };
  static GiftPalette of(String tier) => byName[tier] ?? silver;

  RoundedRectangleBorder get border => RoundedRectangleBorder(
    side: BorderSide(color: edge),
    borderRadius: BorderRadius.circular(18),
  );
  LinearGradient get gradient => this == diamond
      ? BlackDiamond.surface
      : LinearGradient(
          colors: [surface, tint],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        );
}

class GiftBadge extends StatelessWidget {
  final String tier;
  const GiftBadge(this.tier, {super.key});
  @override
  Widget build(BuildContext context) {
    final p = GiftPalette.of(tier);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: p.gradient,
        border: Border.all(color: p.edge),
        borderRadius: BorderRadius.circular(30),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(p.icon, size: 17, color: p.ink),
            const SizedBox(width: 5),
            Text(
              tier,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                letterSpacing: .5,
                color: p.ink,
                decoration: TextDecoration.none,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
