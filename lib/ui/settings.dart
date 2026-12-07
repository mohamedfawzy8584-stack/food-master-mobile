import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../core/export.dart';
import '../core/format.dart';
import '../core/models.dart';
import '../main.dart';
import 'theme.dart';
import 'widgets.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final _company = TextEditingController();
  final _address = TextEditingController();
  final _phone = TextEditingController();
  final _taxNumber = TextEditingController();
  final _taxRate = TextEditingController();
  final _expiryDays = TextEditingController();
  bool _taxEnabled = false;
  bool _allowNegative = false;
  bool _loaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loaded) return;
    final s = AppScope.of(context).settings;
    _company.text = s.companyName;
    _address.text = s.address;
    _phone.text = s.phone;
    _taxNumber.text = s.taxNumber;
    _taxRate.text = s.defaultTaxRate.toStringAsFixed(0);
    _expiryDays.text = s.expiryAlertDays.toString();
    _taxEnabled = s.taxEnabled;
    _allowNegative = s.allowNegativeStock;
    _loaded = true;
  }

  @override
  Widget build(BuildContext context) {
    final scope = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('الإعدادات والنسخ الاحتياطي')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          const SectionHeader(title: 'بيانات الشركة', icon: Icons.business_rounded),
          AppCard(
            child: Column(
              children: [
                TextField(controller: _company, decoration: const InputDecoration(labelText: 'اسم الشركة')),
                const SizedBox(height: 8),
                TextField(controller: _address, decoration: const InputDecoration(labelText: 'العنوان')),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _phone,
                        decoration: const InputDecoration(labelText: 'الهاتف'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _taxNumber,
                        decoration: const InputDecoration(labelText: 'الرقم الضريبي'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const SectionHeader(title: 'الضريبة والمخزون', icon: Icons.tune_rounded),
          AppCard(
            child: Column(
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _taxEnabled,
                  onChanged: (v) => setState(() => _taxEnabled = v),
                  title: const Text('تفعيل الضريبة', style: TextStyle(fontSize: 13.5)),
                  subtitle: const Text('تُطبّق على البنود الجديدة', style: kMutedStyle),
                ),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _taxRate,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: 'نسبة الضريبة الافتراضية %'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _expiryDays,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'أيام تنبيه الصلاحية'),
                      ),
                    ),
                  ],
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _allowNegative,
                  onChanged: (v) => setState(() => _allowNegative = v),
                  title: const Text('السماح بالمخزون السالب', style: TextStyle(fontSize: 13.5)),
                  subtitle: const Text('غير مستحسن - يمنع افتراضياً', style: kMutedStyle),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: () async {
              final repo = AppScope.repoOf(context);
              final s = AppSettings(
                companyName: _company.text,
                address: _address.text,
                phone: _phone.text,
                taxNumber: _taxNumber.text,
                taxEnabled: _taxEnabled,
                defaultTaxRate: parseQty(_taxRate.text),
                allowNegativeStock: _allowNegative,
                expiryAlertDays: int.tryParse(_expiryDays.text) ?? 30,
              );
              await repo.saveSettings(s);
              if (!context.mounted) return;
              AppScope.of(context).refresh();
              toast(context, 'تم حفظ الإعدادات');
            },
            icon: const Icon(Icons.save_outlined, size: 18),
            label: const Text('حفظ الإعدادات'),
          ),
          const SizedBox(height: 20),
          const SectionHeader(title: 'النسخ الاحتياطي والاستعادة', icon: Icons.backup_outlined),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'النسخة الاحتياطية ملف قاعدة بيانات كامل. احفظه على واتساب أو جوجل درايف، ويمكن استعادته في أي وقت.',
                  style: kMutedStyle,
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () async {
                          final repo = AppScope.repoOf(context);
                          try {
                            final path = await backupDatabase(repo, scope.settings);
                            if (!context.mounted) return;
                            toast(context, 'تم إنشاء نسخة احتياطية');
                            await shareBackup(context, path);
                          } catch (e) {
                            if (context.mounted) toast(context, 'فشل النسخ: $e', error: true);
                          }
                        },
                        icon: const Icon(Icons.cloud_upload_outlined, size: 18),
                        label: const Text('نسخة احتياطية'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('الاستعادة', style: kTitleStyle),
                const SizedBox(height: 4),
                const Text(
                  'استعادة نسخة سابقة تستبدل كل البيانات الحالية. راجع الملف قبل الاستعادة.',
                  style: kMutedStyle,
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => _restoreFromFile(context),
                  icon: const Icon(Icons.restore_rounded, size: 18),
                  label: const Text('استعادة من ملف'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Center(
            child: Text(
              'FOOD MASTER ERP - نسخة الموبايل - قاعدة بيانات محلية',
              style: const TextStyle(fontSize: 11, color: C.muted),
            ),
          ),
          const SizedBox(height: 30),
        ],
      ),
    );
  }

  Future<void> _restoreFromFile(BuildContext context) async {
    final scope = AppScope.of(context);
    XFile? picked;
    try {
      picked = await openFile(
        acceptedTypeGroups: <XTypeGroup>[
          const XTypeGroup(
            label: 'قاعدة بيانات FOOD MASTER',
            extensions: <String>['db', 'sqlite', 'sqlite3', 'bak'],
          ),
          const XTypeGroup(label: 'كل الملفات'),
        ],
      );
    } catch (e) {
      if (context.mounted) toast(context, 'تعذر فتح مدير الملفات: $e', error: true);
      return;
    }
    if (picked == null || !context.mounted) return;
    final path = picked.path;
    if (!File(path).existsSync()) {
      toast(context, 'الملف المختار غير موجود', error: true);
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('تأكيد الاستعادة'),
        content: const Text(
          'سيتم استبدال كل البيانات الحالية بمحتوى الملف المختار.\n'
          'هيتم أخذ نسخة أمان من البيانات الحالية قبل الاستبدال.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('استعادة'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      final safety = await backupDatabase(scope.repo, scope.settings);
      await restoreDatabase(scope.repo, path, safetyBackupPath: safety);
      if (!context.mounted) return;
      toast(context, 'تم استعادة النسخة الاحتياطية');
      await AppScope.reloadApp(context);
    } catch (e) {
      if (context.mounted) toast(context, 'فشل الاستعادة: $e', error: true);
    }
  }
}
