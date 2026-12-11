import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/core/network/clearance/hidden_browsers.dart';

import 'fakes.dart';

void main() {
  const fast = Duration(milliseconds: 5);

  test('a page opens, is sent to a site past its check, answers, closes', () async {
    final page = FakePage(
      const [Step.blank(), Step.check(), Step.check(), Step('Anime site')],
      onEvaluate: (script) async => '{"status":"ok","n":2}',
    );
    final browsers = HiddenBrowsers(() async => page, pollEvery: fast);

    final opened = await browsers.answer({'action': 'open'});
    final id = opened['value']! as String;
    expect(browsers.open, 1);

    final went = await browsers.answer({
      'action': 'navigate',
      'browser': id,
      'url': 'https://anime.example/watch/1',
    });
    expect(went, {'value': null});
    expect(page.loaded, 'https://anime.example/watch/1');

    final read = await browsers.answer({
      'action': 'evaluate',
      'browser': id,
      'script': 'window.state',
    });
    expect(read['value'], {'status': 'ok', 'n': 2});

    await browsers.answer({'action': 'close', 'browser': id});
    expect(page.disposed, isTrue);
    expect(browsers.open, 0);
    expect(
      (await browsers.answer({'action': 'evaluate', 'browser': id}))['error'],
      contains('closed'),
    );
  });

  test("a check that doesn't clear, or a block, is said as such", () async {
    final stuck = HiddenBrowsers(
      () async => FakePage(const [Step.blank(), Step.check()]),
      pollEvery: fast,
    );
    final id = (await stuck.answer({'action': 'open'}))['value'];
    final answer = await stuck.answer({
      'action': 'navigate',
      'browser': id,
      'url': 'https://anime.example/',
      'timeoutMs': 1000,
    });
    expect(answer['error'], "The site's bot check did not clear");

    final refused = await stuck.answer({
      'action': 'navigate',
      'browser': id,
      'url': 'file:///etc/passwd',
    });
    expect(refused['error'], contains('web address'));
  });

  test('pages are bounded, and one left open closes by itself', () async {
    final pages = <FakePage>[];
    final browsers = HiddenBrowsers(
      () async => (pages..add(FakePage(const [Step('Site')]))).last,
      most: 1,
      idleLimit: const Duration(milliseconds: 50),
    );
    await browsers.answer({'action': 'open'});
    expect(
      (await browsers.answer({'action': 'open'}))['error'],
      contains('Too many'),
    );
    await Future<void>.delayed(const Duration(milliseconds: 120));
    expect(pages.single.disposed, isTrue);
    expect(browsers.open, 0);
  });

  test('waiting for an element answers once the page has it', () async {
    var looks = 0;
    final browsers = HiddenBrowsers(
      () async => FakePage(
        const [Step('Site')],
        onEvaluate: (_) async => ++looks >= 3 ? 'true' : 'false',
      ),
      pollEvery: fast,
    );
    final id = (await browsers.answer({'action': 'open'}))['value'];
    await browsers.answer({
      'action': 'navigate',
      'browser': id,
      'url': 'https://anime.example/',
    });
    final found = await browsers.answer({
      'action': 'waitFor',
      'browser': id,
      'script': '!!document.querySelector("#player")',
    });
    expect(found, {'value': true});
    expect(looks, 3);
    await browsers.closeAll();
  });
}
