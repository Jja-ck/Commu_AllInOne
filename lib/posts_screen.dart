import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_style.dart';
import 'board_posts.dart';
import 'catalog.dart';
import 'public_page.dart';

part 'post_search_screen.dart';

typedef _PostPageLoader = Future<PostPage> Function(Board board, int page,
    {required PostListKind kind,
    String? noticeCategory,
    PostCategory? category,
    PostSearch? search,
    Uri? continuation});

class PostsScreen extends StatefulWidget {
  const PostsScreen({
    super.key,
    required this.board,
    this.loadPage = loadPostPage,
    this.loadContent = loadPostContent,
  });

  final Board board;
  final _PostPageLoader loadPage;
  final Future<PostContent> Function(BoardPost) loadContent;

  @override
  State<PostsScreen> createState() => _PostsScreenState();
}

class _TabPosts {
  final posts = <Uri, BoardPost>{};
  bool loading = false;
  bool hasNext = false;
  int currentPage = 0;
  String? failure;
  int failedPage = 1;
}

class _PostsScreenState extends State<PostsScreen> {
  final tabs = <Object, _TabPosts>{};
  late Board source = widget.board;
  PostListKind current = PostListKind.latest;
  bool hasBest = false;
  String? noticeCategory;
  List<BoardPost> pinnedNotices = const [];
  List<PostCategory> categories = const [];
  PostCategory? selectedCategory;

  _TabPosts _tabFor(PostListKind kind, [PostCategory? category]) =>
      tabs.putIfAbsent(category?.id ?? kind, _TabPosts.new);

  bool get isDc =>
      source.host == 'gall.dcinside.com' || source.host == 'm.dcinside.com';

  @override
  void initState() {
    super.initState();
    fetchPage(PostListKind.latest, 1);
  }

  Future<void> fetchPage(PostListKind kind, int page) async {
    final category = kind == PostListKind.category ? selectedCategory : null;
    final tab = _tabFor(kind, category);
    if (tab.loading) return;
    setState(() {
      tab.loading = true;
      tab.failure = null;
    });
    try {
      final result = await widget.loadPage(source, page,
          kind: kind, noticeCategory: noticeCategory, category: category);
      if (!mounted) return;
      setState(() {
        if (page == 1) {
          tab.posts.clear();
          if (kind == PostListKind.notice && !isDc) {
            for (final post in pinnedNotices) {
              tab.posts[post.url] = post;
            }
          }
        }
        for (final post in result.posts) {
          tab.posts.putIfAbsent(post.url, () => post);
        }
        if (kind == PostListKind.latest && page == 1) {
          if (result.boardUrl != null) {
            source = Board(source.title, result.boardUrl.toString());
          }
          hasBest = result.hasBest;
          noticeCategory = result.noticeCategory;
          pinnedNotices = result.pinnedNotices;
          categories = result.categories;
        }
        tab.currentPage = page;
        tab.hasNext = result.hasNext;
      });
    } on Exception catch (error) {
      if (mounted) {
        setState(() {
          tab.failure = _failureMessage(error);
          tab.failedPage = page;
        });
      }
    } finally {
      if (mounted) setState(() => tab.loading = false);
    }
  }

  void selectTab(PostListKind kind) {
    if (current == kind) return;
    setState(() => current = kind);
    _loadTab(kind);
  }

  void _loadTab(PostListKind kind, [PostCategory? category]) {
    final selected = _tabFor(kind, category);
    if (selected.currentPage == 0 &&
        selected.failure == null &&
        !selected.loading) {
      fetchPage(kind, 1);
    }
  }

