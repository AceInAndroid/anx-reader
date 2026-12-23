import 'dart:math' as math;

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/page/reading_page.dart';
import 'package:anx_reader/widgets/common/axis_flex.dart';
import 'package:anx_reader/widgets/context_menu/excerpt_menu.dart';
import 'package:anx_reader/widgets/context_menu/reader_note_menu.dart';
import 'package:anx_reader/widgets/context_menu/lookup_preview.dart';
import 'package:anx_reader/widgets/context_menu/lookup_placement.dart';
import 'package:flutter/material.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

import 'package:anx_reader/dao/book_note.dart';
import 'package:anx_reader/models/book_note.dart';

Future<void> showContextMenu(
    BuildContext context,
    double left,
    double top,
    double right,
    double bottom,
    String annoContent,
    String annoCfi,
    int? annoId,
    bool footnote,
    Axis axis,
    {String? contextText,
    Rect? columnBounds,
    bool columnUnknown = false}) async {
  final playerKey = epubPlayerKey.currentState;
  if (playerKey == null) return;
  final mediaQuery = MediaQuery.of(context);
  final overlay = Overlay.of(context);
  final readingRoute = ModalRoute.of(context);
  final secondaryContainerColor =
      Theme.of(context).colorScheme.secondaryContainer;
  bool isNewNote = false;

  final previousEntry = playerKey.contextMenuEntry;
  if (Prefs().autoMarkSelection && annoId == null) {
    // Auto-highlight logic
    final String type = Prefs().annotationType;
    final String color = Prefs().annotationColor;

    final BookNote bookNote = BookNote(
      bookId: playerKey.book.id,
      content: annoContent,
      cfi: annoCfi,
      chapter: playerKey.chapterTitle,
      type: type,
      color: color,
      createTime: DateTime.now(),
      updateTime: DateTime.now(),
    );

    final id = await bookNoteDao.save(bookNote);
    if (previousEntry != playerKey.contextMenuEntry || !context.mounted) return;
    bookNote.setId(id);
    playerKey.addAnnotation(bookNote);
    annoId = id;
    isNewNote = true;
  }

  final renderBox =
      epubPlayerKey.currentContext?.findRenderObject() as RenderBox?;
  final renderBoxSize = renderBox?.size;

  final double screenHeight = renderBoxSize?.height ?? mediaQuery.size.height;
  final double screenWidth = renderBoxSize?.width ?? mediaQuery.size.width;
  final double keyboardInset = mediaQuery.viewInsets.bottom;

  final Offset localToGlobal =
      renderBox?.localToGlobal(Offset.zero) ?? Offset.zero;

  final viewportRect = Rect.fromLTWH(
    localToGlobal.dx,
    localToGlobal.dy,
    screenWidth,
    screenHeight,
  );

  final selectionRect = Rect.fromLTRB(
    localToGlobal.dx + left * screenWidth,
    localToGlobal.dy + top * screenHeight,
    localToGlobal.dx + right * screenWidth,
    localToGlobal.dy + bottom * screenHeight,
  );

  const double horizontalMargin = 16;
  const double verticalMargin = 16;
  const double gap = 12;

  final double maxMenuWidth =
      math.min(350, math.max(120, screenWidth - horizontalMargin * 2));
  final double effectiveHeight = math.max(0, screenHeight - keyboardInset);
  final double maxHeightCandidate = effectiveHeight - verticalMargin * 2;
  final double rawMaxHeight = math.min(
    footnote ? 350 : 550,
    math.max(200, maxHeightCandidate),
  );
  final double maxMenuHeight = math.max(
    0,
    math.min(rawMaxHeight, maxHeightCandidate),
  );

  final menuConstraints = BoxConstraints(
    maxWidth: maxMenuWidth,
    maxHeight: maxMenuHeight,
  );

  final initialPlacement = _resolveMenuPlacement(
    axis: axis,
    selectionRect: selectionRect,
    viewportRect: viewportRect,
    menuSize: Size(maxMenuWidth, maxMenuHeight),
    horizontalMargin: horizontalMargin,
    verticalMargin: verticalMargin,
    gap: gap,
    bottomInset: keyboardInset,
  );

  playerKey.removeOverlay();

  void onClose() {
    playerKey.webViewController.evaluateJavascript(source: 'clearSelection()');
    playerKey.removeOverlay();
  }

  final decoration = BoxDecoration(
    color: Prefs().eInkMode ? Colors.white : secondaryContainerColor,
    borderRadius: BorderRadius.circular(10),
    boxShadow: [
      if (!Prefs().eInkMode)
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.1),
          spreadRadius: 5,
          blurRadius: 7,
          offset: const Offset(0, 3),
        ),
      if (Prefs().eInkMode)
        const BoxShadow(
          color: Colors.black,
          spreadRadius: 1,
          blurRadius: 0,
        ),
    ],
  );

  playerKey.contextMenuEntry = OverlayEntry(builder: (context) {
    return _ContextMenuOverlay(
      readingRoute: readingRoute,
      axis: axis,
      selectionRect: selectionRect,
      viewportRect: viewportRect,
      columnUnknown: columnUnknown,
      columnBounds: columnBounds == null
          ? null
          : Rect.fromLTRB(
              localToGlobal.dx + columnBounds.left * screenWidth,
              localToGlobal.dy + columnBounds.top * screenHeight,
              localToGlobal.dx + columnBounds.right * screenWidth,
              localToGlobal.dy + columnBounds.bottom * screenHeight,
            ),
      annoContent: annoContent,
      annoCfi: annoCfi,
      annoId: annoId,
      footnote: footnote,
      contextText: contextText,
      decoration: decoration,
      onClose: onClose,
      menuConstraints: menuConstraints,
      initialPlacement: initialPlacement,
      showTranslationDefault: !isNewNote && Prefs().autoTranslateSelection,
      horizontalMargin: horizontalMargin,
      verticalMargin: verticalMargin,
      gap: gap,
      initialBottomInset: keyboardInset,
    );
  });

  overlay.insert(playerKey.contextMenuEntry!);
}

