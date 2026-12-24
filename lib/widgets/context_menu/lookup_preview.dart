import 'package:anx_reader/l10n/generated/L10n.dart';
import 'package:anx_reader/config/shared_preference_provider.dart';
import 'package:anx_reader/page/reading_page.dart';
import 'package:anx_reader/service/vocabulary_capture_service.dart';
import 'package:anx_reader/utils/toast/common.dart';
import 'package:anx_reader/service/dictionary/english_dictionary.dart';
import 'package:anx_reader/service/dictionary/reading_lookup_candidate_resolver.dart';
import 'package:anx_reader/service/dictionary/pronunciation_player.dart';
import 'package:anx_reader/service/translate/index.dart';
import 'package:anx_reader/widgets/context_menu/translation_menu.dart';
import 'package:flutter/material.dart';

/// A quick result, not an AI conversation. Only one instance is shown per selection.
enum LookupMode { dictionary, translation }

class LookupPreview extends StatefulWidget {
  const LookupPreview(
      {super.key,
      required this.content,
      this.contextText,
      this.position,
      required this.mode,
      required this.onModeChanged,
      this.onExpand,
      this.onClose,
      this.dictionaryLookup = EnglishDictionaryService.lookup});

  final String content;
  final String? contextText;
  final String? position;
  final LookupMode mode;
  final ValueChanged<LookupMode> onModeChanged;
  final VoidCallback? onExpand;
  final VoidCallback? onClose;
  final Future<EnglishDictionaryEntry?> Function(String) dictionaryLookup;

  @override
  State<LookupPreview> createState() => _LookupPreviewState();
}

class _LookupPreviewState extends State<LookupPreview> {
  Future<EnglishDictionaryEntry?>? _entry;
  Future<String>? _translation;
  bool _expanded = false;
  bool _adding = false;
  bool _added = false;

