class Community {
  const Community(this.name, this.mark, this.color, this.boards);
  final String name, mark;
  final int color;
  final List<Board> boards;
  String get host => boards.first.host;
}

class Board {
  const Board(this.title, this.url, {this.category = '', this.aliases = ''});
  final String title, url, category, aliases;

  String get host => Uri.parse(url).host;
  String get key {
    final uri = Uri.parse(url).removeFragment();
    final id = uri.queryParameters['id'];
    if (host == 'gall.dcinside.com' && id != null) {
      return uri.replace(queryParameters: {'id': id}).toString();
    }
    return uri.toString();
  }

  Map<String, String> toJson() => {'title': title, 'url': url};

  static Board? parse(dynamic value) {
    if (value is! Map || value['title'] is! String || value['url'] is! String) {
      return null;
    }
    final uri = Uri.tryParse(value['url'] as String);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.host == 'quasarzone.com' ||
        uri.host.endsWith('.quasarzone.com') ||
        uri.host == 'fmkorea.com' ||
        uri.host.endsWith('.fmkorea.com')) {
      return null;
    }
    return Board(value['title'] as String, uri.toString());
  }
}

const communities = [
  Community('디시인사이드', '디', 0xff455eb1, [
    Board('블루 아카이브 갤러리',
        'https://gall.dcinside.com/mgallery/board/lists/?id=projectmx',
        category: '마이너 갤러리', aliases: '블아 블루아카 Blue Archive projectmx'),
    Board('우마무스메 프리티 더비 갤러리',
        'https://gall.dcinside.com/mgallery/board/lists/?id=umamusu',
        category: '마이너 갤러리', aliases: '말딸 우마무스메 umamusu'),
    Board(
        '국내야구 갤러리', 'https://gall.dcinside.com/board/lists/?id=baseball_new13',
        category: '갤러리', aliases: '국야 야갤 KBO baseball_new13'),
    Board('리그 오브 레전드 갤러리',
        'https://gall.dcinside.com/board/lists/?id=leagueoflegends6',
        category: '갤러리',
        aliases: '롤 롤갤 LoL League of Legends leagueoflegends6'),
    Board('야에 미코(원신) 갤러리',
        'https://gall.dcinside.com/mgallery/board/lists/?id=genshin',
        category: '마이너 갤러리', aliases: '원신 genshin'),
  ]),
  Community('루리웹', '루', 0xffa24c32, [
    Board('유게 잡담', 'https://bbs.ruliweb.com/community/board/300143',
        category: '커뮤니티', aliases: '유머 게시판 유게 300143'),
    Board('음식 갤러리', 'https://bbs.ruliweb.com/community/board/300117',
        category: '커뮤니티', aliases: '음갤 먹거리 300117'),
    Board('PS4/5 유저 정보', 'https://bbs.ruliweb.com/ps/board/300001',
        category: '게임', aliases: '플스 PS4 PS5 플레이스테이션 300001'),
  ]),
];

Community? communityFor(Board board) {
  for (final community in communities) {
    if (community.host == board.host ||
        (community.host == 'gall.dcinside.com' &&
            board.host == 'm.dcinside.com')) {
      return community;
    }
  }
  return null;
}

bool matchesBoard(Board board, String query, {Community? community}) {
  final tokens = query.toLowerCase().trim().split(RegExp(r'\s+'));
  const initials = 'ㄱㄲㄴㄷㄸㄹㅁㅂㅃㅅㅆㅇㅈㅉㅊㅋㅌㅍㅎ';
  final fields = [
    board.title,
    board.category,
    board.aliases,
    community?.name ?? '',
  ].map(_normalize).toList();
  final initialsFields = fields
      .map((field) => field.runes.map((code) {
            return code >= 0xac00 && code <= 0xd7a3
                ? initials[(code - 0xac00) ~/ 588]
                : String.fromCharCode(code);
          }).join())
      .toList();

  bool matches(String token) {
    final term = _normalize(token);
    if (term.isEmpty) return false;
    final candidates =
        RegExp(r'^[ㄱ-ㅎ]+$').hasMatch(term) ? initialsFields : fields;
    return candidates.any((field) => field.contains(term));
  }

  return query.trim().isEmpty || tokens.every(matches) || matches(query);
}

String _normalize(String value) =>
    value.toLowerCase().replaceAll(RegExp(r'[\s/()_·-]+'), '');
