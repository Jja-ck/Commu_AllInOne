part of 'board_posts.dart';

class PostCategory {
  const PostCategory(this.id, this.label);
  final String id, label;
}

enum PostSearchField {
  title('제목', 'search_subject', 'subject'),
  titleAndBody('제목+내용', 'search_subject_memo', 'subject_content'),
  author('작성자', 'search_name', 'name');

  const PostSearchField(this.label, this.dcValue, this.ruliValue);
  final String label, dcValue, ruliValue;
}

class PostSearch {
  const PostSearch(this.field, this.keyword);
  final PostSearchField field;
  final String keyword;
}

final _categoryId = RegExp(r'^\d+$');
final _searchPosition = RegExp(r'^-?\d{1,18}$');
final _dcCategoryCall = RegExp(
    r"""^(?:javascript:\s*)?\s*listSearchHead\(\s*['"]?(\d+)['"]?\s*\)""");

bool _isDcList(String host) =>
    host == 'gall.dcinside.com' || host == 'm.dcinside.com';

Map<String, String> _postFilters(
    String host, PostCategory? category, PostSearch? search) {
  final dc = _isDcList(host);
  return {
    if (category != null) (dc ? 'search_head' : 'cate'): category.id,
    if (search != null) ...{
      (dc ? 's_type' : 'search_type'):
          dc ? search.field.dcValue : search.field.ruliValue,
      (dc ? 's_keyword' : 'search_key'): search.keyword,
    },
  };
}

List<PostCategory> _boardCategories(Uri board, Document doc) {
  final categories = <String, PostCategory>{};
  if (_isDcList(board.host)) {
    for (final option in doc.querySelectorAll('.center_box a[onclick]')) {
      final id =
          _dcCategoryCall.firstMatch(option.attributes['onclick']!)?.group(1);
      final label = _compact(option.text);
      if (id != null && label.isNotEmpty) {
        categories.putIfAbsent(id, () => PostCategory(id, label));
      }
    }
  } else {
    for (final option in doc.querySelectorAll(
        '.category_menu select.category_select option[value], .category_menu a[href]')) {
      final url =
          _link(board, option.attributes['value'] ?? option.attributes['href']);
      final id = url?.queryParameters['cate'];
      final label = _compact(option.text);
      if (url != null &&
          id != null &&
          _categoryId.hasMatch(id) &&
          label.isNotEmpty &&
          label != '전체' &&
          _belongsTo(board, url) &&
          _isBoardPage(url)) {
        categories.putIfAbsent(id, () => PostCategory(id, label));
      }
    }
  }
  return categories.values.toList(growable: false);
}

bool _rowInCategory(
    Uri board, Element? subject, PostCategory category, String label) {
  final target =
      _link(board, subject?.querySelector('a[href]')?.attributes['href']);
  final id = target?.queryParameters['cate'];
  if (target != null && id != null && _belongsTo(board, target)) {
    return id == category.id;
  }
  return label == category.label;
}

bool _confirmsSearch(Document doc, bool dc, PostSearch search) {
  final mode = dc
      ? doc.querySelector('#s_type')?.attributes['value']
      : doc
          .querySelector(
              '.search_wrapper select[name="search_type"] option[selected]')
          ?.attributes['value'];
  final keyword = dc
      ? doc.querySelector('#s_keyword')?.attributes['value']
      : doc
          .querySelector('.search_wrapper input[name="search_key"]')
          ?.attributes['value'];
  return mode == (dc ? search.field.dcValue : search.field.ruliValue) &&
      _keywordMatches(keyword, search.keyword, dc);
}

bool _keywordMatches(String? actual, String expected, bool dc) {
  if (actual == expected) return true;
  if (!dc || actual == null) return false;
  final escaped = Uri.encodeComponent(expected);
  return actual == escaped.replaceAll('%', '.') ||
      actual == escaped.replaceAll('.', '%2E').replaceAll('%', '.');
}

Uri? _searchPageUri(
    Uri board, Uri target, PostCategory? category, PostSearch search) {
  if (!_safeHttps(target) ||
      !_isBoardPage(target) ||
      !_belongsTo(board, target) ||
      target.queryParametersAll.values.any((values) => values.length != 1)) {
    return null;
  }
  final dc = _isDcList(board.host);
  final typeKey = dc ? 's_type' : 'search_type';
  final keywordKey = dc ? 's_keyword' : 'search_key';
  final categoryKey = dc ? 'search_head' : 'cate';
  final params = target.queryParameters;
  final page = int.tryParse(params['page'] ?? '');
  final position = dc ? params['search_pos'] : null;
  if (page == null ||
      page < 1 ||
      params[typeKey] != (dc ? search.field.dcValue : search.field.ruliValue) ||
      !_keywordMatches(params[keywordKey], search.keyword, dc) ||
      (params[categoryKey] ?? '') != (category?.id ?? '') ||
      (position != null &&
          position.isNotEmpty &&
          !_searchPosition.hasMatch(position))) {
    return null;
  }
  return Uri.https(board.host, board.path, {
    if (dc) 'id': board.queryParameters['id']!,
    ..._postFilters(board.host, category, search),
    keywordKey: params[keywordKey]!,
    'page': '$page',
    if (position != null) 'search_pos': position,
  });
}

(Uri?, bool) _nextSearchPage(Uri board, List<Element> links, int currentPage,
    PostCategory? category, PostSearch search) {
  final position = board.queryParameters['search_pos'] ?? '';
  Uri? olderSection;
  for (final link in links) {
    final target = _link(board, link.attributes['href']);
    if (target == null) continue;
    final next = _searchPageUri(board, target, category, search);
    if (next == null) continue;
    final nextPage = next.queryParameters['page'];
    final nextPosition = next.queryParameters['search_pos'] ?? '';
    if (nextPage == '${currentPage + 1}' && nextPosition == position) {
      return (next, false);
    }
    if (_isDcList(board.host) &&
        link.classes.contains('search_next') &&
        nextPage == '1' &&
        nextPosition.isNotEmpty &&
        nextPosition != position) {
      olderSection = next;
    }
  }
  return (olderSection, olderSection != null);
}
