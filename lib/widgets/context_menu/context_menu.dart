import 'dart:async';
import 'dart:math' as math;

import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/constants/note_annotations.dart';
import 'package:anx_reader/enums/selection_menu_action.dart';
import 'package:anx_reader/models/selection_snapshot.dart';
import 'package:anx_reader/page/reading_page.dart';
import 'package:anx_reader/providers/ai_workspace.dart';
import 'package:anx_reader/service/dictionary/reading_lookup_candidate_resolver.dart';
import 'package:anx_reader/utils/env_var.dart';
import 'package:anx_reader/utils/platform_utils.dart';
import 'package:anx_reader/widgets/context_menu/excerpt_menu.dart';
import 'package:anx_reader/widgets/context_menu/lookup_result_overlay.dart';
import 'package:anx_reader/widgets/context_menu/lookup_preview.dart';
import 'package:anx_reader/widgets/context_menu/selection_action_policy.dart';
import 'package:flutter/material.dart';
import 'package:pointer_interceptor/pointer_interceptor.dart';

class SelectionBubblePlacement {
  const SelectionBubblePlacement({
    required this.left,
    required this.width,
    this.top,
    this.bottom,
  });

  final double left;
  final double width;
  final double? top;
  final double? bottom;
}

/// Computes WeRead-style smart bubble placement around the normalized [anchorRect]:
/// 1) Below the last line of selection;
/// 2) Flip above the first line if below overflows;
/// 3) Fallback vertically centered in usable area.
/// E-ink uses the same selection-relative placement with high contrast styling.
SelectionBubblePlacement computeSelectionBubblePlacement({
  required Rect? anchorRect,
  required Offset viewportOrigin,
  required Size viewportSize,
  required Size screenSize,
  required EdgeInsets safePadding,
  required double keyboardHeight,
  required double estimatedHeight,
  required bool eInkMode,
  required bool dockAtTop,
  required bool usesMouse,
}) {
  final maxBubbleWidth = eInkMode
      ? 640.0
      : usesMouse
          ? 440.0
          : 460.0;
  final horizontalMargin = eInkMode ? 8.0 : 12.0;
  final width = math.min(
    maxBubbleWidth,
    math.max(0.0, viewportSize.width - horizontalMargin * 2),
  );

  if (anchorRect == null || anchorRect.isEmpty) {
    final left = viewportOrigin.dx + (viewportSize.width - width) / 2;
    if (dockAtTop) {
      return SelectionBubblePlacement(
        left: left,
        width: width,
        top: viewportOrigin.dy + safePadding.top + 8,
      );
    }
    final bottomInset = math.max(
      safePadding.bottom,
      screenSize.height - viewportOrigin.dy - viewportSize.height,
    );
    return SelectionBubblePlacement(
      left: left,
      width: width,
      bottom: bottomInset + keyboardHeight + 8,
    );
  }

  final usableTop = viewportOrigin.dy + safePadding.top + 10;
  final bottomObstruction = math.max(
    safePadding.bottom,
    keyboardHeight,
  );
  final usableBottom = math.max(
    usableTop + 60,
    viewportOrigin.dy + viewportSize.height - bottomObstruction - 10,
  );

  final anchorTopPx = viewportOrigin.dy + anchorRect.top * viewportSize.height;
  final anchorBottomPx =
      viewportOrigin.dy + anchorRect.bottom * viewportSize.height;
  final anchorCenterX = viewportOrigin.dx +
      ((anchorRect.left + anchorRect.right) / 2) * viewportSize.width;

  final minLeft = viewportOrigin.dx + horizontalMargin;
  final maxLeft = math.max(
    minLeft,
    viewportOrigin.dx + viewportSize.width - width - horizontalMargin,
  );
  final left = (anchorCenterX - width / 2).clamp(minLeft, maxLeft).toDouble();

  const verticalGap = 10.0;
  final belowTop = anchorBottomPx + verticalGap;
  final aboveTop = anchorTopPx - estimatedHeight - verticalGap;

  double resolvedTop;
  if (belowTop + estimatedHeight <= usableBottom) {
    resolvedTop = belowTop;
  } else if (aboveTop >= usableTop) {
    resolvedTop = aboveTop;
  } else {
    final centered = (usableTop + usableBottom - estimatedHeight) / 2;
    final maxTop = math.max(usableTop, usableBottom - estimatedHeight);
    resolvedTop = centered.clamp(usableTop, maxTop).toDouble();
  }

  return SelectionBubblePlacement(
    left: left,
    width: width,
    top: resolvedTop,
  );
}