class _MenuPlacement {
  const _MenuPlacement({required this.offset, required this.shouldReverse});

  final Offset offset;
  final bool shouldReverse;
}

double _clampWithin(double value, double min, double max) {
  if (min > max) {
    return min;
  }
  return value.clamp(min, max);
}

_MenuPlacement _resolveMenuPlacement({
  required Axis axis,
  required Rect selectionRect,
  required Rect viewportRect,
  required Size menuSize,
  required double horizontalMargin,
  required double verticalMargin,
  required double gap,
  required double bottomInset,
}) {
  final double menuWidth = menuSize.width;
  final double menuHeight = menuSize.height;

  final double clampedViewportBottom =
      math.max(viewportRect.top, viewportRect.bottom - bottomInset);

  if (axis == Axis.horizontal) {
    final double spaceAbove = selectionRect.top - viewportRect.top;
    final double spaceBelow = clampedViewportBottom - selectionRect.bottom;
    final bool placeBelow =
        (spaceBelow >= menuHeight + gap) || (spaceBelow >= spaceAbove);

    final double minTop = viewportRect.top + verticalMargin;
    final double maxTop = clampedViewportBottom - menuHeight - verticalMargin;
    double desiredTop = placeBelow
        ? selectionRect.bottom + gap
        : selectionRect.top - menuHeight - gap;
    desiredTop = _clampWithin(desiredTop, minTop, maxTop);

    final double minLeft = viewportRect.left + horizontalMargin;
    final double maxLeft = viewportRect.right - menuWidth - horizontalMargin;
    double desiredLeft = selectionRect.center.dx - menuWidth / 2;
    desiredLeft = _clampWithin(desiredLeft, minLeft, maxLeft);

    return _MenuPlacement(
      offset: Offset(desiredLeft, desiredTop),
      shouldReverse: !placeBelow,
    );
  }

  final double spaceLeft = selectionRect.left - viewportRect.left;
  final double spaceRight = viewportRect.right - selectionRect.right;
  final bool placeRight =
      (spaceRight >= menuWidth + gap) || (spaceRight >= spaceLeft);

  final double minLeft = viewportRect.left + horizontalMargin;
  final double maxLeft = viewportRect.right - menuWidth - horizontalMargin;
  double desiredLeft = placeRight
      ? selectionRect.right + gap
      : selectionRect.left - menuWidth - gap;
  desiredLeft = _clampWithin(desiredLeft, minLeft, maxLeft);

  final double minTop = viewportRect.top + verticalMargin;
  final double maxTop = clampedViewportBottom - menuHeight - verticalMargin;
  double desiredTop = selectionRect.center.dy - menuHeight / 2;
  desiredTop = _clampWithin(desiredTop, minTop, maxTop);

  return _MenuPlacement(
    offset: Offset(desiredLeft, desiredTop),
    shouldReverse: !placeRight,
  );
}

