part of 'board_posts.dart';

class PostComment {
  const PostComment(this.id, this.parts,
      {this.author = '', this.date = '', this.isReply = false});

  final String id, author, date;
  final List<PostPart> parts;
  final bool isReply;
}

class PostCommentPage {
  const PostCommentPage(this.comments,
      {required this.total, required this.hasNext});

  final List<PostComment> comments;
  final int total;
  final bool hasNext;
}

const _commentUnavailable = PostText('앱에서 표시할 수 없는 댓글입니다.');
const _commentReadFailure = PublicPageFailure('댓글 목록을 읽을 수 없습니다.');
final _commentId = RegExp(r'^\d+$');
final _dcGalleryType = RegExp(r"""\b_GALLERY_TYPE_\s*=\s*['"]([A-Z]+)['"]""");
final _dcCommentPaging = RegExp(r'^javascript:viewComments\((\d+)\s*,');

Future<PostCommentPage> Function(int) _commentsFromPost(
    Uri post, Document document) {
  if (post.host == 'gall.dcinside.com') {
    final token = document.querySelector('#e_s_n_o')?.attributes['value'];
    String? galleryType;
    for (final script in document.querySelectorAll('head script')) {
      galleryType = _dcGalleryType.firstMatch(script.text)?.group(1);
      if (galleryType != null) break;
    }
    final hasComments = document.querySelector('.comment_wrap') != null;
    return (page) {
      if (!hasComments ||
          token == null ||
          token.isEmpty ||
          galleryType == null) {
        return Future.error(_commentReadFailure);
      }
      return _loadDcComments(post, token, galleryType, page);
    };
  }

  // Keep the initial comments from the article page so it doesn't need a second request.
  final section = document.querySelector('#cmt.comment_wrapper');
  final total = _commentCount(section?.querySelector('.reply_count')?.text);
  final maxPage =
      _commentCount(section?.querySelector('.c_mpc')?.attributes['value']);
  final initial = section == null || total == null
      ? null
      : _ruliComments(post, section, total, hasNext: (maxPage ?? 1) > 1);
  return (page) async {
    if (page == 1 &&
        initial != null &&
        (initial.total == 0 || initial.comments.isNotEmpty)) {
      return initial;
    }
    return _loadRuliComments(post, page);
  };
}

Future<PostCommentPage> _loadDcComments(
    Uri post, String token, String galleryType, int page) async {
  final id = post.queryParameters['id']!;
  final no = post.queryParameters['no']!;
  final result = await readPublicJsonForm(
    Uri.https(post.host, '/board/comment/'),
    referrer: post,
    fields: {
      'id': id,
      'no': no,
      'cmt_id': id,
      'cmt_no': no,
      'e_s_n_o': token,
      'comment_page': '$page',
      'sort': 'D',
      '_GALLTYPE_': galleryType,
    },
  );
  if (result is! Map || !result.containsKey('comments'))
    throw _commentReadFailure;
  final total = _commentCount(result['total_cnt']);
  final raw = result['comments'];
  if (total == null || (raw is! List && !(raw == null && total == 0))) {
    throw _commentReadFailure;
  }
  final comments = <PostComment>[];
  for (final item in raw is List ? raw : const []) {
    if (item is! Map || !_commentId.hasMatch('${item['no']}')) continue;
    final deleted = item['del_yn'] == 'Y';
    final memo = item['memo']?.toString() ?? '';
    final parts = deleted
        ? const [PostText('삭제된 댓글입니다.')]
        : _partsFromElement(
            post,
            html.parseFragment(memo.replaceAll(RegExp(r'\r\n?|\n'), '<br>')),
          );
    comments.add(PostComment(
      '${item['no']}',
      parts.isEmpty ? const [_commentUnavailable] : parts,
      author: deleted ? '' : _compact(item['name']?.toString() ?? ''),
      date: deleted ? '' : _compact(item['reg_date']?.toString() ?? ''),
      isReply: (_commentCount(item['depth']) ?? 0) > 0,
    ));
  }
  if (page == 1 && total > 0 && comments.isEmpty) throw _commentReadFailure;
  final pagination = html.parseFragment(result['pagination']?.toString() ?? '');
  return PostCommentPage(
    comments,
    total: total,
    hasNext: pagination.querySelectorAll('a[href]').any((link) {
      final match = _dcCommentPaging.firstMatch(link.attributes['href']!);
      return match != null && int.tryParse(match.group(1)!) == page + 1;
    }),
  );
}

Future<PostCommentPage> _loadRuliComments(Uri post, int page) async {
  final path =
      post.pathSegments.where((segment) => segment.isNotEmpty).toList();
  final result = await readPublicJsonForm(
    Uri.https('api.ruliweb.com', '/commentView'),
    referrer: Uri.https(post.host, '/'),
    fields: {
      'page': '$page',
      'board_id': path[path.length - 3],
      'article_id': path.last,
      'type': 'default',
      'device': 'default',
      'cmtimg': '1',
    },
  );
  if (result is! Map || result['success'] != true) throw _commentReadFailure;
  final info = result['page_info'];
  final view = result['view'];
  if (info is! Map ||
      view is! String ||
      _commentCount(info['current_page']) != page) {
    throw _commentReadFailure;
  }
  final total = _commentCount(info['comment_count']);
  final maxPage = _commentCount(info['max_page_count']);
  final section =
      html.parseFragment(view).querySelector('#cmt.comment_wrapper');
  if (total == null || maxPage == null || section == null)
    throw _commentReadFailure;
  final comments = _ruliComments(post, section, total, hasNext: maxPage > page);
  if (page == 1 && total > 0 && comments.comments.isEmpty) {
    throw _commentReadFailure;
  }
  return comments;
}

PostCommentPage _ruliComments(Uri post, Element section, int total,
    {required bool hasNext}) {
  final comments = <PostComment>[];
  for (final row in section
      .querySelectorAll('.comment_view.normal tr.comment_element[id^="ct_"]')) {
    final id = row.id.substring(3);
    if (!_commentId.hasMatch(id) || row.querySelector('.nbp_common') != null) {
      continue;
    }
    final text = row.querySelector('td.comment > .text_wrapper')?.clone(true);
    if (text == null) continue;
    for (final decoration in text.querySelectorAll(
        '.control_box, .comment_icon_page_link, .comment_img_text')) {
      decoration.remove();
    }
    final parts = _partsFromElement(post, text);
    comments.add(PostComment(
      id,
      parts.isEmpty ? const [_commentUnavailable] : parts,
      author: _compact(row.querySelector('td.user .nick strong')?.text ?? ''),
      date: _compact(row.querySelector('.control_box .time')?.text ?? ''),
      isReply: row.classes.contains('child'),
    ));
  }
  return PostCommentPage(comments, total: total, hasNext: hasNext);
}

int? _commentCount(Object? value) {
  final number =
      int.tryParse(value?.toString().replaceAll(',', '').trim() ?? '');
  return number != null && number >= 0 ? number : null;
}
