import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../state/source_state.dart';
import '../../widgets/error_view.dart';

/// 导入数据源：从文件选择 JSON，或直接粘贴 JSON 文本。
///
/// 解析与合法性校验全部交给 [SourceState.importFromJson]；本页只负责收集文本、
/// 显示结果（成功显示源名与 id，失败显示错误原因）与格式说明。
class SourceImportPage extends StatefulWidget {
  const SourceImportPage({super.key});

  @override
  State<SourceImportPage> createState() => _SourceImportPageState();
}

class _SourceImportPageState extends State<SourceImportPage> {
  final TextEditingController _controller = TextEditingController();

  bool _busy = false;
  String? _error;
  ImportResult? _result;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _pickFile() async {
    FilePickerResult? picked;
    try {
      picked = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['json'],
        withData: true,
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = '无法打开文件选择器，请改用「粘贴 JSON」');
      return;
    }
    if (picked == null || picked.files.isEmpty) return;

    final String text;
    try {
      final file = picked.files.single;
      final bytes = file.bytes;
      if (bytes != null) {
        text = utf8.decode(bytes);
      } else if (file.path != null) {
        text = await File(file.path!).readAsString();
      } else {
        throw const FormatException('无法读取文件内容');
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = '文件读取失败，请重试');
      return;
    }

    if (!mounted) return;
    _controller.text = text;
    await _import(text);
  }

  Future<void> _importPasted() async {
    final text = _controller.text.trim();
    if (text.isEmpty) {
      setState(() => _error = '请先选择 JSON 文件，或粘贴 JSON 文本');
      return;
    }
    await _import(text);
  }

  Future<void> _import(String text) async {
    setState(() {
      _busy = true;
      _error = null;
      _result = null;
    });

    // 源没有配置 provider 时（例如单独打开本页）给出可读提示，而不是崩溃。
    final SourceState state;
    try {
      state = context.read<SourceState>();
    } on ProviderNotFoundException {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = '数据源服务未初始化，请重启应用后重试';
      });
      return;
    }

    try {
      final result = await state.importFromJson(text);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _result = result;
        _error = result.ok ? null : result.message;
      });
      if (result.ok) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(const SnackBar(content: Text('数据源导入成功')));
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = _describeImportError(error);
      });
    }
  }

  String _describeImportError(Object error) {
    final text = error.toString();
    if (text.startsWith('Exception: ')) {
      return text.substring('Exception: '.length);
    }
    return describeError(error);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final result = _result;
    final error = _error;

    return Scaffold(
      appBar: AppBar(title: const Text('导入数据源')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Text(
            '导入一个 JSON 源后即可使用。内置源只需要粘贴或选择文件，导入后可以在数据源页切换、停用或删除。',
            style: TextStyle(
              fontSize: 12.5,
              height: 1.5,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: _busy ? null : _pickFile,
            icon: const Icon(Icons.folder_open_outlined, size: 18),
            label: const Text('从文件导入'),
          ),
          const SizedBox(height: 20),
          Text(
            '或粘贴 JSON',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _controller,
            minLines: 6,
            maxLines: 12,
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 12,
              height: 1.4,
            ),
            decoration: const InputDecoration(
              hintText: '{ "schema": 1, "id": "example", ... }',
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _busy ? null : _importPasted,
            icon: _busy
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.check, size: 18),
            label: Text(_busy ? '正在导入…' : '导入'),
          ),
          if (error != null) ...[
            const SizedBox(height: 16),
            _MessageCard(
              icon: Icons.error_outline,
              color: scheme.error,
              background: scheme.errorContainer.withValues(alpha: 0.35),
              title: '导入失败',
              message: error,
            ),
          ],
          if (result != null && result.ok) ...[
            const SizedBox(height: 16),
            _MessageCard(
              icon: Icons.check_circle_outline,
              color: scheme.primary,
              background: scheme.primaryContainer.withValues(alpha: 0.45),
              title: '导入成功',
              message: [
                if (result.message.isNotEmpty) result.message,
                if (result.rule != null)
                  '源：${result.rule!.name}（${result.rule!.id}）',
              ].join('\n'),
            ),
          ],
          const SizedBox(height: 20),
          _FormatHelp(scheme: scheme),
        ],
      ),
    );
  }
}

class _MessageCard extends StatelessWidget {
  const _MessageCard({
    required this.icon,
    required this.color,
    required this.background,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final Color color;
  final Color background;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
                if (message.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    message,
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.5,
                      color: scheme.onSurface,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FormatHelp extends StatelessWidget {
  const _FormatHelp({required this.scheme});

  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: 8),
      shape: const Border(),
      collapsedShape: const Border(),
      leading: Icon(Icons.help_outline, size: 20, color: scheme.outline),
      title: Text(
        '查看格式说明',
        style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
      ),
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(10),
          ),
          child: const Text(
            '一个源是一个 JSON 对象，至少包含：\n'
            '  • schema：格式版本（1）\n'
            '  • id / name / homeUrl：唯一标识、显示名、站点首页\n'
            '  • search：搜索页 URL 模板与列表选择器\n'
            '  • detail：详情页 URL 模板与标题/封面/章节规则\n'
            '  • pages：章节图片提取规则（正则或选择器）\n\n'
            '模板变量：{{key}} {{page}} {{id}} {{chapterId}} {{base}} {{index}}。\n'
            '选择器支持 @attr 取属性、#regex 取正则第 1 个捕获组。\n'
            '导入前会做完整校验，错误信息会指出具体字段。',
            style: TextStyle(fontSize: 11.5, height: 1.6),
          ),
        ),
      ],
    );
  }
}
