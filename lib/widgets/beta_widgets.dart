import 'package:flutter/material.dart';
import '../theme/tokens.dart';
import 'shared_widgets.dart';

/// Small gold "BETA" pill. Tappable when [onTap] is given.
class BetaBadge extends StatelessWidget {
  static const _gold = Color(0xFFC4945A);

  final VoidCallback? onTap;

  const BetaBadge({super.key, this.onTap});

  @override
  Widget build(BuildContext context) {
    final pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        color: _gold.withValues(alpha: 0.18),
        border: Border.all(color: _gold.withValues(alpha: 0.4)),
      ),
      child: Text(
        'BETA',
        style: AppTypography.lato700(11, _gold, letterSpacing: 0.9),
      ),
    );
    if (onTap == null) return pill;
    return Semantics(
      button: true,
      label: 'About the beta',
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: pill,
      ),
    );
  }
}

/// "You're invited · Beta" block shown above the private letters in the Me tab.
class BetaInviteCard extends StatelessWidget {
  final AppTokens t;

  const BetaInviteCard({super.key, required this.t});

  @override
  Widget build(BuildContext context) {
    return AppCard(
      t: t,
      margin: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            "YOU'RE INVITED · BETA",
            style: AppTypography.sectionLabel(t.gold),
          ),
          const SizedBox(height: 8),
          Text(
            "You're one of the first mothers to try Me Time Club. Thank you for helping us build a community that starts with you.",
            style: AppTypography.lato400(14, t.text, height: 1.5),
          ),
          const SizedBox(height: 14),
          Text(
            'YOURS TO ENJOY NOW',
            style: AppTypography.sectionLabel(t.green),
          ),
          const SizedBox(height: 6),
          _bullet('Daily page and check-ins with Chamomile', t.green),
          _bullet('Journal, calendar and memories', t.green),
          _bullet('Gentle reads, a corner outside motherhood', t.green),
          _bullet('The Circle', t.green),
          const SizedBox(height: 14),
          Text(
            "WHAT'S COMING NEXT",
            style: AppTypography.sectionLabel(t.accent),
          ),
          const SizedBox(height: 6),
          _bullet(
            'Paid plans, with longer memory and deeper Chamomile conversations',
            t.accent.withValues(alpha: 0.6),
          ),
          _bullet(
            "We'll always tell you before anything changes",
            t.accent.withValues(alpha: 0.6),
          ),
        ],
      ),
    );
  }

  Widget _bullet(String text, Color dot) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 6,
            height: 6,
            margin: const EdgeInsets.only(top: 7, right: 10),
            decoration: BoxDecoration(shape: BoxShape.circle, color: dot),
          ),
          Expanded(
            child: Text(
              text,
              style: AppTypography.lato400(13.5, t.text, height: 1.5),
            ),
          ),
        ],
      ),
    );
  }
}
