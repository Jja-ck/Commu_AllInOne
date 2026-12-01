import 'dart:typed_data';

import 'package:html/dom.dart';
import 'package:html/parser.dart' as html;

import 'catalog.dart';
import 'public_page.dart';

part 'post_comments.dart';
part 'post_list_filters.dart';

enum PostListKind { latest, best, notice, category }

class BoardPost {
  const BoardPost(this.title, this.url,
      {this.date = '',
      this.category = '',
      this.replies = '',
      this.author = ''});
  final String title, date, category, replies, author;
  final Uri url;
}

class PostPage {
  const PostPage(
    this.posts, {
    required this.hasNext,
    this.boardUrl,
    this.hasBest = false,
    this.noticeCategory,
    this.pinnedNotices = const [],
    this.categories = const [],
    this.nextSearchPage,
    this.nextSearchSection = false,
  });
  final List<BoardPost> posts;
  final bool hasNext;
  final Uri? boardUrl;
  final bool hasBest;
  final String? noticeCategory;
  final List<BoardPost> pinnedNotices;
  final List<PostCategory> categories;
  final Uri? nextSearchPage;
  final bool nextSearchSection;
}

sealed class PostPart {
  const PostPart();
}

class PostText extends PostPart {
  const PostText(this.text);
  final String text;
}

class PostImage extends PostPart {
  const PostImage(this.url);
  final Uri url;
}

class PostContent {
  const PostContent(this.parts, {required this.loadComments});
  final List<PostPart> parts;
  final Future<PostCommentPage> Function(int page) loadComments;
}

Future<PostPage> loadPostPage(
  Board board,
  int page, {
  PostListKind kind = PostListKind.latest,
  String? noticeCategory,
  PostCategory? category,
  PostSearch? search,
  Uri? continuation,
}) async {
  final saved = Uri.tryParse(board.url);
  if (saved == null || !_safeHttps(saved) || !_isBoardPage(saved)) {
    throw const PublicPageFailure('이 게시판 주소는 글 목록을 지원하지 않습니다.');
  }
  final mobile = saved.host == 'm.dcinside.com';
  if ((category != null && !_categoryId.hasMatch(category.id)) ||
      (search != null &&
          (search.keyword.trim().isEmpty || search.keyword.length > 120))) {
    throw const PublicPageFailure('게시글 검색 조건을 확인해 주세요.');
  }
  final filters = {
    ..._listFilters(saved.host, kind, noticeCategory),
    ..._postFilters(saved.host, category, search),
  };
  final params = <String, String>{
    if (saved.host == 'gall.dcinside.com') 'id': saved.queryParameters['id']!,
    if (page > 1) 'page': '$page',
    ...filters,
  };
  final Uri uri;
  if (continuation != null) {
    final approved = search == null
        ? null
        : _searchPageUri(saved, continuation, category, search);
    if (approved == null) {
      throw const PublicPageFailure('다음 검색 결과의 주소를 확인할 수 없습니다.');
    }
    uri = approved;
  } else {
    uri = Uri.https(saved.host, saved.path, params.isEmpty ? null : params);
  }
  final (resolved, body) = await readPublicHtml(
    uri,
    allowRedirect: mobile
        ? (target) =>
            _safeHttps(target) &&
            target.host == 'gall.dcinside.com' &&
            _isBoardPage(target) &&
            target.queryParameters['id'] == saved.pathSegments[1] &&
            filters.entries.every(
                (entry) => target.queryParameters[entry.key] == entry.value) &&
            (page == 1 || target.queryParameters['page'] == '$page')
        : null,
  );
  return postsFromHtml(resolved, body,
      page: int.tryParse(resolved.queryParameters['page'] ?? '') ?? 1,
      kind: kind,
      category: category,
      search: search);
}

Map<String, String> _listFilters(
    String host, PostListKind kind, String? noticeCategory) {
  if (kind == PostListKind.latest || kind == PostListKind.category) {
    return const {};
  }
  if (host == 'gall.dcinside.com' || host == 'm.dcinside.com') {
    return {
      'exception_mode': kind == PostListKind.best ? 'recommend' : 'notice'
    };
  }
  if (kind == PostListKind.best) return const {'view_best': '1'};
  return noticeCategory != null && RegExp(r'^\d+$').hasMatch(noticeCategory)
      ? {'cate': noticeCategory}
      : const {};
}

