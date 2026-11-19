import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

/// Shared profile image with a real initials fallback. A custom uploaded
/// photo (Firestore Blob) takes precedence over the authentication provider.
class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({
    super.key,
    required this.profile,
    this.user,
    this.size = 46,
    this.showBorder = true,
  });

  final Map<String, dynamic> profile;
  final User? user;
  final double size;
  final bool showBorder;

  @override
  Widget build(BuildContext context) {
    final fullName = [
      profile['name']?.toString(),
      user?.displayName,
    ].whereType<String>().map((value) => value.trim())
        .firstWhere((value) => value.isNotEmpty, orElse: () => 'Traveler');
    final parts = fullName.split(RegExp(r'\s+'))
      .where((part) => part.isNotEmpty).toList();
    final initials = parts.isEmpty ? 'W'
      : parts.length == 1 ? parts.first.substring(0, 1)
      : '${parts.first[0]}${parts.last[0]}';
    final bytes = profile['photoBytes'];
    final photo = profile.containsKey('photoUrl')
      ? (profile['photoUrl']?.toString() ?? '')
      : (user?.photoURL ?? '');
    Widget placeholder() => ColoredBox(
      color: const Color(0xFFDCEFF1),
      child: Center(child: Text(initials.toUpperCase(),
        style: TextStyle(color: const Color(0xFF087E8B),
          fontSize: size * 0.38, fontWeight: FontWeight.w800))),
    );
    return Container(
      width: size, height: size,
      padding: showBorder ? const EdgeInsets.all(2) : EdgeInsets.zero,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.white,
        border: showBorder
          ? Border.all(color: const Color(0xFFDCE8ED)) : null,
      ),
      child: ClipOval(child: Stack(fit: StackFit.expand, children: [
        placeholder(),
        if (bytes is Blob)
          Image.memory(bytes.bytes, fit: BoxFit.cover,
            errorBuilder: (context, error, stack) =>
              const SizedBox.shrink())
        else if (photo.startsWith('https://'))
          Image.network(photo, fit: BoxFit.cover,
            errorBuilder: (context, error, stack) =>
              const SizedBox.shrink()),
      ])),
    );
  }
}
