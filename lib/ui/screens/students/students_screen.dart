import 'dart:async';

import 'package:flutter/material.dart';

import '../../../const/colors.dart';
import '../../../services/api.dart';
import '../../../services/api_service.dart';
import '../../widgets/common.dart';
import 'student_detail_screen.dart';
import 'student_form_screen.dart';

/// The enrolment list: search, filter, and add an account.
class StudentsScreen extends StatefulWidget {
  const StudentsScreen({super.key, required this.api});

  final Api api;

  @override
  State<StudentsScreen> createState() => _StudentsScreenState();
}

class _StudentsScreenState extends State<StudentsScreen> {
  final _searchController = TextEditingController();
  Timer? _debounce;

  List<Map<String, dynamic>> _students = const [];
  Map<String, List<String>> _filterValues = const {};
  String? _stage;
  String? _section;
  bool? _active;

  bool _isLoading = true;
  String? _error;
  int _total = 0;

  @override
  void initState() {
    super.initState();
    _loadFilters();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadFilters() async {
    try {
      final values = await widget.api.fetchFilterValues();
      if (!mounted) return;
      setState(() {
        _filterValues = values.map(
          (key, value) => MapEntry(
            key,
            ((value as List?) ?? const []).map((e) => e.toString()).toList(),
          ),
        );
      });
    } on ApiException {
      // Filters are a convenience; the list still works without them.
    }
  }

  Future<void> _load() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final response = await widget.api.fetchStudents(
        search: _searchController.text.trim(),
        stage: _stage,
        section: _section,
        active: _active,
      );
      if (!mounted) return;
      setState(() {
        _students = ((response['items'] as List?) ?? const [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        _total = (response['total'] as num?)?.toInt() ?? _students.length;
        _isLoading = false;
      });
    } on ApiException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.message;
        _isLoading = false;
      });
    }
  }

  /// Waits for a pause in typing rather than firing a request per keystroke.
  void _onSearchChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), _load);
  }

  Future<void> _addStudent() async {
    final created = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => StudentFormScreen(api: widget.api)),
    );
    if (created == true) {
      _loadFilters();
      _load();
    }
  }

  Future<void> _openStudent(Map<String, dynamic> student) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => StudentDetailScreen(
          api: widget.api,
          userId: student['id'] as int,
        ),
      ),
    );
    if (changed == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          _buildToolbar(),
          Expanded(
            child: RefreshIndicator(onRefresh: _load, child: _buildList()),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: accentColor,
        foregroundColor: backgroundColor,
        onPressed: _addStudent,
        icon: const Icon(Icons.person_add_alt),
        label: const Text('Add student'),
      ),
    );
  }

  Widget _buildToolbar() {
    final stages = _filterValues['stages'] ?? const [];
    final sections = _filterValues['sections'] ?? const [];

    return Container(
      padding: const EdgeInsets.fromLTRB(Insets.md, Insets.md, Insets.md, Insets.sm),
      color: surfaceColor,
      child: Column(
        children: [
          TextField(
            controller: _searchController,
            onChanged: _onSearchChanged,
            decoration: InputDecoration(
              hintText: 'Search by name, username or student ID',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _searchController.text.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _searchController.clear();
                        _load();
                      },
                    ),
              isDense: true,
            ),
          ),
          const SizedBox(height: Insets.sm),
          SizedBox(
            height: 36,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _FilterChip(
                  label: 'Active only',
                  isSelected: _active == true,
                  onSelected: (selected) {
                    setState(() => _active = selected ? true : null);
                    _load();
                  },
                ),
                _FilterChip(
                  label: 'Deactivated',
                  isSelected: _active == false,
                  onSelected: (selected) {
                    setState(() => _active = selected ? false : null);
                    _load();
                  },
                ),
                if (stages.isNotEmpty) const _ChipDivider(),
                for (final stage in stages)
                  _FilterChip(
                    label: 'Stage $stage',
                    isSelected: _stage == stage,
                    onSelected: (selected) {
                      setState(() => _stage = selected ? stage : null);
                      _load();
                    },
                  ),
                if (sections.isNotEmpty) const _ChipDivider(),
                for (final section in sections)
                  _FilterChip(
                    label: 'Section $section',
                    isSelected: _section == section,
                    onSelected: (selected) {
                      setState(() => _section = selected ? section : null);
                      _load();
                    },
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildList() {
    if (_isLoading) return const LoadingState();
    if (_error != null) {
      return MessageState.error(
        title: 'Could not load the students',
        message: _error,
        actionLabel: 'Try again',
        onAction: _load,
      );
    }
    if (_students.isEmpty) {
      final filtering = _searchController.text.isNotEmpty ||
          _stage != null ||
          _section != null ||
          _active != null;
      return MessageState.empty(
        icon: filtering ? Icons.search_off : Icons.people_outline,
        title: filtering ? 'No matches' : 'No students yet',
        message: filtering
            ? 'Try a different search or clear the filters.'
            : 'Tap "Add student" to create the first account.',
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(Insets.md, Insets.sm, Insets.md, 88),
      itemCount: _students.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return Padding(
            padding: const EdgeInsets.only(bottom: Insets.sm),
            child: Text(
              '$_total student${_total == 1 ? '' : 's'}',
              style: const TextStyle(color: whiteColor2, fontSize: 12),
            ),
          );
        }
        final student = _students[index - 1];
        return Padding(
          padding: const EdgeInsets.only(bottom: Insets.sm),
          child: _StudentTile(
            student: student,
            onTap: () => _openStudent(student),
          ),
        );
      },
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.isSelected,
    required this.onSelected,
  });

  final String label;
  final bool isSelected;
  final ValueChanged<bool> onSelected;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: Insets.sm),
      child: FilterChip(
        label: Text(label),
        selected: isSelected,
        onSelected: onSelected,
        showCheckmark: false,
        labelStyle: TextStyle(
          color: isSelected ? backgroundColor : whiteColor2,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
        selectedColor: accentColor,
        backgroundColor: surfaceHighColor,
        visualDensity: VisualDensity.compact,
      ),
    );
  }
}

