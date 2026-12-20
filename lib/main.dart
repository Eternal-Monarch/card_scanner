import 'dart:convert';
import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:flutter_tesseract_ocr/flutter_tesseract_ocr.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ---------- themes (5) ----------
class AT {
  final String n; final List<Color> g; final Color a;
  const AT(this.n, this.g, this.a);
}
const themes = [
  AT('Aurora', [Color(0xFF1B1464), Color(0xFF6C3CE0), Color(0xFFB65CFF)], Color(0xFFB388FF)),
  AT('Ocean', [Color(0xFF023E58), Color(0xFF0277BD), Color(0xFF26C6DA)], Color(0xFF80DEEA)),
  AT('Sunset', [Color(0xFF7B1E3A), Color(0xFFE5533D), Color(0xFFFFB347)], Color(0xFFFFCC80)),
  AT('Forest', [Color(0xFF0B3D2E), Color(0xFF1B8A5A), Color(0xFF9BE15D)], Color(0xFFB9F6CA)),
  AT('Midnight', [Color(0xFF000000), Color(0xFF16213E), Color(0xFF0F3460)], Color(0xFFE94560)),
];
final themeI = ValueNotifier<int>(0);
final lang = ValueNotifier<String>('bn');
final hist = ValueNotifier<List<CardData>>([]);

const _s = {
  'title': ['কার্ড স্ক্যানার', 'Card Scanner'],
  'sub': ['ভিজিটিং কার্ড স্ক্যান করে সরাসরি কন্টাক্টে সেভ করুন', 'Scan a visiting card, save it straight to contacts'],
  'cam': ['ক্যামেরা', 'Camera'], 'gal': ['গ্যালারি', 'Gallery'],
  'recent': ['সাম্প্রতিক কার্ড', 'Recent cards'], 'empty': ['এখনো কোনো কার্ড নেই', 'No cards yet'],
  'scanning': ['কার্ড পড়া হচ্ছে...', 'Reading card...'],
  'name': ['নাম', 'Name'], 'jt': ['পদবি', 'Title'], 'co': ['প্রতিষ্ঠান', 'Company'],
  'ph': ['ফোন (প্রতি লাইনে একটি)', 'Phones (one per line)'], 'em': ['ইমেইল (প্রতি লাইনে একটি)', 'Emails (one per line)'],
  'web': ['ওয়েবসাইট', 'Website'], 'ad': ['ঠিকানা', 'Address'],
  'savec': ['কন্টাক্টে সেভ করুন', 'Save to contacts'], 'saveh': ['শুধু হিস্ট্রিতে রাখুন', 'Keep in history only'],
  'saved': ['কন্টাক্টে সেভ হয়েছে ✓', 'Saved to contacts ✓'], 'perm': ['কন্টাক্ট পারমিশন দিন', 'Contacts permission needed'],
  'theme': ['থিম বেছে নিন', 'Choose theme'], 'err': ['স্ক্যান করা যায়নি', 'Scan failed'], 'raw': ['OCR টেক্সট', 'OCR text'],
};
String t(String k) => _s[k]![lang.value == 'bn' ? 0 : 1];

// ---------- model ----------
class CardData {
  String id = DateTime.now().microsecondsSinceEpoch.toString();
  String name = '', title = '', company = '', website = '', address = '', image = '', raw = '';
  List<String> phones = [], emails = [];
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'title': title, 'company': company, 'website': website,
        'address': address, 'image': image, 'raw': raw, 'phones': phones, 'emails': emails};
  static CardData fromJson(Map<String, dynamic> j) => CardData()
    ..id = j['id'] ?? ''..name = j['name'] ?? ''..title = j['title'] ?? ''..company = j['company'] ?? ''
    ..website = j['website'] ?? ''..address = j['address'] ?? ''..image = j['image'] ?? ''..raw = j['raw'] ?? ''
    ..phones = List<String>.from(j['phones'] ?? [])..emails = List<String>.from(j['emails'] ?? []);
}

// ---------- OCR + parsing ----------
Future<String> ocr(String path) async {
  String mk = '', ts = '';
  try {
    final r = TextRecognizer(script: TextRecognitionScript.latin);
    mk = (await r.processImage(InputImage.fromFilePath(path))).text;
    await r.close();
  } catch (_) {}
  try {
    ts = await FlutterTesseractOcr.extractText(path, language: 'ben+eng', args: {'psm': '6', 'preserve_interword_spaces': '1'});
  } catch (_) {}
  final bn = RegExp(r'[\u0980-\u09FF]').allMatches(ts).length >= 4;
  return bn ? ts : (mk.trim().isEmpty ? ts : mk);
}

