import 'package:image_picker/image_picker.dart';

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sqflite/sqflite.dart';

import 'visits.dart' as data;

const ink = Color(0xff142f33),
    teal = Color(0xff006c60),
    paper = Color(0xfff5f6f1);

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Fieldlog',
      theme: ThemeData(
        scaffoldBackgroundColor: paper,
        colorScheme: ColorScheme.fromSeed(seedColor: teal, primary: teal),
        appBarTheme: const AppBarTheme(
          backgroundColor: paper,
          foregroundColor: ink,
          centerTitle: false,
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(54),
            textStyle: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
      home: const Today(),
    ),
  );
}

class Today extends StatefulWidget {
  const Today({super.key});
  @override
  State<Today> createState() => _TodayState();
}

class _TodayState extends State<Today> {
  data.Visits? store;
  List<data.Row> rows = [];
  bool failing = false, error = false, offline = false;
  late final Timer timer;
  late final AppLifecycleListener lifecycle;
  late final StreamSubscription<List<ConnectivityResult>> network;
  @override
  void initState() {
    super.initState();
    refresh();
    timer = Timer.periodic(const Duration(seconds: 15), (_) => refresh());
    lifecycle = AppLifecycleListener(onResume: refresh);
    network = Connectivity().onConnectivityChanged.listen((_) => refresh());
  }

  @override
  void dispose() {
    timer.cancel();
    lifecycle.dispose();
    network.cancel();
    super.dispose();
  }

  Future<void> load() async {
    final result = await store!.today(DateTime.now());
    if (mounted) {
      setState(() {
        rows = result;
        error = false;
      });
    }
  }

