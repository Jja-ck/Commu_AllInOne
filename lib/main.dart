import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_style.dart';
import 'board_search.dart';
import 'catalog.dart';
import 'posts_screen.dart';
import 'public_page.dart';

void main() => runApp(const CommunityApp());

class CommunityApp extends StatelessWidget {
  const CommunityApp({super.key, this.lookup = searchBoards});
  final BoardLookup lookup;

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: '모아보기',
        debugShowCheckedModeBanner: false,
        theme: communityTheme,
        home: HomePage(lookup: lookup),
      );
}

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.lookup});
  final BoardLookup lookup;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  static const platform = MethodChannel('community_viewer/platform');
  List<Board> boards = [];
  bool ready = false;
  bool saving = false;
  bool exploring = false;
  String filter = '';

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    try {
      final raw = await platform.invokeMethod<String>('readBoards');
      final parsed = jsonDecode(raw ?? '[]');
      if (parsed is List) {
        final saved = <String, Board>{};
        for (final entry in parsed.map(Board.parse).whereType<Board>()) {
          saved.putIfAbsent(entry.key, () => entry);
        }
        boards = saved.values.toList();
      }
    } on FormatException {
      message('저장 목록을 읽을 수 없습니다.');
    } on PlatformException {
      message('저장 목록을 불러오지 못했습니다.');
    } finally {
      if (mounted) setState(() => ready = true);
    }
  }

  Future<bool> save(List<Board> next) async {
    if (saving || !mounted) return false;
    setState(() => saving = true);
    try {
      await platform.invokeMethod<void>(
        'writeBoards',
        jsonEncode(next.map((board) => board.toJson()).toList()),
      );
      if (mounted) setState(() => boards = next);
      return true;
    } on PlatformException {
      message('저장하지 못했습니다. 다시 시도해 주세요.');
      return false;
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  void message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> pick(Community community) async {
    final board = await Navigator.of(context).push<Board>(
      MaterialPageRoute(
        builder: (_) => BoardSearch(
          community: community,
          registered: boards.map((board) => board.key).toSet(),
          lookup: widget.lookup,
        ),
      ),
    );
    if (!mounted ||
        board == null ||
        boards.any((item) => item.key == board.key)) return;
    if (await save([...boards, board]) && mounted) {
      setState(() {
        exploring = false;
        filter = '';
      });
      message('내 게시판에 추가했습니다.');
    }
  }

  void open(Board board) {
    Navigator.of(context).push<void>(MaterialPageRoute(
      builder: (_) => PostsScreen(board: board),
    ));
  }

  void showExplore(bool value) {
    if (!ready || exploring == value) return;
    FocusScope.of(context).unfocus();
    setState(() => exploring = value);
  }

  @override
  Widget build(BuildContext context) {
    final visible = boards.where((board) {
      final community = communityFor(board);
      final catalogBoard =
          community?.boards.where((item) => item.key == board.key).firstOrNull;
      return matchesBoard(catalogBoard ?? board, filter, community: community);
    });
    return Scaffold(
      appBar: AppBar(
        title: const Row(children: [
          ColoredBox(
            color: AppColors.highlight,
            child: Padding(
              padding: EdgeInsets.all(5),
              child: Icon(Icons.view_agenda_outlined,
                  color: AppColors.header, size: 17),
            ),
          ),
          SizedBox(width: 9),
          Flexible(
            child: Text('모아보기',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          ),
        ]),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(56),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
            child: exploring
                ? const SizedBox(
                    height: 48,
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text('커뮤니티 선택',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: AppColors.highlight,
                              fontSize: 16,
                              fontWeight: FontWeight.w700)),
                    ),
                  )
                : SearchField(
                    key: ValueKey(boards.isEmpty),
                    hint: boards.isEmpty ? '커뮤니티에서 게시판 찾기' : '등록한 게시판 검색',
                    initial: filter,
                    readOnly: boards.isEmpty,
                    onTap: boards.isEmpty && ready
                        ? () => showExplore(true)
                        : null,
                    onChanged: (value) => setState(() => filter = value),
                  ),
          ),
        ),
      ),
      body: Column(children: [
        SectionTabs(items: [
          (
            label: '내 게시판',
            selected: !exploring,
            onTap: ready ? () => showExplore(false) : null,
          ),
          (
            label: '탐색',
            selected: exploring,
            onTap: ready ? () => showExplore(true) : null,
          ),
        ]),
        Expanded(
          child: !ready
              ? const Center(child: CircularProgressIndicator())
              : exploring
                  ? CommunityPicker(onPick: pick, enabled: !saving)
                  : boards.isEmpty
                      ? const SizedBox.shrink()
                      : ListView(children: [
                          _Section('등록한 게시판 ${boards.length}개'),
                          if (visible.isEmpty)
                            const _EmptyState(
                                Icons.search_off, '일치하는 게시판이 없습니다.')
                          else
                            for (final board in visible)
                              _BoardRow(
                                board: board,
                                community: communityFor(board),
                                subtitle:
                                    communityFor(board)?.name ?? board.host,
                                onTap: () => open(board),
                                trailing: PopupMenuButton<String>(
                                  tooltip: '게시판 관리',
                                  icon: const Icon(Icons.more_horiz,
                                      color: AppColors.muted, size: 20),
                                  enabled: !saving,
                                  onSelected: (_) => save(boards
                                      .where((item) => item.key != board.key)
                                      .toList()),
                                  itemBuilder: (_) => const [
                                    PopupMenuItem(
                                        value: 'remove', child: Text('등록 해제')),
                                  ],
                                ),
                              ),
                        ]),
        ),
      ]),
    );
  }
}

