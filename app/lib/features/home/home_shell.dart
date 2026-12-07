import 'package:flutter/material.dart';

import '../../data/repository.dart';
import '../profile/profile_page.dart';
import '../search/search_page.dart';
import '../shelf/shelf_page.dart';
import 'home_page.dart';

/// 主框架：底部导航 4 个 tab（首页 / 发现 / 书架 / 我的）。
///
/// 页面实例由外部注入（app.dart 或测试里构造），Shell 只负责切换与保状态：
/// - [home]：首页（推荐/更新）
/// - [discover]：发现（搜索/分类，由发现模块提供）
/// - [shelf]：书架
/// - [profile]：我的
class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.home,
    required this.discover,
    required this.shelf,
    required this.profile,
    this.initialIndex = 0,
  });

  final Widget home;
  final Widget discover;
  final Widget shelf;
  final Widget profile;

  /// 启动时停在第几个 tab（0 首页 / 1 发现 / 2 书架 / 3 我的）。
  final int initialIndex;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  late int _index = widget.initialIndex.clamp(0, 3).toInt();

  void _goTo(int index) {
    if (index == _index) return;
    setState(() => _index = index);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: [widget.home, widget.discover, widget.shelf, widget.profile],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: _goTo,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home_rounded),
            label: '首页',
          ),
          NavigationDestination(
            icon: Icon(Icons.explore_outlined),
            selectedIcon: Icon(Icons.explore),
            label: '发现',
          ),
          NavigationDestination(
            icon: Icon(Icons.collections_bookmark_outlined),
            selectedIcon: Icon(Icons.collections_bookmark),
            label: '书架',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: '我的',
          ),
        ],
      ),
    );
  }
}

/// 兼容旧入口（过渡用）：app.dart 尚未切到 [AppShell] 时也能正常启动。
///
/// 默认给出一套页面组合，发现 tab 暂用搜索页。lead 在 app.dart 里接入
/// 发现模块后，可以直接构造 [AppShell] 注入 DiscoveryPage，本类即可删除。
class HomeShell extends StatelessWidget {
  const HomeShell({super.key, required this.repository, this.initialIndex = 0});

  final ComicRepository repository;
  final int initialIndex;

  @override
  Widget build(BuildContext context) {
    return AppShell(
      initialIndex: initialIndex,
      home: HomePage(repository: repository),
      discover: SearchPage(repository: repository),
      shelf: ShelfPage(repository: repository),
      profile: ProfilePage(repository: repository),
    );
  }
}
