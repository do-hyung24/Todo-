import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:table_calendar/table_calendar.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Routine App',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.blue),
      ),
      home: const MainScreen(),
    );
  }
}

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int _selectedIndex = 0;
  int _homeReloadTrigger = 0;
  DateTime _selectedDate = DateUtils.dateOnly(DateTime.now());

  final List<String> _titles = const [
    'Home',
    'Todo',
    'Habit',
    'Diary',
  ];

  void _onItemTapped(int index) {
    final i = index.clamp(0, _titles.length - 1);
    setState(() {
      _selectedIndex = i;
      if (i == 0) {
        _homeReloadTrigger++;
      }
    });
  }
  void _onDateSelected(DateTime date) {
  setState(() {
    _selectedDate = DateUtils.dateOnly(date);
  });
}

  @override
  Widget build(BuildContext context) {
    final screens = <Widget>[
  HomeScreen(
    onGoToTab: _onItemTapped,
    homeReloadTrigger: _homeReloadTrigger,
    selectedDate: _selectedDate,
    onDateSelected: _onDateSelected,
  ),
  TodoScreen(
    selectedDate: _selectedDate,
    onDateSelected: _onDateSelected, // ← 추가
  ),
  HabitScreen(selectedDate: _selectedDate), // ← onDateSelected 제거
  DiaryScreen(
    selectedDate: _selectedDate,           // ← 추가
    onDateSelected: _onDateSelected,       // ← 추가
  ),
];

    return Scaffold(
      appBar: AppBar(
        title: Text(_titles[_selectedIndex]),
        centerTitle: true,
      ),
      body: screens[_selectedIndex],
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _selectedIndex,
        onTap: _onItemTapped,
        type: BottomNavigationBarType.fixed,
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.home), label: 'Home'),
          BottomNavigationBarItem(icon: Icon(Icons.check_box), label: 'Todo'),
          BottomNavigationBarItem(icon: Icon(Icons.repeat), label: 'Habit'),
          BottomNavigationBarItem(icon: Icon(Icons.book), label: 'Diary'),
        ],
      ),
    );
  }
}

// ── 달력 마커 공통 helper ────────────────────────────────────

// Todo·Diary 상태를 담는 단순 클래스
class _MarkerMaps {
  final Map<String, bool> hasTodo;
  final Map<String, bool> allDone;  // 해당 날짜 todo가 전부 완료됐는지
  final Map<String, bool> hasDiary;
  _MarkerMaps(this.hasTodo, this.allDone, this.hasDiary);
}

// SharedPreferences에서 모든 todo_* / diary_* 키를 읽어 Map으로 반환
// SharedPreferences는 메모리 캐시이므로 getString 자체는 매우 빠릅니다
Future<_MarkerMaps> _loadMarkerMaps() async {
  final prefs = await SharedPreferences.getInstance();
  final hasTodo  = <String, bool>{};
  final allDone  = <String, bool>{};
  final hasDiary = <String, bool>{};

  for (final key in prefs.getKeys()) {
    if (key.startsWith('todos_')) {
      final dateStr = key.substring(6); // "todos_" 제거 → "yyyy-MM-dd"
      final raw = prefs.getString(key);
      if (raw == null) continue;
      try {
        final decoded = jsonDecode(raw);
        if (decoded is! List || decoded.isEmpty) continue;
        hasTodo[dateStr] = true;
        allDone[dateStr] =
            decoded.every((e) => e is Map && _asBool(e['done']));
      } catch (_) {}
    } else if (key.startsWith('diary_')) {
      final dateStr = key.substring(6);
      if ((prefs.getString(key) ?? '').isNotEmpty) {
        hasDiary[dateStr] = true;
      }
    }
  }

  return _MarkerMaps(hasTodo, allDone, hasDiary);
}

// T 또는 D 배지 위젯 하나를 만듭니다
Widget _mkBadge(String label, Color color) => Container(
      width: 13,
      height: 13,
      decoration:
          BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
      alignment: Alignment.center,
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 8,
          fontWeight: FontWeight.bold,
          height: 1,
        ),
      ),
    );

// calendarBuilders.markerBuilder 에서 호출하는 공통 함수
Widget? _buildDayMarker(
  DateTime date,
  Map<String, bool> hasTodo,
  Map<String, bool> allDone,
  Map<String, bool> hasDiary,
) {
  final d       = DateUtils.dateOnly(date);
  final ds      = '${d.year}-'
                  '${d.month.toString().padLeft(2, '0')}-'
                  '${d.day.toString().padLeft(2, '0')}';

  // Todo 배지: 있으면 파란T(전체완료) 또는 빨간T(미완료)
  final tBadge = hasTodo[ds] == true
      ? _mkBadge('T', allDone[ds] == true ? Colors.blue : Colors.red)
      : null;

  // Diary 배지: 작성한 날만 파란D, 미작성은 표시 없음
  final dBadge = hasDiary[ds] == true
      ? _mkBadge('D', Colors.blue)
      : null;

  if (tBadge == null && dBadge == null) return null;

  return Positioned(
    bottom: 1,
    left: 0,
    right: 0,
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (tBadge != null) tBadge,
        if (tBadge != null && dBadge != null) const SizedBox(width: 1),
        if (dBadge != null) dBadge,
      ],
    ),
  );
}