String enDigits(String s) {
  const b = '০১২৩৪৫৬৭৮৯';
  for (var i = 0; i < 10; i++) { s = s.replaceAll(b[i], '$i'); }
  return s;
}

const _titleK = ['manager', 'officer', 'director', 'proprietor', 'owner', 'ceo', 'cto', 'cfo', 'engineer', 'executive', 'president', 'founder', 'consultant', 'developer', 'incharge', 'প্রোপ্রাইটর', 'ম্যানেজার', 'পরিচালক', 'মালিক'];
const _strongK = ['ltd', 'limited', 'plc', 'inc', 'corp', 'লিমিটেড'];
const _compK = ['bank', 'pharmacy', 'packaging', 'travels', 'tours', 'tech', 'systems', 'group', 'enterprise', 'traders', 'store', 'shop', 'ফার্মেসী', 'ফার্মেসি', 'প্যাকেজিং', 'ট্রাভেলস', 'এন্টারপ্রাইজ', 'ট্রেডার্স', 'স্টোর', 'ব্যাংক'];
const _addrK = ['road', 'street', 'floor', 'tower', 'market', 'avenue', 'square', 'chittagong', 'chattogram', 'dhaka', 'bazar', 'lane', 'ward', 'holding', 'রোড', 'চট্টগ্রাম', 'ঢাকা', 'বাজার', 'লেইন', 'সড়ক', 'তলা', 'বিতান'];

CardData parse(String raw) {
  final d = CardData()..raw = raw;
  final text = enDigits(raw);
  final mailRe = RegExp(r'[\w.+-]+@[\w-]+(?:\.[\w-]+)+');
  d.emails = mailRe.allMatches(text).map((m) => m.group(0)!).toSet().toList();
  final noMail = text.replaceAll(mailRe, ' ');
  final ph = <String>{};
  for (final m in RegExp(r'\+?\d[\d \-().]{8,}\d').allMatches(noMail)) {
    final p = m.group(0)!.replaceAll(RegExp(r'[ \-().]'), '');
    if (p.length >= 10 && p.length <= 15) ph.add(p);
  }
  d.phones = ph.toList();
  d.website = RegExp(r'(?:https?://|www\.)\S+|\b[\w-]+(?:\.[\w-]+)*\.(?:com|net|org|bd|io|co|edu)\b\S*', caseSensitive: false)
          .firstMatch(noMail)?.group(0)?.replaceAll(RegExp(r'[,;]$'), '') ?? '';

  final cand = <String>[], tt = <String>[], cc = <String>[], ad = <String>[];
  for (final l0 in raw.split('\n')) {
    final l = l0.trim();
    if (l.length < 2) continue;
    final lo = enDigits(l).toLowerCase();
    bool has(List<String> k) => k.any(lo.contains);
    if (RegExp(r'@|www\.|https?:|\.com|\.bd\b|\.net').hasMatch(lo)) continue;
    if (RegExp(r'\d[\d \-+]{8,}').hasMatch(lo)) continue;
    final pm = RegExp(r'^প্রো[ঃ:.]*[-–\s]*(.+)$').firstMatch(l);
    if (pm != null) { if (d.name.isEmpty) d.name = pm.group(1)!.trim(); tt.add('প্রোপ্রাইটর'); continue; }
    if (has(_addrK) || RegExp(r'\d{3,}').hasMatch(lo)) { ad.add(l); continue; }
    if (has(_titleK)) { tt.add(l); continue; }
    if (has(_strongK) || has(_compK)) { cc.add(l); continue; }
    cand.add(l);
  }
  if (d.name.isEmpty) {
    for (final c in cand) {
      final w = c.split(RegExp(r'\s+'));
      if (w.length <= 5) { d.name = c.replaceAll(RegExp(r'[,.;]+$'), ''); break; }
    }
  }
  d.title = tt.join(', ');
  cc.sort((a, b) => (_strongK.any(b.toLowerCase().contains) ? 1 : 0) - (_strongK.any(a.toLowerCase().contains) ? 1 : 0));
  d.company = cc.isEmpty ? '' : cc.first.replaceAll(RegExp(r'[,.;]+$'), '');
  d.address = ad.join(', ');
  return d;
}

