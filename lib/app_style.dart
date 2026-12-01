import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

abstract final class AppColors {
  static const paper = Color(0xfffaf9f6);
  static const ink = Color(0xff251e2b);
  static const muted = Color(0xff665e6e);
  static const line = Color(0xffe5e0e6);
  static const header = Color(0xff2d2039);
  static const headerField = Color(0xfff4eff7);
  static const onHeader = Color(0xfff9f5fb);
  static const accent = Color(0xff624076);
  static const accentTint = Color(0xffeee6f3);
  static const highlight = Color(0xffdceaac);
}

final communityTheme = ThemeData(
  colorScheme: const ColorScheme.light(
    surface: AppColors.paper,
    onSurface: AppColors.ink,
    primary: AppColors.accent,
    onPrimary: Colors.white,
    outline: AppColors.line,
    outlineVariant: AppColors.line,
  ),
  scaffoldBackgroundColor: AppColors.paper,
  dividerTheme: const DividerThemeData(color: AppColors.line),
  appBarTheme: const AppBarTheme(
    backgroundColor: AppColors.header,
    foregroundColor: AppColors.onHeader,
    systemOverlayStyle: SystemUiOverlayStyle.light,
    centerTitle: false,
    toolbarHeight: 50,
    scrolledUnderElevation: 0,
    titleTextStyle: TextStyle(
      color: AppColors.onHeader,
      fontSize: 17,
      fontWeight: FontWeight.w700,
    ),
  ),
  textButtonTheme: TextButtonThemeData(
    style: TextButton.styleFrom(
      minimumSize: const Size(48, 44),
      shape: const RoundedRectangleBorder(),
    ),
  ),
  popupMenuTheme: const PopupMenuThemeData(
    shape: RoundedRectangleBorder(),
    color: AppColors.paper,
    surfaceTintColor: Colors.transparent,
  ),
  bottomSheetTheme: const BottomSheetThemeData(
    shape: RoundedRectangleBorder(),
    backgroundColor: AppColors.paper,
    surfaceTintColor: Colors.transparent,
  ),
);

class SectionTabs extends StatelessWidget {
  const SectionTabs({
    super.key,
    required this.items,
    this.chevronOnLast = false,
  });

  final List<({String label, bool selected, VoidCallback? onTap})> items;
  final bool chevronOnLast;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: const BoxDecoration(
          color: AppColors.paper,
          border: Border(bottom: BorderSide(color: AppColors.line)),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(children: [
            for (final (index, item) in items.indexed)
              Expanded(
                child: Semantics(
                  selected: item.selected,
                  button: true,
                  child: Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      onTap: item.onTap,
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 44),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 4, vertical: 7),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          border: Border(
                            bottom: BorderSide(
                              color: item.selected
                                  ? AppColors.accent
                                  : Colors.transparent,
                              width: 2,
                            ),
                          ),
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Flexible(
                            child: Text(
                              item.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 13,
                                color: item.selected
                                    ? AppColors.accent
                                    : AppColors.muted,
                                fontWeight: item.selected
                                    ? FontWeight.w800
                                    : FontWeight.w600,
                              ),
                            ),
                          ),
                          if (chevronOnLast && index == items.length - 1)
                            const Icon(Icons.expand_more,
                                color: AppColors.accent, size: 16),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
          ]),
        ),
      );
}

class SearchField extends StatefulWidget {
  const SearchField({
    super.key,
    required this.hint,
    this.initial = '',
    this.controller,
    this.enabled = true,
    this.readOnly = false,
    this.onTap,
    this.onChanged,
    this.onSearch,
    this.onClear,
  });

  final String hint, initial;
  final TextEditingController? controller;
  final bool enabled, readOnly;
  final VoidCallback? onTap, onSearch, onClear;
  final ValueChanged<String>? onChanged;

  @override
  State<SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<SearchField> {
  late final TextEditingController controller =
      widget.controller ?? TextEditingController(text: widget.initial);

  @override
  void dispose() {
    if (widget.controller == null) controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: controller,
        builder: (context, value, _) => Material(
          color: AppColors.headerField,
          child: Row(children: [
            Expanded(
                child: TextField(
              controller: controller,
              enabled: widget.enabled,
              readOnly: widget.readOnly,
              onTap: widget.onTap,
              onChanged: widget.onChanged,
              onSubmitted:
                  widget.onSearch == null ? null : (_) => widget.onSearch!(),
              textInputAction: TextInputAction.search,
              maxLength: widget.onSearch == null ? null : 120,
              style: const TextStyle(color: AppColors.ink, fontSize: 14),
              decoration: InputDecoration(
                hintText: widget.hint,
                hintMaxLines: 1,
                isDense: true,
                hintStyle: const TextStyle(color: AppColors.muted),
                contentPadding:
                    const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
                border: InputBorder.none,
                counterText: '',
              ),
            )),
            if (value.text.isNotEmpty && !widget.readOnly)
              IconButton(
                onPressed: widget.enabled
                    ? () {
                        controller.clear();
                        widget.onChanged?.call('');
                        widget.onClear?.call();
                      }
                    : null,
                tooltip: '검색어 지우기',
                icon: const Icon(Icons.close, color: AppColors.muted, size: 18),
              ),
            if (widget.onSearch != null || widget.onTap != null)
              IconButton(
                onPressed:
                    widget.enabled ? widget.onSearch ?? widget.onTap : null,
                tooltip: '검색',
                icon: const Icon(Icons.search_rounded,
                    color: AppColors.accent, size: 22),
              )
            else
              const SizedBox(
                height: 48,
                width: 48,
                child: Icon(Icons.search_rounded,
                    color: AppColors.muted, size: 21),
              ),
          ]),
        ),
      );
}
