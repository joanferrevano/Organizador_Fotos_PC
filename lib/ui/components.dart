import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Ancho máximo del contenido: en ventanas grandes no se estira.
const double kContentMaxWidth = 760;

/// Centra el contenido con el ancho máximo y un margen que se adapta.
class CenteredContent extends StatelessWidget {
  final Widget child;
  const CenteredContent({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: kContentMaxWidth),
        child: Padding(
          padding: EdgeInsets.symmetric(
              horizontal: MediaQuery.sizeOf(context).width < 560 ? 16 : 24),
          child: child,
        ),
      ),
    );
  }
}

/// Un bloque de la pantalla: título pequeño y su contenido. Sin tarjetas.
class Section extends StatelessWidget {
  final String title;
  final String? hint;
  final Widget child;
  const Section({super.key, required this.title, this.hint, required this.child});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(header: true, child: Text(title, style: text.titleMedium)),
          if (hint != null) ...[
            const SizedBox(height: 2),
            Text(hint!, style: text.bodySmall),
          ],
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}

/// Casilla con título, explicación y un dato a la derecha (p. ej. «412 archivos»).
class OptionRow extends StatelessWidget {
  final String title;
  final String? description;
  final String? trailing;
  final bool value;
  final ValueChanged<bool>? onChanged;

  const OptionRow({
    super.key,
    required this.title,
    this.description,
    this.trailing,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return CheckboxListTile(
      value: value,
      onChanged: onChanged == null ? null : (v) => onChanged!(v ?? false),
      controlAffinity: ListTileControlAffinity.leading,
      contentPadding: EdgeInsets.zero,
      dense: true,
      visualDensity: VisualDensity.compact,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      title: Text(title, style: text.bodyMedium),
      subtitle: description == null ? null : Text(description!, style: text.bodySmall),
      secondary: trailing == null
          ? null
          : ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 190),
              child: Text(trailing!,
                  textAlign: TextAlign.right, style: text.bodySmall),
            ),
    );
  }
}

/// Texto que se despliega al pulsarlo (lo avanzado va plegado).
class Disclosure extends StatefulWidget {
  final String title;
  final String? summary;
  final bool initiallyOpen;
  final Widget child;

  const Disclosure({
    super.key,
    required this.title,
    this.summary,
    this.initiallyOpen = false,
    required this.child,
  });

  @override
  State<Disclosure> createState() => _DisclosureState();
}

class _DisclosureState extends State<Disclosure> {
  late bool open = widget.initiallyOpen;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          button: true,
          expanded: open,
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => setState(() => open = !open),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(open ? Icons.expand_less : Icons.expand_more,
                      size: 20, color: p.muted),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(widget.title, style: text.bodyMedium),
                        if (widget.summary != null)
                          Text(widget.summary!, style: text.bodySmall),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (open)
          Padding(
            padding: const EdgeInsets.only(left: 28, bottom: 4),
            child: widget.child,
          ),
      ],
    );
  }
}

enum NoticeKind { info, warning, error, ok }

/// Aviso en una línea o dos, con el detalle técnico plegado.
class Notice extends StatefulWidget {
  final NoticeKind kind;
  final String message;
  final String? detail;
  final Widget? action;

  const Notice({
    super.key,
    required this.kind,
    required this.message,
    this.detail,
    this.action,
  });

  @override
  State<Notice> createState() => _NoticeState();
}

class _NoticeState extends State<Notice> {
  bool showDetail = false;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    final (color, icon) = switch (widget.kind) {
      NoticeKind.error => (p.danger, Icons.error_outline),
      NoticeKind.warning => (p.warning, Icons.warning_amber_rounded),
      NoticeKind.ok => (p.ok, Icons.check_circle_outline),
      NoticeKind.info => (p.muted, Icons.info_outline),
    };
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(
          border: Border(left: BorderSide(color: color, width: 3)),
          color: color.withValues(alpha: 0.07),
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
                  Text(widget.message, style: text.bodyMedium),
                  if (widget.detail != null) ...[
                    const SizedBox(height: 4),
                    InkWell(
                      onTap: () => setState(() => showDetail = !showDetail),
                      child: Text(
                          showDetail ? 'Ocultar detalles' : 'Ver detalles',
                          style: text.bodySmall?.copyWith(
                              color: p.accent, decoration: TextDecoration.underline)),
                    ),
                    if (showDetail)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: SelectableText(widget.detail!,
                            style: text.bodySmall),
                      ),
                  ],
                  if (widget.action != null) ...[
                    const SizedBox(height: 8),
                    widget.action!,
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Desplegable sencillo y accesible con el teclado.
class AppSelect<T> extends StatelessWidget {
  final String label;
  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;

  const AppSelect({
    super.key,
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      label: label,
      child: IntrinsicWidth(
       child: InputDecorator(
        decoration: InputDecoration(
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(color: p.border)),
          enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(color: p.border)),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<T>(
            value: value,
            isDense: true,
            style: Theme.of(context).textTheme.bodyMedium,
            borderRadius: BorderRadius.circular(8),
            dropdownColor: p.surface,
            items: items,
            onChanged: onChanged,
          ),
        ),
      )),
    );
  }
}
