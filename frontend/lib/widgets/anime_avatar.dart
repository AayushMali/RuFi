import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../core/theme.dart';

final _inrFormatter = NumberFormat.currency(locale: 'en_IN', symbol: '₹', decimalDigits: 2);

String formatInr(double amount) => _inrFormatter.format(amount);

class AnimeAvatar extends StatelessWidget {
  final String displayName;
  final String? avatarUrl;
  final String accentHex;
  final double radius;
  final String? serverOrigin;

  const AnimeAvatar({
    super.key,
    required this.displayName,
    this.avatarUrl,
    required this.accentHex,
    this.radius = 24,
    this.serverOrigin,
  });

  @override
  Widget build(BuildContext context) {
    final accent = AppTheme.hexToColor(accentHex);
    final initials = displayName.trim().isEmpty
        ? '?'
        : displayName
            .trim()
            .split(RegExp(r'\s+'))
            .take(2)
            .map((e) => e[0].toUpperCase())
            .join();

    ImageProvider? image;
    if (avatarUrl != null && avatarUrl!.isNotEmpty) {
      final url = avatarUrl!.startsWith('http')
          ? avatarUrl!
          : '${serverOrigin ?? 'http://127.0.0.1:8080'}$avatarUrl';
      image = NetworkImage(url);
    }

    return Container(
      padding: const EdgeInsets.all(2.5),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: [accent, accent.withValues(alpha: 0.45)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: CircleAvatar(
        radius: radius,
        backgroundColor: AppTheme.panelElevated,
        backgroundImage: image,
        child: image == null
            ? Text(
                initials,
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: radius * 0.65,
                ),
              )
            : null,
      ),
    );
  }
}