// ---------- storage ----------
Future<void> persist() async {
  final p = await SharedPreferences.getInstance();
  await p.setInt('theme', themeI.value);
  await p.setString('lang', lang.value);
  await p.setStringList('hist', hist.value.map((e) => jsonEncode(e.toJson())).toList());
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final p = await SharedPreferences.getInstance();
  themeI.value = (p.getInt('theme') ?? 0).clamp(0, 4);
  lang.value = p.getString('lang') ?? 'bn';
  hist.value = (p.getStringList('hist') ?? []).map((e) => CardData.fromJson(jsonDecode(e))).toList();
  runApp(const App());
}

class App extends StatelessWidget {
  const App({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder2(
        builder: (_) => MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: ThemeData(
            brightness: Brightness.dark,
            colorScheme: ColorScheme.fromSeed(seedColor: themes[themeI.value].a, brightness: Brightness.dark),
            useMaterial3: true,
          ),
          home: const Home(),
        ),
      );
}

class ValueListenableBuilder2 extends StatelessWidget {
  final Widget Function(BuildContext) builder;
  const ValueListenableBuilder2({super.key, required this.builder});
  @override
  Widget build(BuildContext c) => ListenableBuilder(listenable: Listenable.merge([themeI, lang]), builder: (c, _) => builder(c));
}

// ---------- glass widgets ----------
class Glass extends StatelessWidget {
  final Widget child; final EdgeInsets p; final double r;
  const Glass({super.key, required this.child, this.p = const EdgeInsets.all(16), this.r = 24});
  @override
  Widget build(BuildContext c) => ClipRRect(
        borderRadius: BorderRadius.circular(r),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Container(
            padding: p,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(r),
              gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight,
                  colors: [Colors.white.withOpacity(.22), Colors.white.withOpacity(.07)]),
              border: Border.all(color: Colors.white.withOpacity(.3)),
            ),
            child: child,
          ),
        ),
      );
}

class Bg extends StatelessWidget {
  final Widget child;
  const Bg({super.key, required this.child});
  Widget blob(Color c, double s) => Container(width: s, height: s, decoration: BoxDecoration(shape: BoxShape.circle, color: c.withOpacity(.35)))
      .animate(onPlay: (a) => a.repeat(reverse: true)).moveY(begin: 0, end: 40, duration: 4.seconds, curve: Curves.easeInOut);
  @override
  Widget build(BuildContext c) => ValueListenableBuilder<int>(
        valueListenable: themeI,
        builder: (_, i, __) {
          final th = themes[i];
          return AnimatedContainer(
            duration: const Duration(milliseconds: 600),
            decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: th.g)),
            child: Stack(fit: StackFit.expand, children: [
              Positioned(top: -80, left: -60, child: blob(th.a, 260)),
              Positioned(bottom: -100, right: -80, child: blob(th.g[2], 300)),
              child,
            ]),
          );
        },
      );
}

class GBtn extends StatelessWidget {
  final IconData icon; final String label; final VoidCallback onTap; final bool filled;
  const GBtn(this.icon, this.label, this.onTap, {super.key, this.filled = false});
  @override
  Widget build(BuildContext c) => InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            color: filled ? themes[themeI.value].a.withOpacity(.9) : Colors.white.withOpacity(.12),
            border: Border.all(color: Colors.white.withOpacity(.35)),
          ),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, color: filled ? Colors.black87 : Colors.white),
            const SizedBox(width: 8),
            Flexible(child: Text(label, style: TextStyle(fontWeight: FontWeight.w700, color: filled ? Colors.black87 : Colors.white))),
          ]),
        ),
      );
}