  Future<void> _chooseCategory() async {
    final active = current == PostListKind.category ? selectedCategory?.id : '';
    final choice = await showModalBottomSheet<PostCategory>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('게시판 분류',
                  style: Theme.of(context).textTheme.titleMedium),
            ),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final item in [
                  const PostCategory('', '전체 글'),
                  ...categories
                ])
                  ListTile(
                    dense: true,
                    title: Text(item.label),
                    selected: item.id == active,
                    trailing: item.id == active
                        ? const Icon(Icons.check, color: AppColors.accent)
                        : null,
                    onTap: () => Navigator.pop(context, item),
                  ),
              ],
            ),
          ),
        ]),
      ),
    );
    if (!mounted || choice == null) return;
    final category = choice.id.isEmpty ? null : choice;
    final kind = category == null ? PostListKind.latest : PostListKind.category;
    setState(() {
      selectedCategory = category;
      current = kind;
    });
    _loadTab(kind, category);
  }

  @override
  Widget build(BuildContext context) {
    final selected = current;
    final category =
        selected == PostListKind.category ? selectedCategory : null;
    final tab = _tabFor(selected, category);
    final items = tab.posts.values.toList();
    final community = communityFor(widget.board)?.name;
    final latest = _tabFor(PostListKind.latest);
    final waitingForBoard = latest.loading && latest.currentPage == 0;
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 56,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (community != null)
              Text(community,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: AppColors.highlight,
                      fontSize: 10,
                      fontWeight: FontWeight.w700)),
            Text(widget.board.title,
                maxLines: 1, overflow: TextOverflow.ellipsis),
          ],
        ),
        actions: [
          IconButton(
            tooltip: '게시글 검색',
            icon: const Icon(Icons.search_rounded),
            onPressed: waitingForBoard
                ? null
                : () => Navigator.push<void>(
                      context,
                      MaterialPageRoute(
                        builder: (_) => _PostSearchScreen(
                          board: source,
                          category: category,
                          loadPage: widget.loadPage,
                          loadContent: widget.loadContent,
                        ),
                      ),
                    ),
          ),
          IconButton(
            tooltip: '새로고침',
            icon: const Icon(Icons.refresh),
            onPressed: tab.loading ? null : () => fetchPage(selected, 1),
          ),
        ],
      ),
      body: Column(children: [
        SectionTabs(
            chevronOnLast: categories.isNotEmpty || category != null,
            items: [
              (
                label: '최신',
                selected: selected == PostListKind.latest,
                onTap: () => selectTab(PostListKind.latest),
              ),
              if (hasBest || selected == PostListKind.best)
                (
                  label: isDc ? '개념글' : '베스트',
                  selected: selected == PostListKind.best,
                  onTap: waitingForBoard
                      ? null
                      : () => selectTab(PostListKind.best),
                ),
              (
                label: '공지',
                selected: selected == PostListKind.notice,
                onTap: waitingForBoard
                    ? null
                    : () => selectTab(PostListKind.notice),
              ),
              if (categories.isNotEmpty || category != null)
                (
                  label: category?.label ?? '분류',
                  selected: category != null,
                  onTap: _chooseCategory,
                ),
            ]),
        if (tab.loading) const LinearProgressIndicator(minHeight: 2),
        Expanded(
            child: RefreshIndicator(
          onRefresh: () => fetchPage(selected, 1),
          child: ListView.separated(
            key: PageStorageKey<Object>(category?.id ?? selected),
            physics: const AlwaysScrollableScrollPhysics(),
            itemCount: items.length + 1,
            separatorBuilder: (_, __) => const Divider(
                height: 1, thickness: 1, indent: 16, endIndent: 16),
            itemBuilder: (context, index) {
              if (index == items.length) return _footer(selected, tab);
              final post = items[index];
              return _PostRow(
                post: post,
                onTap: () => Navigator.push<void>(
                    context,
                    MaterialPageRoute(
                      builder: (_) =>
                          _PostDetails(post: post, load: widget.loadContent),
                    )),
              );
            },
          ),
        )),
      ]),
    );
  }

  Widget _footer(PostListKind kind, _TabPosts tab) {
    if (tab.failure != null) {
      return _Notice(tab.failure!,
          action: TextButton(
            onPressed: () => fetchPage(kind, tab.failedPage),
            child: const Text('다시 시도'),
          ));
    }
    if (tab.currentPage == 0 && tab.loading) return const SizedBox.shrink();
    if (tab.posts.isEmpty && !tab.hasNext) {
      return _Notice(
          kind == PostListKind.notice ? '표시할 공지가 없습니다.' : '표시할 게시글이 없습니다.');
    }
    if (tab.hasNext) {
      return Padding(
        padding: const EdgeInsets.all(12),
        child: TextButton.icon(
          onPressed:
              tab.loading ? null : () => fetchPage(kind, tab.currentPage + 1),
          icon: const Icon(Icons.expand_more, size: 18),
          label: Text(tab.loading ? '불러오는 중…' : '게시글 더 보기'),
        ),
      );
    }
    return const SizedBox(height: 16);
  }
}

class _PostRow extends StatelessWidget {
  const _PostRow(
      {required this.post, required this.onTap, this.showAuthor = false});
  final BoardPost post;
  final VoidCallback onTap;
  final bool showAuthor;

