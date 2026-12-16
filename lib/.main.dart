import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_tts/flutter_tts.dart';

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

Future<void> initTts() async {
  await tts.setLanguage('en-US');
  await tts.setSpeechRate(0.35); // slow and clear for toddlers
  await tts.setPitch(1.2);
  await tts.setVolume(1.0);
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
            return Padding(
              padding: const EdgeInsets.all(16),
              child: GridView.builder(
                itemCount: cats.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 16,
                  crossAxisSpacing: 16,
                ),
                itemBuilder: (context, i) => _CategoryTile(category: cats[i]),
              ),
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
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: GestureDetector(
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
