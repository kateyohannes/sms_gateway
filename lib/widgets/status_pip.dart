import 'package:flutter/material.dart';

enum StatusPipType { online, live, info, warning, error, idle }

class StatusPip extends StatefulWidget {
  const StatusPip({
    super.key,
    this.color,
    this.type = StatusPipType.online,
    this.size = 8.0,
    this.isAnimated = false,
  });

  final Color? color;
  final StatusPipType type;
  final double size;
  final bool isAnimated;

  @override
  State<StatusPip> createState() => _StatusPipState();
}

class _StatusPipState extends State<StatusPip>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );

    _animation = Tween<double>(begin: 0.4, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );

    if (widget.isAnimated) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void didUpdateWidget(covariant StatusPip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isAnimated != oldWidget.isAnimated) {
      if (widget.isAnimated) {
        _controller.repeat(reverse: true);
      } else {
        _controller.stop();
        _controller.value = 1.0;
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Color _resolveColor(BuildContext context) {
    if (widget.color != null) return widget.color!;
    return switch (widget.type) {
      StatusPipType.online => const Color(0xFF4ADE80),
      StatusPipType.live => const Color(0xFF4ADE80),
      StatusPipType.info => const Color(0xFF60A5FA),
      StatusPipType.warning => const Color(0xFFFBBF24),
      StatusPipType.error => const Color(0xFFFFB4AB),
      StatusPipType.idle => const Color(0xFF8E9192),
    };
  }

  @override
  Widget build(BuildContext context) {
    final pipColor = _resolveColor(context);

    if (!widget.isAnimated) {
      return Container(
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          color: pipColor,
          shape: BoxShape.circle,
        ),
      );
    }

    return AnimatedBuilder(
      animation: _animation,
      builder: (context, child) {
        return Opacity(
          opacity: _animation.value,
          child: Container(
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              color: pipColor,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: pipColor.withValues(alpha: 0.4),
                  blurRadius: 4,
                  spreadRadius: 1,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
