import 'package:flutter/material.dart';
import 'package:lumaleaf_design/lumaleaf_design.dart';

import 'viewer_theme.dart';

class ViewerIconButton extends StatefulWidget {
  const ViewerIconButton({
    super.key,
    required this.c,
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.active = false,
    this.enabled = true,
    this.size = 28,
    this.iconSize = 16,
    this.focusNode,
  });

  final InkColors c;
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final bool active;
  final bool enabled;
  final double size;
  final double iconSize;
  final FocusNode? focusNode;

  @override
  State<ViewerIconButton> createState() => _ViewerIconButtonState();
}

class _ViewerIconButtonState extends State<ViewerIconButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final enabled = widget.enabled;
    final activeNow = widget.active && enabled;
    final accent = viewerActiveAccent(c);
    final color = !enabled
        ? c.textTertiary.withValues(alpha: 0.45)
        : activeNow
        ? accent
        : c.textSecondary;
    return Tooltip(
      message: widget.tooltip,
      child: Semantics(
        button: true,
        enabled: enabled,
        label: widget.tooltip,
        child: SizedBox(
          width: widget.size,
          height: widget.size,
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              focusNode: widget.focusNode,
              onFocusChange: (value) {
                if (_focused != value && mounted) setState(() => _focused = value);
              },
              onTap: enabled ? widget.onTap : null,
              borderRadius: BorderRadius.circular(5),
              hoverColor: c.hover,
              focusColor: Colors.transparent,
              highlightColor: c.pressed,
              child: Ink(
                decoration: BoxDecoration(
                  color: activeNow ? c.accentSoft : Colors.transparent,
                  borderRadius: BorderRadius.circular(5),
                  border: _focused
                      ? Border.all(color: accent, width: 1.4)
                      : null,
                ),
                child: Icon(widget.icon, size: widget.iconSize, color: color),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class ViewerTextButton extends StatefulWidget {
  const ViewerTextButton({
    super.key,
    required this.c,
    required this.label,
    required this.onTap,
    this.active = false,
    this.enabled = true,
    this.mono = false,
    this.height = 26,
    this.padding = const EdgeInsets.symmetric(horizontal: 9),
    this.leading,
    this.trailing,
    this.tooltip,
    this.focusNode,
    this.fontSize = 12,
  });

  final InkColors c;
  final String label;
  final VoidCallback? onTap;
  final bool active;
  final bool enabled;
  final bool mono;
  final double height;
  final EdgeInsetsGeometry padding;
  final IconData? leading;
  final IconData? trailing;
  final String? tooltip;
  final FocusNode? focusNode;
  final double fontSize;

  @override
  State<ViewerTextButton> createState() => _ViewerTextButtonState();
}

class _ViewerTextButtonState extends State<ViewerTextButton> {
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final c = widget.c;
    final enabled = widget.enabled;
    final activeNow = widget.active && enabled;
    final accent = viewerActiveAccent(c);
    final color = !enabled
        ? c.textTertiary.withValues(alpha: 0.45)
        : activeNow
        ? accent
        : c.textSecondary;
    final child = Semantics(
      button: true,
      enabled: enabled,
      label: widget.label,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          focusNode: widget.focusNode,
          onFocusChange: (value) {
            if (_focused != value && mounted) setState(() => _focused = value);
          },
          onTap: enabled ? widget.onTap : null,
          borderRadius: BorderRadius.circular(4),
          hoverColor: c.hover,
          focusColor: Colors.transparent,
          highlightColor: c.pressed,
          child: Ink(
            height: widget.height,
            padding: widget.padding,
            decoration: BoxDecoration(
              color: activeNow ? c.accentSoft : Colors.transparent,
              borderRadius: BorderRadius.circular(4),
              border: _focused
                  ? Border.all(color: accent, width: 1.4)
                  : null,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (widget.leading != null) ...[
                  Icon(widget.leading, size: 15, color: color),
                  const SizedBox(width: 5),
                ],
                Text(
                  widget.label,
                  style: (widget.mono ? T.numSm : T.ui12).copyWith(
                    fontSize: widget.fontSize,
                    color: color,
                    fontWeight: activeNow ? FontWeight.w600 : FontWeight.w500,
                    height: 1.1,
                  ),
                ),
                if (widget.trailing != null) ...[
                  const SizedBox(width: 3),
                  Icon(widget.trailing, size: 15, color: color),
                ],
              ],
            ),
          ),
        ),
      ),
    );
    return widget.tooltip == null
        ? child
        : Tooltip(message: widget.tooltip!, child: child);
  }
}

