import 'package:flutter/material.dart';
import 'package:ekride_frontend/core/theme.dart';
import 'package:ekride_frontend/services/api_service.dart';

class UserAvatar extends StatelessWidget {
  final String fullName;
  final String? profilePhotoUrl;
  final double radius;
  final Color? backgroundColor;
  final Color? textColor;

  const UserAvatar({
    super.key,
    required this.fullName,
    this.profilePhotoUrl,
    this.radius = 20,
    this.backgroundColor,
    this.textColor,
  });

  @override
  Widget build(BuildContext context) {
    final initial =
        fullName.trim().isNotEmpty ? fullName.trim()[0].toUpperCase() : 'U';
    final bg = backgroundColor ?? AppTheme.primary.withValues(alpha: 0.18);
    final fg = textColor ?? AppTheme.primary;
    final resolvedUrl = ApiService.resolveMediaUrl(profilePhotoUrl);

    if (resolvedUrl == null) {
      return _buildInitialsAvatar(initial, bg, fg);
    }

    final size = radius * 2;
    return ClipOval(
      child: SizedBox(
        width: size,
        height: size,
        child: Image.network(
          resolvedUrl,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _buildInitialsAvatar(initial, bg, fg),
        ),
      ),
    );
  }

  Widget _buildInitialsAvatar(String initial, Color bg, Color fg) {
    return CircleAvatar(
      radius: radius,
      backgroundColor: bg,
      child: Text(
        initial,
        style: TextStyle(
          color: fg,
          fontSize: radius * 0.85,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}
