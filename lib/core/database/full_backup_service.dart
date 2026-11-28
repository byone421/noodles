import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../../models/recipe.dart';

class FullBackupService {
  FullBackupService(this.db);
  final Database db;

  static const _channel = MethodChannel('noodles/data_transfer');
  static const _tables = [
    'recipe_categories',
    'recipes',
    'recipe_versions',
    'ingredients',
    'cooking_steps',
    'finished_records',
    'inventory_categories',
    'inventory_items',
    'account_categories',
    'account_entries',
  ];

  Future<String?> exportBackup() async {
    final temporary = await getTemporaryDirectory();
    final staging = Directory(
      p.join(
        temporary.path,
        'full_backup_${DateTime.now().microsecondsSinceEpoch}',
      ),
    );
    await staging.create(recursive: true);
    try {
      final snapshot = await db.transaction((tx) async {
        final tables = <String, List<Map<String, Object?>>>{};
        for (final table in _tables) {
          tables[table] = await tx.query(table);
        }
        return tables;
      });
      final photoReferences = <String, String>{};
      var recipeIndex = 0;
      var inventoryIndex = 0;

      Future<String?> copyPhoto(String? source, String group) async {
        if (source == null || source.isEmpty) return null;
        final referenceKey = '$group\n$source';
        if (photoReferences.containsKey(referenceKey)) {
          return photoReferences[referenceKey];
        }
        final file = File(source);
        if (!await file.exists()) {
          throw FileSystemException('备份失败，图片文件不存在', source);
        }
        final isInventory = group == 'inventory_photos';
        final index = isInventory ? inventoryIndex++ : recipeIndex++;
        final extension = p.extension(source).toLowerCase();
        final name =
            '${isInventory ? 'item' : 'recipe'}_${index.toString().padLeft(5, '0')}$extension';
        final relative = '$group/$name';
        final destination = File(p.join(staging.path, relative));
        await destination.parent.create(recursive: true);
        await file.copy(destination.path);
        photoReferences[referenceKey] = relative;
        return relative;
      }

      final recipes = <Map<String, Object?>>[];
      for (final row in snapshot['recipes']!) {
        recipes.add({
          ...row,
          'cover_image_path': await copyPhoto(
            row['cover_image_path'] as String?,
            'recipe_photos',
          ),
        });
      }
      snapshot['recipes'] = recipes;

      final records = <Map<String, Object?>>[];
      for (final row in snapshot['finished_records']!) {
        final paths = <String>[];
        for (final path in FinishedRecord.readImagePaths(row)) {
          final relative = await copyPhoto(path, 'recipe_photos');
          if (relative != null) paths.add(relative);
        }
        records.add({
          ...row,
          'image_path': paths.firstOrNull,
          'image_paths': jsonEncode(paths),
        });
      }
      snapshot['finished_records'] = records;

      final items = <Map<String, Object?>>[];
      for (final row in snapshot['inventory_items']!) {
        final paths = (jsonDecode(row['image_paths'] as String) as List)
            .cast<String>();
        final savedPaths = <String>[];
        for (final path in paths) {
          final relative = await copyPhoto(path, 'inventory_photos');
          if (relative != null) savedPaths.add(relative);
        }
        items.add({...row, 'image_paths': jsonEncode(savedPaths)});
      }
      snapshot['inventory_items'] = items;

      await File(p.join(staging.path, 'manifest.json')).writeAsString(
        jsonEncode({
          'format': 'noodles.full_backup',
          'version': 1,
          'created_at': DateTime.now().toIso8601String(),
        }),
        flush: true,
      );
      await File(p.join(staging.path, 'data.json'))
          .writeAsString(jsonEncode({'tables': snapshot}), flush: true);
      final name =
          '一碗面备份_${DateTime.now().toIso8601String().substring(0, 19).replaceAll(':', '-')}';
      return await _channel.invokeMethod<String>('exportBackupFolder', {
        'path': staging.path,
        'name': name,
      });
    } finally {
      if (await staging.exists()) await staging.delete(recursive: true);
    }
  }

  static Future<String?> pickBackupFolder() =>
      _channel.invokeMethod<String>('importBackupFolder');

