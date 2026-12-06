import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

extension OptionalProvider on BuildContext {
  /// Like `read<T>()` but returns null when no provider is above this widget, so an
  /// optional feature switches itself off instead of crashing the launcher.
  T? maybeRead<T>() {
    try {
      return Provider.of<T>(this, listen: false);
    } on ProviderNotFoundException {
      return null;
    }
  }
}
