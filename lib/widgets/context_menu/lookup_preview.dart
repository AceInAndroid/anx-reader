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
      this.dictionaryLookup = EnglishDictionaryService.lookup});

  final String content;
  final String? contextText;
  final String? position;
  final LookupMode mode;
  final ValueChanged<LookupMode> onModeChanged;
  final VoidCallback? onExpand;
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

  @override
  Widget build(BuildContext context) {
    final isWord =
        EnglishDictionaryService.isEnglishWord(widget.content.trim());
    final l10n = L10n.of(context);
    final lookupLabel = l10n.localeName.startsWith('zh') ? '查词' : 'Dictionary';
    return Material(
      elevation: 8,
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 4, 0),
              child: Row(children: [
                Expanded(
                    child: Text(widget.content,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleSmall)),
                if (isWord)
                  TextButton(
                      onPressed: () =>
                          widget.onModeChanged(LookupMode.dictionary),
                      child: Text(lookupLabel)),
                TextButton(
                    onPressed: () =>
                        widget.onModeChanged(LookupMode.translation),
                    child: Text(L10n.of(context).contextMenuTranslate)),
              ])),
          const Divider(height: 1),
          Flexible(
              child: SingleChildScrollView(
                  padding: const EdgeInsets.all(12),
                  child: widget.mode == LookupMode.dictionary && isWord
                      ? FutureBuilder<EnglishDictionaryEntry?>(
                          future: _entry,
                          builder: (context, snapshot) {
                            if (snapshot.connectionState !=
                                ConnectionState.done) {
                              return const Center(
                                  child: CircularProgressIndicator());
                            }
                            final entry = snapshot.data;
                            if (snapshot.hasError ||
                                entry == null ||
                                (entry.definitionEn?.isEmpty ?? true)) {
                              return Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(L10n.of(context).commonFailed),
                                    TextButton(
                                        onPressed: () => setState(() {
                                              _entry = widget.dictionaryLookup(
                                                  widget.content.trim());
                                            }),
                                        child:
                                            Text(L10n.of(context).commonRetry)),
                                  ]);
                            }
                            return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (entry.phonetic != null)
                                    Text(entry.phonetic!),
                                  if (entry.audioUrl != null)
                                    IconButton(
                                        tooltip: 'Pronunciation',
                                        onPressed: () => PronunciationPlayer()
                                            .play(
                                                text: widget.content,
                                                audioUrl: entry.audioUrl),
                                        icon: const Icon(
                                            Icons.volume_up_outlined)),
                                  if (entry.partOfSpeech != null)
                                    Text(entry.partOfSpeech!),
                                  Text(entry.definitionEn!),
                                  if (Prefs().bottomNavigatorShowVocabulary)
                                    TextButton.icon(
                                      onPressed: _adding || _added
                                          ? null
                                          : _addVocabulary,
                                      icon: Icon(_added
                                          ? Icons.check
                                          : Icons.library_add_outlined),
                                      label: Text(_added
                                          ? L10n.of(context).vocabularyAdded
                                          : L10n.of(context).vocabularyAdd),
                                    ),
                                ]);
                          })
                      : _expanded
                          ? TranslationMenu(
                              content: widget.content,
                              contextText: widget.contextText,
                              position: widget.position,
                              axis: Axis.horizontal,
                              decoration: const BoxDecoration(),
                              candidate: ReadingLookupCandidateResolver.resolve(
                                  widget.content),
                              embedded: true,
                              translateImmediately: true)
                          : FutureBuilder<String>(
                              future: _translation,
                              builder: (context, snapshot) {
                                if (_translation == null) {
                                  // The configured web translator has no text API. Render
                                  // its existing WebView in the scrollable card instead of
                                  // showing a placeholder with no translation result.
                                  return TranslationMenu(
                                    content: widget.content,
                                    contextText: widget.contextText,
                                    position: widget.position,
                                    axis: Axis.horizontal,
                                    decoration: const BoxDecoration(),
                                    candidate:
                                        ReadingLookupCandidateResolver.resolve(
                                            widget.content),
                                    embedded: true,
                                    translateImmediately: true,
                                  );
                                }
                                if (snapshot.connectionState !=
                                    ConnectionState.done) {
                                  return const Center(
                                      child: CircularProgressIndicator());
                                }
                                if (snapshot.hasError ||
                                    snapshot.data?.trim().isEmpty != false) {
                                  return TextButton(
                                    onPressed: () => setState(() => _load()),
                                    child: Text(l10n.commonRetry),
                                  );
                                }
                                return SelectableText(snapshot.data!);
                              },
                            ))),
          if (widget.onExpand != null)
            Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                    onPressed: () {
                      setState(() => _expanded = !_expanded);
                      widget.onExpand?.call();
                    },
                    child: Icon(_expanded
                        ? Icons.close_fullscreen
                        : Icons.open_in_full))),
        ],
      ),
    );
  }
}
