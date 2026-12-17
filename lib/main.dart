import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ---------------------------------------------------------------------------
// Models
// ---------------------------------------------------------------------------

class CardItem {
  final String word;
  final String fa;
  final String emoji;
  const CardItem(this.word, this.fa, this.emoji);
}

class Category {
  final String name;
  final String fa;
  final String emoji;
  final Color color;
  final List<CardItem> cards;
  const Category(this.name, this.fa, this.emoji, this.color, this.cards);
}

Future<List<Category>> loadCategories() async {
  final raw = await rootBundle.loadString('assets/cards.json');
  final data = jsonDecode(raw) as List<dynamic>;
  return data.map((c) {
    final cards = (c['cards'] as List<dynamic>)
        .map((x) => CardItem(x['word'], x['fa'], x['emoji']))
        .toList();
    return Category(
      c['name'],
      c['fa'],
      c['emoji'],
      Color(int.parse('FF${c['color']}', radix: 16)),
      cards,
    );
  }).toList();
}

// ---------------------------------------------------------------------------
// Speech
// ---------------------------------------------------------------------------

final FlutterTts tts = FlutterTts();

// Chosen voice ({'name': ..., 'locale': ...}); null means the phone's default.
Map<String, String>? selectedVoice;
double speechRate = 0.35; // slow and clear for toddlers

Future<void> initTts() async {
  final prefs = await SharedPreferences.getInstance();
  speechRate = prefs.getDouble('rate') ?? 0.35;
  final name = prefs.getString('voice_name');
  final locale = prefs.getString('voice_locale');
  if (name != null && locale != null) {
    selectedVoice = {'name': name, 'locale': locale};
  }
  await applyTts();
}

Future<void> applyTts() async {
  if (selectedVoice != null) {
    await tts.setVoice(selectedVoice!);
  } else {
    await tts.setLanguage('en-US');
  }
  await tts.setSpeechRate(speechRate);
  await tts.setPitch(1.2);
  await tts.setVolume(1.0);
}

Future<void> saveVoiceSettings() async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setDouble('rate', speechRate);
  if (selectedVoice != null) {
    await prefs.setString('voice_name', selectedVoice!['name']!);
    await prefs.setString('voice_locale', selectedVoice!['locale']!);
  } else {
    await prefs.remove('voice_name');
    await prefs.remove('voice_locale');
  }
}

Future<void> speak(String text) async {
  await tts.stop();
  await tts.speak(text);
}

// ---------------------------------------------------------------------------
// App
// ---------------------------------------------------------------------------

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  runApp(const ToddlerApp());
}

class ToddlerApp extends StatelessWidget {
  const ToddlerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Little Words',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorSchemeSeed: Colors.orange,
        scaffoldBackgroundColor: const Color(0xFFFFF8E1),
      ),
      home: const HomePage(),
    );
  }
}

