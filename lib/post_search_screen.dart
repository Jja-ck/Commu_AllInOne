part of 'posts_screen.dart';

class _PostSearchScreen extends StatefulWidget {
  const _PostSearchScreen({
    required this.board,
    required this.category,
    required this.loadPage,
    required this.loadContent,
  });

  final Board board;
  final PostCategory? category;
  final _PostPageLoader loadPage;
  final Future<PostContent> Function(BoardPost) loadContent;

  @override
  State<_PostSearchScreen> createState() => _PostSearchScreenState();
}

class _PostSearchRun {
  _PostSearchRun(this.query);

  final PostSearch query;
  final posts = <Uri, BoardPost>{};
  final loadedPages = <Uri>{};
  Uri? next;
  bool olderSection = false;
  bool loading = false;
  String? error;
}

class _PostSearchScreenState extends State<_PostSearchScreen> {
  final controller = TextEditingController();
  PostSearchField field = PostSearchField.title;
  _PostSearchRun? active;

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void _submit() {
    final keyword = controller.text.trim();
    if (keyword.isEmpty) return;
    FocusScope.of(context).unfocus();
    final run = _PostSearchRun(PostSearch(field, keyword));
    setState(() => active = run);
    _fetch(run);
  }

  void _selectField(PostSearchField? value) {
    if (value == null || field == value) return;
    setState(() => field = value);
    if (active != null) _submit();
  }

  Future<void> _fetch(_PostSearchRun run) async {
    if (run.loading) return;
    final cursor = run.next;
    setState(() {
      run.loading = true;
      run.error = null;
    });
    try {
      final result = await widget.loadPage(
        widget.board,
        1,
        kind: PostListKind.latest,
        category: widget.category,
        search: run.query,
        continuation: cursor,
      );
      if (!mounted || active != run) return;
      setState(() {
        for (final post in result.posts) {
          run.posts.putIfAbsent(post.url, () => post);
        }
        if (cursor != null) run.loadedPages.add(cursor);
        final candidate = result.nextSearchPage;
        run.next = run.loadedPages.contains(candidate) ? null : candidate;
        run.olderSection = result.nextSearchSection;
        run.loading = false;
      });
    } on Exception catch (error) {
      if (!mounted || active != run) return;
      setState(() {
        run.error = _failureMessage(error);
        run.loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final run = active;
    final rows =
        run?.posts.values.toList(growable: false) ?? const <BoardPost>[];
    final scope = [
      widget.board.title,
      if (widget.category != null) widget.category!.label
    ].join(' · ');
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 56,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(scope,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style:
                    const TextStyle(color: AppColors.highlight, fontSize: 10)),
            const Text('글 검색'),
          ],
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(56),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
            child: Row(children: [
              SizedBox(
                width: 108,
                child: Material(
                  color: AppColors.headerField,
                  child: Semantics(
                    label: '검색 기준',
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<PostSearchField>(
                        value: field,
                        onChanged: _selectField,
                        isExpanded: true,
                        menuWidth: 144,
                        dropdownColor: AppColors.paper,
                        borderRadius: BorderRadius.zero,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        icon: const Icon(Icons.expand_more,
                            color: AppColors.accent, size: 18),
                        style: const TextStyle(
                          color: AppColors.ink,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                        items: [
                          for (final item in PostSearchField.values)
                            DropdownMenuItem(
                              value: item,
                              child: Text(item.label,
                                  maxLines: 1, overflow: TextOverflow.ellipsis),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SearchField(
                  hint: field == PostSearchField.author ? '작성자 닉네임' : '검색어 입력',
                  controller: controller,
                  onSearch: _submit,
                  onClear: () => setState(() => active = null),
                ),
              ),
            ]),
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: run == null
            ? const SizedBox.shrink()
            : ListView.separated(
                key: ValueKey(run),
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                itemCount: rows.length + 1,
                separatorBuilder: (_, __) => const Divider(
                    height: 1, thickness: 1, indent: 16, endIndent: 16),
                itemBuilder: (context, index) {
                  if (index == rows.length) return _footer(run);
                  final post = rows[index];
                  return _PostRow(
                    post: post,
                    showAuthor: true,
                    onTap: () => Navigator.push<void>(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            _PostDetails(post: post, load: widget.loadContent),
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }

  Widget _footer(_PostSearchRun run) {
    if (run.loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: LinearProgressIndicator(minHeight: 2),
      );
    }
    final error = run.error;
    if (error != null) {
      return _Notice(error,
          action: TextButton(
            onPressed: () => _fetch(run),
            child: const Text('다시 시도'),
          ));
    }
    return Column(children: [
      if (run.posts.isEmpty)
        _Notice(run.next == null ? '검색 결과가 없습니다.' : '현재 검색 범위에 일치하는 글이 없습니다.'),
      if (run.next != null)
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextButton.icon(
            onPressed: () => _fetch(run),
            icon: const Icon(Icons.expand_more, size: 18),
            label: Text(run.olderSection ? '이전 글 더 검색' : '검색 결과 더 보기'),
          ),
        ),
    ]);
  }
}
