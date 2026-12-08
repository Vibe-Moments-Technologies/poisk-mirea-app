import 'dart:async';

import 'package:flutter/material.dart';

import '../../data/group_suggestions.dart';

class GroupField extends StatefulWidget {
  const GroupField({
    super.key,
    required this.controller,
    this.search = GroupSuggestions.search,
  });
  final TextEditingController controller;
  final Future<List<String>> Function(String) search;
  @override
  State<GroupField> createState() => _GroupFieldState();
}

class _GroupFieldState extends State<GroupField> {
  Timer? _timer;
  int _request = 0;
  List<String> _options = [];
  bool _loading = false;
  void _changed(String value) {
    _timer?.cancel();
    final id = ++_request;
    setState(() {
      _options = [];
      _loading = value.trim().length >= 2;
    });
    if (!_loading) return;
    _timer = Timer(const Duration(milliseconds: 300), () async {
      List<String> options;
      try {
        options = await widget.search(value);
      } catch (_) {
        options = [];
      }
      if (!mounted || id != _request) return;
      setState(() {
        _options = options;
        _loading = false;
      });
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _request++;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      TextField(
        controller: widget.controller,
        onChanged: _changed,
        textCapitalization: TextCapitalization.characters,
        decoration: InputDecoration(
          labelText: 'Учебная группа',
          hintText: 'БИСО-02-23',
          helperText: 'Поиск МИРЭА от двух символов. Можно ввести вручную.',
          helperMaxLines: 2,
          suffixIcon: _loading
              ? const Padding(
                  padding: EdgeInsets.all(14),
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                )
              : const Icon(Icons.school_outlined),
        ),
      ),
      if (_options.isNotEmpty)
        Card(
          child: Column(
            children: [
              for (final name in _options)
                ListTile(
                  dense: true,
                  title: Text(name),
                  leading: const Icon(Icons.groups_outlined),
                  onTap: () {
                    _timer?.cancel();
                    _request++;
                    widget.controller.text = name;
                    FocusManager.instance.primaryFocus?.unfocus();
                    setState(() {
                      _options = [];
                      _loading = false;
                    });
                  },
                ),
            ],
          ),
        ),
    ],
  );
}
