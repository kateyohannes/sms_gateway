import 'package:flutter/material.dart';

class BlipCursor extends StatefulWidget {
  const BlipCursor({
    super.key,
    this.width = 8.0,
    this.height = 14.0,
    this.color,
  });

  final double width;
  final double height;
  final Color? color;

  @override
  State<BlipCursor> createState() => _BlipCursorState();
}

class _BlipCursorState extends State<BlipCursor>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 650),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.color ?? const Color(0xFFE5E2E1);
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Opacity(
          opacity: _controller.value > 0.5 ? 1.0 : 0.0,
          child: Container(
            width: widget.width,
            height: widget.height,
            color: c,
          ),
        );
      },
    );
  }
}
