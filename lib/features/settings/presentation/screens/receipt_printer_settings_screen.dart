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
import '../../../../core/widgets/app_empty_state.dart';
import '../../../auth/presentation/controllers/auth_controller.dart';
import '../../../billing/data/services/receipt_print_service.dart';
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
  final Map<String, bool> _lanReachabilityById = {};

  Future<void> _openPrinterEditor([PrinterDeviceConfig? existing]) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final addrCtrl = TextEditingController(
      text: existing?.addressOrIp ?? '192.168.1.100',
    );
    final portCtrl = TextEditingController(text: '${existing?.port ?? 9100}');
    final qrMsgCtrl = TextEditingController(
      text: existing?.digitalStoreQrMessage ?? 'Scan to Order Online',
    );
    var conn = existing?.connectionType ?? PrinterConnectionType.bluetooth;
    var role = existing?.role ?? PrinterRole.receipt;
    var paper = existing?.paperWidth ?? PaperWidth.mm80;
    var templateId = existing?.templateId ?? 'modern';
    var protocol = existing?.networkProtocol ?? 'raw';
    var baudRate = existing?.baudRate ?? 9600;
    var autoCut = existing?.autoCut ?? true;
    var openDrawer = existing?.openCashDrawer ?? false;
    var enableBuzzer = existing?.playSoundAlert ?? true;
    var buzzerBeeps = existing?.buzzerBeeps ?? 1;
    var copies = existing?.copies ?? 1;
    var includeQr = existing?.includeDigitalStoreQr ?? false;
    var isDefault = existing?.isDefault ?? false;
    bool pinging = false;
    String? pingResult;
    bool pingSuccess = false;
    final shopVisibleOnline =
        ref.read(authControllerProvider.select((s) => s.currentShop?.visibleOnline)) ??
            false;
    final formKey = GlobalKey<FormState>();

    await AppBottomSheet.show(
      context: context,
      title: existing == null
          ? 'Add Thermal / Label Printer'
          : 'Edit ${existing.name}',
      child: StatefulBuilder(
        builder: (ctx, setSheetState) {
          return SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                16,
                12,
                16,
                MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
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
                      validator: (v) =>
                          (v == null || v.trim().isEmpty) ? 'Required' : null,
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
                    if (conn == PrinterConnectionType.network) ...[
                      Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: TextFormField(
                              controller: addrCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Printer IP / Host *',
                                hintText: '192.168.1.100',
                              ),
                              validator: (v) => (conn == PrinterConnectionType.network &&
                                      (v == null || v.trim().isEmpty))
                                  ? 'IP required'
                                  : null,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextFormField(
                              controller: portCtrl,
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Port',
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Wrap(
                            spacing: 6,
                            children: ['raw', 'http'].map((p) {
                              return ChoiceChip(
                                label: Text(p.toUpperCase()),
                                selected: protocol == p,
                                onSelected: (_) =>
                                    setSheetState(() => protocol = p),
                              );
                            }).toList(),
                          ),
                          const Spacer(),
                          OutlinedButton.icon(
                            onPressed: pinging
                                ? null
                                : () async {
                                    setSheetState(() {
                                      pinging = true;
                                      pingResult = null;
                                    });
                                    final res = await ref
                                        .read(settingsRepositoryProvider)
                                        .pingNetworkPrinter(
                                          host: addrCtrl.text,
                                          port: int.tryParse(portCtrl.text) ?? 9100,
                                        );
                                    if (!ctx.mounted) return;
                                    setSheetState(() {
                                      pinging = false;
                                      pingResult = res.message;
                                      pingSuccess = res.success;
                                    });
                                  },
                            icon: pinging
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : const Icon(Icons.network_check_rounded, size: 16),
                            label: const Text('Ping IP'),
                          ),
                        ],
                      ),
                      if (pingResult != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          pingResult!,
                          style: AppTypography.caption.copyWith(
                            color: pingSuccess ? AppColors.success : AppColors.error,
                          ),
                        ),
                      ],
                    ] else ...[
                      TextFormField(
                        controller: addrCtrl,
                        decoration: InputDecoration(
                          labelText: conn == PrinterConnectionType.bluetooth
                              ? 'Bluetooth Device / MAC'
                              : 'Device / Port Identifier',
                        ),
                      ),
                      if (conn == PrinterConnectionType.usb) ...[
                        const SizedBox(height: 8),
                        DropdownButtonFormField<int>(
                          initialValue: baudRate,
                          isExpanded: true,
                          decoration: const InputDecoration(labelText: 'USB Baud Rate'),
                          items: const [9600, 19200, 38400, 57600, 115200]
                              .map(
                                (b) => DropdownMenuItem(
                                  value: b,
                                  child: Text('$b bps'),
                                ),
                              )
                              .toList(),
                          onChanged: (v) =>
                              setSheetState(() => baudRate = v ?? 9600),
                        ),
                      ],
                      if (conn == PrinterConnectionType.bluetooth ||
                          conn == PrinterConnectionType.usb) ...[
                        const SizedBox(height: 6),
                        Text(
                          'Direct Bluetooth SPP & USB OTG printing requires native driver bridge; Android System Print PDF fallback is available during Test Print.',
                          style: AppTypography.caption,
                        ),
                      ],
                    ],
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
                      runSpacing: 6,
                      children: PaperWidth.values.map((w) {
                        return ChoiceChip(
                          label: Text(w.label),
                          selected: paper == w,
                          onSelected: (_) => setSheetState(() => paper = w),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    DropdownButtonFormField<String>(
                      initialValue: templateId,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Receipt Layout Style'),
                      items: const [
                        DropdownMenuItem(value: 'modern', child: Text('Modern Thermal')),
                        DropdownMenuItem(value: 'classic', child: Text('Classic B&W')),
                        DropdownMenuItem(value: 'compact', child: Text('Compact Roll Saver')),
                        DropdownMenuItem(value: 'gst', child: Text('Detailed GST Slip')),
                      ],
                      onChanged: (v) =>
                          setSheetState(() => templateId = v ?? 'modern'),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Row(
                      children: [
                        Text('Copies: $copies', style: AppTypography.bodyMedium),
                        const Spacer(),
                        IconButton(
                          onPressed: copies > 1
                              ? () => setSheetState(() => copies--)
                              : null,
                          icon: const Icon(Icons.remove_circle_outline),
                        ),
                        IconButton(
                          onPressed: copies < 5
                              ? () => setSheetState(() => copies++)
                              : null,
                          icon: const Icon(Icons.add_circle_outline),
                        ),
                      ],
                    ),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      value: autoCut,
                      activeTrackColor: AppColors.primary,
                      title: Text('Auto-Cut Paper', style: AppTypography.bodyMedium),
                      onChanged: (v) => setSheetState(() => autoCut = v),
                    ),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      value: openDrawer,
                      activeTrackColor: AppColors.primary,
                      title: Text('Kick Cash Drawer', style: AppTypography.bodyMedium),
                      onChanged: (v) => setSheetState(() => openDrawer = v),
                    ),
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      value: enableBuzzer,
                      activeTrackColor: AppColors.primary,
                      title: Text('Printer Sound Buzzer', style: AppTypography.bodyMedium),
                      onChanged: (v) => setSheetState(() => enableBuzzer = v),
                    ),
                    if (enableBuzzer) ...[
                      Wrap(
                        spacing: 8,
                        children: [1, 2, 3].map((b) {
                          return ChoiceChip(
                            label: Text('$b Beep${b > 1 ? 's' : ''}'),
                            selected: buzzerBeeps == b,
                            onSelected: (_) =>
                                setSheetState(() => buzzerBeeps = b),
                          );
                        }).toList(),
                      ),
                    ],
                    if (shopVisibleOnline) ...[
                      SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        value: includeQr,
                        activeTrackColor: AppColors.primary,
                        title: Text(
                          'Include Digital Store QR',
                          style: AppTypography.bodyMedium,
                        ),
                        onChanged: (v) => setSheetState(() => includeQr = v),
                      ),
                      if (includeQr)
                        TextFormField(
                          controller: qrMsgCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Store QR Promo Caption',
                          ),
                        ),
                    ],
                    SwitchListTile.adaptive(
                      contentPadding: EdgeInsets.zero,
                      value: isDefault,
                      activeTrackColor: AppColors.primary,
                      title: Text(
                        'Set as default billing printer',
                        style: AppTypography.bodyMedium,
                      ),
                      onChanged: (v) => setSheetState(() => isDefault = v),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    AppButton(
                      text: existing == null ? 'Save Printer' : 'Update Printer',
                      isFullWidth: true,
                      onPressed: () async {
                        if (!(formKey.currentState?.validate() ?? false)) return;
                        await ref.read(settingsRepositoryProvider).savePrinter(
                              PrinterDeviceConfig(
                                id: existing?.id ?? '',
                                name: nameCtrl.text.trim(),
                                role: role,
                                connectionType: conn,
                                addressOrIp: addrCtrl.text.trim(),
                                port: int.tryParse(portCtrl.text.trim()) ?? 9100,
                                networkProtocol: protocol,
                                baudRate: baudRate,
                                paperWidth: paper,
                                templateId: templateId,
                                isDefault: isDefault,
                                autoCut: autoCut,
                                openCashDrawer: openDrawer,
                                playSoundAlert: enableBuzzer,
                                buzzerBeeps: buzzerBeeps,
                                copies: copies,
                                includeDigitalStoreQr: includeQr,
                                digitalStoreQrMessage: qrMsgCtrl.text.trim(),
                                lastTestedAt: existing?.lastTestedAt,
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
            ),
          );
        },
      ),
    );
    nameCtrl.dispose();
    addrCtrl.dispose();
    portCtrl.dispose();
    qrMsgCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Printers & Receipt Templates')),
      floatingActionButton: _selectedTab == 0
          ? FloatingActionButton.extended(
              onPressed: () => _openPrinterEditor(),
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

  Widget _connectionStatusBadge(PrinterDeviceConfig p) {
    switch (p.connectionType) {
      case PrinterConnectionType.network:
        final reachable = _lanReachabilityById[p.id];
        if (reachable == null) {
          return const AppBadge(
            label: 'LAN · Untested',
            type: AppBadgeType.neutral,
            showDot: false,
          );
        }
        return AppBadge(
          label: reachable ? 'LAN · Reachable' : 'LAN · Unreachable',
          type: reachable ? AppBadgeType.success : AppBadgeType.error,
          showDot: true,
        );
      case PrinterConnectionType.system:
        return const AppBadge(
          label: 'System Print Ready',
          type: AppBadgeType.info,
          showDot: true,
        );
      case PrinterConnectionType.bluetooth:
      case PrinterConnectionType.usb:
        return const AppBadge(
          label: 'Saved · Native BT/USB SDK Missing',
          type: AppBadgeType.warning,
          showDot: false,
        );
    }
  }

  Widget _buildPrintersTab() {
    final printersAsync = ref.watch(printersListProvider);

    return printersAsync.when(
      data: (printers) {
        if (printers.isEmpty) {
          return AppEmptyState(
            icon: Icons.print_disabled_outlined,
            title: 'No Printers Configured',
            description:
                'Add a System Print PDF profile or a LAN ESC/POS receipt printer.',
            actionText: 'Add Printer',
            onActionPressed: () => _openPrinterEditor(),
          );
        }
        return ListView.builder(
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
                      if (p.isDefault) ...[
                        const SizedBox(width: 8),
                        const AppBadge(label: 'Default', type: AppBadgeType.success),
                      ],
                    ],
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  _connectionStatusBadge(p),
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
                      if (p.connectionType == PrinterConnectionType.network)
                        OutlinedButton.icon(
                          icon: const Icon(Icons.network_check_outlined, size: 15),
                          label: const Text('Ping'),
                          onPressed: () async {
                            final res = await ref
                                .read(settingsRepositoryProvider)
                                .pingNetworkPrinter(
                                  host: p.addressOrIp,
                                  port: p.port,
                                );
                            if (!context.mounted) return;
                            setState(
                              () => _lanReachabilityById[p.id] = res.success,
                            );
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(res.message),
                                backgroundColor: res.success
                                    ? AppColors.success
                                    : AppColors.error,
                              ),
                            );
                          },
                        ),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.play_arrow_outlined, size: 15),
                        label: const Text('Test Print'),
                        onPressed: () async {
                          final shop = ref.read(authControllerProvider.select((s) => s.currentShop));
                          final gst = ref.read(gstConfigProvider).valueOrNull;
                          final tpl = ref.read(receiptTemplateProvider).valueOrNull ??
                              const ReceiptTemplateConfig();
                          final shopInfo = ShopPrintMetadata.resolve(
                            shop: shop,
                            gstConfig: gst,
                          );
                          final service = ref.read(receiptPrintServiceProvider);
                          final res = await service.runDiagnosticTestPrint(
                            printer: p,
                            shopInfo: shopInfo,
                            template: tpl,
                          );
                          if (p.connectionType == PrinterConnectionType.network &&
                              mounted) {
                            setState(
                              () => _lanReachabilityById[p.id] = res.success,
                            );
                          }
                          if (res.success) {
                            await ref.read(settingsRepositoryProvider).runTestPrint(p.id);
                            ref.read(settingsDataVersionProvider.notifier).state++;
                          }
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(res.message),
                              action: res.outcome == PrintOutcome.unsupportedTransport
                                  ? SnackBarAction(
                                      label: 'System PDF',
                                      onPressed: () async {
                                        final pdfRes = await service.printSale(
                                          sale: ReceiptPrintService.buildDiagnosticSampleSale(),
                                          shopInfo: shopInfo,
                                          template: tpl,
                                          gstConfig: gst,
                                          printer: null,
                                          isInvoice: false,
                                        );
                                        if (!context.mounted) return;
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          SnackBar(content: Text(pdfRes.message)),
                                        );
                                      },
                                    )
                                  : null,
                            ),
                          );
                        },
                      ),
                      OutlinedButton.icon(
                        icon: const Icon(Icons.edit_outlined, size: 15),
                        label: const Text('Edit'),
                        onPressed: () => _openPrinterEditor(p),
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
                            if (printers.length <= 1) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('At least 1 printer must remain configured.'),
                                ),
                              );
                              return;
                            }
                            final ok = await showDialog<bool>(
                              context: context,
                              builder: (ctx) => AlertDialog(
                                title: const Text('Remove Printer?'),
                                content: Text('Remove "${p.name}" from this shop?'),
                                actions: [
                                  TextButton(
                                    onPressed: () => Navigator.of(ctx).pop(false),
                                    child: const Text('Cancel'),
                                  ),
                                  TextButton(
                                    onPressed: () => Navigator.of(ctx).pop(true),
                                    style: TextButton.styleFrom(
                                      foregroundColor: AppColors.error,
                                    ),
                                    child: const Text('Remove'),
                                  ),
                                ],
                              ),
                            );
                            if (ok != true || !context.mounted) return;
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
      );
      },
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
                  Builder(
                    builder: (context) {
                      final activeShop = ref.watch(authControllerProvider.select((s) => s.currentShop));
                      final gstConfig = ref.watch(gstConfigProvider).valueOrNull;
                      final shopInfo = ShopPrintMetadata.resolve(
                        shop: activeShop,
                        gstConfig: gstConfig,
                      );
                      return Container(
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
                            Text(
                              shopInfo.name.toUpperCase(),
                              style: AppTypography.monoBold,
                              textAlign: TextAlign.center,
                            ),
                            if (shopInfo.address.isNotEmpty)
                              Text(
                                shopInfo.address,
                                style: AppTypography.caption,
                                textAlign: TextAlign.center,
                              ),
                            if (tpl.showGstin && shopInfo.gstin != null)
                              Text('GSTIN: ${shopInfo.gstin}', style: AppTypography.monoSmall),
                        const Divider(),
                        Text(tpl.headerNote, style: AppTypography.caption),
                        const SizedBox(height: 6),
                        const Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(child: Text('USB-C Power Bank x1', style: TextStyle(fontSize: 12))),
                            SizedBox(width: 8),
                            Text('₹1,299.00', style: TextStyle(fontSize: 12)),
                          ],
                        ),
                        if (tpl.showGstBreakup) ...[
                          const SizedBox(height: 4),
                          const Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(child: Text('CGST 9% + SGST 9%', style: TextStyle(fontSize: 11))),
                              SizedBox(width: 8),
                              Text('₹198.15', style: TextStyle(fontSize: 11)),
                            ],
                          ),
                        ],
                        const Divider(),
                        const Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(child: Text('GRAND TOTAL', style: TextStyle(fontWeight: FontWeight.bold))),
                            SizedBox(width: 8),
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
                  );
                    },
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
