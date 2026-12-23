import 'package:anx_reader/service/tts/models/tts_sentence.dart';
import 'package:anx_reader/service/tts/models/tts_session_state.dart';

/// Sentence data retained while the reader WebView is unavailable.
class DetachedTtsChapter {
  DetachedTtsChapter(this.sentences, int currentIndex)
      : currentIndex = currentIndex.clamp(0, sentences.length);

  final List<TtsChapterSentence> sentences;
  int currentIndex;

  int indexOf({String? cfi, String? text}) {
    if (cfi != null && cfi.isNotEmpty) {
      final index = sentences.indexWhere((sentence) => sentence.cfi == cfi);
      if (index >= 0) return index;
    }
    if (text != null && text.isNotEmpty) {
      final index = sentences.indexWhere((sentence) => sentence.text == text);
      if (index >= 0) return index;
    }
    return currentIndex;
  }

  void advanceTo(TtsSentenceDetail detail) {
    currentIndex = indexOf(cfi: detail.cfi, text: detail.text);
  }

  TtsSentenceDetail? nextAfter(
    TtsSentenceDetail after, {
    required String chapterTitle,
  }) {
    final next = indexOf(cfi: after.cfi, text: after.text) + 1;
    if (next >= sentences.length) return null;
    currentIndex = next;
    final sentence = sentences[next];
    return TtsSentenceDetail(
      text: sentence.text,
      cfi: sentence.cfi,
      chapterTitle: chapterTitle,
      sentenceIndex: sentence.index,
      totalSentences: sentences.length,
    );
  }

  ({List<TtsSentence> sentences, bool reachedEnd}) collect({
    required int count,
    required int offset,
    required bool includeCurrent,
    String? currentCfi,
  }) {
    final current = indexOf(cfi: currentCfi);
    final start =
        (current + (includeCurrent ? 0 : offset)).clamp(0, sentences.length);
    final end = (start + count).clamp(start, sentences.length);
    return (
      sentences: [
        for (var i = start; i < end; i++)
          TtsSentence(text: sentences[i].text, cfi: sentences[i].cfi),
      ],
      reachedEnd: end == sentences.length,
    );
  }
}