/// Installs one floating bubble toolbar per reader. Subsequent DOM range
/// revisions update the workspace controller in place without remounting.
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
  Axis axis, {
  String? contextText,
  Rect? columnBounds,
  bool columnUnknown = false,
  SelectionSnapshot? selectionSnapshot,
  bool offlineDictionaryMode = false,
  bool Function()? isCurrentRequest,
}) async {
  final player = epubPlayerKey.currentState;
  final page = readingPageKey.currentState;
  if (player == null ||
      page == null ||
      !context.mounted ||
      isCurrentRequest?.call() == false) {
    return;
  }
  final controller = page.aiWorkspaceController;
  final snapshot = selectionSnapshot ??
      SelectionSnapshot(
        sessionId: -(annoId ?? 0) - 1,
        rangeType: SelectionRangeType.custom,
        trigger: SelectionTrigger.contextMenu,
        text: annoContent,
        cfi: annoCfi,
        contextText: contextText,
        chapterIndex: -1,
        canMovePrevious: false,
        canMoveNext: false,
        supportsRangeSelection: false,
      );
  final anchorRect = Rect.fromLTRB(
    left.clamp(0.0, 1.0),
    top.clamp(0.0, 1.0),
    right.clamp(0.0, 1.0),
    bottom.clamp(0.0, 1.0),
  );
  if (!controller.updateSelection(
    snapshot,
    annotationId: annoId,
    footnote: footnote,
    dockAtTop: bottom > .72,
    nearbyMenu: !Prefs().eInkMode &&
        (snapshot.pointerType == 'mouse' ||
            (snapshot.pointerType == 'unknown' && AnxPlatform.isDesktop)),
    anchorRect: anchorRect,
  )) {
    return;
  }
  if (annoId != null) {
    unawaited(page.preloadEditingAnnotation(annoId));
  }
  player.setSelectionClearLocked(controller.selectionPanelPage != null);
  if (player.contextMenuEntry?.mounted == true) return;
  final overlay = Overlay.of(context);
  final readingRoute = ModalRoute.of(context);
  final entry = OverlayEntry(
    builder: (context) => _SelectionMenuOverlay(
      readerRoute: readingRoute,
      columnBounds: columnBounds,
      columnUnknown: columnUnknown,
      child: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          if (!controller.selectionDockVisible ||
              controller.selectionDragging ||
              controller.selection == null) {
            return const SizedBox.shrink();
          }
          final renderBox =
              epubPlayerKey.currentContext?.findRenderObject() as RenderBox?;
          final origin = renderBox?.localToGlobal(Offset.zero) ?? Offset.zero;
          final screenSize = MediaQuery.sizeOf(context);
          final size = renderBox?.size ?? screenSize;
          final selected = controller.selection!;
          final candidate = ReadingLookupCandidateResolver.resolve(
            selected.text,
            selection: selected,
          );
          final policy = SelectionActionPolicy.forSelection(
            selected.text,
            aiEnabled: EnvVar.enableAIFeature,
            vocabularyEnabled: Prefs().bottomNavigatorShowVocabulary,
            footnote: controller.selectionFootnote,
            actionOrder: Prefs().selectionMenuActionOrder,
            enabledActions: Prefs().enabledSelectionMenuActions,
            candidate: candidate,
          );
          final keyboard = MediaQuery.viewInsetsOf(context).bottom;
          final safe = MediaQuery.paddingOf(context);
          final hasAnnotation = controller.selectionAnnotationId != null;
          final showStyleBar = !controller.selectionFootnote &&
              (hasAnnotation || controller.selectionStyleBarExpanded);
          final existingIdea =
              controller.selectionEditingAnnotation?.readerNote?.trim() ?? '';
          final adjusting =
              controller.selectionToolPage == SelectionToolPage.range;
          final estimatedHeight = adjusting
              ? 248.0
              : 112.0 +
                  (showStyleBar ? 58.0 : 0.0) +
                  (existingIdea.isNotEmpty ? 56.0 : 0.0);

          final placement = computeSelectionBubblePlacement(
            anchorRect: controller.selectionAnchorRect,
            viewportOrigin: origin,
            viewportSize: size,
            screenSize: screenSize,
            safePadding: safe,
            keyboardHeight: keyboard,
            estimatedHeight: estimatedHeight,
            eInkMode: Prefs().eInkMode,
            dockAtTop: controller.selectionDockAtTop,
            usesMouse: controller.selectionUsesMouse,
          );

          final activeStyleType = controller.selectionStyleType ??
              controller.selectionEditingAnnotation?.type ??
              Prefs().annotationType;
          final activeStyleColor = controller.selectionStyleColor ??
              controller.selectionEditingAnnotation?.color ??
              Prefs().annotationColorForStyle(activeStyleType);

          return Positioned(
            left: placement.left,
            top: placement.top,
            bottom: placement.bottom,
            width: placement.width,
            child: PointerInterceptor(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: math.max(
                    96,
                    size.height - keyboard - safe.vertical - 24,
                  ),
                ),
                child: SingleChildScrollView(
                  child: SizeChangedLayoutNotifier(
                      child: SizedBox(
                          key: _SelectionMenuOverlay.of(context)
                              ?.toolbarMeasureKey,
                          child: ExcerptMenu(
                            controller: controller,
                            actions: policy.primaryActions,
                            dictionary: policy.isDictionaryLookup,
                            generating: page.selectionAiGenerating,
                            hasAnnotation: hasAnnotation,
                            showStyleBar: showStyleBar,
                            activeStyleType: activeStyleType,
                            activeStyleColor: activeStyleColor.isEmpty
                                ? defaultColorForAnnotationType(activeStyleType)
                                : activeStyleColor,
                            existingIdeaPreview: existingIdea,
                            onAction: (action) {
                              final overlay = _SelectionMenuOverlay.of(context);
                              if (action ==
                                  SelectionMenuAction.lookupOrTranslate) {
                                overlay?.showLookup(candidate.isDictionaryLookup
                                    ? LookupMode.dictionary
                                    : LookupMode.translation);
                              } else {
                                overlay?.hideToolbar();
                                page.handleSelectionAction(action);
                              }
                            },
                            onStyleChanged: (type, color) =>
                                page.updateSelectionAnnotationStyle(
                              type: type,
                              color: color,
                            ),
                            onOpenIdea: () => page
                                .openSelectionPanel(SelectionPanelPage.note),
                            onMore: () => page
                                .openSelectionPanel(SelectionPanelPage.more),
                            onClose: page.finishSelection,
                            onRange: player.changeSelectionRange,
                            onAdjust: player.adjustSelectionBoundary,
                            onExtend: player.extendSelectionPage,
                            onUndoExtension: player.undoSelectionExtension,
                            onShowEnd: player.showSelectionEnd,
                          ))),
                ),
              ),
            ),
          );
        },
      ),
    ),
  );
  player.contextMenuEntry = entry;
  overlay.insert(entry);
}