class _ContextMenuOverlay extends StatefulWidget {
  const _ContextMenuOverlay({
    required this.readingRoute,
    required this.axis,
    required this.selectionRect,
    required this.viewportRect,
    this.columnBounds,
    required this.columnUnknown,
    required this.annoContent,
    required this.annoCfi,
    required this.annoId,
    required this.footnote,
    this.contextText,
    required this.decoration,
    required this.onClose,
    required this.menuConstraints,
    required this.initialPlacement,
    required this.showTranslationDefault,
    required this.horizontalMargin,
    required this.verticalMargin,
    required this.gap,
    required this.initialBottomInset,
  });

  final ModalRoute<dynamic>? readingRoute;
  final Axis axis;
  final Rect selectionRect;
  final Rect viewportRect;
  final Rect? columnBounds;
  final bool columnUnknown;
  final String annoContent;
  final String annoCfi;
  final int? annoId;
  final bool footnote;
  final String? contextText;
  final BoxDecoration decoration;
  final VoidCallback onClose;
  final BoxConstraints menuConstraints;
  final _MenuPlacement initialPlacement;
  final bool showTranslationDefault;
  final double horizontalMargin;
  final double verticalMargin;
  final double gap;
  final double initialBottomInset;

  @override
  State<_ContextMenuOverlay> createState() => _ContextMenuOverlayState();
}

