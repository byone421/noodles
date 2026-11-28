import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/full_backup_service.dart';
import '../../../core/theme/app_theme.dart';
import '../../../providers/accounting_providers.dart';
import '../../../providers/inventory_providers.dart';
import '../../../providers/recipe_providers.dart';

class BackupRestorePage extends ConsumerStatefulWidget {
  const BackupRestorePage({super.key});

  @override
  ConsumerState<BackupRestorePage> createState() => _BackupRestorePageState();
}

class _BackupRestorePageState extends ConsumerState<BackupRestorePage> {
  bool busy = false;
  String? result;

  Future<void> _run(Future<String?> Function() action) async {
    if (busy) return;
    setState(() {
      busy = true;
      result = null;
    });
    try {
      final message = await action();
      if (mounted) setState(() => result = message);
    } catch (error) {
      if (mounted) {
        setState(
          () => result = switch (error) {
            FormatException e => e.message,
            PlatformException e => e.message ?? '文件夹读写失败，请重试',
            MissingPluginException _ => '此功能目前支持 Android，请安装新版应用后使用。',
            FileSystemException e => '文件读写失败：${e.message}',
            _ => '操作失败，现有数据已保留，请重试。',
          },
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _export() => _run(() async {
    final repository = await ref.read(repositoryProvider.future);
    final name = await FullBackupService(repository.db).exportBackup();
    return name == null ? '已取消备份' : '备份完成，文件夹：$name';
  });

  Future<void> _restore() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('确认恢复？'),
        content: const Text(
          '恢复会替换本机的菜谱、万物、记账数据和分类。饭否计划会保留仍对应恢复后菜谱的本机计划，到期提醒设置会保留。此操作无法撤销。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('选择备份并恢复'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _run(() async {
      final folder = await FullBackupService.pickBackupFolder();
      if (folder == null) return '已取消恢复';
      try {
        final repository = await ref.read(repositoryProvider.future);
        await FullBackupService(repository.db).restoreBackup(folder);
        ref.invalidate(recipesProvider);
        ref.invalidate(mealPlansProvider);
        ref.invalidate(mealPlanCountsProvider);
        ref.invalidate(recipeProvider);
        ref.invalidate(versionsProvider);
        ref.invalidate(bundleProvider);
        ref.invalidate(statsProvider);
        ref.invalidate(recipeCategoryOrdersProvider);
        ref.invalidate(recipeCategoryHomeDisplayProvider);
        ref.invalidate(recipeCategoriesProvider);
        ref.invalidate(inventoryItemsProvider);
        ref.invalidate(inventoryCategoriesProvider);
        ref.invalidate(accountEntriesProvider);
        ref.invalidate(accountCategoriesProvider);
        return '恢复完成';
      } finally {
        final directory = Directory(folder);
        try {
          if (await directory.exists()) await directory.delete(recursive: true);
        } catch (_) {}
      }
    });
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: Scaffold(
      appBar: AppBar(
        title: const Text('备份与恢复'),
        centerTitle: true,
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        systemOverlayStyle: SystemUiOverlayStyle.light,
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Card(
            elevation: 0,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  Text(
                    '备份内容',
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                  ),
                  SizedBox(height: 10),
                  Text(
                    '包含菜谱、万物、记账数据及其分类和相关图片。饭否用餐计划和到期提醒设置不纳入备份。恢复时，本机中仍对应菜谱的饭否计划会保留。备份数据为 JSON，图片按原格式单独保存。',
                    style: TextStyle(color: AppColors.muted, height: 1.7),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: busy ? null : _export,
            icon: const Icon(Icons.drive_folder_upload_outlined),
            label: const Text('备份到 SD 卡文件夹'),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: busy ? null : _restore,
            icon: const Icon(Icons.settings_backup_restore),
            label: const Text('从备份文件夹恢复'),
          ),
          if (busy)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: LinearProgressIndicator(),
            ),
          if (result != null)
            Padding(
              padding: const EdgeInsets.only(top: 20),
              child: SelectableText(
                result!,
                style: const TextStyle(height: 1.7),
              ),
            ),
        ],
      ),
    ),
  );
}
