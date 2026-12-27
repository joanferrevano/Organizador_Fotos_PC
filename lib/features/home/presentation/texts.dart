import '../../../core/adb/adb_client.dart';
import '../../../core/copy/copy_models.dart';

/// Textos de la pantalla en español normal, sin palabras técnicas.
const monthNames = [
  'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio',
  'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre',
];

String dayText(DateTime d) => '${d.day} de ${monthNames[d.month - 1]} de ${d.year}';

({String title, String detail}) deviceTexts(DeviceInfo? d) {
  switch (d?.status) {
    case null:
      return (title: 'Buscando el móvil…', detail: '');
    case DeviceStatus.ready:
      return (
        title: 'Móvil conectado',
        detail: d!.model == null ? '' : d.model!,
      );
    case DeviceStatus.noDevice:
      return (
        title: 'No se encuentra el móvil',
        detail: 'Conéctalo con el cable USB, desbloquéalo y activa la depuración USB.',
      );
    case DeviceStatus.unauthorized:
      return (
        title: 'El móvil necesita tu permiso',
        detail: 'Mira la pantalla del móvil y pulsa «Permitir depuración USB».',
      );
    case DeviceStatus.offline:
      return (
        title: 'El móvil no responde',
        detail: 'Desenchufa el cable, vuelve a enchufarlo y desbloquea el móvil.',
      );
    case DeviceStatus.adbMissing:
      return (
        title: 'Falta un componente de la app',
        detail: 'Vuelve a instalar la app para poder hablar con el móvil.',
      );
  }
}

String leftOutReasonText(LeftOutReason r) {
  switch (r) {
    case LeftOutReason.trashed:
      return 'en la papelera de la galería';
    case LeftOutReason.hidden:
      return 'ocultos del sistema';
    case LeftOutReason.stickers:
      return 'stickers de WhatsApp';
    case LeftOutReason.notMedia:
      return 'que no son fotos ni vídeos';
  }
}

String sourceTitle(MediaSourceKind k) {
  switch (k) {
    case MediaSourceKind.camera:
      return 'Cámara';
    case MediaSourceKind.screenshots:
      return 'Capturas de pantalla';
    case MediaSourceKind.capcut:
      return 'Vídeos de CapCut';
    case MediaSourceKind.whatsappReceived:
      return 'WhatsApp · recibidos';
    case MediaSourceKind.whatsappSent:
      return 'WhatsApp · enviados';
    case MediaSourceKind.other:
      return 'Otras carpetas';
  }
}

String sourceDescription(MediaSourceKind k) {
  switch (k) {
    case MediaSourceKind.camera:
      return 'Fotos y vídeos hechos con el móvil';
    case MediaSourceKind.screenshots:
      return 'Las capturas que has hecho';
    case MediaSourceKind.capcut:
      return 'Si marcas también Cámara, no se repiten';
    case MediaSourceKind.whatsappReceived:
      return 'Lo que te han enviado, también los chats privados';
    case MediaSourceKind.whatsappSent:
      return 'Lo que has enviado tú';
    case MediaSourceKind.other:
      return '';
  }
}

const connectSteps = [
  'Conecta el móvil al ordenador con el cable USB.',
  'Desbloquea el móvil y activa la depuración USB.',
  'Acepta el aviso «¿Permitir la depuración USB?» en la pantalla del móvil.',
];

const usbDebuggingHowTo = [
  'Abre Ajustes y entra en «Acerca del teléfono».',
  'Pulsa siete veces seguidas en «Número de compilación» (en algunos móviles está dentro de «Información del software»).',
  'Vuelve a Ajustes, entra en «Sistema» y después en «Opciones de desarrollador».',
  'Activa «Depuración USB».',
];
