import 'dart:ui';
import 'package:flutter/material.dart';
import '../../models/camera_mode.dart';
import '../../theme/app_theme.dart';

/// Scrollbar-free horizontal slidable Mode Dial with dynamic left/right edge fades.
/// Fade vanishes automatically at the extreme left and right ends so users immediately
/// see which direction(s) can be slid.
class SlidableModeDial extends StatefulWidget {
  const SlidableModeDial({
    super.key,
    required this.selectedSubMode,
    required this.locked,
    required this.onSelect,
  });

  final Hero5SubMode selectedSubMode;
  final bool locked;
  final ValueChanged<Hero5SubMode> onSelect;

  @override
  State<SlidableModeDial> createState() => _SlidableModeDialState();
}

class _SlidableModeDialState extends State<SlidableModeDial> {
  final ScrollController _scrollController = ScrollController();
  bool _showLeftFade = false;
  bool _showRightFade = true;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_updateFades);
    WidgetsBinding.instance.addPostFrameCallback((_) => _updateFades());
  }

  @override
  void dispose() {
    _scrollController.removeListener(_updateFades);
    _scrollController.dispose();
    super.dispose();
  }

  void _updateFades() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    final nextLeft = pos.pixels > 2.0;
    final nextRight = pos.pixels < (pos.maxScrollExtent - 2.0);
    if (nextLeft != _showLeftFade || nextRight != _showRightFade) {
      setState(() {
        _showLeftFade = nextLeft;
        _showRightFade = nextRight;
      });
    }
  }

  void _scrollToIndex(int index) {
    if (!_scrollController.hasClients) return;
    final max = _scrollController.position.maxScrollExtent;
    final total = Hero5SubMode.values.length;
    final target = (max * (index / (total - 1))).clamp(0.0, max);
    _scrollController.animateTo(
      target,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    const modes = Hero5SubMode.values;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          widget.locked ? 'MODE DIAL (LOCKED)' : 'MODE DIAL',
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.9,
            color: c.text3,
          ),
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 42,
          child: Stack(
            children: [
              ScrollConfiguration(
                behavior: const _DragNoScrollbarBehavior(),
                child: NotificationListener<ScrollMetricsNotification>(
                  onNotification: (_) {
                    _updateFades();
                    return false;
                  },
                  child: ListView.separated(
                    controller: _scrollController,
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    itemCount: modes.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 8),
                    itemBuilder: (context, index) {
                      final subMode = modes[index];
                      final isSelected = subMode == widget.selectedSubMode;
                      return Opacity(
                        opacity: widget.locked && !isSelected ? 0.45 : 1.0,
                        child: Material(
                          color: isSelected ? c.cyanDim : c.surface,
                          borderRadius: BorderRadius.circular(11),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(11),
                            onTap: () {
                              widget.onSelect(subMode);
                              if (!widget.locked) {
                                _scrollToIndex(index);
                              }
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(11),
                                border: Border.all(
                                  color: isSelected ? c.cyan : c.border,
                                  width: isSelected ? 1.5 : 1,
                                ),
                              ),
                              child: Text(
                                subMode.label,
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w800,
                                  color: isSelected ? c.cyan : c.text2,
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),

              // Left dynamic edge fade (hidden when at extreme left end)
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: 38,
                child: IgnorePointer(
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 160),
                    opacity: _showLeftFade ? 1.0 : 0.0,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.centerLeft,
                          end: Alignment.centerRight,
                          colors: [c.bg, c.bg.withValues(alpha: 0.0)],
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              // Right dynamic edge fade (hidden when at extreme right end)
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                width: 38,
                child: IgnorePointer(
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 160),
                    opacity: _showRightFade ? 1.0 : 0.0,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.centerRight,
                          end: Alignment.centerLeft,
                          colors: [c.bg, c.bg.withValues(alpha: 0.0)],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DragNoScrollbarBehavior extends MaterialScrollBehavior {
  const _DragNoScrollbarBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
      };

  @override
  Widget buildScrollbar(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    return child;
  }
}