  @override
  Widget build(BuildContext context) {
    final meta = [post.category, if (showAuthor) post.author, post.date]
        .where((value) => value.isNotEmpty)
        .join('  ·  ');
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 49),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        child: Row(children: [
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(post.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: AppColors.ink,
                        fontSize: 14,
                        fontWeight: FontWeight.w700)),
                if (meta.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(meta,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: AppColors.muted, fontSize: 11)),
                  ),
              ],
            ),
          ),
          if (post.replies.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 10),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.chat_bubble_outline,
                    color: AppColors.accent, size: 12),
                const SizedBox(width: 4),
                Text(post.replies,
                    semanticsLabel: '댓글 ${post.replies}개',
                    style: const TextStyle(
                        color: AppColors.accent,
                        fontSize: 11,
                        fontWeight: FontWeight.w700)),
              ]),
            ),
        ]),
      ),
    );
  }
}

class _PostDetails extends StatefulWidget {
  const _PostDetails({required this.post, required this.load});
  final BoardPost post;
  final Future<PostContent> Function(BoardPost) load;

  @override
  State<_PostDetails> createState() => _PostDetailsState();
}

class _PostDetailsState extends State<_PostDetails> {
  late Future<PostContent> content;
  final images = <Uri, Future<Uint8List>>{};
  final comments = <String, PostComment>{};
  int commentPage = 0;
  int? totalComments;
  bool loadingComments = false;
  bool hasMoreComments = false;
  String? commentFailure;

  @override
  void initState() {
    super.initState();
    content = _loadContent();
  }

  Future<PostContent> _loadContent() async {
    final result = await widget.load(widget.post);
    if (mounted) _fetchComments(result);
    return result;
  }