class _ChipDivider extends StatelessWidget {
  const _ChipDivider();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 20,
      margin: const EdgeInsets.symmetric(horizontal: Insets.sm, vertical: Insets.sm),
      color: greyColor,
    );
  }
}

class _StudentTile extends StatelessWidget {
  const _StudentTile({required this.student, required this.onTap});

  final Map<String, dynamic> student;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isActive = student['isActive'] != false;
    final name = student['name']?.toString() ?? student['username'].toString();
    final initials = name
        .trim()
        .split(RegExp(r'\s+'))
        .take(2)
        .map((part) => part.isEmpty ? '' : part[0].toUpperCase())
        .join();

    final subtitleParts = <String>[
      if (student['studentId'] != null) 'ID ${student['studentId']}',
      '@${student['username']}',
      if (student['stage'] != null) 'Stage ${student['stage']}',
      if (student['section'] != null) 'Sec ${student['section']}',
    ];

    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(Insets.sm + 4),
      borderColor: isActive ? null : redColor.withValues(alpha: 0.3),
      child: Row(
        children: [
          Container(
            height: 42,
            width: 42,
            decoration: BoxDecoration(
              color: (isActive ? accentColor : whiteColor2).withValues(alpha: 0.15),
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(
                initials.isEmpty ? '?' : initials,
                style: TextStyle(
                  color: isActive ? accentColor : whiteColor2,
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
              ),
            ),
          ),
          const SizedBox(width: Insets.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        name,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: whiteColor,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (!isActive) ...[
                      const SizedBox(width: Insets.sm),
                      const StatusPill(label: 'Inactive', color: redColor),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  subtitleParts.join(' · '),
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: whiteColor2, fontSize: 12),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right, color: whiteColor2.withValues(alpha: 0.7)),
        ],
      ),
    );
  }
}
