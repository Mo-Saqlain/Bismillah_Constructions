import 'package:flutter/material.dart';

/// A type-ahead replacement for `DropdownButtonFormField`.
///
/// Wraps Material 3's [DropdownMenu] (a text field + filterable popup) so the
/// operator can type to narrow a long list of projects / suppliers / wallets /
/// material types instead of scrolling. Kept generic over `T` so the same
/// widget serves id-string pickers and object pickers (e.g. `Account`).
///
/// Two things [DropdownMenu] doesn't give us on its own, added here:
///   * **Form integration** — the field is wrapped in a [FormField] so the
///     enclosing `Form.validate()` still enforces required selections exactly
///     as the old dropdowns did (`validator`).
///   * **External-value sync** — when the selection is changed from *outside*
///     (e.g. the supplier is cleared because the transaction kind switched and
///     the previously-picked supplier is no longer in the filtered list), the
///     text field is re-synced in [didUpdateWidget]. [DropdownMenu] alone only
///     honours `initialSelection` on first build.
///   * **Typing from anywhere on the field** — [DropdownMenu]'s own arrow
///     button moves focus to a hidden node, so keystrokes go nowhere. Ours
///     focuses the text field, with its text selected so the first letter
///     starts a new search. Leaving without picking restores the label.
///
/// Matches that start with the typed text are listed first.
///
/// [searchOf] supplies extra text to match against beyond the visible label —
/// e.g. a supplier's phone number — so typing a number also finds the party.
class SearchableDropdown<T> extends StatefulWidget {
  const SearchableDropdown({
    super.key,
    required this.items,
    required this.value,
    required this.labelOf,
    required this.onChanged,
    required this.labelText,
    this.searchOf,
    this.validator,
    this.hintText,
    this.enabled = true,
    this.leadingIconOf,
  });

  final List<T> items;
  final T? value;
  final String Function(T) labelOf;

  /// Optional extra searchable text (not shown), matched alongside the label.
  final String Function(T)? searchOf;
  final ValueChanged<T?> onChanged;
  final String labelText;
  final String? Function(T?)? validator;
  final String? hintText;
  final bool enabled;

  /// Optional per-entry leading icon shown in the popup.
  final IconData Function(T)? leadingIconOf;

  @override
  State<SearchableDropdown<T>> createState() => _SearchableDropdownState<T>();
}