class CommunityPicker extends StatelessWidget {
  const CommunityPicker(
      {super.key, required this.onPick, required this.enabled});
  final ValueChanged<Community> onPick;
  final bool enabled;

  @override
  Widget build(BuildContext context) => ListView(
        children: [
          for (final community in communities)
            _PanelRow(
              leading: _CommunityMark(community),
              title: community.name,
              subtitle: community.host,
              trailing: const Icon(Icons.chevron_right,
                  color: AppColors.accent, size: 21),
              onTap: enabled ? () => onPick(community) : null,
            ),
        ],
      );
}

class BoardSearch extends StatefulWidget {
  const BoardSearch(
      {super.key,
      required this.community,
      required this.registered,
      required this.lookup});
  final Community community;
  final Set<String> registered;
  final BoardLookup lookup;

  @override
  State<BoardSearch> createState() => _BoardSearchState();
}

class _BoardSearchState extends State<BoardSearch> {
  final query = TextEditingController();
  List<Board>? results;
  String? error;
  bool loading = false;

  @override
  void dispose() {
    query.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    final term = query.text.trim();
    if (term.isEmpty || loading) return;
    FocusScope.of(context).unfocus();
    setState(() {
      loading = true;
      results = null;
      error = null;
    });
    try {
      final found = await widget.lookup(widget.community, term);
      if (mounted) setState(() => results = found);
    } on BoardSearchFailure catch (failure) {
      if (mounted) setState(() => error = failure.message);
    } on PublicPageFailure catch (failure) {
      if (mounted) setState(() => error = failure.message);
    } on Exception {
      if (mounted) setState(() => error = '검색에 실패했습니다. 연결을 확인한 뒤 다시 시도해 주세요.');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final community = widget.community;
    final found = results;
    return Scaffold(
      appBar: AppBar(
        title:
            Text(community.name, maxLines: 1, overflow: TextOverflow.ellipsis),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(56),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
            child: SearchField(
              hint: '게시판 이름',
              controller: query,
              enabled: !loading,
              onSearch: submit,
              onClear: () => setState(() {
                results = null;
                error = null;
              }),
            ),
          ),
        ),
      ),
      body: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: [
          if (found != null) _Section('게시판 검색 결과', count: found.length),
          if (loading)
            const LinearProgressIndicator(minHeight: 2)
          else if (error != null)
            _EmptyState(Icons.error_outline, error!)
          else if (found != null) ...[
            if (found.isEmpty)
              const _EmptyState(Icons.search_off, '검색된 공개 게시판이 없습니다.',
                  detail: '게시판의 정식 이름으로 다시 검색해 보세요.'),
            for (final board in found)
              _BoardRow(
                board: board,
                community: community,
                subtitle: board.category.isEmpty ? board.host : board.category,
                onTap: widget.registered.contains(board.key)
                    ? null
                    : () => Navigator.of(context).pop(board),
                trailing: widget.registered.contains(board.key)
                    ? const Text('등록됨',
                        style: TextStyle(color: AppColors.muted, fontSize: 12))
                    : const Icon(Icons.add_rounded,
                        color: AppColors.accent, size: 21),
              ),
          ] else
            const Padding(
                padding: EdgeInsets.fromLTRB(16, 14, 16, 0),
                child: Text('찾으려는 게시판 이름을 입력하세요.',
                    style: TextStyle(color: AppColors.muted, fontSize: 13))),
        ],
      ),
    );
  }
}

