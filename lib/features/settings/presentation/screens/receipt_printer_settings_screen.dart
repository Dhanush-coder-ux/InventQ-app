import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/widgets/app_badge.dart';
import '../../../../core/widgets/app_bottom_sheet.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_card.dart';
import '../../data/models/settings_model.dart';
import '../../data/providers/settings_providers.dart';

class ReceiptPrinterSettingsScreen extends ConsumerStatefulWidget {
  const ReceiptPrinterSettingsScreen({super.key});

  @override
  ConsumerState<ReceiptPrinterSettingsScreen> createState() =>
      _ReceiptPrinterSettingsScreenState();
}

class _ReceiptPrinterSettingsScreenState
    extends ConsumerState<ReceiptPrinterSettingsScreen> {
  int _selectedTab = 0; // 0: Printers, 1: Receipt & Invoice

  Future<void> _openAddPrinterSheet() async {
    final nameCtrl = TextEditingController();
    final addrCtrl = TextEditingController(text: '192.168.1.55');
    var conn = PrinterConnectionType.bluetooth;
    var role = PrinterRole.receipt;
    var paper = PaperWidth.mm80;
    var isDefault = false;
    final formKey = GlobalKey<FormState>();

    await AppBottomSheet.show(
      context: context,
      title: 'Add Thermal / Label Printer',
      child: StatefulBuilder(
        builder: (ctx, setSheetState) {
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            child: Form(
              key: formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Printer Name *',
                      hintText: 'e.g. Billing Counter 80mm',
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text('Connection Type', style: AppTypography.label),
                  const SizedBox(height: AppSpacing.xs),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: PrinterConnectionType.values.map((c) {
                      return ChoiceChip(
                        avatar: Icon(c.icon, size: 14),
                        label: Text(c.label),
                        selected: conn == c,
                        onSelected: (_) => setSheetState(() => conn = c),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextFormField(
                    controller: addrCtrl,
                    decoration: InputDecoration(
                      labelText: conn == PrinterConnectionType.network
                          ? 'Printer IP Address *'
                          : 'Device / Port Identifier',
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text('Printer Role', style: AppTypography.label),
                  const SizedBox(height: AppSpacing.xs),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: PrinterRole.values.map((r) {
                      return ChoiceChip(
                        label: Text(r.label),
                        selected: role == r,
                        onSelected: (_) => setSheetState(() => role = r),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text('Paper Size', style: AppTypography.label),
                  const SizedBox(height: AppSpacing.xs),
                  Wrap(
                    spacing: 8,
                    children: PaperWidth.values.map((w) {
                      return ChoiceChip(
                        label: Text(w.label),
                        selected: paper == w,
                        onSelected: (_) => setSheetState(() => paper = w),
                      );
                    }).toList(),
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    value: isDefault,
                    activeTrackColor: AppColors.primary,
                    title: Text('Set as default billing printer', style: AppTypography.bodyMedium),
                    onChanged: (v) => setSheetState(() => isDefault = v),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  AppButton(
                    text: 'Save Printer',
                    isFullWidth: true,
                    onPressed: () async {
                      if (!(formKey.currentState?.validate() ?? false)) return;
                      await ref.read(settingsRepositoryProvider).savePrinter(
                            PrinterDeviceConfig(
                              id: '',
                              name: nameCtrl.text.trim(),
                              role: role,
                              connectionType: conn,
                              addressOrIp: addrCtrl.text.trim(),
                              paperWidth: paper,
                              isDefault: isDefault,
                            ),
                          );
                      ref.read(settingsDataVersionProvider.notifier).state++;
                      if (!ctx.mounted) return;
                      Navigator.of(ctx).pop();
                    },
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Printers & Receipt Templates')),
      floatingActionButton: _selectedTab == 0
          ? FloatingActionButton.extended(
              onPressed: _openAddPrinterSheet,
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add Printer'),
            )
          : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: AppColors.surfaceMuted,
                borderRadius: BorderRadius.circular(AppRadii.md),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  _segTab(0, 'Printers'),
                  _segTab(1, 'Receipt & Invoice'),
                ],
              ),
            ),
          ),
          Expanded(
            child: _selectedTab == 0 ? _buildPrintersTab() : _buildReceiptTab(),
          ),
        ],
      ),
    );
  }

  Widget _segTab(int idx, String label) {
    final active = _selectedTab == idx;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _selectedTab = idx),
        borderRadius: BorderRadius.circular(AppRadii.sm),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: active ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(AppRadii.sm),
            boxShadow: active ? AppShadows.subtle : null,
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: AppTypography.buttonSmall.copyWith(
              color: active ? AppColors.primaryDark : AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPrintersTab() {
    final printersAsync = ref.watch(printersListProvider);

    return printersAsync.when(
      data: (printers) => ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
        itemCount: printers.length,
        itemBuilder: (context, index) {
          final p = printers[index];
          return Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: AppCard(
              borderColor: p.isDefault ? AppColors.primary : AppColors.border,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: AppColors.primaryLighter,
                          borderRadius: BorderRadius.circular(AppRadii.md),
                        ),
                        child: Icon(p.connectionType.icon, color: AppColors.primary, size: 20),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              p.name,
                              style: AppTypography.h4,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              '${p.connectionType.label} · ${p.paperWidth.label} · ${p.role.label}',
                              style: AppTypography.caption,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      if (p.isDefault)
                        const AppBadge(label: 'Default', type: AppBadgeType.success),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Target: ${p.connectionType == PrinterConnectionType.network ? '${p.addressOrIp}:${p.port}' : p.addressOrIp}',
                    style: AppTypography.monoSmall,
                  ),
                  if (p.lastTestedAt != null)
                    Text(
                      'Last test print: ${DateFormat('dd MMM, hh:mm a').format(p.lastTestedAt!)}',
                      style: AppTypography.caption,
                    ),
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      OutlinedButton.icon(
                        icon: const Icon(Icons.play_arrow_outlined, size: 15),
                        label: const Text('Test Print'),
                        onPressed: () async {
                          await ref.read(settingsRepositoryProvider).runTestPrint(p.id);
                          ref.read(settingsDataVersionProvider.notifier).state++;
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Test receipt queued on ${p.name}.')),
                          );
                        },
                      ),
                      if (!p.isDefault)
                        OutlinedButton(
                          child: const Text('Set Default'),
                          onPressed: () async {
                            await ref.read(settingsRepositoryProvider).setDefaultPrinter(p.id);
                            ref.read(settingsDataVersionProvider.notifier).state++;
                          },
                        ),
                      if (!p.isDefault)
                        TextButton(
                          style: TextButton.styleFrom(foregroundColor: AppColors.error),
                          child: const Text('Remove'),
                          onPressed: () async {
                            await ref.read(settingsRepositoryProvider).deletePrinter(p.id);
                            ref.read(settingsDataVersionProvider.notifier).state++;
                          },
                        ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error: $e')),
    );
  }

  Widget _buildReceiptTab() {
    final templateAsync = ref.watch(receiptTemplateProvider);

    return templateAsync.when(
      data: (tpl) {
        Future<void> save(ReceiptTemplateConfig next) async {
          await ref.read(settingsRepositoryProvider).saveReceiptTemplate(next);
          ref.read(settingsDataVersionProvider.notifier).state++;
        }

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Paper Format', style: AppTypography.h4),
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: 8,
                    children: PaperWidth.values.map((w) {
                      return ChoiceChip(
                        label: Text(w.label),
                        selected: tpl.paperWidth == w,
                        selectedColor: AppColors.primaryLighter,
                        onSelected: (_) => save(tpl.copyWith(paperWidth: w)),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    value: tpl.showLogo,
                    activeTrackColor: AppColors.primary,
                    title: const Text('Show Shop Logo on Receipt'),
                    onChanged: (v) => save(tpl.copyWith(showLogo: v)),
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    value: tpl.showGstin,
                    activeTrackColor: AppColors.primary,
                    title: const Text('Print Shop GSTIN'),
                    onChanged: (v) => save(tpl.copyWith(showGstin: v)),
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    value: tpl.showGstBreakup,
                    activeTrackColor: AppColors.primary,
                    title: const Text('Print CGST / SGST Breakup'),
                    onChanged: (v) => save(tpl.copyWith(showGstBreakup: v)),
                  ),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    value: tpl.showStoreQr,
                    activeTrackColor: AppColors.primary,
                    title: const Text('Print Digital Store QR Link'),
                    onChanged: (v) => save(tpl.copyWith(showStoreQr: v)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            AppCard(
              backgroundColor: AppColors.surfaceMuted,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Text('Live Receipt Preview (${tpl.paperWidth.label})',
                      style: AppTypography.label),
                  const SizedBox(height: AppSpacing.sm),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(AppRadii.md),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      children: [
                        if (tpl.showLogo)
                          const Icon(Icons.storefront_rounded, size: 24, color: AppColors.primary),
                        Text('SHARMA RETAIL & ELECTRONICS',
                            style: AppTypography.monoBold, textAlign: TextAlign.center),
                        if (tpl.showGstin)
                          Text('GSTIN: 29ABCDE1234F1Z5', style: AppTypography.monoSmall),
                        const Divider(),
                        Text(tpl.headerNote, style: AppTypography.caption),
                        const SizedBox(height: 6),
                        const Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('USB-C Power Bank x1', style: TextStyle(fontSize: 12)),
                            Text('₹1,299.00', style: TextStyle(fontSize: 12)),
                          ],
                        ),
                        if (tpl.showGstBreakup) ...[
                          const SizedBox(height: 4),
                          const Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text('CGST 9% + SGST 9%', style: TextStyle(fontSize: 11)),
                              Text('₹198.15', style: TextStyle(fontSize: 11)),
                            ],
                          ),
                        ],
                        const Divider(),
                        const Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('GRAND TOTAL', style: TextStyle(fontWeight: FontWeight.bold)),
                            Text('₹1,299.00', style: TextStyle(fontWeight: FontWeight.bold)),
                          ],
                        ),
                        if (tpl.showStoreQr) ...[
                          const SizedBox(height: 8),
                          const Icon(Icons.qr_code_2_rounded, size: 42),
                          Text('Order online from our Digital Store', style: AppTypography.caption),
                        ],
                        const SizedBox(height: 4),
                        Text(tpl.footerNote,
                            style: AppTypography.caption, textAlign: TextAlign.center),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error: $e')),
    );
  }
}
