import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bismillah_constructions/shared/core/formatters.dart';
import 'package:bismillah_constructions/shared/core/money_input.dart';
import 'package:bismillah_constructions/shared/data/models/project.dart';
import 'package:bismillah_constructions/shared/providers/providers.dart';
import 'package:bismillah_constructions/mobile/features/common/async_view.dart';
import 'package:bismillah_constructions/mobile/features/common/searchable_list.dart';
import 'package:bismillah_constructions/mobile/features/projects/site_snapshot_screen.dart';

class ProjectsScreen extends ConsumerStatefulWidget {
  const ProjectsScreen({super.key});

  @override
  ConsumerState<ProjectsScreen> createState() => _ProjectsScreenState();
}

class _ProjectsScreenState extends ConsumerState<ProjectsScreen> {
  bool _showArchived = false;

  @override
  Widget build(BuildContext context) {
    final projects = _showArchived
        ? ref.watch(archivedProjectsProvider)
        : ref.watch(projectsProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(_showArchived ? 'Archived Projects' : 'Projects'),
        actions: [
          IconButton(
            tooltip: _showArchived ? 'Show active' : 'Show archived',
            icon: Icon(
              _showArchived ? Icons.unarchive : Icons.archive_outlined,
            ),
            onPressed: () => setState(() => _showArchived = !_showArchived),
          ),
        ],
      ),
      floatingActionButton: _showArchived
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _showProjectForm(context, ref),
              icon: const Icon(Icons.add),
              label: const Text('New Project'),
            ),
      body: AsyncView(
        value: projects,
        data: (list) {
          if (list.isEmpty) {
            return _Empty(
              icon: Icons.foundation,
              title: _showArchived ? 'No archived projects' : 'No projects yet',
              hint: _showArchived
                  ? 'Archived projects are kept for legal evidence.'
                  : 'Tap "New Project" to add your first construction site.',
            );
          }
          return SearchableList<Project>(
            items: list.cast<Project>(),
            hintText: 'Search projects…',
            searchOf: (p) => '${p.name} ${p.clientName ?? ''} '
                '${p.siteAddress ?? ''} ${p.projectManager ?? ''}',
            itemBuilder: (_, p) {
              return Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: p.archived
                        ? Colors.brown.shade100
                        : Colors.blue.shade100,
                    child: Icon(
                      p.archived ? Icons.archive : Icons.engineering,
                      color: p.archived
                          ? Colors.brown.shade800
                          : Colors.blue.shade800,
                    ),
                  ),
                  title: Text(
                    p.name,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      decoration: p.archived
                          ? TextDecoration.lineThrough
                          : null,
                    ),
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (p.archived) const Text('ARCHIVED'),
                      if (p.clientName != null)
                        Text(
                          'Client: ${p.clientName}',
                          style: const TextStyle(fontSize: 12),
                        ),
                      if (p.siteAddress != null)
                        Text(
                          p.siteAddress!,
                          style: const TextStyle(fontSize: 12),
                        ),
                      if (p.budget != null)
                        Text(
                          'Budget: ${fmtMoney(p.budget!)}',
                          style: const TextStyle(fontSize: 12),
                        ),
                      if (p.whatsapp != null && p.whatsapp!.isNotEmpty)
                        Text(
                          'WhatsApp: ${p.whatsapp}',
                          style: const TextStyle(fontSize: 12),
                        ),
                    ],
                  ),
                  isThreeLine: p.siteAddress != null || p.budget != null,
                  trailing: Text(
                    fmtDate(p.createdAt),
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  onTap: () => _showProjectActions(context, ref, p),
                ),
              );
            },
          );
        },
      ),
    );
  }

  void _showProjectActions(
      BuildContext context, WidgetRef ref, Project project) {
    if (!context.mounted) return;

  showModalBottomSheet<void>(
      context: context,
      builder: (sheetCtx) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.dashboard_outlined),
              title: const Text('Open snapshot'),
              subtitle: const Text(
                'Budget vs spend, forecast, completion, notes, follow-ups',
              ),
              onTap: () {
                Navigator.pop(sheetCtx);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => SiteSnapshotScreen(project: project),
                  ),
                );
              },
            ),
            if (!project.archived)
              ListTile(
                leading: const Icon(Icons.edit_outlined),
                title: const Text('Edit'),
                onTap: () {
                  Navigator.pop(sheetCtx);
                  _showProjectEditForm(context, ref, project);
                },
              ),
            if (project.archived)
              ListTile(
                leading: const Icon(Icons.unarchive),
                title: const Text('Unarchive'),
                onTap: () async {
                  final repo = await ref.read(entityRepoProvider.future);
                  await repo.unarchiveProject(project.id);
                  bumpLedger(ref);
                  if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                },
              ),
          ],
        ),
      ),
    );
  }
}