Future<PostContent> loadPostContent(BoardPost post) async {
  if (!_safeHttps(post.url) || !_isPostUrl(post.url)) {
    throw const PublicPageFailure('지원하지 않는 게시글 주소입니다.');
  }
  final (_, body) = await readPublicHtml(post.url);
  final document = html.parse(body);
  return PostContent(
    _postContentFromDocument(post.url, document),
    loadComments: _commentsFromPost(post.url, document),
  );
}

Future<Uint8List> loadPostImage(BoardPost post, PostImage image) async {
  final page = post.url;
  if (!_safeHttps(page) ||
      !_isPostUrl(page) ||
      !_safeHttps(image.url) ||
      !_isImage(page.host, image.url)) {
    throw const PublicPageFailure('지원하지 않는 이미지 주소입니다.');
  }
  return readPublicImage(image.url, referrer: Uri.https(page.host, '/'));
}

PostPage postsFromHtml(
  Uri board,
  String body, {
  int page = 1,
  PostListKind kind = PostListKind.latest,
  PostCategory? category,
  PostSearch? search,
}) {
  final document = html.parse(body);
  final dc = board.host == 'gall.dcinside.com';
  final filter = {
    ..._listFilters(board.host, kind, board.queryParameters['cate']),
    ..._postFilters(board.host, category, search),
  };
  if (kind == PostListKind.best) {
    final confirmed = dc
        ? document.querySelector('#exception_mode')?.attributes['value'] ==
            'recommend'
        : document.querySelectorAll('.table_head a[href]').any((anchor) {
            final url = _link(board, anchor.attributes['href']);
            return url != null &&
                _belongsTo(board, url) &&
                url.queryParameters['view_best'] == '1';
          });
    if (!confirmed) {
      throw const PublicPageFailure('이 게시판의 인기글 목록을 확인할 수 없습니다.');
    }
  }
  final list = document.querySelector(dc
      ? '.gall_listwrap table.gall_list tbody'
      : '.board_main table.board_list_table tbody');
  if (list == null) {
    throw const PublicPageFailure(
        '게시글 목록을 읽을 수 없습니다. 게시판이 제한되었거나 화면 구조가 바뀌었습니다.');
  }
  if (search != null && !_confirmsSearch(document, dc, search)) {
    throw const PublicPageFailure('게시판에서 검색 결과를 확인할 수 없습니다.');
  }
  if (category != null &&
      dc &&
      document.querySelector('#search_head')?.attributes['value'] !=
          category.id) {
    throw const PublicPageFailure('게시판에서 선택한 분류를 확인할 수 없습니다.');
  }
  final categories = _boardCategories(board, document);
  final posts = <Uri, BoardPost>{};
  final pinnedNotices = <Uri, BoardPost>{};
  var matchingLinks = 0;
  for (final row
      in list.querySelectorAll(dc ? 'tr.ub-content' : 'tr.table_body')) {
    final anchor = row.querySelector(dc
        ? '.gall_tit a[href*="/board/view/"]:not(.reply_numbox)'
        : '.subject a.subject_link[href]');
    if (anchor == null) continue;
    final subject = row.querySelector(dc ? '.gall_subject' : '.divsn');
    final categoryLabel = _compact(subject?.text ?? '');
    final isNotice = categoryLabel == '공지' ||
        categoryLabel == '전체공지' ||
        (dc
            ? (row.attributes['data-type'] ?? '').startsWith('icon_notice')
            : row.classes.contains('notice'));
    final include = category != null
        ? _rowInCategory(board, subject, category, categoryLabel)
        : (kind == PostListKind.notice ? isNotice : !isNotice);
    final target = _link(board, anchor.attributes['href']);
    if (target == null || !_isPostUrl(target)) {
      if (include) matchingLinks++;
      continue;
    }
    final globalNotice = !dc &&
        categoryLabel == '전체공지' &&
        target.host == board.host &&
        target.path.startsWith('/etcs/board/10/read/');
    if (!_belongsTo(board, target) && !globalNotice) continue;
    if (include) matchingLinks++;
    for (final decoration
        in anchor.querySelectorAll('.num_reply, .reply_num, .blind')) {
      decoration.remove();
    }
    final title = _compact(anchor.text);
    if (title.isEmpty) continue;
    final url = dc
        ? Uri.https(board.host, target.path, {
            'id': target.queryParameters['id']!,
            'no': target.queryParameters['no']!,
          })
        : Uri.https(board.host, target.path);
    final date = row.querySelector(dc ? '.gall_date' : '.time');
    final author = dc
        ? row.querySelector('.gall_writer')?.attributes['data-nick']
        : row.querySelector('td.writer a, td.writer .nick')?.text;
    final replyText =
        row.querySelector(dc ? '.reply_num' : '.num_reply')?.text ?? '';
    final item = BoardPost(
      title,
      url,
      date: _compact(date?.attributes['title'] ?? date?.text ?? ''),
      category: categoryLabel,
      replies: RegExp(r'\d[\d,]*').stringMatch(replyText) ?? '',
      author: _compact(author ?? ''),
    );
    if (include) posts.putIfAbsent(url, () => item);
    if (kind == PostListKind.latest && search == null && isNotice)
      pinnedNotices.putIfAbsent(url, () => item);
  }
  if (posts.isEmpty && matchingLinks > 0) {
    throw const PublicPageFailure('게시글 주소를 확인할 수 없습니다.');
  }

  final paging = document.querySelectorAll(dc
      ? '.bottom_paging_box a[href]'
      : '.board_bottom .paging_wrapper a[href]');
  final (nextSearchPage, nextSearchSection) = search == null
      ? (null, false)
      : _nextSearchPage(board, paging, page, category, search);
  final hasNext = search != null
      ? nextSearchPage != null
      : (kind != PostListKind.notice || filter.isNotEmpty) &&
          paging.any((anchor) {
            final target = _link(board, anchor.attributes['href']);
            return target != null &&
                _isBoardPage(target) &&
                _belongsTo(board, target) &&
                filter.entries.every((entry) =>
                    target.queryParameters[entry.key] == entry.value) &&
                target.queryParameters['page'] == '${page + 1}';
          });
  final hasBest = dc ||
      document.querySelectorAll('a[href*="view_best=1"]').any((anchor) {
        final target = _link(board, anchor.attributes['href']);
        return target != null &&
            _isBoardPage(target) &&
            _belongsTo(board, target) &&
            target.queryParameters['view_best'] == '1';
      });
  final noticeCategory = dc
      ? null
      : categories.where((item) => item.label == '공지').firstOrNull?.id;
  return PostPage(posts.values.toList(),
      hasNext: hasNext,
      boardUrl: board,
      hasBest: hasBest,
      noticeCategory: noticeCategory,
      pinnedNotices: pinnedNotices.values.toList(),
      categories: categories,
      nextSearchPage: nextSearchPage,
      nextSearchSection: nextSearchSection);
}

