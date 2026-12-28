import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Ancho a partir del cual la pantalla pasa a dos columnas.
const double kWideBreakpoint = 1000;

/// Ancho máximo del contenido: en una columna y en dos.
const double kNarrowMaxWidth = 720;
const double kWideMaxWidth = 1080;

/// Alto de una línea de texto con el tamaño de letra de Windows aplicado.
double lineHeightOf(BuildContext context, TextStyle? style) =>
    MediaQuery.textScalerOf(context).scale(style?.fontSize ?? AppText.body) *
    (style?.height ?? 1.4);

/// Tamaño de un icono que crece con el texto (para que no queden pequeños).
double scaledSize(BuildContext context, double size) =>
    MediaQuery.textScalerOf(context).scale(size);

/// Pone un elemento (icono, casilla, punto) centrado en la PRIMERA línea del
/// texto que lo acompaña, también con la letra ampliada.
class FirstLine extends StatelessWidget {
  final TextStyle? style;
  final Widget child;
  final double minHeight;
  const FirstLine({super.key, required this.style, required this.child, this.minHeight = 0});

  @override
  Widget build(BuildContext context) {
    final h = lineHeightOf(context, style);
    return SizedBox(
      height: h < minHeight ? minHeight : h,
      child: Center(child: child),
    );
  }
}

/// Centra el contenido con el ancho máximo y un margen que se adapta.
class CenteredContent extends StatelessWidget {
  final Widget child;
  final double? maxWidth;
  const CenteredContent({super.key, required this.child, this.maxWidth});

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(
            maxWidth: maxWidth ?? (width >= kWideBreakpoint ? kWideMaxWidth : kNarrowMaxWidth)),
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
      padding: const EdgeInsets.only(top: 24),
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
/// Una sola parada de teclado por fila: Tab llega, Espacio o Intro marcan.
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
    final enabled = onChanged != null;
    return MergeSemantics(
      child: Semantics(
        checked: value,
        enabled: enabled,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: enabled ? () => onChanged!(!value) : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FirstLine(
                  style: text.bodyMedium,
                  minHeight: 24,
                  child: ExcludeFocus(
                    child: ExcludeSemantics(
                      child: IgnorePointer(
                        child: SizedBox(
                          width: scaledSize(context, 24),
                          height: scaledSize(context, 24),
                          child: FittedBox(
                            child: SizedBox(
                              width: 24,
                              height: 24,
                              child: Checkbox(value: value, onChanged: (_) {}),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: text.bodyMedium),
                      if (description != null)
                        Text(description!, style: text.bodySmall),
                    ],
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: 12),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                        maxWidth: scaledSize(context, 150) < 170 ? 170 : scaledSize(context, 150),
                        minHeight: lineHeightOf(context, text.bodyMedium)),
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: Text(trailing!,
                          textAlign: TextAlign.right, style: text.bodySmall),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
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
                  FirstLine(
                    style: text.bodyMedium,
                    child: Icon(open ? Icons.expand_less : Icons.expand_more,
                        size: scaledSize(context, 20), color: p.muted),
                  ),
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
            padding: EdgeInsets.only(left: scaledSize(context, 28), bottom: 4),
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
            FirstLine(
                style: text.bodyMedium,
                child: Icon(icon, size: scaledSize(context, 20), color: color)),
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