/// shared_preferences / json 에서 온 값이 null 이어도 안전하게 bool 로만 씁니다.
bool _asBool(dynamic value) => value == true;

// "HH:mm" 문자열을 분 단위 정수로 변환 — HomeScreen·TodoScreen 공용
int _parseTimeToMinutes(String? time) {
  if (time == null || time.isEmpty) return 99999;
  final parts = time.split(':');
  if (parts.length != 2) return 99999;
  final h = int.tryParse(parts[0]) ?? 0;
  final m = int.tryParse(parts[1]) ?? 0;
  return h * 60 + m;
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.onGoToTab,
    this.homeReloadTrigger = 0,
    required this.selectedDate,       // ← 추가
    required this.onDateSelected,     // ← 추가
  });

  final ValueChanged<int> onGoToTab;
  final int homeReloadTrigger;
  final DateTime selectedDate;                  // ← 추가
  final ValueChanged<DateTime> onDateSelected;  // ← 추가

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool _loading = true;
  int _total = 0;
  int _completed = 0;
  int _remaining = 0;
  DateTime _focusedDay = DateTime.now();
  Map<String, bool> _mHasTodo  = {};
  Map<String, bool> _mAllDone  = {};
  Map<String, bool> _mHasDiary = {};
  List<Map<String, dynamic>> _timelineTodos = [];

  @override
  void initState() {
  super.initState();
  _loadStats();
  _loadMarkers(); // ← 추가
}
  Future<void> _loadMarkers() async {
  final maps = await _loadMarkerMaps();
  if (!mounted) return;
  setState(() {
    _mHasTodo  = maps.hasTodo;
    _mAllDone  = maps.allDone;
    _mHasDiary = maps.hasDiary;
  });
}

  @override
  void didUpdateWidget(covariant HomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // homeReloadTrigger 또는 선택 날짜가 바뀌면 통계 새로 고침
    if (oldWidget.homeReloadTrigger != widget.homeReloadTrigger ||
    !isSameDay(oldWidget.selectedDate, widget.selectedDate)) {
  _loadStats();
  _loadMarkers(); // ← 추가
}
  }

  String _dateStr(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
      bool _hasTodosForDate(DateTime date) {
  final ds = _dateStr(date); // "yyyy-MM-dd" 형태로 변환
  return _mHasTodo[ds] == true; // _mHasTodo에 해당 날짜 키가 있으면 true
}

  Future<void> _loadStats() async {
    if (!mounted) return;
    setState(() => _loading = true);

    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;

    final todoPrefsKey = 'todos_${_dateStr(widget.selectedDate)}';
    final raw = prefs.getString(todoPrefsKey);

    if (raw == null || raw.trim().isEmpty) {
      if (!mounted) return;
      setState(() {
        _total = 0;
        _completed = 0;
        _remaining = 0;
        _timelineTodos = [];
        _loading = false;
      });
      return;
    }

    final decoded = jsonDecode(raw);
    if (decoded is! List) {
      if (!mounted) return;
      setState(() {
        _total = 0;
        _completed = 0;
        _remaining = 0;
        _timelineTodos = [];
        _loading = false;
      });
      return;
    }

    int completed = 0;
    for (final item in decoded) {
      if (item is! Map) continue;
      if (_asBool(item['done'])) completed++;
    }

    // startTime 있는 항목만 추출하여 시간순 정렬
    final timeline = decoded
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .where((e) {
          final st = e['startTime'] as String?;
          return st != null && st.isNotEmpty;
        })
        .toList()
      ..sort((a, b) => _parseTimeToMinutes(a['startTime'] as String?)
          .compareTo(_parseTimeToMinutes(b['startTime'] as String?)));

    final total = decoded.length;
    if (!mounted) return;
    setState(() {
      _total = total;
      _completed = completed;
      _remaining = total - completed;
      _timelineTodos = timeline;
      _loading = false;
    });
  }

  // ── 선택 날짜의 Todo 전체 삭제 ──────────────────────────────
Future<void> _deleteTodosForDate() async {
  final dateKey = 'todos_${_dateStr(widget.selectedDate)}';
  final prefs = await SharedPreferences.getInstance();
  await prefs.remove(dateKey); // SharedPreferences에서 해당 키 완전 제거
  if (!mounted) return;
  _loadStats();    // Todo 요약 카드 즉시 갱신
  _loadMarkers();  // 달력 마커(T 배지) 즉시 갱신
}

// ── 삭제 전 확인 다이얼로그 ────────────────────────────────
Future<void> _showDeleteConfirmDialog() async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('정말 삭제하시겠습니까?'),
      content: const Text('선택한 날짜의 Todo 일정이 모두 삭제됩니다.'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('취소'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: Colors.red[600]),
          onPressed: () => Navigator.pop(context, true),
          child: const Text('확인', style: TextStyle(color: Colors.white)),
        ),
      ],
    ),
  );

  if (confirmed == true) {
    await _deleteTodosForDate();
  }
}

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    final selectedDateStr = _dateStr(widget.selectedDate);
    final isToday = isSameDay(widget.selectedDate, today);
    final timelineTitle = isToday ? '오늘 일정' : '$selectedDateStr 일정';

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Todo 요약 카드
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: _loading
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(8),
                        child: CircularProgressIndicator(),
                      ),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Todo summary',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text('Total: $_total'),
                        Text('Completed: $_completed'),
                        Text('Remaining: $_remaining'),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 16),
          // 달력 카드
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Calendar',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  TableCalendar(
                    firstDay: DateTime.utc(2020, 1, 1),
                    lastDay: DateTime.utc(2035, 12, 31),
                    focusedDay: _focusedDay,
                    selectedDayPredicate: (day) =>
                        isSameDay(widget.selectedDate, day),
                    calendarStyle: const CalendarStyle(
                      todayDecoration: BoxDecoration(
                        color: Colors.blue,
                        shape: BoxShape.circle,
                      ),
                      selectedDecoration: BoxDecoration(
                        color: Colors.deepOrange,
                        shape: BoxShape.circle,
                      ),
                    ),
                    calendarBuilders: CalendarBuilders(
                      markerBuilder: (ctx, date, _) =>
                          _buildDayMarker(date, _mHasTodo, _mAllDone, _mHasDiary),
                    ),
                    onDaySelected: (selectedDay, focusedDay) {
  setState(() => _focusedDay = focusedDay);
  widget.onDateSelected(selectedDay);
},
                    onPageChanged: (focusedDay) {
                      _focusedDay = focusedDay;
                    },
                  ),
                  const SizedBox(height: 8),
                  Text('Selected date: $selectedDateStr'),
                  const SizedBox(height: 4),
                  Text(
                    'Today: ${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}',
                    style: TextStyle(color: Colors.grey[700]),
                  ),
                ],
              ),
            ),
          ),
                    const SizedBox(height: 16),
          // 초기화 버튼
          SizedBox(
            width: double.infinity,
child: ElevatedButton.icon(
  onPressed: _hasTodosForDate(widget.selectedDate)
      ? _showDeleteConfirmDialog
      : null,
  style: ElevatedButton.styleFrom(
    backgroundColor: _hasTodosForDate(widget.selectedDate)
        ? Colors.red[600]
        : Colors.grey[400],
    foregroundColor: Colors.white,
  ),
  icon: const Icon(Icons.delete_sweep),
  label: const Text('선택 날짜 일정 초기화'),
),

          ),
          const SizedBox(height: 16),
          // 타임라인 카드
          Card(

            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    timelineTitle,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 10),
                  if (_timelineTodos.isEmpty)
                    const Text('일정 없음',
                        style: TextStyle(color: Colors.grey))
                  else
                    ..._timelineTodos.map((todo) {
                      final start = todo['startTime'] as String? ?? '';
                      final end = todo['endTime'] as String?;
                      final title = todo['title']?.toString() ?? '';
                      final hasEnd = end != null && end.isNotEmpty;
                      final timeStr = hasEnd ? '$start - $end' : start;

                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 120,
                              child: Text(
                                timeStr,
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: Colors.blueGrey,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Text(
                                title,
                                style: const TextStyle(fontSize: 14),
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class TodoScreen extends StatefulWidget {
  const TodoScreen({
    super.key,
    required this.selectedDate,
    required this.onDateSelected,
  });

  final DateTime selectedDate;
  final ValueChanged<DateTime> onDateSelected;

  @override
  State<TodoScreen> createState() => _TodoScreenState();
}

class _TodoScreenState extends State<TodoScreen> {
  final TextEditingController _controller = TextEditingController();
  List<Map<String, dynamic>> todos = [];
  DateTime _focusedDay = DateTime.now();

  TimeOfDay? _startTime;
  TimeOfDay? _endTime;

  Map<String, bool> _mHasTodo = {};
  Map<String, bool> _mAllDone = {};
  Map<String, bool> _mHasDiary = {};

  String _dateStr(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  String _dateKey() => 'todos_${_dateStr(widget.selectedDate)}';

  @override
  void initState() {
    super.initState();
    _loadTodos();
    _loadMarkers();
  }

  @override
  void didUpdateWidget(covariant TodoScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!isSameDay(oldWidget.selectedDate, widget.selectedDate)) {
      setState(() {
        _focusedDay = widget.selectedDate;
        _startTime = null;
        _endTime = null;
      });
      _loadTodos();
      _loadMarkers();
    }
  }

  Future<void> _loadTodos() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    final data = prefs.getString(_dateKey());
    if (data != null) {
      final List decoded = jsonDecode(data);
      if (!mounted) return;
      setState(() {
        todos = decoded.map((item) {
          final m = Map<String, dynamic>.from(item as Map);
          // 기존 'time' 필드 → 'startTime' 으로 마이그레이션
          if (m.containsKey('time') && !m.containsKey('startTime')) {
            m['startTime'] = m['time'];
            m.remove('time');
          }
          m['startTime'] ??= null;
          m['endTime'] ??= null;
          return m;
        }).toList();
      });
    } else {
      if (!mounted) return;
      setState(() => todos = []);
    }
  }

  Future<void> _saveTodos() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_dateKey(), jsonEncode(todos));
  }

  Future<void> _loadMarkers() async {
    final maps = await _loadMarkerMaps();
    if (!mounted) return;
    setState(() {
      _mHasTodo = maps.hasTodo;
      _mAllDone = maps.allDone;
      _mHasDiary = maps.hasDiary;
    });
  }

  // "HH:mm" 문자열을 분 단위 정수로 변환 (정렬·비교용)
  int _timeToMinutes(String? time) {
    if (time == null || time.isEmpty) return 99999;
    final parts = time.split(':');
    if (parts.length != 2) return 99999;
    final h = int.tryParse(parts[0]) ?? 0;
    final m = int.tryParse(parts[1]) ?? 0;
    return h * 60 + m;
  }

  // duration 계산: "1h 30m" 형태로 반환
  String _calcDuration(String start, String end) {
    final startMin = _timeToMinutes(start);
    final endMin = _timeToMinutes(end);
    final diff = endMin - startMin;
    if (diff <= 0) return '';
    final h = diff ~/ 60;
    final m = diff % 60;
    if (h > 0 && m > 0) return '${h}h ${m}m';
    if (h > 0) return '${h}h';
    return '${m}m';
  }

  // 시간 정보 문자열 반환 (없으면 null) — 카드 subtitle에 사용
  String? _buildTimeInfo(Map<String, dynamic> todo) {
    final start = todo['startTime'] as String?;
    final end = todo['endTime'] as String?;
    final hasStart = start != null && start.isNotEmpty;
    final hasEnd = end != null && end.isNotEmpty;

    if (hasStart && hasEnd) {
      final dur = _calcDuration(start, end);
      final durStr = dur.isNotEmpty ? ' ($dur)' : '';
      return '$start - $end$durStr';
    } else if (hasStart) {
      return start;
    }
    return null;
  }

  // 섹션 헤더 위젯
  Widget _sectionHeader(String label) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 4, 4),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: Colors.grey,
          letterSpacing: 0.5,
        ),
      ),
    );
  }

  // Todo 카드 위젯 — 제목(크게) + 시간정보(작게 회색)
  Widget _buildTodoCard(Map<String, dynamic> todo) {
    final done = _asBool(todo['done']);
    final title = todo['title']?.toString() ?? '';
    final timeInfo = _buildTimeInfo(todo);

    return Card(
      child: ListTile(
        leading: Checkbox(
          value: done,
          onChanged: (value) => _toggleTodo(todo, value),
        ),
        title: Text(
          title,
          style: TextStyle(
            decoration: done ? TextDecoration.lineThrough : TextDecoration.none,
          ),
        ),
        subtitle: timeInfo != null
            ? Text(
                timeInfo,
                style: const TextStyle(fontSize: 12, color: Colors.grey),
              )
            : null,
        trailing: IconButton(
          icon: const Icon(Icons.delete),
          onPressed: () => _deleteTodo(todo),
        ),
      ),
    );
  }

  // 그룹화된 Todo 리스트 — [시간 있는 일정] / [일반 할 일]
  Widget _buildGroupedList() {
    final timedTodos = todos
        .where((t) {
          final st = t['startTime'] as String?;
          return st != null && st.isNotEmpty;
        })
        .toList()
      ..sort((a, b) => _timeToMinutes(a['startTime'] as String?)
          .compareTo(_timeToMinutes(b['startTime'] as String?)));

    final untimedTodos = todos
        .where((t) {
          final st = t['startTime'] as String?;
          return st == null || st.isEmpty;
        })
        .toList();

    final List<Widget> items = [];
    if (timedTodos.isNotEmpty) {
      items.add(_sectionHeader('시간 있는 일정'));
      items.addAll(timedTodos.map(_buildTodoCard));
    }
    if (untimedTodos.isNotEmpty) {
      items.add(_sectionHeader('일반 할 일'));
      items.addAll(untimedTodos.map(_buildTodoCard));
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
      children: items,
    );
  }

  // TimeOfDay → "HH:mm" 문자열 변환
  String _formatTime(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  // 커스텀 시간 선택 다이얼로그 (1분 단위 Dropdown)
  // minTime이 있으면 해당 시간 이후만 선택 가능
  Future<TimeOfDay?> _showCustomTimePicker(TimeOfDay? initial, {TimeOfDay? minTime}) async {
    int selHour = initial?.hour ?? TimeOfDay.now().hour;
    int selMinute = initial?.minute ?? 0;

    // 초기값이 minTime보다 이르면 minTime으로 맞춤
    if (minTime != null) {
      final initMin = selHour * 60 + selMinute;
      final minMin = minTime.hour * 60 + minTime.minute;
      if (initMin < minMin) {
        selHour = minTime.hour;
        selMinute = minTime.minute;
      }
    }

    return showDialog<TimeOfDay>(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final availableHours = minTime != null
                ? List.generate(24 - minTime.hour, (i) => i + minTime.hour)
                : List.generate(24, (i) => i);

            final availableMinutes = (minTime != null && selHour == minTime.hour)
                ? List.generate(60 - minTime.minute, (i) => i + minTime.minute)
                : List.generate(60, (i) => i);

            // selMinute가 유효 범위 밖이면 첫 번째로 교정
            if (!availableMinutes.contains(selMinute)) {
              selMinute = availableMinutes.first;
            }

            return AlertDialog(
              title: const Text('시간 선택'),
              content: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  DropdownButton<int>(
                    value: selHour,
                    items: availableHours
                        .map((i) => DropdownMenuItem(
                              value: i,
                              child: Text('${i.toString().padLeft(2, '0')}시'),
                            ))
                        .toList(),
                    onChanged: (v) => setDialogState(() {
                      selHour = v!;
                      // 시간 바뀌면 분도 재교정
                      final mins = (minTime != null && selHour == minTime.hour)
                          ? List.generate(60 - minTime.minute, (i) => i + minTime.minute)
                          : List.generate(60, (i) => i);
                      if (!mins.contains(selMinute)) selMinute = mins.first;
                    }),
                  ),
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 8),
                    child: Text(':', style: TextStyle(fontSize: 20)),
                  ),
                  DropdownButton<int>(
                    value: availableMinutes.contains(selMinute)
                        ? selMinute
                        : availableMinutes.first,
                    items: availableMinutes
                        .map((i) => DropdownMenuItem(
                              value: i,
                              child: Text(i.toString().padLeft(2, '0')),
                            ))
                        .toList(),
                    onChanged: (v) => setDialogState(() => selMinute = v!),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('취소'),
                ),
                ElevatedButton(
                  onPressed: () => Navigator.pop(
                    context,
                    TimeOfDay(hour: selHour, minute: selMinute),
                  ),
                  child: const Text('확인'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _pickStartTime() async {
    final picked = await _showCustomTimePicker(_startTime);
    if (picked != null) {
      setState(() {
        _startTime = picked;
        // 기존 종료시간이 새 시작시간보다 이르면 초기화
        if (_endTime != null) {
          final startMin = picked.hour * 60 + picked.minute;
          final endMin = _endTime!.hour * 60 + _endTime!.minute;
          if (endMin < startMin) _endTime = null;
        }
      });
    }
  }

  Future<void> _pickEndTime() async {
    if (_startTime == null) return;
    final picked = await _showCustomTimePicker(_endTime, minTime: _startTime);
    if (picked != null) setState(() => _endTime = picked);
  }

  void _addTodo() {
    final text = _controller.text.trim();
    if (text.isEmpty) return;

    setState(() {
      todos.add({
        'title': text,
        'done': false,
        'startTime': _startTime != null ? _formatTime(_startTime!) : null,
        'endTime': _endTime != null ? _formatTime(_endTime!) : null,
      });
      _startTime = null;
      _endTime = null;
    });
    _controller.clear();
    _saveTodos().then((_) => _loadMarkers());
  }

  void _deleteTodo(Map<String, dynamic> todo) {
    setState(() => todos.remove(todo));
    _saveTodos().then((_) => _loadMarkers());
  }

  void _toggleTodo(Map<String, dynamic> todo, bool? value) {
    setState(() => todo['done'] = value ?? false);
    _saveTodos().then((_) => _loadMarkers());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final selectedDateStr = _dateStr(widget.selectedDate);

    return Column(
      children: [
        // 달력
        Card(
          margin: const EdgeInsets.fromLTRB(8, 8, 8, 0),
          child: TableCalendar(
            firstDay: DateTime.utc(2020, 1, 1),
            lastDay: DateTime.utc(2035, 12, 31),
            focusedDay: _focusedDay,
            selectedDayPredicate: (day) => isSameDay(widget.selectedDate, day),
            calendarStyle: const CalendarStyle(
              todayDecoration: BoxDecoration(
                color: Colors.blue,
                shape: BoxShape.circle,
              ),
              selectedDecoration: BoxDecoration(
                color: Colors.deepOrange,
                shape: BoxShape.circle,
              ),
            ),
            onDaySelected: (selectedDay, focusedDay) {
              setState(() => _focusedDay = focusedDay);
              widget.onDateSelected(selectedDay);
            },
            onPageChanged: (focusedDay) {
              setState(() => _focusedDay = focusedDay);
            },
            calendarBuilders: CalendarBuilders(
              markerBuilder: (ctx, date, _) =>
                  _buildDayMarker(date, _mHasTodo, _mAllDone, _mHasDiary),
            ),
          ),
        ),
        // 입력 영역
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 제목 입력창
              TextField(
                controller: _controller,
                decoration: InputDecoration(
                  labelText: '$selectedDateStr 할 일을 입력하세요',
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
                onSubmitted: (_) => _addTodo(),
              ),
              const SizedBox(height: 8),
              // 시간 선택 버튼 + 추가 버튼
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _pickStartTime,
                      icon: const Icon(Icons.play_arrow, size: 15),
                      label: Text(
                        _startTime != null
                            ? '시작 ${_formatTime(_startTime!)}'
                            : '시작 시간',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _pickEndTime,
                      icon: const Icon(Icons.stop, size: 15),
                      label: Text(
                        _endTime != null
                            ? '종료 ${_formatTime(_endTime!)}'
                            : '종료 시간',
                        style: const TextStyle(fontSize: 12),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  ElevatedButton(
                    onPressed: _addTodo,
                    child: const Text('추가'),
                  ),
                ],
              ),
              // 선택된 시간 취소 버튼 (선택한 게 있을 때만 표시)
              if (_startTime != null || _endTime != null)
                Row(
                  children: [
                    if (_startTime != null)
                      TextButton(
                        onPressed: () => setState(() => _startTime = null),
                        child: const Text('시작 취소',
                            style: TextStyle(fontSize: 11)),
                      ),
                    if (_endTime != null)
                      TextButton(
                        onPressed: () => setState(() => _endTime = null),
                        child: const Text('종료 취소',
                            style: TextStyle(fontSize: 11)),
                      ),
                  ],
                ),
            ],
          ),
        ),
        // 할 일 목록 (그룹화)
        Expanded(
          child: todos.isEmpty
              ? const Center(child: Text('할 일을 추가해보세요!'))
              : _buildGroupedList(),
        ),
      ],
    );
  }
}

class HabitScreen extends StatefulWidget {
  const HabitScreen({
    super.key,
    required this.selectedDate,
  });

  final DateTime selectedDate;

  @override
  State<HabitScreen> createState() => _HabitScreenState();
}

class _HabitScreenState extends State<HabitScreen> {
  final TextEditingController _controller = TextEditingController();

  List<Map<String, dynamic>> _habits = [];
  Map<String, bool> _checks = {};
  bool _loading = true;

  // 추가 폼 상태
  String _newHabitType = 'longTerm'; // 'longTerm' or 'period'
  DateTime? _newStartDate;
  DateTime? _newEndDate;

  String _dateStr(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  String _todayStr() => _dateStr(DateTime.now());

  String _checkKey(String habitId, String dateStr) => '${habitId}_$dateStr';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;

    final habitsRaw = prefs.getString('habits');
    List<Map<String, dynamic>> habits = [];
    if (habitsRaw != null) {
      final decoded = jsonDecode(habitsRaw);
      if (decoded is List) {
        habits = decoded
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    }

    final checksRaw = prefs.getString('habit_checks');
    Map<String, bool> checks = {};
    if (checksRaw != null) {
      final decoded = jsonDecode(checksRaw);
      if (decoded is Map) {
        checks = decoded.map((k, v) => MapEntry(k.toString(), v == true));
      }
    }

    setState(() {
      _habits = habits;
      _checks = checks;
      _loading = false;
    });
  }

  Future<void> _saveHabits() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('habits', jsonEncode(_habits));
  }

  Future<void> _saveChecks() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('habit_checks', jsonEncode(_checks));
  }

  void _addHabit() {
    final text = _controller.text.trim();
    if (text.isEmpty) return;

    // 기간성인데 날짜를 하나라도 안 골랐으면 안내
    if (_newHabitType == 'period' &&
        (_newStartDate == null || _newEndDate == null)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('기간성 습관은 시작일과 종료일을 모두 선택해주세요.')),
      );
      return;
    }

    final id = DateTime.now().millisecondsSinceEpoch.toString();
    setState(() {
      _habits.add({
        'id': id,
        'title': text,
        'createdAt': _todayStr(),
        'type': _newHabitType,
        'startDate': _newStartDate != null ? _dateStr(_newStartDate!) : null,
        'endDate': _newEndDate != null ? _dateStr(_newEndDate!) : null,
      });
      _controller.clear();
      _newHabitType = 'longTerm';
      _newStartDate = null;
      _newEndDate = null;
    });
    _saveHabits();
  }

  void _deleteHabit(int index) {
    final habitId = _habits[index]['id'] as String;
    setState(() {
      _habits.removeAt(index);
      _checks.removeWhere((key, _) => key.startsWith('${habitId}_'));
    });
    _saveHabits();
    _saveChecks();
  }

  bool _isChecked(String habitId, String dateStr) =>
      _checks[_checkKey(habitId, dateStr)] ?? false;

  void _toggleCheck(String habitId, String dateStr) {
    final key = _checkKey(habitId, dateStr);
    setState(() => _checks[key] = !(_checks[key] ?? false));
    _saveChecks();
  }

  int _calcStreak(String habitId) {
    DateTime day = DateTime.now();
    if (!_isChecked(habitId, _dateStr(day))) {
      day = day.subtract(const Duration(days: 1));
    }
    int streak = 0;
    while (_isChecked(habitId, _dateStr(day))) {
      streak++;
      day = day.subtract(const Duration(days: 1));
    }
    return streak;
  }

  // 기존 데이터에 type 없으면 longTerm으로 처리
  String _getType(Map<String, dynamic> habit) =>
      habit['type'] as String? ?? 'longTerm';

  // selectedDate 기준으로 habit 상태 반환
  // 'canCheck' / 'notStarted' / 'ended'
  String _habitStatus(Map<String, dynamic> habit, String selectedDateStr) {
    final type = _getType(habit);
    if (type == 'longTerm') return 'canCheck';

    final startStr = habit['startDate'] as String?;
    final endStr = habit['endDate'] as String?;

    // startDate / endDate 없으면 안전하게 체크 허용
    if (startStr == null || endStr == null) return 'canCheck';

    // "yyyy-MM-dd" 문자열은 사전순 비교 = 날짜 순서 비교
    if (selectedDateStr.compareTo(startStr) < 0) return 'notStarted';
    if (selectedDateStr.compareTo(endStr) > 0) return 'ended';
    return 'canCheck';
  }

  Future<void> _pickDate({required bool isStart}) async {
    final now = DateTime.now();
    final initial = isStart
        ? (_newStartDate ?? now)
        : (_newEndDate ?? _newStartDate ?? now);

    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );

    if (picked != null) {
      setState(() {
        if (isStart) {
          _newStartDate = picked;
          // 시작일이 종료일보다 늦으면 종료일 초기화
          if (_newEndDate != null && picked.isAfter(_newEndDate!)) {
            _newEndDate = null;
          }
        } else {
          _newEndDate = picked;
        }
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());

    final selectedDateStr = _dateStr(widget.selectedDate);
    final isToday = selectedDateStr == _todayStr();
    final total = _habits.length;
    final completedOnDay = _habits
        .where((h) => _isChecked(h['id'] as String, selectedDateStr))
        .length;
    final remainingOnDay = total - completedOnDay;

    return Column(
      children: [
        // 날짜 기준 요약
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  Text(
                    isToday ? '오늘  $selectedDateStr' : selectedDateStr,
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  const Spacer(),
                  Text('전체 $total'),
                  const SizedBox(width: 12),
                  Text('완료 $completedOnDay',
                      style: const TextStyle(color: Colors.green)),
                  const SizedBox(width: 12),
                  Text('미완 $remainingOnDay',
                      style: const TextStyle(color: Colors.orange)),
                ],
              ),
            ),
          ),
        ),
        // 습관 추가 폼
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 제목 + 추가 버튼
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _controller,
                          decoration: const InputDecoration(
                            labelText: '습관을 입력하세요',
                            border: OutlineInputBorder(),
                            isDense: true,
                          ),
                          onSubmitted: (_) => _addHabit(),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                          onPressed: _addHabit, child: const Text('추가')),
                    ],
                  ),
                  const SizedBox(height: 8),
                  // 습관 종류 선택
                  Row(
                    children: [
                      const Text('종류: ', style: TextStyle(fontSize: 13)),
                      const SizedBox(width: 4),
                      ChoiceChip(
                        label: const Text('장기'),
                        selected: _newHabitType == 'longTerm',
                        onSelected: (_) => setState(() {
                          _newHabitType = 'longTerm';
                          _newStartDate = null;
                          _newEndDate = null;
                        }),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text('기간성'),
                        selected: _newHabitType == 'period',
                        onSelected: (_) =>
                            setState(() => _newHabitType = 'period'),
                      ),
                    ],
                  ),
                  // 기간성 선택 시에만 날짜 버튼 표시
                  if (_newHabitType == 'period') ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        OutlinedButton(
                          onPressed: () => _pickDate(isStart: true),
                          child: Text(
                            _newStartDate != null
                                ? '시작: ${_dateStr(_newStartDate!)}'
                                : '시작일 선택',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                        const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 8),
                          child: Text('~'),
                        ),
                        OutlinedButton(
                          onPressed: () => _pickDate(isStart: false),
                          child: Text(
                            _newEndDate != null
                                ? '종료: ${_dateStr(_newEndDate!)}'
                                : '종료일 선택',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        // 습관 목록
        Expanded(
          child: _habits.isEmpty
              ? const Center(child: Text('습관을 추가해보세요!'))
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
                  itemCount: _habits.length,
                  itemBuilder: (context, index) {
                    final habit = _habits[index];
                    final habitId = habit['id'] as String;
                    final type = _getType(habit);
                    final status = _habitStatus(habit, selectedDateStr);
                    final canCheck = status == 'canCheck';
                    final checked = canCheck && _isChecked(habitId, selectedDateStr);
                    final streak = _calcStreak(habitId);

                    // 타입 표시 문구
                    final String typeBadge = type == 'longTerm'
                        ? '장기'
                        : '기간: ${habit['startDate'] ?? '?'} ~ ${habit['endDate'] ?? '?'}';

                    // 상태 문구 (기간성만 해당)
                    String? statusText;
                    Color? statusColor;
                    if (status == 'notStarted') {
                      statusText = '시작 전';
                      statusColor = Colors.orange;
                    } else if (status == 'ended') {
                      statusText = '기간 종료';
                      statusColor = Colors.grey;
                    }

                    return Card(
                      child: ListTile(
                        leading: Checkbox(
                          value: checked,
                          onChanged: canCheck
                              ? (_) => _toggleCheck(habitId, selectedDateStr)
                              : null, // 체크 불가능하면 null → 비활성화
                        ),
                        title: Text(
                          habit['title']?.toString() ?? '',
                          style: TextStyle(
                            decoration: checked
                                ? TextDecoration.lineThrough
                                : TextDecoration.none,
                            color: !canCheck ? Colors.grey : null,
                          ),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              typeBadge,
                              style: TextStyle(
                                fontSize: 11,
                                color: type == 'longTerm'
                                    ? Colors.blue[700]
                                    : Colors.purple[700],
                              ),
                            ),
                            if (statusText != null)
                              Text(
                                statusText,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: statusColor,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            Text(
                              streak > 0 ? '$streak일 연속 달성 중' : '아직 연속 기록 없음',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ],
                        ),
                        trailing: IconButton(
                          icon: const Icon(Icons.delete),
                          onPressed: () => _deleteHabit(index),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class DiaryScreen extends StatefulWidget {
  const DiaryScreen({
    super.key,
    required this.selectedDate,
    required this.onDateSelected,
  });

  final DateTime selectedDate;
  final ValueChanged<DateTime> onDateSelected;

  @override
  State<DiaryScreen> createState() => _DiaryScreenState();
}

class _DiaryScreenState extends State<DiaryScreen> {
  final TextEditingController _controller = TextEditingController();
  DateTime _focusedDay = DateTime.now();
  bool _saved = true;

  // 달력 마커용 Map
  Map<String, bool> _mHasTodo  = {};
  Map<String, bool> _mAllDone  = {};
  Map<String, bool> _mHasDiary = {};

  String _dateStr(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  String _diaryKey() => 'diary_${_dateStr(widget.selectedDate)}';

  // 오늘 날짜만 편집 가능
  bool get _isEditable =>
      isSameDay(widget.selectedDate, DateUtils.dateOnly(DateTime.now()));

  DateTime _clampedFocused(DateTime date) {
    final today = DateUtils.dateOnly(DateTime.now());
    return date.isAfter(today) ? today : date;
  }

  @override
  void initState() {
    super.initState();
    _focusedDay = _clampedFocused(widget.selectedDate);
    _loadDiary();
    _loadMarkers();
  }

  @override
  void didUpdateWidget(covariant DiaryScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!isSameDay(oldWidget.selectedDate, widget.selectedDate)) {
      setState(() {
        _focusedDay = _clampedFocused(widget.selectedDate);
        _saved = true;
      });
      _loadDiary();
      _loadMarkers();
    }
  }

  Future<void> _loadDiary() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    final content = prefs.getString(_diaryKey()) ?? '';
    setState(() => _controller.text = content);
  }

  Future<void> _saveDiary() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_diaryKey(), _controller.text);
    if (!mounted) return;
    setState(() => _saved = true);
    _loadMarkers(); // 저장 후 마커 즉시 갱신
  }

  Future<void> _loadMarkers() async {
    final maps = await _loadMarkerMaps();
    if (!mounted) return;
    setState(() {
      _mHasTodo  = maps.hasTodo;
      _mAllDone  = maps.allDone;
      _mHasDiary = maps.hasDiary;
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final selectedDateStr = _dateStr(widget.selectedDate);
    final today = DateUtils.dateOnly(DateTime.now());

    return Column(
      children: [
        // ── 달력 (미래 날짜 선택 불가) ────────────────────────
        Card(
          margin: const EdgeInsets.fromLTRB(8, 8, 8, 0),
          child: TableCalendar(
            firstDay: DateTime.utc(2020, 1, 1),
            lastDay: today, // ← 오늘까지만 표시/선택 가능
            focusedDay: _focusedDay,
            selectedDayPredicate: (day) =>
                isSameDay(widget.selectedDate, day),
            calendarStyle: const CalendarStyle(
              todayDecoration: BoxDecoration(
                color: Colors.blue,
                shape: BoxShape.circle,
              ),
              selectedDecoration: BoxDecoration(
                color: Colors.deepOrange,
                shape: BoxShape.circle,
              ),
            ),
            calendarBuilders: CalendarBuilders(
              markerBuilder: (ctx, date, _) =>
                  _buildDayMarker(date, _mHasTodo, _mAllDone, _mHasDiary),
            ),
            onDaySelected: (selectedDay, focusedDay) {
              // 혹시 미래 날짜가 들어와도 무시 (lastDay 설정의 이중 안전장치)
              if (DateUtils.dateOnly(selectedDay).isAfter(today)) return;
              setState(() => _focusedDay = focusedDay);
              widget.onDateSelected(selectedDay);
            },
            onPageChanged: (focusedDay) {
              setState(() => _focusedDay = focusedDay);
            },
          ),
        ),

        // ── 날짜 + 저장 버튼 ──────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Row(
            children: [
              Text(
                '$selectedDateStr 일기',
                style: const TextStyle(
                    fontSize: 15, fontWeight: FontWeight.w600),
              ),
              const Spacer(),
              // 오늘: 저장 버튼 활성 / 과거: 비활성화
              ElevatedButton(
                onPressed: _isEditable ? _saveDiary : null,
                child: Text(
                  _isEditable ? (_saved ? '저장됨' : '저장') : '읽기 전용',
                ),
              ),
            ],
          ),
        ),

        // ── 일기 입력창 ───────────────────────────────────────
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: TextField(
              controller: _controller,
              maxLines: null,
              expands: true,
              textAlignVertical: TextAlignVertical.top,
              readOnly: !_isEditable, // 과거 날짜는 읽기 전용
              decoration: InputDecoration(
                hintText: _isEditable
                    ? '오늘 하루를 기록해보세요...'
                    : '이 날의 기록입니다 (읽기 전용)',
                border: const OutlineInputBorder(),
                contentPadding: const EdgeInsets.all(12),
              ),
              onChanged: (_) {
                if (_isEditable && _saved) {
                  setState(() => _saved = false);
                }
              },
            ),
          ),
        ),
      ],
    );
  }
}