class ViewerFilledButton extends StatelessWidget {
  const ViewerFilledButton({
    super.key,
    required this.c,
    required this.label,
    required this.onTap,
    this.icon,
    this.height = 34,
    this.padding = const EdgeInsets.symmetric(horizontal: 15),
    this.trailing,
  });

  final InkColors c;
  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final double height;
  final EdgeInsetsGeometry padding;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final accent = viewerActiveAccent(c);
    return FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: c.solid,
        foregroundColor: Colors.white,
        disabledBackgroundColor: c.chromeLine,
        disabledForegroundColor: c.textTertiary,
        minimumSize: Size(0, height),
        padding: padding,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        textStyle: T.ui13.copyWith(fontWeight: FontWeight.w600),
      ).copyWith(
        side: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.focused)
              ? BorderSide(color: accent, width: 2)
              : BorderSide.none,
        ),
      ),
      onPressed: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 16),
            const SizedBox(width: 7),
          ],
          Text(label),
          if (trailing != null) ...[
            const SizedBox(width: 10),
            Opacity(
              opacity: 0.72,
              child: Text(
                trailing!,
                style: T.ui11.copyWith(fontWeight: FontWeight.w400),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class ViewerOutlinedButton extends StatelessWidget {
  const ViewerOutlinedButton({
    super.key,
    required this.c,
    required this.label,
    required this.onTap,
    this.icon,
    this.danger = false,
    this.height = 34,
    this.padding = const EdgeInsets.symmetric(horizontal: 13),
  });

  final InkColors c;
  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final bool danger;
  final double height;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final color = danger ? viewerDangerText(c) : c.text;
    final accent = viewerActiveAccent(c);
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        foregroundColor: color,
        disabledForegroundColor: c.textTertiary,
        side: BorderSide(color: c.chromeLine),
        minimumSize: Size(0, height),
        padding: padding,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        textStyle: T.ui12.copyWith(fontWeight: FontWeight.w600),
      ).copyWith(
        side: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.focused)
              ? BorderSide(color: accent, width: 2)
              : BorderSide(color: c.chromeLine),
        ),
      ),
      onPressed: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 15),
            const SizedBox(width: 6),
          ],
          Text(label),
        ],
      ),
    );
  }
}

/// Shared modal surface used by crop, scale, export and settings dialogs.
class ViewerDialogShell extends StatelessWidget {
  const ViewerDialogShell({
    super.key,
    required this.c,
    required this.title,
    required this.child,
    this.width = 440,
    this.actions = const <Widget>[],
    this.footer,
  });

  final InkColors c;
  final String title;
  final Widget child;
  final double width;
  final List<Widget> actions;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: c.surface,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: c.chromeLine),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: width),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title,
                      style: T.ui16.copyWith(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: c.text,
                      ),
                    ),
                  ),
                  ViewerIconButton(
                    c: c,
                    icon: Icons.close,
                    tooltip: '关闭',
                    size: 26,
                    iconSize: 15,
                    onTap: () => Navigator.of(context).maybePop(),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Flexible(child: child),
              if (footer != null) ...[
                const SizedBox(height: 12),
                footer!,
              ],
              if (actions.isNotEmpty) ...[
                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    for (var i = 0; i < actions.length; i++) ...[
                      if (i > 0) const SizedBox(width: 8),
                      actions[i],
                    ],
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