  Future<void> _addVocabulary() async {
    final player = epubPlayerKey.currentState;
    if (player == null || _adding) return;
    setState(() => _adding = true);
    try {
      await VocabularyCaptureService.captureQuick(
        word: widget.content.trim(),
        bookId: player.book.id.toString(),
        bookTitle: player.book.title,
        chapterId: player.chapterHref,
        chapterTitle: player.chapterTitle,
        contextText: widget.contextText,
        position: widget.position,
      );
      if (mounted) setState(() => _added = true);
    } catch (_) {
      if (mounted) AnxToast.show(L10n.of(context).commonFailed);
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  void _load() {
    if (widget.mode == LookupMode.dictionary &&
        EnglishDictionaryService.isEnglishWord(widget.content.trim())) {
      _entry = widget.dictionaryLookup(widget.content.trim());
    }
    if (widget.mode == LookupMode.translation) {
      final preferred = Prefs().translateService;
      final fast = preferred.isWebView
          ? resolveFastTextTranslateService(preferred)
          : preferred;
      _translation = fast == null
          ? null
          : translateTextOnlyCached(widget.content,
              service: fast, contextText: widget.contextText);
    }
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant LookupPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.content != widget.content ||
        oldWidget.mode != widget.mode ||
        oldWidget.dictionaryLookup != widget.dictionaryLookup ||
        oldWidget.contextText != widget.contextText) {
      _load();
      _added = false;
    }
  }

  Widget _dictionaryBody(BuildContext context) => FutureBuilder<
          EnglishDictionaryEntry?>(
      future: _entry,
      builder: (context, snapshot) {
        final l = L10n.of(context);
        if (snapshot.connectionState != ConnectionState.done) {
          return const Padding(
              padding: EdgeInsets.all(16),
              child: Center(child: CircularProgressIndicator()));
        }
        final entry = snapshot.data;
        if (snapshot.hasError ||
            entry == null ||
            (entry.definitionEn?.isEmpty ?? true)) {
          return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l.commonFailed),
                TextButton(
                    onPressed: () => setState(() {
                          _entry =
                              widget.dictionaryLookup(widget.content.trim());
                        }),
                    child: Text(l.commonRetry)),
              ]);
        }
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (entry.phonetic?.isNotEmpty == true) Text(entry.phonetic!),
                if (entry.partOfSpeech?.isNotEmpty == true)
                  Text(entry.partOfSpeech!,
                      style: Theme.of(context).textTheme.labelLarge),
                if (entry.audioUrl != null)
                  IconButton(
                      tooltip: l.selectionPronounce,
                      constraints:
                          const BoxConstraints(minWidth: 48, minHeight: 48),
                      onPressed: () => PronunciationPlayer()
                          .play(text: widget.content, audioUrl: entry.audioUrl),
                      icon: const Icon(Icons.volume_up_outlined)),
              ]),
          const SizedBox(height: 6),
          Text(entry.definitionEn!),
          if (Prefs().bottomNavigatorShowVocabulary) ...[
            const SizedBox(height: 10),
            TextButton.icon(
                onPressed: _adding || _added ? null : _addVocabulary,
                icon: Icon(_added ? Icons.check : Icons.library_add_outlined),
                label: Text(_added ? l.vocabularyAdded : l.vocabularyAdd)),
          ],
        ]);
      });

  Widget _translationBody(BuildContext context) {
    if (_expanded || _translation == null) {
      return TranslationMenu(
          key: ValueKey('translation-${widget.content}'),
          content: widget.content,
          contextText: widget.contextText,
          position: widget.position,
          axis: Axis.horizontal,
          decoration: const BoxDecoration(),
          candidate: ReadingLookupCandidateResolver.resolve(widget.content),
          embedded: true,
          compact: true,
          translateImmediately: true);
    }
    return FutureBuilder<String>(
        future: _translation,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError || snapshot.data?.trim().isEmpty != false) {
            return TextButton(
                onPressed: () => setState(_load),
                child: Text(L10n.of(context).commonRetry));
          }
          return SelectableText(snapshot.data!);
        });
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
      builder: (context, constraints) => _buildFrame(context, constraints));

  Widget _buildFrame(BuildContext context, BoxConstraints constraints) {
    final compactHeader = constraints.maxHeight < 180;
    final l = L10n.of(context);
    final theme = Theme.of(context);
    final ink = Prefs().isEInkMode;
    final word = EnglishDictionaryService.isEnglishWord(widget.content.trim());
    return Material(
      key: const ValueKey('lookup-shell'),
      elevation: ink ? 0 : 4,
      color: ink ? Colors.white : theme.colorScheme.surface,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(ink ? 0 : 12),
          side: BorderSide(
              color: ink ? Colors.black : theme.colorScheme.outlineVariant,
              width: ink ? 1.5 : 1)),
      clipBehavior: Clip.antiAlias,
      child: DefaultTextStyle.merge(
          style: TextStyle(
              color: ink ? Colors.black : theme.colorScheme.onSurface),
          child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                    key: const ValueKey('lookup-header'),
                    padding: const EdgeInsets.fromLTRB(12, 4, 4, 0),
                    child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(children: [
                            Expanded(
                                child: Text(widget.content,
                                    maxLines: compactHeader ? 1 : 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.titleMedium
                                        ?.copyWith(
                                            color: ink ? Colors.black : null,
                                            fontWeight: FontWeight.w600))),
                            IconButton(
                                key: const ValueKey('lookup-close'),
                                tooltip: l.close,
                                color: ink ? Colors.black : null,
                                constraints: const BoxConstraints(
                                    minWidth: 48, minHeight: 48),
                                onPressed: widget.onClose,
                                icon: const Icon(Icons.close)),
                          ]),
                          if (!compactHeader)
                            Wrap(spacing: 6, children: [
                              if (word)
                                TextButton(
                                    onPressed: () => widget
                                        .onModeChanged(LookupMode.dictionary),
                                    style: TextButton.styleFrom(
                                        foregroundColor:
                                            ink ? Colors.black : null,
                                        minimumSize: const Size(48, 48),
                                        backgroundColor:
                                            widget.mode == LookupMode.dictionary
                                                ? theme.colorScheme
                                                    .surfaceContainerHighest
                                                : null),
                                    child: Text(l.contextMenuLookup)),
                              TextButton(
                                  onPressed: () => widget
                                      .onModeChanged(LookupMode.translation),
                                  style: TextButton.styleFrom(
                                      foregroundColor:
                                          ink ? Colors.black : null,
                                      minimumSize: const Size(48, 48),
                                      backgroundColor:
                                          widget.mode == LookupMode.translation
                                              ? theme.colorScheme
                                                  .surfaceContainerHighest
                                              : null),
                                  child: Text(l.contextMenuTranslate)),
                            ]),
                        ])),
                Divider(
                    height: 1,
                    color:
                        ink ? Colors.black : theme.colorScheme.outlineVariant),
                Flexible(
                    fit: FlexFit.loose,
                    child: SingleChildScrollView(
                        key: const ValueKey('lookup-body-scroll'),
                        padding: const EdgeInsets.all(12),
                        child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (!word || widget.content.length > 40) ...[
                                Text(widget.content),
                                const SizedBox(height: 10)
                              ],
                              widget.mode == LookupMode.dictionary && word
                                  ? _dictionaryBody(context)
                                  : _translationBody(context),
                              if (widget.onExpand != null)
                                Align(
                                    alignment: Alignment.centerRight,
                                    child: IconButton(
                                        onPressed: () {
                                          setState(
                                              () => _expanded = !_expanded);
                                          widget.onExpand?.call();
                                        },
                                        icon: Icon(_expanded
                                            ? Icons.close_fullscreen
                                            : Icons.open_in_full))),
                            ]))),
              ])),
    );
  }
}
