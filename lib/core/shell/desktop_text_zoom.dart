import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../services/font_size_service.dart';

/// Ctrl+= / Ctrl++ agranda el texto, Ctrl+- lo reduce y Ctrl+0 vuelve al 100 %.
/// Usa el mismo ajuste de tamaño de letra de Ajustes, así que la pantalla
/// no cambia en absoluto mientras no se pulse ninguna tecla.
///
/// Solo Linux. Es un manejador global del teclado: no añade widgets al árbol.
bool get desktopTextZoomSupported => !kIsWeb && Platform.isLinux;

/// Registra los atajos de zoom para [fontSize]. Llamar una vez al arrancar.
void installDesktopTextZoom(FontSizeService fontSize) {
  if (!desktopTextZoomSupported) return;

  HardwareKeyboard.instance.addHandler((KeyEvent event) {
    if (event is! KeyDownEvent) return false;
    if (!HardwareKeyboard.instance.isControlPressed) return false;
    if (HardwareKeyboard.instance.isAltPressed ||
        HardwareKeyboard.instance.isMetaPressed) {
      return false;
    }

    final LogicalKeyboardKey key = event.logicalKey;
    if (key == LogicalKeyboardKey.equal ||
        key == LogicalKeyboardKey.add ||
        key == LogicalKeyboardKey.numpadAdd) {
      fontSize.setFactor(fontSize.factor + FontSizeService.step);
      return true;
    }
    if (key == LogicalKeyboardKey.minus ||
        key == LogicalKeyboardKey.numpadSubtract) {
      fontSize.setFactor(fontSize.factor - FontSizeService.step);
      return true;
    }
    if (key == LogicalKeyboardKey.digit0 || key == LogicalKeyboardKey.numpad0) {
      fontSize.reset();
      return true;
    }
    return false;
  });
}
