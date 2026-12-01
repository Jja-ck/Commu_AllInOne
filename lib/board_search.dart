import 'package:html/parser.dart' as html;

import 'catalog.dart';
import 'public_page.dart';

typedef BoardLookup = Future<List<Board>> Function(
  Community community,
  String query,
);

Uri boardSearchPage(Community community, String query) {
  switch (community.host) {
    case 'gall.dcinside.com':
      // The public gallery search form represents escaped bytes with dots.
      final keyword = Uri.encodeComponent(query)
          .replaceAll('.', '%2E')
          .replaceAll('%', '.');
      return Uri.https('search.dcinside.com', '/gallery/q/$keyword');
    case 'bbs.ruliweb.com':
      return Uri.https(community.host, '/search', {'q': query});
    default:
      throw const BoardSearchFailure('이 커뮤니티의 공개 게시판 검색은 현재 연결할 수 없습니다.');
  }
}

Future<List<Board>> searchBoards(Community community, String query) async {
  final keyword = query.trim();
  if (keyword.isEmpty || keyword.length > 120) {
    throw const BoardSearchFailure('게시판 이름을 1~120자로 입력해 주세요.');
  }
  final uri = boardSearchPage(community, keyword);
  final (_, body) = await readPublicHtml(uri);
  return boardsFromPage(community, uri, body);
}

class BoardSearchFailure implements Exception {
  const BoardSearchFailure(this.message);
  final String message;
}

List<Board> boardsFromPage(Community community, Uri page, String body) {
  final document = html.parse(body);
  final isDc = community.host == 'gall.dcinside.com';
  final result =
      document.querySelector(isDc ? '.gallsch_result_all' : '#board_name');
  final secondary = isDc ? null : document.querySelector('#game_search');
  if (result == null || (!isDc && secondary == null)) {
    throw const BoardSearchFailure('커뮤니티 검색 화면이 바뀌었거나 접근이 제한되었습니다.');
  }

  final links = isDc
      ? result.querySelectorAll('.integrate_cont_list a.gallname_txt[href]')
      : [
          ...result.querySelectorAll('.search_result_list a.title[href]'),
          ...secondary!.querySelectorAll('.search_result_list a.title[href]'),
        ];
  final boards = <String, Board>{};
  for (final link in links) {
    final href = Uri.tryParse(link.attributes['href'] ?? '');
    if (href == null) continue;
    final target = page.resolveUri(href);
    if (target.scheme != 'https' ||
        target.host != community.host ||
        target.userInfo.isNotEmpty ||
        target.port != 443) continue;

    final category = isDc
        ? _dcCategory(target.path)
        : RegExp(r'^/game/[0-9]+/?$').hasMatch(target.path)
            ? '게임 게시판'
            : '일반 게시판';
    final id = target.queryParameters['id'];
    final Uri canonical;
    if (isDc) {
      if (category == null ||
          id == null ||
          !RegExp(r'^[a-zA-Z0-9_]+$').hasMatch(id)) continue;
      final path = target.path.endsWith('/') ? target.path : '${target.path}/';
      canonical = Uri.https(target.host, path, {'id': id});
      // DCInside uses child elements to indicate the gallery type.
      for (final marker in link.querySelectorAll('em')) {
        marker.remove();
      }
    } else {
      final path = target.path.replaceFirst(RegExp(r'/$'), '');
      if (!RegExp(r'^/(?:[a-z0-9_-]+/)+board/[0-9]+$|^/game/[0-9]+$')
          .hasMatch(path)) continue;
      canonical = Uri.https(target.host, path);
    }
    final title = link.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (title.isEmpty) continue;
    final board = Board(title, canonical.toString(), category: category ?? '');
    boards.putIfAbsent(board.key, () => board);
  }

  if (boards.isEmpty &&
      (links.isNotEmpty ||
          (isDc
              ? result.querySelector('.num')?.text.trim() != '0건'
              : result.querySelector('.empty_result') == null ||
                  secondary?.querySelector('.empty_result') == null))) {
    throw const BoardSearchFailure('공개 검색 결과를 읽을 수 없습니다.');
  }
  return boards.values.toList();
}

String? _dcCategory(String path) {
  switch (path.replaceFirst(RegExp(r'/$'), '')) {
    case '/board/lists':
      return '갤러리';
    case '/mgallery/board/lists':
      return '마이너 갤러리';
    case '/mini/board/lists':
      return '미니 갤러리';
    case '/person/board/lists':
      return '인물 갤러리';
    default:
      return null;
  }
}
