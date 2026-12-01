import 'dart:convert';
import 'dart:io';

import 'package:community_viewer/board_posts.dart';
import 'package:community_viewer/catalog.dart';
import 'package:community_viewer/posts_screen.dart';
import 'package:community_viewer/public_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('본문에서 임시 주소를 건너뛰고 표시할 이미지 주소를 찾는다', () {
    final dc = Uri.parse(
        'https://gall.dcinside.com/mgallery/board/view/?id=test&no=12');
    final dcParts = postContentFromHtml(dc, '''
      <div class="gallview_contents"><div class="write_div">
        <p>첫 문장</p>
        <img data-original="data:image/gif;base64,AAAA"
             src="https://dcimg8.dcinside.co.kr/viewimage.php?id=1&amp;no=2">
        <img src="https://dcimg5.dcinside.com/dccon.php?no=3">
        <img src="https://example.com/external.png">
        <p>다음 문장</p>
      </div></div>
    ''');
    expect(dcParts.map((part) => part.runtimeType),
        [PostText, PostImage, PostImage, PostText]);
    expect((dcParts[1] as PostImage).url.queryParameters['no'], '2');

    final ruli =
        Uri.parse('https://bbs.ruliweb.com/userboard/board/12/read/34');
    final ruliParts = postContentFromHtml(ruli, '''
      <div class="view_content"><article>
        <a class="img_load" href="https://i1.ruliweb.com/img/post.webp">
          <img src="data:image/gif;base64,AAAA">
        </a>
      </article></div>
    ''');
    expect((ruliParts.single as PostImage).url.host, 'i1.ruliweb.com');
  });

  test('출처를 보내고 일반 파일로 제공된 이미지를 읽는다', () async {
    final referrer = Uri.parse('https://gall.dcinside.com/');
    final png = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+j3TcAAAAASUVORK5CYII=');
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      final response = request.response;
      if (request.headers.value(HttpHeaders.refererHeader) !=
          referrer.toString()) {
        response.statusCode = HttpStatus.forbidden;
      } else {
        response.headers.contentType = ContentType.binary;
        response
            .add(request.uri.path == '/image' ? png : utf8.encode('<html>'));
      }
      await response.close();
    });
    final image = Uri.http('127.0.0.1:${server.port}', '/image');
    await HttpOverrides.runWithHttpOverrides(() async {
      expect(await readPublicImage(image, referrer: referrer), png);
      await expectLater(
        readPublicImage(image.replace(path: '/html'), referrer: referrer),
        throwsA(isA<PublicPageFailure>()),
      );
    }, _LoopbackHttpOverrides());
  });

  testWidgets('게시판을 열고 다음 페이지와 선택한 글만 불러온다', (tester) async {
    const board =
        Board('테스트 게시판', 'https://bbs.ruliweb.com/userboard/board/700087');
    final calls = <(PostListKind, int)>[];
    final first = BoardPost('첫 글', Uri.parse('${board.url}/read/12'));
    final second = BoardPost('다음 글', Uri.parse('${board.url}/read/11'));
    final opened = <BoardPost>[];
    final commentPages = <int>[];
    await tester.pumpWidget(MaterialApp(
      home: PostsScreen(
        board: board,
        loadPage: (_, page,
            {required kind,
            noticeCategory,
            category,
            search,
            continuation}) async {
          calls.add((kind, page));
          if (kind == PostListKind.notice) {
            expect(noticeCategory, '309');
            return PostPage(
              [BoardPost('안내 글', Uri.parse('${board.url}/read/10'))],
              hasNext: false,
            );
          }
          return page == 1
              ? PostPage([first],
                  hasNext: true, hasBest: true, noticeCategory: '309')
              : PostPage([first, second], hasNext: false);
        },
        loadContent: (post) async {
          opened.add(post);
          return PostContent(
            const [PostText('본문을 앱 화면에 표시합니다.')],
            loadComments: (page) async {
              commentPages.add(page);
              if (page == 1) {
                return const PostCommentPage([
                  PostComment('1', [PostText('첫 댓글')], author: '작성자'),
                ], total: 2, hasNext: true);
              }
              if (commentPages.length == 2) {
                throw const PublicPageFailure('댓글을 불러오지 못했습니다.');
              }
              return const PostCommentPage([
                PostComment('1', [PostText('첫 댓글')], author: '작성자'),
                PostComment('2', [PostText('이어지는 답글')], isReply: true),
              ], total: 2, hasNext: false);
            },
          );
        },
      ),
    ));
    await tester.pumpAndSettle();
    expect(calls, [(PostListKind.latest, 1)]);
    expect(opened, isEmpty);
    expect(commentPages, isEmpty);
    expect(find.text('첫 글'), findsOneWidget);
    await tester.tap(find.text('게시글 더 보기'));
    await tester.pumpAndSettle();
    expect(calls, [(PostListKind.latest, 1), (PostListKind.latest, 2)]);
    expect(find.text('첫 글'), findsOneWidget);
    await tester.tap(find.text('공지'));
    await tester.pumpAndSettle();
    expect(calls.last, (PostListKind.notice, 1));
    expect(find.text('안내 글'), findsOneWidget);
    expect(find.text('첫 글'), findsNothing);
    await tester.tap(find.text('최신'));
    await tester.pumpAndSettle();
    expect(calls.length, 3);
    expect(find.text('안내 글'), findsNothing);
    await tester.tap(find.text('다음 글'));
    await tester.pumpAndSettle();
    expect(opened, [second]);
    expect(find.text('본문을 앱 화면에 표시합니다.'), findsOneWidget);
    expect(find.text('댓글 2개'), findsOneWidget);
    expect(find.text('첫 댓글'), findsOneWidget);
    await tester.tap(find.text('댓글 더 보기'));
    await tester.pumpAndSettle();
    expect(find.text('첫 댓글'), findsOneWidget);
    await tester.tap(find.text('댓글 다시 시도'));
    await tester.pumpAndSettle();
    expect(commentPages, [1, 2, 2]);
    expect(find.text('이어지는 답글'), findsOneWidget);
    expect(find.byIcon(Icons.subdirectory_arrow_right), findsOneWidget);
    expect(find.text('첫 댓글'), findsOneWidget);
    expect(find.text('댓글 더 보기'), findsNothing);
  });

  test('디시 분류와 작성자 검색을 유지하며 이전 검색 범위를 찾는다', () {
    final board = Uri.https('gall.dcinside.com', '/mgallery/board/lists/', {
      'id': 'test',
      'search_head': '140',
      's_type': 'search_name',
      's_keyword': 'ㅇㅇ',
    });
    final result = postsFromHtml(
      board,
      '''
      <input id="search_head" value="140"><input id="s_type" value="search_name">
      <input id="s_keyword" value="ㅇㅇ">
      <div class="center_box">
        <a onclick="listSearchHead('all')">전체</a>
        <a onclick="listSearchHead(0)">일반</a>
        <a onclick="listSearchHead(140)">질문</a>
      </div>
      <div class="gall_listwrap"><table class="gall_list"><tbody>
        <tr class="ub-content">
          <td class="gall_subject">질문</td>
          <td class="gall_tit"><a href="/mgallery/board/view/?id=test&amp;no=11">결과 글</a></td>
          <td class="gall_writer" data-nick="ㅇㅇ"></td>
        </tr>
        <tr class="ub-content" data-type="icon_notice">
          <td class="gall_subject">공지</td>
          <td class="gall_tit"><a href="/mgallery/board/view/?id=test&amp;no=10">상단 공지</a></td>
        </tr>
      </tbody></table></div>
      <div class="bottom_paging_box">
        <a href="/mgallery/board/lists/?id=other&amp;page=2&amp;search_head=140&amp;s_type=search_name&amp;s_keyword=.E3.85.87.E3.85.87">2</a>
        <a class="search_next" href="/mgallery/board/lists/?id=test&amp;page=1&amp;search_pos=-12000&amp;search_head=140&amp;s_type=search_name&amp;s_keyword=.E3.85.87.E3.85.87">다음검색</a>
      </div>
      ''',
      category: const PostCategory('140', '질문'),
      search: const PostSearch(PostSearchField.author, 'ㅇㅇ'),
    );
    expect(result.categories.map((category) => category.id), ['0', '140']);
    expect(result.posts.single.title, '결과 글');
    expect(result.posts.single.author, 'ㅇㅇ');
    expect(result.nextSearchSection, isTrue);
    expect(result.nextSearchPage?.queryParameters['search_pos'], '-12000');
  });

  test('루리웹 빈 검색 결과에서 다른 게시판의 추천 글을 건너뛴다', () {
    final result = postsFromHtml(
      Uri.parse('https://bbs.ruliweb.com/community/board/123'
          '?search_type=subject&search_key=unmatched'),
      '''
      <div class="board_main"><table class="board_list_table"><tbody>
        <tr class="table_body">
          <td class="subject"><a class="subject_link" href="/community/board/456/read/8">다른 게시판 추천 글</a></td>
        </tr>
      </tbody></table></div>
      <div class="search_wrapper">
        <select name="search_type"><option value="subject" selected>제목</option></select>
        <input name="search_key" value="unmatched">
      </div>
      ''',
      search: const PostSearch(PostSearchField.title, 'unmatched'),
    );
    expect(result.posts, isEmpty);
    expect(result.hasNext, isFalse);
  });

  testWidgets('마지막 분류 탭에서 종류를 고르고 세 가지 기준으로 글을 검색한다', (tester) async {
    const board =
        Board('테스트 게시판', 'https://bbs.ruliweb.com/community/board/123');
    const category = PostCategory('9', '질문');
    final result = BoardPost('찾은 게시글', Uri.parse('${board.url}/read/34'),
        author: '테스트 작성자');
    final more = Uri.parse('${board.url}?page=2');
    final searches = <(PostSearchField, String, Uri?)>[];
    final categories = <String?>[];
    await tester.pumpWidget(MaterialApp(
      home: PostsScreen(
        board: board,
        loadPage: (_, page,
            {required kind,
            noticeCategory,
            category,
            search,
            continuation}) async {
          if (search != null) {
            searches.add((search.field, search.keyword, continuation));
            expect(category?.id, '9');
            return PostPage([result],
                hasNext: continuation == null,
                nextSearchPage: continuation == null ? more : null);
          }
          categories.add(category?.id);
          return PostPage(
            [BoardPost(category == null ? '전체 게시물' : '분류 게시물', result.url)],
            hasNext: false,
            hasBest: true,
            categories: const [PostCategory('9', '질문')],
          );
        },
        loadContent: (_) async => PostContent(
          const [PostText('검색 결과에서 연 본문')],
          loadComments: (_) async =>
              const PostCommentPage([], total: 0, hasNext: false),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(tester.getCenter(find.text('분류')).dx,
        greaterThan(tester.getCenter(find.text('공지')).dx));
    await tester.tap(find.text('분류'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(category.label));
    await tester.pumpAndSettle();
    expect(categories, [null, '9']);
    expect(find.text('분류 게시물'), findsOneWidget);
    expect(find.text('전체 게시물'), findsNothing);

    await tester.tap(find.byTooltip('게시글 검색'));
    await tester.pumpAndSettle();
    final criteria = find.byType(DropdownButton<PostSearchField>);
    expect(criteria, findsOneWidget);
    expect(tester.widget<DropdownButton<PostSearchField>>(criteria).value,
        PostSearchField.title);
    await tester.enterText(find.byType(TextField), '검색어');
    await tester.tap(find.byTooltip('검색'));
    await tester.pumpAndSettle();
    await tester.tap(criteria);
    await tester.pumpAndSettle();
    await tester.tap(find.text('제목+내용').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('검색 결과 더 보기'));
    await tester.pumpAndSettle();
    await tester.tap(criteria);
    await tester.pumpAndSettle();
    await tester.tap(find.text('작성자').last);
    await tester.pumpAndSettle();
    expect(tester.widget<DropdownButton<PostSearchField>>(criteria).value,
        PostSearchField.author);
    expect(searches, [
      (PostSearchField.title, '검색어', null),
      (PostSearchField.titleAndBody, '검색어', null),
      (PostSearchField.titleAndBody, '검색어', more),
      (PostSearchField.author, '검색어', null),
    ]);
    expect(find.textContaining('테스트 작성자'), findsOneWidget);
    await tester.tap(find.text('찾은 게시글'));
    await tester.pumpAndSettle();
    expect(find.text('검색 결과에서 연 본문'), findsOneWidget);
  });
}

class _LoopbackHttpOverrides extends HttpOverrides {}