void _showProjectForm(BuildContext context, WidgetRef ref) {
  final nameCtrl = TextEditingController();
  final clientCtrl = TextEditingController();
  final siteCtrl = TextEditingController();
  final budgetCtrl = TextEditingController();
  final managerCtrl = TextEditingController();
  final whatsappCtrl = TextEditingController();
  final openingCtrl = TextEditingController();

  if (!context.mounted) return;

  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheetCtx) => Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(sheetCtx).viewInsets.bottom,
        left: 16,
        right: 16,
        top: 16,
      ),
      child: StatefulBuilder(
        builder: (ctx, setSheetState) {
          return SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('New Project', style: Theme.of(ctx).textTheme.titleLarge),
                const SizedBox(height: 16),
                TextField(
                  controller: nameCtrl,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Project name *',
                  ),
                  textCapitalization: TextCapitalization.words,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: clientCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Client name (optional)',
                    helperText:
                        'Free text — there is no separate client/customer entity',
                  ),
                  textCapitalization: TextCapitalization.words,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: siteCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Site address (optional)',
                  ),
                  textCapitalization: TextCapitalization.sentences,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: budgetCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Budget (optional)',
                    prefixText: 'Rs ',
                    helperText: 'Planning figure for budget warnings',
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                    const ThousandsSeparatorInputFormatter(),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: managerCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Project manager (optional)',
                  ),
                  textCapitalization: TextCapitalization.words,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: whatsappCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Client WhatsApp number (optional)',
                    helperText:
                        'Used to send a confirmation on money received from this project',
                    prefixIcon: Icon(Icons.chat_outlined),
                  ),
                  keyboardType: TextInputType.phone,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: openingCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Opening balance (optional, + or -)',
                    hintText: '- if project owes us (receivable), + for surplus (advance)',
                    helperText: 'Negative (-) if project owes us, Positive (+) for surplus advance',
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                    signed: true,
                    decimal: true,
                  ),
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: () async {
                    final name = nameCtrl.text.trim();
                    if (name.isEmpty) return;
                    final budget = double.tryParse(
                      budgetCtrl.text.replaceAll(',', ''),
                    );
                    final repo = await ref.read(entityRepoProvider.future);
                    final created = await repo.createProject(
                      name: name,
                      clientName: clientCtrl.text.trim().isEmpty
                          ? null
                          : clientCtrl.text.trim(),
                      siteAddress: siteCtrl.text.trim().isEmpty
                          ? null
                          : siteCtrl.text.trim(),
                      budget: budget,
                      projectManager: managerCtrl.text.trim().isEmpty
                          ? null
                          : managerCtrl.text.trim(),
                      whatsapp: whatsappCtrl.text.trim().isEmpty
                          ? null
                          : whatsappCtrl.text.trim(),
                    );

                    final openingVal = double.tryParse(
                      openingCtrl.text.replaceAll(',', '').trim(),
                    ) ?? 0;
                    if (openingVal != 0) {
                      final ledger = await ref.read(ledgerRepoProvider.future);
                      await ledger.postProjectOpeningBalance(
                        projectId: created.id,
                        amount: openingVal,
                      );
                    }

                    bumpLedger(ref);
                    if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                  },
                  child: const Text('Create'),
                ),
                const SizedBox(height: 12),
              ],
            ),
          );
        },
      ),
    ),
  );
}

