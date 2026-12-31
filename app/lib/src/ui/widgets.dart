import 'package:flutter/material.dart';

import '../core/models.dart';
import 'theme.dart';

/// 宽屏不拉伸：内容始终居中并限制最大宽度。
class KoreCentered extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double maxWidth;

  const KoreCentered({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
    this.maxWidth = KoreTokens.maxContentWidth,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

/// 分层表面卡片：柔和边界 + 克制圆角，不用发丝灰线。
class KoreCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final bool active;
  final Color? borderColor;

  const KoreCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.active = false,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    final border =
        borderColor ??
        (active ? KoreTokens.primary(context) : KoreTokens.border1(context));
    return Material(
      color: active
          ? KoreTokens.accentSoft(context)
          : KoreTokens.surface(context),
      borderRadius: BorderRadius.circular(KoreTokens.radiusContainer),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(KoreTokens.radiusContainer),
        child: Container(
          width: double.infinity,
          padding: padding,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(KoreTokens.radiusContainer),
            border: Border.all(color: border, width: active ? 1.4 : 1),
          ),
          child: child,
        ),
      ),
    );
  }
}

Color statusColor(BuildContext context, ServerStatus status) {
  switch (status) {
    case ServerStatus.online:
      return KoreTokens.success(context);
    case ServerStatus.needsLogin:
      return KoreTokens.warning(context);
    case ServerStatus.offline:
      return KoreTokens.danger(context);
    case ServerStatus.incompatible:
      return KoreTokens.warning(context);
    case ServerStatus.checking:
      return KoreTokens.info(context);
  }
}

/// 状态点 + 人话状态文案。
class KoreStatusBadge extends StatelessWidget {
  final ServerStatus status;
  final String? detail;

  const KoreStatusBadge({super.key, required this.status, this.detail});

  @override
  Widget build(BuildContext context) {
    final color = statusColor(context, status);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 7),
        Flexible(
          child: Text(
            detail ?? status.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: color,
            ),
          ),
        ),
      ],
    );
  }
}

/// 统一页面标题区：标题、一句副标题与右侧操作。
class KorePageHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing;

  const KorePageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: Theme.of(context).textTheme.headlineSmall),
              if (subtitle != null) ...[
                const SizedBox(height: 4),
                Text(subtitle!, style: Theme.of(context).textTheme.bodySmall),
              ],
            ],
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: 12), trailing!],
      ],
    );
  }
}

/// 加载 / 空 / 错误 / 权限 / 未装插件的统一步骤引导区。
class KoreStateBox extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool compact;

  const KoreStateBox({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.actionLabel,
    this.onAction,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = KoreTokens.text2(context);
    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(
          vertical: compact ? 24 : 48,
          horizontal: 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: compact ? 44 : 56,
              height: compact ? 44 : 56,
              decoration: BoxDecoration(
                color: KoreTokens.bg2(context),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(
                icon,
                size: compact ? 22 : 26,
                color: KoreTokens.primary(context),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              style: Theme.of(context).textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
            if (message != null && message!.isNotEmpty) ...[
              const SizedBox(height: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Text(
                  message!,
                  style: TextStyle(fontSize: 13, height: 1.55, color: color),
                  textAlign: TextAlign.center,
                ),
              ),
            ],
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 16),
              SizedBox(
                height: KoreTokens.touch,
                child: FilledButton.tonal(
                  onPressed: onAction,
                  child: Text(actionLabel!),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 指标卡：数值 + 单位说明 + 细进度条。
class KoreMetricCard extends StatelessWidget {
  final String label;
  final String value;
  final String caption;
  final double? progress;
  final Color? accent;

  const KoreMetricCard({
    super.key,
    required this.label,
    required this.value,
    required this.caption,
    this.progress,
    this.accent,
  });

  @override
  Widget build(BuildContext context) {
    final color = accent ?? KoreTokens.primary(context);
    return KoreCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 8),
          Text(value, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(
            caption,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelSmall,
          ),
          if (progress != null) ...[
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: progress!.clamp(0.0, 1.0),
                minHeight: 4,
                backgroundColor: KoreTokens.bg2(context),
                valueColor: AlwaysStoppedAnimation<Color>(color),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// 键值信息行。
class KoreInfoRow extends StatelessWidget {
  final String label;
  final String value;

  const KoreInfoRow({super.key, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 92,
            child: Text(label, style: Theme.of(context).textTheme.bodySmall),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 13,
                height: 1.45,
                color: KoreTokens.text1(context),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 写操作确认框：所有启用/停用/删除均先走这里。
Future<bool> koreConfirm(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = '确定',
  bool danger = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(title, style: Theme.of(dialogContext).textTheme.titleMedium),
      content: Text(
        message,
        style: Theme.of(dialogContext).textTheme.bodyMedium,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('取消'),
        ),
        FilledButton(
          style: danger
              ? FilledButton.styleFrom(
                  backgroundColor: KoreTokens.danger(dialogContext),
                  foregroundColor: Colors.white,
                )
              : null,
          onPressed: () => Navigator.pop(dialogContext, true),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// 安全警示条：说明风险与可执行的收敛建议，不阻断当前操作。
class KoreWarningBox extends StatelessWidget {
  final String message;

  const KoreWarningBox({super.key, required this.message});

  @override
  Widget build(BuildContext context) {
    final color = KoreTokens.warning(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: KoreTokens.bg2(context),
        borderRadius: BorderRadius.circular(KoreTokens.radiusControl),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.warning_amber_outlined, size: 17, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.5,
                color: KoreTokens.text1(context),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