  Future<void> refresh() async {
    try {
      store ??= await data.Visits.open(databaseFactory, 'fieldlog.db');
      await load();
      final status = await Connectivity().checkConnectivity();
      if (!mounted) return;
      setState(() => offline = status.contains(ConnectivityResult.none));
      if (offline) return;
      await store!.sync((visit) async {
        await Future<void>.delayed(const Duration(milliseconds: 350));
        if (failing || offline) throw const SocketException('Unavailable');
        // A unique receipt makes replay safe if the app stops before marking synced.
        await store!.db.insert('receipts', {
          'id': visit['id'],
          'payload': jsonEncode(visit),
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      });
      await load();
    } on Exception {
      if (mounted) setState(() => error = true);
    }
  }

  Future<void> add() async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => LogVisit(store!)),
    );
    if (saved == true && mounted) refresh();
  }

  @override
  Widget build(BuildContext context) {
    final date = MaterialLocalizations.of(context)
        .formatFullDate(DateTime.now());
    final pending = rows.where((v) => v['synced'] == 0).length;
    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.storefront_rounded, color: teal),
            SizedBox(width: 8),
            Text('Fieldlog', style: TextStyle(fontWeight: FontWeight.w800)),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Retry sync',
            onPressed: refresh,
            icon: const Icon(Icons.sync),
          ),
          PopupMenuButton<bool>(
            tooltip: 'Sync demo',
            onSelected: (v) {
              setState(() => failing = v);
              refresh();
            },
            itemBuilder: (_) => [
              CheckedPopupMenuItem(
                value: !failing,
                checked: failing,
                child: const Text('Simulate sync failure'),
              ),
            ],
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: RefreshIndicator(
                onRefresh: refresh,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(20),
                  children: [
                    Text(
                      date,
                      style: const TextStyle(
                        color: teal,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      "Today’s visits",
                      style: TextStyle(
                        fontSize: 34,
                        letterSpacing: -1.3,
                        color: ink,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 18),
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: ink,
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: Row(
                        children: [
                          for (final pair in [
                            ('Logged', rows.length),
                            ('Synced', rows.length - pending),
                            ('Pending', pending),
                          ])
                            Expanded(
                              child: Column(
                                children: [
                                  Text(
                                    '${pair.$2}',
                                    style: TextStyle(
                                      color: pair.$1 == 'Pending' && pending > 0
                                          ? const Color(0xffffcf83)
                                          : Colors.white,
                                      fontSize: 28,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  Text(
                                    pair.$1,
                                    style: const TextStyle(
                                      color: Color(0xffc5ded8),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (error || offline || failing)
                      Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: Text(
                          error
                              ? 'Couldn’t refresh visits. Tap sync to retry.'
                              : failing
                              ? 'Simulated failure · Turn off in the menu to sync.'
                              : 'Offline · Visits will sync when you reconnect.',
                          style: const TextStyle(color: Color(0xff874600)),
                        ),
                      ),
                    const SizedBox(height: 20),
                    if (store == null && !error)
                      const LinearProgressIndicator()
                    else if (rows.isEmpty && !error)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 54),
                        child: Column(
                          children: [
                            CircleAvatar(
                              radius: 34,
                              backgroundColor: Color(0xffd9eee5),
                              child: Icon(
                                Icons.storefront_outlined,
                                size: 34,
                                color: teal,
                              ),
                            ),
                            SizedBox(height: 16),
                            Text(
                              'No visits yet',
                              style: TextStyle(
                                fontSize: 21,
                                fontWeight: FontWeight.bold,
                                color: ink,
                              ),
                            ),
                            SizedBox(height: 6),
                            Text(
                              'Log your first stop, even without signal.',
                              textAlign: TextAlign.center,
                            ),
                          ],
                        ),
                      ),
                    for (final visit in rows) VisitCard(visit),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: FilledButton.icon(
                onPressed: store == null ? null : add,
                icon: const Icon(Icons.add),
                label: const Text('Log visit'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class VisitCard extends StatelessWidget {
  final data.Row visit;
  const VisitCard(this.visit, {super.key});
  @override
  Widget build(BuildContext context) {
    final synced = visit['synced'] == 1;
    final time = TimeOfDay.fromDateTime(
      DateTime.fromMillisecondsSinceEpoch(visit['time'] as int),
    ).format(context);
    final color = synced ? teal : const Color(0xff8b5100);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xffdfe5df)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  visit['shop'] as String,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 19,
                    color: ink,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(time),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 16,
            runSpacing: 6,
            children: [
              Text(
                visit['outcome'] as String,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    synced ? Icons.cloud_done_outlined : Icons.schedule,
                    size: 17,
                    color: color,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    synced ? 'Synced' : 'Pending',
                    style: TextStyle(color: color),
                  ),
                ],
              ),
            ],
          ),
          if (visit['photo'] case final String encoded) ShopPhoto(encoded),
          if (visit['note'] != '')
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(visit['note'] as String),
            ),
        ],
      ),
    );
  }
}

class LogVisit extends StatefulWidget {
  final data.Visits store;
  const LogVisit(this.store, {super.key});
  @override
  State<LogVisit> createState() => _LogVisitState();
}

class _LogVisitState extends State<LogVisit> {
  final shop = TextEditingController(), note = TextEditingController();
  String? outcome, problem;
  bool saving = false, picking = false;
  String? photo;
  Future<void> pick(ImageSource source) async {
    setState(() {
      picking = true;
      problem = null;
    });
    try {
      final file = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 78,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      if (bytes.length > 1048576) {
        setState(() => problem = 'Choose a smaller photo (up to 1 MB).');
        return;
      }
      setState(() => photo = base64Encode(bytes));
    } on Exception {
      if (mounted) {
        setState(
          () => problem =
              'Couldn’t open the photo. Try again or save without it.',
        );
      }
    } finally {
      if (mounted) setState(() => picking = false);
    }
  }

  @override
  void dispose() {
    shop.dispose();
    note.dispose();
    super.dispose();
  }

  Future<void> save() async {
    if (saving) return;
    if (shop.text.trim().isEmpty || outcome == null) {
      setState(() => problem = 'Enter a shop name and choose an outcome.');
      return;
    }
    setState(() => saving = true);
    try {
      await widget.store.save(
        shop.text.trim(),
        outcome!,
        note.text.trim(),
        DateTime.now(),
        photo: photo,
      );
      if (mounted) Navigator.pop(context, true);
    } on Exception {
      if (mounted) {
        setState(() {
          saving = false;
          problem = 'Couldn’t save on this phone. Check storage and retry.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !saving,
    child: Scaffold(
      appBar: AppBar(title: const Text('Log visit')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(22),
          children: [
            TextField(
              controller: shop,
              enabled: !saving,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'Shop name',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 26),
            const Text(
              'Outcome',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final label in [
                  'Order placed',
                  'Follow up',
                  'No order',
                  'Closed',
                ])
                  ChoiceChip(
                    label: Text(label),
                    selected: outcome == label,
                    onSelected: saving
                        ? null
                        : (_) => setState(() => outcome = label),
                  ),
              ],
            ),
            const SizedBox(height: 22),
            TextField(
              controller: note,
              enabled: !saving,
              maxLines: 4,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Note (optional)',
                alignLabelWithHint: true,
                border: OutlineInputBorder(),
              ),
            ),

            const SizedBox(height: 16),
            const Text(
              'Shop front (optional)',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            if (photo != null) ShopPhoto(photo!),
            Wrap(
              children: [
                TextButton.icon(
                  onPressed: saving || picking
                      ? null
                      : () => pick(ImageSource.camera),
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: const Text('Camera'),
                ),
                TextButton.icon(
                  onPressed: saving || picking
                      ? null
                      : () => pick(ImageSource.gallery),
                  icon: const Icon(Icons.photo_library_outlined),
                  label: const Text('Gallery'),
                ),
                if (photo != null)
                  IconButton(
                    tooltip: 'Remove photo',
                    onPressed: saving || picking
                        ? null
                        : () => setState(() => photo = null),
                    icon: const Icon(Icons.delete_outline),
                  ),
              ],
            ),
            if (problem != null)
              Text(
                problem!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: saving || picking ? null : save,
              child: Text(saving ? 'Saving…' : 'Save visit'),
            ),
            const SizedBox(height: 12),
            const Text(
              'Saved on this phone first. Sync happens automatically.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    ),
  );
}

class ShopPhoto extends StatelessWidget {
  final String encoded;
  const ShopPhoto(this.encoded, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Image.memory(
        base64Decode(encoded),
        semanticLabel: 'Shop front',
        width: double.infinity,
        height: 180,
        fit: BoxFit.contain,
        cacheWidth: 720,
        errorBuilder: (_, e, s) => const Text('Photo unavailable'),
      ),
    ),
  );
}
