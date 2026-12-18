import 'dart:convert';

import 'package:cb_file_manager/services/ai/agent_tool_catalog.dart';
import 'package:cb_file_manager/services/ai/agent_web_search.dart';
import 'package:cb_file_manager/services/ai/tool_executor.dart';
import 'package:flutter_test/flutter_test.dart';

String exaReply(String text) =>
    'event: message\ndata: ${jsonEncode({
      'result': {
        'content': [
          {'type': 'text', 'text': text},
        ],
      },
      'jsonrpc': '2.0',
      'id': 1,
    })}\n\n';

final limited =
    'event: message\ndata: ${jsonEncode({
      'result': {
        '_meta': {'ai.exa/rateLimited': true},
        'content': [
          {'type': 'text', 'text': "You've hit Exa's free MCP rate limit."},
        ],
        'isError': true,
      },
      'jsonrpc': '2.0',
      'id': 1,
    })}\n\n';

const twoPages =
    'Title: Can I delete dxcache?\nURL: https://answers.microsoft.com/a\n'
    'Published: N/A\nAuthor: N/A\nHighlights:\nCached shaders.\n\n---\n\n'
    'A rule inside the page.\n\n---\n\n'
    'Title: Shader cache\nURL: https://example.com/b\nHighlights:\nSafe.';

final superUser = jsonEncode({
  'items': [
    {
      'question_id': 42,
      'title': 'Safe to delete &quot;Download&quot;',
      'excerpt': 'It is <span class="highlight">safe</span> &hellip;',
    },
  ],
});