class _CommunityMark extends StatelessWidget {
  const _CommunityMark(this.community);
  final Community? community;

  @override
  Widget build(BuildContext context) {
    final source = community;
    if (source == null)
      return const Icon(Icons.bookmark_outline,
          color: AppColors.accent, size: 22);
    final color = Color(source.color);
    return Container(
      width: 31,
      height: 31,
      alignment: Alignment.center,
      color: color.withAlpha(23),
      child: Text(source.mark,
          style: TextStyle(
              color: color, fontSize: 15, fontWeight: FontWeight.w800)),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title, {this.count});
  final String title;
  final int? count;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 7),
        child: Row(children: [
          Expanded(
              child: Text(title,
                  style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 12,
                      fontWeight: FontWeight.w700))),
          if (count != null)
            Text('$count개',
                style: const TextStyle(
                    color: AppColors.accent,
                    fontSize: 12,
                    fontWeight: FontWeight.w700)),
        ]),
      );
}

class _BoardRow extends StatelessWidget {
  const _BoardRow(
      {required this.board,
      required this.community,
      required this.subtitle,
      required this.trailing,
      this.onTap});
  final Board board;
  final Community? community;
  final String subtitle;
  final Widget trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => _PanelRow(
        leading: _CommunityMark(community),
        title: board.title,
        subtitle: subtitle,
        trailing: trailing,
        onTap: onTap,
      );
}

class _PanelRow extends StatelessWidget {
  const _PanelRow(
      {required this.leading,
      required this.title,
      required this.subtitle,
      required this.trailing,
      this.onTap});
  final Widget leading, trailing;
  final String title, subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Column(
        children: [
          InkWell(
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(minHeight: 53),
              padding: const EdgeInsets.fromLTRB(16, 5, 10, 5),
              child: Row(children: [
                leading,
                const SizedBox(width: 12),
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                      Text(title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: AppColors.ink,
                              fontSize: 14,
                              fontWeight: FontWeight.w700)),
                      const SizedBox(height: 2),
                      Text(subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: AppColors.muted, fontSize: 11)),
                    ])),
                const SizedBox(width: 8),
                trailing,
              ]),
            ),
          ),
          const Divider(height: 1, thickness: 1, indent: 16, endIndent: 16),
        ],
      );
}

class _EmptyState extends StatelessWidget {
  const _EmptyState(this.icon, this.title, {this.detail});
  final IconData icon;
  final String title;
  final String? detail;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 34),
        child: Column(children: [
          Icon(icon, color: AppColors.accent, size: 24),
          const SizedBox(height: 12),
          Text(title,
              textAlign: TextAlign.center,
              style:
                  const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          if (detail != null) ...[
            const SizedBox(height: 6),
            Text(detail!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.muted)),
          ],
        ]),
      );
}