class _SelectionMenuOverlay extends StatefulWidget {
  const _SelectionMenuOverlay({
    required this.readerRoute,
    required this.columnBounds,
    required this.columnUnknown,
    required this.child,
  });

  final ModalRoute<dynamic>? readerRoute;
  final Rect? columnBounds;
  final bool columnUnknown;
  final Widget child;

  static _SelectionMenuOverlayState? of(BuildContext context) =>
      context.findAncestorStateOfType<_SelectionMenuOverlayState>();

  @override
  State<_SelectionMenuOverlay> createState() => _SelectionMenuOverlayState();
}

class _SelectionMenuOverlayState extends State<_SelectionMenuOverlay> {
  final toolbarMeasureKey = GlobalKey();
  bool _toolbarHidden = false;
  String? _hiddenSelectionKey;
  void hideToolbar() => setState(() {
        _hiddenSelectionKey = _selectionKey;
        _toolbarHidden = true;
      });
  LookupMode? _mode;
  String? _lookupSelectionKey;
  LocalHistoryEntry? _history;
  AiWorkspaceController? _controller;
  Rect? _columnBounds;
  bool _columnUnknown = false;
  bool _disposing = false;

  void updateGeometry(Rect? bounds, bool unknown) {
    if (!mounted) return;
    setState(() {
      _columnBounds = bounds;
      _columnUnknown = unknown;
    });
  }

