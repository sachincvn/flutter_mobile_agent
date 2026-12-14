import 'package:flutter/material.dart';

class RoundButton extends StatelessWidget {
  const RoundButton({
    super.key,
    required this.color,
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.onTap,
    this.size = 56,
    this.border,
    this.elevation = 4,
  });

  final Color color;
  final Color iconColor;
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final double size;
  final BoxBorder? border;
  final double elevation;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        child: Material(
          elevation: elevation,
          shape: const CircleBorder(),
          color: color,
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(shape: BoxShape.circle, border: border),
              child: Icon(icon, color: iconColor, size: size * 0.48),
            ),
          ),
        ),
      );
}

/// A flat icon button. No tooltip: tooltips need an Overlay, which the panel lacks.
class FlatIconButton extends StatelessWidget {
  const FlatIconButton({super.key, required this.icon, required this.color, required this.label, required this.onTap});

  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        child: InkResponse(
          onTap: onTap,
          radius: 20,
          child: Padding(padding: const EdgeInsets.all(8), child: Icon(icon, size: 22, color: color)),
        ),
      );
}
