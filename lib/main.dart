import 'dart:io';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart' as p;
import 'package:intl/intl.dart';
import 'package:photo_view/photo_view.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Rasmli Kunlik',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        primaryColor: Colors.teal,
        scaffoldBackgroundColor: const Color(0xFF0D1117),
        cardColor: const Color(0xFF161B22),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF0D1117),
          elevation: 0,
        ),
      ),
      home: const HomeScreen(),
    );
  }
}

class DailyEntry {
  final String date; // yyyy-MM-dd
  final String? imagePath;
  final String? title;
  final String? emoji;

  DailyEntry({
    required this.date,
    this.imagePath,
    this.title,
    this.emoji,
  });

  Map<String, dynamic> toMap() {
    return {
      'date': date,
      'imagePath': imagePath,
      'title': title,
      'emoji': emoji,
    };
  }

  factory DailyEntry.fromMap(Map<String, dynamic> map) {
    return DailyEntry(
      date: map['date'] as String,
      imagePath: map['imagePath'] as String?,
      title: map['title'] as String?,
      emoji: map['emoji'] as String?,
    );
  }
}

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;

  DatabaseHelper._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('daily_journal_v2.db');
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getApplicationDocumentsDirectory();
    final path = p.join(dbPath.path, filePath);

    return await openDatabase(
      path,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE entries (
            date TEXT PRIMARY KEY,
            imagePath TEXT,
            title TEXT,
            emoji TEXT
          )
        ''');
      },
    );
  }

  Future<void> saveEntry(DailyEntry entry) async {
    final db = await database;
    await db.insert(
      'entries',
      entry.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<DailyEntry?> getEntry(String date) async {
    final db = await database;
    final maps = await db.query('entries', where: 'date = ?', whereArgs: [date]);
    return maps.isNotEmpty ? DailyEntry.fromMap(maps.first) : null;
  }

  Future<List<DailyEntry>> getEntriesForYear(int year) async {
    final db = await database;
    final start = '$year-01-01';
    final end = '$year-12-31';
    final maps = await db.query(
      'entries',
      where: 'date BETWEEN ? AND ?',
      whereArgs: [start, end],
    );
    return maps.map((m) => DailyEntry.fromMap(m)).toList();
  }

  Future<int> getFilledDaysCount(int year) async {
    final entries = await getEntriesForYear(year);
    return entries.where((e) => e.imagePath != null || e.title != null || e.emoji != null).length;
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _year = DateTime.now().year;
  int _filledCount = 0;

  @override
  void initState() {
    super.initState();
    _updateStats();
  }

  Future<void> _updateStats() async {
    final count = await DatabaseHelper.instance.getFilledDaysCount(_year);
    if (mounted) {
      setState(() => _filledCount = count);
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final isCurrentYear = _year == now.year;
    final todayStr = DateFormat('yyyy-MM-dd').format(now);

    final firstDay = DateTime(_year, 1, 1);
    final daysInYear = DateTime(_year, 12, 31).difference(firstDay).inDays + 1;

    return Scaffold(
      appBar: AppBar(
        title: Text('Rasmli Kunlik · $_year'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Row(
              children: [
                Text(
                  '$_filledCount / 365',
                  style: const TextStyle(color: Colors.tealAccent, fontSize: 16),
                ),
                const SizedBox(width: 8),
                IconButton(
                  icon: const Icon(Icons.calendar_month),
                  onPressed: _pickYear,
                ),
                IconButton(
                  icon: const Icon(Icons.play_circle_outline),
                  onPressed: _openSlideshow,
                ),
              ],
            ),
          ),
        ],
      ),
      body: GridView.builder(
        padding: const EdgeInsets.all(6),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 7,
          crossAxisSpacing: 6,
          mainAxisSpacing: 6,
          childAspectRatio: 1,
        ),
        itemCount: daysInYear,
        itemBuilder: (context, index) {
          final date = firstDay.add(Duration(days: index));
          final dateStr = DateFormat('yyyy-MM-dd').format(date);
          final isToday = dateStr == todayStr && isCurrentYear;

          return FutureBuilder<DailyEntry?>(
            future: DatabaseHelper.instance.getEntry(dateStr),
            builder: (context, snapshot) {
              final entry = snapshot.data;

              return GestureDetector(
                onTap: () => _openDayEditor(context, dateStr),
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFF161B22),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isToday
                          ? Colors.tealAccent
                          : (entry?.imagePath != null ? Colors.teal : Colors.grey.shade800),
                      width: isToday ? 2.5 : 1,
                    ),
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      if (entry?.imagePath != null)
                        ClipRRect(
                          borderRadius: BorderRadius.circular(9),
                          child: Image.file(
                            File(entry!.imagePath!),
                            fit: BoxFit.cover,
                            width: double.infinity,
                            height: double.infinity,
                            errorBuilder: (_, __, ___) => const Icon(Icons.broken_image),
                          ),
                        ),
                      if (entry?.emoji != null)
                        Positioned(
                          bottom: 4,
                          child: Text(
                            entry!.emoji!,
                            style: const TextStyle(fontSize: 24),
                          ),
                        ),
                      if (entry?.imagePath == null && entry?.emoji == null)
                        Center(
                          child: Text(
                            DateFormat('d').format(date),
                            style: TextStyle(
                              fontSize: 14,
                              color: isToday ? Colors.tealAccent : Colors.grey.shade500,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _pickYear() async {
    final selected = await showDialog<int>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: const Text('Yil tanlash'),
          content: SizedBox(
            width: 200,
            height: 300,
            child: ListView.builder(
              itemCount: 11,
              itemBuilder: (ctx, i) {
                final y = DateTime.now().year - 5 + i;
                return ListTile(
                  title: Text('$y'),
                  trailing: y == _year ? const Icon(Icons.check, color: Colors.teal) : null,
                  onTap: () => Navigator.pop(ctx, y),
                );
              },
            ),
          ),
        );
      },
    );

    if (selected != null && selected != _year) {
      setState(() {
        _year = selected;
        _updateStats();
      });
    }
  }

  void _openDayEditor(BuildContext context, String date) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => DayEditorScreen(date: date)),
    ).then((_) => setState(() => _updateStats()));
  }

  void _openSlideshow() async {
    final entries = await DatabaseHelper.instance.getEntriesForYear(_year);
    final filled = entries.where((e) => e.imagePath != null).toList();
    if (filled.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Hozircha suratli kun yo‘q')),
        );
      }
      return;
    }
    if (mounted) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => SlideshowScreen(entries: filled)),
      );
    }
  }
}

class DayEditorScreen extends StatefulWidget {
  final String date;

  const DayEditorScreen({super.key, required this.date});

  @override
  State<DayEditorScreen> createState() => _DayEditorScreenState();
}

class _DayEditorScreenState extends State<DayEditorScreen> {
  final _picker = ImagePicker();
  File? _image;
  final _titleController = TextEditingController();
  String? _selectedEmoji;
  bool _loading = true;

  final List<String> _emojiSuggestions = [
    '😊', '❤️', '✨', '🌟', '🔥', '🎉', '🌈', '☀️', '🌙', '🍀', '⚡', '🥰', '🤩', '💪', '🧠'
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final entry = await DatabaseHelper.instance.getEntry(widget.date);
    if (entry != null) {
      _titleController.text = entry.title ?? '';
      _image = entry.imagePath != null ? File(entry.imagePath!) : null;
      _selectedEmoji = entry.emoji;
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _pickImage() async {
    try {
      final xFile = await _picker.pickImage(source: ImageSource.gallery);
      if (xFile == null) return;

      final appDir = await getApplicationDocumentsDirectory();
      final fileName = 'day_${widget.date.replaceAll('-', '')}.jpg';
      final newPath = p.join(appDir.path, fileName);

      await File(xFile.path).copy(newPath);

      setState(() => _image = File(newPath));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Rasm yuklashda xato: $e')),
        );
      }
    }
  }

  Future<void> _removeImage() async {
    setState(() => _image = null);
  }

  Future<void> _save() async {
    final title = _titleController.text.trim();
    if (title.isNotEmpty && title.split(RegExp(r'\s+')).length > 3) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sarlavha 1-3 so‘zdan oshmasligi kerak')),
      );
      return;
    }

    final entry = DailyEntry(
      date: widget.date,
      imagePath: _image?.path,
      title: title.isEmpty ? null : title,
      emoji: _selectedEmoji,
    );

    await DatabaseHelper.instance.saveEntry(entry);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final dateObj = DateTime.parse(widget.date);
    final dateFormatted = DateFormat('dd MMMM yyyy, EEEE').format(dateObj);

    return Scaffold(
      appBar: AppBar(
        title: Text(dateFormatted),
        actions: [
          if (_image != null)
            IconButton(
              icon: const Icon(Icons.delete_outline),
              onPressed: _removeImage,
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
        children: [
          Expanded(
            child: GestureDetector(
              onTap: _pickImage,
              child: _image != null
                  ? PhotoView(
                imageProvider: FileImage(_image!),
                minScale: PhotoViewComputedScale.contained,
                maxScale: PhotoViewComputedScale.covered * 4,
                backgroundDecoration: const BoxDecoration(color: Color(0xFF0D1117)),
              )
                  : Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: const [
                    Icon(Icons.add_a_photo, size: 80, color: Colors.teal),
                    SizedBox(height: 16),
                    Text('Rasm qo‘shish uchun bosing', style: TextStyle(fontSize: 18)),
                  ],
                ),
              ),
            ),
          ),

          // Emoji tanlash
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _emojiSuggestions.map((emoji) {
                  final selected = emoji == _selectedEmoji;
                  return GestureDetector(
                    onTap: () {
                      setState(() {
                        _selectedEmoji = selected ? null : emoji;
                      });
                    },
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 6),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: selected ? Colors.teal.withOpacity(0.3) : null,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(emoji, style: const TextStyle(fontSize: 32)),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),

          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: TextField(
              controller: _titleController,
              decoration: InputDecoration(
                labelText: 'Sarlavha (1-3 so‘z)',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                filled: true,
                fillColor: const Color(0xFF1F2937),
              ),
              maxLength: 60,
            ),
          ),

          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    icon: const Icon(Icons.save),
                    label: const Text('Saqlash'),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: _save,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class SlideshowScreen extends StatefulWidget {
  final List<DailyEntry> entries;

  const SlideshowScreen({super.key, required this.entries});

  @override
  State<SlideshowScreen> createState() => _SlideshowScreenState();
}

class _SlideshowScreenState extends State<SlideshowScreen> {
  int _index = 0;
  Timer? _timer;
  bool _isPlaying = true;

  @override
  void initState() {
    super.initState();
    _startTimer();
  }

  void _startTimer() {
    _timer?.cancel();
    if (_isPlaying) {
      _timer = Timer.periodic(const Duration(seconds: 4), (_) {
        if (mounted) {
          setState(() {
            _index = (_index + 1) % widget.entries.length;
          });
        }
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final entry = widget.entries[_index];
    final date = DateFormat('dd.MM.yyyy').format(DateTime.parse(entry.date));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Kunlik Film'),
        actions: [
          IconButton(
            icon: Icon(_isPlaying ? Icons.pause_circle : Icons.play_circle),
            onPressed: () {
              setState(() {
                _isPlaying = !_isPlaying;
                _startTimer();
              });
            },
          ),
          IconButton(
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.pop(context),
          ),
        ],
      ),
      body: Stack(
        children: [
          Center(
            child: entry.imagePath != null && File(entry.imagePath!).existsSync()
                ? Image.file(
              File(entry.imagePath!),
              fit: BoxFit.contain,
            )
                : const Center(child: Text('Rasm yo‘q', style: TextStyle(fontSize: 24))),
          ),

          // Kontrol tugmalari
          Positioned(
            bottom: 80,
            left: 0,
            right: 0,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  iconSize: 40,
                  icon: const Icon(Icons.arrow_back_ios_new_rounded),
                  onPressed: () {
                    setState(() {
                      _index = (_index - 1 + widget.entries.length) % widget.entries.length;
                    });
                  },
                ),
                const SizedBox(width: 40),
                IconButton(
                  iconSize: 40,
                  icon: const Icon(Icons.arrow_forward_ios_rounded),
                  onPressed: () {
                    setState(() {
                      _index = (_index + 1) % widget.entries.length;
                    });
                  },
                ),
              ],
            ),
          ),

          // Matn qismi
          Positioned(
            bottom: 20,
            left: 0,
            right: 0,
            child: Container(
              padding: const EdgeInsets.all(16),
              color: Colors.black.withOpacity(0.6),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (entry.emoji != null)
                    Text(entry.emoji!, style: const TextStyle(fontSize: 40)),
                  const SizedBox(height: 8),
                  Text(
                    entry.title ?? '—',
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w600),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  Text(date, style: const TextStyle(color: Colors.grey)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}