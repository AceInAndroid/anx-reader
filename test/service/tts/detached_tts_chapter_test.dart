import 'package:anx_reader/service/tts/models/detached_tts_chapter.dart';
import 'package:anx_reader/service/tts/models/tts_session_state.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final sentences = [
    for (var i = 0; i < 4; i++)
      TtsChapterSentence(index: i, text: 'Sentence $i', cfi: 'cfi$i'),
  ];

  test('system TTS can advance through cached sentences after reader closes',
      () {
    final chapter = DetachedTtsChapter(sentences, 1);
    var current = const TtsSentenceDetail(text: 'Sentence 1', cfi: 'cfi1');
    final second = chapter.nextAfter(current, chapterTitle: 'Chapter');
    expect(second?.text, 'Sentence 2');
    expect(second?.chapterTitle, 'Chapter');
    current = second!;
    expect(chapter.nextAfter(current, chapterTitle: 'Chapter')?.text,
        'Sentence 3');
    expect(
        chapter.nextAfter(
            const TtsSentenceDetail(text: 'Sentence 3', cfi: 'cfi3'),
            chapterTitle: 'Chapter'),
        isNull);
  });

  test('online TTS can fill a buffer without replaying the current sentence',
      () {
    final chapter = DetachedTtsChapter(sentences, 1);
    final first = chapter.collect(
        count: 2, offset: 1, includeCurrent: false, currentCfi: 'cfi1');
    expect(first.sentences.map((s) => s.text), ['Sentence 2', 'Sentence 3']);
    expect(first.reachedEnd, isTrue);
    final after = chapter.collect(
        count: 1, offset: 3, includeCurrent: false, currentCfi: 'cfi1');
    expect(after.sentences, isEmpty);
    expect(after.reachedEnd, isTrue);
  });
}