// ---------- home ----------
class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  bool busy = false;
  final pk = ImagePicker();

  Future<void> scan(ImageSource s) async {
    final x = await pk.pickImage(source: s, imageQuality: 90, maxWidth: 2200);
    if (x == null) return;
    setState(() => busy = true);
    try {
      final raw = await ocr(x.path);
      final c = parse(raw)..image = x.path;
      if (!mounted) return;
      setState(() => busy = false);
      await open(c, true);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${t('err')}: $e')));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> open(CardData c, bool isNew) => Navigator.push(
      context,
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 450),
        pageBuilder: (_, a, __) => FadeTransition(opacity: a, child: SlideTransition(position: Tween(begin: const Offset(0, .08), end: Offset.zero).animate(a), child: Review(c))),
      ));

  void themeSheet() => showModalBottomSheet(
        context: context, backgroundColor: Colors.transparent,
        builder: (_) => Padding(
          padding: const EdgeInsets.all(16),
          child: Glass(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(t('theme'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 16),
              Wrap(spacing: 16, runSpacing: 16, children: [
                for (var i = 0; i < themes.length; i++)
                  GestureDetector(
                    onTap: () { themeI.value = i; persist(); Navigator.pop(context); },
                    child: Column(children: [
                      Container(
                        width: 56, height: 56,
                        decoration: BoxDecoration(shape: BoxShape.circle, gradient: LinearGradient(colors: themes[i].g),
                            border: Border.all(color: Colors.white, width: themeI.value == i ? 3 : 1)),
                      ),
                      const SizedBox(height: 4), Text(themes[i].n, style: const TextStyle(fontSize: 12)),
                    ]),
                  ),
              ]),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Bg(
          child: SafeArea(
            child: Stack(children: [
              Padding(
                padding: const EdgeInsets.all(18),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: Text(t('title'), style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800))),
                    IconButton(icon: const Icon(Icons.translate), onPressed: () { lang.value = lang.value == 'bn' ? 'en' : 'bn'; persist(); }),
                    IconButton(icon: const Icon(Icons.palette_outlined), onPressed: themeSheet),
                  ]).animate().fadeIn().slideY(begin: -.3),
                  const SizedBox(height: 8),
                  Glass(
                    child: Column(children: [
                      const Icon(Icons.document_scanner_rounded, size: 56)
                          .animate(onPlay: (c) => c.repeat(reverse: true)).scale(begin: const Offset(1, 1), end: const Offset(1.12, 1.12), duration: 1.4.seconds),
                      const SizedBox(height: 10),
                      Text(t('sub'), textAlign: TextAlign.center),
                      const SizedBox(height: 16),
                      Row(children: [
                        Expanded(child: GBtn(Icons.photo_camera_rounded, t('cam'), () => scan(ImageSource.camera), filled: true)),
                        const SizedBox(width: 12),
                        Expanded(child: GBtn(Icons.photo_library_rounded, t('gal'), () => scan(ImageSource.gallery))),
                      ]),
                    ]),
                  ).animate().fadeIn(delay: 150.ms).scale(begin: const Offset(.92, .92)),
                  const SizedBox(height: 20),
                  Text(t('recent'), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  Expanded(
                    child: ValueListenableBuilder<List<CardData>>(
                      valueListenable: hist,
                      builder: (_, list, __) => list.isEmpty
                          ? Center(child: Text(t('empty'), style: const TextStyle(color: Colors.white70)))
                          : ListView.builder(
                              itemCount: list.length,
                              itemBuilder: (_, i) {
                                final c = list[i];
                                return Dismissible(
                                  key: ValueKey(c.id),
                                  background: Container(color: Colors.redAccent.withOpacity(.5)),
                                  onDismissed: (_) { hist.value = [...hist.value]..removeWhere((e) => e.id == c.id); persist(); },
                                  child: Padding(
                                    padding: const EdgeInsets.only(bottom: 10),
                                    child: GestureDetector(
                                      onTap: () => open(c, false),
                                      child: Glass(
                                        p: const EdgeInsets.all(12), r: 20,
                                        child: Row(children: [
                                          CircleAvatar(backgroundColor: themes[themeI.value].a, foregroundColor: Colors.black87,
                                              child: Text(c.name.isEmpty ? '?' : c.name.characters.first.toUpperCase())),
                                          const SizedBox(width: 12),
                                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                            Text(c.name.isEmpty ? '—' : c.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                                            Text([c.company, if (c.phones.isNotEmpty) c.phones.first].where((e) => e.isNotEmpty).join(' • '),
                                                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70)),
                                          ])),
                                          const Icon(Icons.chevron_right),
                                        ]),
                                      ),
                                    ),
                                  ).animate().fadeIn(delay: (60 * i).ms).slideX(begin: .2),
                                );
                              },
                            ),
                    ),
                  ),
                ]),
              ),
              if (busy)
                Positioned.fill(
                  child: Container(
                    color: Colors.black54,
                    child: Center(child: Glass(child: Column(mainAxisSize: MainAxisSize.min, children: [
                      const CircularProgressIndicator(), const SizedBox(height: 14), Text(t('scanning')),
                    ]))),
                  ).animate().fadeIn(),
                ),
            ]),
          ),
        ),
      );
}

