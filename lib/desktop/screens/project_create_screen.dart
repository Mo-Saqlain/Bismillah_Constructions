import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:bismillah_constructions/shared/core/constants.dart';
import 'package:bismillah_constructions/shared/core/money_input.dart';
import 'package:bismillah_constructions/shared/providers/providers.dart';

/// Dedicated desktop screen for creating a new project with all contract,
/// fee, and opening balance options.
class ProjectCreateScreen extends ConsumerStatefulWidget {
  const ProjectCreateScreen({super.key, this.onSaved});
  final VoidCallback? onSaved;

  @override
  ConsumerState<ProjectCreateScreen> createState() =>
      _ProjectCreateScreenState();
}

class _ProjectCreateScreenState extends ConsumerState<ProjectCreateScreen> {
  final nameCtrl = TextEditingController();
  final clientCtrl = TextEditingController();
  final siteCtrl = TextEditingController();
  final budgetCtrl = TextEditingController();
  final managerCtrl = TextEditingController();
  final whatsappCtrl = TextEditingController();
  final serviceFeeCtrl = TextEditingController();
  final feeAmountCtrl = TextEditingController();
  final openingCtrl = TextEditingController();

  ProjectModel model = ProjectModel.withMaterial;
  ServiceFeeType feeType = ServiceFeeType.percent;
  bool _submitting = false;

  @override
  void dispose() {
    nameCtrl.dispose();
    clientCtrl.dispose();
    siteCtrl.dispose();
    budgetCtrl.dispose();
    managerCtrl.dispose();
    whatsappCtrl.dispose();
    serviceFeeCtrl.dispose();
    feeAmountCtrl.dispose();
    openingCtrl.dispose();
    super.dispose();
  }

  void _reset() {
    nameCtrl.clear();
    clientCtrl.clear();
    siteCtrl.clear();
    budgetCtrl.clear();
    managerCtrl.clear();
    whatsappCtrl.clear();
    serviceFeeCtrl.clear();
    feeAmountCtrl.clear();
    openingCtrl.clear();
    setState(() {
      model = ProjectModel.withMaterial;
      feeType = ServiceFeeType.percent;
      _submitting = false;
    });
  }

