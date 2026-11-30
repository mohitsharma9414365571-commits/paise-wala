import 'package:material_ui/material_ui.dart';
import '../main.dart' show pwBlue, pwNavy, pwMuted, pwGreen, pwPaleBlue;
import '../services/paise_wala_service.dart';

/// Lists real active activities from the backend for one category
/// (task, survey, game ...). Submissions stay pending until an admin approves.
class ActivityListPage extends StatefulWidget {
  const ActivityListPage({super.key, required this.category, required this.title});

  final String category;
  final String title;

  @override
  State<ActivityListPage> createState() => _ActivityListPageState();
}

class _ActivityListPageState extends State<ActivityListPage> {
  final service = PaiseWalaService.instance;
  List<Map<String, dynamic>> items = [];
  bool loading = true;
  String? error;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final all = await service.getActiveTasks();
      if (!mounted) return;
      setState(() {
        items = all.where((t) => t['category'] == widget.category).toList();
        loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        error = friendlyError(e);
        loading = false;
      });
    }
  }

  Future<void> submit(Map<String, dynamic> task) async {
    final controller = TextEditingController();
    final proof = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(task['title']?.toString() ?? 'Submit'),
        content: TextField(
          controller: controller,
          maxLines: 3,
          decoration: const InputDecoration(
              labelText: 'Proof / reference (username, order id, link...)'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, controller.text.trim()),
              child: const Text('Submit')),
        ],
      ),
    );
    controller.dispose();
    if (proof == null || !mounted) return;
    try {
      await service.submitActivity(task['id'].toString(), proof);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Submitted. Coins are credited only after admin approval.'),
        behavior: SnackBarBehavior.floating,
      ));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(friendlyError(e)),
        behavior: SnackBarBehavior.floating,
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: RefreshIndicator(
        onRefresh: load,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            if (loading)
              const Center(
                  child: Padding(
                      padding: EdgeInsets.all(30),
                      child: CircularProgressIndicator()))
            else if (error != null)
              Card(
                  child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(children: [
                        Text(error!),
                        TextButton(onPressed: load, child: const Text('Retry')),
                      ])))
            else if (items.isEmpty)
              const Card(
                  child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(
                          child: Text('Nothing available right now. Check back soon.'))))
            else
              ...items.map((t) => Card(
                    color: Colors.white,
                    margin: const EdgeInsets.only(bottom: 10),
                    child: ListTile(
                      leading: const CircleAvatar(
                          backgroundColor: pwPaleBlue,
                          child: Icon(Icons.task_alt, color: pwBlue)),
                      title: Text(t['title']?.toString() ?? '',
                          style: const TextStyle(
                              color: pwNavy,
                              fontWeight: FontWeight.w800,
                              fontSize: 13)),
                      subtitle: Text(
                          '${t['description'] ?? ''}\n${t['points']} Game Coins after approval',
                          style: const TextStyle(color: pwMuted, fontSize: 11)),
                      isThreeLine: true,
                      trailing: FilledButton(
                          onPressed: () => submit(t),
                          style: FilledButton.styleFrom(backgroundColor: pwGreen),
                          child: const Text('Submit')),
                    ),
                  )),
          ],
        ),
      ),
    );
  }
}
