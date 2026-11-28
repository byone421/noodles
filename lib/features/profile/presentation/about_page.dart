import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_theme.dart';

class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  static final _repository = Uri.parse('https://github.com/byone421/noodles');
  static final _tags = Uri.parse('https://github.com/byone421/noodles/tags');

  Future<void> _openLink(BuildContext context, Uri uri) async {
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication) &&
        context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('无法打开链接，请稍后重试')));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('关于一碗面')),
    body: FutureBuilder<PackageInfo>(
      future: PackageInfo.fromPlatform(),
      builder: (context, snapshot) => Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 32, 20, 28),
              children: [
                Center(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: Image.asset(
                      'android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png',
                      width: 104,
                      height: 104,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  '一碗面',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineSmall
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                Text(
                  '记录做饭的过程，也照顾生活里的小物件。',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(color: AppColors.muted),
                ),
                const SizedBox(height: 12),
                Text(
                  '用菜谱记录每次烹饪与改进，通过「饭否」挑选今天吃什么；'
                  '也可以整理物品、查看保质期，并记录日常收支。数据保存在本地，核心功能离线可用。',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(color: AppColors.muted, height: 1.6),
                ),
                const SizedBox(height: 28),
                Card(
                  elevation: 0,
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(
                          Icons.code,
                          color: AppColors.primary,
                        ),
                        title: const Text('开源项目'),
                        subtitle: const Text('github.com/byone421/noodles'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => _openLink(context, _repository),
                      ),
                      const Divider(height: 1, indent: 56, endIndent: 16),
                      ListTile(
                        leading: const Icon(
                          Icons.new_releases_outlined,
                          color: AppColors.primary,
                        ),
                        title: const Text('版本列表'),
                        subtitle: const Text('查看 GitHub 上的所有版本'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => _openLink(context, _tags),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: Text(
              snapshot.data == null ? '' : 'V${snapshot.data!.version}',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelMedium
                  ?.copyWith(color: AppColors.muted, letterSpacing: 1.2),
            ),
          ),
        ],
      ),
    ),
  );
}