  Future<void> _submit() async {
    final name = nameCtrl.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a project name.')),
      );
      return;
    }

    final budget = double.tryParse(budgetCtrl.text.replaceAll(',', ''));
    if (model == ProjectModel.withMaterial && (budget == null || budget <= 0)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'With-Material projects need a contract value (budget) greater than zero.',
          ),
        ),
      );
      return;
    }

    setState(() => _submitting = true);

    try {
      final repo = await ref.read(entityRepoProvider.future);
      final created = await repo.createProject(
        name: name,
        model: model,
        clientName:
            clientCtrl.text.trim().isEmpty ? null : clientCtrl.text.trim(),
        siteAddress: siteCtrl.text.trim().isEmpty ? null : siteCtrl.text.trim(),
        budget: budget,
        projectManager:
            managerCtrl.text.trim().isEmpty ? null : managerCtrl.text.trim(),
        whatsapp:
            whatsappCtrl.text.trim().isEmpty ? null : whatsappCtrl.text.trim(),
        serviceFeePercent:
            model == ProjectModel.labourRate && feeType == ServiceFeeType.percent
                ? double.tryParse(serviceFeeCtrl.text)
                : null,
        serviceFeeType: feeType,
        serviceFeeAmount:
            model == ProjectModel.labourRate && feeType == ServiceFeeType.fixed
                ? double.tryParse(feeAmountCtrl.text.replaceAll(',', ''))
                : null,
      );

      final openingVal = double.tryParse(
            openingCtrl.text.replaceAll(',', '').replaceAll(' ', '').trim(),
          ) ??
          0;
      if (openingVal != 0) {
        final ledger = await ref.read(ledgerRepoProvider.future);
        await ledger.postProjectOpeningBalance(
          projectId: created.id,
          amount: openingVal,
        );
      }

      bumpLedger(ref);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Project "$name" created successfully ✓'),
            backgroundColor: Colors.green,
          ),
        );
      }

      if (widget.onSaved != null) {
        widget.onSaved!();
      } else {
        _reset();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to create project: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Create New Project'),
        actions: [
          IconButton(
            tooltip: 'Clear fields',
            icon: const Icon(Icons.refresh),
            onPressed: _reset,
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: nameCtrl,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Project name *',
                    hintText: 'e.g. Canal Road Plaza',
                    border: OutlineInputBorder(),
                  ),
                  textCapitalization: TextCapitalization.words,
                ),
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Project Model',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                const SizedBox(height: 8),
                SegmentedButton<ProjectModel>(
                  segments: ProjectModel.values
                      .map((m) =>
                          ButtonSegment(value: m, label: Text(m.label)))
                      .toList(),
                  selected: {model},
                  showSelectedIcon: false,
                  onSelectionChanged: (s) =>
                      setState(() => model = s.first),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: clientCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Client name (optional)',
                    border: OutlineInputBorder(),
                    helperText:
                        'Free text — there is no separate client/customer entity',
                  ),
                  textCapitalization: TextCapitalization.words,
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: siteCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Site address (optional)',
                    border: OutlineInputBorder(),
                  ),
                  textCapitalization: TextCapitalization.sentences,
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: budgetCtrl,
                  decoration: InputDecoration(
                    labelText: model == ProjectModel.withMaterial
                        ? 'Contract value (budget) *'
                        : 'Budget (optional)',
                    prefixText: 'Rs ',
                    border: const OutlineInputBorder(),
                    helperText: model == ProjectModel.withMaterial
                        ? 'Required: what the customer has agreed to pay'
                        : 'Optional planning ceiling',
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                    const ThousandsSeparatorInputFormatter(),
                  ],
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: managerCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Project manager (optional)',
                    border: OutlineInputBorder(),
                  ),
                  textCapitalization: TextCapitalization.words,
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: whatsappCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Client WhatsApp number (optional)',
                    border: OutlineInputBorder(),
                    helperText:
                        'Used to send confirmations on money received from this project',
                    prefixIcon: Icon(Icons.chat_outlined),
                  ),
                  keyboardType: TextInputType.phone,
                ),
                if (model == ProjectModel.labourRate) ...[
                  const SizedBox(height: 16),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Service Fee (Labour-Rate)',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                  const SizedBox(height: 8),
                  SegmentedButton<ServiceFeeType>(
                    segments: const [
                      ButtonSegment(
                        value: ServiceFeeType.percent,
                        label: Text('Percentage'),
                        icon: Icon(Icons.percent),
                      ),
                      ButtonSegment(
                        value: ServiceFeeType.fixed,
                        label: Text('Fixed'),
                        icon: Icon(Icons.payments_outlined),
                      ),
                    ],
                    selected: {feeType},
                    onSelectionChanged: (s) =>
                        setState(() => feeType = s.first),
                  ),
                  const SizedBox(height: 16),
                  if (feeType == ServiceFeeType.percent)
                    TextField(
                      controller: serviceFeeCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Service Fee %',
                        suffixText: '%',
                        border: OutlineInputBorder(),
                        helperText: 'Profit = % of total project spend',
                      ),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                      ],
                    )
                  else
                    TextField(
                      controller: feeAmountCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Fixed Service Fee',
                        prefixText: 'Rs ',
                        border: OutlineInputBorder(),
                        helperText:
                            'Flat fee earned regardless of how much is spent',
                      ),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                        const ThousandsSeparatorInputFormatter(),
                      ],
                    ),
                ],
                const SizedBox(height: 16),
                TextField(
                  controller: openingCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Opening balance (optional, + or -)',
                    hintText:
                        '- if project owes us (receivable), + for surplus (advance)',
                    border: OutlineInputBorder(),
                    helperText:
                        'Negative (-) if project owes us, Positive (+) for surplus advance',
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                    signed: true,
                    decimal: true,
                  ),
                ),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: _submitting ? null : _submit,
                  icon: _submitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.check),
                  label: Text(_submitting ? 'Creating...' : 'Create Project'),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