List<PostPart> postContentFromHtml(Uri page, String body) =>
    _postContentFromDocument(page, html.parse(body));

List<PostPart> _postContentFromDocument(Uri page, Document document) {
  final root = document.querySelector(page.host == 'gall.dcinside.com'
      ? '.gallview_contents .write_div'
      : '.view_content article');
  if (root == null) {
    throw const PublicPageFailure('글이 삭제되었거나 본문을 볼 수 없습니다.');
  }
  return _partsFromElement(page, root);
}

List<PostPart> _partsFromElement(Uri page, Node root) {
  final parts = <PostPart>[];
  final images = <Uri>{};
  final buffer = StringBuffer();

  void flush() {
    final text = buffer
        .toString()
        .replaceAll(RegExp(r'[ \t\u00a0]+'), ' ')
        .replaceAll(RegExp(r' *\r?\n *'), '\n')
        .replaceAll(RegExp(r'\n{3,}'), '\n\n')
        .trim();
    if (text.isNotEmpty) parts.add(PostText(text));
    buffer.clear();
  }

  void visit(Node node) {
    if (node is Text) {
      buffer.write(node.text.replaceAll(RegExp(r'[\r\n\t]'), ' '));
      return;
    }
    if (node is! Element ||
        _ignored.contains(node.localName) ||
        node.attributes.containsKey('hidden') ||
        node.classes.contains('blind')) return;
    if (node.localName == 'br') {
      buffer.writeln();
      return;
    }
    if (node.localName == 'img') {
      if (images.length >= 12) return;
      final parent = node.parent;
      final candidates = [
        node.attributes['data-original'],
        node.attributes['data-src'],
        node.attributes['src'],
        if (page.host == 'bbs.ruliweb.com' &&
            parent != null &&
            parent.localName == 'a' &&
            parent.classes.contains('img_load'))
          parent.attributes['href'],
      ];
      for (final candidate in candidates) {
        final media = _link(page, candidate);
        if (media == null || !_isImage(page.host, media)) continue;
        if (images.add(media)) {
          flush();
          parts.add(PostImage(media));
        }
        break;
      }
      return;
    }
    final block = _lineBlocks.contains(node.localName);
    if (block) buffer.writeln();
    for (final child in node.nodes) {
      visit(child);
    }
    if (block) buffer.writeln();
  }

  for (final child in root.nodes) {
    visit(child);
  }
  flush();
  return parts;
}

