import 'package:community_viewer/board_search.dart';
import 'package:community_viewer/catalog.dart';
import 'package:community_viewer/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('community_viewer/platform');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('공개 페이지의 결과 영역에서 같은 커뮤니티의 주소만 정규화한다', () {
    final dc = communities.first;
    final page = boardSearchPage(dc, '철권');
    expect(page.path, '/gallery/q/.EC.B2.A0.EA.B6.8C');
    final result = boardsFromPage(dc, page, """
      <div class="gallsch_result_all">
        <span class="num">3건</span>
        <ul class="integrate_cont_list">
          <li><a class="gallname_txt" href="https://gall.dcinside.com/mgallery/board/lists/?id=tk8&amp;page=2">철권8<em>ⓜ</em></a></li>
          <li><a class="gallname_txt" href="https://gall.dcinside.com/mgallery/board/lists/?id=tk8#list">중복</a></li>
          <li><a class="gallname_txt" href="https://bbs.ruliweb.com/userboard/board/700087">다른 사이트</a></li>
        </ul>
      </div>
    """);
    expect(result.single.title, '철권8');
    expect(result.single.category, '마이너 갤러리');
    expect(result.single.url,
        'https://gall.dcinside.com/mgallery/board/lists/?id=tk8');

    expect(
        boardsFromPage(dc, page,
            '<div class="gallsch_result_all"><span class="num">0건</span></div>'),
        isEmpty);
    expect(() => boardsFromPage(dc, page, '<html>접근 제한</html>'),
        throwsA(isA<BoardSearchFailure>()));
  });

  test('루리웹은 게시글보다 일반·게임 게시판 결과를 사용한다', () {
    final ruli = communities[1];
    final page = boardSearchPage(ruli, '블루 아카이브');
    expect(page.queryParameters['q'], '블루 아카이브');
    final result = boardsFromPage(ruli, page, """
      <div id="board_name"><ul class="search_result_list">
        <li><a class="title" href="/userboard/board/700087">블루 아카이브</a></li>
      </ul></div>
      <div id="game_search"><ul class="search_result_list">
        <li><a class="title" href="/game/85438">블루 아카이브</a></li>
      </ul></div>
      <div id="board_search"><ul class="search_result_list">
        <li><a class="title" href="/userboard/board/700087/read/1">개별 글</a></li>
      </ul></div>
    """);
    expect(result.map((board) => board.category), ['일반 게시판', '게임 게시판']);
  });

  testWidgets('커뮤니티 선택 후 검색하고 기존 목록 밖의 결과를 등록·복원한다', (tester) async {
    var saved = '[{"title":"그래픽카드","url":"https://quasarzone.com/bbs/qf_vga"}]';
    var calls = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'readBoards') return saved;
      if (call.method == 'writeBoards') saved = call.arguments as String;
      return null;
    });

    final app = CommunityApp(lookup: (community, query) async {
      calls++;
      expect(community.name, '디시인사이드');
      expect(query, '철권');
      return const [
        Board('철권 갤러리', 'https://gall.dcinside.com/board/lists/?id=tekken'),
      ];
    });
    await tester.pumpWidget(app);
    await tester.pumpAndSettle();
    expect(find.byType(ListView), findsNothing);
    expect(find.text('등록한 게시판 0개'), findsNothing);
    await tester.tap(find.text('탐색'));
    await tester.pumpAndSettle();
    expect(find.text('퀘이사존'), findsNothing);
    expect(find.text('루리웹'), findsOneWidget);
    await tester.tap(find.text('디시인사이드'));
    await tester.pumpAndSettle();

    expect(find.text('블루 아카이브 갤러리'), findsNothing);
    await tester.enterText(find.byType(TextField), '철권');
    await tester.tap(find.byTooltip('검색'));
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(find.byType(AlertDialog), findsNothing);
    await tester.tap(find.text('철권 갤러리'));
    await tester.pumpAndSettle();

    expect(find.text('등록한 게시판 1개'), findsOneWidget);
    await tester.pumpWidget(const CommunityApp(key: ValueKey('restart')));
    await tester.pumpAndSettle();
    expect(find.text('철권 갤러리'), findsOneWidget);
  });
}
