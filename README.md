# Organizador de fotos

Copia las fotos y vídeos de tu móvil Android al ordenador por cable USB y los deja ordenados por año y mes. Hecha con Flutter para Windows (probada) y Linux (sin probar).

![Pantalla principal](test/goldens/listo_1100x800_claro.png)

## Qué hace de verdad

- Lee el móvil **una sola vez** al conectarlo (unos 6 s con 23.000 archivos). Después, marcar casillas o cambiar fechas es instantáneo: el filtrado se hace en memoria.
- Copia de estos orígenes: **Cámara**, **Capturas de pantalla**, **Vídeos de CapCut**, **WhatsApp** (solo las fotos y vídeos recibidos que ves en la galería) y **Otras carpetas** con fotos o vídeos (álbumes, Descargas…). Funciona con la memoria interna y con la tarjeta SD.
- Filtra por **todo**, **hoy**, **un año**, **un mes** o **un día**, y por fotos o vídeos, o por memoria interna o tarjeta SD.
- Guarda en la carpeta que elijas, como `Cámara / 2026 / 03 - Marzo / archivo.jpg`. Los archivos sin fecha van a `Sin fecha`.
- Antes de copiar dice cuántos archivos son, cuánto ocupan y cuánto espacio queda. Durante la copia enseña el progreso por tamaño, el tiempo restante aproximado y el archivo actual.
- Se puede **cancelar** y **seguir después**: lo ya copiado se salta (mismo tamaño y fecha) y solo se copia lo que falta. También se sigue tras desenchufar el móvil o quedarse sin disco.
- Con una copia en marcha, cerrar la ventana pide confirmación y no deja archivos a medias.
- «Ver la pantalla del móvil» abre scrcpy.
- Ajustes: solo el tema (sistema, claro u oscuro).

### Qué NO hace

- **No toca el móvil**: solo lee. No borra, mueve, renombra ni escribe nada en él.
- **No borra ni sobrescribe nada en el PC.** Si ya existe un archivo con el mismo nombre y distinto contenido, guarda los dos (`foto (2).jpg`).
- De WhatsApp solo lee lo que está directamente en `WhatsApp Images` y `WhatsApp Video` (`Android/media/com.whatsapp/WhatsApp/Media`). No entra en `Private` ni en `Sent`, ni copia GIFs, notas de vídeo, stickers o documentos.
- No copia la papelera de la galería (`.trashed-…`), archivos ocultos ni miniaturas, y lo avisa en pantalla.

## Cómo se usa

1. En el móvil, activa las **opciones de desarrollador** y la **depuración USB** (la app lo explica paso a paso).
2. Conecta el móvil con un cable que transmita datos, desbloquéalo y acepta «¿Permitir la depuración USB?».
3. Abre la app, marca qué copiar y las fechas.
4. Elige la carpeta de destino la primera vez (se recuerda) y pulsa **Copiar**.

![Copiando](test/goldens/copiando_1100x800_oscuro.png)

## Cómo compilar

Necesitas [Flutter](https://docs.flutter.dev/get-started/install) (probado con 3.41) y el soporte de escritorio de tu sistema.

```bash
git clone https://github.com/joanferrevano/Organizador_Fotos_PC.git
cd Organizador_Fotos_PC
flutter pub get
flutter run -d windows            # o: flutter run -d linux
flutter build windows             # deja el programa en build/windows/x64/runner/Release/
```

`adb` y `scrcpy` van incluidos en `external/adb/<sistema>/` y el build los copia junto al ejecutable (`tools/adb`). Si no están, la app usa los del `PATH`.

Tests y análisis:

```bash
flutter analyze
flutter test
```

Los tests usan un móvil simulado con datos inventados. Los de `test/integration/` usan tu móvil de verdad si hay uno conectado y autorizado (solo leen y copian a una carpeta temporal que borran); sin móvil se saltan solos. Para saltarlos: `SKIP_PHONE_TESTS=1`. Las imágenes de `test/goldens/` se regeneran con `flutter test --update-goldens test/features/home/home_golden_test.dart` (en Windows, con `FLUTTER_ROOT` apuntando a Flutter y la fuente Segoe UI).

## Linux (sin probar)

El código y el build de Linux existen, pero **no se han probado**. Lo que haría falta:

- Dependencias de compilación de Flutter (por ejemplo `clang cmake ninja-build pkg-config libgtk-3-dev`).
- Permisos USB: reglas udev de Android (paquete `android-sdk-platform-tools-common` o `android-udev-rules`) y tu usuario en el grupo `plugdev`. Después, desenchufa y vuelve a enchufar el móvil.
- Los binarios de `external/adb/linux/` deben ser ejecutables (la app intenta `chmod +x`). Si da problemas, instala `adb` y `scrcpy` con tu gestor de paquetes.
- Para elegir carpeta, el selector del sistema (`xdg-desktop-portal` o GTK).

## Problemas comunes

- **«No se encuentra el móvil»**: usa un cable de datos (no solo de carga), pon el USB en «Transferencia de archivos», desbloquea el móvil y comprueba que la depuración USB sigue activa.
- **«El móvil necesita tu permiso»**: mira la pantalla del móvil y pulsa «Permitir». Si no aparece, en opciones de desarrollador usa «Revocar autorizaciones de depuración USB» y vuelve a conectar.
- **Otro programa usa adb** (Android Studio, otra copia de la app): ciérralo o ejecuta `adb kill-server` y pulsa «Buscar otra vez».
- **La lista no está al día**: pulsa «Actualizar».
- **«Esa carpeta está dentro de un proyecto de código»**: la app no guarda copias dentro de carpetas con `pubspec.yaml` o `.git` ni junto al ejecutable. Elige otra, por ejemplo en Imágenes.
- **La pantalla del móvil no se abre**: el móvil debe estar desbloqueado; si falla, la app lo dice en pantalla y deja el detalle técnico plegado.
- **Ajustes guardados**: `%APPDATA%\Organizador_Fotos_PC\settings.json` en Windows y `~/.config/organizador_fotos_pc/settings.json` en Linux (carpeta de destino y tema).
- **Texto muy grande de Windows**: la pantalla se adapta, pero con el tamaño de texto al 150 % o más conviene maximizar la ventana.