  String? get _selectionKey {
    final selection = _controller?.selection;
    return selection == null
        ? null
        : '${selection.sessionId}-${selection.revision}-${selection.cfi}';
  }

  void _selectionChanged() {
    if (_mode != null && _selectionKey != _lookupSelectionKey) dismissLookup();
    if (_toolbarHidden && mounted && _hiddenSelectionKey != _selectionKey) {
      setState(() => _toolbarHidden = false);
    }
  }

  void showLookup(LookupMode mode) {
    if (_mode == null && widget.readerRoute != null) {
      _history = LocalHistoryEntry(onRemove: () {
        _history = null;
        if (mounted && !_disposing) {
          setState(() {
            _mode = null;
            _toolbarHidden = false;
          });
        }
      });
      widget.readerRoute!.addLocalHistoryEntry(_history!);
    }
    setState(() {
      _lookupSelectionKey = _selectionKey;
      _mode = mode;
    });
  }

  bool dismissLookup() {
    if (_mode == null) return false;
    if (_history != null) {
      _history!.remove();
    } else {
      setState(() => _mode = null);
    }
    return true;
  }

  @override
  void initState() {
    super.initState();
    final player = epubPlayerKey.currentState;
    player?.dismissLookupPreview = dismissLookup;
    player?.updateLookupGeometry = updateGeometry;
    _columnBounds = widget.columnBounds;
    _columnUnknown = widget.columnUnknown;
    _controller = readingPageKey.currentState?.aiWorkspaceController;
    _controller?.addListener(_selectionChanged);
    if (Prefs().autoTranslateSelection) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _controller?.selection != null) {
          showLookup(LookupMode.translation);
        }
      });
    }
  }

  @override
  void dispose() {
    _disposing = true;
    _controller?.removeListener(_selectionChanged);
    final player = epubPlayerKey.currentState;
    if (player?.dismissLookupPreview == dismissLookup) {
      player?.dismissLookupPreview = null;
      player?.updateLookupGeometry = null;
    }
    _history?.remove();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final player = epubPlayerKey.currentState;
    final selection =
        readingPageKey.currentState?.aiWorkspaceController.selection;
    final renderBox = player?.context.findRenderObject() as RenderBox?;
    if (renderBox == null || !renderBox.hasSize) {
      return Stack(children: [widget.child]);
    }
    final origin = renderBox.localToGlobal(Offset.zero);
    final size = renderBox.size;
    final selectedRect =
        readingPageKey.currentState?.aiWorkspaceController.selectionAnchorRect;
    final selectionRect = selectedRect == null
        ? Rect.zero
        : Rect.fromLTRB(
            origin.dx + selectedRect.left * size.width,
            origin.dy + selectedRect.top * size.height,
            origin.dx + selectedRect.right * size.width,
            origin.dy + selectedRect.bottom * size.height);
    final bounds = _columnBounds;
    final columnRect = bounds == null
        ? null
        : Rect.fromLTRB(
            origin.dx + bounds.left * size.width,
            origin.dy + bounds.top * size.height,
            origin.dx + bounds.right * size.width,
            origin.dy + bounds.bottom * size.height);
    final viewport =
        Rect.fromLTWH(origin.dx, origin.dy, size.width, size.height);
    return LookupResultOverlay(
      readerRect: viewport,
      selectionRect: selectionRect,
      selectionColumnRect: columnRect,
      columnUnknown: _columnUnknown,
      toolbar: widget.child,
      toolbarVisible: !_toolbarHidden && _mode == null,
      toolbarMeasureKey: toolbarMeasureKey,
      result: _mode != null &&
              selection != null &&
              _selectionKey == _lookupSelectionKey
          ? PointerInterceptor(
              child: LookupPreview(
                  key: ValueKey(
                      '${selection.sessionId}-${selection.revision}-${selection.text}'),
                  content: selection.text,
                  contextText: selection.contextText,
                  position: selection.cfi,
                  mode: _mode!,
                  onModeChanged: showLookup,
                  onClose: dismissLookup))
          : null,
    );
  }
}
