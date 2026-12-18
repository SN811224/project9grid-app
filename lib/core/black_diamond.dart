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

  static const cardShape = RoundedRectangleBorder(
    side: BorderSide(color: edge),
    borderRadius: BorderRadius.all(Radius.circular(18)),
  );
}

class DiamondBadge extends StatelessWidget {
  const DiamondBadge({super.key});

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: BlackDiamond.surface,
      borderRadius: BorderRadius.circular(30),
      border: Border.all(color: BlackDiamond.edge),
    ),
    child: const Padding(
      padding: EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.diamond_outlined, size: 17, color: BlackDiamond.champagne),
          SizedBox(width: 5),
          Text(
            BlackDiamond.name,
            style: TextStyle(
              color: BlackDiamond.champagne,
              fontSize: 14,
              fontWeight: FontWeight.w800,
              letterSpacing: .5,
              decoration: TextDecoration.none,
            ),
          ),
        ],
      ),
    ),
  );
}