const _ignored = {
  'script',
  'style',
  'noscript',
  'iframe',
  'video',
  'audio',
  'svg',
  'input',
  'button',
  'form',
  'object',
  'embed',
  'template'
};
const _lineBlocks = {
  'p',
  'div',
  'li',
  'blockquote',
  'section',
  'pre',
  'tr',
  'h1',
  'h2',
  'h3',
  'h4'
};

bool _isImage(String source, Uri uri) {
  if (source == 'gall.dcinside.com') {
    return (RegExp(r'^dcimg[0-9]*\.dcinside\.co\.kr$').hasMatch(uri.host) &&
            (uri.path == '/viewimage.php' || uri.path == '/download.php')) ||
        uri.host == 'image.dcinside.com' ||
        (RegExp(r'^dcimg[0-9]*\.dcinside\.com$').hasMatch(uri.host) &&
            uri.path == '/dccon.php');
  }
  return RegExp(r'^(?:i[0-9]+|img|image)\.ruliweb\.com$').hasMatch(uri.host);
}

Uri? _link(Uri page, String? value) {
  final href =
      value == null || value.trim().isEmpty ? null : Uri.tryParse(value.trim());
  if (href == null) return null;
  final target = page.resolveUri(href);
  return _safeHttps(target) ? target : null;
}

bool _safeHttps(Uri uri) =>
    uri.scheme == 'https' && uri.userInfo.isEmpty && uri.port == 443;

bool _isBoardPage(Uri uri) {
  switch (uri.host) {
    case 'gall.dcinside.com':
      return _dcPath('lists').hasMatch(uri.path) &&
          _validId.hasMatch(uri.queryParameters['id'] ?? '');
    case 'm.dcinside.com':
      return RegExp(r'^/board/[a-zA-Z0-9_]+/?$').hasMatch(uri.path);
    case 'bbs.ruliweb.com':
      return _ruliBoardKey(uri.path) != null && !_ruliPost.hasMatch(uri.path);
    default:
      return false;
  }
}

bool _isPostUrl(Uri uri) {
  if (uri.host == 'gall.dcinside.com') {
    return _dcPath('view').hasMatch(uri.path) &&
        _validId.hasMatch(uri.queryParameters['id'] ?? '') &&
        RegExp(r'^\d+$').hasMatch(uri.queryParameters['no'] ?? '');
  }
  return uri.host == 'bbs.ruliweb.com' && _ruliPost.hasMatch(uri.path);
}

final _validId = RegExp(r'^[a-zA-Z0-9_]+$');
RegExp _dcPath(String action) =>
    RegExp('^/(?:board|(?:mgallery|mini|person)/board)/$action/?\$');
final _ruliBase = r'/(?:((?:[a-z0-9_-]+/)+board)|game)/([0-9]+)';
final _ruliPath = RegExp('^$_ruliBase(?:/read/[0-9]+)?/?\$');
final _ruliPost = RegExp('^$_ruliBase/read/[0-9]+/?\$');

String? _ruliBoardKey(String path) {
  final match = _ruliPath.firstMatch(path);
  return match == null
      ? null
      : '${match.group(1) == null ? 'game' : 'board'}/${match.group(2)}';
}

bool _belongsTo(Uri board, Uri target) {
  if (board.host != target.host) return false;
  if (board.host == 'gall.dcinside.com') {
    return board.queryParameters['id'] == target.queryParameters['id'] &&
        board.path.split('/').firstWhere((part) => part.isNotEmpty) ==
            target.path.split('/').firstWhere((part) => part.isNotEmpty);
  }
  final key = _ruliBoardKey(board.path);
  return key != null && key == _ruliBoardKey(target.path);
}

String _compact(String text) => text.trim().replaceAll(RegExp(r'\s+'), ' ');