  Future<void> restoreBackup(String folderPath) async {
    final folder = Directory(folderPath);
    final manifestFile = File(p.join(folder.path, 'manifest.json'));
    final dataFile = File(p.join(folder.path, 'data.json'));
    if (!await manifestFile.exists() || !await dataFile.exists()) {
      throw const FormatException('所选文件夹不是完整的一碗面备份');
    }
    final manifest = jsonDecode(await manifestFile.readAsString());
    if (manifest is! Map ||
        manifest['format'] != 'noodles.full_backup' ||
        manifest['version'] != 1) {
      throw const FormatException('备份格式不支持或清单无效');
    }
    final decoded = jsonDecode(await dataFile.readAsString());
    if (decoded is! Map || decoded['tables'] is! Map) {
      throw const FormatException('备份数据无效');
    }
    final rawTables = decoded['tables'] as Map;
    for (final table in _tables) {
      if ((rawTables[table] != null && rawTables[table] is! List) ||
          (rawTables[table] is List &&
              (rawTables[table] as List).any((row) => row is! Map))) {
        throw FormatException('备份数据缺少有效的 $table 表');
      }
    }
    final tables = <String, List<Map<String, Object?>>>{
      for (final table in _tables)
        table: ((rawTables[table] as List?) ?? const [])
            .map((row) => Map<String, Object?>.from(row as Map))
            .toList(),
    };
    final restoredPhotos = <String, String>{};
    final created = <File>[];
    final appDocuments = await getApplicationDocumentsDirectory();
    final stamp = DateTime.now().microsecondsSinceEpoch;
    var sequence = 0;

    Future<String?> restorePhoto(String? relative, String group) async {
      if (relative == null || relative.isEmpty) return null;
      if (!relative.startsWith('$group/') ||
          p.normalize(relative) != relative ||
          relative.contains('..')) {
        throw const FormatException('备份中的图片路径无效');
      }
      if (restoredPhotos.containsKey(relative)) return restoredPhotos[relative];
      final source = File(p.join(folder.path, relative));
      if (!await source.exists()) throw FileSystemException('备份图片缺失', relative);
      final targetGroup = group == 'recipe_photos' ? 'photos' : group;
      final targetDirectory = Directory(p.join(appDocuments.path, targetGroup));
      await targetDirectory.create(recursive: true);
      final extension = p.extension(relative).toLowerCase();
      final target = File(
        p.join(
          targetDirectory.path,
          'restore_${stamp}_${sequence++}$extension',
        ),
      );
      await source.copy(target.path);
      created.add(target);
      restoredPhotos[relative] = target.path;
      return target.path;
    }

    try {
      for (final row in tables['recipes']!) {
        row['cover_image_path'] = await restorePhoto(
          row['cover_image_path'] as String?,
          'recipe_photos',
        );
      }
      for (final row in tables['finished_records']!) {
        final paths = <String>[];
        for (final path in FinishedRecord.readImagePaths(row)) {
          final restored = await restorePhoto(path, 'recipe_photos');
          if (restored != null) paths.add(restored);
        }
        row['image_path'] = paths.firstOrNull;
        row['image_paths'] = jsonEncode(paths);
      }
      for (final row in tables['inventory_items']!) {
        final paths = (jsonDecode(row['image_paths'] as String) as List)
            .cast<String>();
        final restored = <String>[];
        for (final path in paths) {
          final local = await restorePhoto(path, 'inventory_photos');
          if (local != null) restored.add(local);
        }
        row['image_paths'] = jsonEncode(restored);
      }

      await db.transaction((tx) async {
        final mealPlans = await tx.query('planned_meals');
        final legacyMap = await tx.rawQuery(
          "SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'inventory_legacy_categories'",
        );
        if (legacyMap.isNotEmpty) {
          await tx.delete('inventory_legacy_categories');
        }
        for (final table in [
          'account_entries',
          'finished_records',
          'ingredients',
          'cooking_steps',
          'recipe_versions',
          'inventory_items',
          'recipes',
          'account_categories',
          'inventory_categories',
          'recipe_categories',
        ]) {
          await tx.delete(table);
        }
        for (final table in [
          'recipe_categories',
          'recipes',
          'recipe_versions',
          'ingredients',
          'cooking_steps',
          'finished_records',
          'inventory_categories',
          'inventory_items',
          'account_categories',
          'account_entries',
        ]) {
          for (final row in tables[table]!) {
            await tx.insert(table, row);
          }
        }
        final recipeIds = tables['recipes']!.map((row) => row['id']).toSet();
        for (final plan in mealPlans) {
          if (recipeIds.contains(plan['recipe_id'])) {
            await tx.insert('planned_meals', plan);
          }
        }
      });
    } catch (_) {
      for (final file in created) {
        try {
          if (await file.exists()) await file.delete();
        } catch (_) {}
      }
      rethrow;
    }
    for (final group in ['photos', 'inventory_photos']) {
      final directory = Directory(p.join(appDocuments.path, group));
      if (await directory.exists()) {
        for (final entity in directory.listSync()) {
          if (entity is File &&
              !created.any((file) => file.path == entity.path)) {
            try {
              await entity.delete();
            } catch (_) {}
          }
        }
      }
    }
  }
}
