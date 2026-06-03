import 'package:flutter/material.dart';
import '../utils/constants.dart';

class BrandedAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final String logoUrl;
  final List<Widget>? actions;

  const BrandedAppBar({
    required this.title,
    required this.logoUrl,
    this.actions,
    Key? key,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      backgroundColor: const Color(0xFF1b3e70),
      elevation: 0,
      centerTitle: false,
      title: Row(
        children: [
          Image.network(
            logoUrl,
            color: Colors.white,
            height: 28,
            width: 28,
            errorBuilder: (_, __, ___) => const Icon(
              Icons.local_hospital_rounded,
              color: Colors.white,
              size: 28,
            ),
          ),
          const SizedBox(width: 12),
          Text(
            title,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.bold,
              fontSize: 18,
            ),
          ),
        ],
      ),
      actions: actions,
    );
  }

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);
}