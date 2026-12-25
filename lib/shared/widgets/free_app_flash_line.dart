import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text_styles.dart';

/// One-line free-app claim that fades in and out.
///
/// On the language gate, set [alternateLanguages] so each flash switches
/// between English and Hindi. After a language is chosen, pass [isHindi]
/// and keep a single language.
class FreeAppFlashLine extends StatefulWidget {
  const FreeAppFlashLine({
    super.key,
    this.alternateLanguages = false,
    this.isHindi = false,
    this.color,
  });

  final bool alternateLanguages;
  final bool isHindi;
  final Color? color;

  static const en = 'Everything in UPSC Wars is totally free without any ads';
  static const hi =
      'UPSC Wars में सब कुछ पूरी तरह Free है, बिना Ads ke';

  @override
  State<FreeAppFlashLine> createState() => _FreeAppFlashLineState();
}

class _FreeAppFlashLineState extends State<FreeAppFlashLine>
    with SingleTickerProviderStateMixin {
  late final AnimationController _flash;
  late bool _hindi;

  @override
  void initState() {
    super.initState();
    _hindi = widget.isHindi;
    _flash = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
      value: 1,
    )..addStatusListener(_onFlashStatus);
    _flash.reverse();
  }

  @override
  void didUpdateWidget(covariant FreeAppFlashLine oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.alternateLanguages && widget.isHindi != _hindi) {
      _hindi = widget.isHindi;
    }
  }

  void _onFlashStatus(AnimationStatus status) {
    if (!mounted) return;
    if (status == AnimationStatus.completed) {
      _flash.reverse();
    } else if (status == AnimationStatus.dismissed) {
      if (widget.alternateLanguages) {
        setState(() => _hindi = !_hindi);
      }
      _flash.forward();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _flash
        ..stop()
        ..value = 1;
      if (widget.alternateLanguages && _hindi) {
        setState(() => _hindi = false);
      }
    } else if (!_flash.isAnimating) {
      if (_flash.status == AnimationStatus.completed || _flash.value == 1) {
        _flash.reverse();
      } else {
        _flash.forward();
      }
    }
  }

  @override
  void dispose() {
    _flash
      ..removeStatusListener(_onFlashStatus)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween<double>(
        begin: 0.28,
        end: 1,
      ).animate(CurvedAnimation(parent: _flash, curve: Curves.easeInOut)),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          _hindi ? FreeAppFlashLine.hi : FreeAppFlashLine.en,
          maxLines: 1,
          softWrap: false,
          textAlign: TextAlign.center,
          style: AppTextStyles.label().copyWith(
            fontWeight: FontWeight.w600,
            color: widget.color ?? AppColors.primaryDark,
          ),
        ),
      ),
    );
  }
}