// ---------------------------------------------------------------------------
// Home: category grid
// ---------------------------------------------------------------------------

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late final Future<List<Category>> _future;

  @override
  void initState() {
    super.initState();
    initTts();
    _future = loadCategories();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: FutureBuilder<List<Category>>(
          future: _future,
          builder: (context, snap) {
            if (!snap.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final cats = snap.data!;
            return Column(
              children: [
                // Settings need a long press, so toddlers can't open them.
                Align(
                  alignment: Alignment.centerRight,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(8, 8, 16, 0),
                    child: GestureDetector(
                      onLongPress: () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => const VoiceSettingsPage(),
                        ),
                      ),
                      child: Tooltip(
                        message: 'Hold for settings',
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Colors.orange.withOpacity(0.2),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.settings, size: 28),
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: GridView.builder(
                      itemCount: cats.length,
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        mainAxisSpacing: 16,
                        crossAxisSpacing: 16,
                      ),
                      itemBuilder: (context, i) =>
                          _CategoryTile(category: cats[i]),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _CategoryTile extends StatelessWidget {
  final Category category;
  const _CategoryTile({required this.category});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        speak(category.name);
        Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => CategoryPage(category: category)),
        );
      },
      child: Container(
        decoration: BoxDecoration(
          color: category.color,
          borderRadius: BorderRadius.circular(32),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(category.emoji, style: const TextStyle(fontSize: 72)),
            const SizedBox(height: 8),
            Text(
              category.name,
              style: const TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Category: swipeable cards
// ---------------------------------------------------------------------------

class CategoryPage extends StatefulWidget {
  final Category category;
  const CategoryPage({super.key, required this.category});

  @override
  State<CategoryPage> createState() => _CategoryPageState();
}

class _CategoryPageState extends State<CategoryPage> {
  final PageController _controller = PageController();
  int _index = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      speak(widget.category.cards[0].word);
    });
  }

  @override
  void dispose() {
    tts.stop();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cat = widget.category;
    return Scaffold(
      backgroundColor: cat.color.withOpacity(0.15),
      body: SafeArea(
        child: Column(
          children: [
            // Back button needs a long press, so toddlers don't leave by accident.
            Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                children: [
                  GestureDetector(
                    onLongPress: () => Navigator.of(context).pop(),
                    child: Tooltip(
                      message: 'Hold to go back',
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: cat.color.withOpacity(0.3),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.home_rounded, size: 32),
                      ),
                    ),
                  ),
                  const Spacer(),
                  // Letter game: a plain tap is fine, it is made for the child.
                  GestureDetector(
                    onTap: () {
                      tts.stop();
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => SpellGamePage(category: cat),
                        ),
                      );
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: cat.color,
                        borderRadius: BorderRadius.circular(30),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.extension_rounded,
                              color: Colors.white, size: 28),
                          SizedBox(width: 8),
                          Text(
                            'ABC',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 24,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: PageView.builder(
                controller: _controller,
                itemCount: cat.cards.length,
                onPageChanged: (i) {
                  setState(() => _index = i);
                  speak(cat.cards[i].word);
                },
                itemBuilder: (context, i) =>
                    _WordCard(item: cat.cards[i], color: cat.color),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(cat.cards.length, (i) {
                  final active = i == _index;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: active ? 20 : 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: active ? cat.color : cat.color.withOpacity(0.3),
                      borderRadius: BorderRadius.circular(5),
                    ),
                  );
                }),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WordCard extends StatefulWidget {
  final CardItem item;
  final Color color;
  const _WordCard({required this.item, required this.color});

  @override
  State<_WordCard> createState() => _WordCardState();
}

class _WordCardState extends State<_WordCard> {
  double _scale = 1.0;

  Future<void> _onTap() async {
    speak(widget.item.word);
    setState(() => _scale = 1.12);
    await Future.delayed(const Duration(milliseconds: 180));
    if (mounted) setState(() => _scale = 1.0);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(40),
          boxShadow: [
            BoxShadow(
              color: widget.color.withOpacity(0.35),
              blurRadius: 24,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedScale(
              scale: _scale,
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutBack,
              child: Text(
                widget.item.emoji,
                style: const TextStyle(fontSize: 150),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              widget.item.word,
              style: TextStyle(
                fontSize: 52,
                fontWeight: FontWeight.w800,
                color: widget.color,
              ),
            ),
            const SizedBox(height: 12),
            // Persian label for parents: small and faded.
            Text(
              widget.item.fa,
              textDirection: TextDirection.rtl,
              style: TextStyle(
                fontSize: 18,
                color: Colors.black.withOpacity(0.35),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Voice settings (opened with a long press on the gear icon)
// ---------------------------------------------------------------------------

class VoiceSettingsPage extends StatefulWidget {
  const VoiceSettingsPage({super.key});

  @override
  State<VoiceSettingsPage> createState() => _VoiceSettingsPageState();
}

class _VoiceSettingsPageState extends State<VoiceSettingsPage> {
  List<Map<String, String>> _voices = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadVoices();
  }

  Future<void> _loadVoices() async {
    List<Map<String, String>> list = [];
    try {
      final raw = await tts.getVoices;
      if (raw is List) {
        for (final v in raw) {
          if (v is Map) {
            final m = v.map((k, val) => MapEntry(k.toString(), val.toString()));
            final locale = (m['locale'] ?? '').toLowerCase().replaceAll('_', '-');
            if (locale.startsWith('en')) list.add(m);
          }
        }
      }
      list.sort((a, b) {
        final c = (a['locale'] ?? '').compareTo(b['locale'] ?? '');
        return c != 0 ? c : (a['name'] ?? '').compareTo(b['name'] ?? '');
      });
    } catch (_) {
      // Leave the list empty; the page shows a message.
    }
    if (mounted) {
      setState(() {
        _voices = list;
        _loading = false;
      });
    }
  }

  bool _isSelected(Map<String, String>? v) {
    if (v == null) return selectedVoice == null;
    return selectedVoice != null && selectedVoice!['name'] == v['name'];
  }

  Future<void> _choose(Map<String, String>? v) async {
    setState(() {
      selectedVoice = v == null
          ? null
          : {'name': v['name'] ?? '', 'locale': v['locale'] ?? 'en-US'};
    });
    await applyTts();
    await saveVoiceSettings();
    speak('Hello! Apple. Banana.');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Voice settings')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  child: Text(
                    'Speed: ${speechRate.toStringAsFixed(2)}',
                    style: const TextStyle(fontSize: 16),
                  ),
                ),
                Slider(
                  value: speechRate,
                  min: 0.2,
                  max: 0.6,
                  divisions: 8,
                  label: speechRate.toStringAsFixed(2),
                  onChanged: (x) => setState(() => speechRate = x),
                  onChangeEnd: (_) async {
                    await applyTts();
                    await saveVoiceSettings();
                    speak('Hello! Apple. Banana.');
                  },
                ),
                const Divider(),
                ListTile(
                  title: const Text('Phone default voice'),
                  trailing: _isSelected(null)
                      ? const Icon(Icons.check_circle, color: Colors.green)
                      : null,
                  onTap: () => _choose(null),
                ),
                if (_voices.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      'No English voices found. Install one in '
                      'Settings > System > Languages > Text-to-speech output.',
                    ),
                  ),
                for (int i = 0; i < _voices.length; i++)
                  ListTile(
                    title: Text(
                      'Voice ${i + 1} (${_voices[i]['locale'] ?? ''})',
                    ),
                    subtitle: Text(
                      _voices[i]['name'] ?? '',
                      style: const TextStyle(fontSize: 12),
                    ),
                    trailing: _isSelected(_voices[i])
                        ? const Icon(Icons.check_circle, color: Colors.green)
                        : null,
                    onTap: () => _choose(_voices[i]),
                  ),
              ],
            ),
    );
  }
}

// ---------------------------------------------------------------------------
// Spelling game: drag the letters into the word
// ---------------------------------------------------------------------------

const double _tileSize = 76;

const List<Color> _tilePalette = [
  Color(0xFFEF5350),
  Color(0xFF42A5F5),
  Color(0xFF66BB6A),
  Color(0xFFFFA726),
  Color(0xFFAB47BC),
  Color(0xFF26C6DA),
];

class _Tile {
  final int id; // original position of the letter in the word
  final String ch; // upper-case letter
  bool placed = false;
  _Tile(this.id, this.ch);
}

class _Particle {
  final double x, delay, speed, size, rot, phase;
  final Color color;
  const _Particle({
    required this.x,
    required this.delay,
    required this.speed,
    required this.size,
    required this.rot,
    required this.phase,
    required this.color,
  });
}

class SpellGamePage extends StatefulWidget {
  final Category category;
  const SpellGamePage({super.key, required this.category});

  @override
  State<SpellGamePage> createState() => _SpellGamePageState();
}

class _SpellGamePageState extends State<SpellGamePage>
    with SingleTickerProviderStateMixin {
  late final List<CardItem> _items;
  late final AnimationController _confetti;
  final Random _rng = Random();

  int _wordIndex = 0;
  List<_Tile> _tiles = [];
  List<int?> _slots = [];
  List<_Particle> _particles = [];
  bool _done = false;

  String get _word => _items[_wordIndex].word;

  @override
  void initState() {
    super.initState();
    // Short words only: 5 letters or fewer.
    _items = widget.category.cards
        .where((c) => c.word.length <= 5 && RegExp(r'^[A-Za-z]+$').hasMatch(c.word))
        .toList();
    _confetti = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    );
    _confetti.addStatusListener((s) {
      if (s == AnimationStatus.completed) _nextWord();
    });
    _startWord();
  }

  @override
  void dispose() {
    tts.stop();
    _confetti.dispose();
    super.dispose();
  }

  void _startWord() {
    if (_items.isEmpty) return;
    final letters = _word.toUpperCase().split('');
    List<_Tile> tiles;
    int tries = 0;
    do {
      tiles = [for (int i = 0; i < letters.length; i++) _Tile(i, letters[i])];
      tiles.shuffle(_rng);
      tries++;
    } while (letters.length > 1 &&
        tries < 10 &&
        List.generate(tiles.length, (i) => tiles[i].id == i).every((x) => x));
    _tiles = tiles;
    _slots = List<int?>.filled(letters.length, null);
    _done = false;
    WidgetsBinding.instance.addPostFrameCallback((_) => speak(_word));
  }

  void _nextWord() {
    if (!mounted) return;
    setState(() {
      _wordIndex = (_wordIndex + 1) % _items.length;
      _startWord();
    });
  }

  _Tile _tileById(int id) => _tiles.firstWhere((t) => t.id == id);

  bool _canAccept(int slot, int tileId) {
    if (_done || _slots[slot] != null) return false;
    return _tileById(tileId).ch == _word[slot].toUpperCase();
  }

  void _onDrop(int slot, int tileId) {
    HapticFeedback.lightImpact();
    setState(() {
      _slots[slot] = tileId;
      _tileById(tileId).placed = true;
    });
    if (_slots.every((s) => s != null)) _celebrate();
  }

  void _celebrate() {
    setState(() {
      _done = true;
      _particles = List.generate(
        80,
        (_) => _Particle(
          x: _rng.nextDouble(),
          delay: _rng.nextDouble() * 0.35,
          speed: 0.7 + _rng.nextDouble() * 0.6,
          size: 8 + _rng.nextDouble() * 10,
          rot: _rng.nextDouble() * 6,
          phase: _rng.nextDouble() * 6,
          color: _tilePalette[_rng.nextInt(_tilePalette.length)],
        ),
      );
    });
    HapticFeedback.mediumImpact();
    speak('$_word! Great job!');
    _confetti.forward(from: 0);
  }

  Widget _letterBox(String ch, Color color) {
    return Container(
      width: _tileSize,
      height: _tileSize,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: color.withOpacity(0.4),
            blurRadius: 10,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Text(
        ch,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 44,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }

  Widget _buildSlot(int i, double slotSize, Color color) {
    return DragTarget<int>(
      onWillAcceptWithDetails: (d) => _canAccept(i, d.data),
      onAcceptWithDetails: (d) => _onDrop(i, d.data),
      builder: (context, candidate, rejected) {
        final filled = _slots[i] != null;
        final hover = candidate.isNotEmpty;
        final letter = _word[i].toUpperCase();
        return AnimatedScale(
          scale: hover ? 1.15 : 1.0,
          duration: const Duration(milliseconds: 150),
          child: Container(
            width: slotSize,
            height: slotSize + 10,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: filled ? color : Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: color, width: hover ? 5 : 3),
            ),
            child: filled
                ? _PopIn(
                    child: Text(
                      letter,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: slotSize * 0.6,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  )
                : Text(
                    letter, // faint hint of the letter that belongs here
                    style: TextStyle(
                      color: color.withOpacity(0.18),
                      fontSize: slotSize * 0.6,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
          ),
        );
      },
    );
  }

  Widget _buildTile(_Tile t) {
    final color = _tilePalette[t.id % _tilePalette.length];
    final box = _letterBox(t.ch, color);
    if (t.placed) {
      return const SizedBox(width: _tileSize, height: _tileSize);
    }
    return Padding(
      padding: EdgeInsets.only(top: ((t.id * 17) % 5) * 8.0),
      child: Draggable<int>(
        data: t.id,
        maxSimultaneousDrags: 1,
        dragAnchorStrategy: (draggable, context, position) =>
            const Offset(_tileSize / 2, _tileSize / 2),
        onDragStarted: () {
          HapticFeedback.selectionClick();
          speak(t.ch); // says the letter
        },
        feedback: Material(
          color: Colors.transparent,
          child: _LiftedTile(child: box),
        ),
        childWhenDragging: Opacity(opacity: 0.2, child: box),
        child: box,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cat = widget.category;
    if (_items.isEmpty) {
      return const Scaffold(body: Center(child: Text('No short words here.')));
    }
    final n = _word.length;
    final width = MediaQuery.of(context).size.width;
    final slotSize = min(_tileSize, (width - 48 - 10.0 * (n - 1)) / n);

    return Scaffold(
      backgroundColor: cat.color.withOpacity(0.15),
      body: SafeArea(
        child: Stack(
          children: [
            Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Row(
                    children: [
                      GestureDetector(
                        onLongPress: () => Navigator.of(context).pop(),
                        child: Tooltip(
                          message: 'Hold to go back',
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: cat.color.withOpacity(0.3),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.home_rounded, size: 32),
                          ),
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '${_wordIndex + 1} / ${_items.length}',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: cat.color,
                        ),
                      ),
                      const SizedBox(width: 12),
                    ],
                  ),
                ),
                Expanded(
                  flex: 3,
                  child: Center(
                    child: GestureDetector(
                      onTap: () => speak(_word),
                      child: TweenAnimationBuilder<double>(
                        key: ValueKey('$_wordIndex-$_done'),
                        tween: Tween(begin: _done ? 0.6 : 1.0, end: 1.0),
                        duration: const Duration(milliseconds: 800),
                        curve: Curves.elasticOut,
                        builder: (context, v, child) =>
                            Transform.scale(scale: v, child: child),
                        child: Text(
                          _items[_wordIndex].emoji,
                          style: const TextStyle(fontSize: 130),
                        ),
                      ),
                    ),
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (int i = 0; i < n; i++)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 5),
                        child: _buildSlot(i, slotSize, cat.color),
                      ),
                  ],
                ),
                const SizedBox(height: 24),
                Expanded(
                  flex: 3,
                  child: Center(
                    child: Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 16,
                      runSpacing: 16,
                      children: [for (final t in _tiles) _buildTile(t)],
                    ),
                  ),
                ),
              ],
            ),
            if (_done) ...[
              Positioned.fill(
                child: IgnorePointer(
                  child: AnimatedBuilder(
                    animation: _confetti,
                    builder: (context, _) => CustomPaint(
                      painter: _ConfettiPainter(_particles, _confetti.value),
                    ),
                  ),
                ),
              ),
              Align(
                alignment: const Alignment(0, -0.05),
                child: IgnorePointer(
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0.0, end: 1.0),
                    duration: const Duration(milliseconds: 900),
                    curve: Curves.elasticOut,
                    builder: (context, v, child) =>
                        Transform.scale(scale: v, child: child),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('⭐🎉⭐', style: TextStyle(fontSize: 56)),
                        Text(
                          'Great job!',
                          style: TextStyle(
                            fontSize: 48,
                            fontWeight: FontWeight.w900,
                            color: cat.color,
                            shadows: const [
                              Shadow(
                                color: Colors.white,
                                blurRadius: 12,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Letter that is being dragged: it pops up bigger and wobbles.
class _LiftedTile extends StatelessWidget {
  final Widget child;
  const _LiftedTile({required this.child});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeOut,
      builder: (context, v, child) {
        final scale = 1.0 + 0.5 * Curves.elasticOut.transform(v);
        final angle = sin(v * pi) * 0.25;
        return Transform.rotate(
          angle: angle,
          child: Transform.scale(scale: scale, child: child),
        );
      },
      child: child,
    );
  }
}

/// Letter that just locked into its slot: it pops in with a bounce.
class _PopIn extends StatelessWidget {
  final Widget child;
  const _PopIn({required this.child});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.3, end: 1.0),
      duration: const Duration(milliseconds: 500),
      curve: Curves.elasticOut,
      builder: (context, v, child) => Transform.scale(scale: v, child: child),
      child: child,
    );
  }
}

class _ConfettiPainter extends CustomPainter {
  final List<_Particle> particles;
  final double progress;
  _ConfettiPainter(this.particles, this.progress);

  @override
  void paint(Canvas canvas, Size size) {
    final double fade =
        progress > 0.8 ? (1.0 - (progress - 0.8) / 0.2) : 1.0;
    for (final p in particles) {
      final double t =
          ((progress - p.delay) / (1 - p.delay)).clamp(0.0, 1.0).toDouble();
      if (t <= 0) continue;
      final double dx = (p.x + sin(t * 6 + p.phase) * 0.04) * size.width;
      final double dy = (-0.1 + t * 1.2 * p.speed) * size.height;
      canvas.save();
      canvas.translate(dx, dy);
      canvas.rotate(p.rot + t * 8);
      final paint = Paint()
        ..color = p.color.withOpacity(fade.clamp(0.0, 1.0).toDouble());
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset.zero,
            width: p.size,
            height: p.size * 0.6,
          ),
          const Radius.circular(2),
        ),
        paint,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _ConfettiPainter oldDelegate) => true;
}
