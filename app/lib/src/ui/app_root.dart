import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../core/app_controller.dart';
import '../core/models.dart';
import 'home_shell.dart';
import 'login_page.dart';
import 'servers_page.dart';
import 'theme.dart';

/// 应用根：根据当前活动服务器状态在「服务器列表 / 登录 / 主壳」间切换。
class KoreAppRoot extends StatefulWidget {
  final AppController controller;

  const KoreAppRoot({super.key, required this.controller});

  @override
  State<KoreAppRoot> createState() => _KoreAppRootState();
}

class _KoreAppRootState extends State<KoreAppRoot> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerChanged);
    widget.controller.bootstrap();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() {});
      });
    } else {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Kore',
      debugShowCheckedModeBanner: false,
      theme: koreTheme(Brightness.light),
      darkTheme: koreTheme(Brightness.dark),
      themeMode: widget.controller.themeMode,
      home: _buildFlow(),
    );
  }

  Widget _buildFlow() {
    final controller = widget.controller;
    if (!controller.bootstrapped) {
      return Scaffold(
        backgroundColor: KoreTokens.bg0(context),
        body: const Center(child: CircularProgressIndicator()),
      );
    }
    final config = controller.activeConfig;
    final runtime = controller.activeRuntime;
    if (controller.showServerList || config == null || runtime == null) {
      return ServersPage(controller: controller);
    }
    if (runtime.status == ServerStatus.needsLogin) {
      return LoginPage(controller: controller, server: config);
    }
    if (runtime.session == null && runtime.status != ServerStatus.online) {
      return ServersPage(controller: controller);
    }
    return HomeShell(controller: controller);
  }
}
