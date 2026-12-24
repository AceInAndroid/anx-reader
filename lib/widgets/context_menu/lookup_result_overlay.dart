import 'package:anx_reader/widgets/context_menu/lookup_placement.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Geometry is in Overlay logical pixels; only actual children intercept input.
class LookupResultOverlay extends StatefulWidget {
  const LookupResultOverlay(
      {super.key,
      required this.readerRect,
      required this.selectionRect,
      required this.toolbar,
      this.result,
      this.selectionColumnRect,
      this.columnUnknown = false,
      this.toolbarVisible = true,
      this.onToolbarMeasured,
      this.toolbarMeasureKey});
  final Rect readerRect;
  final Rect selectionRect;
  final Rect? selectionColumnRect;
  final bool columnUnknown;
  final Widget toolbar;
  final bool toolbarVisible;
  final ValueChanged<Size>? onToolbarMeasured;
  final GlobalKey? toolbarMeasureKey;
  final Widget? result;

  @override
  State<LookupResultOverlay> createState() => _LookupResultOverlayState();
}

class _LookupResultOverlayState extends State<LookupResultOverlay> {
  final _toolbarKey = GlobalKey();
  Rect? _toolbarRect;
  bool _scheduled = false;

  void _measure() {
    if (_scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!mounted) return;
      final box = (widget.toolbarMeasureKey ?? _toolbarKey)
          .currentContext
          ?.findRenderObject();
      final root = context.findRenderObject();
      if (box is! RenderBox || root is! RenderBox || !box.hasSize) return;
      final offset = root.globalToLocal(box.localToGlobal(Offset.zero));
      final rect = offset & box.size;
      if (_toolbarRect != rect) {
        setState(() => _toolbarRect = rect);
        widget.onToolbarMeasured?.call(box.size);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.toolbarVisible) _measure();
    final media = MediaQuery.of(context);
    final safe = Rect.fromLTRB(
        media.padding.left,
        media.padding.top,
        media.size.width - media.padding.right,
        media.size.height - media.padding.bottom - media.viewInsets.bottom);
    final placement = resolveLookupPlacement(
        selectionRect: widget.selectionRect,
        readerRect: widget.readerRect,
        safeRect: safe,
        selectionColumnRect: widget.selectionColumnRect,
        columnUnknown: widget.columnUnknown,
        toolbarRect: widget.toolbarVisible ? _toolbarRect : null);
    return Stack(clipBehavior: Clip.none, children: [
      // The wrapper lives inside Positioned, preserving Stack parent data.
      if (!widget.toolbarVisible)
        const SizedBox.shrink()
      else if (widget.toolbarMeasureKey != null)
        NotificationListener<SizeChangedLayoutNotification>(
            onNotification: (_) {
              _measure();
              return false;
            },
            child: widget.toolbar)
      else
        _wrapToolbar(widget.toolbar),
      if (widget.result != null &&
          (!widget.toolbarVisible || _toolbarRect != null) &&
          !placement.rect.isEmpty)
        Positioned.fromRect(
            rect: placement.rect,
            child: Align(
                alignment: placement.direction == LookupDirection.above
                    ? Alignment.bottomCenter
                    : Alignment.topCenter,
                child: SizedBox(
                    width: placement.rect.width,
                    child: ConstrainedBox(
                        constraints:
                            BoxConstraints(maxHeight: placement.rect.height),
                        child: widget.result)))),
    ]);
  }

  Widget _wrapToolbar(Widget toolbar) {
    Widget measured(Widget child) => _SizeObserver(
        onChange: _measure, child: SizedBox(key: _toolbarKey, child: child));
    if (toolbar is Positioned) {
      return Positioned(
          left: toolbar.left,
          top: toolbar.top,
          right: toolbar.right,
          bottom: toolbar.bottom,
          width: toolbar.width,
          height: toolbar.height,
          child: measured(toolbar.child));
    }
    return measured(toolbar);
  }
}

class _SizeObserver extends SingleChildRenderObjectWidget {
  const _SizeObserver({required this.onChange, required super.child});
  final VoidCallback onChange;
  @override
  RenderObject createRenderObject(BuildContext context) =>
      _SizeObserverBox(onChange);
  @override
  void updateRenderObject(
      BuildContext context, covariant _SizeObserverBox renderObject) {
    renderObject.onChange = onChange;
  }
}

class _SizeObserverBox extends RenderProxyBox {
  _SizeObserverBox(this.onChange);
  VoidCallback onChange;
  Size? _previous;
  @override
  void performLayout() {
    super.performLayout();
    if (_previous != size) {
      _previous = size;
      onChange();
    }
  }
}