class _ContextMenuOverlayState extends State<_ContextMenuOverlay>
    with WidgetsBindingObserver {
  final GlobalKey _menuKey = GlobalKey();
  final GlobalKey<ReaderNoteMenuState> _readerNoteMenuKey =
      GlobalKey<ReaderNoteMenuState>();

  late Offset _position;
  late bool _reverse;
  LookupMode? _lookupMode;
  bool _expandedLookup = false;
  bool _showReaderNoteMenu = false;
  bool _waitingForFirstMeasurement = true;
  late BoxConstraints _menuConstraints;
  late double _bottomInset;
  int? _noteId;
  LocalHistoryEntry? _lookupHistory;
  LocalHistoryEntry? _menuHistory;
  bool _removingLookupHistory = false;
  bool _removingMenuHistory = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _position = widget.initialPlacement.offset;
    _reverse = widget.initialPlacement.shouldReverse;
    _lookupMode = widget.showTranslationDefault ? LookupMode.translation : null;
    _noteId = widget.annoId;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _addMenuHistory();
      if (_lookupMode != null) _addLookupHistory();
      epubPlayerKey.currentState?.dismissLookupPreview = _dismissLookup;
    });
    _bottomInset = widget.initialBottomInset;
    _menuConstraints = _buildConstraints(widget.initialBottomInset);
    _scheduleRecalculate();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _removeLookupHistory();
    _removeMenuHistory();
    final player = epubPlayerKey.currentState;
    if (player?.dismissLookupPreview == _dismissLookup) {
      player?.dismissLookupPreview = null;
    }
    player?.setSelectionClearLocked(false);
    super.dispose();
  }

  BoxConstraints _buildConstraints(double bottomInset) {
    final original = widget.menuConstraints;
    final double availableHeight = math.max(
      0,
      widget.viewportRect.height - bottomInset - widget.verticalMargin * 2,
    );

    double maxHeight;
    if (original.hasBoundedHeight) {
      maxHeight = math.min(original.maxHeight, availableHeight);
    } else {
      maxHeight = availableHeight;
    }
    maxHeight = math.max(0, maxHeight);

    final double minHeight = math.min(original.minHeight, maxHeight);

    return BoxConstraints(
      minWidth: original.minWidth,
      maxWidth: original.maxWidth,
      minHeight: minHeight,
      maxHeight: maxHeight,
    );
  }

  void _scheduleRecalculate({Duration delay = Duration.zero}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (delay == Duration.zero) {
        _updatePlacement();
      } else {
        Future.delayed(delay, () {
          if (!mounted) return;
          _updatePlacement();
        });
      }
    });
  }

  @override
  void didChangeMetrics() {
    if (!mounted) return;
    _scheduleRecalculate();
  }

  Rect get _currentViewport {
    final box = epubPlayerKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return widget.viewportRect;
    return box.localToGlobal(Offset.zero) & box.size;
  }

  Rect get _currentSelection {
    final old = widget.viewportRect;
    final now = _currentViewport;
    if (old.width <= 0 || old.height <= 0) return widget.selectionRect;
    return Rect.fromLTRB(
      now.left + (widget.selectionRect.left - old.left) * now.width / old.width,
      now.top + (widget.selectionRect.top - old.top) * now.height / old.height,
      now.left +
          (widget.selectionRect.right - old.left) * now.width / old.width,
      now.top +
          (widget.selectionRect.bottom - old.top) * now.height / old.height,
    );
  }

  Rect? get _currentColumn {
    final old = widget.viewportRect;
    final now = _currentViewport;
    final column = widget.columnBounds;
    if (column == null || old.width <= 0 || old.height <= 0) return null;
    return Rect.fromLTRB(
      now.left + (column.left - old.left) * now.width / old.width,
      now.top + (column.top - old.top) * now.height / old.height,
      now.left + (column.right - old.left) * now.width / old.width,
      now.top + (column.bottom - old.top) * now.height / old.height,
    );
  }

  void _updatePlacement() {
    final renderBox = _menuKey.currentContext?.findRenderObject() as RenderBox?;
    final double currentBottomInset = MediaQuery.of(context).viewInsets.bottom;
    final newConstraints = _buildConstraints(currentBottomInset);

    if (renderBox == null) {
      final bool needsStateUpdate =
          (_bottomInset - currentBottomInset).abs() > 0.5 ||
              _menuConstraints.maxHeight != newConstraints.maxHeight;

      if (needsStateUpdate) {
        setState(() {
          _bottomInset = currentBottomInset;
          _menuConstraints = newConstraints;
        });
      }
      return;
    }

    final size = renderBox.size;
    final placement = _resolveMenuPlacement(
      axis: widget.axis,
      selectionRect: _currentSelection,
      viewportRect: _currentViewport,
      menuSize: size,
      horizontalMargin: widget.horizontalMargin,
      verticalMargin: widget.verticalMargin,
      gap: widget.gap,
      bottomInset: currentBottomInset,
    );

    final bool positionChanged =
        (_position.dx - placement.offset.dx).abs() > 0.5 ||
            (_position.dy - placement.offset.dy).abs() > 0.5;

    final bool bottomInsetChanged =
        (_bottomInset - currentBottomInset).abs() > 0.5;

    final bool constraintsChanged =
        _menuConstraints.maxHeight != newConstraints.maxHeight;

    final bool shouldUpdate = _waitingForFirstMeasurement ||
        positionChanged ||
        _reverse != placement.shouldReverse ||
        bottomInsetChanged ||
        constraintsChanged;

    if (shouldUpdate) {
      setState(() {
        _position = placement.offset;
        _reverse = placement.shouldReverse;
        _bottomInset = currentBottomInset;
        _menuConstraints = newConstraints;
        _waitingForFirstMeasurement = false;
      });
    }
  }

  void _addMenuHistory() {
    if (_menuHistory != null || widget.readingRoute == null) return;
    final entry = LocalHistoryEntry(
      impliesAppBarDismissal: false,
      onRemove: () {
        _menuHistory = null;
        if (!_removingMenuHistory && mounted) widget.onClose();
      },
    );
    widget.readingRoute!.addLocalHistoryEntry(entry);
    _menuHistory = entry;
  }

  void _removeMenuHistory() {
    final entry = _menuHistory;
    if (entry == null) return;
    _menuHistory = null;
    _removingMenuHistory = true;
    entry.remove();
    _removingMenuHistory = false;
  }

  void _addLookupHistory() {
    if (_lookupHistory != null) return;
    final route = widget.readingRoute;
    if (route == null) return;
    final entry = LocalHistoryEntry(
      impliesAppBarDismissal: false,
      onRemove: () {
        _lookupHistory = null;
        if (!_removingLookupHistory && mounted) {
          setState(() {
            _lookupMode = null;
            _expandedLookup = false;
          });
        }
      },
    );
    route.addLocalHistoryEntry(entry);
    _lookupHistory = entry;
  }

  void _removeLookupHistory() {
    final entry = _lookupHistory;
    if (entry == null) return;
    _lookupHistory = null;
    _removingLookupHistory = true;
    entry.remove();
    _removingLookupHistory = false;
  }

  bool _dismissLookup() {
    if (_lookupMode == null) return false;
    _closeLookup();
    return true;
  }

  void _closeLookup() {
    _removeLookupHistory();
    setState(() {
      _lookupMode = null;
      _expandedLookup = false;
    });
  }

  void _toggleTranslationMenu() => _setLookup(LookupMode.translation);

  void _setLookup(LookupMode mode) {
    if (_lookupMode == mode) {
      _closeLookup();
      return;
    }
    _addLookupHistory();
    setState(() {
      _lookupMode = mode;
      _expandedLookup = false;
    });
    _scheduleRecalculate();
  }

  void _toggleReaderNoteMenu({bool? show}) {
    final target = show ?? !_showReaderNoteMenu;
    epubPlayerKey.currentState?.setSelectionClearLocked(target);
    setState(() {
      _showReaderNoteMenu = target;
    });
    _scheduleRecalculate(
      delay: _showReaderNoteMenu
          ? const Duration(milliseconds: 300)
          : Duration.zero,
    );
  }

  Future<void> _openReaderNoteMenu(int noteId) async {
    _toggleReaderNoteMenu(show: true);
    if (_readerNoteMenuKey.currentState == null) {
      await Future.delayed(const Duration(milliseconds: 50));
    }
    await _readerNoteMenuKey.currentState?.showNoteDialog(noteId);
    _scheduleRecalculate(delay: const Duration(milliseconds: 300));
  }

  void _handleNoteCreated(int noteId) {
    if (_noteId == noteId) {
      return;
    }
    setState(() {
      _noteId = noteId;
    });
  }

  void _handleReaderNoteVisibilityChange(bool visible) {
    epubPlayerKey.currentState?.setSelectionClearLocked(visible);
    if (_showReaderNoteMenu == visible) {
      return;
    }
    setState(() {
      _showReaderNoteMenu = visible;
    });
    _scheduleRecalculate(
      delay: visible ? const Duration(milliseconds: 300) : Duration.zero,
    );
  }

  void _handleReaderNoteSizeChanged() {
    _scheduleRecalculate();
  }

  @override
  Widget build(BuildContext context) {
    final safe = Offset.zero & MediaQuery.sizeOf(context);
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    final cardSize =
        Size(_expandedLookup ? 420 : 340, _expandedLookup ? 420 : 280);
    final cardPlacement = resolveLookupPlacement(
      selectionRect: _currentSelection,
      readerRect: _currentViewport,
      safeRect: Rect.fromLTRB(
          safe.left, safe.top, safe.right, safe.bottom - keyboard),
      cardSize: cardSize,
      writingAxis: widget.axis,
      selectionColumnRect: _currentColumn,
      columnUnknown: widget.columnUnknown,
      toolbarRect: _waitingForFirstMeasurement
          ? null
          : _position &
              ((_menuKey.currentContext?.findRenderObject() as RenderBox?)
                      ?.size ??
                  Size.zero),
    );
    return Stack(children: [
      if (_lookupMode != null && cardPlacement.rect.height >= 72)
        Positioned.fromRect(
          rect: cardPlacement.rect,
          child: PointerInterceptor(
              child: LookupPreview(
            key: ValueKey('${widget.annoCfi}:${_lookupMode!.name}'),
            content: widget.annoContent,
            contextText: widget.contextText,
            position: widget.annoCfi,
            mode: _lookupMode!,
            onModeChanged: (mode) => setState(() => _lookupMode = mode),
            onExpand: () => setState(() => _expandedLookup = !_expandedLookup),
          )),
        ),
      Positioned(
        left: _position.dx,
        top: _position.dy,
        child: PointerInterceptor(
          child: Stack(
            children: [
              GestureDetector(
                onTap: widget.onClose,
                child: IgnorePointer(
                  ignoring: _waitingForFirstMeasurement,
                  child: Opacity(
                    opacity: _waitingForFirstMeasurement ? 0 : 1,
                    child: Container(
                      key: _menuKey,
                      color: Colors.transparent,
                      constraints: _menuConstraints,
                      child: AxisFlex(
                        axis: flipAxis(widget.axis),
                        reverse: _reverse,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AxisFlex(
                            axis: flipAxis(widget.axis),
                            reverse: _reverse,
                            children: [
                              AxisFlex(
                                axis: widget.axis,
                                children: [
                                  ExcerptMenu(
                                    annoCfi: widget.annoCfi,
                                    annoContent: widget.annoContent,
                                    id: widget.annoId,
                                    onClose: widget.onClose,
                                    footnote: widget.footnote,
                                    decoration: widget.decoration,
                                    toggleTranslationMenu:
                                        _toggleTranslationMenu,
                                    onLookup: () =>
                                        _setLookup(LookupMode.dictionary),
                                    toggleReaderNoteMenu: _toggleReaderNoteMenu,
                                    openReaderNoteMenu: _openReaderNoteMenu,
                                    onNoteCreated: _handleNoteCreated,
                                    axis: widget.axis,
                                    reverse: _reverse,
                                    contextText: widget.contextText,
                                  ),
                                ],
                              ),
                            ],
                          ),
                          if (_showReaderNoteMenu) ...[
                            const SizedBox.square(dimension: 10),
                            AxisFlex(
                              axis: widget.axis,
                              children: [
                                ReaderNoteMenu(
                                  key: _readerNoteMenuKey,
                                  noteId: _noteId,
                                  decoration: widget.decoration,
                                  axis: widget.axis,
                                  onVisibilityChange:
                                      _handleReaderNoteVisibilityChange,
                                  onSizeChanged: _handleReaderNoteSizeChanged,
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ]);
  }
}
