/// Brücke zu Widget, Live Activity und Notification. Im Browser gibt es das
/// alles nicht, dort greift der leere Ersatz (ADR 0003).
library;

export 'aussen_ohne.dart' if (dart.library.io) 'aussen_nativ.dart';
export 'aussen_ziel.dart';