/// Edit-form variant of [_showProjectForm] — prefilled from `existing` and
/// hits [EntityRepository.updateProjectFields] instead of `createProject`.
Future<void> _showProjectEditForm(
  BuildContext context,
  WidgetRef ref,
  Project existing,
) async {
  final ledger = await ref.read(ledgerRepoProvider.future);
  final initialOpening = await ledger.getProjectOpeningBalance(existing.id);

  final nameCtrl = TextEditingController(text: existing.name);
  final clientCtrl = TextEditingController(text: existing.clientName ?? '');
  final siteCtrl = TextEditingController(text: existing.siteAddress ?? '');
  final budgetCtrl = TextEditingController(
    text: moneyInputText(existing.budget),
  );
  final managerCtrl = TextEditingController(
    text: existing.projectManager ?? '',
  );
  final whatsappCtrl = TextEditingController(text: existing.whatsapp ?? '');
  final openingCtrl = TextEditingController(
    text: initialOpening == null || initialOpening == 0
        ? ''
        : moneyInputText(initialOpening),
  );

  if (!context.mounted) return;

  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheetCtx) => Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(sheetCtx).viewInsets.bottom,
        left: 16,
        right: 16,
        top: 16,
      ),
      child: StatefulBuilder(
        builder: (ctx, setSheetState) => SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Edit Project',
                style: Theme.of(sheetCtx).textTheme.titleLarge,
              ),
              const SizedBox(height: 16),
              TextField(
                controller: nameCtrl,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Project name *'),
                textCapitalization: TextCapitalization.words,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: clientCtrl,
                decoration: const InputDecoration(
                  labelText: 'Client name (optional)',
                ),
                textCapitalization: TextCapitalization.words,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: siteCtrl,
                decoration: const InputDecoration(
                  labelText: 'Site address (optional)',
                ),
                textCapitalization: TextCapitalization.sentences,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: budgetCtrl,
                decoration: const InputDecoration(
                  labelText: 'Budget (optional)',
                  prefixText: 'Rs ',
                  helperText: 'Planning figure for budget warnings',
                ),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                  const ThousandsSeparatorInputFormatter(),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: managerCtrl,
                decoration: const InputDecoration(
                  labelText: 'Project manager (optional)',
                ),
                textCapitalization: TextCapitalization.words,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: whatsappCtrl,
                decoration: const InputDecoration(
                  labelText: 'Client WhatsApp number (optional)',
                  helperText:
                      'Used to send a confirmation on money received from this project',
                  prefixIcon: Icon(Icons.chat_outlined),
                ),
                keyboardType: TextInputType.phone,
              ),
                const SizedBox(height: 12),
                TextField(
                  controller: openingCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Opening balance (optional, + or -)',
                    hintText: '- if project owes us (receivable), + for surplus (advance)',
                    helperText: 'Negative (-) if project owes us, Positive (+) for surplus advance',
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                    signed: true,
                    decimal: true,
                  ),
                ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: () async {
                  final name = nameCtrl.text.trim();
                  if (name.isEmpty) return;
                  final budget = double.tryParse(
                    budgetCtrl.text.replaceAll(',', ''),
                  );
                  final repo = await ref.read(entityRepoProvider.future);
                  await repo.updateProjectFields(
                    existing.id,
                    name: name,
                    clientName: clientCtrl.text,
                    siteAddress: siteCtrl.text,
                    budget: budget,
                    projectManager: managerCtrl.text,
                    whatsapp: whatsappCtrl.text,
                  );

                  final openingVal = double.tryParse(
                    openingCtrl.text.replaceAll(',', '').replaceAll(' ', '').trim(),
                  ) ?? 0;
                  if ((initialOpening ?? 0) != openingVal) {
                    final ledger = await ref.read(ledgerRepoProvider.future);
                    await ledger.setProjectOpeningBalance(
                      projectId: existing.id,
                      amount: openingVal,
                    );
                  }

                  bumpLedger(ref);
                  if (sheetCtx.mounted) Navigator.pop(sheetCtx);
                },
                child: const Text('Save'),
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    ),
  );
}

class _Empty extends StatelessWidget {
  const _Empty({required this.icon, required this.title, required this.hint});
  final IconData icon;
  final String title;
  final String hint;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 56, color: Colors.grey),
            const SizedBox(height: 12),
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 6),
            Text(
              hint,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}