class _SearchableDropdownState<T> extends State<SearchableDropdown<T>> {
  late final TextEditingController _controller;
  final _fieldKey = GlobalKey<FormFieldState<T>>();
  final _focus = FocusNode();
  // Tab goes field to field, not through every arrow.
  final _arrowFocus = FocusNode(skipTraversal: true, canRequestFocus: false);

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: _labelFor(widget.value));
    _focus.addListener(_onFocusChanged);
  }

  void _onFocusChanged() {
    if (_focus.hasFocus) {
      // After the frame, so it wins over the caret the click itself places.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _focus.hasFocus) _selectAll();
      });
    } else {
      // Half-typed text must not pass for a selection.
      final text = _labelFor(widget.value);
      if (_controller.text != text) _controller.text = text;
    }
  }

  void _selectAll() => _controller.selection =
      TextSelection(baseOffset: 0, extentOffset: _controller.text.length);

  void _onArrow(MenuController menu) {
    if (menu.isOpen) {
      menu.close();
      return;
    }
    // Rebuilding hands DropdownMenu a fresh list, dropping any old filter.
    setState(() {});
    _focus.requestFocus();
    _selectAll();
    menu.open();
  }

  @override
  void didUpdateWidget(covariant SearchableDropdown<T> old) {
    super.didUpdateWidget(old);
    if (widget.value != old.value) {
      final text = _labelFor(widget.value);
      if (_controller.text != text) _controller.text = text;
      // Keep the FormField's value in step so validate() sees the real
      // selection after an external change. Deferred to after this frame:
      // didChange() rebuilds the enclosing Form, and didUpdateWidget runs
      // while that Form's subtree is mid-build ("setState() called during
      // build"). Reads widget.value at callback time so the latest wins.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final field = _fieldKey.currentState;
        if (field != null && field.value != widget.value) {
          field.didChange(widget.value);
        }
      });
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    _arrowFocus.dispose();
    _controller.dispose();
    super.dispose();
  }

  String _labelFor(T? v) {
    if (v != null) return widget.labelOf(v);
    // `null` is a real, selectable option only for nullable pickers that
    // include a "— None —" / "All …" entry (i.e. null is in `items`); there
    // its label should show. Otherwise null means "nothing picked" → blank.
    if (widget.items.contains(null)) return widget.labelOf(null as T);
    return '';
  }

  String _searchText(T item) {
    final extra = widget.searchOf?.call(item);
    final base = widget.labelOf(item);
    return extra == null || extra.isEmpty ? base : '$base $extra';
  }

  List<DropdownMenuEntry<T>> _filter(
      List<DropdownMenuEntry<T>> list, String text) {
    final q = text.trim().toLowerCase();
    // The current selection's own label is not a query: show everything.
    if (q.isEmpty || text == _labelFor(widget.value)) return list;
    final starts = <DropdownMenuEntry<T>>[];
    final wordStarts = <DropdownMenuEntry<T>>[];
    final others = <DropdownMenuEntry<T>>[];
    for (final e in list) {
      final label = e.label.toLowerCase();
      if (label.startsWith(q)) {
        starts.add(e);
      } else if (label.contains(' $q')) {
        wordStarts.add(e);
      } else if (_searchText(e.value).toLowerCase().contains(q)) {
        others.add(e);
      }
    }
    return [...starts, ...wordStarts, ...others];
  }

  /// The entry Enter picks: the exact name, else the first match.
  int? _highlight(List<DropdownMenuEntry<T>> list, String text) {
    final q = text.trim().toLowerCase();
    if (q.isEmpty) return null;
    var i = list.indexWhere((e) => e.label.trim().toLowerCase() == q);
    if (i < 0) {
      i = list.indexWhere(
          (e) => _searchText(e.value).toLowerCase().contains(q));
    }
    return i < 0 ? null : i;
  }

  @override
  Widget build(BuildContext context) {
    final entries = widget.items
        .map((it) => DropdownMenuEntry<T>(
              value: it,
              label: widget.labelOf(it),
              leadingIcon: widget.leadingIconOf == null
                  ? null
                  : Icon(widget.leadingIconOf!(it)),
            ))
        .toList();

    return FormField<T>(
      key: _fieldKey,
      initialValue: widget.value,
      validator: widget.validator,
      builder: (state) => DropdownMenu<T>(
        controller: _controller,
        focusNode: _focus,
        enabled: widget.enabled,
        initialSelection: widget.value,
        enableFilter: true,
        requestFocusOnTap: true,
        expandedInsets: EdgeInsets.zero,
        decorationBuilder: (context, menu) => InputDecoration(
          // Empty label = no floating label (grid cells under a column header).
          label: widget.labelText.isEmpty ? null : Text(widget.labelText),
          hintText: widget.hintText,
          errorText: state.errorText,
          suffixIcon: Padding(
            padding: const EdgeInsets.all(4),
            child: IconButton(
              focusNode: _arrowFocus,
              isSelected: menu.isOpen,
              icon: const Icon(Icons.arrow_drop_down),
              selectedIcon: const Icon(Icons.arrow_drop_up),
              onPressed: widget.enabled ? () => _onArrow(menu) : null,
            ),
          ),
        ),
        dropdownMenuEntries: entries,
        filterCallback: _filter,
        searchCallback: _highlight,
        onSelected: (v) {
          state.didChange(v);
          widget.onChanged(v);
        },
      ),
    );
  }
}