void main() {
  late List<({Uri uri, String? body})> requests;
  late List<Duration> waits;
  late DateTime clock;

  AgentWebSearch search(WebSearchReply Function(Uri uri) respond) =>
      AgentWebSearch(
        platform: 'Windows',
        privateNames: const ['ngtan', 'DESKTOP-7'],
        now: () => clock,
        wait: (duration) async {
          waits.add(duration);
          clock = clock.add(duration);
        },
        fetch: (uri, body) async {
          requests.add((uri: uri, body: body));
          return respond(uri);
        },
      );

  setUp(() {
    requests = [];
    waits = [];
    clock = DateTime(2026, 12, 16);
    AgentToolCatalog.debugIsMobile = false;
  });
  tearDown(() => AgentToolCatalog.debugIsMobile = null);

  test('only cleaned names may leave the computer', () {
    String? clean(String raw) => AgentWebSearch.sanitize(
      raw,
      privateNames: const ['ngtan', 'DESKTOP-7'],
    );
    expect(clean('NVIDIA DXCache'), 'NVIDIA DXCache');
    expect(
      clean(r'C:\Users\ngtan\AppData\Local\NVIDIA\DXCache'),
      'AppData Local NVIDIA DXCache',
    );
    expect(clean('/Users/someone/Library/Caches/pnpm'), 'Library Caches pnpm');
    expect(clean(r'c:/users/Other Person/.gradle'), '.gradle');
    expect(
      clean('Chrome profile of NGTAN on desktop-7'),
      isNot(contains('NGTAN')),
    );
    expect(clean('backup a.b@mail.com Outlook'), 'backup Outlook');
    expect(clean(r'D:\Documents\Divorce papers'), isNull);
    expect(clean(r'C:\Users\ngtan\OneDrive - Work\Salaries'), isNull);
    expect(clean(r'C:\Users\ngtan'), isNull);
    expect(clean('x' * 500)!.length, 120);
  });

  test('reads Exa pages and caches them for the next question', () async {
    final web = search((_) => (status: 200, body: exaReply(twoPages)));
    final args = {
      'queries': [r'C:\Users\ngtan\AppData\Local\NVIDIA\DXCache'],
    };
    final data = await web.execute(args);
    final result = (data['results'] as List).single as Map;
    expect(result['via'], 'Exa');
    expect(
      [for (final page in result['pages'] as List) page['url']],
      ['https://answers.microsoft.com/a', 'https://example.com/b'],
    );
    expect(requests.single.body, contains('NVIDIA DXCache'));
    expect(requests.single.body, isNot(contains('ngtan')));
    await web.execute(args);
    expect(requests, hasLength(1));
  });

  test('spaces requests and falls back to Super User at the limit', () async {
    final web = search(
      (uri) => uri.host == 'mcp.exa.ai'
          ? (status: 200, body: limited)
          : (status: 200, body: superUser),
    );
    final data = await web.execute({
      'queries': ['SoftwareDistribution', 'CrashDumps'],
    });
    final results = data['results'] as List;
    expect(results.map((r) => r['via']), ['Super User', 'Super User']);
    expect(results.first['pages'].single, {
      'title': 'Safe to delete "Download"',
      'url': 'https://superuser.com/q/42',
      'text': 'It is safe …',
    });
    // One retry, then Exa rests instead of being asked for every name.
    expect(requests.where((r) => r.uri.host == 'mcp.exa.ai'), hasLength(2));
    expect(waits, hasLength(1));
  });

  test('an empty fallback is not remembered as an unknown folder', () async {
    var exaLimited = true;
    final web = search(
      (uri) => uri.host != 'mcp.exa.ai'
          ? (status: 200, body: '{"items":[]}')
          : (status: 200, body: exaLimited ? limited : exaReply(twoPages)),
    );
    final args = {
      'queries': ['NVIDIA DXCache'],
    };
    final first = await web.execute(args);
    expect(first['web_unavailable'], isNotNull);
    expect(first, isNot(contains('results')));

    exaLimited = false;
    clock = clock.add(const Duration(minutes: 2));
    final second = await web.execute(args);
    expect((second['results'] as List).single['via'], 'Exa');
  });

  test('lookups pause after both sources fail', () async {
    final web = search((_) => throw 'offline');
    expect(web.isAvailable, isTrue);
    await web.execute({
      'queries': ['WinSxS'],
    });
    expect(web.isAvailable, isFalse);
    clock = clock.add(const Duration(minutes: 2));
    expect(web.isAvailable, isTrue);
  });

  test('an unreachable web is reported, not failed or retried', () async {
    final tools = ToolExecutor(webSearch: search((_) => throw 'offline'));
    final result = await tools.execute(
      const ToolCall(
        name: 'web_search',
        arguments: {
          'queries': ['WinSxS', r'D:\Photos\Wedding'],
        },
      ),
    );
    expect(result.success, isTrue);
    final data = jsonDecode(result.output) as Map;
    expect(data['web_unavailable']['queries'], ['WinSxS']);
    expect(data['not_searched']['queries'], [r'D:\Photos\Wedding']);
    expect(data, isNot(contains('results')));
  });

  test('results fit a small context and keep every query', () async {
    final long = [
      for (var i = 0; i < 3; i++)
        'Title: T$i\nURL: https://example.com/$i\nHighlights:\n${'word ' * 600}',
    ].join('\n\n---\n\n');
    final data = await search((_) => (status: 200, body: exaReply(long)))
        .execute({
          'queries': ['aa', 'bb', 'cc'],
        }, maxChars: 1500);
    expect(jsonEncode(data).length, lessThanOrEqualTo(1500));
    expect(data['results'], hasLength(3));
  });

  test('the desktop agent has the tool and phones do not', () {
    String? validate(Object? queries) =>
        AgentToolCatalog.validate('web_search', {'queries': queries});
    expect(AgentToolCatalog.definitions, contains('web_search'));
    expect(AgentToolCatalog.approvalTools, isNot(contains('web_search')));
    expect(validate(['WinSxS']), isNull);
    expect(validate(<String>[]), isNotNull);
    expect(validate(List.filled(6, 'a')), contains('At most 5'));
    AgentToolCatalog.debugIsMobile = true;
    expect(AgentToolCatalog.names, isNot(contains('web_search')));
  });
}