  Future<void> _fetchComments(PostContent post) async {
    if (loadingComments) return;
    final next = commentPage + 1;
    setState(() {
      loadingComments = true;
      commentFailure = null;
    });
    try {
      final result = await post.loadComments(next);
      if (!mounted) return;
      setState(() {
        for (final comment in result.comments) {
          comments.putIfAbsent(comment.id, () => comment);
        }
        totalComments = result.total;
        commentPage = next;
        hasMoreComments = result.hasNext;
        loadingComments = false;
      });
    } on Exception catch (error) {
      if (!mounted) return;
      setState(() {
        commentFailure = _failureMessage(error);
        loadingComments = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text('게시글'),
          actions: [
            IconButton(
              tooltip: '원문 주소 복사',
              icon: const Icon(Icons.link_rounded),
              onPressed: () async {
                await Clipboard.setData(
                    ClipboardData(text: widget.post.url.toString()));
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('원문 주소를 복사했습니다.')));
                }
              },
            ),
          ],
        ),
        body: FutureBuilder<PostContent>(
          future: content,
          builder: (context, snapshot) {
            final detail = snapshot.data;
            final parts = detail?.parts ?? const [];
            final commentRows = comments.values.toList(growable: false);
            final commentsStart = 1 + (parts.isEmpty ? 1 : parts.length);
            final theme = Theme.of(context);
            return ListView.builder(
              padding: const EdgeInsets.fromLTRB(16, 15, 16, 20),
              itemCount:
                  detail == null ? 2 : commentsStart + commentRows.length + 2,
              itemBuilder: (context, index) {
                if (index == 0) {
                  final meta = [widget.post.category, widget.post.date]
                      .where((value) => value.isNotEmpty)
                      .join('  ·  ');
                  return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(widget.post.title,
                            style: theme.textTheme.titleLarge?.copyWith(
                                fontWeight: FontWeight.w800, height: 1.28)),
                        if (meta.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(meta,
                                style: theme.textTheme.bodySmall
                                    ?.copyWith(color: AppColors.muted)),
                          ),
                        const Divider(height: 24, thickness: 1),
                      ]);
                }
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const LinearProgressIndicator();
                }
                if (snapshot.hasError) {
                  return _Notice(_failureMessage(snapshot.error!),
                      action: TextButton(
                        onPressed: () =>
                            setState(() => content = _loadContent()),
                        child: const Text('다시 시도'),
                      ));
                }
                if (index < commentsStart) {
                  if (parts.isEmpty) {
                    return const _Notice('앱에서 표시할 텍스트나 이미지가 없습니다.');
                  }
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _part(parts[index - 1]),
                  );
                }
                if (index == commentsStart) {
                  final count =
                      totalComments?.toString() ?? widget.post.replies;
                  return Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    color: AppColors.accentTint,
                    child: Row(children: [
                      const Icon(Icons.chat_bubble_outline,
                          color: AppColors.accent, size: 16),
                      const SizedBox(width: 7),
                      Flexible(
                        child: Text(count.isEmpty ? '댓글' : '댓글 $count개',
                            style: theme.textTheme.titleSmall?.copyWith(
                                color: AppColors.accent,
                                fontWeight: FontWeight.w800)),
                      ),
                    ]),
                  );
                }
                final commentIndex = index - commentsStart - 1;
                if (commentIndex < commentRows.length) {
                  return _comment(context, commentRows[commentIndex]);
                }
                return _commentFooter(detail!);
              },
            );
          },
        ),
      );

  Widget _part(PostPart part) => switch (part) {
        PostText(:final text) => SelectableText(text,
            style: const TextStyle(height: 1.55, fontSize: 14)),
        PostImage() => _PostImageTile(
            image: _image(part),
            retry: () => setState(() {
              images.remove(part.url);
            }),
          ),
      };

  Future<Uint8List> _image(PostImage part) {
    final cached = images[part.url];
    if (cached != null) return cached;
    if (images.length == 24) images.remove(images.keys.first);
    return images[part.url] = loadPostImage(widget.post, part);
  }

  Widget _comment(BuildContext context, PostComment comment) {
    final theme = Theme.of(context);
    final author = comment.author;
    return Padding(
      padding: EdgeInsets.only(left: comment.isReply ? 20 : 0, top: 9),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (author.isNotEmpty || comment.date.isNotEmpty || comment.isReply)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(children: [
                if (comment.isReply)
                  const Padding(
                    padding: EdgeInsets.only(right: 4),
                    child: Icon(Icons.subdirectory_arrow_right,
                        color: AppColors.accent, size: 14, semanticLabel: '답글'),
                  ),
                if (author.isNotEmpty)
                  Flexible(
                    child: Text(author,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium
                            ?.copyWith(fontWeight: FontWeight.w800)),
                  ),
                if (author.isNotEmpty && comment.date.isNotEmpty)
                  const SizedBox(width: 8),
                if (comment.date.isNotEmpty)
                  Flexible(
                    child: Text(comment.date,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: AppColors.muted, fontSize: 11)),
                  ),
              ]),
            ),
          for (final part in comment.parts)
            if (part is PostImage)
              ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 280),
                  child: _part(part))
            else
              _part(part),
          const Divider(height: 16, thickness: 1),
        ],
      ),
    );
  }

  Widget _commentFooter(PostContent detail) {
    if (loadingComments) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: LinearProgressIndicator(),
      );
    }
    if (commentFailure != null) {
      return _Notice(commentFailure!,
          action: TextButton(
              onPressed: () => _fetchComments(detail),
              child: const Text('댓글 다시 시도')));
    }
    if (hasMoreComments) {
      return TextButton.icon(
          onPressed: () => _fetchComments(detail),
          icon: const Icon(Icons.expand_more, size: 18),
          label: const Text('댓글 더 보기'));
    }
    return comments.isEmpty
        ? _Notice(totalComments == 0 ? '아직 댓글이 없습니다.' : '표시할 댓글이 없습니다.')
        : const SizedBox.shrink();
  }
}

class _PostImageTile extends StatelessWidget {
  const _PostImageTile({required this.image, required this.retry});
  final Future<Uint8List> image;
  final VoidCallback retry;

  @override
  Widget build(BuildContext context) => FutureBuilder<Uint8List>(
        future: image,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const LinearProgressIndicator();
          }
          if (!snapshot.hasData) {
            final error = snapshot.error;
            return _Notice(
              error is PublicPageFailure ? error.message : '이미지를 불러오지 못했습니다.',
              action: TextButton(onPressed: retry, child: const Text('다시 시도')),
            );
          }
          return Image.memory(
            snapshot.data!,
            cacheWidth: 960,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => const _Notice('지원하지 않는 이미지입니다.'),
          );
        },
      );
}

class _Notice extends StatelessWidget {
  const _Notice(this.text, {this.action});
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(children: [
          Text(text, textAlign: TextAlign.center),
          if (action != null) action!,
        ]),
      );
}

String _failureMessage(Object error) =>
    error is PublicPageFailure ? error.message : '연결을 확인한 뒤 다시 시도해 주세요.';