// ---------- review / edit ----------
class Review extends StatefulWidget {
  final CardData c;
  const Review(this.c, {super.key});
  @override
  State<Review> createState() => _ReviewState();
}

class _ReviewState extends State<Review> {
  late final n = TextEditingController(text: widget.c.name);
  late final ti = TextEditingController(text: widget.c.title);
  late final co = TextEditingController(text: widget.c.company);
  late final ph = TextEditingController(text: widget.c.phones.join('\n'));
  late final em = TextEditingController(text: widget.c.emails.join('\n'));
  late final web = TextEditingController(text: widget.c.website);
  late final ad = TextEditingController(text: widget.c.address);

  List<String> lines(TextEditingController c) => c.text.split('\n').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();

  void keep() {
    final c = widget.c
      ..name = n.text.trim()..title = ti.text.trim()..company = co.text.trim()
      ..phones = lines(ph)..emails = lines(em)..website = web.text.trim()..address = ad.text.trim();
    final l = [...hist.value];
    final i = l.indexWhere((e) => e.id == c.id);
    if (i >= 0) { l[i] = c; } else { l.insert(0, c); }
    hist.value = l;
    persist();
  }

  Future<void> toContacts() async {
    keep();
    final m = ScaffoldMessenger.of(context);
    if (!await FlutterContacts.requestPermission(readonly: false)) { m.showSnackBar(SnackBar(content: Text(t('perm')))); return; }
    final c = widget.c;
    await FlutterContacts.insertContact(Contact(
      name: Name(first: c.name),
      phones: c.phones.map((e) => Phone(e)).toList(),
      emails: c.emails.map((e) => Email(e)).toList(),
      organizations: [if (c.company.isNotEmpty || c.title.isNotEmpty) Organization(company: c.company, title: c.title)],
      websites: [if (c.website.isNotEmpty) Website(c.website)],
      addresses: [if (c.address.isNotEmpty) Address(c.address)],
    ));
    m.showSnackBar(SnackBar(content: Text(t('saved'))));
    if (mounted) Navigator.pop(context);
  }

  Widget f(String k, TextEditingController c, IconData ic, {int lines = 1}) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Glass(
          p: const EdgeInsets.symmetric(horizontal: 14, vertical: 4), r: 18,
          child: TextField(
            controller: c, minLines: 1, maxLines: lines + 2,
            decoration: InputDecoration(border: InputBorder.none, labelText: t(k), icon: Icon(ic)),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final img = widget.c.image;
    final fields = <Widget>[
      if (img.isNotEmpty && File(img).existsSync())
        Padding(padding: const EdgeInsets.only(bottom: 12),
            child: ClipRRect(borderRadius: BorderRadius.circular(20), child: Image.file(File(img), height: 170, fit: BoxFit.cover, width: double.infinity))),
      f('name', n, Icons.person_rounded), f('jt', ti, Icons.badge_rounded), f('co', co, Icons.business_rounded),
      f('ph', ph, Icons.phone_rounded, lines: 2), f('em', em, Icons.email_rounded, lines: 2),
      f('web', web, Icons.language_rounded), f('ad', ad, Icons.location_on_rounded, lines: 2),
      if (widget.c.raw.isNotEmpty)
        Glass(r: 18, p: const EdgeInsets.symmetric(horizontal: 8), child: ExpansionTile(
          title: Text(t('raw')), shape: const Border(), collapsedShape: const Border(),
          children: [Padding(padding: const EdgeInsets.all(8), child: SelectableText(widget.c.raw))],
        )),
      const SizedBox(height: 14),
      GBtn(Icons.person_add_alt_1_rounded, t('savec'), toContacts, filled: true),
      const SizedBox(height: 10),
      GBtn(Icons.history_rounded, t('saveh'), () { keep(); Navigator.pop(context); }),
      const SizedBox(height: 20),
    ];
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(backgroundColor: Colors.transparent, elevation: 0, title: Text(t('title'))),
      body: Bg(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [for (var i = 0; i < fields.length; i++) fields[i].animate().fadeIn(delay: (50 * i).ms).slideY(begin: .15)],
          ),
        ),
      ),
    );
  }
}
